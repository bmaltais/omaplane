//! Evidence without a window: Bevy makes the device, the job runs once, the process exits.
use crate::render::{Params, Renderer, LEVELS, MARKS, SETTLE_SAMPLES};
use crate::scene::Scene;
use crate::simple::{Simple, EVERYDAY, NAMES};
use crate::{arg, DUMP, OUT, VIDEO_AT};
use bevy::app::ScheduleRunnerPlugin;
use bevy::prelude::*;
use bevy::render::{renderer::{RenderDevice, RenderQueue}, RenderApp, RenderPlugin, RenderStartup};
use bevy::window::ExitCondition;
use bevy::winit::WinitPlugin;
use std::time::{Duration, Instant};
use wgpu::{Device, PollType, Queue, TextureFormat};

#[derive(Resource, Clone)]
struct Job(String);

pub fn run(mode: String) {
    let mut app = App::new();
    app.add_plugins((
        DefaultPlugins
            .set(WindowPlugin { primary_window: None, exit_condition: ExitCondition::DontExit, ..default() })
            .set(RenderPlugin { synchronous_pipeline_compilation: true, ..default() })
            .disable::<WinitPlugin>(),
        ScheduleRunnerPlugin::run_loop(Duration::from_millis(10)),
    ));
    app.sub_app_mut(RenderApp).insert_resource(Job(mode)).add_systems(RenderStartup, job);
    app.run();
}

fn job(job: Res<Job>, device: Res<RenderDevice>, queue: Res<RenderQueue>) {
    let device: &Device = device.wgpu_device();
    let queue: &Queue = &queue;
    let scene = Scene::load(DUMP);
    let size = arg("--res").map(|s| { let (a, b) = s.split_once('x').unwrap(); (a.parse().unwrap(), b.parse().unwrap()) }).unwrap_or((1920u32, 1080u32));
    match job.0.as_str() {
        "stills" => stills(device, queue, &scene, size),
        "video" => video(device, queue, &scene, size),
        "bench" => bench(device, queue, &scene, size),
        "quick" => quick(device, queue, &scene, size),
        "simple" => simple_stills(device, queue, &scene, size),
        "steady" => steady(device, queue, &scene, size),
        "identity" => identity(device, queue, &scene, size),
        _ => check(device, queue, &scene, size),
    }
    std::process::exit(0);
}

pub fn params(scene: &Scene, view: &str, level: u32, night: bool) -> Params {
    let still = scene.shot(view).still as f32;
    Params { cam: scene.cam(view, still), frame: still, dial: None, level, night, video_light: true, video_t: VIDEO_AT, dof: view != "rest", sample: 0, split_video: false, settle_mix: 1.0, cache: false }
}

fn submit(device: &Device, queue: &Queue, r: &mut Renderer, scene: &Scene, p: &Params) -> wgpu::SubmissionIndex {
    let mut e = device.create_command_encoder(&Default::default());
    r.render(&mut e, scene, p);
    queue.submit([e.finish()])
}
fn wait(device: &Device, i: wgpu::SubmissionIndex) { device.poll(PollType::Wait { submission_index: Some(i), timeout: None }).unwrap(); }

/// One finished picture: one frame on A and B, all samples on C.
fn picture(device: &Device, queue: &Queue, r: &mut Renderer, scene: &Scene, p: &Params, samples: u32) {
    let n = if p.level == 2 { samples } else { 1 };
    for s in 0..n {
        let i = submit(device, queue, r, scene, &Params { sample: s, cache: p.level == 2, ..*p });
        if s % 4 == 3 || s + 1 == n { wait(device, i); }
    }
}

fn simple_picture(device: &Device, queue: &Queue, s: &mut Simple, q: &wgpu::QuerySet, scene: &Scene, p: &Params, partial: bool) -> u32 {
    let mut e = device.create_command_encoder(&Default::default());
    let n = s.render(&mut e, q, scene, p, partial);
    wait(device, queue.submit([e.finish()]));
    n
}
fn queries(device: &Device) -> wgpu::QuerySet { device.create_query_set(&wgpu::QuerySetDescriptor { label: None, ty: wgpu::QueryType::Timestamp, count: MARKS.len() as u32 + 1 }) }
fn new_simple(device: &Device, queue: &Queue, scene: &Scene, (w, h): (u32, u32)) -> Simple { Simple::new(device, queue, scene, w, h, TextureFormat::Bgra8UnormSrgb) }

/// Every shot and the resting view at the three simple levels, day and night, without depth of field.
fn simple_stills(device: &Device, queue: &Queue, scene: &Scene, size: (u32, u32)) {
    let mut s = new_simple(device, queue, scene, size);
    let q = queries(device);
    for (k, name) in NAMES.iter().enumerate() {
        for night in [false, true] {
            for view in ["mixer", "climate", "calc", "habitat", "comms", "rest"] {
                let p = params(scene, view, EVERYDAY + k as u32, night);
                simple_picture(device, queue, &mut s, &q, scene, &p, false);
                let file = format!("{OUT}/rt/{view}-{}-{name}{}.png", if night { "night" } else { "day" }, if view == "rest" { "" } else { "-nodof" });
                save(&file, size.0, size.1, &read_texture(device, queue, &s.ldr, size));
            }
        }
    }
    println!("simple stills done");
}

/// `quick DIR VIEW,.. LEVEL,.. day|night [--pitch DEG]`: stills of the simple levels for looking at (and tilted).
/// Also checks that a partial redraw of a turned dial gives the same picture as a whole one.
fn quick(device: &Device, queue: &Queue, scene: &Scene, size: (u32, u32)) {
    let a: Vec<String> = std::env::args().collect();
    let mut s = new_simple(device, queue, scene, size);
    let q = queries(device);
    let night = a[5] == "night";
    for view in a[3].split(',') {
        for level in a[4].split(',') {
            let simple = NAMES.iter().position(|n| *n == level).map(|k| k as u32);
            // A, B and C through the other renderer, all without depth of field
            let other = LEVELS.iter().position(|n| *n == level).map(|k| k as u32);
            let mut p = Params { dof: false, ..params(scene, view, simple.map(|k| EVERYDAY + k).or(other).unwrap(), night) };
            if let Some(deg) = arg("--pitch") {
                let c = p.cam;
                let target = c.eye + c.fwd * c.focus;
                let pitch = deg.parse::<f32>().unwrap().to_radians();
                let yaw = if pitch > 1.55 { 0.0 } else { 0.35f32 };
                let fwd = bevy::math::Vec3::new(pitch.cos() * yaw.sin(), pitch.cos() * yaw.cos(), -pitch.sin());
                let right = bevy::math::Vec3::new(yaw.cos(), -yaw.sin(), 0.0);
                p.cam = crate::scene::Cam { eye: target - fwd * c.focus, fwd, right, up: right.cross(fwd), ..c };
            }
            if let Some(f) = arg("--frame") { p.frame = f.parse().unwrap(); }
            let pixels = match other {
                Some(l) => {
                    let mut r = renderer(device, queue, scene, size, l);
                    picture(device, queue, &mut r, scene, &p, SETTLE_SAMPLES);
                    read(device, queue, &r)
                }
                None => { simple_picture(device, queue, &mut s, &q, scene, &p, false); read_texture(device, queue, &s.ldr, size) }
            };
            let tag = arg("--pitch").map(|d| format!("-tilt{d}")).unwrap_or_default();
            save(&format!("{}/{view}-{level}-{}{tag}.png", a[2], a[5]), size.0, size.1, &pixels);
        }
    }
    if a.iter().any(|x| x == "--damage") {
        for k in 0..3 {
            let base = params(scene, "climate", EVERYDAY + k, night);
            simple_picture(device, queue, &mut s, &q, scene, &Params { dial: Some(210.0), ..base }, false);
            let n = simple_picture(device, queue, &mut s, &q, scene, &Params { dial: Some(262.0), ..base }, true);
            let part = read_texture(device, queue, &s.ldr, size);
            simple_picture(device, queue, &mut s, &q, scene, &Params { dial: Some(262.0), ..base }, false);
            let whole = read_texture(device, queue, &s.ldr, size);
            let diff: Vec<u8> = part.iter().zip(&whole).map(|(a, b)| a.abs_diff(*b)).collect();
            let at: Vec<(u32, u32)> = diff.chunks(4).enumerate().filter(|(_, p)| p.iter().any(|d| *d > 2)).map(|(i, _)| (i as u32 % size.0, i as u32 / size.0)).collect();
            let span = at.iter().fold((size.0, size.1, 0, 0), |b, p| (b.0.min(p.0), b.1.min(p.1), b.2.max(p.0), b.3.max(p.1)));
            println!("damage {}: {:.1} % of pixels redrawn, max difference {}, pixels differing {} within {:?}", NAMES[k as usize],
                n as f32 * 100.0 / (size.0 * size.1) as f32, diff.iter().max().unwrap(), at.len(), span);
        }
    }
}

/// Is the picture steady? (1) the same frame drawn twice must be the same bytes. (2) Panned 1 px in 20 steps of
/// 0.05 px, a pixel should only creep one way: what it goes back and forth ("wobble") is shimmer.
fn steady(device: &Device, queue: &Queue, scene: &Scene, size: (u32, u32)) {
    let mut s = new_simple(device, queue, scene, size);
    let q = queries(device);
    let mut a = renderer(device, queue, scene, size, 0);
    let mut b = renderer(device, queue, scene, size, 1);
    for view in ["rest", "calc", "climate", "mixer"] {
        for level in ["A", "B", "everyday", "softflat", "flat"] {
            let base = Params { dof: false, cache: false, ..params(scene, view, 0, false) };
            let mut draw = |p: &Params| -> Vec<u8> {
                match level {
                    "A" | "B" => {
                        let l = (level == "B") as u32;
                        let r = if l == 1 { &mut b } else { &mut a };
                        picture(device, queue, r, scene, &Params { level: l, ..*p }, 1);
                        read(device, queue, r)
                    }
                    _ => {
                        let k = NAMES.iter().position(|n| *n == level).unwrap() as u32;
                        simple_picture(device, queue, &mut s, &q, scene, &Params { level: EVERYDAY + k, ..*p }, false);
                        read_texture(device, queue, &s.ldr, size)
                    }
                }
            };
            let (one, two) = (draw(&base), draw(&base));
            let still = one.iter().zip(&two).filter(|(a, b)| a != b).count();
            let c = base.cam;
            let px = c.focus * 36.0 / c.lens / size.0 as f32;
            let luma = |v: &[u8]| -> Vec<i32> { v.as_chunks::<4>().0.iter().map(|p| (p[0] as i32 * 3 + p[1] as i32 * 6 + p[2] as i32) / 10).collect() };
            let first = luma(&one);
            let (mut last, mut travel) = (first.clone(), vec![0i32; first.len()]);
            for k in 1..=20 {
                let cam = crate::scene::Cam { eye: c.eye + c.right * (px * 0.05 * k as f32), ..c };
                let now = luma(&draw(&Params { cam, ..base }));
                for i in 0..now.len() { travel[i] += (now[i] - last[i]).abs(); }
                last = now;
            }
            let wobble: Vec<i32> = (0..first.len()).map(|i| travel[i] - (last[i] - first[i]).abs()).collect();
            // --map DIR: where the wobble is, black on white, four times as strong
            if let Some(dir) = arg("--map") {
                let grey: Vec<u8> = wobble.iter().flat_map(|w| { let g = (255 - w * 8).clamp(0, 255) as u8; [g, g, g, 255] }).collect();
                save(&format!("{dir}/wobble-{view}-{level}.png"), size.0, size.1, &grey);
            }
            let share = |t: i32| wobble.iter().filter(|w| **w > t).count() as f32 * 100.0 / wobble.len() as f32;
            println!("{}", serde_json::json!({"view": view, "level": level, "still_bytes_differing": still,
                "wobble_mean": wobble.iter().sum::<i32>() as f32 / wobble.len() as f32, "wobble_over_4_pct": share(4), "wobble_over_16_pct": share(16)}));
        }
    }
}

pub fn read(device: &Device, queue: &Queue, r: &Renderer) -> Vec<u8> { read_texture(device, queue, &r.ldr.tex, (r.w, r.h)) }

fn read_texture(device: &Device, queue: &Queue, tex: &wgpu::Texture, (w, h): (u32, u32)) -> Vec<u8> {
    let row = (w * 4).div_ceil(256) * 256;
    let buf = device.create_buffer(&wgpu::BufferDescriptor { label: None, size: (row * h) as u64, usage: wgpu::BufferUsages::MAP_READ | wgpu::BufferUsages::COPY_DST, mapped_at_creation: false });
    let mut e = device.create_command_encoder(&Default::default());
    e.copy_texture_to_buffer(
        tex.as_image_copy(),
        wgpu::TexelCopyBufferInfo { buffer: &buf, layout: wgpu::TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(row), rows_per_image: None } },
        wgpu::Extent3d { width: w, height: h, depth_or_array_layers: 1 },
    );
    queue.submit([e.finish()]);
    buf.slice(..).map_async(wgpu::MapMode::Read, |x| x.unwrap());
    device.poll(PollType::wait_indefinitely()).unwrap();
    let data = buf.slice(..).get_mapped_range().unwrap();
    data.chunks(row as usize).flat_map(|l| l[..w as usize * 4].iter().copied()).collect()
}

fn save(path: &str, w: u32, h: u32, rgba: &[u8]) {
    std::fs::create_dir_all(std::path::Path::new(path).parent().unwrap()).unwrap();
    let rgb: Vec<u8> = rgba.chunks(4).flat_map(|p| [p[0], p[1], p[2]]).collect();
    let mut e = png::Encoder::new(std::io::BufWriter::new(std::fs::File::create(path).unwrap()), w, h);
    e.set_color(png::ColorType::Rgb);
    e.set_depth(png::BitDepth::Eight);
    e.write_header().unwrap().write_image_data(&rgb).unwrap();
}

fn renderer(device: &Device, queue: &Queue, scene: &Scene, (w, h): (u32, u32), level: u32) -> Renderer {
    Renderer::new(device, queue, scene, w, h, level, TextureFormat::Bgra8UnormSrgb)
}

fn suffix(night: bool, level: u32, view: &str, dof: bool, light: bool) -> String {
    format!("{view}-{}-{}{}{}", if night { "night" } else { "day" }, LEVELS[level as usize], if dof || view == "rest" { "" } else { "-nodof" }, if light { "" } else { "-nolight" })
}

fn stills(device: &Device, queue: &Queue, scene: &Scene, size: (u32, u32)) {
    for level in 0..3 {
        let mut r = renderer(device, queue, scene, size, level);
        for night in [false, true] {
            for view in ["mixer", "climate", "calc", "habitat", "comms", "rest"] {
                let dofs: &[bool] = if view == "rest" { &[false] } else { &[true, false] };
                let lights: &[bool] = if view == "rest" || view == "comms" { &[true, false] } else { &[true] };
                for &dof in dofs {
                    for &light in lights {
                        let p = Params { dof, video_light: light, ..params(scene, view, level, night) };
                        picture(device, queue, &mut r, scene, &p, SETTLE_SAMPLES);
                        save(&format!("{OUT}/rt/{}.png", suffix(night, level, view, dof, light)), size.0, size.1, &read(device, queue, &r));
                    }
                }
            }
        }
        println!("level {} stills done", LEVELS[level as usize]);
    }
}

/// `check VIEW LEVEL day|night [--samples N] [--nodof]`: one picture, to out/check.png.
fn check(device: &Device, queue: &Queue, scene: &Scene, size: (u32, u32)) {
    let a: Vec<String> = std::env::args().collect();
    let (view, level, night) = (a[2].as_str(), LEVELS.iter().position(|l| *l == a[3]).unwrap() as u32, a[4] == "night");
    let mut r = renderer(device, queue, scene, size, level);
    let p = Params { dof: view != "rest" && !a.iter().any(|x| x == "--nodof"), video_light: !a.iter().any(|x| x == "--nolight"), ..params(scene, view, level, night) };
    let t = Instant::now();
    picture(device, queue, &mut r, scene, &p, arg("--samples").map(|s| s.parse().unwrap()).unwrap_or(SETTLE_SAMPLES));
    println!("{:.1} ms", t.elapsed().as_secs_f32() * 1e3);
    save(&arg("--out").unwrap_or_else(|| format!("{OUT}/check.png")), size.0, size.1, &read(device, queue, &r));
}

/// Frames for the videos: a moving shot at B (day, night) and the video light playing at rest (B and settled C),
/// day and night.
fn video(device: &Device, queue: &Queue, scene: &Scene, size: (u32, u32)) {
    let mut r = renderer(device, queue, scene, size, 1);
    for (shot, night) in [("climate", false), ("climate", true)] {
        let s = scene.shot(shot);
        for f in s.a..=s.b {
            let p = Params { frame: f as f32, cam: scene.cam(shot, f as f32), video_t: f as f32 / 24.0, ..params(scene, shot, 1, night) };
            picture(device, queue, &mut r, scene, &p, 1);
            save(&format!("{OUT}/frames/rt-{shot}-{}/{:04}.png", if night { "night" } else { "day" }, f - s.a), size.0, size.1, &read(device, queue, &r));
        }
    }
    for (night, tag) in [(false, "day"), (true, "night")] {
        for k in 0..144 {
            let p = Params { video_t: VIDEO_AT + k as f32 / 24.0, ..params(scene, "rest", 1, night) };
            picture(device, queue, &mut r, scene, &p, 1);
            save(&format!("{OUT}/frames/video-B-{tag}/{k:04}.png"), size.0, size.1, &read(device, queue, &r));
        }
    }
    // settled: accumulate once without the video, then add it per frame in one pass
    let mut r = renderer(device, queue, scene, size, 2);
    for (night, tag) in [(false, "day"), (true, "night")] {
        let base = Params { split_video: true, ..params(scene, "rest", 2, night) };
        picture(device, queue, &mut r, scene, &base, SETTLE_SAMPLES);
        for k in 0..144 {
            let p = Params { video_t: VIDEO_AT + k as f32 / 24.0, ..base };
            let mut e = device.create_command_encoder(&Default::default());
            r.video_frame(&mut e, scene, &p);
            wait(device, queue.submit([e.finish()]));
            save(&format!("{OUT}/frames/video-C-{tag}/{k:04}.png"), size.0, size.1, &read(device, queue, &r));
        }
    }
    println!("video frames done");
}

/// `identity DIR`: level B without depth of field. One renderer that keeps its maps (as the window does) is walked through
/// dial turns, a shot and toggles; each picture is compared with one that rebuilt everything. The fresh ones are saved.
fn identity(device: &Device, queue: &Queue, scene: &Scene, size: (u32, u32)) {
    let dir = std::env::args().nth(2).unwrap();
    let mut kept = renderer(device, queue, scene, size, 2);
    let mut fresh = renderer(device, queue, scene, size, 1);
    let (mut frames, mut bad) = (0, 0);
    for view in ["mixer", "climate", "calc", "habitat"] {
        for night in [false, true] {
            let base = Params { dof: false, cache: true, ..params(scene, view, 1, night) };
            let still = base.frame;
            let at = |f: f32| Params { frame: f, cam: scene.cam(view, f), ..base };
            let moved = |k: f32| Params { cam: crate::scene::Cam { eye: base.cam.eye + base.cam.right * (0.3 * k), ..base.cam }, ..base };
            let mut steps: Vec<(String, Params)> = vec![("still".into(), base)];
            for (k, d) in [200.0, 236.0, 262.0].into_iter().enumerate() { steps.push((format!("dial{k}"), Params { dial: Some(d), ..base })); }
            steps.push(("stopped".into(), base));
            for k in 1..=4 { steps.push((format!("pan{k}"), moved(k as f32))); }
            for k in 1..=6 { steps.push((format!("play{k}"), at(still + k as f32 * 0.7))); }
            // parts move while the camera stands, then jump far
            steps.push(("jump".into(), Params { frame: scene.shot(view).a as f32, ..base }));
            steps.push(("back".into(), base));
            steps.push(("nolight".into(), Params { video_light: false, ..base }));
            steps.push(("light".into(), base));
            steps.push(("video".into(), Params { video_t: VIDEO_AT + 1.0, ..base }));
            steps.push(("levelA".into(), Params { level: 0, frame: still - 5.0, ..base }));
            steps.push(("fromA".into(), Params { frame: still - 5.0, ..base }));
            steps.push(("levelC".into(), Params { level: 2, frame: still - 3.0, ..base }));
            steps.push(("fromC".into(), Params { frame: still - 3.0, ..base }));
            for (name, p) in steps {
                wait(device, submit(device, queue, &mut kept, scene, &p));
                if p.level != 1 { continue; }
                let a = read(device, queue, &kept);
                picture(device, queue, &mut fresh, scene, &p, 1);
                let b = read(device, queue, &fresh);
                let differ = a.chunks(4).zip(b.chunks(4)).filter(|(a, b)| a != b).count();
                frames += 1;
                if differ > 0 {
                    bad += 1;
                    println!("{view} {} {name}: {differ} pixels differ, max {}", if night { "night" } else { "day" }, a.iter().zip(&b).map(|(a, b)| a.abs_diff(*b)).max().unwrap());
                }
                if !name.starts_with("levelA") { save(&format!("{dir}/{view}-{}-{name}.png", if night { "night" } else { "day" }), size.0, size.1, &b); }
            }
        }
    }
    println!("identity: {bad} of {frames} kept-map pictures differ from fresh ones");
}

/// `bench --level B --what shot:climate|move:climate|play:climate|dial|video|settle|rest [--fps 60] [--secs 10] [--res WxH] [--night] [--cache] [--nodof]`
/// `move`: the camera follows the shot, everything else stands. `play`: what Space does in the window (parts move too,
/// the video stands). `shot`: `play` with the video running.
/// Prints "begin" and "end" around the measured stretch (tools/bench.py samples nvidia-smi between them), then one JSON line.
fn bench(device: &Device, queue: &Queue, scene: &Scene, size: (u32, u32)) {
    let name = arg("--level").unwrap_or_else(|| "B".into());
    let simple_level = NAMES.iter().position(|n| *n == name).map(|i| EVERYDAY + i as u32);
    let level = simple_level.or_else(|| LEVELS.iter().position(|l| *l == name).map(|i| i as u32)).expect("unknown level");
    let partial = std::env::args().any(|a| a == "--partial");
    let what = arg("--what").unwrap_or_else(|| "shot:climate".into());
    let fps: f32 = arg("--fps").map(|s| s.parse().unwrap()).unwrap_or(0.0);
    let secs: f32 = arg("--secs").map(|s| s.parse().unwrap()).unwrap_or(10.0);
    let night = std::env::args().any(|a| a == "--night");
    let cache = std::env::args().any(|a| a == "--cache");
    let nodof = std::env::args().any(|a| a == "--nodof");
    // the simple levels have their own renderer; the other one then only lends its query set
    let mut simple = simple_level.map(|_| new_simple(device, queue, scene, size));
    let mut r = renderer(device, queue, scene, size, if simple.is_some() { 0 } else { level });
    let period = queue.get_timestamp_period() as f64 * 1e-6; // ms per tick

    // the frame to draw at time t (seconds)
    let frame_at = |t: f32| -> Params {
        if let Some((kind, shot)) = what.split_once(':') {
            let s = scene.shot(shot);
            let len = (s.b - s.a) as f32;
            let x = (t * 24.0) % (2.0 * len);
            let f = s.a as f32 + if x > len { 2.0 * len - x } else { x };
            let p = Params { cache, ..params(scene, shot, level, night) };
            match kind {
                "move" => Params { cam: scene.cam(shot, f), ..p },
                "play" => Params { frame: f, cam: scene.cam(shot, f), ..p },
                _ => Params { frame: f, cam: scene.cam(shot, f), video_t: VIDEO_AT + t, ..p },
            }
        } else if what == "dial" {
            // the climate shot held still, only the dial turning
            Params { cache, dial: Some(236.0 + 36.0 * (t * 2.0).sin()), ..params(scene, "climate", level, night) }
        } else {
            let p = Params { cache, ..params(scene, "rest", level, night) };
            match what.as_str() {
                "video" => Params { video_t: VIDEO_AT + t, ..p },
                _ => p,
            }
        }
    };

    const SLOTS: u64 = 40000;
    let marks = MARKS.len() as u32 + 1;
    let resolve = device.create_buffer(&wgpu::BufferDescriptor { label: None, size: SLOTS * 256, usage: wgpu::BufferUsages::QUERY_RESOLVE | wgpu::BufferUsages::COPY_SRC, mapped_at_creation: false });
    let readback = device.create_buffer(&wgpu::BufferDescriptor { label: None, size: SLOTS * 256, usage: wgpu::BufferUsages::MAP_READ | wgpu::BufferUsages::COPY_DST, mapped_at_creation: false });
    let mut slot = 0u64;
    let mut in_flight: std::collections::VecDeque<wgpu::SubmissionIndex> = Default::default();
    let mut frame = |r: &mut Renderer, p: &Params, video_only: bool, slot: u64| {
        let mut e = device.create_command_encoder(&Default::default());
        let p = &Params { dof: p.dof && !nodof, ..*p };
        match &mut simple {
            Some(s) => { s.render(&mut e, &r.queries, scene, p, partial); }
            None if video_only => r.video_frame(&mut e, scene, p),
            None => r.render(&mut e, scene, p),
        }
        e.resolve_query_set(&r.queries, 0..marks, &resolve, slot * 256);
        e.copy_buffer_to_buffer(&resolve, slot * 256, &readback, slot * 256, marks as u64 * 8);
        in_flight.push_back(queue.submit([e.finish()]));
        if in_flight.len() > 2 { wait(device, in_flight.pop_front().unwrap()); }
    };

    // level C at rest: settle first; a playing video then costs one pass per video frame
    let settled_video = level == 2 && what == "video";
    let mut settle_ms = 0.0;
    if level == 2 && what != "settle" {
        let base = Params { split_video: settled_video, ..frame_at(0.0) };
        let t = Instant::now();
        picture(device, queue, &mut r, scene, &base, SETTLE_SAMPLES);
        settle_ms = t.elapsed().as_secs_f32() * 1e3;
    }
    // warm up (clocks, caches)
    let t0 = Instant::now();
    while t0.elapsed().as_secs_f32() < 2.0 && what != "rest" && !settled_video && what != "settle" {
        frame(&mut r, &frame_at(t0.elapsed().as_secs_f32()), false, 0);
    }
    println!("begin");
    let start = Instant::now();
    let mut drawn = 0u64;
    let mut next = start;
    if what == "rest" {
        // nothing changed, so nothing is drawn: the loop only sleeps
        while start.elapsed().as_secs_f32() < secs { std::thread::sleep(Duration::from_millis(100)); }
    } else if what == "settle" {
        for s in 0..SETTLE_SAMPLES {
            frame(&mut r, &Params { sample: s, cache: true, ..frame_at(0.0) }, false, slot);
            slot += 1;
            drawn += 1;
        }
        wait(device, queue.submit([]));
        settle_ms = start.elapsed().as_secs_f32() * 1e3;
    } else {
        while start.elapsed().as_secs_f32() < secs && slot < SLOTS {
            let p = frame_at(start.elapsed().as_secs_f32());
            frame(&mut r, &Params { split_video: settled_video, ..p }, settled_video, slot);
            slot += 1;
            drawn += 1;
            if fps > 0.0 {
                next += Duration::from_secs_f32(1.0 / fps);
                std::thread::sleep(next.saturating_duration_since(Instant::now()));
            }
        }
        wait(device, queue.submit([]));
    }
    let elapsed = start.elapsed().as_secs_f32();
    println!("end");

    let mut total = Vec::new();
    let mut passes = vec![Vec::new(); MARKS.len()];
    if slot > 0 {
        readback.slice(..slot * 256).map_async(wgpu::MapMode::Read, |x| x.unwrap());
        device.poll(PollType::wait_indefinitely()).unwrap();
        let data = readback.slice(..slot * 256).get_mapped_range().unwrap();
        for s in data.chunks(256) {
            let t: Vec<u64> = (0..marks as usize).map(|i| u64::from_le_bytes(s[i * 8..i * 8 + 8].try_into().unwrap())).collect();
            total.push((t[MARKS.len()] - t[0]) as f64 * period);
            for i in 0..MARKS.len() { passes[i].push(t[i + 1].saturating_sub(t[i]) as f64 * period); }
        }
    }
    let pct = |v: &mut Vec<f64>, q: f64| { if v.is_empty() { return 0.0; } v.sort_by(f64::total_cmp); v[((v.len() - 1) as f64 * q) as usize] };
    let mean = if total.is_empty() { 0.0 } else { total.iter().sum::<f64>() / total.len() as f64 };
    let breakdown: serde_json::Map<String, serde_json::Value> = MARKS.iter().enumerate().map(|(i, n)| ((*n).to_string(), serde_json::json!((pct(&mut passes[i], 0.5) * 1000.0).round() / 1000.0))).collect();
    println!("{}", serde_json::json!({
        "level": name, "partial": partial, "what": what, "night": night, "res": format!("{}x{}", size.0, size.1), "fps_cap": fps, "cache": cache,
        "frames": drawn, "secs": elapsed, "fps": drawn as f32 / elapsed,
        "gpu_ms_median": pct(&mut total, 0.5), "gpu_ms_p95": pct(&mut total, 0.95), "gpu_ms_mean": mean,
        "passes_ms": breakdown, "settle_ms": settle_ms,
    }));
}
