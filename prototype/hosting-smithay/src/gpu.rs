//! wgpu side: device, swapchain, one textured-quad pipeline, and app buffers as textures
//! (dmabuf imported into Vulkan without a copy, shm uploaded).
use std::sync::Arc;

use smithay::backend::allocator::{dmabuf::Dmabuf, Buffer as _, Format, Fourcc, Modifier};
use wgpu::hal::api::Vulkan;
use winit::window::Window;

#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
pub struct Vertex {
    pub pos: [f32; 3],
    pub uv: [f32; 2],
    pub color: [f32; 4],
    pub flags: f32,
}

pub struct Tex {
    pub bind: wgpu::BindGroup,
    pub opaque: bool,
    pub y_inverted: bool,
}

pub struct Gpu {
    pub adapter: wgpu::Adapter,
    pub device: wgpu::Device,
    pub queue: wgpu::Queue,
    pub surface: wgpu::Surface<'static>,
    pub config: wgpu::SurfaceConfiguration,
    pipeline: wgpu::RenderPipeline,
    tex_layout: wgpu::BindGroupLayout,
    sampler: wgpu::Sampler,
    view_buf: wgpu::Buffer,
    view_bind: wgpu::BindGroup,
    depth: wgpu::TextureView,
    pub white: Arc<Tex>,
}

/// DRM fourcc codes we can draw, with the wgpu format that reads them and whether alpha is ignored.
fn wgpu_format(code: Fourcc) -> Option<(wgpu::TextureFormat, bool)> {
    use wgpu::TextureFormat as T;
    Some(match code {
        Fourcc::Argb8888 => (T::Bgra8Unorm, false),
        Fourcc::Xrgb8888 => (T::Bgra8Unorm, true),
        Fourcc::Abgr8888 => (T::Rgba8Unorm, false),
        Fourcc::Xbgr8888 => (T::Rgba8Unorm, true),
        Fourcc::Abgr2101010 => (T::Rgb10a2Unorm, false),
        Fourcc::Xbgr2101010 => (T::Rgb10a2Unorm, true),
        Fourcc::Abgr16161616f => (T::Rgba16Float, false),
        Fourcc::Xbgr16161616f => (T::Rgba16Float, true),
        _ => return None,
    })
}

fn depth_view(device: &wgpu::Device, w: u32, h: u32) -> wgpu::TextureView {
    device
        .create_texture(&wgpu::TextureDescriptor {
            label: None,
            size: wgpu::Extent3d { width: w, height: h, depth_or_array_layers: 1 },
            mip_level_count: 1,
            sample_count: 1,
            dimension: wgpu::TextureDimension::D2,
            format: wgpu::TextureFormat::Depth32Float,
            usage: wgpu::TextureUsages::RENDER_ATTACHMENT,
            view_formats: &[],
        })
        .create_view(&Default::default())
}

impl Gpu {
    pub fn new(window: Arc<Window>) -> Self {
        let instance = wgpu::Instance::new(wgpu::InstanceDescriptor {
            backends: wgpu::Backends::VULKAN,
            ..wgpu::InstanceDescriptor::new_without_display_handle()
        });
        let size = window.inner_size();
        let surface = instance.create_surface(window).expect("surface");
        let adapter = pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions {
            compatible_surface: Some(&surface),
            power_preference: wgpu::PowerPreference::HighPerformance,
            ..Default::default()
        }))
        .expect("adapter");
        let (device, queue) = pollster::block_on(adapter.request_device(&wgpu::DeviceDescriptor {
            required_features: wgpu::Features::VULKAN_EXTERNAL_MEMORY_DMA_BUF,
            ..Default::default()
        }))
        .expect("device with dmabuf import");
        eprintln!("HOST adapter {:?}", adapter.get_info().name);

        let mut config = surface.get_default_config(&adapter, size.width.max(1), size.height.max(1)).expect("config");
        let caps = surface.get_capabilities(&adapter);
        // Non-sRGB target: app pixel values pass through unchanged.
        config.format = *caps.formats.iter().find(|f| !f.is_srgb()).unwrap_or(&caps.formats[0]);
        config.present_mode = wgpu::PresentMode::Fifo;
        config.alpha_mode = wgpu::CompositeAlphaMode::Opaque;
        if !caps.alpha_modes.contains(&config.alpha_mode) {
            config.alpha_mode = wgpu::CompositeAlphaMode::Auto;
        }
        surface.configure(&device, &config);

        let shader = device.create_shader_module(wgpu::include_wgsl!("shader.wgsl"));
        let entry = |binding, visibility, ty| wgpu::BindGroupLayoutEntry { binding, visibility, ty, count: None };
        let view_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: None,
            entries: &[entry(
                0,
                wgpu::ShaderStages::VERTEX,
                wgpu::BindingType::Buffer { ty: wgpu::BufferBindingType::Uniform, has_dynamic_offset: false, min_binding_size: None },
            )],
        });
        let tex_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: None,
            entries: &[
                entry(
                    0,
                    wgpu::ShaderStages::FRAGMENT,
                    wgpu::BindingType::Texture {
                        sample_type: wgpu::TextureSampleType::Float { filterable: true },
                        view_dimension: wgpu::TextureViewDimension::D2,
                        multisampled: false,
                    },
                ),
                entry(1, wgpu::ShaderStages::FRAGMENT, wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering)),
            ],
        });
        let layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: None,
            bind_group_layouts: &[Some(&view_layout), Some(&tex_layout)],
            immediate_size: 0,
        });
        let attrs = wgpu::vertex_attr_array![0 => Float32x3, 1 => Float32x2, 2 => Float32x4, 3 => Float32];
        let pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: None,
            layout: Some(&layout),
            vertex: wgpu::VertexState {
                module: &shader,
                entry_point: Some("vs"),
                compilation_options: Default::default(),
                buffers: &[Some(wgpu::VertexBufferLayout {
                    array_stride: size_of::<Vertex>() as u64,
                    step_mode: wgpu::VertexStepMode::Vertex,
                    attributes: &attrs,
                })],
            },
            fragment: Some(wgpu::FragmentState {
                module: &shader,
                entry_point: Some("fs"),
                compilation_options: Default::default(),
                targets: &[Some(wgpu::ColorTargetState {
                    format: config.format,
                    blend: Some(wgpu::BlendState::PREMULTIPLIED_ALPHA_BLENDING),
                    write_mask: wgpu::ColorWrites::ALL,
                })],
            }),
            primitive: Default::default(),
            depth_stencil: Some(wgpu::DepthStencilState {
                format: wgpu::TextureFormat::Depth32Float,
                depth_write_enabled: Some(true),
                depth_compare: Some(wgpu::CompareFunction::LessEqual),
                stencil: Default::default(),
                bias: Default::default(),
            }),
            multisample: Default::default(),
            multiview_mask: None,
            cache: None,
        });
        let sampler = device.create_sampler(&wgpu::SamplerDescriptor {
            mag_filter: wgpu::FilterMode::Linear,
            min_filter: wgpu::FilterMode::Linear,
            ..Default::default()
        });
        let view_buf = device.create_buffer(&wgpu::BufferDescriptor {
            label: None,
            size: 64,
            usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        });
        let view_bind = device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: None,
            layout: &view_layout,
            entries: &[wgpu::BindGroupEntry { binding: 0, resource: view_buf.as_entire_binding() }],
        });
        let depth = depth_view(&device, config.width, config.height);
        let white_tex = plain_texture(&device, wgpu::TextureFormat::Rgba8Unorm, 1, 1);
        write(&queue, &white_tex, &[255; 4], 4, 1, 1);
        let white = Arc::new(make_tex(&device, &tex_layout, &sampler, white_tex, true, false));
        Self { adapter, device, queue, surface, config, pipeline, tex_layout, sampler, view_buf, view_bind, depth, white }
    }

    pub fn resize(&mut self, w: u32, h: u32) {
        self.config.width = w.max(1);
        self.config.height = h.max(1);
        self.surface.configure(&self.device, &self.config);
        self.depth = depth_view(&self.device, self.config.width, self.config.height);
    }

    /// Every (format, modifier) the Vulkan driver can sample from a single-plane dmabuf.
    pub fn dmabuf_formats(&self) -> Vec<Format> {
        use ash::vk;
        use Fourcc::*;
        let hal = unsafe { self.adapter.as_hal::<Vulkan>() }.expect("vulkan adapter");
        let instance = hal.shared_instance().raw_instance();
        let phys = hal.raw_physical_device();
        let mut out = Vec::new();
        for code in [Argb8888, Xrgb8888, Abgr8888, Xbgr8888, Abgr2101010, Xbgr2101010, Abgr16161616f, Xbgr16161616f] {
            let vk_format = match wgpu_format(code).unwrap().0 {
                wgpu::TextureFormat::Bgra8Unorm => vk::Format::B8G8R8A8_UNORM,
                wgpu::TextureFormat::Rgba8Unorm => vk::Format::R8G8B8A8_UNORM,
                wgpu::TextureFormat::Rgb10a2Unorm => vk::Format::A2B10G10R10_UNORM_PACK32,
                _ => vk::Format::R16G16B16A16_SFLOAT,
            };
            let mut list = vk::DrmFormatModifierPropertiesListEXT::default();
            let mut props = vk::FormatProperties2::default().push_next(&mut list);
            unsafe { instance.get_physical_device_format_properties2(phys, vk_format, &mut props) };
            let count = list.drm_format_modifier_count as usize;
            let mut mods = vec![vk::DrmFormatModifierPropertiesEXT::default(); count];
            let mut list = vk::DrmFormatModifierPropertiesListEXT::default().drm_format_modifier_properties(&mut mods);
            let mut props = vk::FormatProperties2::default().push_next(&mut list);
            unsafe { instance.get_physical_device_format_properties2(phys, vk_format, &mut props) };
            for m in mods {
                if m.drm_format_modifier_plane_count == 1
                    && m.drm_format_modifier_tiling_features.contains(vk::FormatFeatureFlags::SAMPLED_IMAGE)
                {
                    out.push(Format { code, modifier: Modifier::from(m.drm_format_modifier) });
                }
            }
        }
        out
    }

    /// Zero-copy import: the app's dmabuf becomes the memory of a Vulkan image wrapped as a wgpu texture.
    pub fn import(&self, buf: &Dmabuf) -> Result<Arc<Tex>, String> {
        let (format, opaque) = wgpu_format(buf.format().code).ok_or("unknown fourcc")?;
        if buf.num_planes() != 1 {
            return Err(format!("{} planes, wgpu-hal imports one", buf.num_planes()));
        }
        let fd = buf.handles().next().ok_or("no fd")?.try_clone_to_owned().map_err(|e| e.to_string())?;
        let size = wgpu::Extent3d { width: buf.width(), height: buf.height(), depth_or_array_layers: 1 };
        let hal_desc = wgpu::hal::TextureDescriptor {
            label: None,
            size,
            mip_level_count: 1,
            sample_count: 1,
            dimension: wgpu::TextureDimension::D2,
            format,
            usage: wgpu::TextureUses::RESOURCE,
            memory_flags: wgpu::hal::MemoryFlags::empty(),
            view_formats: vec![],
        };
        let hal_tex = unsafe {
            let hal = self.device.as_hal::<Vulkan>().ok_or("not vulkan")?;
            hal.texture_from_dmabuf_fd(
                fd,
                &hal_desc,
                buf.format().modifier.into(),
                buf.strides().next().unwrap() as u64,
                buf.offsets().next().unwrap() as u64,
            )
            .map_err(|e| format!("{e:?}"))?
        };
        let desc = wgpu::TextureDescriptor {
            label: None,
            size,
            mip_level_count: 1,
            sample_count: 1,
            dimension: wgpu::TextureDimension::D2,
            format,
            usage: wgpu::TextureUsages::TEXTURE_BINDING,
            view_formats: &[],
        };
        // Declared as already in the sampled state: a transition from "undefined" could discard the contents.
        // wgpu has no way to express the foreign-queue acquire barrier Vulkan asks for.
        let texture = unsafe { self.device.create_texture_from_hal::<Vulkan>(hal_tex, &desc, wgpu::TextureUses::RESOURCE) };
        Ok(Arc::new(make_tex(&self.device, &self.tex_layout, &self.sampler, texture, opaque, buf.y_inverted())))
    }

    /// Copy of a shared-memory buffer (Argb8888 or Xrgb8888 only).
    pub fn upload(&self, data: &[u8], stride: u32, w: u32, h: u32, opaque: bool) -> Arc<Tex> {
        let texture = plain_texture(&self.device, wgpu::TextureFormat::Bgra8Unorm, w, h);
        write(&self.queue, &texture, data, stride, w, h);
        Arc::new(make_tex(&self.device, &self.tex_layout, &self.sampler, texture, opaque, false))
    }

    /// Draws each 6-vertex-or-more run with its texture. `after` runs once the GPU has finished.
    pub fn draw(
        &self,
        vp: [[f32; 4]; 4],
        verts: &[Vertex],
        runs: &[(std::ops::Range<u32>, Arc<Tex>)],
        before_present: impl FnOnce(),
        after: impl FnOnce() + Send + 'static,
    ) -> bool {
        use wgpu::CurrentSurfaceTexture as C;
        let frame = match self.surface.get_current_texture() {
            C::Success(f) | C::Suboptimal(f) => f,
            C::Outdated | C::Lost => {
                self.surface.configure(&self.device, &self.config);
                return false;
            }
            _ => return false,
        };
        self.queue.write_buffer(&self.view_buf, 0, bytemuck::cast_slice(&vp));
        let vbuf = self.device.create_buffer(&wgpu::BufferDescriptor {
            label: None,
            size: (size_of_val(verts) as u64).max(16),
            usage: wgpu::BufferUsages::VERTEX | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        });
        self.queue.write_buffer(&vbuf, 0, bytemuck::cast_slice(verts));
        let view = frame.texture.create_view(&Default::default());
        let mut enc = self.device.create_command_encoder(&Default::default());
        {
            let mut pass = enc.begin_render_pass(&wgpu::RenderPassDescriptor {
                label: None,
                color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                    view: &view,
                    depth_slice: None,
                    resolve_target: None,
                    ops: wgpu::Operations {
                        load: wgpu::LoadOp::Clear(wgpu::Color { r: 0.05, g: 0.06, b: 0.08, a: 1.0 }),
                        store: wgpu::StoreOp::Store,
                    },
                })],
                depth_stencil_attachment: Some(wgpu::RenderPassDepthStencilAttachment {
                    view: &self.depth,
                    depth_ops: Some(wgpu::Operations { load: wgpu::LoadOp::Clear(1.0), store: wgpu::StoreOp::Discard }),
                    stencil_ops: None,
                }),
                timestamp_writes: None,
                occlusion_query_set: None,
                multiview_mask: None,
            });
            pass.set_pipeline(&self.pipeline);
            pass.set_bind_group(0, &self.view_bind, &[]);
            pass.set_vertex_buffer(0, vbuf.slice(..));
            for (range, tex) in runs {
                pass.set_bind_group(1, &tex.bind, &[]);
                pass.draw(range.clone(), 0..1);
            }
        }
        self.queue.submit([enc.finish()]);
        self.queue.on_submitted_work_done(after);
        before_present();
        self.queue.present(frame);
        true
    }
}

fn plain_texture(device: &wgpu::Device, format: wgpu::TextureFormat, w: u32, h: u32) -> wgpu::Texture {
    device.create_texture(&wgpu::TextureDescriptor {
        label: None,
        size: wgpu::Extent3d { width: w, height: h, depth_or_array_layers: 1 },
        mip_level_count: 1,
        sample_count: 1,
        dimension: wgpu::TextureDimension::D2,
        format,
        usage: wgpu::TextureUsages::TEXTURE_BINDING | wgpu::TextureUsages::COPY_DST,
        view_formats: &[],
    })
}

fn write(queue: &wgpu::Queue, texture: &wgpu::Texture, data: &[u8], stride: u32, w: u32, h: u32) {
    queue.write_texture(
        texture.as_image_copy(),
        data,
        wgpu::TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(stride), rows_per_image: None },
        wgpu::Extent3d { width: w, height: h, depth_or_array_layers: 1 },
    );
}

fn make_tex(
    device: &wgpu::Device,
    layout: &wgpu::BindGroupLayout,
    sampler: &wgpu::Sampler,
    texture: wgpu::Texture,
    opaque: bool,
    y_inverted: bool,
) -> Tex {
    let view = texture.create_view(&Default::default());
    let bind = device.create_bind_group(&wgpu::BindGroupDescriptor {
        label: None,
        layout,
        entries: &[
            wgpu::BindGroupEntry { binding: 0, resource: wgpu::BindingResource::TextureView(&view) },
            wgpu::BindGroupEntry { binding: 1, resource: wgpu::BindingResource::Sampler(sampler) },
        ],
    });
    Tex { bind, opaque, y_inverted }
}
