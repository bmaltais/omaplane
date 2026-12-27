//! Evidence without a window: Bevy makes the device, the job runs once, the process exits.
use crate::render::{Params, Renderer, LEVELS, MARKS, SETTLE_SAMPLES};
use crate::scene::Scene;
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

pub fn read(device: &Device, queue: &Queue, r: &Renderer) -> Vec<u8> {
    let row = (r.w * 4).div_ceil(256) * 256;
    let buf = device.create_buffer(&wgpu::BufferDescriptor { label: None, size: (row * r.h) as u64, usage: wgpu::BufferUsages::MAP_READ | wgpu::BufferUsages::COPY_DST, mapped_at_creation: false });
    let mut e = device.create_command_encoder(&Default::default());
    e.copy_texture_to_buffer(
        r.ldr.tex.as_image_copy(),
        wgpu::TexelCopyBufferInfo { buffer: &buf, layout: wgpu::TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(row), rows_per_image: None } },
        wgpu::Extent3d { width: r.w, height: r.h, depth_or_array_layers: 1 },
    );
    queue.submit([e.finish()]);
    buf.slice(..).map_async(wgpu::MapMode::Read, |x| x.unwrap());
    device.poll(PollType::wait_indefinitely()).unwrap();
    let data = buf.slice(..).get_mapped_range().unwrap();
    data.chunks(row as usize).flat_map(|l| l[..r.w as usize * 4].iter().copied()).collect()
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

/// `bench --level B --what shot:climate|dial|video|settle|rest [--fps 60] [--secs 10] [--res WxH] [--night]`
/// Prints "begin" and "end" around the measured stretch (tools/bench.py samples nvidia-smi between them), then one JSON line.
fn bench(device: &Device, queue: &Queue, scene: &Scene, size: (u32, u32)) {
    let level = LEVELS.iter().position(|l| Some((*l).to_string()) == arg("--level")).unwrap_or(1) as u32;
    let what = arg("--what").unwrap_or_else(|| "shot:climate".into());
    let fps: f32 = arg("--fps").map(|s| s.parse().unwrap()).unwrap_or(0.0);
    let secs: f32 = arg("--secs").map(|s| s.parse().unwrap()).unwrap_or(10.0);
    let night = std::env::args().any(|a| a == "--night");
    let cache = std::env::args().any(|a| a == "--cache");
    let mut r = renderer(device, queue, scene, size, level);
    let period = queue.get_timestamp_period() as f64 * 1e-6; // ms per tick

    // the frame to draw at time t (seconds)
    let frame_at = |t: f32| -> Params {
        if let Some(shot) = what.strip_prefix("shot:") {
            let s = scene.shot(shot);
            let len = (s.b - s.a) as f32;
            let x = (t * 24.0) % (2.0 * len);
            let f = s.a as f32 + if x > len { 2.0 * len - x } else { x };
            Params { frame: f, cam: scene.cam(shot, f), video_t: VIDEO_AT + t, cache, ..params(scene, shot, level, night) }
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
        if video_only { r.video_frame(&mut e, scene, p); } else { r.render(&mut e, scene, p); }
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
        "level": LEVELS[level as usize], "what": what, "night": night, "res": format!("{}x{}", size.0, size.1), "fps_cap": fps, "cache": cache,
        "frames": drawn, "secs": elapsed, "fps": drawn as f32 / elapsed,
        "gpu_ms_median": pct(&mut total, 0.5), "gpu_ms_p95": pct(&mut total, 0.95), "gpu_ms_mean": mean,
        "passes_ms": breakdown, "settle_ms": settle_ms,
    }));
}
