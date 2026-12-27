//! The passes, on raw wgpu (the device Bevy made). One `Renderer` per level and size.
use crate::scene::{corners, ortho_fit, seen_box, Cam, ObjData, Scene};
use bevy::math::{Mat4, Vec3, Vec4};
use std::borrow::Cow;
use wgpu::util::DeviceExt;
use wgpu::*;

pub const LEVELS: [&str; 3] = ["A", "B", "C"];
pub const SETTLE_SAMPLES: u32 = 256;
/// Timestamp marks: start, shadows, height map, depth prepass, visibility+blur, shading, depth of field, tonemap.
pub const MARKS: [&str; 7] = ["shadow maps", "height map", "depth prepass", "visibility+blur", "shading", "depth of field", "tonemap"];
const HDR: TextureFormat = TextureFormat::Rgba16Float;
const DEPTH: TextureFormat = TextureFormat::Depth32Float;
const LO: Vec3 = Vec3::new(-17.0, -10.5, -0.3);
const HI: Vec3 = Vec3::new(17.0, 10.5, 3.4);
const HMAP: (u32, u32) = (2720, 1680); // the film's height grid, 0.0125 units a texel
// scene.py: VS, VG (picture brightness, strength of the light it casts)
const VIDEO_SHOW: f32 = 1.0;
const VIDEO_CAST: f32 = 12.0;
const VIDEO_SIZE: (u32, u32) = (256, 144);

#[derive(Clone, Copy)]
pub struct Params {
    pub cam: Cam,
    pub frame: f32,
    pub dial: Option<f32>,
    pub level: u32,
    pub night: bool,
    pub video_light: bool,
    pub video_t: f32,
    pub dof: bool,
    /// Level C: index of this sample.
    pub sample: u32,
    /// Level C: leave the video out of the accumulation and add it in one pass on top, so it can play.
    pub split_video: bool,
    /// Level C: weight of the settled picture against the level-B preview (1 = settled only).
    pub settle_mix: f32,
    /// Keep shadow and height maps while nothing that casts them changed.
    pub cache: bool,
}

#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
struct Globals {
    mats: [[[f32; 4]; 4]; 6], // view, inverse view, sun, area, sky, top
    eye: [f32; 4],
    sun_dir: [f32; 4],
    sun_e: [f32; 4],
    area_c: [f32; 4],
    area_u: [f32; 4],
    area_v: [f32; 4],
    area_l: [f32; 4],
    sky_l: [f32; 4],
    sky_dir: [f32; 4],
    area_pt: [f32; 4],
    hmap: [f32; 4],
    size: [f32; 4],
    misc: [u32; 4],
    screen: [f32; 4],
    scr: [[f32; 4]; 4],
    dof: [f32; 4],
    tiles: [[[f32; 4]; 5]; 8],
}

struct Lights { sun_l: Vec3, sun_e: Vec3, area_c: Vec3, area_u: Vec3, area_v: Vec3, area_l: Vec3, sky_l: Vec3 }
/// The film's lights (scene.py `set_mode`).
fn lights(night: bool) -> Lights {
    let (sun_w, sun_c, area_w, area_c, sky_s) = if night {
        (2.3, Vec3::new(0.66, 0.78, 1.0), 900.0, Vec3::new(1.0, 0.55, 0.3), 0.3)
    } else {
        (3.3, Vec3::new(1.0, 0.95, 0.88), 1300.0, Vec3::new(0.82, 0.9, 1.0), 0.5)
    };
    let c = Vec3::new(20.0, -14.0, 18.0);
    let fwd = (-c).normalize();
    let right = fwd.cross(Vec3::Z).normalize();
    Lights {
        sun_l: Vec3::new(-1.0, 0.8, 0.78).normalize(), sun_e: sun_c * sun_w,
        area_c: c, area_u: right * 8.0, area_v: right.cross(fwd) * 8.0, area_l: area_c * (area_w / (std::f32::consts::PI * 256.0)),
        sky_l: Vec3::new(0.8, 0.88, 1.0) * sky_s,
    }
}

/// The same moving picture as scene.py's `picture`.
pub fn video_picture(t: f32) -> Vec<[f32; 4]> {
    let (w, h) = VIDEO_SIZE;
    let blobs = [([1.0, 0.32, 0.04], [0.9, 1.3, 0.0, 1.0]), ([0.03, 0.7, 0.95], [1.4, 0.8, 2.0, 3.0]), ([0.85, 0.06, 0.55], [0.6, 1.1, 4.0, 5.0])];
    let pos: Vec<([f32; 3], f32, f32)> = blobs.iter().map(|(c, p): &([f32; 3], [f32; 4])| (*c, 0.5 + 0.34 * (t * p[0] + p[2]).sin(), 0.5 + 0.3 * (t * p[1] + p[3]).cos())).collect();
    let mut out = Vec::with_capacity((w * h) as usize);
    for j in 0..h {
        for i in 0..w {
            let (u, v) = ((i as f32 + 0.5) / w as f32, (j as f32 + 0.5) / h as f32);
            let mut col = [0.1, 0.12, 0.3f32];
            for (c, x, y) in &pos {
                let dx = (u - x) * 16.0 / 9.0;
                let g = (-(dx * dx + (v - y) * (v - y)) / 0.2).exp();
                for k in 0..3 { col[k] = col[k] * (1.0 - g) + c[k] * g; }
            }
            out.push([col[0], col[1], col[2], 1.0]);
        }
    }
    out
}

fn halton(mut i: u32, b: u32) -> f32 {
    let (mut f, mut r) = (1.0, 0.0);
    while i > 0 { f /= b as f32; r += f * (i % b) as f32; i /= b; }
    r
}
fn disk(a: f32, b: f32) -> (f32, f32) { let r = a.sqrt(); let t = b * std::f32::consts::TAU; (r * t.cos(), r * t.sin()) }
fn v4(v: Vec3, w: f32) -> [f32; 4] { [v.x, v.y, v.z, w] }
/// World-space depth extent of an orthographic matrix.
fn depth_extent(m: Mat4) -> f32 { 1.0 / m.row(2).truncate().length() }

/// Reverse-depth perspective (depth = near / distance). `jitter` in pixels, `lens` = offset of the eye on the aperture.
pub fn view_proj(c: &Cam, w: f32, h: f32, jitter: (f32, f32), lens: (f32, f32)) -> Mat4 {
    let sx = 2.0 * c.lens / 36.0;
    let sy = sx * w / h;
    let proj = Mat4::from_cols(
        Vec4::new(sx, 0.0, sx * lens.0 / c.focus + jitter.0 * 2.0 / w, -sx * lens.0),
        Vec4::new(0.0, sy, sy * lens.1 / c.focus + jitter.1 * 2.0 / h, -sy * lens.1),
        Vec4::new(0.0, 0.0, 0.0, 0.1),
        Vec4::new(0.0, 0.0, 1.0, 0.0),
    ).transpose();
    // the shear terms already hold the eye offset, so the view matrix stays at the lens centre
    let view = Mat4::from_cols(c.right.extend(-c.right.dot(c.eye)), c.up.extend(-c.up.dot(c.eye)), c.fwd.extend(-c.fwd.dot(c.eye)), Vec4::W).transpose();
    proj * view
}
/// Aperture radius in scene units (film's lens in mm, f-stop).
fn lens_radius(c: &Cam) -> f32 { if c.fstop > 0.0 { c.lens * 1e-3 / (2.0 * c.fstop) } else { 0.0 } }

/// Perspective from a point of the area light, framing only what is seen.
fn area_view_proj(eye: Vec3, seen: (Vec3, Vec3)) -> Mat4 {
    let f = (-eye).normalize();
    let r = f.cross(Vec3::Z).normalize();
    let u = r.cross(f);
    let view = Mat4::from_cols(r.extend(-r.dot(eye)), u.extend(-u.dot(eye)), (-f).extend(f.dot(eye)), Vec4::W).transpose();
    let (mut l, mut h) = ((f32::MAX, f32::MAX), (f32::MIN, f32::MIN));
    for p in corners(seen.0, seen.1) {
        let q = view.transform_point3(p);
        let (x, y) = (q.x / -q.z, q.y / -q.z);
        l = (l.0.min(x), l.1.min(y));
        h = (h.0.max(x), h.1.max(y));
    }
    let (near, far) = (20.0, 60.0);
    let proj = Mat4::from_cols(
        Vec4::new(2.0 / (h.0 - l.0), 0.0, 0.0, 0.0), Vec4::new(0.0, 2.0 / (h.1 - l.1), 0.0, 0.0),
        Vec4::new((h.0 + l.0) / (h.0 - l.0), (h.1 + l.1) / (h.1 - l.1), far / (near - far), -1.0), Vec4::new(0.0, 0.0, near * far / (near - far), 0.0),
    );
    proj * view
}

struct Tex { view: TextureView, tex: Texture }
fn tex(d: &Device, w: u32, h: u32, f: TextureFormat, usage: TextureUsages, samples: u32) -> Tex {
    let tex = d.create_texture(&TextureDescriptor {
        label: None, size: Extent3d { width: w, height: h, depth_or_array_layers: 1 }, mip_level_count: 1, sample_count: samples,
        dimension: TextureDimension::D2, format: f, usage, view_formats: &[],
    });
    Tex { view: tex.create_view(&Default::default()), tex }
}

struct Pipes {
    shadow: [RenderPipeline; 3],
    top: RenderPipeline,
    pre: RenderPipeline,
    a: RenderPipeline,
    b: RenderPipeline,
    c: RenderPipeline,
    accum: RenderPipeline,
    video: RenderPipeline,
    dof_down: RenderPipeline,
    dof_gather: RenderPipeline,
    dof_up: RenderPipeline,
    tonemap: RenderPipeline,
    present: RenderPipeline,
    clear: RenderPipeline,
    vis: ComputePipeline,
    blur_x: ComputePipeline,
    blur_y: ComputePipeline,
}
struct Binds {
    g: BindGroup,
    sh: BindGroup,
    hf: BindGroup,
    vis: BindGroup,
    blur_x: BindGroup,
    blur_y: BindGroup,
    b: BindGroup,
    copy_c: BindGroup,
    video: BindGroup,
    dof_down: BindGroup,
    dof_gather: BindGroup,
    dof_up: BindGroup,
    tone_hdr: BindGroup,
    tone_dof: BindGroup,
    tone_c: BindGroup,
    tone_cv: BindGroup,
    present: BindGroup,
    g_top: BindGroup,
    sh_top: BindGroup,
}

pub struct Renderer {
    pub w: u32,
    pub h: u32,
    level: u32,
    device: Device,
    queue: Queue,
    p: Pipes,
    b: Binds,
    vbuf: Buffer,
    ibuf: Buffer,
    globals: Buffer,
    objs: Buffer,
    mats: Buffer,
    video: Tex,
    video_t: f32,
    sun: Tex,
    /// The sun over the whole board, for the height map's light: that must not depend on the camera.
    sun_top: Tex,
    globals_top: Buffer,
    /// Each object's box in its own space.
    bounds: Vec<(Vec3, Vec3)>,
    top: Option<Top>,
    area: Tex,
    sky: Tex,
    height: Tex,
    lit: Tex,
    hdepth: Tex,
    gdepth: Tex,
    gnormal: Tex,
    galbedo: Tex,
    msaa: Tex,
    msaa_depth: Tex,
    hdr: Tex,
    c_rt: Tex,
    c_depth: Tex,
    accum: Tex,
    with_video: Tex,
    half: Tex,
    half_blur: Tex,
    dof_out: Tex,
    pub ldr: Tex2,
    maps_key: Option<MapsKey>,
    pub queries: QuerySet,
}
/// What the shadow maps depend on: level, frame, dial, night, video time, camera eye and direction.
type MapsKey = (u32, u32, u32, bool, u32, [u32; 3], [u32; 3]);
/// What the height map of level B holds. It does not depend on the camera.
struct Top { night: bool, video: Option<u32>, objs: Vec<ObjData> }
/// A rectangle of the height map in texels: x0, y0, x1, y1.
type Rect = [u32; 4];
/// The finished picture (sRGB encoded).
pub struct Tex2 { pub tex: Texture }

impl Renderer {
    pub fn new(device: &Device, queue: &Queue, scene: &Scene, w: u32, h: u32, level: u32, surface: TextureFormat) -> Renderer {
        let d = device;
        let module = d.create_shader_module(ShaderModuleDescriptor { label: None, source: ShaderSource::Wgsl(Cow::Borrowed(include_str!("shader.wgsl"))) });
        let all = ShaderStages::VERTEX | ShaderStages::FRAGMENT | ShaderStages::COMPUTE;
        let fc = ShaderStages::FRAGMENT | ShaderStages::COMPUTE;
        let entry = |binding, visibility, ty| BindGroupLayoutEntry { binding, visibility, ty, count: None };
        let buf = |ty| BindingType::Buffer { ty, has_dynamic_offset: false, min_binding_size: None };
        let tx = |sample_type| BindingType::Texture { sample_type, view_dimension: TextureViewDimension::D2, multisampled: false };
        let float = tx(TextureSampleType::Float { filterable: true });
        let depth = tx(TextureSampleType::Depth);
        let storage = BindingType::StorageTexture { access: StorageTextureAccess::WriteOnly, format: HDR, view_dimension: TextureViewDimension::D2 };
        let layout = |entries: &[BindGroupLayoutEntry]| d.create_bind_group_layout(&BindGroupLayoutDescriptor { label: None, entries });
        let l_g = layout(&[
            entry(0, all, buf(BufferBindingType::Uniform)),
            entry(1, all, buf(BufferBindingType::Storage { read_only: true })),
            entry(2, all, buf(BufferBindingType::Storage { read_only: true })),
            entry(3, fc, float),
            entry(4, fc, BindingType::Sampler(SamplerBindingType::Filtering)),
        ]);
        let l_sh = layout(&[entry(0, fc, depth), entry(1, fc, depth), entry(2, fc, depth), entry(3, fc, BindingType::Sampler(SamplerBindingType::Comparison))]);
        let l_hf = layout(&[entry(0, fc, float), entry(1, fc, float)]);
        let ss = [entry(0, fc, float), entry(1, fc, float), entry(2, fc, depth), entry(3, fc, float), entry(4, fc, float)];
        let l_ss = layout(&ss);
        let l_ssc = layout(&[ss[0], ss[1], ss[2], ss[3], ss[4], entry(5, ShaderStages::COMPUTE, storage), entry(6, ShaderStages::COMPUTE, storage)]);
        let pl = |groups: &[Option<&BindGroupLayout>]| d.create_pipeline_layout(&PipelineLayoutDescriptor { label: None, bind_group_layouts: groups, immediate_size: 0 });
        let p_g = pl(&[Some(&l_g)]);
        let p_sh = pl(&[Some(&l_g), Some(&l_sh)]);
        let p_b = pl(&[Some(&l_g), Some(&l_sh), Some(&l_hf), Some(&l_ss)]);
        let p_c = pl(&[Some(&l_g), Some(&l_sh), Some(&l_hf)]);
        let p_full = pl(&[Some(&l_g), None, None, Some(&l_ss)]);
        let p_comp = pl(&[Some(&l_g), Some(&l_sh), Some(&l_hf), Some(&l_ssc)]);

        let attrs = vertex_attr_array![0 => Float32x3, 1 => Float32x3, 2 => Float32x4];
        let vlayout = [Some(VertexBufferLayout { array_stride: 40, step_mode: VertexStepMode::Vertex, attributes: &attrs })];
        let ds = |compare, write, bias| Some(DepthStencilState { format: DEPTH, depth_write_enabled: Some(write), depth_compare: Some(compare), stencil: Default::default(), bias });
        let pipe = |layout: &PipelineLayout, vs: &str, fs: Option<&str>, targets: &[TextureFormat], depth: Option<DepthStencilState>, samples: u32, blend: Option<BlendState>| {
            let t: Vec<Option<ColorTargetState>> = targets.iter().map(|f| Some(ColorTargetState { format: *f, blend, write_mask: ColorWrites::ALL })).collect();
            let full = vs == "vs_full" || vs == "vs_clear";
            d.create_render_pipeline(&RenderPipelineDescriptor {
                label: fs, layout: Some(layout),
                vertex: VertexState { module: &module, entry_point: Some(vs), compilation_options: Default::default(), buffers: if full { &[] } else { &vlayout } },
                primitive: PrimitiveState::default(),
                depth_stencil: depth,
                multisample: MultisampleState { count: samples, ..Default::default() },
                fragment: fs.map(|fs| FragmentState { module: &module, entry_point: Some(fs), compilation_options: Default::default(), targets: &t }),
                multiview_mask: None, cache: None,
            })
        };
        let slope = DepthBiasState { constant: 2, slope_scale: 1.5, clamp: 0.0 };
        let shadow = ["vs_sun", "vs_area", "vs_sky"].map(|vs| pipe(&p_g, vs, None, &[], ds(CompareFunction::Less, true, slope), 1, None));
        let none = DepthBiasState::default();
        let blend = BlendState {
            color: BlendComponent { src_factor: BlendFactor::Constant, dst_factor: BlendFactor::OneMinusConstant, operation: BlendOperation::Add },
            alpha: BlendComponent { src_factor: BlendFactor::Constant, dst_factor: BlendFactor::OneMinusConstant, operation: BlendOperation::Add },
        };
        let full = |fs: &str, format: TextureFormat| pipe(&p_full, "vs_full", Some(fs), &[format], None, 1, None);
        let compute = |e: &str| d.create_compute_pipeline(&ComputePipelineDescriptor { label: Some(e), layout: Some(&p_comp), module: &module, entry_point: Some(e), compilation_options: Default::default(), cache: None });
        let p = Pipes {
            shadow,
            top: pipe(&p_sh, "vs_top", Some("fs_top"), &[TextureFormat::R32Float, HDR], ds(CompareFunction::Less, true, none), 1, None),
            pre: pipe(&p_g, "vs_main", Some("fs_pre"), &[HDR, HDR], ds(CompareFunction::Greater, true, none), 1, None),
            a: pipe(&p_sh, "vs_main", Some("fs_a"), &[HDR], ds(CompareFunction::Greater, true, none), 4, None),
            b: pipe(&p_b, "vs_main", Some("fs_b"), &[HDR], ds(CompareFunction::Greater, true, none), 4, None),
            c: pipe(&p_c, "vs_main", Some("fs_c"), &[HDR], ds(CompareFunction::Greater, true, none), 1, None),
            accum: pipe(&p_full, "vs_full", Some("fs_copy"), &[TextureFormat::Rgba32Float], None, 1, Some(blend)),
            video: full("fs_video", HDR),
            dof_down: full("fs_dof_down", HDR),
            dof_gather: full("fs_dof_gather", HDR),
            dof_up: full("fs_dof_up", HDR),
            tonemap: full("fs_tonemap", TextureFormat::Rgba8Unorm),
            present: full("fs_present", surface),
            clear: pipe(&p_g, "vs_clear", Some("fs_clear"), &[TextureFormat::R32Float, HDR], ds(CompareFunction::Always, true, none), 1, None),
            vis: compute("cs_vis"),
            blur_x: compute("cs_blur_x"),
            blur_y: compute("cs_blur_y"),
        };

        use TextureUsages as U;
        let rt = U::RENDER_ATTACHMENT | U::TEXTURE_BINDING;
        let st = U::STORAGE_BINDING | U::TEXTURE_BINDING;
        // buffers a level does not use are 1x1, so that VRAM reflects the level
        let sized = |need: bool, w: u32, h: u32| if need { (w, h) } else { (1, 1) };
        let mk = |need: bool, w: u32, h: u32, f, u, s| { let (w, h) = sized(need, w, h); tex(d, w, h, f, u, s) };
        let ge1 = level >= 1;
        let c = level == 2;
        let video = tex(d, VIDEO_SIZE.0, VIDEO_SIZE.1, TextureFormat::Rgba32Float, U::TEXTURE_BINDING | U::COPY_DST, 1);
        let sun = tex(d, 4096, 4096, DEPTH, rt, 1);
        let sun_top = mk(ge1, 4096, 4096, DEPTH, rt, 1);
        let area = mk(ge1, 2048, 2048, DEPTH, rt, 1);
        let sky = mk(c, 2048, 2048, DEPTH, rt, 1);
        let height = mk(ge1, HMAP.0, HMAP.1, TextureFormat::R32Float, rt, 1);
        let lit = mk(ge1, HMAP.0, HMAP.1, HDR, rt, 1);
        let hdepth = mk(ge1, HMAP.0, HMAP.1, DEPTH, rt, 1);
        let gdepth = mk(true, w, h, DEPTH, rt, 1);
        let gnormal = mk(true, w, h, HDR, rt, 1);
        let galbedo = mk(true, w, h, HDR, rt, 1);
        let msaa = tex(d, w, h, HDR, U::RENDER_ATTACHMENT, 4);
        let msaa_depth = tex(d, w, h, DEPTH, U::RENDER_ATTACHMENT, 4);
        let hdr = tex(d, w, h, HDR, rt, 1);
        let c_rt = mk(c, w, h, HDR, rt, 1);
        let c_depth = mk(c, w, h, DEPTH, rt, 1);
        let accum = mk(c, w, h, TextureFormat::Rgba32Float, rt, 1);
        let with_video = mk(c, w, h, HDR, rt, 1);
        let vis_a = mk(ge1, w, h, HDR, st, 1);
        let ind_a = mk(ge1, w, h, HDR, st, 1);
        let vis_b = mk(ge1, w, h, HDR, st, 1);
        let ind_b = mk(ge1, w, h, HDR, st, 1);
        let dummy = tex(d, 1, 1, HDR, rt, 1);
        let half = mk(true, w / 2, h / 2, HDR, rt, 1);
        let half_blur = mk(true, w / 2, h / 2, HDR, rt, 1);
        let dof_out = mk(true, w, h, HDR, rt, 1);
        let ldr = tex(d, w, h, TextureFormat::Rgba8Unorm, rt | U::COPY_SRC, 1);

        let vbuf = d.create_buffer_init(&util::BufferInitDescriptor { label: None, contents: &scene.vertices, usage: BufferUsages::VERTEX });
        let ibuf = d.create_buffer_init(&util::BufferInitDescriptor { label: None, contents: &scene.indices, usage: BufferUsages::INDEX });
        let buffer = |size: u64, usage| d.create_buffer(&BufferDescriptor { label: None, size, usage: usage | BufferUsages::COPY_DST, mapped_at_creation: false });
        let globals = buffer(std::mem::size_of::<Globals>() as u64, BufferUsages::UNIFORM);
        let globals_top = buffer(std::mem::size_of::<Globals>() as u64, BufferUsages::UNIFORM);
        let objs = buffer((scene.objects.len() * std::mem::size_of::<ObjData>()) as u64, BufferUsages::STORAGE);
        let mats = buffer((scene.materials.len() * 32) as u64, BufferUsages::STORAGE);
        let lin = d.create_sampler(&SamplerDescriptor { mag_filter: FilterMode::Linear, min_filter: FilterMode::Linear, ..Default::default() });
        let cmp = d.create_sampler(&SamplerDescriptor { mag_filter: FilterMode::Linear, min_filter: FilterMode::Linear, compare: Some(CompareFunction::LessEqual), ..Default::default() });

        let group = |l: &BindGroupLayout, res: Vec<BindingResource>| {
            let entries: Vec<BindGroupEntry> = res.into_iter().enumerate().map(|(i, resource)| BindGroupEntry { binding: i as u32, resource }).collect();
            d.create_bind_group(&BindGroupDescriptor { label: None, layout: l, entries: &entries })
        };
        // (binding arrays borrow the views, so every group is spelled out)
        let ssf = |a: &Tex, b: &Tex| group(&l_ss, vec![t(a), t(b), t(&gdepth), t(&gnormal), t(&galbedo)]);
        let ssc = |a: &Tex, b: &Tex, o0: &Tex, o1: &Tex| group(&l_ssc, vec![t(a), t(b), t(&gdepth), t(&gnormal), t(&galbedo), t(o0), t(o1)]);
        let b = Binds {
            g: group(&l_g, vec![globals.as_entire_binding(), objs.as_entire_binding(), mats.as_entire_binding(), t(&video), BindingResource::Sampler(&lin)]),
            sh: group(&l_sh, vec![t(&sun), t(&area), t(&sky), BindingResource::Sampler(&cmp)]),
            hf: group(&l_hf, vec![t(&height), t(&lit)]),
            vis: ssc(&dummy, &dummy, &vis_a, &ind_a),
            blur_x: ssc(&vis_a, &ind_a, &vis_b, &ind_b),
            blur_y: ssc(&vis_b, &ind_b, &vis_a, &ind_a),
            b: ssf(&vis_a, &ind_a),
            copy_c: ssf(&c_rt, &dummy),
            video: ssf(&accum, &dummy),
            dof_down: ssf(&hdr, &dummy),
            dof_gather: ssf(&half, &dummy),
            dof_up: ssf(&hdr, &half_blur),
            tone_hdr: ssf(&hdr, &dummy),
            tone_dof: ssf(&dof_out, &dummy),
            tone_c: ssf(&accum, &hdr),
            tone_cv: ssf(&with_video, &hdr),
            present: ssf(&ldr, &dummy),
            g_top: group(&l_g, vec![globals_top.as_entire_binding(), objs.as_entire_binding(), mats.as_entire_binding(), t(&video), BindingResource::Sampler(&lin)]),
            sh_top: group(&l_sh, vec![t(&sun_top), t(&area), t(&sky), BindingResource::Sampler(&cmp)]),
        };
        let queries = d.create_query_set(&QuerySetDescriptor { label: None, ty: QueryType::Timestamp, count: MARKS.len() as u32 + 1 });
        Renderer {
            w, h, level, device: d.clone(), queue: queue.clone(), p, b, vbuf, ibuf, globals, objs, mats, video, video_t: f32::NAN,
            sun, area, sky, height, lit, hdepth, gdepth, gnormal, galbedo, msaa, msaa_depth, hdr, c_rt, c_depth, accum, with_video,
            half, half_blur, dof_out, ldr: Tex2 { tex: ldr.tex }, maps_key: None, queries, sun_top, globals_top, bounds: bounds(scene), top: None,
        }
    }

    /// The uniforms of one frame (on level C: of one sample, with the jittered light in the extra values).
    fn globals_for(&self, scene: &Scene, objs: &[ObjData], pr: &Params, level: u32) -> (Globals, Mat4, Mat4, Vec3, Mat4) {
        // ---- the video picture in the world
        let l = lights(pr.night);
        let (w, h) = (self.w as f32, self.h as f32);
        let si = scene.objects.iter().position(|o| o.name == "screen").unwrap();
        let so = &scene.objects[si];
        let (mut hw, mut hh) = (0.0f32, 0.0f32);
        for k in 0..so.index_count {
            let at = (so.first_index + k) as usize * 4;
            let idx = u32::from_le_bytes(scene.indices[at..at + 4].try_into().unwrap()) as usize + so.base_vertex as usize;
            let f = |o: usize| f32::from_le_bytes(scene.vertices[idx * 40 + o..idx * 40 + o + 4].try_into().unwrap());
            hw = hw.max(f(0).abs());
            hh = hh.max(f(4).abs());
        }
        let m = objs[si].rows;
        let world = |x: f32, y: f32| { let f = |r: [f32; 4]| r[0] * x + r[1] * y + r[3]; Vec3::new(f(m[0]), f(m[1]), f(m[2])) };
        let corner = world(-hw, -hh);
        let (su, sv) = (world(hw, -hh) - corner, world(-hw, hh) - corner);
        let sn = su.cross(sv).normalize();
        let pic = video_picture(pr.video_t);
        let mut tiles = [[[0.0f32; 4]; 5]; 8];
        for (t, tile) in tiles.iter_mut().enumerate() {
            let (i, j) = (t % 4, t / 4);
            let pt = |a: usize, b: usize| v4(corner + su * (a as f32 / 4.0) + sv * (b as f32 / 2.0), 0.0);
            let mut c = Vec3::ZERO;
            let (tw, th) = (VIDEO_SIZE.0 as usize / 4, VIDEO_SIZE.1 as usize / 2);
            for y in j * th..(j + 1) * th {
                for x in i * tw..(i + 1) * tw {
                    let p = pic[y * VIDEO_SIZE.0 as usize + x];
                    c += Vec3::new(p[0], p[1], p[2]);
                }
            }
            *tile = [pt(i, j), pt(i + 1, j), pt(i + 1, j + 1), pt(i, j + 1), v4(c / (tw * th) as f32 * VIDEO_CAST, 0.0)];
        }

        // ---- cameras and light matrices (jittered per sample on level C)
        let s = pr.sample;
        let cam = pr.cam;
        let radius = if pr.dof { lens_radius(&cam) } else { 0.0 };
        let (jitter, lens) = if level == 2 {
            let (dx, dy) = disk(halton(s + 1, 5), halton(s + 1, 7));
            ((halton(s + 1, 2) - 0.5, halton(s + 1, 3) - 0.5), (dx * radius, dy * radius))
        } else {
            ((0.0, 0.0), (0.0, 0.0))
        };
        let vp = view_proj(&cam, w, h, jitter, lens);
        let vp_centre = view_proj(&cam, w, h, (0.0, 0.0), (0.0, 0.0));
        let tan_sun = (8.0f32).to_radians().tan();
        let seen = seen_box(&cam, w / h, (LO, HI));
        let sun_vp0 = ortho_fit(l.sun_l, seen, (LO, HI));
        let (sun_l, sun_vp, area_pt, sky_dir) = if level == 2 {
            // a direction uniform in the sun's cone, a point on the area light, a direction on the sky's hemisphere
            let (a, b) = (halton(s + 1, 11), halton(s + 1, 13));
            let cos = 1.0 - a * (1.0 - (8.0f32).to_radians().cos());
            let sin = (1.0 - cos * cos).sqrt();
            let phi = b * std::f32::consts::TAU;
            let x = Vec3::Z.cross(l.sun_l).normalize();
            let y = l.sun_l.cross(x);
            let sl = (l.sun_l * cos + (x * phi.cos() + y * phi.sin()) * sin).normalize();
            let ap = l.area_c + l.area_u * (halton(s + 1, 17) * 2.0 - 1.0) + l.area_v * (halton(s + 1, 19) * 2.0 - 1.0);
            let z = halton(s + 1, 23).max(0.06);
            let r = (1.0 - z * z).sqrt();
            let phi = halton(s + 1, 29) * std::f32::consts::TAU;
            (sl, ortho_fit(sl, seen, (LO, HI)), ap, Vec3::new(r * phi.cos(), r * phi.sin(), z))
        } else {
            (l.sun_l, sun_vp0, l.area_c, Vec3::Z)
        };
        let area_vp = area_view_proj(area_pt, seen);
        let sky_vp = ortho_fit(sky_dir, seen, (LO, HI));
        let top_vp = ortho_fit(Vec3::Z, (LO, HI), (LO, HI));
        let focal_px = w * cam.lens / 36.0;
        let coc_px = radius * focal_px / cam.focus;
        let g = Globals {
            mats: [vp, vp.inverse(), sun_vp0, area_view_proj(l.area_c, seen), sky_vp, top_vp].map(|m| m.to_cols_array_2d()),
            eye: v4(cam.eye + cam.right * lens.0 + cam.up * lens.1, 0.0),
            sun_dir: v4(l.sun_l, tan_sun),
            sun_e: v4(l.sun_e, depth_extent(sun_vp0)),
            area_c: v4(l.area_c, 0.0), area_u: v4(l.area_u, 0.0), area_v: v4(l.area_v, 0.0), area_l: v4(l.area_l, 0.0),
            sky_l: v4(l.sky_l, 0.0),
            sky_dir: v4(sky_dir, BOUNCE),
            area_pt: v4(area_pt, 0.0),
            hmap: [LO.x, LO.y, HI.x - LO.x, HI.y - LO.y],
            size: [w, h, 1.0 / w, 1.0 / h],
            misc: [level, s, pr.video_light as u32, (level == 2 && pr.split_video) as u32],
            screen: [hw, hh, VIDEO_SHOW, 0.0],
            scr: [v4(corner, 0.0), v4(su, 0.0), v4(sv, 0.0), v4(sn, VIDEO_CAST / VIDEO_SHOW)],
            dof: [cam.focus, coc_px, pr.settle_mix, 0.0],
            tiles,
        };

        (g, vp_centre, sun_vp, sun_l, area_vp)
    }

    fn draw(&self, pass: &mut RenderPass, objs: &[ObjData], scene: &Scene, skip: &[&str]) {
        pass.set_vertex_buffer(0, self.vbuf.slice(..));
        pass.set_index_buffer(self.ibuf.slice(..), IndexFormat::Uint32);
        for (i, o) in scene.objects.iter().enumerate() {
            if objs[i].info[2] == 0 || skip.contains(&o.name.as_str()) { continue; }
            pass.draw_indexed(o.first_index..o.first_index + o.index_count, o.base_vertex, i as u32..i as u32 + 1);
        }
    }

    fn depth_pass(&self, e: &mut CommandEncoder, target: &Tex, pipe: &RenderPipeline, g: &BindGroup, objs: &[ObjData], scene: &Scene) {
        let mut pass = e.begin_render_pass(&RenderPassDescriptor {
            label: None, color_attachments: &[], depth_stencil_attachment: Some(attach_depth(&target.view, 1.0)),
            timestamp_writes: None, occlusion_query_set: None, multiview_mask: None,
        });
        pass.set_pipeline(pipe);
        pass.set_bind_group(0, g, &[]);
        self.draw(&mut pass, objs, scene, &[]);
    }

    fn full(&self, e: &mut CommandEncoder, target: &TextureView, pipe: &RenderPipeline, bind: &BindGroup, blend: Option<f64>) {
        let load = if blend.is_some() { LoadOp::Load } else { LoadOp::Clear(Color::BLACK) };
        let mut pass = e.begin_render_pass(&RenderPassDescriptor {
            label: None, color_attachments: &[attach(target, load)], depth_stencil_attachment: None,
            timestamp_writes: None, occlusion_query_set: None, multiview_mask: None,
        });
        pass.set_pipeline(pipe);
        pass.set_bind_group(0, &self.b.g, &[]);
        pass.set_bind_group(3, bind, &[]);
        if let Some(k) = blend { pass.set_blend_constant(Color { r: k, g: k, b: k, a: k }); }
        pass.draw(0..3, 0..1);
    }

    /// Blit the finished picture to a window surface view.
    pub fn present(&self, e: &mut CommandEncoder, target: &TextureView) { self.full(e, target, &self.p.present, &self.b.present, None); }

    /// Record one frame into `e`; the result is in `self.ldr`. Writes the timestamp marks 0..=7.
    pub fn render(&mut self, e: &mut CommandEncoder, scene: &Scene, pr: &Params) {
        let level = pr.level.min(self.level);
        let objs = scene.objects_at(pr.frame, pr.dial);
        self.queue.write_buffer(&self.objs, 0, bytemuck::cast_slice(&objs));
        let mats: Vec<[[f32; 4]; 2]> = scene.materials.iter().map(|m| {
            let c = if pr.night { m.night } else { m.day };
            [v4(c, m.rough), [m.coat, if pr.night { m.glow } else { 0.0 }, 0.0, 0.0]]
        }).collect();
        self.queue.write_buffer(&self.mats, 0, bytemuck::cast_slice(&mats));
        self.upload_video(pr.video_t);

        let s = pr.sample;
        let (mut g, vp_centre, sun_vp, sun_l, area_vp) = self.globals_for(scene, &objs, pr, level);
        let radius = if pr.dof { lens_radius(&pr.cam) } else { 0.0 };
        let tan_sun = g.sun_dir[3];

        let key = (level, pr.frame.to_bits(), pr.dial.unwrap_or(-1.0).to_bits(), pr.night, if pr.video_light { pr.video_t.to_bits() } else { 0 }, pr.cam.eye.to_array().map(f32::to_bits), pr.cam.fwd.to_array().map(f32::to_bits));
        let fresh = !pr.cache || self.maps_key != Some(key);
        e.write_timestamp(&self.queries, 0);
        // The height map is lit with the unjittered sun, so it needs its own submission when the sun is jittered.
        if level == 2 && (s == 0 || self.maps_key != Some(key)) {
            let jittered = g.mats[0];
            g.mats[0] = vp_centre.to_cols_array_2d();
            self.queue.write_buffer(&self.globals, 0, bytemuck::bytes_of(&g));
            g.mats[0] = jittered;
            let mut first = self.device.create_command_encoder(&Default::default());
            self.depth_pass(&mut first, &self.sun, &self.p.shadow[0], &self.b.g, &objs, scene);
            self.depth_pass(&mut first, &self.area, &self.p.shadow[1], &self.b.g, &objs, scene);
            self.top_pass(&mut first, &self.b.g, &self.b.sh, None, &objs, scene);
            self.top = None; // C lights the map with its own sun map
            if pr.split_video { self.prepass(&mut first, &objs, scene); }
            self.queue.submit([first.finish()]);
        }
        if level == 2 {
            // the sample itself sees the jittered light
            g.mats[2] = sun_vp.to_cols_array_2d();
            g.mats[3] = area_vp.to_cols_array_2d();
            g.sun_dir = v4(sun_l, tan_sun);
            // the G-buffer used to add the video back is not jittered
            g.mats[1] = vp_centre.inverse().to_cols_array_2d();
        }
        self.queue.write_buffer(&self.globals, 0, bytemuck::bytes_of(&g));

        // 1. shadow maps
        if level == 2 {
            self.depth_pass(e, &self.sun, &self.p.shadow[0], &self.b.g, &objs, scene);
            self.depth_pass(e, &self.area, &self.p.shadow[1], &self.b.g, &objs, scene);
            self.depth_pass(e, &self.sky, &self.p.shadow[2], &self.b.g, &objs, scene);
        } else if fresh {
            self.depth_pass(e, &self.sun, &self.p.shadow[0], &self.b.g, &objs, scene);
            if level == 1 { self.depth_pass(e, &self.area, &self.p.shadow[1], &self.b.g, &objs, scene); }
        }
        e.write_timestamp(&self.queries, 1);
        // 2. height map, lit: only what moved since it was drawn, nothing if only the camera did
        if level == 1 { self.update_top(e, scene, pr, &g, &objs); }
        self.maps_key = Some(key);
        e.write_timestamp(&self.queries, 2);
        // 3. depth and normals at 1x
        if level == 1 { self.prepass(e, &objs, scene); }
        e.write_timestamp(&self.queries, 3);
        // 4. visibility and indirect light, then a bilateral blur
        if level == 1 {
            let mut pass = e.begin_compute_pass(&Default::default());
            pass.set_bind_group(0, &self.b.g, &[]);
            pass.set_bind_group(1, &self.b.sh, &[]);
            pass.set_bind_group(2, &self.b.hf, &[]);
            for (pipe, bind) in [(&self.p.vis, &self.b.vis), (&self.p.blur_x, &self.b.blur_x), (&self.p.blur_y, &self.b.blur_y)] {
                pass.set_pipeline(pipe);
                pass.set_bind_group(3, bind, &[]);
                pass.dispatch_workgroups(self.w.div_ceil(8), self.h.div_ceil(8), 1);
            }
        }
        e.write_timestamp(&self.queries, 4);
        // 5. shading
        let sky = Color { r: 0.86, g: 0.88, b: 0.92, a: 1.0 };
        {
            let (color, depth) = if level == 2 {
                (attach(&self.c_rt.view, LoadOp::Clear(sky)), attach_depth(&self.c_depth.view, 0.0))
            } else {
                (Some(RenderPassColorAttachment { view: &self.msaa.view, depth_slice: None, resolve_target: Some(&self.hdr.view), ops: Operations { load: LoadOp::Clear(sky), store: StoreOp::Discard } }),
                 attach_depth(&self.msaa_depth.view, 0.0))
            };
            let mut pass = e.begin_render_pass(&RenderPassDescriptor {
                label: None, color_attachments: &[color], depth_stencil_attachment: Some(depth),
                timestamp_writes: None, occlusion_query_set: None, multiview_mask: None,
            });
            pass.set_bind_group(0, &self.b.g, &[]);
            pass.set_bind_group(1, &self.b.sh, &[]);
            match level {
                0 => pass.set_pipeline(&self.p.a),
                1 => { pass.set_pipeline(&self.p.b); pass.set_bind_group(2, &self.b.hf, &[]); pass.set_bind_group(3, &self.b.b, &[]); }
                _ => { pass.set_pipeline(&self.p.c); pass.set_bind_group(2, &self.b.hf, &[]); }
            }
            self.draw(&mut pass, &objs, scene, &[]);
        }
        if level == 2 { self.full(e, &self.accum.view, &self.p.accum, &self.b.copy_c, Some(1.0 / (s + 1) as f64)); }
        e.write_timestamp(&self.queries, 5);
        // 6. depth of field (A and B; C has it from the jittered lens)
        let dof = level < 2 && radius > 0.0;
        if dof {
            if level == 0 { self.prepass(e, &objs, scene); }
            self.full(e, &self.half.view, &self.p.dof_down, &self.b.dof_down, None);
            self.full(e, &self.half_blur.view, &self.p.dof_gather, &self.b.dof_gather, None);
            self.full(e, &self.dof_out.view, &self.p.dof_up, &self.b.dof_up, None);
        }
        e.write_timestamp(&self.queries, 6);
        // 7. tone map
        let bind = match level {
            2 if pr.split_video => { self.video_over(e); &self.b.tone_cv }
            2 => &self.b.tone_c,
            _ if dof => &self.b.tone_dof,
            _ => &self.b.tone_hdr,
        };
        let view = self.ldr.tex.create_view(&Default::default());
        self.full(e, &view, &self.p.tonemap, bind, None);
        e.write_timestamp(&self.queries, 7);
    }

    /// The settled picture with the video's light and picture added: what a playing video costs at rest.
    pub fn video_over(&self, e: &mut CommandEncoder) { self.full(e, &self.with_video.view, &self.p.video, &self.b.video, None); }

    /// Only the video's new frame on a settled picture: one fullscreen pass and the tone map.
    pub fn video_frame(&mut self, e: &mut CommandEncoder, scene: &Scene, pr: &Params) {
        self.upload_video(pr.video_t);
        let objs = scene.objects_at(pr.frame, pr.dial);
        let g = self.globals_for(scene, &objs, &Params { sample: 0, ..*pr }, 2).0;
        self.queue.write_buffer(&self.globals, 0, bytemuck::bytes_of(&g));
        for i in 0..7 { e.write_timestamp(&self.queries, i); }
        self.video_over(e);
        let view = self.ldr.tex.create_view(&Default::default());
        self.full(e, &view, &self.p.tonemap, &self.b.tone_cv, None);
        e.write_timestamp(&self.queries, 7);
    }

    fn upload_video(&mut self, t: f32) {
        if self.video_t == t { return; }
        self.video_t = t;
        self.queue.write_texture(
            self.video.tex.as_image_copy(), bytemuck::cast_slice(&video_picture(t)),
            TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(VIDEO_SIZE.0 * 16), rows_per_image: None },
            Extent3d { width: VIDEO_SIZE.0, height: VIDEO_SIZE.1, depth_or_array_layers: 1 },
        );
    }

    fn update_top(&mut self, e: &mut CommandEncoder, scene: &Scene, pr: &Params, g: &Globals, objs: &[ObjData]) {
        let l = lights(pr.night);
        let video = pr.video_light.then_some(pr.video_t.to_bits());
        // the screen's place moves the video light over the whole map
        let screen = scene.objects.iter().position(|o| o.name == "screen").unwrap();
        let same = |a: &ObjData, b: &ObjData| bytemuck::bytes_of(a) == bytemuck::bytes_of(b);
        let rects = self.top.as_ref()
            .filter(|t| pr.cache && t.night == pr.night && t.video == video && same(&t.objs[screen], &objs[screen]))
            .map(|t| dirty_rects(&self.bounds, &t.objs, objs, l.sun_l));
        if rects.as_ref().is_some_and(|r| r.is_empty()) { return; }
        let mut top = *g;
        top.mats[2] = ortho_fit(l.sun_l, (LO, HI), (LO, HI)).to_cols_array_2d();
        self.queue.write_buffer(&self.globals_top, 0, bytemuck::bytes_of(&top));
        self.depth_pass(e, &self.sun_top, &self.p.shadow[0], &self.b.g_top, objs, scene);
        self.top_pass(e, &self.b.g_top, &self.b.sh_top, rects.as_deref(), objs, scene);
        self.top = Some(Top { night: pr.night, video, objs: objs.to_vec() });
    }

    /// Draws the height map, or with `rects` only those parts of it: they are cleared, and everywhere else the depth
    /// test turns the unchanged geometry away before it is shaded.
    fn top_pass(&self, e: &mut CommandEncoder, g: &BindGroup, sh: &BindGroup, rects: Option<&[Rect]>, objs: &[ObjData], scene: &Scene) {
        let load = |clear: Color| if rects.is_some() { LoadOp::Load } else { LoadOp::Clear(clear) };
        let mut depth = attach_depth(&self.hdepth.view, 1.0);
        if rects.is_some() { depth.depth_ops = Some(Operations { load: LoadOp::Load, store: StoreOp::Store }); }
        let mut pass = e.begin_render_pass(&RenderPassDescriptor {
            label: None,
            color_attachments: &[attach(&self.height.view, load(Color { r: -0.3, g: 0.0, b: 0.0, a: 0.0 })), attach(&self.lit.view, load(Color::BLACK))],
            depth_stencil_attachment: Some(depth),
            timestamp_writes: None, occlusion_query_set: None, multiview_mask: None,
        });
        pass.set_bind_group(0, g, &[]);
        if let Some(rects) = rects {
            pass.set_pipeline(&self.p.clear);
            for [x0, y0, x1, y1] in rects {
                pass.set_scissor_rect(*x0, *y0, x1 - x0, y1 - y0);
                pass.draw(0..3, 0..1);
            }
            pass.set_scissor_rect(0, 0, HMAP.0, HMAP.1);
        }
        pass.set_pipeline(&self.p.top);
        pass.set_bind_group(1, sh, &[]);
        // the tilted slab overhangs, which a height map cannot say
        self.draw(&mut pass, objs, scene, &["slabbody", "screen"]);
    }

    fn prepass(&self, e: &mut CommandEncoder, objs: &[ObjData], scene: &Scene) {
        let mut pass = e.begin_render_pass(&RenderPassDescriptor {
            label: None,
            color_attachments: &[attach(&self.gnormal.view, LoadOp::Clear(Color::TRANSPARENT)), attach(&self.galbedo.view, LoadOp::Clear(Color::TRANSPARENT))],
            depth_stencil_attachment: Some(attach_depth(&self.gdepth.view, 0.0)),
            timestamp_writes: None, occlusion_query_set: None, multiview_mask: None,
        });
        pass.set_pipeline(&self.p.pre);
        pass.set_bind_group(0, &self.b.g, &[]);
        self.draw(&mut pass, objs, scene, &[]);
    }
}

fn bounds(scene: &Scene) -> Vec<(Vec3, Vec3)> {
    let word = |b: &[u8], at: usize| <[u8; 4]>::try_from(&b[at..at + 4]).unwrap();
    scene.objects.iter().map(|o| {
        (0..o.index_count).fold((Vec3::splat(f32::MAX), Vec3::splat(f32::MIN)), |(lo, hi), k| {
            let v = (u32::from_le_bytes(word(&scene.indices, (o.first_index + k) as usize * 4)) as i32 + o.base_vertex) as usize * 40;
            let p = Vec3::from_array(std::array::from_fn(|c| f32::from_le_bytes(word(&scene.vertices, v + c * 4))));
            (lo.min(p), hi.max(p))
        })
    }).collect()
}

/// The height-map texels a change from `old` to `new` can alter: where the changed objects are or were, and where
/// their sun shadows can fall (down to below the deepest well). Overlapping rectangles are joined.
fn dirty_rects(bounds: &[(Vec3, Vec3)], old: &[ObjData], new: &[ObjData], sun: Vec3) -> Vec<Rect> {
    const FLOOR: f32 = -0.6;
    const MARGIN: f32 = 0.25; // shadow filter radius on a slanted receiver, and then some
    let slide = bevy::math::Vec2::new(sun.x, sun.y) / sun.z;
    let mut rects: Vec<Rect> = Vec::new();
    for ((a, b), bound) in old.iter().zip(new).zip(bounds) {
        if bytemuck::bytes_of(a) == bytemuck::bytes_of(b) || (a.info[2] == 0 && b.info[2] == 0) { continue; }
        let (mut lo, mut hi) = (bevy::math::Vec2::MAX, bevy::math::Vec2::MIN);
        for o in [a, b].into_iter().filter(|o| o.info[2] != 0) {
            for c in corners(bound.0, bound.1) {
                let [x, y, z] = o.rows.map(|r| r[0] * c.x + r[1] * c.y + r[2] * c.z + r[3]);
                let p = bevy::math::Vec2::new(x, y);
                for q in [p, p - slide * (z - FLOOR).max(0.0)] {
                    lo = lo.min(q);
                    hi = hi.max(q);
                }
            }
        }
        let texel = |x: f32, y: f32| ((x - LO.x) / (HI.x - LO.x) * HMAP.0 as f32, (HI.y - y) / (HI.y - LO.y) * HMAP.1 as f32);
        let ((x0, y0), (x1, y1)) = (texel(lo.x - MARGIN, hi.y + MARGIN), texel(hi.x + MARGIN, lo.y - MARGIN));
        let mut r = [x0.floor().max(0.0) as u32, y0.floor().max(0.0) as u32, (x1.ceil().max(0.0) as u32).min(HMAP.0), (y1.ceil().max(0.0) as u32).min(HMAP.1)];
        if r[0] >= r[2] || r[1] >= r[3] { continue; }
        while let Some(i) = rects.iter().position(|q| q[0] < r[2] && r[0] < q[2] && q[1] < r[3] && r[1] < q[3]) {
            let q = rects.swap_remove(i);
            r = [r[0].min(q[0]), r[1].min(q[1]), r[2].max(q[2]), r[3].max(q[3])];
        }
        rects.push(r);
    }
    rects
}

/// How strongly light picked up from neighbours counts (stands in for the film's three bounces).
pub const BOUNCE: f32 = 1.35;

fn t(x: &Tex) -> BindingResource<'_> { BindingResource::TextureView(&x.view) }
fn attach(view: &TextureView, load: LoadOp<Color>) -> Option<RenderPassColorAttachment<'_>> {
    Some(RenderPassColorAttachment { view, depth_slice: None, resolve_target: None, ops: Operations { load, store: StoreOp::Store } })
}
fn attach_depth(view: &TextureView, clear: f32) -> RenderPassDepthStencilAttachment<'_> {
    RenderPassDepthStencilAttachment { view, depth_ops: Some(Operations { load: LoadOp::Clear(clear), store: StoreOp::Store }), stencil_ops: None }
}
