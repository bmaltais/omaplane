//! wgpu: two pipelines in one 4x MSAA pass, straight into an sRGB-encoded (Unorm) target.
use crate::app::App;
use crate::atlas::{COLOUR_SIZE, MASK_SIZE, MIPS};
use crate::body::Vertex;
use crate::colour;
use crate::page::{Cover, Elem, Frame, Ink, PALETTE, palette};
use crate::sets::{Over, Set};
use std::borrow::Cow;
use wgpu::*;

#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
struct Globals {
    v: [[f32; 4]; 18], // viewport, eye, sun, sun_e, fill, fill_e, sky, mat, amb, glass 3, tint, velvet 2, glow 2, line
    palette: [[f32; 4]; PALETTE],
}
/// See `common.wgsl`.
#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
struct Surf {
    m: [[f32; 4]; 4],
    origin: [f32; 4],
    p: [f32; 4],
    grid: [f32; 4],
    ids: [u32; 4],
    desk: [f32; 4],
}

/// Column major.
fn times(a: [[f32; 4]; 4], b: [[f32; 4]; 4]) -> [[f32; 4]; 4] {
    b.map(|col| [0, 1, 2, 3].map(|r| (0..4).map(|k| a[k][r] * col[k]).sum()))
}

/// The light on a leaning sheet turns this share of the way with it ("between").
const FOLLOW: f32 = 0.7;
const TILE: f32 = 80.0;

/// The elements of all sheets in one list, and for each sheet a grid of tiles that names the elements near
/// each tile: those whose shadow, contact or cut can reach it.
struct Tiles {
    elems: Vec<Elem>,
    cells: Vec<[u32; 2]>,
    near: Vec<u32>,
    /// Per sheet: x0, y0, tile size, tiles across; tiles down and first cell.
    grids: Vec<([f32; 4], u32, u32)>,
}

fn tiles(frame: &Frame, set: &Set, seen: [f32; 4]) -> Tiles {
    let l = set.sun();
    let mut slant = l[0].hypot(l[1]) / l[2].max(0.05);
    if frame.sheets.len() > 1 {
        slant *= 1.5;
    }
    let lowest = frame.sheets.iter().flat_map(|s| &s.elems).map(|e| e.rz[1]).fold(0.0, f32::min);
    let per_height = slant + 1.0 + 1.0 * set.softness() * set.v("light", "penumbra") * 2.0;
    let contact = 48.0 * set.v("light", "contact_reach").max(1.0) + 16.0;
    let mut t = Tiles { elems: Vec::new(), cells: Vec::new(), near: Vec::new(), grids: Vec::new() };
    for sheet in &frame.sheets {
        let first = t.elems.len();
        // a leaning sheet with no wedge under it (the raised copy's) throws its shadow from well above
        let up = if sheet.wedge.is_some() { 0.0 } else { sheet.surface.angle.abs().sin() * 340.0 };
        let boxes: Vec<[f32; 4]> = sheet
            .elems
            .iter()
            .map(|e| {
                let [cx, cy, hx, hy] = e.rect;
                let reach = match e.id[0] {
                    1 => e.rz[3].max(0.0) + 2.0,
                    5 => 80.0,
                    8 => 8.0,
                    _ => (e.rz[2] - lowest + up).max(0.0) * per_height + contact,
                };
                // nothing outside the window and a margin needs a tile
                [(cx - hx - reach).max(seen[0]), (cy - hy - reach).max(seen[1]), (cx + hx + reach).min(seen[2]), (cy + hy + reach).min(seen[3])]
            })
            .collect();
        t.elems.extend_from_slice(&sheet.elems);
        let b = boxes.iter().fold([f32::MAX, f32::MAX, f32::MIN, f32::MIN], |a, b| [a[0].min(b[0]), a[1].min(b[1]), a[2].max(b[2]), a[3].max(b[3])]);
        if boxes.is_empty() {
            t.grids.push(([0.0, 0.0, TILE, 0.0], 0, 0));
            continue;
        }
        let (x0, y0) = (b[0].floor(), b[1].floor());
        let nx = (((b[2] - x0) / TILE).ceil() as usize).max(1);
        let ny = (((b[3] - y0) / TILE).ceil() as usize).max(1);
        let mut lists = vec![Vec::new(); nx * ny];
        for (i, b) in boxes.iter().enumerate() {
            let at = |v: f32, o: f32, n: usize| (((v - o) / TILE).floor().max(0.0) as usize).min(n - 1);
            for y in at(b[1], y0, ny)..=at(b[3], y0, ny) {
                for x in at(b[0], x0, nx)..=at(b[2], x0, nx) {
                    lists[y * nx + x].push((first + i) as u32);
                }
            }
        }
        t.grids.push(([x0, y0, TILE, nx as f32], ny as u32, t.cells.len() as u32));
        for list in lists {
            t.cells.push([t.near.len() as u32, list.len() as u32]);
            t.near.extend(list);
        }
    }
    t
}

const DEPTH: TextureFormat = TextureFormat::Depth32Float;
const INKS: u64 = 32768;
const VERTS: u64 = 1 << 20;
const INDICES: u64 = 1 << 23;
const ELEMS: u64 = 2048;
const SURFS: u64 = 8;
const COVERS: u64 = 255;
const CELLS: u64 = 1 << 14;
const NEAR: u64 = 1 << 18;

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
    cells: Buffer,
    near: Buffer,
    inks: Buffer,
    covers: Buffer,
    verts: Buffer,
    index: Buffer,
    curves: Buffer,
    bands: Buffer,
    mask: Texture,
    colour: Texture,
    targets: Option<(u32, u32, TextureView, TextureView)>,
    sent: (usize, usize),
    room: Room,
    /// When the last draw had built its lists and began to hand them over (read by `bench.rs`).
    pub built: std::time::Instant,
}

/// How much the buffers hold.
struct Room {
    elems: u64,
    surfs: u64,
    cells: u64,
    near: u64,
    verts: u64,
    indices: u64,
}
const ROOM: Room = Room { elems: ELEMS, surfs: SURFS, cells: CELLS, near: NEAR, verts: VERTS, indices: INDICES };
/// For the speed test's many desks.
const MUCH_ROOM: Room = Room { elems: 4096, surfs: 32, cells: 1 << 18, near: 1 << 22, verts: 1 << 22, indices: 1 << 24 };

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
        Renderer::sized(device, queue, format, false)
    }

    pub fn sized(device: Device, queue: Queue, format: TextureFormat, much: bool) -> Renderer {
        let room = if much { MUCH_ROOM } else { ROOM };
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
            entry(5, float), entry(6, float), entry(7, BindingType::Sampler(SamplerBindingType::Filtering)), entry(8, store), entry(9, store), entry(10, store), entry(11, store),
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
        let elems = buffer(room.elems * std::mem::size_of::<Elem>() as u64, BufferUsages::STORAGE);
        let surfs = buffer(room.surfs * std::mem::size_of::<Surf>() as u64, BufferUsages::STORAGE);
        let cells = buffer(room.cells * 8, BufferUsages::STORAGE);
        let near = buffer(room.near * 4, BufferUsages::STORAGE);
        let index = buffer(room.indices * 4, BufferUsages::INDEX);
        let inks = buffer(INKS * std::mem::size_of::<Ink>() as u64, BufferUsages::STORAGE);
        let covers = buffer(COVERS * std::mem::size_of::<Cover>() as u64, BufferUsages::STORAGE);
        let curves = buffer(16 << 20, BufferUsages::STORAGE);
        let bands = buffer(16 << 20, BufferUsages::STORAGE);
        let verts = buffer(room.verts * std::mem::size_of::<Vertex>() as u64, BufferUsages::VERTEX);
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
            cells.as_entire_binding(), near.as_entire_binding(), covers.as_entire_binding(),
        ].into_iter().enumerate().map(|(i, resource)| BindGroupEntry { binding: i as u32, resource }).collect::<Vec<_>>() });
        Renderer { device, queue, format, surface, ink, bind, globals, elems, surfs, cells, near, inks, covers, verts, index, curves, bands, mask, colour, targets: None, sent: (0, 0), room, built: std::time::Instant::now() }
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
        let set = app.set().clone();
        let theme = if night { "night" } else { "day" };
        let v4 = |v: [f32; 3], w: f32| [v[0], v[1], v[2], w];
        let lamp = |name: &str| {
            let k = set.v(theme, name);
            v4(["r", "g", "b"].map(|c| set.v(theme, &format!("{name}_{c}")) * k), 0.0)
        };
        let fill_from = Set::towards(set.over(Over::LightDirection) + set.v("light", "fill_direction"), set.v("light", "fill_height"));
        let mut sky = lamp("sky");
        sky[3] = set.v("light", "ambient_low");
        let cam = app.camera;
        // how much of a cover's light is seen: the theme's share of the highlight, rim and caustic
        let shine = if night { set.v("glass", "night") } else { 1.0 };
        let glass = |name: &str| set.v("glass", name);
        let velvet = |name: &str| set.v("velvet", name);
        let line = colour::edge_line(night);
        let g = Globals {
            v: [
                [w as f32, h as f32, night as u32 as f32, app.gamma[night as usize]],
                v4(cam.view_dir(), frame.sheets.len() as f32),
                v4(set.sun(), set.v("light", "penumbra") * set.softness()),
                lamp("sun"),
                v4(fill_from, 0.0),
                lamp("fill"),
                sky,
                [set.v("plastic", "roughness"), set.v("light", "glint") * set.gloss(), set.v("light", "contact") * set.share(Over::Contact), set.v("light", "contact_reach").max(0.05)],
                [set.v(theme, "ambient"), set.v("light", "fill_contact"), set.v("light", "f0"), 0.0],
                [glass("highlight") * set.share(Over::Gloss) * shine, (6.0 + 40.0 * glass("roughness")).to_radians(), glass("halo"), glass("back")],
                [glass("rim") * shine, glass("tint"), glass("edge_tint"), glass("caustic") * shine],
                [glass("seat"), glass("echo"), glass("stretch").max(0.1), 0.0],
                [glass("tint_r"), glass("tint_g"), glass("tint_b"), 0.0],
                [velvet("glow"), velvet("falloff"), velvet("nap"), velvet("nap_size").max(1.0)],
                [velvet("white"), 0.0, 0.0, 0.0],
                [set.v("glow", theme) / 100.0, set.v("glow", "width"), 0.0, 0.0],
                v4(colour::glow(set.v("glow", &format!("{theme}_tint")) as usize, colour::accent(app.accent, night).fill), 0.0),
                v4(line.0, line.1 * set.v("ink", "edge_line") / 100.0),
            ],
            palette: palette(&set, app.accent, night, app.habit.tint),
        };
        let view_proj = cam.matrix(w as f32, h as f32);
        let t = tiles(frame, &set, crate::desk::seen(app, 700.0));
        let surfs: Vec<Surf> = frame
            .sheets
            .iter()
            .zip(&t.grids)
            .map(|(s, &(grid, down, first))| {
                let a = s.surface.angle;
                // a leaning desk's solid also needs its width and length
                let (width, length) = if s.wedge.is_some() { (crate::desk::WIDTH, crate::desk::BACK) } else { (0.0, 0.0) };
                Surf { m: times(view_proj, s.surface.matrix()), origin: v4(s.surface.origin, a), p: [FOLLOW * a, f32::from(u8::from(s.over)), width, length], grid, ids: [down, first, s.body, s.wedge.is_some() as u32], desk: s.wedge.unwrap_or_default() }
            })
            .collect();
        let fits = surfs.len() as u64 <= self.room.surfs && t.elems.len() as u64 <= self.room.elems && t.cells.len() as u64 <= self.room.cells && t.near.len() as u64 <= self.room.near;
        let mesh = &frame.mesh;
        assert!(fits && frame.covers.len() as u64 <= COVERS && mesh.verts.len() as u64 <= self.room.verts && mesh.index.len() as u64 <= self.room.indices, "the page does not fit the buffers: {} elements, {} near, {} vertices", t.elems.len(), t.near.len(), mesh.verts.len());
        let inks = &frame.inks[..frame.inks.len().min(INKS as usize)];
        self.built = std::time::Instant::now();
        self.queue.write_buffer(&self.globals, 0, bytemuck::bytes_of(&g));
        self.queue.write_buffer(&self.elems, 0, bytemuck::cast_slice(&t.elems));
        self.queue.write_buffer(&self.surfs, 0, bytemuck::cast_slice(&surfs));
        self.queue.write_buffer(&self.cells, 0, bytemuck::cast_slice(&t.cells));
        self.queue.write_buffer(&self.near, 0, bytemuck::cast_slice(&t.near));
        self.queue.write_buffer(&self.inks, 0, bytemuck::cast_slice(inks));
        self.queue.write_buffer(&self.covers, 0, bytemuck::cast_slice(&frame.covers));
        self.queue.write_buffer(&self.verts, 0, bytemuck::cast_slice(&mesh.verts));
        self.queue.write_buffer(&self.index, 0, bytemuck::cast_slice(&mesh.index));
        // the canvas colour, for what lies beyond the canvas face
        let c = colour::theme(night).canvas.map(|v| v as f64);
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
        pass.set_index_buffer(self.index.slice(..), IndexFormat::Uint32);
        pass.draw_indexed(0..mesh.index.len() as u32, 0, 0..1);
        pass.set_pipeline(&self.ink);
        pass.draw(0..6, 0..inks.len() as u32);
    }

    /// The frame as the page stands, rebuilt once if the atlas ran full.
    pub fn frame(app: &mut App) -> Frame {
        let f = crate::page::build(app);
        let f = if std::mem::take(&mut app.atlas.reset) { crate::page::build(app) } else { f };
        app.hots = f.hots.clone();
        f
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
