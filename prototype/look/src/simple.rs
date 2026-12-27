//! Everyday (3D geometry, shadows computed from element shapes), soft flat and pure flat.
//! One pass into a 4x MSAA sRGB-encoded target; nothing to set up per frame but a grid of which elements are near where.
//! The target is kept, so a change can be redrawn inside a scissor rectangle only.
use crate::render::{video_picture, Params};
use crate::scene::{ObjData, Scene};
use crate::DUMP;
use bevy::math::{Mat4, Vec2, Vec3, Vec4};
use std::borrow::Cow;
use wgpu::util::DeviceExt;
use wgpu::*;

/// Level numbers in `Params` (0..3 are A, B, C). The seventh key draws everyday, then settles to C.
pub const EVERYDAY: u32 = 3;
pub const NAMES: [&str; 3] = ["everyday", "softflat", "flat"];
const COLOR: TextureFormat = TextureFormat::Rgba8Unorm;
const DEPTH: TextureFormat = TextureFormat::Depth32Float;
const VIDEO_SIZE: (u32, u32) = (256, 144);
const GRID: (i32, i32) = (34, 21);
/// Sun penumbra half width per unit of height. The disc is 16 degrees (tan 8 / sun.z = 0.27); 1.5 wider stands in
/// for what the area light and the sky blur in the film.
const PENUMBRA: f32 = 0.42;

#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
struct Globals {
    view_proj: [[f32; 4]; 4],
    v: [[f32; 4]; 10], // eye, sun, sun_e, area, area_e, sky, slab_c, slab_u, slab_v, spill
}
#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
struct GpuElem { rect: [f32; 4], rz: [f32; 4], id: [u32; 4], col: [f32; 4] }

struct Elem { kind: u32, obj: Option<usize>, x: f32, y: f32, w: f32, h: f32, r: f32, z0: f32, z1: f32, tilt: f32 }

/// A run of triangles with its box in its object's own space.
struct Chunk { obj: usize, first: u32, count: u32, lo: Vec3, hi: Vec3 }

/// What a finished picture depends on; a partial redraw needs all but the objects unchanged.
struct Last { key: Vec<u32>, objs: Vec<ObjData>, video_t: f32 }

pub struct Simple {
    pub w: u32,
    pub h: u32,
    queue: Queue,
    lit: RenderPipeline,
    plane: RenderPipeline,
    mark: RenderPipeline,
    clear: RenderPipeline,
    present: RenderPipeline,
    over: RenderPipeline,
    present_layout: BindGroupLayout,
    bind: BindGroup,
    present_bind: BindGroup,
    device: Device,
    vbuf: Buffer,
    ibuf: Buffer,
    globals: Buffer,
    objs: Buffer,
    mats: Buffer,
    elems: Buffer,
    grid: Buffer,
    video: Texture,
    video_t: f32,
    spill: Vec3,
    msaa: TextureView,
    depth: TextureView,
    pub ldr: Texture,
    elements: Vec<Elem>,
    chunks: Vec<Chunk>,
    screen: usize,
    slabbody: usize,
    last: Option<Last>,
}

/// The element list `scene.py -- export` writes, painted bottom to top: cards, wells, fills, knobs.
fn load_elements(scene: &Scene) -> Vec<Elem> {
    let j: serde_json::Value = serde_json::from_slice(&std::fs::read(format!("{DUMP}/elements.json")).expect("run scene.py -- export again")).unwrap();
    let mut out: Vec<Elem> = j.as_array().unwrap().iter().map(|e| {
        let f = |k: &str| e[k].as_f64().unwrap_or(0.0) as f32;
        let kind = ["card", "well", "groove", "fill", "solid", "ring", "slab", "slot"].iter().position(|k| *k == e["k"]).unwrap() as u32;
        let obj = e["o"].as_str().map(|n| scene.objects.iter().position(|o| o.name == n).unwrap());
        Elem { kind, obj, x: f("x"), y: f("y"), w: f("w"), h: f("h"), r: f("r"), z0: f("z0"), z1: f("z1"), tilt: f("tilt") }
    }).collect();
    let layer = |e: &Elem| match e.kind { 0 => 0, 1 | 2 | 7 => 1, 3 => 2, _ => 3 };
    out.sort_by_key(layer);
    out
}

fn vertex(scene: &Scene, base: i32, index: u32) -> Vec3 {
    let at = (index as usize + base as usize) * 40;
    let f = |o: usize| f32::from_le_bytes(scene.vertices[at + o..at + o + 4].try_into().unwrap());
    Vec3::new(f(0), f(4), f(8))
}

/// Every object as one run of triangles; the sheet cut into 2 x 2 unit tiles, so that only what is redrawn is fetched.
fn chunk(scene: &Scene) -> (Vec<u32>, Vec<Chunk>) {
    let mut indices = Vec::new();
    let mut chunks = Vec::new();
    for (i, o) in scene.objects.iter().enumerate() {
        let at = o.first_index as usize * 4;
        let idx: Vec<u32> = scene.indices[at..at + o.index_count as usize * 4].as_chunks::<4>().0.iter().map(|c| u32::from_le_bytes(*c)).collect();
        let mut tiles = std::collections::BTreeMap::<(i32, i32), Vec<u32>>::new();
        for t in idx.as_chunks::<3>().0 {
            let key = if o.name == "sheet" {
                let c = (vertex(scene, o.base_vertex, t[0]) + vertex(scene, o.base_vertex, t[1]) + vertex(scene, o.base_vertex, t[2])) / 3.0;
                ((c.x / 2.0).floor() as i32, (c.y / 2.0).floor() as i32)
            } else {
                (0, 0)
            };
            tiles.entry(key).or_default().extend_from_slice(t);
        }
        for tile in tiles.values() {
            let (mut lo, mut hi) = (Vec3::MAX, Vec3::MIN);
            for &k in tile { let p = vertex(scene, o.base_vertex, k); lo = lo.min(p); hi = hi.max(p); }
            chunks.push(Chunk { obj: i, first: indices.len() as u32, count: tile.len() as u32, lo, hi });
            indices.extend_from_slice(tile);
        }
    }
    (indices, chunks)
}

fn world(o: &ObjData, p: Vec3) -> Vec3 {
    let f = |r: [f32; 4]| Vec4::from(r).dot(p.extend(1.0));
    Vec3::new(f(o.rows[0]), f(o.rows[1]), f(o.rows[2]))
}

/// The screen rectangle (x0, y0, x1, y1) of some points, clipped to the picture; `None` if outside.
fn screen_rect(vp: Mat4, points: impl Iterator<Item = Vec3>, w: u32, h: u32) -> Option<[u32; 4]> {
    let (mut lo, mut hi) = (Vec2::MAX, Vec2::MIN);
    for p in points {
        let c = vp * p.extend(1.0);
        if c.w <= 0.01 { return Some([0, 0, w, h]); }
        let q = Vec2::new((c.x / c.w * 0.5 + 0.5) * w as f32, (0.5 - c.y / c.w * 0.5) * h as f32);
        lo = lo.min(q);
        hi = hi.max(q);
    }
    let (x0, y0) = ((lo.x - 2.0).max(0.0) as u32, (lo.y - 2.0).max(0.0) as u32);
    let (x1, y1) = ((hi.x + 3.0).clamp(0.0, w as f32) as u32, (hi.y + 3.0).clamp(0.0, h as f32) as u32);
    (x1 > x0 && y1 > y0).then_some([x0, y0, x1, y1])
}
fn union(a: Option<[u32; 4]>, b: Option<[u32; 4]>) -> Option<[u32; 4]> {
    match (a, b) { (Some(a), Some(b)) => Some([a[0].min(b[0]), a[1].min(b[1]), a[2].max(b[2]), a[3].max(b[3])]), _ => a.or(b) }
}
fn overlaps(a: [u32; 4], b: [u32; 4]) -> bool { a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3] }

impl Simple {
    pub fn new(device: &Device, queue: &Queue, scene: &Scene, w: u32, h: u32, surface: TextureFormat) -> Simple {
        let d = device;
        let module = d.create_shader_module(ShaderModuleDescriptor { label: None, source: ShaderSource::Wgsl(Cow::Borrowed(include_str!("simple.wgsl"))) });
        let both = ShaderStages::VERTEX | ShaderStages::FRAGMENT;
        let entry = |binding, ty| BindGroupLayoutEntry { binding, visibility: both, ty, count: None };
        let buf = |ty| BindingType::Buffer { ty, has_dynamic_offset: false, min_binding_size: None };
        let store = buf(BufferBindingType::Storage { read_only: true });
        let float = BindingType::Texture { sample_type: TextureSampleType::Float { filterable: true }, view_dimension: TextureViewDimension::D2, multisampled: false };
        let layout = |entries: &[BindGroupLayoutEntry]| d.create_bind_group_layout(&BindGroupLayoutDescriptor { label: None, entries });
        // video is filterable only as 8 or 16 bit here
        let l = layout(&[entry(0, buf(BufferBindingType::Uniform)), entry(1, store), entry(2, store), entry(3, float),
            entry(4, BindingType::Sampler(SamplerBindingType::Filtering)), entry(5, store), entry(6, store)]);
        let present_layout = layout(&[entry(0, float)]);
        let pl = |groups: &[Option<&BindGroupLayout>]| d.create_pipeline_layout(&PipelineLayoutDescriptor { label: None, bind_group_layouts: groups, immediate_size: 0 });
        let p_main = pl(&[Some(&l)]);
        let p_present = pl(&[Some(&l), Some(&present_layout)]);
        let attrs = vertex_attr_array![0 => Float32x3, 1 => Float32x3, 2 => Float32x4];
        let vlayout = [Some(VertexBufferLayout { array_stride: 40, step_mode: VertexStepMode::Vertex, attributes: &attrs })];
        let pipe = |layout: &PipelineLayout, vs: &str, fs: &str, format: TextureFormat, depth: Option<(CompareFunction, bool)>, samples: u32, blend: Option<BlendState>| {
            d.create_render_pipeline(&RenderPipelineDescriptor {
                label: Some(fs), layout: Some(layout),
                vertex: VertexState { module: &module, entry_point: Some(vs), compilation_options: Default::default(), buffers: if vs == "vs_main" || vs == "vs_mark" { &vlayout } else { &[] } },
                primitive: PrimitiveState::default(),
                depth_stencil: depth.map(|(c, write)| DepthStencilState { format: DEPTH, depth_write_enabled: Some(write), depth_compare: Some(c), stencil: Default::default(), bias: Default::default() }),
                multisample: MultisampleState { count: samples, ..Default::default() },
                fragment: Some(FragmentState { module: &module, entry_point: Some(fs), compilation_options: Default::default(), targets: &[Some(ColorTargetState { format, blend, write_mask: ColorWrites::ALL })] }),
                multiview_mask: None, cache: None,
            })
        };
        let k = BlendComponent { src_factor: BlendFactor::Constant, dst_factor: BlendFactor::OneMinusConstant, operation: BlendOperation::Add };
        let always = Some((CompareFunction::Always, false));
        let lit = pipe(&p_main, "vs_main", "fs_everyday", COLOR, Some((CompareFunction::Greater, true)), 4, None);
        let plane = pipe(&p_main, "vs_plane", "fs_plane", COLOR, always, 4, None);
        let mark = pipe(&p_main, "vs_mark", "fs_mark", COLOR, always, 4, None);
        let clear = pipe(&p_main, "vs_full", "fs_clear", COLOR, Some((CompareFunction::Always, true)), 4, None);
        let present = pipe(&p_present, "vs_full", "fs_present", surface, None, 1, None);
        let over = pipe(&p_present, "vs_full", "fs_present", surface, None, 1, Some(BlendState { color: k, alpha: k }));

        let texture = |w, h, format, usage, samples| d.create_texture(&TextureDescriptor {
            label: None, size: Extent3d { width: w, height: h, depth_or_array_layers: 1 }, mip_level_count: 1, sample_count: samples,
            dimension: TextureDimension::D2, format, usage, view_formats: &[],
        });
        let view = |t: &Texture| t.create_view(&Default::default());
        use TextureUsages as U;
        let msaa = texture(w, h, COLOR, U::RENDER_ATTACHMENT, 4);
        let depth = texture(w, h, DEPTH, U::RENDER_ATTACHMENT, 4);
        let ldr = texture(w, h, COLOR, U::RENDER_ATTACHMENT | U::TEXTURE_BINDING | U::COPY_SRC, 1);
        let video = texture(VIDEO_SIZE.0, VIDEO_SIZE.1, TextureFormat::Rgba8Unorm, U::TEXTURE_BINDING | U::COPY_DST, 1);

        let elements = load_elements(scene);
        let (indices, chunks) = chunk(scene);
        let vbuf = d.create_buffer_init(&util::BufferInitDescriptor { label: None, contents: &scene.vertices, usage: BufferUsages::VERTEX });
        let ibuf = d.create_buffer_init(&util::BufferInitDescriptor { label: None, contents: bytemuck::cast_slice(&indices), usage: BufferUsages::INDEX });
        let buffer = |size: u64, usage| d.create_buffer(&BufferDescriptor { label: None, size, usage: usage | BufferUsages::COPY_DST, mapped_at_creation: false });
        let globals = buffer(std::mem::size_of::<Globals>() as u64, BufferUsages::UNIFORM);
        let objs = buffer((scene.objects.len() * std::mem::size_of::<ObjData>()) as u64, BufferUsages::STORAGE);
        let mats = buffer((scene.materials.len() * 32) as u64, BufferUsages::STORAGE);
        let elems = buffer((elements.len() * std::mem::size_of::<GpuElem>()) as u64, BufferUsages::STORAGE);
        let grid = buffer(1 << 18, BufferUsages::STORAGE);
        let sampler = d.create_sampler(&SamplerDescriptor { mag_filter: FilterMode::Linear, min_filter: FilterMode::Linear, ..Default::default() });
        let video_view = view(&video);
        let bind = d.create_bind_group(&BindGroupDescriptor { label: None, layout: &l, entries: &[
            globals.as_entire_binding(), objs.as_entire_binding(), mats.as_entire_binding(), BindingResource::TextureView(&video_view),
            BindingResource::Sampler(&sampler), elems.as_entire_binding(), grid.as_entire_binding(),
        ].into_iter().enumerate().map(|(i, resource)| BindGroupEntry { binding: i as u32, resource }).collect::<Vec<_>>() });
        let ldr_view = view(&ldr);
        let present_bind = d.create_bind_group(&BindGroupDescriptor { label: None, layout: &present_layout, entries: &[BindGroupEntry { binding: 0, resource: BindingResource::TextureView(&ldr_view) }] });
        let screen = scene.objects.iter().position(|o| o.name == "screen").unwrap();
        let slabbody = scene.objects.iter().position(|o| o.name == "slabbody").unwrap();
        Simple {
            w, h, queue: queue.clone(), lit, plane, mark, clear, present, over, present_layout, bind, present_bind, device: d.clone(),
            vbuf, ibuf, globals, objs, mats, elems, grid, video, video_t: f32::NAN, spill: Vec3::ZERO,
            msaa: view(&msaa), depth: view(&depth), ldr, elements, chunks, screen, slabbody, last: None,
        }
    }

    fn upload_video(&mut self, t: f32) {
        if self.video_t == t { return; }
        self.video_t = t;
        let pic = video_picture(t);
        let mut sum = Vec3::ZERO;
        let bytes: Vec<u8> = pic.iter().flat_map(|p| {
            sum += Vec3::new(p[0], p[1], p[2]);
            let s = |c: f32| if c <= 0.0031308 { c * 12.92 } else { 1.055 * c.powf(1.0 / 2.4) - 0.055 };
            // stored sRGB encoded, so that 8 bits keep the dark end
            [(s(p[0]) * 255.0) as u8, (s(p[1]) * 255.0) as u8, (s(p[2]) * 255.0) as u8, 255]
        }).collect();
        self.spill = sum / pic.len() as f32;
        self.queue.write_texture(self.video.as_image_copy(), &bytes,
            TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(VIDEO_SIZE.0 * 4), rows_per_image: None },
            Extent3d { width: VIDEO_SIZE.0, height: VIDEO_SIZE.1, depth_or_array_layers: 1 });
    }

    /// Marks the state of things in the object table: what kind of mark, and whether it belongs to a pressed key.
    fn states(&self, scene: &Scene, objs: &mut [ObjData]) -> Vec<f32> {
        let pressed: Vec<f32> = self.elements.iter().map(|e| match e.obj {
            Some(i) if scene.objects[i].name.starts_with("key") => ((0.24 - objs[i].rows[2][3]) / 0.11).clamp(0.0, 1.0),
            _ => 0.0,
        }).collect();
        for (i, o) in scene.objects.iter().enumerate() {
            let m = scene.materials[o.mat as usize].name.as_str();
            let kind = match m { "orange" if o.name.starts_with("ring") => 1, "mute" => 2, "orange" => 3, "outline" => 4, _ => 0 };
            objs[i].info[2] |= kind << 8;
            if !o.name.starts_with("t_") { continue; }
            let at = Vec2::new(objs[i].rows[0][3], objs[i].rows[1][3]);
            let held = self.elements.iter().zip(&pressed).any(|(e, p)| *p > 0.3 && e.obj.is_some_and(|k| {
                let c = Vec2::new(objs[k].rows[0][3], objs[k].rows[1][3]);
                (at - c).abs().cmple(Vec2::new(e.w, e.h) * 0.5).all()
            }));
            objs[i].info[3] = held as u32;
        }
        pressed
    }

    /// The elements where they are now, and which of them can touch each cell of the board.
    fn lay_out(&self, objs: &[ObjData], pressed: &[f32], night: bool) -> (Vec<GpuElem>, Vec<u32>) {
        let mut out = Vec::with_capacity(self.elements.len());
        let mut cells = vec![Vec::<u32>::new(); (GRID.0 * GRID.1) as usize];
        for (k, (e, press)) in self.elements.iter().zip(pressed).enumerate() {
            let (mut c, mut half, mut z0, mut z1) = (Vec2::new(e.x, e.y), Vec2::new(e.w, e.h) * 0.5, e.z0, e.z1);
            let (mut state, mut glow, mut visible) = (0u32, [0.0f32; 4], true);
            let mut obj = u32::MAX;
            match e.obj {
                Some(i) => {
                    let o = &objs[i];
                    obj = i as u32;
                    visible = o.info[2] & 1 != 0;
                    c = Vec2::new(o.rows[0][3], o.rows[1][3]);
                    // the fader fills are stretched
                    let sy = Vec3::new(o.rows[0][1], o.rows[1][1], o.rows[2][1]).length();
                    if e.kind == 3 { half.y *= sy; }
                    if e.kind != 2 { z0 += o.rows[2][3]; z1 += o.rows[2][3]; }
                    let lit = o.color[3];
                    if e.kind == 2 {
                        // a switch: its groove says whether it is on
                        state = (lit > 0.5) as u32;
                        z0 = e.z0; z1 = e.z1; c = Vec2::new(e.x, e.y); obj = u32::MAX;
                    } else if e.kind == 4 {
                        // 2: thumb of a switch that is on; 3: an orange knob or key
                        if lit > 0.5 { state = if e.w == e.h && e.w > 0.5 && e.w < 0.6 { 2 } else { 3 }; }
                        if night && lit > 0.0 { glow = [1.0, 0.16, 0.02, 0.5 * lit]; }
                    } else if night {
                        glow = [1.0, 0.16, 0.02, 0.35];
                    }
                }
                None if e.kind == 5 && night => glow = [1.0, 0.16, 0.02, 0.6],
                None => {}
            }
            if !visible { half = Vec2::splat(-10.0); }
            if e.kind == 6 {
                // the flat levels draw the slab unfolded; everyday takes it from the uniforms
                c.x += half.x;
            }
            out.push(GpuElem { rect: [c.x, c.y, half.x, half.y], rz: [e.r, z0, z1, *press], id: [e.kind, obj, state, 0], col: glow });
            if !visible { continue; }
            // as far as its shadow, occlusion and glow can reach
            let reach = 0.65 + (z1.max(0.0) * 1.7);
            let lo = ((c - half - reach - Vec2::new(-17.0, -10.5)).floor()).max(Vec2::ZERO);
            let hi = (c + half + reach - Vec2::new(-17.0, -10.5)).floor().min(Vec2::new(GRID.0 as f32 - 1.0, GRID.1 as f32 - 1.0));
            if hi.x < 0.0 || hi.y < 0.0 { continue; }
            for y in lo.y as i32..=hi.y as i32 {
                for x in lo.x as i32..=hi.x as i32 { cells[(y * GRID.0 + x) as usize].push(k as u32); }
            }
        }
        let mut grid = vec![0u32; cells.len() * 2];
        for (i, c) in cells.iter().enumerate() {
            grid[i * 2] = grid.len() as u32;
            grid[i * 2 + 1] = c.len() as u32;
            grid.extend_from_slice(c);
        }
        (out, grid)
    }

    /// A round knob that has only turned about its own axis looks as before: the element list says which are round.
    fn only_turned(&self, i: usize, a: &ObjData, b: &ObjData) -> bool {
        let round = self.elements.iter().any(|e| e.obj == Some(i) && e.kind == 4 && e.w == e.h && e.r * 2.0 >= e.w - 1e-3);
        let same = |x: &ObjData| (x.rows[0][3], x.rows[1][3], x.rows[2][3], x.rows[2][2], x.color, x.info);
        round && same(a) == same(b)
    }

    /// Where on screen a change of these objects can show: their boxes, and the boxes thrown along the sun to the sheet.
    fn damage(&self, vp: Mat4, flat: bool, was: &[ObjData], now: &[ObjData], video: bool, sun: Vec3) -> Option<[u32; 4]> {
        let mut r = None;
        for c in &self.chunks {
            let (a, b) = (&was[c.obj], &now[c.obj]);
            let changed = bytemuck::bytes_of(a) != bytemuck::bytes_of(b) || (video && c.obj == self.screen);
            if !changed || self.only_turned(c.obj, a, b) { continue; }
            for o in [a, b] {
                let pts: Vec<Vec3> = crate::scene::corners(c.lo, c.hi).into_iter().map(|p| world(o, p)).collect();
                let spread = if video && c.obj == self.screen { 1.6 } else { 0.4 };
                let all = pts.iter().flat_map(|&p| {
                    let p = if flat { Vec3::new(p.x, p.y, 0.0) } else { p };
                    let foot = if flat { p } else { p - sun * (p.z.max(0.0) / sun.z) };
                    [Vec2::new(-1.0, -1.0), Vec2::new(1.0, -1.0), Vec2::new(-1.0, 1.0), Vec2::new(1.0, 1.0)]
                        .into_iter().flat_map(move |d| [p + (d * spread).extend(0.0), foot + (d * spread).extend(0.0)])
                });
                r = union(r, screen_rect(vp, all, self.w, self.h));
            }
        }
        r
    }

    /// Record one picture into `e`; the result is in `self.ldr`. With `partial`, only what changed since the last one
    /// is drawn, if the camera and light are the same. Returns the pixels redrawn. Writes the timestamp marks 0..=7.
    pub fn render(&mut self, e: &mut CommandEncoder, queries: &QuerySet, scene: &Scene, pr: &Params, partial: bool) -> u32 {
        let style = pr.level.clamp(EVERYDAY, EVERYDAY + 2) - EVERYDAY;
        let flat = style > 0;
        let night = pr.night;
        let mut objs = scene.objects_at(pr.frame, pr.dial);
        let pressed = self.states(scene, &mut objs);
        self.upload_video(pr.video_t);
        let vp = crate::render::view_proj(&pr.cam, self.w as f32, self.h as f32, (0.0, 0.0), (0.0, 0.0));
        let sun = Vec3::new(-1.0, 0.8, 0.78).normalize();
        // the film's lights (scene.py `set_mode`); the area light as a distant one
        let (sun_e, area_e, sky) = if night {
            (Vec3::new(0.66, 0.78, 1.0) * 2.3, Vec3::new(1.0, 0.55, 0.3) * 0.2, Vec3::new(0.8, 0.88, 1.0) * 0.3)
        } else {
            (Vec3::new(1.0, 0.95, 0.88) * 3.3, Vec3::new(0.82, 0.9, 1.0) * 0.29, Vec3::new(0.8, 0.88, 1.0) * 0.5)
        };
        let slab = self.elements.iter().find(|e| e.kind == 6).unwrap();
        let (u, v) = (Vec3::new(slab.tilt.cos(), 0.0, slab.tilt.sin()), Vec3::Y);
        let hinge = Vec3::new(slab.x, slab.y, slab.z0);
        let centre = hinge + u * (slab.w * 0.5) + u.cross(v) * slab.z1;
        let v4 = |v: Vec3, w: f32| [v.x, v.y, v.z, w];
        let g = Globals {
            view_proj: vp.to_cols_array_2d(),
            v: [
                v4(pr.cam.eye, self.slabbody as f32), v4(sun, PENUMBRA), v4(sun_e, night as u32 as f32),
                v4(Vec3::new(20.0, -14.0, 18.0).normalize(), 0.0), v4(area_e, style as f32), v4(sky, self.screen as f32),
                // flat levels put the unfolded screen here
                if flat { v4(Vec3::new(slab.x + slab.w * 0.5, slab.y, 0.0), slab.r) } else { v4(centre, slab.r) },
                v4(u, slab.w * 0.5), v4(v, slab.h * 0.5), v4(self.spill, 1.0),
            ],
        };
        self.queue.write_buffer(&self.globals, 0, bytemuck::bytes_of(&g));
        self.queue.write_buffer(&self.objs, 0, bytemuck::cast_slice(&objs));
        let mats: Vec<[[f32; 4]; 2]> = scene.materials.iter().map(|m| {
            let c = if night { m.night } else { m.day };
            [[c.x, c.y, c.z, m.rough], [m.coat, if night { m.glow } else { 0.0 }, 0.0, 0.0]]
        }).collect();
        self.queue.write_buffer(&self.mats, 0, bytemuck::cast_slice(&mats));
        let (elems, grid) = self.lay_out(&objs, &pressed, night);
        self.queue.write_buffer(&self.elems, 0, bytemuck::cast_slice(&elems));
        self.queue.write_buffer(&self.grid, 0, bytemuck::cast_slice(&grid));

        let key: Vec<u32> = [pr.cam.eye, pr.cam.fwd, pr.cam.right].iter().flat_map(|v| v.to_array()).chain([pr.cam.lens]).map(f32::to_bits)
            .chain([night as u32, style]).collect();
        let full = [0, 0, self.w, self.h];
        let rect = match &self.last {
            Some(l) if partial && l.key == key => self.damage(vp, flat, &l.objs, &objs, l.video_t != pr.video_t, sun),
            _ => Some(full),
        };
        self.last = Some(Last { key, objs: objs.clone(), video_t: pr.video_t });

        for i in 0..5 { e.write_timestamp(queries, i); }
        if let Some(rect) = rect {
            let whole = rect == full;
            let ldr = self.ldr.create_view(&Default::default());
            let mut pass = e.begin_render_pass(&RenderPassDescriptor {
                label: None,
                color_attachments: &[Some(RenderPassColorAttachment {
                    view: &self.msaa, depth_slice: None, resolve_target: Some(&ldr),
                    ops: Operations { load: if whole { LoadOp::Clear(Color::TRANSPARENT) } else { LoadOp::Load }, store: StoreOp::Store },
                })],
                depth_stencil_attachment: Some(RenderPassDepthStencilAttachment { view: &self.depth, depth_ops: Some(Operations { load: if whole { LoadOp::Clear(0.0) } else { LoadOp::Load }, store: StoreOp::Store }), stencil_ops: None }),
                timestamp_writes: None, occlusion_query_set: None, multiview_mask: None,
            });
            pass.set_scissor_rect(rect[0], rect[1], rect[2] - rect[0], rect[3] - rect[1]);
            pass.set_bind_group(0, &self.bind, &[]);
            pass.set_pipeline(&self.clear);
            pass.draw(0..3, 0..1);
            pass.set_vertex_buffer(0, self.vbuf.slice(..));
            pass.set_index_buffer(self.ibuf.slice(..), IndexFormat::Uint32);
            let shows = |c: &Chunk| {
                let o = &objs[c.obj];
                if o.info[2] & 1 == 0 { return false; }
                let pts = crate::scene::corners(c.lo, c.hi).into_iter().map(|p| {
                    let p = world(o, p);
                    if !flat { p } else if c.obj == self.screen { Vec3::new(slab.x + slab.w * 0.5, slab.y, 0.0) + Vec3::new(p.x - slab.x, 0.0, 0.0) * 2.0 } else { Vec3::new(p.x, p.y, 0.0) }
                });
                (flat && c.obj == self.screen) || screen_rect(vp, pts, self.w, self.h).is_some_and(|r| overlaps(r, rect))
            };
            let draw = |pass: &mut RenderPass, c: &Chunk| {
                let base = scene.objects[c.obj].base_vertex;
                pass.draw_indexed(c.first..c.first + c.count, base, c.obj as u32..c.obj as u32 + 1);
            };
            if flat {
                pass.set_pipeline(&self.plane);
                pass.draw(0..6, 0..1);
                pass.set_pipeline(&self.mark);
                let is_mark = |c: &Chunk| {
                    let name = scene.objects[c.obj].name.as_str();
                    let mat = scene.materials[scene.objects[c.obj].mat as usize].name.as_str();
                    matches!(mat, "ink" | "mute" | "orange" | "screen") && !name.starts_with("fill")
                };
                for c in self.chunks.iter().filter(|c| is_mark(c) && shows(c)) { draw(&mut pass, c); }
            } else {
                pass.set_pipeline(&self.lit);
                for c in self.chunks.iter().filter(|c| shows(c)) { draw(&mut pass, c); }
            }
        }
        for i in 5..8 { e.write_timestamp(queries, i); }
        rect.map(|r| (r[2] - r[0]) * (r[3] - r[1])).unwrap_or(0)
    }

    /// Blit the picture to a window surface view.
    pub fn present(&self, e: &mut CommandEncoder, target: &TextureView) { self.blit(e, target, &self.present, &self.present_bind, None); }

    /// Lay another finished picture (level C's) over the one already in `target`, with weight `k`.
    pub fn present_over(&self, e: &mut CommandEncoder, target: &TextureView, other: &Texture, k: f32) {
        let view = other.create_view(&Default::default());
        let bind = self.device.create_bind_group(&BindGroupDescriptor { label: None, layout: &self.present_layout, entries: &[BindGroupEntry { binding: 0, resource: BindingResource::TextureView(&view) }] });
        self.blit(e, target, &self.over, &bind, Some(k as f64));
    }

    fn blit(&self, e: &mut CommandEncoder, target: &TextureView, pipe: &RenderPipeline, group: &BindGroup, k: Option<f64>) {
        let mut pass = e.begin_render_pass(&RenderPassDescriptor {
            label: None,
            color_attachments: &[Some(RenderPassColorAttachment { view: target, depth_slice: None, resolve_target: None, ops: Operations { load: if k.is_some() { LoadOp::Load } else { LoadOp::Clear(Color::BLACK) }, store: StoreOp::Store } })],
            depth_stencil_attachment: None, timestamp_writes: None, occlusion_query_set: None, multiview_mask: None,
        });
        pass.set_pipeline(pipe);
        pass.set_bind_group(0, &self.bind, &[]);
        pass.set_bind_group(1, group, &[]);
        if let Some(k) = k { pass.set_blend_constant(Color { r: k, g: k, b: k, a: k }); }
        pass.draw(0..3, 0..1);
    }
}
