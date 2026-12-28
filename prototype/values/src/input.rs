//! Keys, pointer and wheel. The pointer is a ray from the viewer, met with each thing's plane at its height,
//! nearest first.
use crate::app::{App, View};
use crate::board::{self, DIAL_SWEEP};
use crate::colour::ACCENTS;
use crate::page::Hot;
use crate::tuner;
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
enum Drag {
    /// A slider of any kind: what, and where the pointer is below the knob's middle (along its travel).
    Slide(Hot, f32),
    /// A dial: what, last angle seen, angle turned since the press, value at the press.
    Turn(Hot, f32, f32, i32),
    Press(String),
}

/// Where the pointer's ray meets the plane of a thing: distance along the ray, and (u, v).
fn meet(app: &App, hot: &Hot, at: (f32, f32)) -> Option<(f32, (f32, f32))> {
    let ray = app.camera.ray(at, app.win.0, app.win.1);
    let (o, d) = (hot.surface.local(ray.0), hot.surface.local_dir(ray.1));
    let t = (hot.z - o[2]) / d[2];
    (t > 0.0).then(|| (t, (o[0] + d[0] * t, o[1] + d[1] * t)))
}

/// The thing under the pointer: a control before what only picks a role, the panel behind them all, and
/// among equals the nearest. A sunk control lies below the face round it and is still the one meant.
pub fn hit(app: &App, at: (f32, f32)) -> Option<Hot> {
    let rank = |id: &str| if interactive(id) { 0 } else if id == "panel" { 2 } else { 1 };
    let mut best: Option<((u8, f32), &Hot)> = None;
    for hot in &app.hots {
        let Some((t, p)) = meet(app, hot, at) else { continue };
        let (cx, cy) = hot.rect.centre();
        let on = if hot.round { (p.0 - cx).hypot(p.1 - cy) <= hot.rect.w * 0.5 } else { hot.rect.has(p) };
        let key = (rank(&hot.id), t);
        if on && best.is_none_or(|b| key < b.0) {
            best = Some((key, hot));
        }
    }
    best.map(|b| b.1.clone())
}

/// Takes part in pointing and pressing (the rest only picks a role for the tuner).
fn interactive(id: &str) -> bool {
    ["live.", "desk.", "menu.", "dialog.", "tune.", "over."].iter().any(|p| id.starts_with(p))
}
fn is_slider(id: &str) -> bool {
    id == "live.slider" || id == "live.scroll" || id.starts_with("tune.") || id.starts_with("over.")
}
fn is_dial(id: &str) -> bool {
    id == "live.dial" || id.starts_with("desk.dial.")
}

/// The pointer's place along a horizontal slider's travel, 0 to 1.
fn along(app: &App, hot: &Hot, at: (f32, f32), grab: f32) -> Option<f32> {
    let (_, p) = meet(app, hot, at)?;
    let (from, len) = board::travel(hot.rect);
    Some(((p.0 - grab - from) / len).clamp(0.0, 1.0))
}

/// Sets a value from 0 to 100; true if it changed.
fn set(v: &mut i32, to: i32) -> bool {
    std::mem::replace(v, to.clamp(0, 100)) != *v
}

fn slide(app: &mut App, hot: &Hot, share: f32) -> bool {
    match hot.id.as_str() {
        "live.slider" => set(&mut app.live.slider, (share * 100.0).round() as i32),
        "live.scroll" => set(&mut app.live.scroll, (share * 100.0).round() as i32),
        id => tuner::slide(app, id, share),
    }
}

fn value_of(app: &App, id: &str) -> f32 {
    match id {
        "live.slider" => app.live.slider as f32 / 100.0,
        "live.scroll" => app.live.scroll as f32 / 100.0,
        id => tuner::share(app, id),
    }
}

fn dial_value<'a>(app: &'a mut App, id: &str) -> Option<&'a mut i32> {
    match id {
        "live.dial" => Some(&mut app.live.dial),
        _ => id.strip_prefix("desk.dial.").and_then(|i| i.parse::<usize>().ok()).and_then(|i| app.desk.volume.get_mut(i)),
    }
}
fn set_dial(app: &mut App, id: &str, v: i32) -> bool {
    dial_value(app, id).is_some_and(|d| set(d, v))
}
/// The pointer's angle round a dial, on the plane of its top.
fn round_dial(app: &App, hot: &Hot, at: (f32, f32)) -> Option<f32> {
    let (_, p) = meet(app, hot, at)?;
    let c = hot.rect.centre();
    Some((p.1 - c.1).atan2(p.0 - c.0))
}

pub fn press(app: &mut App, p: &mut Pointer) -> bool {
    let Some(hot) = hit(app, p.at) else { return false };
    let id = hot.id.clone();
    if let Some(role) = board::role_of(&id) {
        app.role = role;
    }
    if !interactive(&id) {
        return true;
    }
    if !id.starts_with("tune.") && !id.starts_with("over.") {
        app.focus = id.clone();
    }
    if is_slider(&id) {
        // on the knob: hold it where it is. Else the knob comes to the pointer.
        let (from, len) = board::travel(hot.rect);
        let knob = from + len * value_of(app, &id);
        let grab = meet(app, &hot, p.at).map_or(0.0, |m| if (m.1.0 - knob).abs() < 10.0 { m.1.0 - knob } else { 0.0 });
        app.pressed = Some(id);
        if let Some(s) = along(app, &hot, p.at, grab) {
            slide(app, &hot, s);
        }
        p.drag = Some(Drag::Slide(hot, grab));
    } else if is_dial(&id) {
        app.pressed = Some(id.clone());
        let from = dial_value(app, &id).map_or(0, |v| *v);
        p.drag = round_dial(app, &hot, p.at).map(|a| Drag::Turn(hot, a, 0.0, from));
    } else {
        app.pressed = Some(id.clone());
        p.drag = Some(Drag::Press(id));
    }
    true
}

pub fn release(app: &mut App, p: &mut Pointer) -> bool {
    let drag = p.drag.take();
    app.pressed = None;
    match drag {
        Some(Drag::Press(id)) => {
            // a key acts when let go over it
            if hit(app, p.at).is_some_and(|h| h.id == id) {
                activate(app, &id);
            }
            true
        }
        Some(_) => {
            app.hover = hit(app, p.at).map(|h| h.id).filter(|i| interactive(i));
            true
        }
        None => false,
    }
}

pub fn activate(app: &mut App, id: &str) {
    let last = |id: &str| id.rsplit('.').next().and_then(|n| n.parse::<usize>().ok()).unwrap_or(0);
    let l = &mut app.live;
    match id {
        "live.key" => l.key = !l.key,
        "live.icon" => l.icon = !l.icon,
        "live.switch" => l.switch = !l.switch,
        "live.check" => l.check = !l.check,
        "live.badge" => l.chip = !l.chip,
        _ if id.starts_with("live.radio.") => l.radio = last(id),
        _ if id.starts_with("live.strip.") => l.strip = last(id),
        _ if id.starts_with("live.tab.") => l.tab = last(id),
        _ if id.starts_with("live.list.") => l.list = last(id),
        _ if id.starts_with("live.table.") => l.table = last(id),
        _ if id.starts_with("menu.") => l.menu = last(id),
        _ if id.starts_with("desk.mute.") => app.desk.mute[last(id).min(3)] ^= true,
        "desk.key.1" => app.desk.playing ^= true,
        _ => {}
    }
}

pub fn motion(app: &mut App, p: &mut Pointer, at: (f32, f32)) -> bool {
    p.at = at;
    match &p.drag {
        Some(Drag::Slide(hot, grab)) => {
            let (hot, grab) = (hot.clone(), *grab);
            along(app, &hot, at, grab).is_some_and(|s| slide(app, &hot, s))
        }
        Some(Drag::Turn(hot, last, turned, from)) => {
            let (hot, last, turned, from) = (hot.clone(), *last, *turned, *from);
            let Some(now) = round_dial(app, &hot, at) else { return false };
            let step = (now - last + PI).rem_euclid(TAU) - PI;
            // never more than the dial's ends, so that turning back answers at once
            let per = (DIAL_SWEEP.1 - DIAL_SWEEP.0) / 100.0;
            let turned = (turned + step).clamp(-from as f32 * per, (100 - from) as f32 * per);
            let changed = set_dial(app, &hot.id, from + (turned / per).round() as i32);
            p.drag = Some(Drag::Turn(hot, now, turned, from));
            changed
        }
        Some(Drag::Press(id)) => {
            let down = hit(app, at).is_some_and(|h| h.id == *id).then(|| id.clone());
            if app.pressed == down {
                return false;
            }
            app.pressed = down;
            true
        }
        None => {
            let hover = hit(app, at).map(|h| h.id).filter(|i| interactive(i));
            if app.hover == hover {
                return false;
            }
            app.hover = hover;
            true
        }
    }
}

pub fn leave(app: &mut App, p: &mut Pointer) -> bool {
    p.drag.is_none() && app.hover.take().is_some()
}

pub fn wheel(app: &mut App, p: &mut Pointer, d: MouseScrollDelta) -> bool {
    let notches = match d {
        MouseScrollDelta::LineDelta(_, y) => y,
        MouseScrollDelta::PixelDelta(d) => d.y as f32 / 15.0,
    };
    p.wheel += notches;
    let steps = p.wheel.trunc();
    p.wheel -= steps;
    let Some(hot) = hit(app, p.at) else { return false };
    steps != 0.0 && nudge(app, &hot.id, steps as i32)
}

/// One step of a slider or dial.
fn nudge(app: &mut App, id: &str, steps: i32) -> bool {
    if is_dial(id) {
        let v = dial_value(app, id).map_or(0, |v| *v);
        set_dial(app, id, v + steps)
    } else if id == "live.slider" {
        let v = app.live.slider + steps;
        set(&mut app.live.slider, v)
    } else if id == "live.scroll" {
        let v = app.live.scroll + 5 * steps;
        set(&mut app.live.scroll, v)
    } else if id.starts_with("tune.") || id.starts_with("over.") {
        tuner::nudge(app, id, steps)
    } else {
        false
    }
}

/// The controls Tab goes through.
fn stops(app: &App) -> Vec<String> {
    let mut seen: Vec<String> = Vec::new();
    for h in app.hots.iter().filter(|h| interactive(&h.id) && !h.id.starts_with("tune.") && !h.id.starts_with("over.")) {
        if !seen.contains(&h.id) {
            seen.push(h.id.clone());
        }
    }
    seen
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
    match named {
        Some(NamedKey::Space) => app.lean_camera(),
        Some(NamedKey::Escape) => {
            // lets go of what is held and looks straight down again
            (p.drag, app.pressed) = (None, None);
            app.note.clear();
            app.camera.go(0.0, 1.0, 0.0);
        }
        Some(NamedKey::Tab) => {
            let all = stops(app);
            if all.is_empty() {
                return false;
            }
            let i = all.iter().position(|t| *t == app.focus);
            let step = if p.mods.shift_key() { all.len() - 1 } else { 1 };
            app.focus = all[i.map_or(0, |i| (i + step) % all.len())].clone();
        }
        Some(NamedKey::Enter) => {
            let id = app.focus.clone();
            activate(app, &id);
        }
        Some(NamedKey::ArrowLeft | NamedKey::ArrowDown) => {
            let id = app.focus.clone();
            return nudge(app, &id, -1);
        }
        Some(NamedKey::ArrowRight | NamedKey::ArrowUp) => {
            let id = app.focus.clone();
            return nudge(app, &id, 1);
        }
        _ => match ch.as_str() {
            "1" | "2" | "3" | "4" => return app.pick_set(ch.parse::<usize>().unwrap_or(1) - 1),
            "b" => {
                p.drag = None;
                app.set_view(if app.view == View::Board { View::Desk } else { View::Board });
            }
            "n" => app.night = !app.night,
            "g" => app.glass = !app.glass,
            "v" => app.velvet = !app.velvet,
            "a" => app.accent = (app.accent + 1) % ACCENTS.len(),
            "t" => app.tuner = !app.tuner,
            "s" => app.save(),
            "x" => app.reset(),
            "m" => app.anim.reduced = !app.anim.reduced,
            "f" => app.fullscreen = !app.fullscreen,
            "q" => app.quit = true,
            _ => return false,
        },
    }
    true
}
