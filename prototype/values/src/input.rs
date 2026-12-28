//! Keys, pointer and wheel. The pointer is a ray from the viewer, met with each thing's plane at its height,
//! nearest first.
use crate::app::{App, Name, Naming, View, Way};
use crate::board::{self, DIAL_SWEEP};
use crate::colour::ACCENTS;
use crate::look::NAME_MAX;
use crate::menu::{self, Verb};
use crate::menuview;
use crate::mode;
use crate::page::Hot;
use crate::panel::{self, setting_of};
use crate::settings::{self, ALL, Kind};
use crate::things;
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
    /// The pointer is in the window.
    inside: bool,
}
enum Drag {
    /// A slider of any kind: what, and where the pointer is below the knob's middle (along its travel).
    Slide(Hot, f32),
    /// A dial: what, last angle seen, angle turned since the press, value at the press.
    Turn(Hot, f32, f32, i32),
    Press(String),
    /// A thing picked in settings mode: its card rises when let go over it.
    Pick(Hot),
    /// The list's scrollbar.
    Scroll(Hot),
    /// A handle of the copy: the setting, where the pointer was and the value then.
    Pull(usize, (f32, f32), f32),
    /// The sun on its dome.
    Sun(Hot),
}

/// Where the pointer's ray meets the plane of a thing: distance along the ray, and (u, v).
fn meet(app: &App, hot: &Hot, at: (f32, f32)) -> Option<(f32, (f32, f32))> {
    let ray = app.camera.ray(at, app.win.0, app.win.1);
    let (o, d) = (hot.surface.local(ray.0), hot.surface.local_dir(ray.1));
    let t = (hot.z - o[2]) / d[2];
    (t > 0.0).then(|| (t, (o[0] + d[0] * t, o[1] + d[1] * t)))
}

/// The thing under the pointer: a control before what it lies on (a group's face, a tray, a panel), and
/// among equals the nearest. A sunk control lies below the face round it and is still the one meant.
pub fn hit(app: &App, at: (f32, f32)) -> Option<Hot> {
    // an open menu is all there is to point at
    if app.ui.menu.is_some() {
        return menuview::under(app, at);
    }
    let rank = |id: &str| {
        if id.starts_with("group.") || id.starts_with("thing.") {
            1
        } else if interactive(id) {
            0
        } else if id.starts_with("panel") {
            3
        } else {
            2
        }
    };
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

/// Takes part in pointing and pressing (the rest only picks a role for the tuner, or lies behind).
pub fn interactive(id: &str) -> bool {
    const KINDS: [&str; 28] = ["m.", "thing.", "h.", "a.", "goto.", "state.", "live.", "desk.", "menu.", "dialog.", "tune.", "over.", "s.", "f.", "r.", "go.", "back.", "group.", "groupback.", "look.", "preset.", "search", "pname", "way.", "path.", "scroll.", "trayx.", "mode."];
    KINDS.iter().any(|p| id.starts_with(p)) || matches!(id, "undo" | "redo" | "home" | "compare" | "putaway" | "surface" | "sun" | "more" | "cardx" | "lining") || id.starts_with("gauge.")
}
/// A setting's own slider on the panel.
fn knob(id: &str) -> Option<usize> {
    let (i, _) = setting_of(id).filter(|_| id.starts_with("s.") || id.starts_with("f.") || id.starts_with("r.") || id.starts_with("a."))?;
    matches!(ALL[i].kind, Kind::Percent | Kind::Degrees | Kind::Number).then_some(i)
}
fn is_slider(id: &str) -> bool {
    id == "live.slider" || id == "live.scroll" || id.starts_with("tune.") || id.starts_with("over.") || knob(id).is_some()
}
fn is_dial(id: &str) -> bool {
    id == "live.dial" || id.starts_with("desk.dial.")
}
/// The id that holds the focus for a thing: one of several choices is one stop.
pub fn stop_of(id: &str) -> String {
    match setting_of(id) {
        Some((i, Some(_))) => format!("{}.{}", id.split('.').next().unwrap_or("s"), ALL[i].id()),
        _ => id.to_owned(),
    }
}

/// The pointer's place along a horizontal slider's travel, 0 to 1.
fn along(app: &App, hot: &Hot, at: (f32, f32), grab: f32) -> Option<f32> {
    let (_, p) = meet(app, hot, at)?;
    let (from, len) = board::travel(hot.rect, board::knob_of(app.set(), &hot.id));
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
        id => match knob(id) {
            Some(i) => {
                let (lo, hi, _) = ALL[i].range;
                app.set_value(i, lo + (hi - lo) * share)
            }
            None => tuner::slide(app, id, share),
        },
    }
}

fn value_of(app: &App, id: &str) -> f32 {
    match id {
        "live.slider" => app.live.slider as f32 / 100.0,
        "live.scroll" => app.live.scroll as f32 / 100.0,
        id => match knob(id) {
            Some(i) => {
                let (lo, hi, _) = ALL[i].range;
                ((app.value(i) - lo) / (hi - lo)).clamp(0.0, 1.0)
            }
            None => tuner::share(app, id),
        },
    }
}

fn set_dial(app: &mut App, id: &str, v: i32) -> bool {
    app.value_mut(id).is_some_and(|d| set(d, v))
}
/// The pointer's angle round a dial, on the plane of its top.
fn round_dial(app: &App, hot: &Hot, at: (f32, f32)) -> Option<f32> {
    let (_, p) = meet(app, hot, at)?;
    let c = hot.rect.centre();
    Some((p.1 - c.1).atan2(p.0 - c.0))
}

pub fn press(app: &mut App, p: &mut Pointer) -> bool {
    app.ui.mode.used();
    let under = hit(app, p.at);
    // nothing that was waited for comes under a button that is down
    menu::hold(app);
    if let Some(m) = app.ui.menu.as_ref() {
        // in a sun, a click where it was asked for takes the chosen one, even where the edge has moved the
        // centre away; once the pointer has left that spot, what is seen there is what is clicked
        if m.sun && (p.at.0 - m.at.0).hypot(p.at.1 - m.at.1) < menu::SPOT && (!m.moved || under.is_none()) {
            activate(app, "m.c");
            return true;
        }
        match under {
            Some(hot) => {
                app.pressed = Some(hot.id.clone());
                p.drag = Some(Drag::Press(hot.id));
            }
            // a press beside the menu only closes it
            None => _ = menu::close(app),
        }
        return true;
    }
    // a press outside the card puts it away, and does what it does
    let put_away = things::is_open(app) && !on_card(app, p.at) && things::close(app);
    let Some(hot) = under else { return put_away };
    let id = hot.id.clone();
    // in settings mode a click picks a thing and does not operate it
    if app.ui.mode.on() && mode::takes(&id) {
        p.drag = Some(Drag::Pick(hot));
        return true;
    }
    if let Some(role) = board::role_of(&id) {
        app.role = role;
    }
    if !interactive(&id) {
        return true;
    }
    if !id.starts_with("tune.") && !id.starts_with("over.") && !id.starts_with("scroll.") && !matches!(id.as_str(), "undo" | "redo" | "compare") {
        app.focus = stop_of(&id);
    }
    if id == "sun" {
        app.pressed = Some(id);
        app.begin();
        shine(app, &hot, p.at);
        p.drag = Some(Drag::Sun(hot));
    } else if let Some((i, _)) = setting_of(&id).filter(|_| id.starts_with("h.")) {
        app.pressed = Some(id);
        app.begin();
        p.drag = Some(Drag::Pull(i, p.at, app.value(i)));
    } else if id == "compare" {
        app.compare = true;
        app.pressed = Some(id.clone());
        p.drag = Some(Drag::Press(id));
    } else if id == "scroll.bar" {
        app.pressed = Some(id);
        scroll_to(app, &hot, p.at);
        p.drag = Some(Drag::Scroll(hot));
    } else if is_slider(&id) {
        // on the knob: hold it where it is. Else the knob comes to the pointer.
        let knob = board::knob_of(app.set(), &id);
        let (from, len) = board::travel(hot.rect, knob);
        let at = from + len * value_of(app, &id);
        let grab = meet(app, &hot, p.at).map_or(0.0, |m| if (m.1.0 - at).abs() < (knob * 0.5).max(10.0) { m.1.0 - at } else { 0.0 });
        app.pressed = Some(id);
        app.begin();
        if let Some(s) = along(app, &hot, p.at, grab) {
            slide(app, &hot, s);
        }
        p.drag = Some(Drag::Slide(hot, grab));
    } else if is_dial(&id) {
        app.pressed = Some(id.clone());
        let from = app.value_mut(&id).map_or(0, |v| *v);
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
        Some(Drag::Press(id)) if id == "compare" => {
            app.compare = false;
            true
        }
        Some(Drag::Pick(hot)) => {
            // by the place it was seen in: a card going away may lie over it for a moment
            if meet(app, &hot, p.at).is_some_and(|m| hot.rect.has(m.1)) {
                let (u, v) = hot.rect.centre();
                let from = app.camera.project(hot.surface.world([u, v, hot.z]), app.win.0, app.win.1);
                mode::pick(app, &hot.id, from);
            }
            true
        }
        Some(Drag::Press(id)) => {
            // a key acts when let go over it
            if hit(app, p.at).is_some_and(|h| h.id == id) {
                activate(app, &id);
            }
            true
        }
        Some(drag) => {
            if matches!(drag, Drag::Slide(..) | Drag::Pull(..) | Drag::Sun(_)) {
                app.end();
            }
            app.hover = hit(app, p.at).map(|h| h.id).filter(|i| interactive(i));
            true
        }
        None => false,
    }
}

/// The pointer is over the card (or there is none to be outside of).
fn on_card(app: &App, at: (f32, f32)) -> bool {
    app.hots.iter().filter(|h| h.id == "float.card").any(|h| meet(app, h, at).is_some_and(|m| h.rect.has(m.1)))
}

/// The light comes from where the sun is put.
fn shine(app: &mut App, hot: &Hot, at: (f32, f32)) -> bool {
    let Some((_, p)) = meet(app, hot, at) else { return false };
    let (direction, height) = things::sun_at(hot.rect.centre(), hot.rect.w * 0.5 - 4.0, p);
    let a = app.over(crate::sets::Over::LightDirection, direction);
    app.over(crate::sets::Over::LightHeight, height) || a
}

/// A right click: the menu of the thing there, or of the bare surface; with a menu open, closes it.
pub fn context(app: &mut App, p: &mut Pointer) -> bool {
    app.ui.mode.used();
    if app.view != View::Settings || p.drag.is_some() {
        return false;
    }
    if menu::close(app) {
        return true;
    }
    let under = hit(app, p.at).map(|h| h.id);
    if things::is_open(app) && on_card(app, p.at) {
        return false;
    }
    let thing = under.filter(|id| menu::is_thing(id));
    if thing.is_none() && !app.ui.panel_away && p.at.0 >= panel::PANEL.x {
        return false;
    }
    menu::open(app, thing.as_deref(), Some(p.at));
    true
}

/// The menu key and Shift+F10: the menu of the focused thing, else of the surface.
fn context_of_focus(app: &mut App) {
    let thing = Some(app.focus.clone()).filter(|f| menu::is_thing(f));
    menu::open(app, thing.as_deref(), None);
}

fn scroll_to(app: &mut App, hot: &Hot, at: (f32, f32)) -> bool {
    let Some((_, p)) = meet(app, hot, at) else { return false };
    let share = ((p.1 - hot.rect.y - 20.0) / (hot.rect.h - 40.0)).clamp(0.0, 1.0);
    let to = (share * app.ui.scroll_max as f32).round() as usize;
    std::mem::replace(&mut app.ui.scroll, to) != to
}

// ---- the settings panel ----

pub fn set_way(app: &mut App, way: Way) {
    app.ui.way = way;
    app.ui.open.clear();
    app.ui.shutting.clear();
    app.ui.scroll = 0;
}

fn open_path(app: &mut App, group: &str) {
    app.ui.shutting.clear();
    if app.ui.way == Way::Unfold {
        for g in settings::path(group) {
            if !app.ui.open.contains(&g) {
                app.ui.open.push(g);
            }
        }
    } else {
        app.ui.open = settings::path(group);
    }
}

/// Closes a group and what is open in it.
fn close(app: &mut App, group: &str) {
    let going: Vec<_> = app.ui.open.iter().copied().filter(|g| settings::within(g, group)).collect();
    app.ui.shutting.extend(going);
    app.ui.open.retain(|g| !settings::within(g, group));
    if app.ui.way == Way::Spill {
        app.ui.scroll = 0;
    }
    app.ui.reveal = true;
}

pub fn toggle_group(app: &mut App, group: &str) {
    if app.ui.open.contains(&group) {
        close(app, group);
    } else if panel::openable(group) && app.ui.way != Way::Flat {
        open_path(app, group);
        if app.ui.way == Way::Spill {
            app.ui.scroll = 0;
        }
        app.ui.reveal = true;
    }
}

/// A search result is chosen: the search closes, the groups that hold the setting open, and it has the focus.
fn choose(app: &mut App, i: usize) {
    if app.ui.panel_away {
        things::lead_to(app, i);
        return;
    }
    let s = &ALL[i];
    let id = s.id();
    let on_face = app.ui.way != Way::Flat && settings::group(s.group).face.contains(&id.as_str());
    app.ui.query.clear();
    app.ui.open.clear();
    app.ui.scroll = 0;
    let path = settings::path(s.group);
    if on_face {
        if path.len() > 1 {
            open_path(app, path[path.len() - 2]);
        }
        app.focus = format!("f.{id}");
    } else {
        if app.ui.way != Way::Flat {
            open_path(app, s.group);
        }
        app.focus = format!("s.{id}");
    }
    app.ui.reveal = true;
}

fn start_naming(app: &mut App, what: Naming) {
    let text = if what == Naming::Rename { app.look.clone() } else { String::new() };
    app.ui.naming = Some(Name { what, marked: !text.is_empty(), text });
    app.focus = "pname".into();
}
fn confirm_name(app: &mut App) {
    let Some(n) = app.ui.naming.take() else { return };
    let done = match n.what {
        Naming::SaveAs => app.save_as(&n.text),
        Naming::Rename => app.rename(&n.text),
    };
    if done || !n.text.trim().is_empty() {
        app.focus = format!("look.{}", app.shelf().iter().position(|p| p.name == app.look).unwrap_or(0));
    } else {
        app.ui.naming = Some(n);
    }
}
fn cancel_name(app: &mut App) {
    if let Some(n) = app.ui.naming.take() {
        app.focus = if n.what == Naming::SaveAs { "preset.saveas" } else { "preset.rename" }.into();
    }
}

fn panel_activate(app: &mut App, id: &str) -> bool {
    let tail = id.split_once('.').map_or("", |t| t.1);
    if let Some((i, choice)) = setting_of(id) {
        if id.starts_with("go.") {
            choose(app, i);
        } else if id.starts_with("back.") {
            app.put_back(i);
            let to = if searching_focus(app) { "r." } else if things::is_open(app) { "a." } else { "s." };
            app.focus = app.focus.replace("back.", to);
        } else {
            match (ALL[i].kind, choice) {
                (Kind::Switch(_) | Kind::Accent | Kind::Choice(_) | Kind::Tint, Some(n)) => _ = app.set_value(i, n as f32),
                (Kind::Switch(_), None) => _ = app.set_value(i, 1.0 - app.value(i).round()),
                (Kind::Accent, None) => _ = app.step_value(i, 1),
                (Kind::Choice(_) | Kind::Tint, None) => _ = app.set_value(i, (app.value(i) + 1.0).rem_euclid(ALL[i].range.1 + 1.0)),
                _ => {}
            }
        }
        return true;
    }
    match id {
        "mode.done" => app.ui.mode.leave(),
        "putaway" => {
            app.ui.panel_away ^= true;
            app.ui.query.clear();
            app.ui.card = None;
            app.focus = if app.ui.panel_away { "putaway".into() } else { "look.0".into() };
        }
        "surface" => things::open(app, None, (300.0, 200.0)),
        "cardx" => _ = things::close(app),
        "more" => {
            if let Some(c) = app.ui.card.as_mut() {
                c.more ^= true;
            }
        }
        "search.open" => {
            app.ui.card = None;
            app.focus = "search".into();
        }
        _ if id.starts_with("state.") => {
            let n = tail.parse::<usize>().unwrap_or(0);
            if let Some(c) = app.ui.card.as_mut() {
                c.state = n.min(3);
            }
        }
        _ if id.starts_with("goto.") => {
            let group = settings::group(tail).id;
            if app.ui.panel_away {
                if let Some(i) = settings::own(group).next() {
                    things::lead_to(app, i);
                }
            } else {
                app.ui.query.clear();
                app.ui.open.clear();
                app.ui.scroll = 0;
                if app.ui.way != Way::Flat {
                    open_path(app, group);
                }
                if let Some(i) = settings::own(group).next() {
                    let on_face = app.ui.way != Way::Flat && settings::group(group).face.contains(&ALL[i].id().as_str());
                    app.focus = format!("{}.{}", if on_face { "f" } else { "s" }, ALL[i].id());
                }
                app.ui.reveal = true;
            }
        }
        "undo" => _ = app.undo(),
        "redo" => _ = app.redo(),
        "home" => _ = app.home(),
        "compare" => app.compare ^= true,
        "preset.saveas" => start_naming(app, Naming::SaveAs),
        "preset.rename" if !app.current().built_in() => start_naming(app, Naming::Rename),
        "preset.over" => _ = app.overwrite(),
        "preset.copy" => _ = app.copy(),
        "preset.delete" => _ = app.delete(),
        "preset.ok" => confirm_name(app),
        "preset.cancel" => cancel_name(app),
        "search" | "pname" => {
            if let Some(n) = app.ui.naming.as_mut() {
                n.marked = false;
            }
        }
        "search.clear" => {
            app.ui.query.clear();
            app.ui.scroll = 0;
            app.focus = "search".into();
        }
        _ if id.starts_with("look.") => {
            let name = tail.parse::<usize>().ok().and_then(|n| app.shelf().get(n).map(|p| p.name.clone()));
            if let Some(name) = name {
                app.pick_look(&name);
            }
        }
        _ if id.starts_with("way.") => {
            let way = tail.parse::<usize>().ok().and_then(|n| Way::ALL.get(n).copied());
            if let Some(way) = way {
                set_way(app, way);
            }
        }
        _ if id.starts_with("groupback.") => {
            app.put_back_group(tail);
            app.focus = format!("f.{}", settings::group(tail).face[0]);
        }
        _ if id.starts_with("group.") => toggle_group(app, settings::group(tail).id),
        _ if id.starts_with("trayx.") => {
            close(app, tail);
            app.focus = format!("group.{tail}");
        }
        "path.root" => {
            app.ui.open.clear();
            app.ui.scroll = 0;
        }
        _ if id.starts_with("path.") => {
            app.ui.open = settings::path(settings::group(tail).id);
            app.ui.scroll = 0;
        }
        _ => return false,
    }
    true
}
fn searching_focus(app: &App) -> bool {
    !app.ui.query.is_empty()
}

pub fn activate(app: &mut App, id: &str) {
    if let Some(entry) = id.strip_prefix("m.") {
        if let Some(i) = entry.strip_prefix("s.").and_then(|n| n.parse().ok()) {
            menu::take_sub(app, i);
        } else if let Ok(i) = entry.parse() {
            menu::take(app, i);
        } else if entry == "b" || entry.starts_with("b.") {
            menu::leave(app, false);
        } else if entry == "c" {
            menu::take_chosen(app);
        }
        return;
    }
    if app.view == View::Settings && panel_activate(app, id) {
        return;
    }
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
    (p.at, p.inside) = (at, true);
    match &p.drag {
        Some(Drag::Slide(hot, grab)) => {
            let (hot, grab) = (hot.clone(), *grab);
            along(app, &hot, at, grab).is_some_and(|s| slide(app, &hot, s))
        }
        Some(Drag::Sun(hot)) => {
            let hot = hot.clone();
            shine(app, &hot, at)
        }
        Some(Drag::Pull(i, from, was)) => {
            let (i, from, was) = (*i, *from, *was);
            let Some(((dx, dy), per)) = things::pull(app, i) else { return false };
            let by = (at.0 - from.0) * dx + (at.1 - from.1) * dy;
            app.set_value(i, was + by * per)
        }
        Some(Drag::Scroll(hot)) => {
            let hot = hot.clone();
            scroll_to(app, &hot, at)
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
        Some(Drag::Pick(_)) => false,
        Some(Drag::Press(id)) => {
            let down = hit(app, at).is_some_and(|h| h.id == *id).then(|| id.clone());
            if app.pressed == down {
                return false;
            }
            app.pressed = down;
            true
        }
        None => {
            let shaping = app.ui.mode.on();
            let hover = hit(app, at).map(|h| h.id).filter(|i| interactive(i) || (shaping && mode::takes(i)));
            // a menu hears every movement: it waits for the pointer to rest
            let changed = app.ui.menu.is_some() && menu::point(app, at, hover.as_deref());
            let fresh = app.hover != hover;
            if fresh {
                app.hover = hover;
            }
            fresh || changed
        }
    }
}

pub fn leave(app: &mut App, p: &mut Pointer) -> bool {
    p.inside = false;
    menu::hold(app);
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
    if steps == 0.0 {
        return false;
    }
    app.ui.mode.used();
    // over a menu the wheel turns the menu and nothing else
    if app.ui.menu.is_some() {
        menu::wheel(app, -steps as i32);
        return true;
    }
    let under = hit(app, p.at);
    // over the settings app the wheel scrolls the list and never changes a setting by the way
    if app.view == View::Settings && (p.at.0 >= panel::PANEL.x || under.as_ref().is_some_and(|h| h.id == "float.tray")) {
        let to = (app.ui.scroll as i32 - 2 * steps as i32).clamp(0, app.ui.scroll_max as i32) as usize;
        app.hover = None;
        return std::mem::replace(&mut app.ui.scroll, to) != to;
    }
    let Some(hot) = under else { return false };
    // nor is a thing turned by the wheel in settings mode
    if app.ui.mode.on() && mode::takes(&hot.id) {
        return false;
    }
    nudge(app, &hot.id, steps as i32)
}

/// One step of a slider or dial.
fn nudge(app: &mut App, id: &str, steps: i32) -> bool {
    if is_dial(id) {
        let v = app.value_mut(id).map_or(0, |v| *v);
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
    if app.view == View::Settings {
        return panel::stops(app);
    }
    let mut seen: Vec<String> = Vec::new();
    for h in app.hots.iter().filter(|h| interactive(&h.id) && !h.id.starts_with("tune.") && !h.id.starts_with("over.")) {
        if !seen.contains(&h.id) {
            seen.push(h.id.clone());
        }
    }
    seen
}

/// Moves the focus `by` places; with `rows`, only to the main thing of each row: a setting's control, or a
/// result's name.
fn walk(app: &mut App, by: i32, rows: bool) -> bool {
    let mut all = stops(app);
    if rows {
        // with results below, Up from the first goes back to the field
        let found = !app.ui.query.is_empty();
        all.retain(|id| *id == app.focus || !(id.starts_with("back.") || id.starts_with("r.") || id == "search.clear" || (found && id.starts_with("way."))));
    }
    if all.is_empty() {
        return false;
    }
    let n = all.len() as i32;
    let at = all.iter().position(|t| *t == app.focus).map_or(if by > 0 { 0 } else { n - 1 }, |i| (i as i32 + by).rem_euclid(n));
    app.focus = all[at as usize].clone();
    app.ui.reveal = true;
    true
}

/// PgUp and PgDn: the focus goes to the first control of the next group of the list, or the one before.
fn leap(app: &mut App, by: i32) -> bool {
    let list = panel::items(app);
    let starts: Vec<usize> = (0..list.len()).filter(|&n| matches!(list[n], panel::Item::Head(..) | panel::Item::Face(..))).collect();
    let at = app.ui.scroll;
    let to = if by > 0 { starts.iter().find(|&&n| n > at) } else { starts.iter().rev().find(|&&n| n < at) };
    let Some(&to) = to else { return false };
    let to = to.min(app.ui.scroll_max);
    app.ui.scroll = to;
    let first = list[to..].iter().find_map(|i| match i {
        panel::Item::Row(s, _) => Some(format!("s.{}", ALL[*s].id())),
        panel::Item::Face(g, _) => Some(format!("group.{g}")),
        _ => None,
    });
    if let Some(f) = first {
        app.focus = f;
    }
    true
}

/// Left and right on the panel: a setting goes a step, a choice to its neighbour.
fn adjust(app: &mut App, by: i32, big: bool) -> bool {
    let id = app.focus.clone();
    if let Some((i, _)) = setting_of(&id) {
        if id.starts_with("back.") {
            return walk(app, by, false);
        }
        return match ALL[i].kind {
            Kind::Switch(_) => app.set_value(i, if by > 0 { 1.0 } else { 0.0 }),
            Kind::Accent => app.step_value(i, by),
            _ => app.step_value(i, if big { 5 * by } else { by }),
        };
    }
    if let Some(n) = id.strip_prefix("way.").and_then(|n| n.parse::<i32>().ok()) {
        let n = (n + by).clamp(0, 3) as usize;
        set_way(app, Way::ALL[n]);
        app.focus = format!("way.{n}");
        return true;
    }
    walk(app, by, false)
}

/// Esc closes one level.
fn back_out(app: &mut App) {
    if app.ui.naming.is_some() {
        cancel_name(app);
    } else if things::close(app) {
    } else if app.ui.panel_away && (app.focus == "search" || !app.ui.query.is_empty()) {
        app.ui.query.clear();
        app.focus = "search.open".into();
    } else if app.focus == "search" || !app.ui.query.is_empty() {
        if app.focus != "search" {
            app.focus = "search".into();
        } else if app.ui.query.is_empty() {
            app.focus = format!("way.{}", Way::ALL.iter().position(|&w| w == app.ui.way).unwrap_or(0));
        } else {
            app.ui.query.clear();
            app.ui.scroll = 0;
        }
    } else if app.ui.mode.on() {
        app.ui.mode.leave();
    } else if !app.ui.open.is_empty() {
        // the deepest open group that holds what has the focus; else the last one opened
        let held = setting_of(&app.focus).map(|s| ALL[s.0].group).or_else(|| app.focus.strip_prefix("group.").map(|g| settings::group(g).id));
        let near = held.and_then(|g| settings::path(g).into_iter().rev().find(|p| app.ui.open.contains(p)));
        let which = match app.ui.way {
            Way::Unfold => near.or_else(|| app.ui.open.last().copied()),
            _ => app.ui.open.last().copied(),
        };
        if let Some(g) = which {
            close(app, g);
            app.focus = format!("group.{g}");
        }
    } else {
        app.note.clear();
        app.compare = false;
    }
}

/// What a key is: a named one, or a letter; and what it types.
pub struct Press {
    pub named: Option<NamedKey>,
    pub ch: String,
    pub text: String,
    /// Sent again because the key is still down.
    pub repeat: bool,
}
impl Press {
    pub fn of(ev: &KeyEvent) -> Press {
        let named = match &ev.logical_key {
            Key::Named(n) => Some(*n),
            _ => None,
        };
        let ch = match &ev.logical_key {
            Key::Character(c) => c.to_lowercase(),
            _ => String::new(),
        };
        Press { named, ch, text: ev.text.as_ref().map(ToString::to_string).unwrap_or_default(), repeat: ev.repeat }
    }
}

/// A key while a text field has the focus: letters go to it and not to the page's keys.
fn typed(app: &mut App, k: &Press) -> bool {
    let naming = app.focus == "pname";
    match k.named {
        Some(NamedKey::Enter) => {
            if naming {
                confirm_name(app);
            } else if let Some((id, first)) = panel::first_result(app) {
                if id.starts_with("goto.") {
                    panel_activate(app, &id);
                } else {
                    choose(app, first);
                }
            }
        }
        Some(NamedKey::ArrowDown) => {
            // from the search field straight into the results
            match panel::first_result(app) {
                Some((id, _)) if !naming => {
                    app.focus = id;
                    app.ui.reveal = true;
                }
                _ => return walk(app, 1, true),
            }
        }
        Some(NamedKey::ArrowUp) => return walk(app, -1, true),
        Some(NamedKey::Backspace | NamedKey::Delete) => {
            if naming {
                if let Some(n) = app.ui.naming.as_mut() {
                    if std::mem::take(&mut n.marked) {
                        n.text.clear();
                    } else {
                        n.text.pop();
                    }
                }
            } else {
                app.ui.query.pop();
                app.ui.scroll = 0;
            }
        }
        _ => {
            let add: String = k.text.chars().filter(|c| !c.is_control()).collect();
            if add.is_empty() {
                return false;
            }
            if naming {
                if let Some(n) = app.ui.naming.as_mut() {
                    if std::mem::take(&mut n.marked) {
                        n.text.clear();
                    }
                    if n.text.chars().count() < NAME_MAX {
                        n.text.push_str(&add);
                    }
                }
            } else if app.ui.query.chars().count() < 40 {
                app.ui.query.push_str(&add);
                app.ui.scroll = 0;
            }
        }
    }
    true
}

/// The next of the ways of opening a group.
pub fn next_way(app: &mut App) {
    let n = Way::ALL.iter().position(|&w| w == app.ui.way).unwrap_or(0);
    set_way(app, Way::ALL[(n + 1) % 4]);
    app.focus = format!("way.{}", (n + 1) % 4);
}

/// A key while a menu is open: it goes to the menu and nothing else.
fn menu_key(app: &mut App, p: &Pointer, k: &Press) {
    menu::keyboard(app);
    let Some(m) = app.ui.menu.as_ref() else { return };
    let list = menu::level(app);
    let submenu = list.get(m.chosen(list.len())).is_some_and(|e| !e.sub.is_empty());
    let entered = m.entered().is_some();
    match k.named {
        Some(NamedKey::Escape) => _ = menu::leave(app, true) || menu::close(app),
        // into the submenu in sight, wherever the pointer brought it
        Some(NamedKey::ArrowRight | NamedKey::Enter | NamedKey::Space) if menu::enter_shown(app) => {}
        Some(NamedKey::ArrowRight) if submenu => menu::take_chosen(app),
        Some(NamedKey::ArrowLeft) if entered => _ = menu::leave(app, true),
        Some(NamedKey::ContextMenu) => _ = menu::close(app),
        Some(NamedKey::F10) if p.mods.shift_key() => _ = menu::close(app),
        Some(NamedKey::ArrowUp | NamedKey::ArrowLeft) => menu::turn(app, -1),
        Some(NamedKey::ArrowDown | NamedKey::ArrowRight) => menu::turn(app, 1),
        Some(NamedKey::Tab) => menu::turn(app, if p.mods.shift_key() { -1 } else { 1 }),
        Some(NamedKey::Enter | NamedKey::Space) => menu::take_chosen(app),
        _ => {
            let Some(verb) = menu::verb_of(&k.ch) else { return };
            // how menus look can be changed while one is open
            if !menu::take_key(app, verb) && matches!(verb, Verb::Form | Verb::Upright) {
                menu::act(app, None, verb, (0.0, 0.0));
            }
        }
    }
}

/// A key on the settings view. True if the page must be drawn again.
fn settings_key(app: &mut App, p: &mut Pointer, k: &Press) -> bool {
    let shift = p.mods.shift_key();
    // S: settings mode while held, or from a tap on. In a text field it is a letter.
    let typing = app.focus == "search" || (app.focus == "pname" && app.ui.naming.is_some());
    let chord = p.mods.control_key() || p.mods.alt_key() || p.mods.super_key();
    if menu::verb_of(&k.ch) == Some(Verb::Shape) && !chord && (app.ui.menu.is_some() || !typing) {
        if k.repeat {
            return false;
        }
        menu::close(app);
        app.ui.mode.key_down();
        return true;
    }
    app.ui.mode.used();
    if app.ui.menu.is_some() {
        if !p.mods.control_key() {
            menu_key(app, p, k);
            return true;
        }
        menu::close(app);
    }
    if p.mods.control_key() {
        return match k.ch.as_str() {
            "z" if shift => app.redo(),
            "z" => app.undo(),
            "y" => app.redo(),
            "0" => app.home(),
            "q" => {
                app.quit = true;
                true
            }
            _ => false,
        };
    }
    match k.named {
        Some(NamedKey::Escape) => {
            (p.drag, app.pressed) = (None, None);
            app.end();
            back_out(app);
            return true;
        }
        Some(NamedKey::Tab) => return walk(app, if shift { -1 } else { 1 }, false),
        Some(NamedKey::F11) => {
            app.fullscreen ^= true;
            return true;
        }
        Some(NamedKey::ContextMenu) => {
            context_of_focus(app);
            return true;
        }
        Some(NamedKey::F10) if shift => {
            context_of_focus(app);
            return true;
        }
        _ => {}
    }
    // a name field that lost the focus keeps what was typed; only the fields take letters
    if app.focus == "search" || (app.focus == "pname" && app.ui.naming.is_some()) {
        return typed(app, k);
    }
    if app.focus == "sun" {
        let over = if matches!(k.named, Some(NamedKey::ArrowLeft | NamedKey::ArrowRight)) { "overall.light_direction" } else { "overall.light_height" };
        let by = match k.named {
            Some(NamedKey::ArrowLeft | NamedKey::ArrowDown) => -1,
            Some(NamedKey::ArrowRight | NamedKey::ArrowUp) => 1,
            _ => 0,
        };
        if by != 0 {
            return settings::find(over).is_some_and(|i| app.step_value(i, if shift { 5 * by } else { by }));
        }
    }
    // a handle takes all four arrows
    if let Some((i, _)) = setting_of(&app.focus).filter(|_| app.focus.starts_with("h.")) {
        match k.named {
            Some(NamedKey::ArrowLeft | NamedKey::ArrowDown) => return app.step_value(i, if shift { -5 } else { -1 }),
            Some(NamedKey::ArrowRight | NamedKey::ArrowUp) => return app.step_value(i, if shift { 5 } else { 1 }),
            _ => {}
        }
    }
    // the desk's dials take all four arrows; on the panel up and down move and left and right adjust
    // in settings mode the arrows do not operate a thing either
    let on_desk = (app.focus.starts_with("desk.") || app.focus.starts_with("live.")) && !app.ui.mode.on();
    match k.named {
        Some(NamedKey::ArrowLeft | NamedKey::ArrowDown) if on_desk => return nudge(app, &app.focus.clone(), -1),
        Some(NamedKey::ArrowRight | NamedKey::ArrowUp) if on_desk => return nudge(app, &app.focus.clone(), 1),
        Some(NamedKey::ArrowDown) => return walk(app, 1, true),
        Some(NamedKey::ArrowUp) => return walk(app, -1, true),
        Some(NamedKey::ArrowLeft) => return adjust(app, -1, shift),
        Some(NamedKey::ArrowRight) => return adjust(app, 1, shift),
        Some(NamedKey::PageDown) => return leap(app, 1),
        Some(NamedKey::PageUp) => return leap(app, -1),
        Some(NamedKey::Enter | NamedKey::Space) => {
            let id = app.focus.clone();
            if app.ui.mode.on() && mode::takes(&id) {
                let from = menu::seat(app, &id).map_or((300.0, 300.0), |r| r.centre());
                mode::pick(app, &id, from);
            } else {
                activate(app, &id);
            }
            app.ui.reveal = true;
            return true;
        }
        Some(NamedKey::Delete | NamedKey::Backspace) => {
            let id = app.focus.clone();
            if let Some((i, _)) = setting_of(&id) {
                return app.put_back(i);
            }
            return id.strip_prefix("group.").is_some_and(|g| app.put_back_group(g));
        }
        _ => {}
    }
    let Some(verb) = menu::verb_of(&k.ch) else { return false };
    letter(app, p, verb)
}

/// The thing a key acts on: the one under the pointer, else the focused one.
fn pointed_or_focused(app: &App, p: &Pointer) -> Option<String> {
    let pointed = p.inside.then(|| hit(app, p.at)).flatten().map(|h| h.id).filter(|i| menu::is_thing(i));
    pointed.or_else(|| Some(app.focus.clone()).filter(|f| menu::is_thing(f)))
}

/// A letter on the settings view: what its verb does to the thing, or to everything.
fn letter(app: &mut App, p: &mut Pointer, verb: Verb) -> bool {
    let thing = pointed_or_focused(app, p);
    match verb {
        Verb::Press | Verb::Mute | Verb::Solo | Verb::Reset | Verb::Look => {
            let at = thing.as_deref().and_then(|t| menu::seat(app, t)).map_or((300.0, 300.0), |r| r.centre());
            // E on what has its card up, or beside every thing with a card up, puts it away
            if verb == Verb::Look && things::is_open(app) && thing.as_deref().is_none_or(|t| app.ui.card.as_ref().is_some_and(|c| c.thing == t)) {
                return things::close(app);
            }
            let can = thing.as_deref().is_some_and(|t| menu::entries(app, Some(t)).iter().any(|e| e.verb == verb && e.on));
            if can {
                menu::act(app, thing.as_deref(), verb, at);
            } else if verb == Verb::Look {
                menu::act(app, None, verb, at);
            } else {
                return false;
            }
        }
        // the dials' own arrows turn them; the sun's words only matter to a menu
        Verb::Upright | Verb::Form => menu::act(app, None, verb, (0.0, 0.0)),
        Verb::Redo | Verb::Full | Verb::Quit => return false,
        Verb::Board => {
            p.drag = None;
            menu::act(app, None, verb, (0.0, 0.0));
        }
        _ => menu::act(app, None, verb, (0.0, 0.0)),
    }
    true
}

/// True if the page must be drawn again.
pub fn key(app: &mut App, p: &mut Pointer, k: &Press) -> bool {
    if app.view == View::Settings {
        return settings_key(app, p, k);
    }
    if p.mods.control_key() {
        return match k.ch.as_str() {
            "z" if p.mods.shift_key() => app.redo(),
            "z" => app.undo(),
            "0" => app.home(),
            "q" => {
                app.quit = true;
                true
            }
            _ => false,
        };
    }
    match k.named {
        Some(NamedKey::F11) => app.fullscreen ^= true,
        Some(NamedKey::Space) => app.lean_camera(),
        Some(NamedKey::Escape) => {
            // lets go of what is held and looks straight down again
            (p.drag, app.pressed) = (None, None);
            app.end();
            app.note.clear();
            app.camera.go(0.0, 1.0, 0.0);
        }
        Some(NamedKey::Tab) => return walk(app, if p.mods.shift_key() { -1 } else { 1 }, false),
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
        _ => match k.ch.as_str() {
            "1" | "2" | "3" | "4" | "5" => return app.pick_nth(k.ch.parse::<usize>().unwrap_or(1) - 1),
            "b" => {
                p.drag = None;
                app.set_view(match app.view {
                    View::Board => View::Desk,
                    _ => View::Settings,
                });
            }
            "d" => return app.tune("app", "night", if app.night { 0.0 } else { 1.0 }),
            "g" => return app.tune("use", "glass", if app.glass() { 0.0 } else { 1.0 }),
            "v" => return app.tune("use", "velvet", if app.velvet() { 0.0 } else { 1.0 }),
            "a" => return app.tune("app", "accent", ((app.accent + 1) % ACCENTS.len()) as f32),
            "t" => app.tuner = !app.tuner,
            "r" => _ = app.reset(),
            "m" => return app.tune("app", "reduced", if app.anim.reduced { 0.0 } else { 1.0 }),
            _ => return false,
        },
    }
    true
}

/// A key let go: C, which shows the preset while it is held, and S, settings mode.
pub fn key_up(app: &mut App, k: &Press) -> bool {
    match menu::verb_of(&k.ch) {
        Some(Verb::Compare) => std::mem::take(&mut app.compare),
        Some(Verb::Shape) => app.ui.mode.key_up(),
        _ => false,
    }
}

/// The window lost the focus: what is let go elsewhere is not heard, so no key stays held and no drag open.
pub fn unfocus(app: &mut App, p: &mut Pointer) -> bool {
    let compare = std::mem::take(&mut app.compare);
    let held = app.ui.mode.let_go_unheard();
    let drag = p.drag.take().is_some();
    if drag {
        app.pressed = None;
        app.end();
    }
    compare || held || drag
}
