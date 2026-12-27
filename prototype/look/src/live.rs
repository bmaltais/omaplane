//! The window. Bevy gives the window, input and device; the passes in `render` draw into its swap chain.
//! Nothing is drawn or presented while nothing changes.
use crate::render::{Params, Renderer, LEVELS, SETTLE_SAMPLES};
use crate::scene::{Cam, Scene};
use crate::simple::{Simple, EVERYDAY};
use crate::{arg, DUMP, VIDEO_AT};
use bevy::camera::RenderTarget;
use bevy::ecs::schedule::ScheduleLabel;
use bevy::input::keyboard::Key;
use bevy::input::mouse::{AccumulatedMouseMotion, AccumulatedMouseScroll};
use bevy::prelude::*;
use bevy::render::camera::CameraRenderGraph;
use bevy::render::renderer::{RenderDevice, RenderGraph, RenderGraphSystems, RenderQueue};
use bevy::render::view::window::ExtractedWindow;
use bevy::render::{Extract, ExtractSchedule, RenderApp, RenderStartup};
use bevy::window::{PresentMode, WindowResolution};
use bevy::winit::{UpdateMode, WinitSettings};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};

const SHOTS: [&str; 5] = ["mixer", "climate", "calc", "habitat", "comms"];
const SAMPLES_PER_PRESENT: u32 = 4;
/// Key 7: everyday on screen; once still, the film look (C) is accumulated out of sight and faded in.
const FADE: Duration = Duration::from_millis(250);
const MORPH: u32 = 6;
const HELP: &str = "keys: 1/2/3 level A/B/C · 4 everyday · 5 soft flat · 6 pure flat · 7 everyday, then a fade to the film look when still
      X partial redraw · N day/night · V video light · P play video · O turn the dial · F depth of field (level B: off until asked)
      R resting view · T next shot · Space play the shot · arrows pan · A/D orbit · W/S tilt · Q/E zoom (mouse: drag, wheel) · Esc";

#[derive(Resource, Clone)]
struct Ui {
    level: u32,
    night: bool,
    video_light: bool,
    play_video: bool,
    turn_dial: bool,
    dof: bool,
    /// Level B's own switch, off unless asked for: the blur costs 2.3 ms a frame.
    dof_b: bool,
    partial: bool,
    view: String,
    shot_time: Option<f32>,
    /// counts key and button presses, so that any of them ends the film picture of key 7
    touch: u32,
    video_time: f32,
    dial_time: f32,
    /// pan target, yaw, pitch, distance, lens; `None` = the film's camera of `view`
    orbit: Option<Orbit>,
}
impl Ui {
    /// Depth of field of the level shown (key 3 keeps it while moving, though it moves as B).
    fn dof_shown(&self) -> bool { if self.level == 1 { self.dof_b } else { self.dof } }
}
#[derive(Clone, Copy)]
struct Orbit { target: Vec3, yaw: f32, pitch: f32, dist: f32, lens: f32 }
#[derive(Resource, Clone)]
struct Settled(Arc<AtomicBool>);
#[derive(ScheduleLabel, Debug, Clone, PartialEq, Eq, Hash)]
struct NoPasses;

pub fn run() {
    println!("{HELP}");
    let flag = |f: &str| std::env::args().any(|a| a == f);
    let view = arg("--view").unwrap_or_else(|| "rest".into());
    let ui = Ui {
        level: arg("--key").map(|k| k.parse::<u32>().unwrap() - 1).or_else(|| LEVELS.iter().position(|l| Some((*l).to_string()) == arg("--level")).map(|i| i as u32)).unwrap_or(EVERYDAY),
        partial: !flag("--whole"),
        night: flag("--night"), video_light: true, play_video: flag("--play-video"), turn_dial: flag("--turn-dial"), dof: view != "rest", dof_b: flag("--dof"),
        view, shot_time: flag("--play-shot").then_some(0.0), touch: 0, video_time: VIDEO_AT, dial_time: 0.0, orbit: None,
    };
    let (w, h) = arg("--res").map(|s| { let (a, b) = s.split_once('x').unwrap(); (a.parse().unwrap(), b.parse().unwrap()) }).unwrap_or((1920u32, 1080u32));
    let settled = Settled(Arc::new(AtomicBool::new(false)));
    let mut app = App::new();
    app.add_plugins(DefaultPlugins.set(WindowPlugin {
        primary_window: Some(Window {
            title: "omaplane look (prototype)".into(),
            resolution: WindowResolution::new(w, h).with_scale_factor_override(1.0),
            present_mode: PresentMode::AutoVsync,
            ..default()
        }),
        ..default()
    }))
    .insert_resource(ui)
    .insert_resource(settled.clone())
    .add_systems(Startup, |mut commands: Commands| {
        // a camera only so that Bevy acquires the window's swap chain; it has no passes of its own (no core pipeline)
        commands.spawn((Camera::default(), RenderTarget::default(), Projection::default(), CameraRenderGraph::new(NoPasses)));
    })
    .add_systems(Update, (input, fly, clock, pace).chain());
    let render = app.sub_app_mut(RenderApp);
    render
        .insert_resource(settled)
        .add_systems(RenderStartup, |mut commands: Commands| {
            commands.insert_resource(Live { fade: None, scene: Scene::load(DUMP), renderer: None, simple: None, key: None, changed: Instant::now(), samples: 0, video: f32::NAN, frames: 0, printed: Instant::now(), since: Instant::now() });
        })
        .add_systems(ExtractSchedule, |mut commands: Commands, ui: Extract<Res<Ui>>| commands.insert_resource(ui.clone()))
        .add_systems(RenderGraph, draw.in_set(RenderGraphSystems::Render));
    app.run();
}

fn orbit_of(c: Cam) -> Orbit {
    Orbit { target: c.eye + c.fwd * c.focus, yaw: (-c.right.y).atan2(c.right.x), pitch: (-c.fwd.z).clamp(-1.0, 1.0).asin(), dist: c.focus, lens: c.lens }
}
fn cam_of(o: Orbit, fstop: f32) -> Cam {
    let fwd = Vec3::new(o.pitch.cos() * o.yaw.sin(), o.pitch.cos() * o.yaw.cos(), -o.pitch.sin());
    let right = Vec3::new(o.yaw.cos(), -o.yaw.sin(), 0.0);
    Cam { eye: o.target - fwd * o.dist, right, up: right.cross(fwd), fwd, focus: o.dist, lens: o.lens, fstop }
}

/// The film frame shown: the still frame of the view, or a ping-pong through the shot.
fn frame_of(ui: &Ui, scene: &Scene) -> f32 {
    let s = scene.shot(&ui.view);
    match ui.shot_time {
        Some(t) => {
            let len = (s.b - s.a).max(1) as f32;
            let x = (t * 24.0) % (2.0 * len);
            s.a as f32 + if x > len { 2.0 * len - x } else { x }
        }
        None => s.still as f32,
    }
}

fn input(mut ui: ResMut<Ui>, keys: Res<ButtonInput<Key>>, mouse: Res<ButtonInput<MouseButton>>, mut exit: MessageWriter<AppExit>) {
    if keys.get_just_pressed().next().is_some() || mouse.get_just_pressed().next().is_some() { ui.touch += 1; }
    // logical keys, so the letters are right on any keyboard layout
    let ch = |c: &str| Key::Character(c.into());
    if keys.just_pressed(Key::Escape) { exit.write(AppExit::Success); }
    for (k, l) in [("1", 0), ("2", 1), ("3", 2), ("4", 3), ("5", 4), ("6", 5), ("7", MORPH)] {
        if keys.just_pressed(ch(k)) { ui.level = l; println!("level {}", ["A", "B", "C", "everyday", "soft flat", "pure flat", "everyday + settle"][l as usize]); }
    }
    if keys.just_pressed(ch("x")) { ui.partial = !ui.partial; println!("partial redraw {}", ui.partial); }
    if keys.just_pressed(ch("n")) { ui.night = !ui.night; }
    if keys.just_pressed(ch("v")) { ui.video_light = !ui.video_light; }
    if keys.just_pressed(ch("p")) { ui.play_video = !ui.play_video; }
    if keys.just_pressed(ch("o")) { ui.turn_dial = !ui.turn_dial; }
    if keys.just_pressed(ch("f")) {
        if ui.level == 1 { ui.dof_b = !ui.dof_b; } else { ui.dof = !ui.dof; }
        println!("depth of field {}", ui.dof_shown());
    }
    if keys.just_pressed(ch("r")) { ui.view = "rest".into(); ui.orbit = None; ui.shot_time = None; ui.dof = false; ui.dof_b = false; }
    if keys.just_pressed(ch("t")) {
        let i = SHOTS.iter().position(|s| *s == ui.view).map(|i| i + 1).unwrap_or(0);
        ui.view = SHOTS[i % SHOTS.len()].into();
        ui.orbit = None;
        ui.shot_time = None;
        ui.dof = true;
        println!("shot {}", ui.view);
    }
    if keys.just_pressed(Key::Space) { ui.orbit = None; ui.shot_time = if ui.shot_time.is_some() { None } else { Some(0.0) }; }
}

/// Pan, orbit, tilt and zoom by keys and mouse.
fn fly(mut ui: ResMut<Ui>, keys: Res<ButtonInput<Key>>, mouse: Res<ButtonInput<MouseButton>>, motion: Res<AccumulatedMouseMotion>, wheel: Res<AccumulatedMouseScroll>, time: Res<Time>, mut scene: Local<Option<Scene>>) {
    let ch = |c: &str| Key::Character(c.into());

    let dt = time.delta_secs().min(0.05);
    let axis = |a: Key, b: Key| keys.pressed(b) as i32 as f32 - keys.pressed(a) as i32 as f32;
    let mut pan = Vec2::new(axis(Key::ArrowLeft, Key::ArrowRight), axis(Key::ArrowDown, Key::ArrowUp)) * dt;
    let mut turn = Vec2::new(axis(ch("a"), ch("d")), axis(ch("s"), ch("w"))) * dt;
    let zoom = (axis(ch("e"), ch("q")) * dt - wheel.delta.y * 0.1).clamp(-0.5, 0.5);
    if mouse.pressed(MouseButton::Left) { pan += Vec2::new(-motion.delta.x, motion.delta.y) * 0.001; }
    if mouse.pressed(MouseButton::Right) { turn += Vec2::new(-motion.delta.x, motion.delta.y) * 0.005; }
    if pan != Vec2::ZERO || turn != Vec2::ZERO || zoom != 0.0 {
        let scene = scene.get_or_insert_with(|| Scene::load(DUMP));
        let mut o = ui.orbit.unwrap_or_else(|| orbit_of(scene.cam(&ui.view, frame_of(&ui, scene))));
        let right = Vec3::new(o.yaw.cos(), -o.yaw.sin(), 0.0);
        let ahead = Vec3::new(o.yaw.sin(), o.yaw.cos(), 0.0);
        o.target += (right * pan.x + ahead * pan.y) * o.dist * 0.6;
        o.yaw += turn.x;
        o.pitch = (o.pitch + turn.y).clamp(0.2, std::f32::consts::FRAC_PI_2);
        o.dist = (o.dist * (1.0 + zoom)).clamp(1.5, 45.0);
        ui.orbit = Some(o);
        ui.shot_time = None;
    }
}

fn clock(mut ui: ResMut<Ui>, time: Res<Time<Real>>) {
    let dt = time.delta_secs().min(0.1);
    if ui.play_video { ui.video_time += dt; }
    if ui.turn_dial { ui.dial_time += dt; }
    if let Some(t) = &mut ui.shot_time { *t += dt; }
}

/// Run flat out only while something moves or the picture is still settling; otherwise sleep until an event.
fn pace(ui: Res<Ui>, settled: Res<Settled>, mut winit: ResMut<WinitSettings>, keys: Res<ButtonInput<Key>>, time: Res<Time<Real>>, mut end: Local<Option<f32>>, mut exit: MessageWriter<AppExit>) {
    let moving = ui.play_video || ui.turn_dial || ui.shot_time.is_some() || keys.get_pressed().next().is_some();
    let scripted = arg("--seconds").map(|s| s.parse::<f32>().unwrap());
    let mode = if moving || !settled.0.load(Ordering::Relaxed) {
        UpdateMode::Continuous
    } else {
        UpdateMode::reactive_low_power(Duration::from_secs(if scripted.is_some() { 1 } else { 3600 }))
    };
    winit.focused_mode = mode;
    winit.unfocused_mode = mode;
    // --seconds N: for scripted checks
    if let Some(s) = scripted {
        let end = *end.get_or_insert_with(|| time.elapsed_secs() + s);
        if time.elapsed_secs() > end { exit.write(AppExit::Success); }
    }
}

#[derive(Resource)]
struct Live { fade: Option<Instant>, scene: Scene, renderer: Option<Renderer>, simple: Option<Simple>, key: Option<Vec<u32>>, changed: Instant, samples: u32, video: f32, frames: u32, printed: Instant, since: Instant }

fn draw(mut live: ResMut<Live>, ui: Res<Ui>, device: Res<RenderDevice>, queue: Res<RenderQueue>, settled: Res<Settled>, mut windows: Query<&mut ExtractedWindow>) {
    let Ok(mut window) = windows.single_mut() else { return };
    let (Some(view), Some(format)) = (window.swap_chain_texture_view.clone(), window.swap_chain_texture_view_format) else { return };
    let (w, h) = (window.physical_width, window.physical_height);
    let device: &wgpu::Device = device.wgpu_device();
    let live = &mut *live;
    if live.renderer.as_ref().is_none_or(|r| (r.w, r.h) != (w, h)) {
        live.renderer = Some(Renderer::new(device, &queue, &live.scene, w, h, 2, format));
        live.key = None;
    }
    if ui.level >= EVERYDAY && live.simple.as_ref().is_none_or(|r| (r.w, r.h) != (w, h)) {
        live.simple = Some(Simple::new(device, &queue, &live.scene, w, h, format));
        live.key = None;
    }
    let r = live.renderer.as_mut().unwrap();
    let scene = &live.scene;

    let frame = frame_of(&ui, scene);
    let mut cam = match ui.orbit {
        Some(o) => cam_of(o, scene.cam(&ui.view, frame).fstop),
        None => scene.cam(&ui.view, frame),
    };
    let dof = ui.dof_shown();
    if ui.view == "rest" && dof { cam.fstop = 0.22; }
    let video_t = (ui.video_time * 30.0).floor() / 30.0; // the video runs at 30 frames a second
    let dial = ui.turn_dial.then(|| 236.0 + 36.0 * (ui.dial_time * 2.0).sin());
    // key 7 settles out of sight; while something plays or turns it stays everyday
    let morph = ui.level == MORPH && !ui.play_video && !ui.turn_dial && ui.shot_time.is_none();
    let film = ui.level == 2 || morph;
    let split = ui.level == 2 && ui.play_video;
    if morph { cam.fstop = 0.0; } // no depth of field: everyday has none, and the fade must not blur
    // while anything moves, key 7 is the everyday level
    let level = if ui.level == MORPH { EVERYDAY } else { ui.level };
    let p = Params { cam, frame, dial, level, night: ui.night, video_light: ui.video_light, video_t, dof, sample: 0, split_video: split, settle_mix: 1.0, cache: true };

    // everything that changes the accumulated picture
    let mut key: Vec<u32> = [cam.eye, cam.fwd, cam.right].iter().flat_map(|v| v.to_array()).chain([frame, dial.unwrap_or(-1.0), cam.focus]).map(f32::to_bits).collect();
    key.extend([ui.level, ui.night as u32, ui.video_light as u32, dof as u32, split as u32, if split { 0 } else { video_t.to_bits() }, ui.partial as u32, if ui.level == MORPH { ui.touch } else { 0 }]);
    let changed = live.key.as_ref() != Some(&key);
    let can_settle = film && live.samples < SETTLE_SAMPLES && !changed && live.changed.elapsed() > Duration::from_millis(150);
    if changed { live.fade = None; }

    let mut e = device.create_command_encoder(&Default::default());
    let drew = if changed {
        // moving: level C draws as B
        if ui.level >= EVERYDAY {
            let s = live.simple.as_mut().unwrap();
            s.render(&mut e, &r.queries, scene, &p, ui.partial);
        } else {
            r.render(&mut e, scene, &Params { level: ui.level.min(1), split_video: false, ..p });
        }
        live.key = Some(key);
        live.changed = Instant::now();
        live.samples = 0;
        true
    } else if can_settle {
        let mut last = None;
        for _ in 0..SAMPLES_PER_PRESENT {
            // one submission a sample: the uniforms are written per sample
            let mut one = device.create_command_encoder(&Default::default());
            let s = live.samples;
            let mix = ((s as f32 + 1.0) / 48.0).min(1.0);
            // key 7 keeps everyday on screen meanwhile, and lays the finished picture over it
            let settle_mix = if morph { 1.0 } else { mix * mix * (3.0 - 2.0 * mix) };
            r.render(&mut one, scene, &Params { level: 2, sample: s, settle_mix, ..p });
            last = Some(queue.submit([one.finish()]));
            live.samples += 1;
        }
        // nothing is presented under key 7, so wait here: the queue must not run ahead of the input
        if morph { device.poll(wgpu::PollType::Wait { submission_index: last, timeout: None }).unwrap(); }
        !morph
    } else if morph && live.samples >= SETTLE_SAMPLES && live.fade.is_none_or(|f| f.elapsed() < FADE + Duration::from_millis(100)) {
        live.fade.get_or_insert_with(Instant::now);
        true
    } else if split && live.video != video_t && live.samples >= SETTLE_SAMPLES {
        r.video_frame(&mut e, scene, &Params { level: 2, ..p });
        true
    } else {
        false
    };
    if drew {
        live.video = video_t;
        if ui.level < EVERYDAY {
            r.present(&mut e, &view);
        } else {
            let s = live.simple.as_ref().unwrap();
            s.present(&mut e, &view);
            if let Some(f) = live.fade {
                let mix = (f.elapsed().as_secs_f32() / FADE.as_secs_f32()).min(1.0);
                s.present_over(&mut e, &view, &r.ldr.tex, mix * mix * (3.0 - 2.0 * mix));
            }
        }
        queue.submit([e.finish()]);
        window.present(&queue);
        live.frames += 1;
    }
    let faded = !morph || live.fade.is_some_and(|f| f.elapsed() >= FADE + Duration::from_millis(100));
    settled.0.store(!film || (live.samples >= SETTLE_SAMPLES && faded), Ordering::Relaxed);
    // --count: a line a second (scripted checks of what is drawn at rest)
    if live.printed.elapsed() > Duration::from_secs(1) && std::env::args().any(|a| a == "--count") {
        live.printed = Instant::now();
        println!("t={:.0}s presented {} frames so far (settle samples {})", live.since.elapsed().as_secs_f32(), live.frames, live.samples);
    }
}
