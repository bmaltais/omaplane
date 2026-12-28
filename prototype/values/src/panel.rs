//! The settings view: the mixing desk and the other parts on the left, and on the right the settings app,
//! made of the prototype's own elements. The list is one list of items; the four ways of opening a group
//! differ only in which items it holds and where they are drawn.
use crate::anim::St;
use crate::app::{App, Naming, Way};
use crate::board;
use crate::menu::{self, Verb};
use crate::page::*;
use crate::scene::Rect;
use crate::settings::{self, ALL, GROUPS, Kind};
use crate::things;

pub const PANEL: Rect = Rect { x: 1268.0, y: 12.0, w: 640.0, h: 1056.0 };
/// Left edge and width of what is in the panel.
const X: f32 = PANEL.x + 16.0;
const W: f32 = PANEL.w - 32.0;
pub const BODY_TOP: f32 = 290.0;
pub const BODY_BOTTOM: f32 = 1060.0;
/// The line that says where one is, in the flat list.
const STICKY: f32 = 24.0;
const TRAY_W: f32 = 464.0;
const SHELF_TILES: usize = 5;
/// Where the other parts stand: under the desk, or, with the panel away, in the room it left.
fn samples_at(app: &App) -> Rect {
    let (x, y) = if app.ui.panel_away { (1100.0, 640.0) } else { (62.0, 800.0) };
    Rect::new(x, y, 716.0, 268.0)
}

#[derive(Clone, PartialEq)]
pub enum Item {
    /// A heading of the flat list; true for a group within a group.
    Head(&'static str, bool),
    /// A group's face; true for the low one of a group within a group.
    Face(&'static str, bool),
    Row(usize, bool),
    /// The path of names in spill.
    Crumbs(&'static str),
    Found(usize),
    /// Search results of one part, as one line: its group and how many.
    FoundPart(&'static str, usize),
    Say(String),
}

impl Item {
    pub fn height(&self) -> f32 {
        match self {
            Item::Head(_, false) => 36.0,
            Item::Head(_, true) => 28.0,
            Item::Face(g, low) if is_low(g, *low) => 46.0,
            Item::Face(..) => 72.0,
            Item::Row(..) => 32.0,
            Item::Crumbs(_) => 34.0,
            Item::Found(_) => 54.0,
            Item::FoundPart(..) => 46.0,
            Item::Say(_) => 26.0,
        }
    }
}

/// Whether a group's face is the low one: of a group within a group, with room for its one control.
fn is_low(group: &str, within: bool) -> bool {
    within && face_of(group, within).len() < 2
}
/// The controls a group's face carries: a group inside an open one leaves out what that one's face shows.
fn face_of(group: &str, low: bool) -> Vec<&'static str> {
    let g = settings::group(group);
    let above: &[&str] = match g.parent {
        Some(p) if low => settings::group(p).face,
        _ => &[],
    };
    g.face.iter().copied().filter(|f| !above.contains(f)).collect()
}
/// The groups that are open, or still going.
fn shown_open(app: &App) -> Vec<&'static str> {
    let mut v = app.ui.open.clone();
    v.extend(app.ui.shutting.iter().copied().filter(|g| !app.ui.open.contains(g)));
    v
}

/// The settings a group shows when open: its own, without those its face already carries.
fn rest(group: &str) -> impl Iterator<Item = usize> + use<'_> {
    let face = settings::group(group).face;
    settings::own(group).filter(move |&i| !face.contains(&ALL[i].id().as_str()))
}
/// Whether opening a group would show anything.
pub fn openable(group: &str) -> bool {
    rest(group).next().is_some() || settings::children(group).next().is_some()
}
fn tops() -> impl Iterator<Item = &'static settings::Group> {
    GROUPS.iter().filter(|g| g.parent.is_none())
}
/// What an open group holds, for spill and tray: its rows and the low faces of the groups in it.
fn inside(group: &'static str) -> Vec<Item> {
    rest(group).map(|i| Item::Row(i, false)).chain(settings::children(group).map(|c| Item::Face(c.id, true))).collect()
}

/// What a tray holds. A tray over a tray hides the face of its group, so it lists that face's settings too.
fn in_tray(group: &'static str) -> Vec<Item> {
    if settings::group(group).parent.is_none() {
        return inside(group);
    }
    settings::own(group).map(|i| Item::Row(i, false)).chain(settings::children(group).map(|c| Item::Face(c.id, true))).collect()
}

/// Whether the results stand in place of the list.
pub fn searching(app: &App) -> bool {
    app.focus == "search" || !app.ui.query.is_empty()
}

/// What acts on everything first; then the rest, a part with many answers as one line.
fn grouped(found: Vec<usize>) -> Vec<Item> {
    let (all, parts): (Vec<usize>, Vec<usize>) = found.into_iter().partition(|&i| matches!(ALL[i].section, "overall" | "app" | "use" | "plastic"));
    let mut out: Vec<Item> = all.into_iter().map(Item::Found).collect();
    if parts.len() <= 5 {
        out.extend(parts.into_iter().map(Item::Found));
        return out;
    }
    let mut groups: Vec<&'static str> = Vec::new();
    for &i in &parts {
        if !groups.contains(&ALL[i].group) {
            groups.push(ALL[i].group);
        }
    }
    for g in groups {
        let of: Vec<usize> = parts.iter().copied().filter(|&i| ALL[i].group == g).collect();
        match of.len() {
            1 => out.push(Item::Found(of[0])),
            n => out.push(Item::FoundPart(g, n)),
        }
    }
    out
}

/// The first result of a search: its id on the list, and the setting it stands for.
pub fn first_result(app: &App) -> Option<(String, usize)> {
    items(app).iter().find_map(|i| match i {
        Item::Found(i) => Some((format!("go.{}", ALL[*i].id()), *i)),
        Item::FoundPart(g, _) => Some((format!("goto.{g}"), settings::own(g).next()?)),
        _ => None,
    })
}

/// The list as the panel holds it now.
pub fn items(app: &App) -> Vec<Item> {
    if searching(app) {
        if app.ui.query.trim().is_empty() {
            return ["Type a name, or an everyday word:", "softer, shadow, rounder, faster, shiny, button"].map(|s| Item::Say(s.into())).to_vec();
        }
        let found = settings::search(&app.ui.query);
        let head = match found.len() {
            0 => format!("Nothing found for \u{201c}{}\u{201d}", app.ui.query),
            1 => format!("1 setting for \u{201c}{}\u{201d}", app.ui.query),
            n => format!("{n} settings for \u{201c}{}\u{201d}", app.ui.query),
        };
        return std::iter::once(Item::Say(head)).chain(grouped(found)).collect();
    }
    let mut out = Vec::new();
    match app.ui.way {
        Way::Flat => {
            for t in tops() {
                out.push(Item::Head(t.id, false));
                out.extend(settings::own(t.id).map(|i| Item::Row(i, false)));
                for c in settings::children(t.id) {
                    out.push(Item::Head(c.id, true));
                    out.extend(settings::own(c.id).map(|i| Item::Row(i, false)));
                }
            }
        }
        Way::Unfold => {
            fn push(app: &App, g: &'static str, deep: bool, out: &mut Vec<Item>) {
                out.push(Item::Face(g, deep));
                if shown_open(app).contains(&g) {
                    out.extend(rest(g).map(|i| Item::Row(i, deep)));
                    for c in settings::children(g) {
                        push(app, c.id, true, out);
                    }
                }
            }
            for t in tops() {
                push(app, t.id, false, &mut out);
            }
        }
        Way::Spill => match shown_open(app).last() {
            None => out.extend(tops().map(|t| Item::Face(t.id, false))),
            Some(&g) => {
                out.push(Item::Crumbs(g));
                out.push(Item::Face(g, false));
                out.extend(inside(g));
            }
        },
        Way::Tray => out.extend(tops().map(|t| Item::Face(t.id, false))),
    }
    out
}

/// The setting an id on the panel belongs to, and which of its choices.
pub fn setting_of(id: &str) -> Option<(usize, Option<usize>)> {
    let (prefix, rest) = id.split_once('.')?;
    if !matches!(prefix, "s" | "f" | "r" | "go" | "back" | "a" | "h") {
        return None;
    }
    let mut words = rest.split('.');
    let (section, key) = (words.next()?, words.next()?);
    Some((settings::find(&format!("{section}.{key}"))?, words.next().and_then(|n| n.parse().ok())))
}

/// The things an item offers to the keys, in order.
fn stops_of(app: &App, item: &Item, out: &mut Vec<String>) {
    let back = |i: usize, out: &mut Vec<String>| {
        if app.changed(i) {
            out.push(format!("back.{}", ALL[i].id()));
        }
    };
    match item {
        Item::Row(i, _) => {
            out.push(format!("s.{}", ALL[*i].id()));
            back(*i, out);
        }
        Item::Found(i) => {
            out.push(format!("go.{}", ALL[*i].id()));
            out.push(format!("r.{}", ALL[*i].id()));
            back(*i, out);
        }
        Item::FoundPart(g, _) => out.push(format!("goto.{g}")),
        Item::Face(g, low) => {
            if openable(g) && app.ui.way != Way::Flat {
                out.push(format!("group.{g}"));
            }
            for f in face_of(g, *low) {
                out.push(format!("f.{f}"));
            }
            if app.changes_in(g) > 0 {
                out.push(format!("groupback.{g}"));
            }
        }
        Item::Crumbs(g) => {
            out.push("path.root".into());
            let path = settings::path(g);
            out.extend(path[..path.len() - 1].iter().map(|p| format!("path.{p}")));
        }
        Item::Head(..) | Item::Say(_) => {}
    }
}

/// The things of the list and the trays, in the order Tab goes, each with the index of the list's item it
/// belongs to.
fn list_stops(app: &App) -> Vec<(String, usize)> {
    fn tray(app: &App, level: usize, at: usize, out: &mut Vec<(String, usize)>) {
        let g = app.ui.open[level];
        out.push((format!("trayx.{g}"), at));
        if level + 1 < app.ui.open.len() {
            tray(app, level + 1, at, out);
            return;
        }
        for item in in_tray(g) {
            let mut ids = Vec::new();
            stops_of(app, &item, &mut ids);
            out.extend(ids.into_iter().map(|i| (i, at)));
        }
    }
    let mut out = Vec::new();
    for (at, item) in items(app).iter().enumerate() {
        let mut ids = Vec::new();
        stops_of(app, item, &mut ids);
        out.extend(ids.into_iter().map(|i| (i, at)));
        if app.ui.way == Way::Tray
            && !searching(app)
            && let Item::Face(g, _) = item
            && app.ui.open.first() == Some(g)
        {
            tray(app, 0, at, &mut out);
        }
    }
    out
}

/// The preset actions that can be done, or the two keys of the name field.
fn actions(app: &App) -> Vec<(&'static str, &'static str, f32, bool)> {
    let own = !app.current().built_in();
    vec![("preset.saveas", "Save as new", 112.0, true), ("preset.over", "Overwrite", 100.0, own), ("preset.rename", "Rename", 88.0, own), ("preset.copy", "Copy", 72.0, true), ("preset.delete", "Delete", 76.0, own)]
}

/// Everything Tab goes through, in order.
pub fn stops(app: &App) -> Vec<String> {
    let done = app.ui.mode.on().then(|| "mode.done".to_owned());
    if let Some(mut card) = things::card_stops(app) {
        card.extend(done);
        return card;
    }
    let left = |out: &mut Vec<String>| {
        for h in app.hots.iter().filter(|h| matches!(h.id.as_str(), "sun" | "lining" | "gauge.0") || h.id.starts_with("desk.") || h.id.starts_with("live.") || h.id.starts_with("thing.")) {
            if !out.contains(&h.id) {
                out.push(h.id.clone());
            }
        }
    };
    if app.ui.panel_away {
        let mut out: Vec<String> = ["putaway", "surface", "search.open", "undo", "redo"].map(String::from).to_vec();
        left(&mut out);
        out.extend(done);
        return out;
    }
    let mut out: Vec<String> = ["putaway", "undo", "redo", "compare", "home"].map(String::from).to_vec();
    out.extend((0..app.shelf().len()).map(|i| format!("look.{i}")));
    if app.ui.naming.is_some() {
        out.extend(["pname", "preset.ok", "preset.cancel"].map(String::from));
    } else {
        out.extend(actions(app).into_iter().filter(|a| a.3).map(|a| a.0.to_owned()));
    }
    out.push("search".into());
    if !app.ui.query.is_empty() {
        out.push("search.clear".into());
    }
    out.push(format!("way.{}", Way::ALL.iter().position(|&w| w == app.ui.way).unwrap_or(0)));
    out.extend(list_stops(app).into_iter().map(|s| s.0));
    // then what is on the left
    left(&mut out);
    out.extend(done);
    out
}

/// How far below the face it is cut in the deepest groove of the settings app goes.
pub fn deepest(kit: &Kit) -> f32 {
    let set = &kit.set;
    [set.h("well", "floor"), set.h("divider", "floor")].into_iter().map(|v| -v).fold(0.0, f32::max)
}

// ---- small things ----

pub fn words(kit: &mut Kit, face: Face, at: (f32, f32), text: &str, weight: u16, colour: u32, max: f32) -> [f32; 4] {
    kit.fit(face.on(), text, (TEXT, weight), max, at, colour)
}

/// The focus ring round `r` if `id` has the focus.
pub fn focus(kit: &mut Kit, face: Face, id: &str, r: Rect, radius: f32) {
    if kit.app.focus == id {
        let (width, gap) = (kit.set.v("ink", "ring"), kit.set.v("ink", "ring_gap"));
        board::focus_ring(kit, face, r, radius, -width - gap + 2.0);
    }
}

/// A raised key; `chosen` sinks it, `off` takes it away from the pointer's actions. Returns what is written
/// on it in and where.
pub fn key(kit: &mut Kit, face: Face, id: &str, r: Rect, chosen: bool, off: bool) -> (On, u32) {
    let st = if off { St::Disabled } else { kit.app.state(id, chosen) };
    let radius = kit.set.corner("key", "radius").min(r.h * 0.5);
    let top = kit.part(id, "key", st, r, (face, face.z), RAISED);
    board::tint(kit, top, r.grow(-2.0), (radius - 2.0).max(0.0), st);
    kit.hot((top.sheet, top.z), id, r, false);
    focus(kit, face, id, r, radius);
    (top, board::lettering(st))
}
pub fn button(kit: &mut Kit, face: Face, id: &str, r: Rect, text: &str, chosen: bool, off: bool) {
    let (top, colour) = key(kit, face, id, r, chosen, off);
    kit.label(top, text, TEXT, if chosen { 700 } else { 500 }, r.centre(), colour);
}

/// The arrow of putting back: most of a circle with a head at its start.
fn undo_arrow(kit: &mut Kit, on: On, (x, y): (f32, f32), colour: u32) {
    use std::f32::consts::PI;
    kit.arc(on, (x, y), 5.0, 1.8, (-PI, PI * 0.55), colour);
    kit.triangle(on, [(x - 8.0, y - 1.0), (x - 2.0, y - 1.0), (x - 5.0, y + 3.5)], colour);
}
/// A chevron: 0 right, 1 down, 2 left.
fn chevron(kit: &mut Kit, on: On, (x, y): (f32, f32), way: u8, colour: u32) {
    let p = match way {
        0 => [(x - 3.0, y - 5.0), (x + 4.0, y), (x - 3.0, y + 5.0)],
        1 => [(x - 5.0, y - 3.0), (x, y + 4.0), (x + 5.0, y - 3.0)],
        _ => [(x + 3.0, y - 5.0), (x - 4.0, y), (x + 3.0, y + 5.0)],
    };
    kit.triangle(on, p, colour);
}
pub fn cross(kit: &mut Kit, on: On, (x, y): (f32, f32), colour: u32) {
    kit.line(on, (x - 4.0, y - 4.0), (x + 4.0, y + 4.0), 2.0, colour);
    kit.line(on, (x - 4.0, y + 4.0), (x + 4.0, y - 4.0), 2.0, colour);
}

/// One of several: a sunk strip, the chosen item raised.
pub fn segments(kit: &mut Kit, face: Face, r: Rect, items: &[(String, &str)], chosen: usize) {
    let (floor, lip) = (kit.set.h("well", "floor"), kit.set.round("well", "lip"));
    let groove = kit.well(face, (r, kit.set.corner("shape", "strip").min(r.h * 0.5)), floor, lip, false, WELL);
    let w = ((r.w - 6.0) / items.len() as f32).floor();
    for (i, (id, name)) in items.iter().enumerate() {
        let on = i == chosen;
        let st = kit.app.state(id, on);
        let item = Rect::new(r.x + 3.0 + w * i as f32, r.y + 3.0, w - 1.0, r.h - 6.0);
        let top = kit.part(id, "segment", st, item, (groove, groove.z), RAISED);
        board::tint(kit, top, item.grow(-1.0), 4.0, st);
        // the chosen one is told by colour and weight too, not by its height alone
        let colour = if on { ACCENT_TEXT } else { INK };
        kit.label(top, name, TEXT, if on { 700 } else { 500 }, item.centre(), colour);
        kit.hot((top.sheet, top.z), id, item, false);
    }
}

/// The control of setting `i` in `r`, and its value as text centred at `value_x`.
pub fn control(kit: &mut Kit, face: Face, i: usize, prefix: &str, r: Rect, value_x: f32) {
    let s = &ALL[i];
    let id = format!("{prefix}.{}", s.id());
    let v = kit.app.value(i);
    let mid = r.centre().1.round();
    let mut shown = Some(s.shown(v));
    match s.kind {
        Kind::Percent | Kind::Degrees | Kind::Number => {
            let st = kit.app.state(&id, false);
            let share = ((v - s.range.0) / (s.range.1 - s.range.0)).clamp(0.0, 1.0);
            board::slider(kit, &id, st, face, Rect::new(r.x, mid - 14.0, r.w, 28.0), share);
        }
        Kind::Choice(names) => {
            let items: Vec<(String, &str)> = names.iter().enumerate().map(|(n, name)| (format!("{id}.{n}"), *name)).collect();
            segments(kit, face, Rect::new(r.x + 4.0, mid - 13.0, 128.0, 26.0), &items, (v.round() as usize).min(names.len() - 1));
            shown = None;
        }
        Kind::Switch(_) => {
            let st = kit.app.state(&id, v > 0.5);
            let (w, h) = board::switch_size(&kit.set);
            board::toggle(kit, &id, v > 0.5, st, Rect::new(r.x + 4.0, mid - (h * 0.5).round(), w, h), face);
        }
        Kind::Accent | Kind::Tint => {
            let (count, base) = if s.kind == Kind::Tint { (settings::TINTS.len(), GLOW_SWATCH) } else { (8, SWATCH) };
            let step = ((r.w - 8.0) / count as f32).min(28.0).floor();
            let radius = (step * 0.5 - 4.0).min(9.0);
            for n in 0..count {
                let c = (r.x + 4.0 + radius + 2.0 + step * n as f32, mid);
                let item = format!("{id}.{n}");
                let dot = Rect::round(c, radius);
                kit.rect(face.on(), dot, radius, base + n as u32);
                kit.ring(face.on(), dot, radius, 1.0, OUTLINE);
                // the chosen one has a ring round it and its name beside
                if n == v as usize {
                    kit.ring(face.on(), dot.grow(3.5), radius + 3.5, 2.0, INK);
                } else if kit.app.hover.as_deref() == Some(item.as_str()) {
                    kit.ring(face.on(), dot.grow(3.0), radius + 3.0, 1.5, MUTE);
                }
                kit.hot((face.sheet, face.z + 0.1), &item, dot.grow(4.0), true);
            }
        }
    }
    let ring = match s.kind {
        Kind::Choice(_) => 140.0,
        Kind::Switch(_) => kit.set.v("size", "switch_w") + 12.0,
        _ => r.w + 4.0,
    };
    focus(kit, face, &id, Rect::new(r.x - 2.0, mid - 15.0, ring, 30.0), 8.0);
    if let Some(text) = shown {
        let colour = if kit.app.changed(i) { ACCENT_TEXT } else { INK };
        kit.value(face.on(), &text, (value_x, mid), colour);
    }
}

/// The key that puts one setting back, showing what it goes back to.
fn back_key(kit: &mut Kit, face: Face, i: usize, r: Rect) {
    let s = &ALL[i];
    let (top, colour) = key(kit, face, &format!("back.{}", s.id()), r, false, false);
    let kept = s.shown(kit.app.kept_value(i));
    let w = kit.width(&kept, TEXT, 500);
    let x = (r.centre().0 - (w + 18.0) * 0.5).round();
    undo_arrow(kit, top, (x + 7.0, r.centre().1), colour);
    kit.label(top, &kept, TEXT, 500, (x + 18.0 + w * 0.5, r.centre().1), colour);
}

/// Where the parts of a row lie, for a row `w` wide: name, control, value, put back.
struct Cols {
    name: f32,
    ctl: f32,
    value: f32,
    back: f32,
}
fn cols(w: f32) -> Cols {
    let wide = w > 500.0;
    let (name, back) = if wide { (164.0, 88.0) } else { (132.0, 74.0) };
    let ctl = w - 12.0 - name - 58.0 - back - 6.0;
    Cols { name, ctl, value: 12.0 + name + ctl + 30.0, back }
}

/// The dot and name of a changed setting.
fn name(kit: &mut Kit, face: Face, i: usize, (x, y): (f32, f32), text: &str, max: f32) {
    let changed = kit.app.changed(i);
    if changed {
        kit.rect(face.on(), Rect::round((x + 3.0, y - 4.5), 3.5), 3.5, ACCENT_TEXT);
    }
    words(kit, face, (x + 12.0, y), text, if changed { 700 } else { 400 }, INK, max);
}

pub fn row(kit: &mut Kit, face: Face, i: usize, prefix: &str, (x, y, w): (f32, f32, f32), deep: bool) {
    let c = cols(w);
    let mid = y + 16.0;
    let indent = if deep { 12.0 } else { 0.0 };
    name(kit, face, i, (x + indent, mid + 4.5), ALL[i].name, c.name - indent - 6.0);
    control(kit, face, i, prefix, Rect::new(x + 12.0 + c.name, mid - 14.0, c.ctl, 28.0), x + c.value);
    if kit.app.changed(i) {
        back_key(kit, face, i, Rect::new(x + w - c.back + 2.0, mid - 12.0, c.back - 4.0, 24.0));
    }
}

/// A search result: name and where it is, which open it, and its control.
fn found(kit: &mut Kit, face: Face, i: usize, (x, y, w): (f32, f32, f32)) {
    let c = cols(w);
    let s = &ALL[i];
    let go = format!("go.{}", s.id());
    let left = Rect::new(x, y + 3.0, c.name + 6.0, 46.0);
    if kit.app.hover.as_deref() == Some(go.as_str()) || kit.app.pressed.as_deref() == Some(go.as_str()) {
        kit.rect(face.on(), left, 8.0, TINT);
    }
    kit.hot((face.sheet, face.z + 0.05), &go, left, false);
    focus(kit, face, &go, left, 8.0);
    name(kit, face, i, (x + 2.0, y + 22.0), s.name, c.name - 12.0);
    words(kit, face, (x + 14.0, y + 41.0), &settings::path_name(s.group), 400, MUTE, c.name - 10.0);
    control(kit, face, i, "r", Rect::new(x + 12.0 + c.name, y + 13.0, c.ctl, 28.0), x + c.value);
    if kit.app.changed(i) {
        back_key(kit, face, i, Rect::new(x + w - c.back + 2.0, y + 15.0, c.back - 4.0, 24.0));
    }
    kit.rect(face.on(), Rect::new(x + 8.0, y + 53.0, w - 16.0, 1.0), 0.0, TINT);
}

/// The results of one part, as one line that leads to it.
fn found_part(kit: &mut Kit, face: Face, group: &str, n: usize, (x, y, w): (f32, f32, f32)) {
    let id = format!("goto.{group}");
    let r = Rect::new(x, y + 2.0, w, 42.0);
    if kit.app.hover.as_deref() == Some(id.as_str()) || kit.app.pressed.as_deref() == Some(id.as_str()) {
        kit.rect(face.on(), r, 8.0, TINT);
    }
    kit.hot((face.sheet, face.z + 0.05), &id, r, false);
    focus(kit, face, &id, r, 8.0);
    let g = settings::group(group);
    words(kit, face, (x + 14.0, y + 21.0), g.name, 700, INK, 160.0);
    words(kit, face, (x + 14.0, y + 38.0), &format!("{n} settings"), 400, MUTE, 120.0);
    let names: Vec<&str> = settings::own(g.id).map(|i| ALL[i].name).filter(|n| !n.starts_with("Height ")).take(3).collect();
    words(kit, face, (x + 180.0, y + 29.0), &format!("{}\u{2026}", names.join(", ")), 400, MUTE, w - 216.0);
    chevron(kit, face.on(), (x + w - 18.0, y + 23.0), 0, MUTE);
    kit.rect(face.on(), Rect::new(x + 8.0, y + 45.0, w - 16.0, 1.0), 0.0, TINT);
}

fn head(kit: &mut Kit, face: Face, group: &str, sub: bool, (x, y, w): (f32, f32, f32)) {
    let g = settings::group(group);
    let n = kit.app.changes_in(group);
    let (size, weight, baseline, colour) = if sub { (TEXT, 700, y + 20.0, MUTE) } else { (16.0, 700, y + 26.0, INK) };
    let r = kit.fit(face.on(), g.name, (size, weight), 260.0, (x + if sub { 12.0 } else { 2.0 }, baseline), colour);
    let mut from = r[2] + 10.0;
    if n > 0 {
        let t = words(kit, face, (from, baseline), &format!("{n} changed"), 700, ACCENT_TEXT, 120.0);
        from = t[2] + 10.0;
    }
    if !sub {
        board::seam(kit, face, from, baseline - 5.0, x + w - from);
    }
}

/// A group's face: a low card with its name and its one or two most used controls.
fn card(kit: &mut Kit, under: Face, group: &'static str, low: bool, (x, y, w): (f32, f32, f32)) {
    let g = settings::group(group);
    let h = if is_low(group, low) { 42.0 } else { 66.0 };
    let r = Rect::new(x, y + 2.0, w, h);
    let flat = kit.app.ui.way == Way::Flat;
    let open = !flat && kit.app.ui.open.contains(&group);
    let can = openable(group);
    let id = format!("group.{group}");
    let radius = kit.set.corner("alert", "radius").min(14.0);
    // high enough that the grooves of its controls end above what it lies on
    let thick = kit.set.h("alert", "rest").max(deepest(kit) + 1.0);
    let face = kit.slab(under, (r, radius), 0.0, thick, kit.set.round("alert", "edge"), RAISED);
    let st = if can { kit.app.state(&id, false) } else { St::Rest };
    board::tint(kit, face.on(), r.grow(-2.0), radius, st);
    if open {
        kit.ring(face.on(), r.grow(-1.0), radius, 2.0, ACCENT_TEXT);
    }
    if can {
        kit.hot((face.sheet, face.z - 0.02), &id, r, false);
    }
    focus(kit, face, &id, r, radius);

    let n = kit.app.changes_in(group);
    let colour = if open { ACCENT_TEXT } else { INK };
    let direction = match (open, kit.app.ui.way) {
        (_, Way::Tray) => 2,
        (true, _) => 1,
        _ => 0,
    };
    let mid = y + 2.0 + h * 0.5;
    let name_y = if low { mid + 4.5 } else if n > 0 { y + 27.0 } else { mid + 5.0 };
    if can {
        chevron(kit, face.on(), (x + 14.0, name_y - 5.0), direction, colour);
    }
    let max = if low { 122.0 } else { 116.0 };
    if low {
        words(kit, face, (x + 24.0, name_y), g.name, 700, colour, max);
    } else {
        kit.fit(face.on(), g.name, (15.0, 700), max, (x + 24.0, name_y), colour);
    }
    if n > 0 {
        let back = format!("groupback.{group}");
        let (bx, by) = if low { (x + 146.0, mid - 11.0) } else { (x + 96.0, y + 37.0) };
        let br = Rect::new(bx, by, if low { 40.0 } else { 38.0 }, 22.0);
        let (top, c) = key(kit, face, &back, br, false, false);
        undo_arrow(kit, top, (br.x + 13.0, br.centre().1), c);
        kit.label(top, &n.to_string(), TEXT, 700, (br.x + 27.0, br.centre().1), c);
        if !low {
            words(kit, face, (x + 24.0, y + 53.0), "changed", 700, ACCENT_TEXT, 70.0);
        }
    }

    // the controls on the face
    let carried = face_of(group, low);
    let n_face = carried.len();
    let label_x = x + if low { 194.0 } else { 154.0 };
    let ctl_x = label_x + 68.0;
    let ctl_w = x + w - 62.0 - ctl_x;
    for (k, fid) in carried.iter().enumerate() {
        let Some(i) = settings::find(fid) else { continue };
        let cy = if n_face == 1 { mid } else { y + 2.0 + 17.0 + 32.0 * k as f32 };
        let s = &ALL[i];
        let changed = kit.app.changed(i);
        if changed {
            kit.rect(face.on(), Rect::round((label_x - 7.0, cy), 3.0), 3.0, ACCENT_TEXT);
        }
        let label = if g.id == "parts" { settings::group(s.group).name } else { s.short };
        words(kit, face, (label_x, cy + 4.5), label, if changed { 700 } else { 400 }, MUTE, 66.0);
        control(kit, face, i, "f", Rect::new(ctl_x, cy - 14.0, ctl_w, 28.0), x + w - 32.0);
    }
}

/// The path of names over an open group in spill.
fn crumbs(kit: &mut Kit, face: Face, group: &'static str, (x, y): (f32, f32)) {
    let mut at = x + 2.0;
    let path = settings::path(group);
    let names = std::iter::once(("root".to_owned(), "All settings")).chain(path.iter().map(|p| ((*p).to_owned(), settings::group(p).name)));
    for (n, (to, name)) in names.enumerate() {
        if n > 0 {
            chevron(kit, face.on(), (at + 6.0, y + 16.0), 0, MUTE);
            at += 18.0;
        }
        let width = kit.width(name, TEXT, 600).round();
        if n == path.len() {
            words(kit, face, (at + 8.0, y + 20.5), name, 700, INK, 200.0);
        } else {
            button(kit, face, &format!("path.{to}"), Rect::new(at, y + 4.0, width + 24.0, 25.0), name, false, false);
        }
        at += width + 28.0;
    }
}

pub fn item(kit: &mut Kit, face: Face, what: &Item, at: (f32, f32, f32)) {
    match what {
        Item::Head(g, sub) => head(kit, face, g, *sub, at),
        Item::Face(g, low) => {
            let inset = if *low { 12.0 } else { 0.0 };
            card(kit, face, g, *low, (at.0 + inset, at.1, at.2 - inset));
        }
        Item::Row(i, deep) => {
            let s = &ALL[*i];
            let light = s.section == "overall" && matches!(s.key, "light_direction" | "light_height") && at.2 > 500.0;
            row(kit, face, *i, "s", (at.0, at.1, if light { at.2 - 100.0 } else { at.2 }), *deep);
            if light && s.key == "light_direction" {
                things::sun(kit, face, ((at.0 + at.2 - 46.0, at.1 + 32.0), 30.0), false);
            }
        }
        Item::FoundPart(g, n) => found_part(kit, face, g, *n, at),
        Item::Crumbs(g) => crumbs(kit, face, g, (at.0, at.1)),
        Item::Found(i) => found(kit, face, *i, at),
        Item::Say(text) => {
            words(kit, face, (at.0 + 4.0, at.1 + 18.0), text, 400, MUTE, at.2 - 8.0);
        }
    }
}

// ---- the list: scrolling and opening ----

/// How far an open group has come out, 0 to 1.
fn come(kit: &mut Kit, group: &str) -> f32 {
    let shut = kit.app.ui.shutting.contains(&group);
    let open = kit.app.ui.open.contains(&group);
    let st = if open { St::On } else { St::Rest };
    let p = kit.app.anim.value(&format!("open.{group}"), f32::from(u8::from(open)), st, &kit.set);
    match kit.app.ui.progress {
        Some(forced) if shut => forced,
        _ => p,
    }
}

/// How many items after the face at `at` are what it holds, in unfold.
fn held(list: &[Item], at: usize) -> usize {
    let Item::Face(g, _) = list[at] else { return 0 };
    list[at + 1..]
        .iter()
        .take_while(|i| match i {
            Item::Row(s, _) => settings::within(ALL[*s].group, g),
            Item::Face(c, _) => *c != g && settings::within(c, g),
            _ => false,
        })
        .count()
}

/// The first item to show: as it was, unless `from..=to` must come into sight.
fn scrolled(heights: &[f32], room: f32, scroll: usize, want: Option<(usize, usize)>) -> (usize, usize) {
    // the last start from which the rest still fits
    let mut max = heights.len();
    let mut sum = 0.0;
    while max > 0 && sum + heights[max - 1] <= room {
        max -= 1;
        sum += heights[max];
    }
    let mut at = scroll.min(max);
    if let Some((from, to)) = want {
        if from < at {
            // with the heading over it
            at = from.saturating_sub(1);
        }
        while at < from && heights[at..=to].iter().sum::<f32>() > room {
            at += 1;
        }
    }
    (at.min(max), max)
}

/// The list; returns where each shown face of a top group stands, for its tray.
fn body(kit: &mut Kit, face: Face) -> Vec<(&'static str, f32)> {
    let list = items(kit.app);
    let flat = kit.app.ui.way == Way::Flat && !searching(kit.app);
    let top = BODY_TOP + if flat { STICKY } else { 0.0 };
    let room = BODY_BOTTOM - top;
    let heights: Vec<f32> = list.iter().map(Item::height).collect();

    let mut want = None;
    if std::mem::take(&mut kit.app.ui.reveal) {
        let focus = kit.app.focus.clone();
        if let Some((_, at)) = list_stops(kit.app).into_iter().find(|s| s.0 == focus) {
            // an open face brings what it holds with it, as far as there is room
            let mut to = at;
            if matches!(&list[at], Item::Face(g, _) if kit.app.ui.open.contains(g) && kit.app.ui.way == Way::Unfold && focus == format!("group.{g}")) {
                to += held(&list, at);
                while to > at && heights[at..=to].iter().sum::<f32>() > room {
                    to -= 1;
                }
            }
            want = Some((at, to));
        }
    }
    let (first, max) = scrolled(&heights, room, kit.app.ui.scroll, want);
    (kit.app.ui.scroll, kit.app.ui.scroll_max) = (first, max);

    if flat {
        // where the first line shown belongs, when its heading has gone off the top
        let group = list.get(first).and_then(|i| match i {
            Item::Row(s, _) => Some(ALL[*s].group),
            _ => None,
        });
        if let Some(g) = group {
            words(kit, face, (X + 2.0, BODY_TOP + 17.0), &settings::path_name(g), 700, ACCENT_TEXT, 420.0);
            let hint = "PgUp PgDn: next group";
            let w = kit.width(hint, TEXT, 400);
            words(kit, face, (X + W - w - 2.0, BODY_TOP + 17.0), hint, 400, MUTE, 200.0);
        }
    }

    // what an unfolding face holds comes out below it: items past the edge are not there yet
    let mut edges: Vec<(usize, f32, f32)> = Vec::new();
    let mut faces = Vec::new();
    // a heading at the top needs no line over it saying where it belongs
    let mut y = if matches!(list.get(first), Some(Item::Head(..))) { BODY_TOP } else { top };
    for (n, what) in list.iter().enumerate() {
        while let Some(&(end, edge, _)) = edges.last()
            && n > end
        {
            y = y.min(edge);
            edges.pop();
        }
        if n >= first {
            let h = what.height();
            if edges.iter().any(|e| y + h > e.1 + 0.5) {
                continue;
            }
            if y + h > BODY_BOTTOM + 0.5 {
                break;
            }
            item(kit, face, what, (X, y, W));
            if let Item::Face(g, _) = what {
                faces.push((*g, y));
            }
            y += h;
        }
        if let Item::Face(g, _) = what
            && kit.app.ui.way != Way::Tray
            && !searching(kit.app)
        {
            // every face asks, so that a group just opened starts from nothing
            let p = come(kit, g);
            let inner = match (kit.app.ui.way, shown_open(kit.app).last() == Some(g)) {
                (Way::Unfold, _) => held(&list, n),
                (Way::Spill, true) => list.len() - n - 1,
                _ => 0,
            };
            if p < 1.0 && inner > 0 && n >= first {
                let tall: f32 = heights[n + 1..=n + inner].iter().sum();
                edges.push((n + inner, y + tall * p, 0.0));
            }
        }
    }

    // what has gone in is gone
    let gone: Vec<&'static str> = shown_open(kit.app).into_iter().filter(|g| !kit.app.ui.open.contains(g)).collect();
    let still: Vec<&'static str> = gone.into_iter().filter(|g| come(kit, g) > 0.001).collect();
    if kit.app.ui.way != Way::Tray && !kit.app.ui.shutting.is_empty() {
        kit.app.ui.shutting = still;
    }
    if max > 0 {
        let track = Rect::new(PANEL.x + PANEL.w - 12.0, BODY_TOP, 6.0, BODY_BOTTOM - BODY_TOP);
        let (floor, lip) = (kit.set.h("well", "floor"), kit.set.round("well", "lip"));
        let inside = kit.well(face, (track, 3.0), floor, lip, true, WELL);
        let thumb = (track.h * track.h / (heights.iter().sum::<f32>() + STICKY)).clamp(40.0, track.h);
        let at = track.y + (track.h - thumb) * first as f32 / max as f32;
        let colour = if kit.app.hover.as_deref() == Some("scroll.bar") || kit.app.pressed.as_deref() == Some("scroll.bar") { ACCENT_TEXT } else { THUMB };
        kit.rect(inside.on(), Rect::new(track.x + 1.0, at, 4.0, thumb), 2.0, colour);
        kit.hot((inside.sheet, face.z + 0.2), "scroll.bar", Rect::new(track.x - 4.0, track.y, 14.0, track.h), false);
    }
    faces
}

/// The trays of the open path, swung out left of the panel, clear of the desk.
fn trays(kit: &mut Kit, canvas: Face, faces: &[(&'static str, f32)]) {
    let below = -canvas.z;
    let open = shown_open(kit.app);
    let mut last: Option<(f32, f32)> = None;
    for g in GROUPS.iter().filter(|g| !open.contains(&g.id)) {
        come(kit, g.id);
    }
    for (level, &g) in open.iter().enumerate() {
        let p = come(kit, g);
        if p <= 0.001 && !kit.app.ui.open.contains(&g) {
            kit.app.ui.shutting.retain(|x| *x != g);
            continue;
        }
        let list = in_tray(g);
        let mut h = 52.0 + list.iter().map(Item::height).sum::<f32>() + 8.0;
        let y = match last {
            // over its parent, whose title stays in sight
            Some((py, ph)) => {
                h = h.max(ph - 40.0);
                (py + 40.0).min(PANEL.y + PANEL.h - h)
            }
            None => faces.iter().find(|f| f.0 == g).map_or(BODY_TOP, |f| f.1 - 6.0).min(PANEL.y + PANEL.h - h).max(PANEL.y),
        };
        let y = y.round();
        last = Some((y, h));
        let x = (PANEL.x - 4.0 - TRAY_W + (1.0 - p) * 140.0).round();
        let r = Rect::new(x, y, TRAY_W, h);
        let radius = kit.set.corner("floating", "radius").min(18.0);
        let lift = below + 2.0 + (kit.set.h("floating", "menu") * 0.6).max(1.0) * p + 4.0 * level as f32;
        let thick = kit.set.h("floating", "thickness").max(deepest(kit) + 2.0);
        // what the tray covers is not to be pointed at
        kit.frame.hots.retain(|h| {
            let (cx, cy) = h.rect.centre();
            h.sheet != 0 || !r.has((cx, cy))
        });
        let face = kit.slab(canvas, (r, radius), lift, thick, kit.set.round("floating", "edge"), RAISED);
        kit.hot((face.sheet, face.z - 0.05), "float.tray", r, false);
        if kit.set.over(crate::sets::Over::Depth) < 50.0 {
            kit.ring(face.on(), r, radius, kit.set.v("ink", "outline"), OUTLINE);
        }
        kit.fit(face.on(), &settings::path_name(g), (15.0, 700), TRAY_W - 70.0, (x + 18.0, y + 31.0), INK);
        let close = Rect::new(x + TRAY_W - 46.0, y + 12.0, 30.0, 28.0);
        let (top, colour) = key(kit, face, &format!("trayx.{g}"), close, false, false);
        cross(kit, top, close.centre(), colour);
        // under the next tray only the title is in sight, so nothing else is there
        let mut iy = y + 50.0;
        for what in list.iter().filter(|_| level + 1 == open.len()) {
            item(kit, face, what, (x + 8.0, iy, TRAY_W - 16.0));
            iy += what.height();
        }
    }
}

// ---- the head of the panel ----

fn title(kit: &mut Kit, face: Face) {
    kit.fit(face.on(), "Settings", (19.0, 700), 140.0, (X + 2.0, 46.0), INK);
    let mut x = X + W;
    let (undo, redo, compare) = (!kit.app.can_undo(), !kit.app.can_redo(), kit.app.compare);
    for (id, text, width, off, chosen) in [("home", "Home  Ctrl+0", 116.0, false, false), ("compare", "Compare  C", 100.0, false, compare), ("redo", "Redo", 66.0, redo, false), ("undo", "Undo", 66.0, undo, false), ("putaway", "Away  P", 84.0, false, false)] {
        x -= width;
        button(kit, face, id, Rect::new(x, 26.0, width, 28.0), text, chosen, off);
        x -= 8.0;
    }
}

/// Compare and the way home, for the surface's card.
pub fn history_keys(kit: &mut Kit, face: Face, (x, y): (f32, f32)) {
    let compare = kit.app.compare;
    button(kit, face, "compare", Rect::new(x, y, 100.0, 28.0), "Compare  C", compare, false);
    button(kit, face, "home", Rect::new(x + 108.0, y, 116.0, 28.0), "Home  Ctrl+0", false, false);
}

/// A key, a dial and a recess with a preset's own numbers.
fn sample_of(kit: &mut Kit, face: Face, i: usize, (x, y): (f32, f32)) {
    let k = Rect::new(x + 8.0, y - 11.0, 34.0, 24.0);
    let top = kit.part(&format!("tile.{i}.key"), "key", St::Rest, k, (face, face.z), RAISED);
    kit.label(top, "Aa", TEXT, 500, k.centre(), INK);
    let c = (x + 63.0, y + 1.0);
    let d = Rect::round(c, 13.0);
    let top = kit.part(&format!("tile.{i}.dial"), "dial", St::Rest, d, (face, face.z), RAISED);
    board::knob_ring(kit, top, d, 13.0);
    kit.line(top, (c.0 + 3.0, c.1 - 3.0), (c.0 + 7.0, c.1 - 7.0), 3.0, ACCENT_TEXT);
    let well = Rect::new(x + 84.0, y - 11.0, 24.0, 24.0);
    let (floor, lip, radius) = (kit.set.h("well", "floor"), kit.set.round("well", "lip"), kit.set.corner("shape", "field"));
    kit.well(face, (well, radius), floor, lip, true, WELL);
}

pub fn shelf(kit: &mut Kit, face: Face, (left, top_y): (f32, f32), tiles: usize) {
    let looks = kit.app.shelf();
    let changed = kit.app.changes() > 0;
    // the tile with the focus, else the current one, is in sight
    let current = looks.iter().position(|p| p.name == kit.app.look).unwrap_or(0);
    let want = kit.app.focus.strip_prefix("look.").and_then(|n| n.parse::<usize>().ok()).unwrap_or(current);
    let first = (want + 1).saturating_sub(tiles);
    let now = kit.set.clone();
    for (slot, (i, p)) in looks.iter().enumerate().skip(first).take(tiles).enumerate() {
        let id = format!("look.{i}");
        let r = Rect::new(left + 123.0 * slot as f32, top_y, 116.0, 96.0);
        let on = i == current;
        let radius = 12.0;
        let st = kit.app.state(&id, on);
        if st == St::Pointed || st == St::Pressed {
            kit.rect(face.on(), r, radius, TINT);
        }
        if on {
            kit.rect(face.on(), r, radius, TINT);
            kit.ring(face.on(), r, radius, 2.5, ACCENT_TEXT);
        } else {
            kit.ring(face.on(), r, radius, 1.0, OUTLINE);
        }
        kit.set = kit.app.store.numbers(p);
        sample_of(kit, face, i, (r.x, r.y + 32.0));
        kit.set = now.clone();
        let colour = if on { ACCENT_TEXT } else { INK };
        let weight = if on { 700 } else { 500 };
        let tick = if on { 16.0 } else { 0.0 };
        let room = r.w - 12.0 - tick;
        let width = kit.width(&p.name, TEXT, weight).min(room);
        let nx = (r.centre().0 - (width + tick) * 0.5).round();
        if on {
            let (cx, cy) = (nx + 5.0, r.y + 72.0);
            kit.line(face.on(), (cx - 4.0, cy), (cx - 1.0, cy + 3.5), 2.0, colour);
            kit.line(face.on(), (cx - 1.0, cy + 3.5), (cx + 5.0, cy - 4.0), 2.0, colour);
        }
        words(kit, face, (nx + tick, r.y + 77.0), &p.name, weight, colour, room);
        let under = if on && changed { "changed" } else if p.built_in() { "built in" } else { "yours" };
        let w = kit.width(under, TEXT, 400);
        words(kit, face, (r.centre().0 - w * 0.5, r.y + 91.0), under, 400, if on && changed { ACCENT_TEXT } else { MUTE }, r.w - 8.0);
        // the hot lies above the sample
        kit.hot((face.sheet, face.z + 20.0), &id, r, false);
        focus(kit, face, &id, r.grow(2.0), radius + 2.0);
    }
    // more than fit: say so at the edge they are beyond
    if first > 0 {
        chevron(kit, face.on(), (left - 8.0, top_y + 46.0), 2, MUTE);
    }
    if first + tiles < looks.len() {
        chevron(kit, face.on(), (left + 123.0 * tiles as f32 + 1.0, top_y + 46.0), 0, MUTE);
    }
}

/// The actions on the preset in use, or the field for a name.
pub fn preset_row(kit: &mut Kit, face: Face, (left, y, width_all): (f32, f32, f32)) {
    if let Some(n) = &kit.app.ui.naming {
        let (what, text, marked) = (n.what, n.text.clone(), n.marked);
        let label = if what == Naming::SaveAs { "Save as" } else { "Rename to" };
        words(kit, face, (left + 2.0, y + 18.0), label, 700, INK, 80.0);
        field(kit, face, "pname", Rect::new(left + 82.0, y, width_all - 250.0, 28.0), &text, "name of the preset", marked);
        button(kit, face, "preset.ok", Rect::new(left + width_all - 160.0, y, 72.0, 28.0), "Save", false, false);
        button(kit, face, "preset.cancel", Rect::new(left + width_all - 80.0, y, 80.0, 28.0), "Cancel", false, false);
        return;
    }
    let mut x = left;
    // narrower, for the five to fit the card
    let k = if width_all < 500.0 { 0.9 } else { 1.0 };
    for (id, text, width, can) in actions(kit.app) {
        let width = (width * k).floor();
        button(kit, face, id, Rect::new(x, y, width, 28.0), text, false, !can);
        x += width + 8.0 * k;
    }
    if kit.app.current().built_in() && width_all > 500.0 {
        words(kit, face, (x + 6.0, y + 18.5), "stays as is", 400, MUTE, left + width_all - x - 6.0);
    }
}

pub fn field(kit: &mut Kit, face: Face, id: &str, r: Rect, text: &str, placeholder: &str, marked: bool) -> Face {
    let (floor, lip) = (kit.set.h("well", "floor"), kit.set.round("well", "lip"));
    let radius = kit.set.corner("shape", "field").min(r.h * 0.5);
    let inside = kit.well(face, (r, radius), floor, lip, true, WELL);
    let typing = kit.app.focus == id;
    kit.hot((inside.sheet, face.z + 0.05), id, r, false);
    let x = r.x + if id == "search" { 30.0 } else { 12.0 };
    let max = r.x + r.w - x - 34.0;
    let baseline = r.centre().1 + 4.5;
    let end = if text.is_empty() {
        let t = words(kit, inside, (x + if typing { 4.0 } else { 0.0 }, baseline), placeholder, 400, MUTE, max);
        if typing { x } else { t[2] }
    } else {
        if marked && typing {
            let w = kit.width(text, TEXT, 400).min(max);
            kit.rect(inside.on(), Rect::new(x - 2.0, r.y + 5.0, w + 4.0, r.h - 10.0), 3.0, TINT);
        }
        words(kit, inside, (x, baseline), text, 400, INK, max)[2]
    };
    if typing {
        kit.rect(inside.on(), Rect::new(end + 2.0, r.centre().1 - 8.0, 1.5, 16.0), 0.0, ACCENT_TEXT);
    }
    focus(kit, face, id, r, radius);
    inside
}

fn search_row(kit: &mut Kit, face: Face) {
    let r = Rect::new(X, 208.0, W, 30.0);
    let query = kit.app.ui.query.clone();
    let on = field(kit, face, "search", r, &query, "Search settings", false).on();
    let (x, y) = (r.x + 16.0, r.centre().1 - 1.0);
    kit.arc(on, (x, y), 5.0, 1.8, (0.0, std::f32::consts::TAU), MUTE);
    kit.line(on, (x + 3.5, y + 3.5), (x + 7.5, y + 7.5), 2.0, MUTE);
    if query.is_empty() {
        let t = kit.text(on, "/", TEXT, 700, (r.x + r.w - 20.0, r.centre().1 + 4.5), MUTE);
        kit.probe(on, t, "caption", MUTE);
    } else {
        let br = Rect::new(r.x + r.w - 32.0, r.y + 4.0, 26.0, 22.0);
        kit.hot((face.sheet, face.z + 0.2), "search.clear", br, false);
        cross(kit, on, br.centre(), if kit.app.hover.as_deref() == Some("search.clear") { ACCENT_TEXT } else { INK });
        focus(kit, face, "search.clear", br, 6.0);
    }
}

fn way_row(kit: &mut Kit, face: Face) {
    words(kit, face, (X + 2.0, 266.0), "Groups open as", 600, MUTE, 110.0);
    let items: Vec<(String, &str)> = Way::ALL.iter().enumerate().map(|(n, w)| (format!("way.{n}"), ["Flat", "Unfold", "Spill", "Tray"][*w as usize])).collect();
    let chosen = Way::ALL.iter().position(|&w| w == kit.app.ui.way).unwrap_or(0);
    let r = Rect::new(X + 116.0, 248.0, 360.0, 28.0);
    segments(kit, face, r, &items, chosen);
    focus(kit, face, &format!("way.{chosen}"), r, 10.0);
    words(kit, face, (r.x + r.w + 14.0, 266.0), "O switches", 400, MUTE, 80.0);
}

// ---- the left side ----

/// The live copies of the parts the desk does not have, and where each stands.
fn samples(kit: &mut Kit, canvas: Face) -> Vec<(&'static str, Rect)> {
    let radius = kit.set.corner("panel", "radius");
    let thick = (-canvas.z).max(deepest(kit) + 1.0);
    let area = samples_at(kit.app);
    let face = kit.slab(canvas, (area, radius), 0.0, thick, kit.set.round("panel", "edge"), RAISED);
    kit.hot((0, face.z - 0.02), "panel.samples", area, false);
    words(kit, face, (area.x + 18.0, area.y + 24.0), "Other parts, live", 700, INK, 200.0);
    const ROLES: [[&str; 6]; 3] = [
        ["primary", "icon", "switch", "checkbox", "radio", "strip"],
        ["slider", "progress", "field", "badge", "readout", "divider"],
        ["tabs", "list", "alert", "scrollbar", "tooltip", ""],
    ];
    let mut cells = Vec::new();
    for (row, roles) in ROLES.iter().enumerate() {
        for (col, &role) in roles.iter().enumerate().filter(|r| !r.1.is_empty()) {
            let at = (area.x + 68.0 + 116.0 * col as f32, area.y + [62.0, 136.0, 218.0][row]);
            let cell = Rect::mid(at, 100.0, if role == "list" { 82.0 } else { 56.0 });
            kit.hot((face.sheet, face.z + 0.01), &format!("thing.{role}"), cell, false);
            cells.push((role, Rect::mid(at, 108.0, if role == "list" { 82.0 } else { 58.0 })));
            if role == "tooltip" {
                let r = Rect::mid(at, 84.0, 30.0);
                let set = &kit.set;
                let (radius, from, thick, edge) = (set.corner("floating", "radius").min(15.0), set.h("floating", "tooltip").max(0.3), set.h("floating", "thickness").max(0.05), set.round("floating", "edge"));
                let tip = kit.slab(face, (r, radius), from, thick, edge, RAISED);
                if kit.set.over(crate::sets::Over::Depth) < 50.0 {
                    kit.ring(tip.on(), r, radius, kit.set.v("ink", "outline"), OUTLINE);
                }
                kit.label(tip.on(), "Tooltip", TEXT, 500, r.centre(), INK);
            } else {
                board::sample(kit, role, at, face);
            }
        }
    }
    cells
}

/// The search result that is pointed at or focused.
fn ringed(app: &App) -> Option<usize> {
    if !searching(app) {
        return None;
    }
    let found = |id: &str| (id.starts_with("r.") || id.starts_with("go.")).then(|| setting_of(id).map(|s| s.0)).flatten();
    app.hover.as_deref().and_then(found).or_else(|| found(&app.focus))
}

/// Rings what the pointed or focused search result changes.
fn marks(kit: &mut Kit, cells: &[(&'static str, Rect)]) {
    let Some(i) = ringed(kit.app) else { return };
    let targets = settings::marks(&ALL[i]);
    // over the highest thing it goes round
    let ring = |kit: &mut Kit, sheet: usize, r: Rect, radius: f32, z: f32| kit.ring(On { sheet, z, obj: 0 }, r, radius, 3.0, ACCENT_TEXT);
    for t in targets {
        match *t {
            "console" => {
                let radius = (crate::desk::radius(&kit.set) - 2.0).max(4.0);
                for (sheet, _, r) in crate::desk::faces(kit.app) {
                    ring(kit, sheet, r.grow(-2.0), radius, 1.0);
                }
            }
            "others" => ring(kit, 0, samples_at(kit.app).grow(-4.0), 12.0, 1.0),
            "lining" => {
                if let Some(h) = kit.frame.hots.iter().find(|h| h.id == "lining").cloned() {
                    ring(kit, h.sheet, h.rect.grow(3.0), 24.0, 1.0);
                }
            }
            prefix if prefix.ends_with('.') => {
                let hits: Vec<Hot> = kit.frame.hots.iter().filter(|h| h.id.starts_with(prefix)).cloned().collect();
                for h in hits {
                    let by = if h.round { 11.0 } else { 5.0 };
                    let r = h.rect.grow(by);
                    let radius = if h.round { r.half_least() } else { 12.0 };
                    ring(kit, h.sheet, r, radius, h.z + 1.0);
                }
            }
            role => {
                if let Some(c) = cells.iter().find(|c| c.0 == role) {
                    ring(kit, 0, c.1, 12.0, 24.0);
                }
            }
        }
    }
}

/// What is said at the top left: the look in use, the keys, and the last thing that happened.
fn head_lines(kit: &mut Kit, canvas: Face) {
    let app = &*kit.app;
    let n = app.changes();
    let status = format!(
        "{}{}    {}    accent {}{}",
        app.look,
        match n {
            0 => String::new(),
            1 => "  (1 change)".into(),
            n => format!("  ({n} changes)"),
        },
        if app.night { "night" } else { "day" },
        crate::colour::ACCENTS[app.accent].0,
        if app.anim.reduced { "    reduced motion" } else { "" },
    );
    let note = match ringed(app) {
        Some(i) => format!("Ringed: what \u{201c}{}\u{201d} changes", ALL[i].name),
        None => app.note.clone(),
    };
    let compare = app.compare.then(|| format!("Showing {} without your changes", app.look));
    let away = app.ui.panel_away;
    // the keys, from the one table
    let keys = |verbs: &[Verb]| verbs.iter().map(|&v| format!("{} {}", menu::key_of(v), menu::says(v))).collect::<Vec<_>>().join("    ");
    let on_things = keys(&[Verb::Mute, Verb::Solo, Verb::Reset, Verb::Press, Verb::Look]);
    let over_all = keys(&[Verb::Search, Verb::Panel, Verb::Night, Verb::Undo, Verb::Form, Verb::Ways, Verb::Accent, Verb::Board, Verb::Full, Verb::Quit]);
    let mode = format!("{}, or hold it: settings mode.  ", menu::key_of(Verb::Shape));
    if away {
        kit.fit(canvas.on(), &status, (16.0, 700), 700.0, (24.0, 30.0), INK);
        words(kit, canvas, (24.0, 58.0), &format!("{mode}Right click a thing for its menu, the bare surface for looks.  On what the pointer is on:    {on_things}"), 400, MUTE, 1500.0);
        words(kit, canvas, (24.0, 138.0), &note, 700, INK, 740.0);
        if let Some(c) = compare {
            kit.fit(canvas.on(), &c, (19.0, 700), 600.0, (120.0, 250.0), ACCENT_TEXT);
        }
        return;
    }
    kit.fit(canvas.on(), &status, (16.0, 700), 700.0, (24.0, 30.0), INK);
    words(kit, canvas, (24.0, 58.0), &format!("{mode}Right click or Menu key: a menu.  On the thing pointed at or focused:    {on_things}"), 400, MUTE, 1220.0);
    words(kit, canvas, (24.0, 80.0), &over_all, 400, MUTE, 1220.0);
    words(kit, canvas, (24.0, 132.0), "Tab \u{2191}\u{2193} move    \u{2190}\u{2192} adjust    Enter choose    Esc close a level    Del put back    Ctrl+Shift+Z redo    hold C compare    Ctrl+0 home", 400, MUTE, 1220.0);
    words(kit, canvas, (24.0, 108.0), &note, 700, INK, 740.0);
    if let Some(c) = compare {
        kit.fit(canvas.on(), &c, (19.0, 700), 600.0, (120.0, 250.0), ACCENT_TEXT);
    }
}

pub fn draw(kit: &mut Kit, canvas: Face) {
    head_lines(kit, canvas);
    crate::desk::draw(kit, canvas);
    let cells = samples(kit, canvas);
    if !kit.app.ui.panel_away {
        settings_panel(kit, canvas);
    }
    marks(kit, &cells);
    things::draw(kit, canvas);
    crate::mode::draw(kit, canvas);
    crate::menuview::draw(kit, canvas);
}

fn settings_panel(kit: &mut Kit, canvas: Face) {
    let radius = kit.set.corner("panel", "radius");
    let face = kit.slab(canvas, (PANEL, radius), 0.0, -canvas.z, kit.set.round("panel", "edge"), RAISED);
    kit.hot((0, face.z - 0.05), "panel.settings", PANEL, false);
    title(kit, face);
    shelf(kit, face, (X, 66.0), SHELF_TILES);
    preset_row(kit, face, (X, 172.0, W));
    search_row(kit, face);
    way_row(kit, face);
    board::seam(kit, face, X, BODY_TOP - 5.0, W);
    let faces = body(kit, face);
    if kit.app.ui.way == Way::Tray && !searching(kit.app) {
        trays(kit, canvas, &faces);
    }
}
