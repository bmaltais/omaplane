//! How a menu is drawn and pointed at: the plain list, or the sun. What is in it is `menu.rs`. A form lays the
//! entries of the open level out, says where each was put (for the pointer) and draws them on a level surface
//! over everything. A sun's submenu lies on a second ring round the first disk, with the same centre.
use crate::anim::St;
use crate::app::{App, View};
use crate::board;
use crate::camera::Camera;
use crate::body::Sector;
use crate::fan::{self, FIRST, Fan, Size};
use crate::menu::{self, Entry, Spot, Verb, What};
use crate::page::*;
use crate::scene::{Rect, Surface};
use crate::sets::{Over, Set};
use std::f32::consts::{PI, TAU};

const ROW: f32 = 28.0;
const HEAD: f32 = 34.0;
/// The room a divider takes between two rows.
const DIVIDER: f32 = 9.0;
/// The window's edge is kept clear by this.
const EDGE: f32 = 8.0;

/// The menu's surface and what it needs to lay itself out on it.
struct Layer {
    /// The canvas of the surface: what slabs are raised from.
    under: Face,
    /// Thickness of its slabs and the height of their tops.
    thick: f32,
    top: f32,
}

/// The point of the menu's surface at height `z` that is seen at `at`.
fn plane(app: &App, at: (f32, f32), z: f32) -> (f32, f32) {
    seen_from(&app.camera, app.win, at, z)
}
fn seen_from(camera: &Camera, win: (f32, f32), at: (f32, f32), z: f32) -> (f32, f32) {
    let (o, d) = camera.ray(at, win.0, win.1);
    let t = (z - o[2]) / d[2];
    (o[0] + d[0] * t, o[1] + d[1] * t)
}

/// What of the menu is under the pointer.
pub fn under(app: &App, at: (f32, f32)) -> Option<Hot> {
    let m = app.ui.menu.as_ref()?;
    // the last drawn lies on top
    let spot = m.spots.iter().rev().find(|s| s.has(plane(app, at, s.z)))?;
    Some(Hot { id: spot.id(), sheet: 0, surface: Surface::LEVEL, rect: Rect::mid(spot.mid, 2.0 * spot.half.0, 2.0 * spot.half.1), z: spot.z, round: false })
}

/// A new level surface over everything, for the menu.
fn layer(kit: &mut Kit, canvas: Face) -> Layer {
    let sheet = kit.frame.sheets.len();
    kit.frame.sheets.push(Sheet { surface: Surface::LEVEL, elems: Vec::new(), body: 0, wedge: None, leaning: false, over: true });
    let thick = thickness(&kit.set);
    let under = Face { sheet, level: canvas.z, z: canvas.z, token: CANVAS };
    Layer { under, thick, top: 4.0 + thick }
}
fn thickness(set: &Set) -> f32 {
    set.h("floating", "thickness").max(4.0)
}
/// How much larger than on the plane a thing at height `z` is seen from straight above.
fn magnified(app: &App, z: f32) -> f32 {
    app.camera.eye / (app.camera.eye - z)
}

impl Layer {
    /// How far over the canvas its slabs begin.
    fn base(&self) -> f32 {
        self.top - self.thick - self.under.z
    }
}

/// A slab of the menu; its top is at the layer's height.
fn slab(kit: &mut Kit, layer: &Layer, r: Rect, radius: f32) -> Face {
    let edge = kit.set.round("floating", "edge");
    let face = kit.slab(layer.under, (r, radius), layer.base(), layer.thick, edge, RAISED);
    if kit.set.over(Over::Depth) < 50.0 {
        let width = kit.set.v("ink", "outline");
        kit.ring(face.on(), r, radius, width, OUTLINE);
    }
    face
}

/// Rings the thing the menu (or a click in settings mode) belongs to, on its own surface.
pub fn tie(kit: &mut Kit, thing: Option<&str>) {
    let Some(hot) = thing.and_then(|id| kit.frame.hots.iter().find(|h| h.id == id)).cloned() else { return };
    let r = hot.rect.grow(4.0);
    let radius = if hot.round { r.half_least() } else { 10.0 };
    let width = kit.set.v("ink", "ring").max(2.5);
    kit.ring(On { sheet: hot.sheet, z: hot.z.max(0.0) + 0.8, obj: 0 }, r, radius, width, ACCENT_TEXT);
}

/// Text under the menu is not read: it is left out of the contrast measure.
fn cover(kit: &mut Kit, has: impl Fn((f32, f32)) -> bool) {
    let (camera, win) = (kit.app.camera, kit.app.win);
    kit.frame.probes.retain(|p| {
        let [x0, y0, x1, y1] = p.rect;
        let corners = [(x0, y0), (x1, y0), (x1, y1), (x0, y1), ((x0 + x1) * 0.5, (y0 + y1) * 0.5)];
        !corners.iter().any(|&(u, v)| has(camera.project(p.surface.world([u, v, p.z]), win.0, win.1)))
    });
}

/// A key as written on a small cap, its right edge at `right`.
fn key_cap(kit: &mut Kit, on: On, key: &str, (right, mid): (f32, f32), size: f32, colour: u32) {
    let w = (kit.width(key, size, 600) + 12.0).max(size + 9.0).round();
    let r = Rect::new(right - w, mid - ((size + 7.0) * 0.5).round(), w, size + 7.0);
    kit.ring(on, r, 5.0, 1.0, OUTLINE);
    kit.label(on, key, size, 600, r.centre(), colour);
}

/// The tick before the name of the one in use.
fn mark(kit: &mut Kit, on: On, e: &Entry, (x, y): (f32, f32)) {
    if e.mark {
        kit.line(on, (x - 4.0, y), (x - 1.0, y + 3.5), 2.0, ACCENT_TEXT);
        kit.line(on, (x - 1.0, y + 3.5), (x + 5.0, y - 4.0), 2.0, ACCENT_TEXT);
    }
}

/// A small tag over everything, its middle at `at` on the window, kept inside it.
pub fn tag(kit: &mut Kit, canvas: Face, (x, y): (f32, f32), text: &str) {
    let w = (kit.width(text, TEXT, 600) + 24.0).round();
    let (ww, wh) = kit.app.win;
    let (x, y) = ((x - w * 0.5).clamp(EDGE, ww - w - EDGE), y.min(wh - 30.0));
    let layer = layer(kit, canvas);
    let near = plane(kit.app, (x, y), layer.top);
    let r = Rect::new(near.0.round(), near.1.round(), w, 26.0);
    cover(kit, |q| Rect::new(x, y, w, 26.0).grow(2.0).has(q));
    let face = slab(kit, &layer, r, 13.0);
    kit.ring(face.on(), r, 13.0, 1.5, OUTLINE);
    kit.label(face.on(), text, TEXT, 600, r.centre(), INK);
}

/// The groups of a menu: for each, its first and last entry.
fn groups(entries: &[Entry]) -> Vec<(usize, usize)> {
    fan_of(entries, FIRST).groups()
}
/// Whether a menu's groups are coloured.
fn tinted(kit: &Kit, groups: &[(usize, usize)]) -> bool {
    groups.len() > 1 && kit.app.habit.tint > 0.0
}

/// Where row `i` begins under the head of a list.
fn row_at(entries: &[Entry], i: usize) -> f32 {
    let lines = entries.iter().take(i + 1).skip(1).filter(|e| e.divider).count();
    ROW * i as f32 + DIVIDER * lines as f32
}

/// A list's size: width and height.
fn size(kit: &mut Kit, title: &str, entries: &[Entry]) -> (f32, f32) {
    let names = entries.iter().map(|e| {
        let key = menu::cap(e.verb);
        kit.width(&e.name, TEXT, 700) + kit.width(key, TEXT, 600).max(10.0)
    }).fold(0.0, f32::max);
    let w = (names + 74.0).max(kit.width(title, TEXT, 700) + 40.0).max(190.0).ceil();
    (w, HEAD + row_at(entries, entries.len().saturating_sub(1)) + ROW + 8.0)
}

/// The arrow of an entry that opens a submenu, its point at `x`.
fn arrow(kit: &mut Kit, on: On, (x, y): (f32, f32), colour: u32) {
    kit.line(on, (x - 4.0, y - 4.0), (x, y), 1.5, colour);
    kit.line(on, (x, y), (x - 4.0, y + 4.0), 1.5, colour);
}

/// One list on the window at `at`: its title and rows, the groups apart. `chosen`: the row that is lit;
/// `part`: what a row is to the pointer. `slide`: how far it still has to come.
#[allow(clippy::too_many_arguments)]
fn column(kit: &mut Kit, layer: &Layer, at: (f32, f32), slide: f32, title: &str, entries: &[Entry], chosen: usize, part: fn(usize) -> What, spots: &mut Vec<Spot>) {
    let (w, h) = size(kit, title, entries);
    let near = plane(kit.app, at, layer.top);
    let r = Rect::new((near.0 - slide).round(), near.1.round(), w, h);
    cover(kit, |q| Rect::new(at.0, at.1, w, h).grow(2.0).has(q));
    let radius = kit.set.corner("floating", "radius").min(14.0);
    let face = slab(kit, layer, r, radius);
    kit.fit(face.on(), title, (TEXT, 700), w - 24.0, (r.x + 14.0, r.y + 22.0), MUTE);
    kit.rect(face.on(), Rect::new(r.x + 10.0, r.y + HEAD - 4.0, w - 20.0, 1.0), 0.0, LINE);
    let groups = groups(entries);
    if tinted(kit, &groups) {
        for (g, &(a, b)) in groups.iter().enumerate() {
            let top = r.y + HEAD + row_at(entries, a);
            let tall = row_at(entries, b) + ROW - row_at(entries, a);
            kit.rect(face.on(), Rect::new(r.x + 4.0, top, w - 8.0, tall), 9.0, SECTION + g as u32 % 3);
        }
    }
    for (i, e) in entries.iter().enumerate() {
        let row = Rect::new(r.x + 6.0, r.y + HEAD + row_at(entries, i), w - 12.0, ROW);
        let cy = row.centre().1;
        let spot = Spot { what: part(i), mid: row.centre(), half: (row.w * 0.5, ROW * 0.5), turn: 0.0, sector: None, z: face.z };
        let id = spot.id();
        if i > 0 && e.divider {
            kit.rect(face.on(), Rect::new(r.x + 10.0, (row.y - DIVIDER * 0.5).round(), w - 20.0, 1.0), 0.0, OUTLINE);
        }
        let here = i == chosen;
        if here || kit.app.hover.as_deref() == Some(id.as_str()) {
            // on the bare face, not on a group's colour, which accent text is not read on
            kit.rect(face.on(), row, 7.0, RAISED);
            kit.rect(face.on(), row, 7.0, TINT);
        }
        if here {
            kit.rect(face.on(), Rect::new(row.x + 1.0, cy - 8.0, 3.0, 16.0), 1.5, ACCENT_TEXT);
        }
        let colour = match (e.on, here) {
            (false, _) => DISABLED,
            (true, true) => ACCENT_TEXT,
            _ => INK,
        };
        mark(kit, face.on(), e, (row.x + 14.0, cy));
        kit.fit(face.on(), &e.name, (TEXT, if here { 700 } else { 500 }), w, (row.x + 26.0, cy + 4.5), colour);
        let key = menu::cap(e.verb);
        if !e.sub.is_empty() {
            arrow(kit, face.on(), (row.x + row.w - 10.0, cy), colour);
        } else if !key.is_empty() {
            key_cap(kit, face.on(), key, (row.x + row.w - 6.0, cy), TEXT, if e.on { INK } else { DISABLED });
        }
        spots.push(spot);
        kit.hot((face.sheet, face.z), &id, Rect::mid(row.centre(), row.w, ROW), false);
    }
}

/// The plain list, beside the thing and as near the pointer as that allows; a submenu beside its entry.
fn list(kit: &mut Kit, canvas: Face, entries: &[Entry], p: f32) -> Vec<Spot> {
    let Some(m) = kit.app.ui.menu.as_ref() else { return Vec::new() };
    let (thing, at, seat, chosen, sub, beside) = (m.thing.clone(), m.at, m.seat, m.chosen(entries.len()), m.sub, m.sub.is_some() && !m.top_sun);
    let layer = layer(kit, canvas);
    let top = menu::entries(kit.app, thing.as_deref());
    let below = sub.map(|i| top[i].name.clone());
    let (first, title, lit) = match (beside, &below, sub) {
        (true, _, Some(i)) => (&top[..], menu::title(thing.as_deref()), i),
        (false, Some(name), _) => (entries, name.clone(), chosen),
        _ => (entries, menu::title(thing.as_deref()), chosen),
    };
    let (w, h) = size(kit, &title, first);
    let (ww, wh) = kit.app.win;
    // beside the thing, so that it stays in sight; else just beside the pointer
    let (left, right) = seat.map_or((at.0 - 12.0, at.0 + 12.0), |s| (s.x - 10.0, s.x + s.w + 10.0));
    let x = if right + w <= ww - EDGE { right } else { left - w };
    // the first entry level with the pointer; near the bottom it opens upwards
    let down = at.1 - HEAD - ROW * 0.5;
    let y = if down + h <= wh - EDGE { down } else { at.1 + ROW * 0.5 + 8.0 - h };
    let inside = |x: f32, y: f32, w: f32, h: f32| (x.clamp(EDGE, ww - w - EDGE), y.clamp(EDGE, (wh - h - EDGE).max(EDGE)));
    let (x, y) = inside(x, y, w, h);
    let mut spots = Vec::new();
    let part: fn(usize) -> What = if beside { What::Parent } else { What::Entry };
    column(kit, &layer, (x, y), 8.0 * (1.0 - p), &title, first, lit, part, &mut spots);
    if let (true, Some(i), Some(name)) = (beside, sub, below) {
        let (cw, ch) = size(kit, &name, entries);
        let cx = if x + w + 4.0 + cw <= ww - EDGE { x + w + 4.0 } else { x - cw - 4.0 };
        // its first row level with the entry it belongs to
        let (cx, cy) = inside(cx, y + row_at(first, i), cw, ch);
        column(kit, &layer, (cx, cy), 0.0, &name, entries, chosen, What::Entry, &mut spots);
    }
    spots
}

// ---- the sun ----

/// Text sizes of a ray: at rest, and level at the right.
const RAY: (f32, f32) = (TEXT, 15.0);
/// The heights of a ray's box, at rest and level: half of each makes the fan's pitch.
const BOX: (f32, f32) = (22.0, 26.0);
const PAD: f32 = 10.0;
/// Room for the mark before a name.
const MARK: f32 = 16.0;
/// Room for the arrow of a submenu after it.
const ARROW: f32 = 14.0;
/// The longest a ray is from where the words begin; a longer name is cut.
const LONGEST: f32 = 230.0;
/// The outer ring of a submenu: the empty disk it keeps between itself and any word, and how far it slides
/// out over the rim as it rises.
const RING_MARGIN: f32 = 6.0;
const RING_SLIDE: f32 = 24.0;

fn lead(e: &Entry) -> f32 {
    if e.mark { MARK } else { 0.0 }
}

/// What the chosen entry would do, shown at the centre on the thing itself.
fn preview(kit: &mut Kit, face: Face, c: (f32, f32), thing: Option<&str>, e: &Entry) {
    let on = face.on();
    let say = |kit: &mut Kit, text: &str, y: f32| {
        let w = kit.width(text, TEXT, 600).min(84.0);
        kit.fit(face.on(), text, (TEXT, 600), 84.0, (c.0 - w * 0.5, y), INK);
    };
    let dial = |kit: &mut Kit, volume: i32, muted: bool| {
        let st = if muted { St::Disabled } else { St::Rest };
        board::dial(kit, "mv.preview", st, face, (c.0, c.1 - 8.0), 17.0, volume);
    };
    let key = |kit: &mut Kit, text: &str, down: bool| {
        let r = Rect::mid((c.0, c.1 - 2.0), 72.0, 30.0);
        let st = if down { St::On } else { St::Rest };
        let top = kit.part("mv.key", "key", st, r, (face, face.z), RAISED);
        kit.label(top, text, TEXT, 600, r.centre(), board::lettering(st));
    };
    if let Some(i) = thing.and_then(menu::strip) {
        let (mut volume, mut muted) = (kit.app.desk.volume[i], kit.app.desk.mute[i]);
        let solo = !menu::alone(kit.app, i);
        match e.verb {
            Verb::Mute => muted = !muted,
            Verb::Solo => muted = false,
            Verb::Reset => volume = crate::app::DESK_VOLUME[i],
            _ => {}
        }
        if thing.is_some_and(|t| t.starts_with("desk.mute.")) {
            key(kit, if muted { "Muted" } else { "Mute" }, muted);
            return;
        }
        dial(kit, volume, muted);
        let text = match e.verb {
            Verb::Solo if solo => "Others off".into(),
            Verb::Solo => "All on".into(),
            Verb::Look => "Look".into(),
            _ if muted => "Muted".into(),
            _ => format!("{volume} %"),
        };
        say(kit, &text, c.1 + 33.0);
        return;
    }
    let word = match e.verb {
        Verb::Preset(_) | Verb::Looks => {
            // a key and a dial with that look's own numbers
            let name = if e.verb == Verb::Looks { kit.app.look.clone() } else { e.name.clone() };
            let n = name.clone();
            if let Some(p) = kit.app.preset(&name) {
                let now = std::mem::replace(&mut kit.set, kit.app.store.numbers(&p));
                let k = Rect::new(c.0 - 36.0, c.1 - 22.0, 34.0, 24.0);
                let top = kit.part(&format!("mv.{n}.key"), "key", St::Rest, k, (face, face.z), RAISED);
                kit.label(top, "Aa", TEXT, 500, k.centre(), INK);
                let d = Rect::round((c.0 + 20.0, c.1 - 10.0), 13.0);
                let top = kit.part(&format!("mv.{n}.dial"), "dial", St::Rest, d, (face, face.z), RAISED);
                board::knob_ring(kit, top, d, 13.0);
                kit.line(top, (c.0 + 23.0, c.1 - 13.0), (c.0 + 27.0, c.1 - 17.0), 3.0, ACCENT_TEXT);
                kit.set = now;
            }
            say(kit, &name, c.1 + 25.0);
            return;
        }
        Verb::Night => {
            let at = (c.0, c.1 - 10.0);
            let night = !kit.app.night;
            kit.rect(on, Rect::round(at, 13.0), 13.0, if night { INK } else { FILL });
            if night {
                kit.rect(on, Rect::round((at.0 + 7.0, at.1 - 5.0), 11.0), 11.0, RAISED);
            }
            say(kit, &e.name, c.1 + 25.0);
            return;
        }
        Verb::Press if thing.is_some_and(|t| t.starts_with("desk.key.") || t == "live.key" || t == "live.icon" || t == "live.badge" || t == "live.primary") => {
            let down = thing == Some("live.key") && !kit.app.live.key;
            key(kit, &e.name, down);
            return;
        }
        Verb::Press if thing == Some("live.switch") => {
            let to = !kit.app.live.switch;
            let (w, h) = board::switch_size(&kit.set);
            board::toggle(kit, "mv.switch", to, if to { St::On } else { St::Rest }, Rect::mid((c.0, c.1 - 6.0), w, h), face);
            say(kit, if to { "On" } else { "Off" }, c.1 + 25.0);
            return;
        }
        Verb::Press => return say(kit, &e.name, c.1 + 4.5),
        Verb::Reset => {
            let to = thing.and_then(|t| menu::value_and_start(kit.app, t)).map_or(0, |v| v.1);
            say(kit, "Back to", c.1 - 8.0);
            say(kit, &format!("{to} %"), c.1 + 14.0);
            return;
        }
        Verb::Look if thing.is_none() => ("All the", "looks"),
        Verb::Look => ("Its", "look"),
        Verb::Back => ("Back", ""),
        Verb::Undo => ("Undo", ""),
        Verb::Shape => ("Settings", "mode"),
        Verb::Redo => ("Redo", ""),
        Verb::Search => ("Find", ""),
        Verb::Panel => ("Full", "list"),
        _ => ("", ""),
    };
    match word {
        ("", _) => say(kit, menu::says(e.verb), c.1 + 4.5),
        (a, "") => say(kit, a, c.1 + 4.5),
        (a, b) => {
            say(kit, a, c.1 - 4.0);
            say(kit, b, c.1 + 14.0);
        }
    }
}

/// The room a ray's key takes beside its name, when it is level.
fn cap_of(app: &mut App, e: &Entry) -> f32 {
    match menu::key_of(e.verb) {
        "" => 0.0,
        key => (app.text.line(key, RAY.0, 600, 1e4).width + 12.0).max(RAY.0 + 9.0) + 8.0,
    }
}

/// The room behind a ray's name: the arrow of a submenu, or its key.
fn tail(app: &mut App, e: &Entry) -> f32 {
    if e.sub.is_empty() { cap_of(app, e) } else { ARROW }
}

/// The outer radius of a dial: just past the longest word when it is level, and no further than `LONGEST`
/// from where the words begin.
fn reach(app: &mut App, entries: &[Entry], size: Size) -> f32 {
    let long = entries.iter().map(|e| app.text.line(&e.name, RAY.1, 700, 1e4).width + lead(e) + tail(app, e) + 2.0 * PAD).fold(0.0, f32::max);
    (size.r0 + long.min(LONGEST) + 8.0).round()
}

/// The fan these entries make on a dial of this size.
pub fn fan_of(entries: &[Entry], size: Size) -> Fan {
    Fan::new(entries.iter().map(|e| e.divider), size)
}

/// How far from the centre the words of a disk go with entry `open` of it open: the chosen one level and
/// larger with its arrow, the others as they rest. Its keys are not shown then.
fn words_end(app: &mut App, first: &[Entry], open: usize) -> f32 {
    let most = reach(app, first, FIRST) - FIRST.r0 - 8.0 - 2.0 * PAD;
    let end = first.iter().enumerate().map(|(i, e)| {
        let (size, weight) = if i == open { (RAY.1, 700) } else { (RAY.0, 500) };
        let after = if e.sub.is_empty() { 0.0 } else { ARROW };
        app.text.line(&e.name, size, weight, most - lead(e) - after).width + lead(e) + after + 2.0 * PAD
    }).fold(0.0, f32::max);
    FIRST.r0 + end
}

/// The height of the ring's top: the disk's, and how much higher it lies.
fn ring_top(app: &App) -> f32 {
    4.0 + thickness(app.set()) + app.habit.lift
}

/// The size of the outer ring round the disk of `first`, open at entry `open`: its words begin just inside
/// its inner edge, which reaches over the disk's rim but over none of its words. Both as seen from above.
pub fn ring_size(app: &mut App, first: &[Entry], open: usize) -> Size {
    let low = magnified(app, 4.0 + thickness(app.set()));
    let rim = reach(app, first, FIRST) * low - app.habit.overlap;
    let clear = words_end(app, first, open) * low + RING_MARGIN;
    let inner = rim.max(clear) / magnified(app, ring_top(app));
    Size { r0: inner.ceil() + 8.0, centre: FIRST.centre }
}

/// How far a sun reaches from its centre as seen, however it is turned: left, top, right, bottom. `ring`: the
/// open entry and the entries of the ring round the disk.
fn room(app: &mut App, first: &[Entry], ring: Option<(usize, &[Entry])>) -> [f32; 4] {
    let outer = reach(app, first, FIRST);
    let low = magnified(app, 4.0 + thickness(app.set()));
    let mut room = fan_of(first, FIRST).room(outer).map(|v| v * low);
    if let Some((open, ring)) = ring {
        let size = ring_size(app, first, open);
        let high = magnified(app, ring_top(app));
        let [left, top, right, bottom] = fan_of(ring, size).room(reach(app, ring, size)).map(|v| v * high);
        room = [room[0].min(left), room[1].min(top), room[2].max(right), room[3].max(bottom)];
    }
    room
}
fn in_window(app: &App, [left, top, right, bottom]: [f32; 4]) -> bool {
    right - left <= app.win.0 - 2.0 * EDGE && bottom - top <= app.win.1 - 2.0 * EDGE
}
/// `form`: 0 never a sun, 1 whenever it fits, 2 while it also stays readable.
fn form_takes(fan: &Fan, form: f32) -> bool {
    form > 0.5 && fan.fits() && (form < 1.5 || fan.readable())
}

/// Whether these entries show as a sun.
pub fn suits(app: &mut App, entries: &[Entry], form: f32) -> bool {
    let room = room(app, entries, None);
    form_takes(&fan_of(entries, FIRST), form) && in_window(app, room)
}

/// Whether the submenu `below`, of entry `open` of the sun `first`, can open as a ring round it.
pub fn suits_ring(app: &mut App, first: &[Entry], open: usize, below: &[Entry], form: f32) -> bool {
    let size = ring_size(app, first, open);
    let room = room(app, first, Some((open, below)));
    !app.ui.in_place && form_takes(&fan_of(below, size), form) && in_window(app, room)
}

/// The disk under the words, or the arc of it they need, with a fine line between groups; `colours`: each
/// group tinted. Returns where it is.
fn disk(kit: &mut Kit, layer: &Layer, c: (f32, f32), (inner, outer): (f32, f32), fan: &Fan, turned: f32, colours: bool) -> Sector {
    let (first, step) = (fan.first(turned), fan.step());
    let (from, to) = if fan.wraps() {
        let from = first - step * 0.5;
        (from, from + TAU)
    } else {
        (first - fan::END * step, first + fan.span() + fan::END * step)
    };
    let sector = Sector { c, inner, outer, from, to };
    let edge = kit.set.round("floating", "edge");
    let face = kit.disk(layer.under, sector, layer.base(), layer.thick, edge, RAISED);
    // inside the rounded edge
    let rim = edge.min(layer.thick);
    kit.frame.mesh.of(face.sheet, 0, OUTLINE).ring_line(sector, (rim, rim + 1.0), face.z + 0.02);
    let groups = fan.groups();
    // the angles between groups
    let cuts: Vec<f32> = groups.windows(2).map(|g| first + (fan.at[g[0].1] + fan.at[g[1].0]) * 0.5 * step).collect();
    if colours && tinted(kit, &groups) {
        let inset = rim + 3.0;
        for g in 0..groups.len() {
            let a = if g == 0 { from + inset / sector.inner } else { cuts[g - 1] + 1.5 / sector.inner };
            let b = if g == cuts.len() { to - inset / sector.inner } else { cuts[g] - 1.5 / sector.inner };
            let inlay = Sector { inner: sector.inner + inset, outer: outer - inset, from: a, to: b, c };
            kit.frame.mesh.of(face.sheet, 0, SECTION + g as u32 % 3).ring_face(inlay, 0.0, face.z + 0.03);
        }
    }
    for &a in &cuts {
        let (sin, cos) = a.sin_cos();
        let at = |r: f32| (c.0 + r * cos, c.1 + r * sin);
        kit.line(face.on(), at(sector.inner + rim + 3.0), at(outer - rim - 3.0), 1.25, OUTLINE);
    }
    sector
}

/// One fan of a sun: every entry a ray round a centre, its word along it from the inside out, close above and
/// below one another, the chosen one level at the right; under them the disk, or the arc of it they need. The
/// whole turns as one piece.
struct Dial<'a> {
    layer: &'a Layer,
    c: (f32, f32),
    size: Size,
    entries: &'a [Entry],
    turned: f32,
    chosen: usize,
    /// The first disk with the outer ring open: quieter, its chosen entry marked as the open one, and a click
    /// on it goes back.
    behind: bool,
    /// The outer ring.
    ring: bool,
    /// On the first disk with the ring open: how far out the open entry's shape reaches, to the ring.
    rim: f32,
    /// How far in from its place it still is, as it opens.
    slide: f32,
}

/// Draws a fan's disk and words, and says where they are.
fn dial(kit: &mut Kit, d: &Dial, spots: &mut Vec<Spot>) {
    let &Dial { layer, c, size, entries, turned, chosen, behind, ring, rim, slide } = d;
    let fan = fan_of(entries, size);
    let step = fan.step();
    let upright = kit.app.habit.upright > 0.5;
    let on_disk = kit.app.habit.disk > 0.5;
    let r = size.r0 - slide;
    let outer = reach(kit.app, entries, size) - slide;
    // the ring's inner edge slides with its words, a disk's stays
    let inner = if ring { r - 8.0 } else { size.r0 - 8.0 };

    // lay out every ray before any is drawn: the chosen one lies on top
    struct Ray {
        i: usize,
        angle: f32,
        level: f32,
        size: f32,
        /// The room for its name.
        room: f32,
        r: Rect,
    }
    let mut rays: Vec<Ray> = Vec::new();
    for (i, e) in entries.iter().enumerate() {
        let angle = fan.angle(i, turned);
        let level = (1.0 - angle.abs() / step).clamp(0.0, 1.0);
        let text_size = RAY.0 + (RAY.1 - RAY.0) * level;
        let after = if !e.sub.is_empty() { ARROW } else if i == chosen && !behind { cap_of(kit.app, e) * level } else { 0.0 };
        let room = outer - r - 8.0 - lead(e) - after - 2.0 * PAD;
        let text = kit.app.text.line(&e.name, text_size, if level > 0.5 { 700 } else { 500 }, room).width;
        let h = BOX.0 + (BOX.1 - BOX.0) * level;
        // the open entry's shape reaches out to the ring
        let w = PAD + lead(e) + text + after + PAD;
        let w = if behind && i == chosen { w.max(rim.min(outer - 5.0) - r) } else { w };
        rays.push(Ray { i, angle, level, size: text_size, room, r: Rect::new(c.0 + r, c.1 - h * 0.5, w, h) });
    }
    rays.sort_by(|a, b| a.level.total_cmp(&b.level));

    // the menu under the words, to the pointer
    let z = layer.top;
    let under = on_disk.then(|| disk(kit, layer, c, (inner, outer), &fan, turned, !behind));
    if let Some(sector) = under {
        let what = if behind { What::First } else { What::Disk };
        // where the ring does not reach the disk inside, the gap is its too, so that a click there closes nothing
        let sector = Sector { inner: if ring { inner.min(rim) } else { inner }, ..sector };
        spots.push(Spot { what, mid: c, half: (outer, outer), turn: 0.0, sector: Some(sector), z });
    }
    let mine = spots.len();
    let turn_about = |u: f32, v: f32, a: f32| (c.0 + (u - c.0) * a.cos() - (v - c.1) * a.sin(), c.1 + (u - c.0) * a.sin() + (v - c.1) * a.cos());
    for ray in &rays {
        let mid = turn_about(ray.r.x + ray.r.w * 0.5, c.1, ray.angle);
        let what = if behind { What::First } else { What::Entry(ray.i) };
        spots.push(Spot { what, mid, half: (ray.r.w * 0.5, ray.r.h * 0.5), turn: ray.angle, sector: None, z });
    }
    // what is under it is not read: circles along each ray, and the disk
    let seen: Vec<((f32, f32), f32)> = spots[mine..].iter().flat_map(|s| {
        let along = (s.half.0 / s.half.1).ceil() as i32;
        let (sin, cos) = s.turn.sin_cos();
        (-along..=along).map(move |k| {
            let t = k as f32 / along as f32 * (s.half.0 - s.half.1);
            ((s.mid.0 + cos * t, s.mid.1 + sin * t), s.half.1 + 2.0)
        })
    }).collect();
    let (camera, win) = (kit.app.camera, kit.app.win);
    cover(kit, |q| {
        let q = seen_from(&camera, win, q, z);
        seen.iter().any(|&(m, r)| (q.0 - m.0).hypot(q.1 - m.1) < r) || under.is_some_and(|s| s.has(q))
    });

    let flat = On { sheet: layer.under.sheet, z: z + 0.05, obj: 0 };
    // without a disk a divider is a short line between the rays of two groups
    if !on_disk {
        for g in fan.groups().windows(2) {
            let a = fan.first(turned) + (fan.at[g[0].1] + fan.at[g[1].0]) * 0.5 * step;
            let (sin, cos) = a.sin_cos();
            let at = |u: f32| (c.0 + u * cos, c.1 + u * sin);
            kit.line(flat, at(r - 2.0), at(r + 64.0), 5.0, RAISED);
            kit.line(flat, at(r), at(r + 62.0), 1.5, OUTLINE);
        }
    }
    let cap_height = kit.app.text.metrics().cap;
    for (ray, spot) in rays.iter().zip(mine..) {
        let e = &entries[ray.i];
        let id = spots[spot].id();
        let strong = ray.level > 0.5;
        let h = ray.r.h;
        let pointed = !behind && kit.app.hover.as_deref() == Some(id.as_str());
        // on the disk only the chosen and the pointed one have a shape of their own
        if !on_disk || pointed || ray.i == chosen {
            kit.turned(ray.angle, c, |kit| {
                kit.rect(flat, ray.r, h * 0.5, RAISED);
                if pointed || behind && ray.i == chosen {
                    kit.rect(flat, ray.r, h * 0.5, TINT);
                }
                let (width, colour) = if ray.i == chosen { (2.0, ACCENT_TEXT) } else { (1.0, OUTLINE) };
                kit.ring(flat, ray.r, h * 0.5, width, colour);
            });
        }
        let colour = match (e.on, strong) {
            (false, _) => DISABLED,
            (true, true) => ACCENT_TEXT,
            _ if behind => MUTE,
            _ => INK,
        };
        // on the left half the words may be turned to read upright: they then begin at the far end
        let flip = upright && ray.angle.cos() < -1e-3;
        let (angle, from) = if flip { (ray.angle + PI, c.0 - (ray.r.x + ray.r.w - c.0) + PAD) } else { (ray.angle, ray.r.x + PAD) };
        kit.turned(angle, c, |kit| {
            let baseline = (c.1 + cap_height * ray.size * 0.5).round();
            mark(kit, flat, e, (from + 5.0, c.1));
            let weight = if strong { 700 } else { 500 };
            let rect = kit.fit(flat, &e.name, (ray.size, weight), ray.room, (from + lead(e), baseline), colour);
            if !e.sub.is_empty() {
                let x = if behind && ray.i == chosen && !flip { ray.r.x + ray.r.w - PAD } else { rect[2] + ARROW - 4.0 };
                arrow(kit, flat, (x, c.1), colour);
            }
            let key = menu::key_of(e.verb);
            if !behind && ray.i == chosen && strong && !key.is_empty() && e.sub.is_empty() {
                key_cap(kit, flat, key, (ray.r.x + ray.r.w - 5.0, c.1), RAY.0, if e.on { INK } else { DISABLED });
            }
        });
        if !behind {
            kit.hot((layer.under.sheet, z), &id, Rect::mid(spots[spot].mid, 8.0, 8.0), false);
        }
    }
    // for pictures and checks: where the open entry's word and arrow end, which the ring must leave in sight
    if behind && let Some(r) = rays.iter().find(|r| r.i == chosen) {
        let e = &entries[r.i];
        let width = kit.app.text.line(&e.name, r.size, 700, r.room).width;
        let end = r.r.x + PAD + lead(e) + width + ARROW - 4.0;
        kit.hot((layer.under.sheet, z), "m.o", Rect::mid(turn_about(end, c.1, r.angle), 2.0, 2.0), false);
    }
    // for pictures and checks: a place on the first disk that is not its open entry
    if behind && let Some(s) = rays.iter().zip(mine..).filter(|r| r.0.i != chosen).min_by_key(|r| r.0.i).map(|r| &spots[r.1]) {
        kit.hot((layer.under.sheet, z), "m.b", Rect::mid(s.mid, 8.0, 8.0), false);
    }
}

/// The sun: the menu's disk, its centre showing what the chosen entry would do and taking it. With a submenu
/// open, its entries lie on a ring round the disk, which the wheel and the centre then act on.
fn sun(kit: &mut Kit, canvas: Face, entries: &[Entry], p: f32) -> Vec<Spot> {
    let Some(m) = kit.app.ui.menu.as_ref() else { return Vec::new() };
    let (thing, at, turn, chosen, sub, ring, before) = (m.thing.clone(), m.at, m.turn, m.chosen(entries.len()), m.sub, m.ring, m.before);
    let top = menu::entries(kit.app, thing.as_deref());
    let (first, around): (&[Entry], Option<&[Entry]>) = if ring { (&top, Some(entries)) } else { (entries, None) };
    let layer = layer(kit, canvas);
    let seconds = kit.set.seconds("change");
    // the centre where it was asked for, moved as far as keeps it all in the window; it slides there when a
    // ring needs the room
    let [left, top_of, right, bottom] = room(kit.app, first, sub.zip(around));
    let (ww, wh) = kit.app.win;
    let x = at.0.min(ww - EDGE - right).max(EDGE - left);
    let y = at.1.min(wh - EDGE - bottom).max(EDGE - top_of);
    let x = kit.app.anim.glide("menu.x", x, x, seconds, &kit.set);
    let y = kit.app.anim.glide("menu.y", y, y, seconds, &kit.set);
    let near = plane(kit.app, (x, y), layer.top);
    let c = (near.0.round(), near.1.round());
    let open = sub.filter(|_| ring);
    // the disk turns to the open entry and then stands still
    let turned = match open {
        Some(i) => kit.app.anim.glide("menu.first", before as f32, i as f32, seconds, &kit.set),
        None => kit.app.anim.glide("menu.turn", turn as f32, turn as f32, seconds, &kit.set),
    };
    // the ring rises and slides out over the rim as it opens
    let q = open.map(|_| {
        let q = kit.app.anim.glide("menu.ring", 0.0, 1.0, seconds, &kit.set);
        kit.app.ui.progress.unwrap_or(q)
    });
    let size = open.map(|i| ring_size(kit.app, first, i));
    let mut spots = Vec::new();
    let marked = open.unwrap_or(chosen);
    // where the ring's inner edge is, on the disk's own surface
    let edge = size.map_or(0.0, |s| (s.r0 - 8.0) * magnified(kit.app, ring_top(kit.app)) / magnified(kit.app, layer.top));
    dial(kit, &Dial { layer: &layer, c, size: FIRST, entries: first, turned, chosen: marked, behind: ring, ring: false, rim: edge - 4.0, slide: 12.0 * (1.0 - p) }, &mut spots);
    if let (Some(q), Some(size)) = (q, size) {
        // a taller slab from the same foot, over the disk's rim: it throws its shadow on the disk and the page
        let rise = 1.0 + (kit.app.habit.lift - 1.0) * q;
        let higher = Layer { under: layer.under, thick: layer.thick + rise, top: layer.top + rise };
        // its centre is seen where the disk's is
        let near = plane(kit.app, (x, y), higher.top);
        let rim = reach(kit.app, first, FIRST) * magnified(kit.app, layer.top) / magnified(kit.app, higher.top);
        let turned = kit.app.anim.glide("menu.turn", turn as f32, turn as f32, seconds, &kit.set);
        dial(kit, &Dial { layer: &higher, c: (near.0.round(), near.1.round()), size, entries, turned, chosen, behind: false, ring: true, rim, slide: RING_SLIDE * (1.0 - q) }, &mut spots);
    }

    let rc = FIRST.centre;
    cover(kit, |q| (q.0 - c.0).hypot(q.1 - c.1) < rc);
    let disc = Rect::round(c, rc);
    let face = slab(kit, &layer, disc, rc);
    kit.ring(face.on(), disc, rc, 1.5, OUTLINE);
    // in a submenu that took the menu's place its name is over what the centre shows
    if let Some(i) = sub.filter(|_| !ring) {
        kit.label(face.on(), &top[i].name, 11.0, 600, (c.0, c.1 - 37.0), MUTE);
    }
    preview(kit, face, c, thing.as_deref(), &entries[chosen]);
    kit.hot((face.sheet, face.z), "m.c", Rect::mid(c, 8.0, 8.0), false);
    spots.push(Spot { what: What::Centre, mid: c, half: (rc, rc), turn: 0.0, sector: None, z: face.z });
    spots
}

/// The open menu, over the page.
pub fn draw(kit: &mut Kit, canvas: Face) {
    let Some(m) = kit.app.ui.menu.as_ref() else { return };
    if kit.app.view != View::Settings {
        return;
    }
    let (thing, is_sun) = (m.thing.clone(), m.sun);
    let entries = menu::level(kit.app);
    tie(kit, thing.as_deref());
    let seconds = kit.set.seconds("change");
    let mut p = kit.app.anim.glide("menu.out", 0.0, 1.0, seconds, &kit.set);
    if let Some(forced) = kit.app.ui.progress {
        p = forced;
    }
    let spots = if is_sun { sun(kit, canvas, &entries, p) } else { list(kit, canvas, &entries, p) };
    if let Some(m) = kit.app.ui.menu.as_mut() {
        m.spots = spots;
    }
}
