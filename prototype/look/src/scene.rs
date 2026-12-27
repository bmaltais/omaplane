//! The dump written by `scene.py -- export`: meshes, per-frame object states and the shot cameras.
use bevy::math::{Mat4, Vec3, Vec4};
use serde_json::Value;

#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
pub struct ObjData { pub rows: [[f32; 4]; 3], pub color: [f32; 4], pub info: [u32; 4] }

pub struct Object { pub name: String, pub mat: u32, pub first_index: u32, pub index_count: u32, pub base_vertex: i32 }
pub struct Material { pub name: String, pub day: Vec3, pub night: Vec3, pub rough: f32, pub coat: f32, pub glow: f32, pub attr: bool, pub obj: bool }
#[derive(Clone, Copy)]
pub struct Cam { pub eye: Vec3, pub right: Vec3, pub up: Vec3, pub fwd: Vec3, pub focus: f32, pub lens: f32, pub fstop: f32 }
pub struct Shot { pub name: String, pub a: i32, pub b: i32, pub still: i32, pub frames: Vec<Cam> }

pub struct Scene {
    pub vertices: Vec<u8>, pub indices: Vec<u8>,
    pub objects: Vec<Object>, pub materials: Vec<Material>, pub shots: Vec<Shot>,
    f0: i32, f1: i32, anim: Vec<f32>,
}
const STRIDE: usize = 40;

fn v3(v: &Value) -> Vec3 { Vec3::new(f(&v[0]), f(&v[1]), f(&v[2])) }
fn f(v: &Value) -> f32 { v.as_f64().unwrap() as f32 }
fn u(v: &Value) -> usize { v.as_u64().unwrap() as usize }

impl Scene {
    pub fn load(dir: &str) -> Scene {
        let j: Value = serde_json::from_slice(&std::fs::read(format!("{dir}/scene.json")).expect("run scene.py -- export first")).unwrap();
        let bin = std::fs::read(format!("{dir}/scene.bin")).unwrap();
        let mut vertices = Vec::new();
        let mut indices = Vec::new();
        let materials: Vec<Material> = j["materials"].as_array().unwrap().iter().map(|m| Material {
            name: m["name"].as_str().unwrap().into(), day: v3(&m["day"]), night: v3(&m["night"]),
            rough: f(&m["rough"]), coat: f(&m["coat"]), glow: f(&m["glow"]), attr: m["attr"] == 1, obj: m["obj"] == 1,
        }).collect();
        let objects: Vec<Object> = j["objects"].as_array().unwrap().iter().map(|o| {
            let (voff, nv, ioff, ni) = (u(&o["voff"]), u(&o["nv"]), u(&o["ioff"]), u(&o["ni"]));
            let r = Object {
                name: o["name"].as_str().unwrap().into(), mat: u(&o["mat"]) as u32,
                base_vertex: (vertices.len() / STRIDE) as i32, first_index: (indices.len() / 4) as u32, index_count: ni as u32,
            };
            vertices.extend_from_slice(&bin[voff..voff + nv * STRIDE]);
            indices.extend_from_slice(&bin[ioff..ioff + ni * 4]);
            r
        }).collect();
        let off = u(&j["anim"]);
        let anim = bin[off..].chunks_exact(4).map(|c| f32::from_le_bytes(c.try_into().unwrap())).collect();
        let shots = j["cameras"].as_object().unwrap().iter().map(|(n, c)| Shot {
            name: n.clone(), a: c["a"].as_i64().unwrap() as i32, b: c["b"].as_i64().unwrap() as i32, still: c["still"].as_i64().unwrap() as i32,
            frames: c["frames"].as_array().unwrap().iter().map(|k| Cam {
                eye: v3(&k["eye"]), right: v3(&k["right"]), up: v3(&k["up"]), fwd: v3(&k["fwd"]).normalize(),
                focus: f(&k["focus"]), lens: f(&c["lens"]), fstop: f(&c["fstop"]),
            }).collect(),
        }).collect();
        let mut s = Scene { vertices, indices, objects, materials, shots, f0: j["f0"].as_i64().unwrap() as i32, f1: j["f1"].as_i64().unwrap() as i32, anim };
        for sh in &mut s.shots { if sh.name == "rest" { sh.still = j["rest_frame"].as_i64().unwrap() as i32; } }
        s
    }

    pub fn shot(&self, name: &str) -> &Shot { self.shots.iter().find(|s| s.name == name).unwrap_or_else(|| panic!("no shot {name}")) }

    pub fn triangles(&self) -> usize { self.indices.len() / 12 }

    /// Object states at a (fractional) film frame. `dial_frame` overrides the frame for the dial alone.
    pub fn objects_at(&self, frame: f32, dial_frame: Option<f32>) -> Vec<ObjData> {
        let n = self.objects.len();
        self.objects.iter().enumerate().map(|(i, o)| {
            let fr = match dial_frame { Some(d) if o.name == "dial" || o.name == "notch" => d, _ => frame }.clamp(self.f0 as f32, self.f1 as f32);
            let k = (fr.floor() as i32 - self.f0) as usize;
            let k2 = (k + 1).min((self.f1 - self.f0) as usize);
            let t = fr.fract();
            let at = |k: usize| &self.anim[(k * n + i) * 20..(k * n + i) * 20 + 20];
            let (a, b) = (at(k), at(k2));
            let l: Vec<f32> = (0..16).map(|c| a[c] + (b[c] - a[c]) * t).collect();
            let m = &self.materials[o.mat as usize];
            let flags = (m.attr as u32) | ((m.obj as u32) << 1) | (((m.name == "screen") as u32) << 2);
            ObjData {
                rows: [[l[0], l[1], l[2], l[3]], [l[4], l[5], l[6], l[7]], [l[8], l[9], l[10], l[11]]],
                color: [l[12], l[13], l[14], l[15]],
                info: [o.mat, flags, (a[16] > 0.5) as u32, 0],
            }
        }).collect()
    }

    /// Camera of a shot at a (fractional) film frame.
    pub fn cam(&self, name: &str, frame: f32) -> Cam {
        let s = self.shot(name);
        let x = (frame - s.a as f32).clamp(0.0, (s.frames.len() - 1) as f32);
        let (a, b, t) = (s.frames[x.floor() as usize], s.frames[x.ceil() as usize], x.fract());
        Cam { eye: a.eye.lerp(b.eye, t), right: a.right.lerp(b.right, t).normalize(), up: a.up.lerp(b.up, t).normalize(), fwd: a.fwd.lerp(b.fwd, t).normalize(), focus: a.focus + (b.focus - a.focus) * t, ..a }
    }
}

pub fn corners(lo: Vec3, hi: Vec3) -> [Vec3; 8] {
    std::array::from_fn(|i| Vec3::new(if i & 1 == 0 { lo.x } else { hi.x }, if i & 2 == 0 { lo.y } else { hi.y }, if i & 4 == 0 { lo.z } else { hi.z }))
}

/// Orthographic view-projection (depth 0 near the light) seen along `-to_light`: as wide as the box `seen`,
/// deep enough for everything in `all` that could cast onto it.
pub fn ortho_fit(to_light: Vec3, seen: (Vec3, Vec3), all: (Vec3, Vec3)) -> Mat4 {
    let z = to_light.normalize();
    let x = if z.z.abs() > 0.999 { Vec3::X } else { Vec3::Z.cross(z).normalize() };
    let y = z.cross(x);
    let span = |b: (Vec3, Vec3)| {
        let (mut mn, mut mx) = (Vec3::splat(f32::MAX), Vec3::splat(f32::MIN));
        for p in corners(b.0, b.1) {
            let q = Vec3::new(p.dot(x), p.dot(y), p.dot(z));
            mn = mn.min(q);
            mx = mx.max(q);
        }
        (mn, mx)
    };
    let ((mut mn, mut mx), (amn, amx)) = (span(seen), span(all));
    mn.z = amn.z;
    mx.z = amx.z;
    let s = mx - mn;
    let row = |a: Vec3, k: f32, c: f32| Vec4::new(a.x * k, a.y * k, a.z * k, c);
    Mat4::from_cols(
        row(x, 2.0 / s.x, -(mx.x + mn.x) / s.x),
        row(y, 2.0 / s.y, -(mx.y + mn.y) / s.y),
        row(z, -1.0 / s.z, mx.z / s.z),
        Vec4::W,
    ).transpose()
}

/// The part of the sheet the camera can see, as a box (receivers of shadows).
pub fn seen_box(c: &Cam, aspect: f32, all: (Vec3, Vec3)) -> (Vec3, Vec3) {
    let (mut mn, mut mx) = (Vec3::splat(f32::MAX), Vec3::splat(f32::MIN));
    let tx = 0.5 * 36.0 / c.lens * 1.04;
    for (u, v) in [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)] {
        let d = c.fwd + c.right * (u * tx) + c.up * (v * tx / aspect);
        for h in [-0.3, 1.0] {
            let t = if d.z < -1e-3 { ((h - c.eye.z) / d.z).min(60.0) } else { 60.0 };
            let p = (c.eye + d * t).clamp(all.0, all.1);
            mn = mn.min(p);
            mx = mx.max(p);
        }
    }
    (Vec3::new(mn.x, mn.y, all.0.z), Vec3::new(mx.x, mx.y, all.1.z))
}
