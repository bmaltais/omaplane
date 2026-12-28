//! How a menu is drawn and pointed at: the plain list. What is in it is `menu.rs`. A form lays the entries
//! out, says where each was put (for the pointer) and draws them on a level surface over everything.
use crate::app::{App, View};
use crate::menu::{self, Entry, Spot};
use crate::page::*;
use crate::scene::{Rect, Surface};
use crate::sets::Over;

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
    let spots = list(kit, canvas, &entries, p);
    if let Some(m) = kit.app.ui.menu.as_mut() {
        m.spots = spots;
    }
}
