//! Keys, pointer and wheel. The pointer is a ray from the viewer: it is taken into each surface's frame and
//! met with the plane at each element's height, nearest first.
use crate::app::{ANGLES, App, COUNTS, Controls, EYES, Light, Neon, Target};
use crate::scene::*;
use crate::trials::Kind;
use std::f32::consts::{PI, TAU};
use winit::event::{KeyEvent, MouseScrollDelta};
use winit::keyboard::{Key, ModifiersState, NamedKey};

#[derive(Default)]
pub struct Pointer {
    pub at: (f32, f32),
    pub mods: ModifiersState,
    drag: Option<Drag>,
    /// Part of a wheel step, from a touchpad.
    wheel: f32,
}
#[derive(Clone, Copy)]
enum Drag {
    /// Where the pointer was, and where the consoles stood.
    Canvas((f32, f32), (f32, f32)),
    /// Strip, console, pointer below the knob's middle (along the surface).
    Slider(usize, usize, f32),
    /// Strip, console, last angle seen, angle turned since the press, value at the press.
    Turn(usize, usize, f32, f32, i32),
    /// Strip, pointer height and value at the press.
    UpDown(usize, f32, i32),
    Key(Target),
}

/// Where the pointer's ray meets the plane `h` above the surface: distance along the ray, and (u, v).
fn meet(surface: &Surface, ray: ([f32; 3], [f32; 3]), h: f32) -> Option<(f32, (f32, f32))> {
    let (o, d) = (surface.local(ray.0), surface.local_dir(ray.1));
    let t = (h - o[2]) / d[2];
    (t > 0.0).then(|| (t, (o[0] + d[0] * t, o[1] + d[1] * t)))
}

/// What the pointer is on: the thing, its console, and where on that thing's plane.
pub fn hit(app: &App, at: (f32, f32)) -> Option<(Target, usize, (f32, f32))> {
    let ray = app.camera.ray(at, app.win.0, app.win.1);
    let mut best: Option<(f32, Target, usize, (f32, f32))> = None;
    for (n, c) in app.consoles().iter().enumerate() {
        let (front, back) = (c.front(), c.back());
        let mut test = |surface: &Surface, h: f32, target: Target, has: &dyn Fn((f32, f32)) -> bool| {
            if let Some((t, p)) = meet(surface, ray, h)
                && has(p)
                && best.is_none_or(|b| t < b.0)
            {
                best = Some((t, target, n, p));
            }
        };
        let set = app.trial.as_ref().is_some_and(|t| t.kind == Kind::Set);
        for i in 0..STRIPS {
            test(&front, KEY_H, Target::Mute(i), &|p| mute_key(i).has(p));
        }
        for k in 0..3 {
            test(&front, KEY_H, Target::Transport(k), &|p| transport_key(k).has(p));
        }
        if set {
            test(&front, KEY_H, Target::Done, &|p| done_key().has(p));
        }
        test(&front, 0.0, Target::Panel, &|p| Rect::new(0.0, 0.0, WIDTH, FRONT).has(p));
        for i in 0..STRIPS {
            if app.controls.dials() {
                let (cx, cy) = dial_centre(i);
                test(&back, DIAL_H, Target::Dial(i), &|p| (p.0 - cx).hypot(p.1 - cy) <= DIAL_R);
                test(&back, 0.0, Target::Dial(i), &|p| (p.0 - cx).hypot(p.1 - cy) <= ARC_R + 6.0);
            }
            if app.controls.sliders() {
                test(&back, KNOB_H, Target::Slider(i), &|p| knob(i, app.volume[i]).grow(2.0).has(p));
                test(&back, 0.0, Target::Slider(i), &|p| slider_area(i).has(p));
            }
            test(&back, -0.01, Target::Strip(i), &|p| strip_area(i).has(p));
        }
        test(&back, -0.02, Target::Panel, &|p| Rect::new(0.0, 0.0, WIDTH, BACK).has(p));
    }
    best.map(|(_, target, n, p)| (target, n, p))
}

fn usable(app: &App, t: Target) -> bool {
    app.trial.as_ref().is_none_or(|trial| trial.allows(t))
}

fn set(app: &mut App, i: usize, v: i32) -> bool {
    let v = v.clamp(0, 100);
    std::mem::replace(&mut app.volume[i], v) != v
}

/// Where the pointer is on the plane `h` above a console's leaning panel.
fn on_back(app: &App, console: usize, h: f32, at: (f32, f32)) -> Option<(f32, f32)> {
    let c = *app.consoles().get(console)?;
    meet(&c.back(), app.camera.ray(at, app.win.0, app.win.1), h).map(|(_, p)| p)
}

/// The pointer's angle round a dial, on the plane of its top.
fn round_dial(app: &App, console: usize, i: usize, at: (f32, f32)) -> Option<f32> {
    let p = on_back(app, console, DIAL_H, at)?;
    let centre = dial_centre(i);
    Some((p.1 - centre.1).atan2(p.0 - centre.0))
}

pub fn press(app: &mut App, p: &mut Pointer) -> bool {
    let found = hit(app, p.at);
    let canvas = Drag::Canvas(p.at, app.pan);
    if app.trial.as_ref().is_some_and(|t| t.kind == Kind::Read) {
        // any part of a strip names it
        if let Some((Target::Dial(i) | Target::Slider(i) | Target::Mute(i) | Target::Strip(i), ..)) = found {
            app.answer(Some(i));
            return true;
        }
        return false;
    }
    let in_trial = app.trial.is_some();
    let Some((target, console, _)) = found else {
        p.drag = (!in_trial).then_some(canvas);
        return false;
    };
    if matches!(target, Target::Panel | Target::Strip(_)) {
        p.drag = (!in_trial).then_some(canvas);
        return false;
    }
    if !usable(app, target) {
        return false;
    }
    app.focus = target;
    match target {
        Target::Slider(i) => {
            // on the knob: hold it where it is. Else: the knob comes to the pointer. Both at the knob's
            // height, as it is dragged, or a press in the groove leaves it off the pointer.
            let Some(at) = on_back(app, console, KNOB_H, p.at) else { return false };
            let on_knob = knob(i, app.volume[i]).grow(2.0).has(at);
            let grab = if on_knob { at.1 - knob_v(app.volume[i]) } else { 0.0 };
            p.drag = Some(Drag::Slider(i, console, grab));
            if !on_knob {
                set(app, i, value_at(at.1));
            }
        }
        Target::Dial(i) => {
            p.drag = if app.updown { Some(Drag::UpDown(i, p.at.1, app.volume[i])) } else { round_dial(app, console, i, p.at).map(|a| Drag::Turn(i, console, a, 0.0, app.volume[i])) };
        }
        _ => {
            app.pressed = Some(target);
            p.drag = Some(Drag::Key(target));
        }
    }
    true
}

pub fn release(app: &mut App, p: &mut Pointer) -> bool {
    let Some(Drag::Key(t)) = p.drag.take() else { return false };
    app.pressed = None;
    // a key acts when let go over it
    if hit(app, p.at).is_some_and(|h| h.0 == t) {
        activate(app, t);
    }
    true
}

fn activate(app: &mut App, t: Target) {
    match t {
        Target::Mute(i) => app.mute[i] = !app.mute[i],
        Target::Transport(1) => app.playing = !app.playing,
        Target::Done => app.answer(None),
        _ => {}
    }
}

pub fn motion(app: &mut App, p: &mut Pointer, at: (f32, f32)) -> bool {
    p.at = at;
    match p.drag {
        Some(Drag::Canvas(from, pan)) => {
            let to = ((pan.0 + at.0 - from.0).round(), (pan.1 + at.1 - from.1).round());
            std::mem::replace(&mut app.pan, to) != to
        }
        Some(Drag::Slider(i, console, grab)) => on_back(app, console, KNOB_H, at).is_some_and(|q| set(app, i, value_at(q.1 - grab))),
        Some(Drag::Turn(i, console, last, turned, from)) => {
            let Some(now) = round_dial(app, console, i, at) else { return false };
            let step = (now - last + PI).rem_euclid(TAU) - PI;
            // never more than the dial's ends, so that turning back answers at once
            let per = (SWEEP.1 - SWEEP.0) / 100.0;
            let turned = (turned + step).clamp(-from as f32 * per, (100 - from) as f32 * per);
            p.drag = Some(Drag::Turn(i, console, now, turned, from));
            set(app, i, from + (turned / per).round() as i32)
        }
        Some(Drag::UpDown(i, y, from)) => set(app, i, from + ((y - at.1) / TRAVEL * 100.0).round() as i32),
        Some(Drag::Key(t)) => {
            let down = hit(app, at).is_some_and(|h| h.0 == t).then_some(t);
            std::mem::replace(&mut app.pressed, down) != down
        }
        None => {
            let hover = hit(app, at).map(|h| h.0).filter(|&t| matches!(t, Target::Mute(_) | Target::Transport(_) | Target::Done) && usable(app, t));
            std::mem::replace(&mut app.hover, hover) != hover
        }
    }
}

pub fn wheel(app: &mut App, p: &mut Pointer, d: MouseScrollDelta) -> bool {
    let notches = match d {
        MouseScrollDelta::LineDelta(_, y) => y,
        MouseScrollDelta::PixelDelta(d) => d.y as f32 / 15.0,
    };
    p.wheel += notches;
    let steps = p.wheel.trunc();
    p.wheel -= steps;
    match hit(app, p.at) {
        Some((t @ (Target::Dial(i) | Target::Slider(i)), ..)) if usable(app, t) && steps != 0.0 => {
            app.focus = t;
            set(app, i, app.volume[i] + steps as i32);
            true
        }
        _ => false,
    }
}

fn next<T: PartialEq + Copy>(all: &[T], now: T) -> T {
    all[(all.iter().position(|&x| x == now).unwrap_or(0) + 1) % all.len()]
}

/// The controls Tab goes through.
fn stops(app: &App) -> Vec<Target> {
    let mut v = Vec::new();
    for i in 0..STRIPS {
        if app.controls.dials() {
            v.push(Target::Dial(i));
        }
        if app.controls.sliders() {
            v.push(Target::Slider(i));
        }
    }
    v.extend((0..STRIPS).map(Target::Mute));
    v.extend((0..3).map(Target::Transport));
    v
}

fn eye(app: &mut App, d: isize) {
    let i = EYES.iter().position(|&e| e == app.camera.eye).unwrap_or(2) as isize;
    app.camera.eye = EYES[(i + d).clamp(0, EYES.len() as isize - 1) as usize];
}
fn zoom_by(app: &mut App, k: f32) {
    let (tilt, zoom) = app.camera.target();
    app.camera.go(tilt, zoom * k, 0.2);
}
fn tilt_by(app: &mut App, d: f32) {
    let (tilt, zoom) = app.camera.target();
    app.camera.go(tilt + d, zoom, 0.2);
}
/// True if the page must be drawn again.
pub fn key(app: &mut App, p: &mut Pointer, ev: &KeyEvent) -> bool {
    let named = match &ev.logical_key {
        Key::Named(n) => Some(*n),
        _ => None,
    };
    let ch = match &ev.logical_key {
        Key::Character(c) => c.to_lowercase(),
        _ => String::new(),
    };
    let far = if p.mods.shift_key() { 100.0 } else { 20.0 };
    // during a trial only these work, so that its record stays true
    match named {
        Some(NamedKey::Escape) => {
            // what is held must not carry into the restored values, or into the next round
            p.drag = None;
            app.leave_trial();
            app.results.clear();
            return true;
        }
        Some(NamedKey::Space) if app.trial.is_some() => {
            // a key held down must not run through the rounds
            if !ev.repeat {
                p.drag = None;
                app.answer(None);
            }
            return true;
        }
        _ if app.trial.is_some() => return false,
        _ => {}
    }
    match named {
        Some(NamedKey::Space) => app.lean_camera(),
        Some(NamedKey::ArrowLeft) => app.pan.0 -= far,
        Some(NamedKey::ArrowRight) => app.pan.0 += far,
        Some(NamedKey::ArrowUp) => app.pan.1 -= far,
        Some(NamedKey::ArrowDown) => app.pan.1 += far,
        Some(NamedKey::Tab) => {
            let all = stops(app);
            let i = all.iter().position(|&t| t == app.focus);
            let step = if p.mods.shift_key() { all.len() - 1 } else { 1 };
            app.focus = all[i.map_or(0, |i| (i + step) % all.len())];
        }
        Some(NamedKey::Enter) => activate(app, app.focus),
        _ => match ch.as_str() {
            "1" | "2" | "3" | "4" | "5" | "6" => app.angle = ANGLES[ch.parse::<usize>().unwrap_or(1) - 1],
            "t" => app.light = next(&Light::ALL, app.light),
            "m" => app.neon = next(&Neon::ALL, app.neon),
            "n" => app.night = !app.night,
            "q" => app.place(-1.0),
            "w" => app.place(0.0),
            "e" => app.place(1.0),
            "c" => app.count = next(&COUNTS, app.count),
            "v" => app.controls = next(&[Controls::Both, Controls::Dial, Controls::Slider], app.controls),
            "d" => app.updown = !app.updown,
            "[" => eye(app, -1),
            "]" => eye(app, 1),
            "p" => app.frozen = !app.frozen,
            "h" => app.help = !app.help,
            "i" => tilt_by(app, 5.0),
            "k" => tilt_by(app, -5.0),
            "o" => zoom_by(app, 1.1),
            "l" => zoom_by(app, 1.0 / 1.1),
            "0" => app.camera.go(0.0, 1.0, 0.4),
            "r" | "f" => {
                p.drag = None;
                app.start_trial(if ch == "r" { Kind::Set } else { Kind::Read });
            }
            "+" | "=" | "-" => {
                let (Target::Dial(i) | Target::Slider(i)) = app.focus else { return false };
                return set(app, i, app.volume[i] + if ch == "-" { -1 } else { 1 });
            }
            _ => return false,
        },
    }
    true
}
