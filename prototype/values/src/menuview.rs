//! How a menu is drawn and pointed at: the plain list, or the sun. What is in it is `menu.rs`. A form lays the
//! entries out, says where each was put (for the pointer) and draws them on a level surface over everything.
use crate::anim::St;
use crate::app::{App, View};
use crate::board;
use crate::fan::{self, Fan, R0};
use crate::menu::{self, Entry, Spot, Verb};
use crate::page::*;
use crate::scene::{Rect, Surface};
use crate::sets::Over;
use std::f32::consts::PI;

const ROW: f32 = 28.0;
const HEAD: f32 = 34.0;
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
    let (o, d) = app.camera.ray(at, app.win.0, app.win.1);
    let t = (z - o[2]) / d[2];
    (o[0] + d[0] * t, o[1] + d[1] * t)
}

/// What of the menu is under the pointer.
pub fn under(app: &App, at: (f32, f32)) -> Option<Hot> {
    let m = app.ui.menu.as_ref()?;
    let p = plane(app, at, m.z);
    // the last drawn lies on top
    let spot = m.spots.iter().rev().find(|s| s.has(p))?;
    Some(Hot { id: spot.id(), sheet: 0, surface: Surface::LEVEL, rect: Rect::mid(spot.mid, 2.0 * spot.half.0, 2.0 * spot.half.1), z: m.z, round: false })
}

/// A new level surface over everything, for the menu.
fn layer(kit: &mut Kit, canvas: Face) -> Layer {
    let sheet = kit.frame.sheets.len();
    kit.frame.sheets.push(Sheet { surface: Surface::LEVEL, elems: Vec::new(), body: 0, wedge: None, leaning: false, over: true });
    let thick = kit.set.h("floating", "thickness").max(4.0);
    let under = Face { sheet, level: canvas.z, z: canvas.z, token: CANVAS };
    Layer { under, thick, top: 4.0 + thick }
}

/// A slab of the menu; its top is at the layer's height.
fn slab(kit: &mut Kit, layer: &Layer, r: Rect, radius: f32) -> Face {
    let edge = kit.set.round("floating", "edge");
    let face = kit.slab(layer.under, (r, radius), 4.0 - layer.under.z, layer.thick, edge, RAISED);
    if kit.set.over(Over::Depth) < 50.0 {
        let width = kit.set.v("ink", "outline");
        kit.ring(face.on(), r, radius, width, OUTLINE);
    }
    face
}

/// Rings the thing the menu belongs to, on its own surface.
fn tie(kit: &mut Kit, thing: Option<&str>) {
    let Some(hot) = thing.and_then(|id| kit.frame.hots.iter().find(|h| h.id == id)).cloned() else { return };
    let r = hot.rect.grow(4.0);
    let radius = if hot.round { r.half_least() } else { 10.0 };
    let width = kit.set.v("ink", "ring").max(2.5);
    kit.ring(On { sheet: hot.sheet, z: hot.z + 0.8, obj: 0 }, r, radius, width, ACCENT_TEXT);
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

/// The marks before a name: the one in use, or a loss that cannot be undone.
fn mark(kit: &mut Kit, on: On, e: &Entry, (x, y): (f32, f32)) {
    if e.mark {
        kit.line(on, (x - 4.0, y), (x - 1.0, y + 3.5), 2.0, ACCENT_TEXT);
        kit.line(on, (x - 1.0, y + 3.5), (x + 5.0, y - 4.0), 2.0, ACCENT_TEXT);
    } else if e.danger {
        let colour = if e.on { INK } else { DISABLED };
        for (a, b) in [((x, y - 6.0), (x - 6.0, y + 5.0)), ((x - 6.0, y + 5.0), (x + 6.0, y + 5.0)), ((x + 6.0, y + 5.0), (x, y - 6.0))] {
            kit.line(on, a, b, 1.5, colour);
        }
        kit.line(on, (x, y - 2.0), (x, y + 1.0), 1.5, colour);
        kit.rect(on, Rect::new(x - 0.75, y + 2.5, 1.5, 1.5), 0.5, colour);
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

/// The plain list, beside the thing and as near the pointer as that allows.
fn list(kit: &mut Kit, canvas: Face, entries: &[Entry], p: f32) -> Vec<Spot> {
    let Some(m) = kit.app.ui.menu.as_ref() else { return Vec::new() };
    let (thing, at, seat, chosen) = (m.thing.clone(), m.at, m.seat, m.chosen(entries.len()));
    let layer = layer(kit, canvas);
    let title = menu::title(thing.as_deref());
    let names = entries.iter().map(|e| {
        let key = menu::key_of(e.verb);
        kit.width(&e.name, TEXT, 700) + kit.width(key, TEXT, 600).max(10.0)
    }).fold(0.0, f32::max);
    let w = (names + 74.0).max(kit.width(&title, TEXT, 700) + 40.0).max(190.0).ceil();
    let h = HEAD + ROW * entries.len() as f32 + 8.0;
    let (ww, wh) = kit.app.win;
    // beside the thing, so that it stays in sight; else just beside the pointer
    let (left, right) = seat.map_or((at.0 - 12.0, at.0 + 12.0), |s| (s.x - 10.0, s.x + s.w + 10.0));
    let x = if right + w <= ww - EDGE { right } else { left - w };
    // the first entry level with the pointer; near the bottom it opens upwards
    let down = at.1 - HEAD - ROW * 0.5;
    let y = if down + h <= wh - EDGE { down } else { at.1 + ROW * 0.5 + 8.0 - h };
    let (x, y) = (x.clamp(EDGE, ww - w - EDGE), y.clamp(EDGE, (wh - h - EDGE).max(EDGE)));
    let near = plane(kit.app, (x, y), layer.top);
    let r = Rect::new((near.0 - 8.0 * (1.0 - p)).round(), near.1.round(), w, h);
    cover(kit, |q| Rect::new(x, y, w, h).grow(2.0).has(q));
    let radius = kit.set.corner("floating", "radius").min(14.0);
    let face = slab(kit, &layer, r, radius);
    kit.fit(face.on(), &title, (TEXT, 700), w - 24.0, (r.x + 14.0, r.y + 22.0), MUTE);
    kit.rect(face.on(), Rect::new(r.x + 10.0, r.y + HEAD - 4.0, w - 20.0, 1.0), 0.0, LINE);
    let mut spots = Vec::new();
    for (i, e) in entries.iter().enumerate() {
        let row = Rect::new(r.x + 6.0, r.y + HEAD + ROW * i as f32, w - 12.0, ROW);
        let cy = row.centre().1;
        let id = format!("m.{i}");
        let here = i == chosen;
        if here {
            kit.rect(face.on(), row, 7.0, TINT);
            kit.rect(face.on(), Rect::new(row.x + 1.0, cy - 8.0, 3.0, 16.0), 1.5, ACCENT_TEXT);
        }
        let colour = match (e.on, here) {
            (false, _) => DISABLED,
            (true, true) => ACCENT_TEXT,
            _ => INK,
        };
        mark(kit, face.on(), e, (row.x + 14.0, cy));
        kit.fit(face.on(), &e.name, (TEXT, if here { 700 } else { 500 }), w, (row.x + 26.0, cy + 4.5), colour);
        let key = menu::key_of(e.verb);
        if !key.is_empty() {
            key_cap(kit, face.on(), key, (row.x + row.w - 6.0, cy), TEXT, if e.on { INK } else { DISABLED });
        }
        spots.push(Spot { at: Some(i), mid: row.centre(), half: (row.w * 0.5, ROW * 0.5), turn: 0.0 });
        kit.hot((face.sheet, face.z), &id, Rect::mid(row.centre(), row.w, ROW), false);
    }
    if let Some(m) = kit.app.ui.menu.as_mut() {
        m.z = face.z;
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

fn lead(e: &Entry) -> f32 {
    if e.mark || e.danger { MARK } else { 0.0 }
}

/// What the chosen entry would do, shown at the centre on the thing itself.
fn preview(kit: &mut Kit, face: Face, c: (f32, f32), thing: Option<&str>, e: &Entry) {
    let on = face.on();
    let say = |kit: &mut Kit, text: &str, y: f32| {
        let w = kit.width(text, TEXT, 600).min(88.0);
        kit.fit(face.on(), text, (TEXT, 600), 88.0, (c.0 - w * 0.5, y), INK);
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
        Verb::Preset(n) => {
            // a key and a dial with that look's own numbers
            let name = e.name.clone();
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
        Verb::Undo => ("Undo", ""),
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

/// How long each ray is from where the words begin, when level.
fn lengths(app: &mut App, entries: &[Entry]) -> Vec<f32> {
    entries.iter().map(|e| app.text.line(&e.name, RAY.1, 700, 1e4).width + lead(e) + cap_of(app, e) + 2.0 * PAD).collect()
}

/// The fan these entries make.
pub fn fan_of(entries: &[Entry]) -> Fan {
    Fan::new(entries.iter().map(|_| false))
}

/// Every entry a ray round a centre, its word along it from the inside out, close above and below one
/// another; the chosen one level at the right. The whole turns as one piece. The centre shows what the chosen
/// one would do, and takes it.
fn sun(kit: &mut Kit, canvas: Face, entries: &[Entry], p: f32) -> Vec<Spot> {
    let Some(m) = kit.app.ui.menu.as_ref() else { return Vec::new() };
    let (thing, at, turn, chosen) = (m.thing.clone(), m.at, m.turn, m.chosen(entries.len()));
    let fan = fan_of(entries);
    let upright = kit.set.v("menu", "upright") > 0.5;
    let layer = layer(kit, canvas);
    let seconds = kit.set.seconds("change");
    let turned = kit.app.anim.glide("menu.turn", turn as f32, turn as f32, seconds, &kit.set);
    // the centre where it was asked for, moved as far as keeps the fan in the window however it is turned
    let long = lengths(kit.app, entries);
    let [left, top, right, bottom] = fan.room(&long);
    let (ww, wh) = kit.app.win;
    let x = at.0.min(ww - EDGE - right).max(EDGE - left);
    let y = at.1.min(wh - EDGE - bottom).max(EDGE - top);
    let near = plane(kit.app, (x, y), layer.top);
    let c = (near.0.round(), near.1.round());
    let r = R0 - 12.0 * (1.0 - p);

    // lay out every ray before any is drawn: the chosen one lies on top
    struct Ray {
        i: usize,
        angle: f32,
        level: f32,
        size: f32,
        r: Rect,
    }
    let mut rays: Vec<Ray> = Vec::new();
    for (i, e) in entries.iter().enumerate() {
        let angle = fan.angle(i, turned);
        let level = (1.0 - angle.abs() / fan::step()).clamp(0.0, 1.0);
        let size = RAY.0 + (RAY.1 - RAY.0) * level;
        let text = kit.width(&e.name, size, if level > 0.5 { 700 } else { 500 });
        let cap = if i == chosen { cap_of(kit.app, e) * level } else { 0.0 };
        let h = BOX.0 + (BOX.1 - BOX.0) * level;
        rays.push(Ray { i, angle, level, size, r: Rect::new(c.0 + r, c.1 - h * 0.5, PAD + lead(e) + text + cap + PAD, h) });
    }
    rays.sort_by(|a, b| a.level.total_cmp(&b.level));

    let centre = |u: f32, v: f32, a: f32| (c.0 + (u - c.0) * a.cos() - (v - c.1) * a.sin(), c.1 + (u - c.0) * a.sin() + (v - c.1) * a.cos());
    let mut spots = Vec::new();
    for ray in &rays {
        let mid = centre(ray.r.x + ray.r.w * 0.5, c.1, ray.angle);
        spots.push(Spot { at: Some(ray.i), mid, half: (ray.r.w * 0.5, ray.r.h * 0.5), turn: ray.angle });
    }
    let rc = fan::CENTRE;
    spots.push(Spot { at: None, mid: c, half: (rc, rc), turn: 0.0 });
    let seen: Vec<((f32, f32), f32)> = spots.iter().flat_map(|s| {
        // circles along each ray, as a cover for the measure
        let along = if s.at.is_none() { 0 } else { (s.half.0 / s.half.1).ceil() as i32 };
        let (sin, cos) = s.turn.sin_cos();
        (-along..=along).map(move |k| {
            let t = if along == 0 { 0.0 } else { k as f32 / along as f32 * (s.half.0 - s.half.1) };
            ((s.mid.0 + cos * t, s.mid.1 + sin * t), if s.at.is_none() { s.half.0 } else { s.half.1 + 2.0 })
        })
    }).collect();
    cover(kit, |q| seen.iter().any(|&(m, r)| (q.0 - m.0).hypot(q.1 - m.1) < r));

    let disc = Rect::round(c, rc);
    let face = slab(kit, &layer, disc, rc);
    kit.ring(face.on(), disc, rc, 1.5, OUTLINE);
    let flat = On { sheet: face.sheet, z: face.z + 0.05, obj: 0 };
    let cap_height = kit.app.text.metrics().cap;
    for ray in &rays {
        let e = &entries[ray.i];
        let id = format!("m.{}", ray.i);
        let strong = ray.level > 0.5;
        let h = ray.r.h;
        let pointed = kit.app.hover.as_deref() == Some(id.as_str());
        kit.turned(ray.angle, c, |kit| {
            kit.rect(flat, ray.r, h * 0.5, RAISED);
            if pointed {
                kit.rect(flat, ray.r, h * 0.5, TINT);
            }
            let (width, colour) = if ray.i == chosen { (2.0, ACCENT_TEXT) } else { (1.0, OUTLINE) };
            kit.ring(flat, ray.r, h * 0.5, width, colour);
        });
        let colour = match (e.on, strong) {
            (false, _) => DISABLED,
            (true, true) => ACCENT_TEXT,
            _ => INK,
        };
        // on the left half the words may be turned to read upright: they then begin at the far end
        let flip = upright && ray.angle.cos() < -1e-3;
        let (angle, from) = if flip { (ray.angle + PI, c.0 - (ray.r.x + ray.r.w - c.0) + PAD) } else { (ray.angle, ray.r.x + PAD) };
        kit.turned(angle, c, |kit| {
            let baseline = (c.1 + cap_height * ray.size * 0.5).round();
            mark(kit, flat, e, (from + 5.0, c.1));
            let weight = if strong { 700 } else { 500 };
            let rect = kit.text(flat, &e.name, ray.size, weight, (from + lead(e), baseline), colour);
            let what = match colour {
                INK => "label",
                ACCENT_TEXT => "accent text",
                _ => "",
            };
            if !what.is_empty() {
                kit.probe(flat, rect, what, colour);
            }
            let key = menu::key_of(e.verb);
            if ray.i == chosen && strong && !key.is_empty() {
                key_cap(kit, flat, key, (ray.r.x + ray.r.w - 5.0, c.1), RAY.0, if e.on { INK } else { DISABLED });
            }
        });
        kit.hot((face.sheet, face.z), &id, Rect::mid(spots.iter().find(|s| s.at == Some(ray.i)).map_or(c, |s| s.mid), 8.0, 8.0), false);
    }
    preview(kit, face, c, thing.as_deref(), &entries[chosen]);
    kit.hot((face.sheet, face.z), "m.c", Rect::mid(c, 8.0, 8.0), false);
    if let Some(m) = kit.app.ui.menu.as_mut() {
        m.z = face.z;
    }
    spots
}

/// The open menu, over the page.
pub fn draw(kit: &mut Kit, canvas: Face) {
    let Some(m) = kit.app.ui.menu.as_ref() else { return };
    if kit.app.view != View::Settings {
        return;
    }
    let thing = m.thing.clone();
    let entries = menu::entries(kit.app, thing.as_deref());
    tie(kit, thing.as_deref());
    let seconds = kit.set.seconds("change");
    let mut p = kit.app.anim.glide("menu.out", 0.0, 1.0, seconds, &kit.set);
    if let Some(forced) = kit.app.ui.progress {
        p = forced;
    }
    let spots = if kit.app.sun_menus() { sun(kit, canvas, &entries, p) } else { list(kit, canvas, &entries, p) };
    if let Some(m) = kit.app.ui.menu.as_mut() {
        m.spots = spots;
    }
}
