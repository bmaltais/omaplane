//! wgpu: two pipelines in one 4x MSAA pass, straight into an sRGB-encoded (Unorm) target.
use crate::app::{App, Neon};
use crate::atlas::{COLOUR_SIZE, MASK_SIZE, MIPS};
use crate::page::{Elem, Frame, Ink, Vertex};
use crate::scene::{BACK, TUBE_H, TUBE_U, TUBE_V, WIDTH};
use std::borrow::Cow;
use wgpu::*;

#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
struct Globals {
    v: [[f32; 4]; 9], // viewport, eye, sun, sun_e, area, area_e, sky, tube, tube_at
}
/// See `common.wgsl`.
#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
struct Surf {
    m: [[f32; 4]; 4],
    origin: [f32; 4],
    p: [f32; 4],
    bounds: [f32; 4],
    ids: [u32; 4],
}

/// Column major.
fn times(a: [[f32; 4]; 4], b: [[f32; 4]; 4]) -> [[f32; 4]; 4] {
    b.map(|col| [0, 1, 2, 3].map(|r| (0..4).map(|k| a[k][r] * col[k]).sum()))
}

/// The tubes' colour (linear), how strongly they light, and how much of the other light gives way.
/// By day a near-white face has no room above it, so the accent tube also takes some of the daylight away.
fn tube_light(neon: Neon, night: bool) -> ([f32; 3], f32, f32) {
    let white = [1.0, 0.91, 0.78];
    let accent = [1.0, 0.145, 0.025];
    match (neon, night) {
        (Neon::Off, _) => (white, 0.0, 0.0),
        (Neon::White, false) => (white, 0.3, 0.0),
        (Neon::White, true) => (white, 3.0, 0.0),
        (Neon::Accent, false) => (accent, 0.4, 0.4),
        (Neon::Accent, true) => (accent, 3.0, 0.0),
    }
}

const DEPTH: TextureFormat = TextureFormat::Depth32Float;
const INKS: u64 = 32768;
const VERTS: u64 = 1 << 18;
const ELEMS: u64 = 1024;
const SURFS: u64 = 32;

pub struct Renderer {
    pub device: Device,
    pub queue: Queue,
    format: TextureFormat,
    surface: RenderPipeline,
    ink: RenderPipeline,
    bind: BindGroup,
    globals: Buffer,
    elems: Buffer,
    surfs: Buffer,
    inks: Buffer,
    verts: Buffer,
    curves: Buffer,
    bands: Buffer,
    mask: Texture,
    colour: Texture,
    targets: Option<(u32, u32, TextureView, TextureView)>,
    sent: (usize, usize),
}

pub fn instance(display: Option<Box<dyn wgpu::wgt::WgpuHasDisplayHandle>>) -> Instance {
    let mut d = InstanceDescriptor::new_without_display_handle();
    d.backends = Backends::VULKAN;
    d.display = display;
    Instance::new(d)
}

pub fn device(instance: &Instance, surface: Option<&Surface>) -> (Adapter, Device, Queue) {
    let adapter = pollster::block_on(instance.request_adapter(&RequestAdapterOptions { power_preference: PowerPreference::HighPerformance, compatible_surface: surface, ..Default::default() })).expect("no Vulkan adapter");
    let features = adapter.features() & Features::TIMESTAMP_QUERY;
    let (device, queue) = pollster::block_on(adapter.request_device(&DeviceDescriptor { required_features: features, ..Default::default() })).expect("no device");
    (adapter, device, queue)
}

impl Renderer {
    pub fn new(device: Device, queue: Queue, format: TextureFormat) -> Renderer {
        let d = &device;
        let module = |parts: &[&str]| d.create_shader_module(ShaderModuleDescriptor { label: None, source: ShaderSource::Wgsl(Cow::Owned(parts.concat())) });
        let common = include_str!("common.wgsl");
        let solid = module(&[common, include_str!("surface.wgsl")]);
        let inked = module(&[common, include_str!("slug.wgsl"), include_str!("ink.wgsl")]);
        let both = ShaderStages::VERTEX_FRAGMENT;
        let entry = |binding, ty| BindGroupLayoutEntry { binding, visibility: both, ty, count: None };
        let buf = |ty| BindingType::Buffer { ty, has_dynamic_offset: false, min_binding_size: None };
        let store = buf(BufferBindingType::Storage { read_only: true });
        let float = BindingType::Texture { sample_type: TextureSampleType::Float { filterable: true }, view_dimension: TextureViewDimension::D2, multisampled: false };
        let layout = d.create_bind_group_layout(&BindGroupLayoutDescriptor { label: None, entries: &[
            entry(0, buf(BufferBindingType::Uniform)), entry(1, store), entry(2, store), entry(3, store), entry(4, store),
            entry(5, float), entry(6, float), entry(7, BindingType::Sampler(SamplerBindingType::Filtering)), entry(8, store),
        ] });
        let pipeline_layout = d.create_pipeline_layout(&PipelineLayoutDescriptor { label: None, bind_group_layouts: &[Some(&layout)], immediate_size: 0 });
        let attrs = vertex_attr_array![0 => Float32x3, 1 => Float32x3, 2 => Uint32x2];
        let vlayout = [Some(VertexBufferLayout { array_stride: std::mem::size_of::<Vertex>() as u64, step_mode: VertexStepMode::Vertex, attributes: &attrs })];
        let pipe = |module: &ShaderModule, vs, fs, buffers: &[Option<VertexBufferLayout>], write_depth, coverage, blend| {
            d.create_render_pipeline(&RenderPipelineDescriptor {
                label: Some(fs), layout: Some(&pipeline_layout),
                vertex: VertexState { module, entry_point: Some(vs), compilation_options: Default::default(), buffers },
                primitive: PrimitiveState::default(),
                depth_stencil: Some(DepthStencilState { format: DEPTH, depth_write_enabled: Some(write_depth), depth_compare: Some(CompareFunction::GreaterEqual), stencil: Default::default(), bias: Default::default() }),
                multisample: MultisampleState { count: 4, alpha_to_coverage_enabled: coverage, ..Default::default() },
                fragment: Some(FragmentState { module, entry_point: Some(fs), compilation_options: Default::default(), targets: &[Some(ColorTargetState { format, blend, write_mask: ColorWrites::COLOR })] }),
                multiview_mask: None, cache: None,
            })
        };
        let surface = pipe(&solid, "vs_surface", "fs_surface", &vlayout, true, true, None);
        let ink = pipe(&inked, "vs_ink", "fs_ink", &[], false, false, Some(BlendState::ALPHA_BLENDING));

        let buffer = |size, usage| d.create_buffer(&BufferDescriptor { label: None, size, usage: usage | BufferUsages::COPY_DST, mapped_at_creation: false });
        let globals = buffer(std::mem::size_of::<Globals>() as u64, BufferUsages::UNIFORM);
        let elems = buffer(ELEMS * std::mem::size_of::<Elem>() as u64, BufferUsages::STORAGE);
        let surfs = buffer(SURFS * std::mem::size_of::<Surf>() as u64, BufferUsages::STORAGE);
        let inks = buffer(INKS * std::mem::size_of::<Ink>() as u64, BufferUsages::STORAGE);
        let curves = buffer(16 << 20, BufferUsages::STORAGE);
        let bands = buffer(16 << 20, BufferUsages::STORAGE);
        let verts = buffer(VERTS * std::mem::size_of::<Vertex>() as u64, BufferUsages::VERTEX);
        let texture = |size, format| d.create_texture(&TextureDescriptor {
            label: None, size: Extent3d { width: size, height: size, depth_or_array_layers: 1 }, mip_level_count: MIPS, sample_count: 1,
            dimension: TextureDimension::D2, format, usage: TextureUsages::TEXTURE_BINDING | TextureUsages::COPY_DST, view_formats: &[],
        });
        let mask = texture(MASK_SIZE, TextureFormat::R8Unorm);
        let colour = texture(COLOUR_SIZE, TextureFormat::Rgba8Unorm);
        let sampler = d.create_sampler(&SamplerDescriptor { mag_filter: FilterMode::Linear, min_filter: FilterMode::Linear, mipmap_filter: MipmapFilterMode::Linear, ..Default::default() });
        let (mv, cv) = (mask.create_view(&Default::default()), colour.create_view(&Default::default()));
        let bind = d.create_bind_group(&BindGroupDescriptor { label: None, layout: &layout, entries: &[
            globals.as_entire_binding(), elems.as_entire_binding(), inks.as_entire_binding(), curves.as_entire_binding(), bands.as_entire_binding(),
            BindingResource::TextureView(&mv), BindingResource::TextureView(&cv), BindingResource::Sampler(&sampler), surfs.as_entire_binding(),
        ].into_iter().enumerate().map(|(i, resource)| BindGroupEntry { binding: i as u32, resource }).collect::<Vec<_>>() });
        Renderer { device, queue, format, surface, ink, bind, globals, elems, surfs, inks, verts, curves, bands, mask, colour, targets: None, sent: (0, 0) }
    }

    fn upload(&mut self, app: &mut App) {
        for u in app.atlas.uploads.drain(..) {
            let t = if u.colour { &self.colour } else { &self.mask };
            let bpp = if u.colour { 4 } else { 1 };
            self.queue.write_texture(
                TexelCopyTextureInfo { texture: t, mip_level: u.level, origin: Origin3d { x: u.x, y: u.y, z: 0 }, aspect: TextureAspect::All },
                &u.data,
                TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(u.w * bpp), rows_per_image: None },
                Extent3d { width: u.w, height: u.h, depth_or_array_layers: 1 },
            );
        }
        // the curve lists only grow: send what is new
        let (c, b) = (&app.curves.curves, &app.curves.bands);
        if c.len() > self.sent.0 {
            self.queue.write_buffer(&self.curves, self.sent.0 as u64 * 16, bytemuck::cast_slice(&c[self.sent.0..]));
        }
        if b.len() > self.sent.1 {
            self.queue.write_buffer(&self.bands, self.sent.1 as u64 * 4, bytemuck::cast_slice(&b[self.sent.1..]));
        }
        self.sent = (c.len(), b.len());
    }

    /// Draws `frame` into `view`.
    pub fn draw(&mut self, app: &mut App, frame: &Frame, view: &TextureView, size: (u32, u32), e: &mut CommandEncoder, queries: Option<&QuerySet>) {
        self.upload(app);
        let (w, h) = size;
        if self.targets.as_ref().is_none_or(|t| (t.0, t.1) != size) {
            let target = |format, label| {
                self.device.create_texture(&TextureDescriptor {
                    label: Some(label), size: Extent3d { width: w, height: h, depth_or_array_layers: 1 }, mip_level_count: 1, sample_count: 4,
                    dimension: TextureDimension::D2, format, usage: TextureUsages::RENDER_ATTACHMENT, view_formats: &[],
                }).create_view(&Default::default())
            };
            self.targets = Some((w, h, target(self.format, "msaa"), target(DEPTH, "depth")));
        }
        let night = app.night;
        let norm = |v: [f32; 3]| {
            let l = (v[0] * v[0] + v[1] * v[1] + v[2] * v[2]).sqrt();
            [v[0] / l, v[1] / l, v[2] / l]
        };
        let v4 = |v: [f32; 3], w: f32| [v[0], v[1], v[2], w];
        let scaled = |v: [f32; 3], k: f32| v4([v[0] * k, v[1] * k, v[2] * k], 0.0);
        // the look prototype's lights, with y down
        let (sun_e, area_e, sky) = if night {
            (scaled([0.66, 0.78, 1.0], 2.3), scaled([1.0, 0.55, 0.3], 0.2), scaled([0.8, 0.88, 1.0], 0.3))
        } else {
            (scaled([1.0, 0.95, 0.88], 3.3), scaled([0.82, 0.9, 1.0], 0.29), scaled([0.8, 0.88, 1.0], 0.5))
        };
        let cam = app.camera;
        let (tube, strength, gives) = tube_light(app.neon, night);
        let g = Globals {
            v: [
                [w as f32, h as f32, night as u32 as f32, app.gamma[night as usize]],
                v4(cam.view_dir(), frame.sheets.len() as f32),
                v4(norm([-1.0, -0.8, 0.78]), 0.42),
                sun_e,
                v4(norm([20.0, 14.0, 18.0]), 0.0),
                area_e,
                sky,
                v4(tube, strength),
                [TUBE_U, TUBE_V, TUBE_H, gives],
            ],
        };
        let view_proj = cam.matrix(w as f32, h as f32);
        let surfs: Vec<Surf> = frame
            .sheets
            .iter()
            .map(|s| {
                let a = s.surface.angle;
                Surf {
                    m: times(view_proj, s.surface.matrix()),
                    origin: v4(s.surface.origin, a),
                    p: [app.light.follow() * a, s.top, WIDTH, BACK],
                    bounds: s.bounds,
                    ids: [s.first, s.count, s.body, s.wedge as u32 | (s.tube as u32) << 1],
                }
            })
            .collect();
        assert!(surfs.len() <= SURFS as usize && frame.elems.len() <= ELEMS as usize, "too many surfaces or elements");
        let inks = &frame.inks[..frame.inks.len().min(INKS as usize)];
        let verts = &frame.verts[..frame.verts.len().min(VERTS as usize)];
        self.queue.write_buffer(&self.globals, 0, bytemuck::bytes_of(&g));
        self.queue.write_buffer(&self.elems, 0, bytemuck::cast_slice(&frame.elems));
        self.queue.write_buffer(&self.surfs, 0, bytemuck::cast_slice(&surfs));
        self.queue.write_buffer(&self.inks, 0, bytemuck::cast_slice(inks));
        self.queue.write_buffer(&self.verts, 0, bytemuck::cast_slice(verts));
        // the canvas colour, for what lies beyond the canvas face
        let c = if night { [0x1f, 0x23, 0x29] } else { [0xe3, 0xe7, 0xed] }.map(|v: i32| v as f64 / 255.0);
        let canvas = Color { r: c[0], g: c[1], b: c[2], a: 1.0 };
        let t = self.targets.as_ref().unwrap();
        let mut pass = e.begin_render_pass(&RenderPassDescriptor {
            label: None,
            color_attachments: &[Some(RenderPassColorAttachment { view: &t.2, depth_slice: None, resolve_target: Some(view), ops: Operations { load: LoadOp::Clear(canvas), store: StoreOp::Discard } })],
            depth_stencil_attachment: Some(RenderPassDepthStencilAttachment { view: &t.3, depth_ops: Some(Operations { load: LoadOp::Clear(0.0), store: StoreOp::Discard }), stencil_ops: None }),
            timestamp_writes: queries.map(|q| RenderPassTimestampWrites { query_set: q, beginning_of_pass_write_index: Some(0), end_of_pass_write_index: Some(1) }),
            occlusion_query_set: None,
            multiview_mask: None,
        });
        pass.set_bind_group(0, &self.bind, &[]);
        pass.set_pipeline(&self.surface);
        pass.set_vertex_buffer(0, self.verts.slice(..));
        pass.draw(0..verts.len() as u32, 0..1);
        pass.set_pipeline(&self.ink);
        pass.draw(0..6, 0..inks.len() as u32);
    }

    /// The frame as the page stands, rebuilt once if the atlas ran full.
    pub fn frame(app: &mut App) -> Frame {
        let f = crate::page::build(app);
        if std::mem::take(&mut app.atlas.reset) { crate::page::build(app) } else { f }
    }

    /// One picture without a window: its frame and its pixels, RGB.
    pub fn shot(&mut self, app: &mut App) -> (Frame, Vec<u8>) {
        let (w, h) = (app.win.0 as u32, app.win.1 as u32);
        let target = self.device.create_texture(&TextureDescriptor {
            label: None, size: Extent3d { width: w, height: h, depth_or_array_layers: 1 }, mip_level_count: 1, sample_count: 1,
            dimension: TextureDimension::D2, format: self.format, usage: TextureUsages::RENDER_ATTACHMENT | TextureUsages::COPY_SRC, view_formats: &[],
        });
        let row = (w * 4).next_multiple_of(256);
        let out = self.device.create_buffer(&BufferDescriptor { label: None, size: (row * h) as u64, usage: BufferUsages::COPY_DST | BufferUsages::MAP_READ, mapped_at_creation: false });
        let frame = Renderer::frame(app);
        let mut e = self.device.create_command_encoder(&Default::default());
        self.draw(app, &frame, &target.create_view(&Default::default()), (w, h), &mut e, None);
        e.copy_texture_to_buffer(target.as_image_copy(), TexelCopyBufferInfo { buffer: &out, layout: TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(row), rows_per_image: None } }, target.size());
        self.queue.submit([e.finish()]);
        out.slice(..).map_async(MapMode::Read, |r| r.unwrap());
        self.device.poll(PollType::wait_indefinitely()).unwrap();
        let data = out.slice(..).get_mapped_range().unwrap();
        let rgb = data.chunks(row as usize).flat_map(|l| l[..w as usize * 4].chunks(4).flat_map(|p| [p[0], p[1], p[2]])).collect();
        (frame, rgb)
    }
}
