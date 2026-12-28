//! The board: every role with its states held side by side, one live copy of each, and a tooltip, menu and
//! dialog floating over content. Sizes of outlines and places are layout; every number of a body is the set's.
use crate::anim::St;
use crate::app::App;
use crate::page::*;
use crate::scene::Rect;
use crate::sets::Set;

pub const ROLES: [(&str, &str); 20] = [
    ("key", "key"),
    ("primary", "primary key"),
    ("icon", "icon key"),
    ("switch", "switch"),
    ("checkbox", "checkbox"),
    ("radio", "radio"),
    ("strip", "segmented"),
    ("slider", "slider"),
    ("dial", "dial"),
    ("meter", "meter"),
    ("progress", "progress"),
    ("field", "field"),
    ("badge", "badge / chip"),
    ("alert", "alert"),
    ("tabs", "tabs"),
    ("list", "list"),
    ("table", "table rows"),
    ("scrollbar", "scrollbar"),
    ("divider", "divider"),
    ("readout", "readout"),
];
const COLS: [&str; 6] = ["rest", "pointed", "pressed", "on/chosen", "focused", "disabled"];
/// The columns a role has.
fn has(role: &str, col: usize) -> bool {
    match role {
        "primary" | "scrollbar" => col != 3,
        "slider" | "dial" => col != 3,
        "meter" | "progress" | "readout" => col == 0 || col == 5,
        "field" => col != 2 && col != 3,
        "alert" | "divider" => col == 0,
        _ => true,
    }
}

const BLOCK_X: [f32; 2] = [24.0, 774.0];
const NAME_W: f32 = 80.0;
const COL_W: f32 = 90.0;
const LIVE_W: f32 = 120.0;
const ROW_Y: f32 = 62.0;
const ROW_H: f32 = 84.0;
const PANEL: Rect = Rect { x: 12.0, y: 34.0, w: 1896.0, h: 878.0 };
pub const DIAL_SWEEP: (f32, f32) = (std::f32::consts::PI * 0.75, std::f32::consts::PI * 2.25);
const DIAL_R: f32 = 22.0;

/// A horizontal slider's knob travels from, and this far: half the knob and a little from each end.
pub fn travel(hit: Rect, knob: f32) -> (f32, f32) {
    let margin = (knob * 0.5).round() + 2.0;
    (hit.x + margin, hit.w - 2.0 * margin)
}
/// The knob width that goes with the slider `id`; the scrollbar keeps its own margins whatever it is.
pub fn knob_of(set: &Set, id: &str) -> f32 {
    if id == "live.scroll" { 16.0 } else { set.v("size", "knob_w") }
}
/// The groove of a slider, progress bar or switch: its thickness and how far a fill keeps from its walls.
fn track(set: &Set) -> (f32, f32) {
    let t = set.v("size", "track");
    (t, (t * 0.19).round().max(2.0).min((t * 0.5 - 1.0).max(1.0)))
}
/// The size of a switch.
pub fn switch_size(set: &Set) -> (f32, f32) {
    (set.v("size", "switch_w"), set.v("size", "switch_h"))
}
/// A target stays at least 24 px both ways.
fn target(r: Rect) -> Rect {
    let (x, y) = r.centre();
    let (w, h) = (r.w.max(24.0), r.h.max(24.0));
    Rect::new(x - w * 0.5, y - h * 0.5, w, h)
}

/// The colours of a mark that is on: a checked box, radio or switch.
fn on_fill(st: St) -> u32 {
    match st {
        St::Disabled => DIM_FILL,
        St::Pressed => PRESS_FILL,
        _ => FILL,
    }
}

/// The role a thing on the board belongs to.
pub fn role_of(id: &str) -> Option<&'static str> {
    let mut words = id.split('.');
    let role = match words.next()? {
        // on the desk
        "gauge" => return Some("meter"),
        "lining" => return Some("lining"),
        "sample" | "live" | "name" => words.next()?,
        "panel" => "panel",
        "float" | "menu" | "dialog" => "floating",
        _ => return None,
    };
    let role = if role == "tab" { "tabs" } else if role == "scroll" { "scrollbar" } else { role };
    ROLES.iter().map(|r| r.0).chain(["panel", "floating", "lining"]).find(|&r| r == role)
}

/// Where a role's cells are.
fn row_of(role: &str) -> (f32, f32) {
    let i = ROLES.iter().position(|r| r.0 == role).unwrap_or(0);
    (BLOCK_X[i / 10], ROW_Y + ROW_H * (i % 10) as f32 + ROW_H * 0.5)
}

/// A depth of the accent fill over the floor of the groove.
pub fn fill_z(kit: &Kit, floor: Face) -> On {
    let above = kit.set.h("fill", "rest").max(0.0);
    On { sheet: floor.sheet, z: floor.z + above + 0.05, obj: 0 }
}

/// One cell: a held sample (column) or the live copy (none).
struct Cell {
    role: &'static str,
    col: Option<usize>,
    at: (f32, f32),
    face: Face,
}

impl Cell {
    fn id(&self, sub: Option<usize>) -> String {
        let role = match self.role {
            "badge" if self.col.is_none() => "badge",
            "tabs" if self.col.is_none() => "tab",
            "scrollbar" if self.col.is_none() => "scroll",
            "checkbox" if self.col.is_none() => "check",
            r => r,
        };
        let mut id = match self.col {
            None => format!("live.{role}"),
            Some(c) => format!("sample.{role}.{c}"),
        };
        if let Some(i) = sub {
            id.push_str(&format!(".{i}"));
        }
        id
    }
    /// The state of the thing (or of its item `sub`), `on` if it is chosen or checked.
    fn st(&self, app: &App, sub: Option<usize>, on: bool) -> St {
        match self.col {
            None => app.state(&self.id(sub), on),
            Some(1) => St::Pointed,
            Some(2) => St::Pressed,
            Some(5) => St::Disabled,
            Some(_) if on => St::On,
            Some(_) => St::Rest,
        }
    }
}

/// The text colour of a label in state `st`.
pub fn lettering(st: St) -> u32 {
    match st {
        St::Disabled => DISABLED,
        St::On | St::Pressed => ACCENT_TEXT,
        _ => INK,
    }
}

/// The tint under the pointer, so that pointed is not shown by depth alone. At low depth a press, which is
/// else a movement, keeps it.
pub fn tint(kit: &mut Kit, on: On, r: Rect, radius: f32, st: St) {
    if st == St::Pointed || (st == St::Pressed && kit.set.over(crate::sets::Over::Depth) < 50.0) {
        kit.rect(on, r, radius, TINT);
    }
}

/// A knob, thumb or scroll thumb whose shape is its only cue keeps a soft outline when depth is low.
pub fn knob_ring(kit: &mut Kit, on: On, r: Rect, radius: f32) {
    if kit.set.over(crate::sets::Over::Depth) < 50.0 {
        let width = kit.set.v("ink", "outline");
        kit.ring(on, r, radius, width, OUTLINE);
    }
}

/// A part of `section` standing in the open face of its cell.
fn raised(kit: &mut Kit, id: &str, section: &str, st: St, r: Rect, face: Face, token: u32) -> On {
    kit.part(id, section, st, r, (face, face.z), token)
}

/// The focus ring round a footprint.
pub fn focus_ring(kit: &mut Kit, face: Face, r: Rect, radius: f32, clear: f32) {
    let (width, gap) = (kit.set.v("ink", "ring"), kit.set.v("ink", "ring_gap"));
    let by = width + gap + clear;
    let on = On { sheet: face.sheet, z: face.z + 0.1, obj: 0 };
    kit.ring(on, r.grow(by), radius + by, width, ACCENT_TEXT);
}
/// How far round its outline a part's recess or fillet reaches.
pub fn reach(kit: &Kit, section: &str) -> f32 {
    let set = &kit.set;
    if set.v(section, "gap") > 0.0 { set.v(section, "gap") + set.round(section, "lip") } else { set.round(section, "fillet") * 0.5 }
}

struct Feet {
    rect: Rect,
    radius: f32,
    /// What its recess or fillet takes round it.
    clear: f32,
}

fn key_like(kit: &mut Kit, c: &Cell, section: &'static str, size: (f32, f32), text: &str, on: bool) -> Feet {
    let id = c.id(None);
    let st = c.st(kit.app, None, on);
    let r = Rect::mid(c.at, size.0, size.1);
    let radius = kit.set.corner(section, "radius");
    let token = match (section, st) {
        ("primary", St::Disabled) => DIM_FILL,
        ("primary", St::Pressed) => PRESS_FILL,
        ("primary", _) => FILL,
        _ => RAISED,
    };
    let top = raised(kit, &id, section, st, r, c.face, token);
    tint(kit, top, r.grow(-2.0), (radius - 2.0).max(0.0), st);
    let colour = if section == "primary" { if st == St::Disabled { DISABLED } else { ON_FILL } } else { lettering(st) };
    if section == "icon_key" {
        // a magnifying glass
        let (x, y) = r.centre();
        let colour = if st == St::Pointed { ACCENT_TEXT } else { colour };
        kit.arc(top, (x - 2.0, y - 2.0), 6.0, 2.0, (0.0, std::f32::consts::TAU), colour);
        kit.line(top, (x + 2.5, y + 2.5), (x + 7.5, y + 7.5), 2.5, colour);
    } else {
        kit.label(top, text, TEXT, if st == St::On || section == "primary" { 700 } else { 500 }, r.centre(), colour);
    }
    kit.hot((top.sheet, top.z), &id, r, section == "icon_key");
    Feet { rect: r, radius, clear: reach(kit, section) }
}

/// A switch in `r` (the set's size). The accent is on its track or on its thumb; the thumb's place says on or
/// off as well.
pub fn toggle(kit: &mut Kit, id: &str, on: bool, st: St, r: Rect, face: Face) {
    let radius = kit.set.corner("shape", "track").min(r.h * 0.5);
    let thumbed = kit.set.v("accent", "switch") > 0.5;
    let floor_colour = if on && !thumbed { on_fill(st) } else { WELL };
    let (floor, lip) = (kit.set.h("well", "floor"), kit.set.round("well", "lip"));
    let groove = kit.well(face, (r, radius), floor, lip, true, floor_colour);
    tint(kit, groove.on(), r, radius, st);
    // the thumb slides: its place moves as a height does
    let d = r.h - 6.0;
    let place = kit.app.anim.value(&format!("{id}.x"), if on { r.x + r.w - d - 3.0 } else { r.x + 3.0 }, if on { St::On } else { St::Rest }, &kit.set);
    let thumb = Rect::new(place, r.y + 3.0, d, d);
    let trad = kit.set.corner("thumb", "radius").min(d * 0.5);
    let token = if on && thumbed { on_fill(st) } else { RAISED };
    let top = kit.part(id, "thumb", st, thumb, (groove, face.z), token);
    knob_ring(kit, top, thumb, trad);
    kit.hot((top.sheet, top.z), id, target(r), false);
}

fn switch(kit: &mut Kit, c: &Cell) -> Feet {
    let id = c.id(None);
    let on = if c.col.is_none() { kit.app.live.switch } else { c.col == Some(3) };
    let st = c.st(kit.app, None, on);
    let (w, h) = switch_size(&kit.set);
    let r = Rect::mid(c.at, w, h);
    toggle(kit, &id, on, st, r, c.face);
    Feet { rect: r, radius: kit.set.corner("shape", "track").min(h * 0.5), clear: 1.5 }
}

fn checkbox(kit: &mut Kit, c: &Cell) -> Feet {
    let id = c.id(None);
    let on = if c.col.is_none() { kit.app.live.check } else { c.col == Some(3) };
    let st = c.st(kit.app, None, on);
    let r = Rect::mid(c.at, 22.0, 22.0);
    let radius = kit.set.corner("shape", "check");
    // the accent fills the box, or only draws the tick in it
    let marked = kit.set.v("accent", "check") > 0.5;
    let colour = if on && !marked { on_fill(st) } else { WELL };
    let (floor, lip) = (kit.set.h("well", "floor"), kit.set.round("well", "lip"));
    let inside = kit.well(c.face, (r, radius), floor, lip, true, colour);
    tint(kit, inside.on(), r, radius, st);
    if st == St::Pressed {
        kit.rect(inside.on(), r, radius, TINT);
    }
    if on {
        let ink = if st == St::Disabled { DISABLED } else if marked { ACCENT_TEXT } else { ON_FILL };
        let (x, y) = r.centre();
        kit.line(inside.on(), (x - 5.5, y), (x - 1.5, y + 4.0), 2.5, ink);
        kit.line(inside.on(), (x - 1.5, y + 4.0), (x + 6.0, y - 4.0), 2.5, ink);
    }
    kit.hot((inside.sheet, inside.z), &id, target(r), false);
    Feet { rect: r, radius, clear: 1.5 }
}

fn radio(kit: &mut Kit, c: &Cell) -> Feet {
    let live = c.col.is_none();
    let (floor, lip) = (kit.set.h("well", "floor"), kit.set.round("well", "lip"));
    let mut feet = Rect::mid(c.at, 22.0, 22.0);
    for i in 0..if live { 2 } else { 1 } {
        let sub = live.then_some(i);
        let id = c.id(sub);
        let on = if live { kit.app.live.radio == i } else { c.col == Some(3) };
        let st = c.st(kit.app, sub, on);
        let x = if live { c.at.0 - 18.0 + 36.0 * i as f32 } else { c.at.0 };
        let r = Rect::mid((x, c.at.1), 22.0, 22.0);
        let marked = kit.set.v("accent", "check") > 0.5;
        let colour = if on && !marked { on_fill(st) } else { WELL };
        let inside = kit.well(c.face, (r, 11.0), floor, lip, true, colour);
        tint(kit, inside.on(), r, 11.0, st);
        if st == St::Pressed {
            kit.rect(inside.on(), r, 11.0, TINT);
        }
        if on {
            let dot = r.grow(-6.0);
            let token = if marked { on_fill(st) } else if st == St::Disabled { DISABLED } else { ON_FILL };
            kit.part(&format!("{id}.dot"), "thumb", st, dot, (inside, c.face.z), token);
        }
        kit.hot((inside.sheet, inside.z), &id, target(r), true);
        if live && kit.app.focus == id {
            feet = r;
        }
    }
    Feet { rect: feet, radius: 11.0, clear: 1.5 }
}

fn strip(kit: &mut Kit, c: &Cell) -> Feet {
    let live = c.col.is_none();
    let r = Rect::mid(c.at, 86.0, 30.0);
    let radius = kit.set.corner("shape", "strip");
    let (floor, lip) = (kit.set.h("well", "floor"), kit.set.round("well", "lip"));
    let groove = kit.well(c.face, (r, radius), floor, lip, false, WELL);
    let chosen = if live { kit.app.live.strip } else if c.col == Some(3) { 1 } else { 0 };
    let radius_of = kit.set.corner("segment", "radius");
    let mut feet = r;
    for (i, name) in ["Day", "Wk", "Mo"].iter().enumerate() {
        let id = c.id(Some(i));
        let on = chosen == i;
        // the pointed and pressed samples show those states on an item that is not chosen
        let st = match c.col {
            Some(1 | 2) if i != 1 => if on { St::On } else { St::Rest },
            _ => c.st(kit.app, Some(i), on),
        };
        let item = Rect::new(r.x + 3.0 + 27.0 * i as f32, r.y + 3.0, 26.0, 24.0);
        // a disabled strip keeps its chosen item
        let body = if st == St::Disabled && !on { St::Rest } else { st };
        let top = kit.part(&id, "segment", body, item, (groove, groove.z), RAISED);
        tint(kit, top, item.grow(-1.0), (radius_of - 1.0).max(0.0), st);
        let colour = match st {
            St::Disabled => DISABLED,
            _ if on || st == St::Pressed => ACCENT_TEXT,
            St::Pointed => INK,
            _ => MUTE,
        };
        kit.label(top, name, TEXT, if on { 700 } else { 500 }, item.centre(), colour);
        kit.hot((top.sheet, top.z), &id, item, false);
        if kit.app.focus == id || (c.col == Some(4) && on) {
            feet = item;
        }
    }
    Feet { rect: feet, radius: radius_of, clear: 0.0 }
}

/// A horizontal slider: groove, fill, knob. The accent is on the fill, the knob's line or both; the knob's
/// place says the value as well. Returns the knob's footprint.
pub fn slider(kit: &mut Kit, id: &str, st: St, face: Face, hit: Rect, share: f32) -> (Rect, f32) {
    let (kw, kh) = (kit.set.v("size", "knob_w"), kit.set.v("size", "knob_h"));
    let (from, len) = travel(hit, kw);
    let mid = hit.centre().1.round();
    let (thick, inset) = track(&kit.set);
    // the groove runs on past the knob's travel, to near its outer edge
    let past = (kw * 0.5).round() - 2.0;
    let groove = Rect::new(from - past, mid - (thick * 0.5).floor(), len + 2.0 * past, thick);
    let radius = kit.set.corner("shape", "track").min(thick * 0.5);
    let (floor, lip) = (kit.set.h("well", "floor"), kit.set.round("well", "lip"));
    let inside = kit.well(face, (groove, radius), floor, lip, true, WELL);
    let accent = kit.set.v("accent", "slider");
    let x = from + len * share.clamp(0.0, 1.0);
    let filled = Rect::new(groove.x + inset, groove.y + inset, (x - groove.x - inset).max(0.0), groove.h - 2.0 * inset);
    let z = fill_z(kit, inside);
    let fill = if accent > 1.5 { if st == St::Disabled { OUTLINE } else { THUMB } } else if st == St::Disabled { DIM_FILL } else { FILL };
    kit.rect(z, filled, radius, fill);
    let knob = Rect::new(x - (kw * 0.5).round(), mid - (kh * 0.5).round(), kw, kh);
    let knob_radius = kit.set.corner("knob", "radius");
    let top = kit.part(id, "knob", st, knob, (inside, face.z), RAISED);
    tint(kit, top, knob.grow(-2.0), knob_radius.min(knob.half_least() - 2.0).max(0.0), st);
    knob_ring(kit, top, knob, knob_radius);
    if kit.set.v("knob", "line") > 0.5 {
        let tall = (kh - 10.0).max(6.0);
        kit.rect(top, Rect::new(x - 1.0, mid - (tall * 0.5).round(), 2.0, tall), 1.0, match st {
            St::Disabled => DIM_FILL,
            _ if accent < 0.5 => MUTE,
            St::Pressed => ACCENT_TEXT,
            _ => FILL,
        });
    }
    let reach = Rect::new(hit.x, hit.y.min(knob.y), hit.w, hit.h.max(knob.h));
    kit.hot((top.sheet, top.z), id, reach, false);
    (knob, knob_radius)
}

fn slider_cell(kit: &mut Kit, c: &Cell) -> Feet {
    let id = c.id(None);
    let st = c.st(kit.app, None, false);
    let value = if c.col.is_none() { kit.app.live.slider } else { 40 };
    let hit = Rect::mid((c.at.0, c.at.1 - 8.0), 84.0, 28.0);
    let (knob, radius) = slider(kit, &id, st, c.face, hit, value as f32 / 100.0);
    kit.value(c.face.on(), &format!("{value} %"), (c.at.0, c.at.1 + 22.0), lettering(st));
    Feet { rect: knob, radius, clear: 0.0 }
}

/// A dial with its arc and pointer.
pub fn dial(kit: &mut Kit, id: &str, st: St, face: Face, centre: (f32, f32), radius: f32, value: i32) -> Feet2 {
    let r = Rect::round(centre, radius);
    let arc = radius + 7.0;
    let angle = DIAL_SWEEP.0 + (DIAL_SWEEP.1 - DIAL_SWEEP.0) * value as f32 / 100.0;
    let fill = if st == St::Disabled { DIM_FILL } else { FILL };
    kit.arc(face.on(), centre, arc, 4.0, DIAL_SWEEP, LINE);
    if value > 0 {
        kit.arc(face.on(), centre, arc, 4.0, (DIAL_SWEEP.0, angle), fill);
    }
    let top = kit.part(id, "dial", st, r, (face, face.z), RAISED);
    tint(kit, top, r.grow(-3.0), radius, st);
    knob_ring(kit, top, r, radius);
    let at = |d: f32| (centre.0 + d * angle.cos(), centre.1 + d * angle.sin());
    let mark = match st {
        St::Disabled => DISABLED,
        _ => ACCENT_TEXT,
    };
    kit.line(top, at(radius * 0.35), at(radius - 5.0), 3.5, mark);
    kit.hot((top.sheet, top.z), id, r, true);
    Feet2 { arc }
}
pub struct Feet2 {
    pub arc: f32,
}

fn dial_cell(kit: &mut Kit, c: &Cell) -> Feet {
    let id = c.id(None);
    let st = c.st(kit.app, None, false);
    let value = if c.col.is_none() { kit.app.live.dial } else { 65 };
    let centre = (c.at.0, c.at.1 - 7.0);
    let d = dial(kit, &id, st, c.face, centre, DIAL_R, value);
    kit.value(c.face.on(), &value.to_string(), (c.at.0, c.at.1 + 35.0), lettering(st));
    // the ring goes round the arc, which belongs to the dial
    Feet { rect: Rect::round(centre, d.arc), radius: d.arc, clear: -2.0 }
}

/// The scale and bar of a meter on the floor of a gauge: ticks from `ticks` to the bar, then the bar from
/// `bar.y` (all) to its foot (nothing).
pub fn scale(kit: &mut Kit, face: Face, ticks: f32, bar: Rect, share: f32, fill: u32) {
    for i in 0..=10 {
        let y = (bar.y + bar.h - bar.h * i as f32 / 10.0).round();
        let from = if i % 5 == 0 { ticks } else { ticks + 3.0 };
        kit.rect(face.on(), Rect::new(from, y - 0.5, bar.x - 3.0 - from, 1.0), 0.0, INK);
    }
    let radius = kit.set.corner("shape", "track").min(bar.w * 0.5);
    kit.rect(face.on(), bar, radius, LINE);
    let h = (bar.h * share.clamp(0.0, 1.0)).round();
    let z = fill_z(kit, face);
    if h > 0.0 {
        kit.rect(z, Rect::new(bar.x, bar.y + bar.h - h, bar.w, h), radius, fill);
    }
}

fn meter(kit: &mut Kit, c: &Cell) -> Feet {
    let r = Rect::mid((c.at.0 - 14.0, c.at.1), 26.0, 62.0);
    let st = c.st(kit.app, None, false);
    let value = if c.col.is_none() { kit.app.live.slider } else { 65 };
    let radius = kit.set.corner("shape", "readout");
    let fill = if st == St::Disabled { DIM_FILL } else { FILL };
    kit.gauge(c.face, (r, radius), true, |kit, inside| {
        scale(kit, inside, r.x, Rect::new(r.x + 12.0, r.y + 7.0, 8.0, r.h - 14.0), value as f32 / 100.0, fill);
    });
    kit.value(c.face.on(), &value.to_string(), (c.at.0 + 20.0, c.at.1), lettering(st));
    Feet { rect: r, radius, clear: 1.5 }
}

fn progress(kit: &mut Kit, c: &Cell) -> Feet {
    let (thick, inset) = track(&kit.set);
    let h = thick.max(10.0);
    let r = Rect::mid((c.at.0, c.at.1 - 8.0), 72.0, h);
    let st = c.st(kit.app, None, false);
    let value = if c.col.is_none() { kit.app.live.slider } else { 40 };
    let radius = kit.set.corner("shape", "track").min(h * 0.5);
    let (floor, lip) = (kit.set.h("well", "floor"), kit.set.round("well", "lip"));
    let inside = kit.well(c.face, (r, radius), floor, lip, true, WELL);
    let w = ((r.w - 2.0 * inset) * value as f32 / 100.0).round();
    let z = fill_z(kit, inside);
    kit.rect(z, Rect::new(r.x + inset, r.y + inset, w, r.h - 2.0 * inset), radius, if st == St::Disabled { DIM_FILL } else { FILL });
    kit.value(c.face.on(), &format!("{value} %"), (c.at.0, c.at.1 + 14.0), lettering(st));
    Feet { rect: r, radius, clear: 1.5 }
}

fn field(kit: &mut Kit, c: &Cell) -> Feet {
    let id = c.id(None);
    let st = c.st(kit.app, None, false);
    let r = Rect::mid(c.at, 72.0, 30.0);
    let radius = kit.set.corner("shape", "field");
    let (floor, lip) = (kit.set.h("well", "floor"), kit.set.round("well", "lip"));
    let inside = kit.well(c.face, (r, radius), floor, lip, true, WELL);
    tint(kit, inside.on(), r, radius, st);
    let typing = c.col == Some(4) || (c.col.is_none() && kit.app.focus == id);
    let (text, colour) = match st {
        St::Disabled => ("Name", DISABLED),
        _ if typing => ("Ada", INK),
        _ => ("Name", MUTE),
    };
    let rect = kit.label(inside.on(), text, TEXT, 400, (r.x + 22.0, c.at.1), colour);
    if typing {
        kit.rect(inside.on(), Rect::new(rect[2] + 2.0, c.at.1 - 8.0, 1.5, 16.0), 0.0, ACCENT_TEXT);
    }
    kit.hot((inside.sheet, inside.z), &id, r, false);
    Feet { rect: r, radius, clear: 1.5 }
}

fn badge(kit: &mut Kit, c: &Cell) -> Feet {
    let id = c.id(None);
    let on = if c.col.is_none() { kit.app.live.chip } else { c.col == Some(3) };
    let st = c.st(kit.app, None, on);
    let r = Rect::mid(c.at, 50.0, 22.0);
    let radius = kit.set.corner("badge", "radius").min(11.0);
    let top = raised(kit, &id, "badge", st, r, c.face, RAISED);
    tint(kit, top, r.grow(-1.0), radius, st);
    kit.label(top, "New", TEXT, 600, r.centre(), lettering(st));
    kit.hot((top.sheet, top.z), &id, r, false);
    Feet { rect: r, radius, clear: reach(kit, "badge") }
}

fn alert(kit: &mut Kit, c: &Cell) -> Feet {
    let id = c.id(None);
    let r = Rect::mid(c.at, if c.col.is_none() { 108.0 } else { 88.0 }, 46.0);
    let radius = kit.set.corner("alert", "radius");
    let top = raised(kit, &id, "alert", St::Rest, r, c.face, RAISED);
    kit.rect(top, Rect::new(r.x + 5.0, r.y + 7.0, 4.0, r.h - 14.0), 2.0, INFO);
    let t = kit.text(top, "Saved", TEXT, 700, (r.x + 15.0, r.y + 19.0), INK);
    kit.probe(top, t, "label", INK);
    let t = kit.text(top, "3 files", TEXT, 400, (r.x + 15.0, r.y + 37.0), MUTE);
    kit.probe(top, t, "caption", MUTE);
    Feet { rect: r, radius, clear: reach(kit, "alert") }
}

/// An item of a row of tabs, a list or a table: sunk and in accent when it is the current one.
pub fn row_item(kit: &mut Kit, id: &str, st: St, on: bool, r: Rect, face: Face) -> (On, u32, f32) {
    let radius = kit.set.corner("row", "radius");
    let top = kit.part(id, "row", st, r, (face, face.z), face.token);
    if st == St::Pointed && !on {
        kit.rect(top, r, radius, TINT);
    }
    let colour = match st {
        St::Disabled => DISABLED,
        _ if on || st == St::Pressed => ACCENT_TEXT,
        St::Pointed => INK,
        _ => MUTE,
    };
    kit.hot((top.sheet, top.z), id, r, false);
    (top, colour, radius)
}

pub fn seam(kit: &mut Kit, face: Face, x: f32, y: f32, w: f32) {
    let (floor, lip) = (kit.set.h("divider", "floor"), kit.set.round("divider", "lip"));
    let r = Rect::new(x, y - 1.0, w, 2.0);
    kit.well(face, (r, 1.0), floor, lip, false, WELL);
    // at no depth the line is still drawn
    if floor == 0.0 {
        kit.rect(face.on(), r, 1.0, LINE);
    }
}

/// The items of a list, table or tab row: one sample, or the live copy's few.
fn items(kit: &mut Kit, c: &Cell) -> Feet {
    let live = c.col.is_none();
    let (names, size, step): (&[&str], (f32, f32), (f32, f32)) = match c.role {
        "tabs" => (&["Log", "Map"], (46.0, 28.0), (54.0, 0.0)),
        "list" => (&["Inbox", "Drafts", "Sent"], (84.0, 22.0), (0.0, 26.0)),
        _ => (&["main", "dev", "docs"], (86.0, 22.0), (0.0, 26.0)),
    };
    let names = if live { names } else { &names[..1] };
    let chosen = match c.role {
        "tabs" => kit.app.live.tab,
        "list" => kit.app.live.list,
        _ => kit.app.live.table,
    };
    let n = names.len() as f32 - 1.0;
    let radius = kit.set.corner("row", "radius");
    let mut feet = Rect::mid(c.at, size.0, size.1);
    for (i, name) in names.iter().enumerate() {
        let sub = live.then_some(i);
        let id = c.id(sub);
        let on = if live { chosen == i } else { c.col == Some(3) };
        let st = c.st(kit.app, sub, on);
        // the current item keeps its sunk face under the pointer
        let st = if on && st == St::Pointed { St::On } else { st };
        let lift = if c.role == "tabs" { -3.0 } else { 0.0 };
        let r = Rect::mid((c.at.0 + (i as f32 - n * 0.5) * step.0, c.at.1 + lift + (i as f32 - n * 0.5) * step.1), size.0, size.1);
        let (top, colour, _) = row_item(kit, &id, st, on, r, c.face);
        match c.role {
            "tabs" => {
                kit.label(top, name, TEXT, if on { 700 } else { 500 }, (r.centre().0, r.centre().1 - 1.0), colour);
                if on {
                    kit.rect(top, Rect::new(r.x + 8.0, r.y + r.h - 5.0, r.w - 16.0, 3.0), 1.5, colour);
                }
            }
            "list" => {
                let t = kit.text(top, name, TEXT, if on { 700 } else { 400 }, (r.x + 12.0, r.centre().1 + 4.5), colour);
                if st != St::Disabled {
                    kit.probe(top, t, if colour == ACCENT_TEXT { "accent text" } else { "caption" }, colour);
                }
                if on {
                    kit.rect(top, Rect::new(r.x + 3.0, r.y + 4.0, 3.0, r.h - 8.0), 1.5, colour);
                }
            }
            _ => {
                let first = if colour == MUTE { INK } else { colour };
                let t = kit.text(top, name, TEXT, if on { 700 } else { 400 }, (r.x + 10.0, r.centre().1 + 4.5), first);
                if st != St::Disabled {
                    kit.probe(top, t, if first == ACCENT_TEXT { "accent text" } else { "label" }, first);
                }
                let numbers = ["12", "4", "31"];
                let t = kit.text(top, numbers[i], TEXT, 400, (r.x + r.w - 24.0, r.centre().1 + 4.5), if st == St::Disabled { DISABLED } else { MUTE });
                if st != St::Disabled {
                    kit.probe(top, t, "caption", MUTE);
                }
            }
        }
        if kit.app.focus == id {
            feet = r;
        }
    }
    let width = if c.role == "tabs" && !live { 70.0 } else if live { 112.0 } else { 86.0 };
    match c.role {
        "tabs" => seam(kit, c.face, c.at.0 - width * 0.5, c.at.1 + 17.0, width),
        "table" => {
            for k in 0..=names.len() {
                seam(kit, c.face, c.at.0 - 43.0, c.at.1 - 13.0 * names.len() as f32 + 26.0 * k as f32, 86.0);
            }
        }
        _ => {}
    }
    // in a row or list the ring is on the item's own edge
    let (width, gap) = (kit.set.v("ink", "ring"), kit.set.v("ink", "ring_gap"));
    Feet { rect: feet, radius, clear: -width - gap }
}

fn scrollbar(kit: &mut Kit, c: &Cell) -> Feet {
    let id = c.id(None);
    let st = c.st(kit.app, None, false);
    let value = if c.col.is_none() { kit.app.live.scroll } else { 30 };
    let r = Rect::mid(c.at, 72.0, 12.0);
    let radius = kit.set.corner("shape", "track").min(6.0);
    let (floor, lip) = (kit.set.h("well", "floor"), kit.set.round("well", "lip"));
    let inside = kit.well(c.face, (r, radius), floor, lip, true, WELL);
    // the thumb is 30 wide in a 72 track; the hit rectangle's travel is the thumb's middle
    let hit = Rect::new(r.x + 7.0, r.y - 8.0, r.w - 14.0, 28.0);
    let (from, len) = travel(hit, 16.0);
    let x = from + len * value as f32 / 100.0;
    let thumb = Rect::new(x - 15.0, r.y + 2.0, 30.0, 8.0);
    let token = match st {
        St::Pointed | St::Pressed => ACCENT_TEXT,
        St::Disabled => LINE,
        _ => THUMB,
    };
    kit.part(&id, "scroll_thumb", st, thumb, (inside, inside.z), token);
    kit.hot((inside.sheet, inside.z + kit.set.h("scroll_thumb", "rest")), &id, hit, false);
    Feet { rect: r, radius, clear: 1.5 }
}

fn divider(kit: &mut Kit, c: &Cell) -> Feet {
    let w = if c.col.is_none() { 108.0 } else { 76.0 };
    seam(kit, c.face, c.at.0 - w * 0.5, c.at.1, w);
    Feet { rect: Rect::mid(c.at, w, 2.0), radius: 1.0, clear: 0.0 }
}

fn readout(kit: &mut Kit, c: &Cell) -> Feet {
    let st = c.st(kit.app, None, false);
    let value = if c.col.is_none() { kit.app.live.slider as f32 * 1.8 } else { 72.4 };
    let r = Rect::mid(c.at, 74.0, 34.0);
    let radius = kit.set.corner("shape", "readout");
    let colour = if st == St::Disabled { DISABLED } else { INK };
    kit.gauge(c.face, (r, radius), false, |kit, inside| {
        kit.label(inside.on(), &format!("{value:.1}"), 17.0, 600, r.centre(), colour);
    });
    Feet { rect: r, radius, clear: 0.0 }
}

fn cell(kit: &mut Kit, c: &Cell) {
    let feet = match c.role {
        "key" => key_like(kit, c, "key", (70.0, 30.0), "Copy", if c.col.is_none() { kit.app.live.key } else { c.col == Some(3) }),
        "primary" => key_like(kit, c, "primary", (70.0, 30.0), "Send", false),
        "icon" => key_like(kit, c, "icon_key", (36.0, 36.0), "", if c.col.is_none() { kit.app.live.icon } else { c.col == Some(3) }),
        "switch" => switch(kit, c),
        "checkbox" => checkbox(kit, c),
        "radio" => radio(kit, c),
        "strip" => strip(kit, c),
        "slider" => slider_cell(kit, c),
        "dial" => dial_cell(kit, c),
        "meter" => meter(kit, c),
        "progress" => progress(kit, c),
        "field" => field(kit, c),
        "badge" => badge(kit, c),
        "alert" => alert(kit, c),
        "tabs" | "list" | "table" => items(kit, c),
        "scrollbar" => scrollbar(kit, c),
        "divider" => divider(kit, c),
        _ => readout(kit, c),
    };
    // the focused column is a held sample; the one real ring is on the live copy that has focus
    let focused = match c.col {
        Some(col) => col == 4,
        None => {
            let id = c.id(None);
            kit.app.focus == id || kit.app.focus.starts_with(&format!("{id}."))
        }
    };
    if focused && !matches!(c.role, "meter" | "progress" | "alert" | "divider" | "readout") {
        focus_ring(kit, c.face, feet.rect, feet.radius, feet.clear);
    }
}

/// The live copy of a role on any face.
pub fn sample(kit: &mut Kit, role: &'static str, at: (f32, f32), face: Face) {
    cell(kit, &Cell { role, col: None, at, face });
}

/// The floating things, over a column of content.
fn floating(kit: &mut Kit, panel: Face) {
    const X: f32 = 1534.0;
    // something for them to float over
    let lines = [
        "Draft of the release notes",
        "Twelve changes since the last tag, two of them",
        "visible to people who never open the settings.",
        "The dial now turns round its own middle, and",
        "a key that is on stays sunk until it is let go.",
    ];
    for block in 0..5 {
        let y = 76.0 + 168.0 * block as f32;
        for (i, line) in lines.iter().enumerate() {
            let t = kit.text(panel.on(), line, TEXT, if i == 0 { 700 } else { 400 }, (X, y + 20.0 * i as f32), if i == 0 { INK } else { SHADE_MUTE });
            kit.probe(panel.on(), t, if i == 0 { "label" } else { "caption" }, if i == 0 { INK } else { SHADE_MUTE });
        }
        seam(kit, panel, X, y + 112.0, 350.0);
    }
    let set = kit.set.clone();
    let slab = |kit: &mut Kit, id: &str, r: Rect, from: &str| {
        let radius = set.corner("floating", "radius");
        // at least a hair above the panel, so that it hides what is written under it
        let face = kit.slab(panel, (r, radius), set.h("floating", from).max(0.3), set.h("floating", "thickness").max(0.05), set.round("floating", "edge"), RAISED);
        kit.hot((face.sheet, face.z), id, r, false);
        // at no depth the slab is told from what is under it by its outline
        if set.over(crate::sets::Over::Depth) < 50.0 {
            kit.ring(face.on(), r, radius, set.v("ink", "outline"), OUTLINE);
        }
        face
    };

    let r = Rect::new(X + 40.0, 108.0, 164.0, 34.0);
    let tip = slab(kit, "float.tooltip", r, "tooltip");
    kit.label(tip.on(), "Saves the draft", TEXT, 500, r.centre(), INK);

    let r = Rect::new(X + 130.0, 268.0, 200.0, 156.0);
    let menu = slab(kit, "float.menu", r, "menu");
    for (i, name) in ["Rename", "Duplicate", "Move to…", "Archive"].iter().enumerate() {
        let id = format!("menu.{i}");
        let item = Rect::new(r.x + 10.0, r.y + 10.0 + 35.0 * i as f32, r.w - 20.0, 30.0);
        let on = kit.app.live.menu == i;
        let st = kit.app.state(&id, on);
        let (top, colour, _) = row_item(kit, &id, st, on, item, menu);
        let colour = if colour == MUTE { INK } else { colour };
        let t = kit.text(top, name, TEXT, if on { 700 } else { 400 }, (item.x + 12.0, item.centre().1 + 4.5), colour);
        kit.probe(top, t, if colour == ACCENT_TEXT { "accent text" } else { "label" }, colour);
        if on {
            let (x, y) = (item.x + item.w - 20.0, item.centre().1);
            kit.line(top, (x, y), (x + 4.0, y + 4.0), 2.0, colour);
            kit.line(top, (x + 4.0, y + 4.0), (x + 11.0, y - 4.0), 2.0, colour);
        }
    }

    let r = Rect::new(X + 16.0, 588.0, 320.0, 150.0);
    let dialog = slab(kit, "float.dialog", r, "dialog");
    let t = kit.text(dialog.on(), "Delete this draft?", 17.0, 700, (r.x + 22.0, r.y + 36.0), INK);
    kit.probe(dialog.on(), t, "label", INK);
    let t = kit.text(dialog.on(), "It cannot be brought back afterwards.", TEXT, 400, (r.x + 22.0, r.y + 62.0), MUTE);
    kit.probe(dialog.on(), t, "caption", MUTE);
    for (i, (name, section)) in [("Keep", "key"), ("Delete", "primary")].into_iter().enumerate() {
        let id = format!("dialog.{i}");
        let key = Rect::new(r.x + r.w - 204.0 + 98.0 * i as f32, r.y + r.h - 52.0, 82.0, 32.0);
        let st = kit.app.state(&id, false);
        let token = if section == "key" { RAISED } else if st == St::Pressed { PRESS_FILL } else { FILL };
        let top = kit.part(&id, section, st, key, (dialog, dialog.z), token);
        let radius = kit.set.corner(section, "radius");
        tint(kit, top, key.grow(-2.0), radius, st);
        let colour = if section == "key" { lettering(st) } else { ON_FILL };
        kit.label(top, name, TEXT, 700, key.centre(), colour);
        kit.hot((top.sheet, top.z), &id, key, false);
        if kit.app.focus == id {
            let clear = reach(kit, section);
            focus_ring(kit, dialog, key, radius, clear);
        }
    }
}

pub fn draw(kit: &mut Kit, canvas: Face) {
    let set = kit.set.clone();
    let panel = kit.slab(canvas, (PANEL, set.corner("panel", "radius")), 0.0, -canvas.z, set.round("panel", "edge"), RAISED);
    kit.hot((0, panel.z - 0.01), "panel", PANEL, false);
    for (b, &bx) in BLOCK_X.iter().enumerate() {
        for (i, name) in COLS.iter().enumerate() {
            kit.label(panel.on(), name, TEXT, 600, (bx + NAME_W + COL_W * (i as f32 + 0.5), 50.0), MUTE);
        }
        kit.label(panel.on(), "live", TEXT, 700, (bx + NAME_W + COL_W * 6.0 + LIVE_W * 0.5, 50.0), MUTE);
        // between the two blocks
        if b == 1 {
            let (floor, lip) = (set.h("divider", "floor"), set.round("divider", "lip"));
            kit.well(panel, (Rect::new(bx - 11.0, 46.0, 2.0, 852.0), 1.0), floor, lip, false, WELL);
        }
    }
    kit.label(panel.on(), "tooltip, menu, dialog", TEXT, 600, (1709.0, 50.0), MUTE);
    for (role, name) in ROLES {
        let (bx, cy) = row_of(role);
        let chosen = kit.app.role == role;
        let t = kit.text(panel.on(), name, TEXT, if chosen { 700 } else { 400 }, (bx, cy + 4.5), if chosen { ACCENT_TEXT } else { MUTE });
        kit.probe(panel.on(), t, if chosen { "accent text" } else { "caption" }, if chosen { ACCENT_TEXT } else { MUTE });
        kit.hot((0, panel.z), &format!("name.{role}"), Rect::new(bx - 6.0, cy - 16.0, NAME_W, 32.0), false);
        for col in 0..6 {
            if !has(role, col) {
                continue;
            }
            let at = (bx + NAME_W + COL_W * (col as f32 + 0.5), cy);
            let first = kit.frame.hots.len();
            cell(kit, &Cell { role, col: Some(col), at, face: panel });
            // a held sample is one thing to the pointer: its cell
            kit.frame.hots.truncate(first);
            kit.hot((0, panel.z), &format!("sample.{role}.{col}"), Rect::mid(at, COL_W - 6.0, ROW_H - 16.0), false);
        }
        cell(kit, &Cell { role, col: None, at: (bx + NAME_W + COL_W * 6.0 + LIVE_W * 0.5, cy), face: panel });
    }
    floating(kit, panel);
}
