//! The mixing desk of the leaning-surface prototype: a level panel with keys and, joined to its far edge, a
//! panel that leans, with meters and dials. Its sizes come from the set.
use crate::anim::St;
use crate::app::{App, View};
use crate::board;
use crate::page::*;
use crate::scene::{Rect, Surface};
use crate::sets::Material;

const STRIPS: usize = 4;
const NAMES: [&str; STRIPS] = ["Browser", "Music", "Speakers", "Microphone"];
const STRIP_W: f32 = 145.0;
const SIDE: f32 = 10.0;
/// The console: width, length of the leaning panel along its slope, depth of the level panel.
pub const WIDTH: f32 = SIDE * 2.0 + STRIP_W * STRIPS as f32;
pub const BACK: f32 = 352.0;
const FRONT: f32 = 124.0;
const DIAL_R: f32 = 28.0;

fn strip_mid(i: usize) -> f32 {
    (SIDE + STRIP_W * i as f32 + STRIP_W * 0.5).floor()
}

/// The hinge's left end in the world, and the leaning panel.
fn place(app: &App) -> ((f32, f32), Surface) {
    // in the settings view it stands left, clear of the panel and of the trays beside it
    let x = if app.view == View::Settings { if app.ui.panel_away { 250.0 } else { 120.0 } } else { ((app.win.0 - WIDTH) * 0.5).floor() };
    let y = (app.win.1 * 0.5).floor() + 110.0;
    let angle = app.desk.angle.to_radians();
    let (s, c) = angle.sin_cos();
    ((x, y), Surface { origin: [x, y - BACK * c, BACK * s], angle })
}

/// The panel and its world's sheet-0 footprint, its sides, and the leaning panel's sheet.
fn console(kit: &mut Kit, canvas: Face) -> (Face, (f32, f32), usize) {
    let ((x, y), back) = place(kit.app);
    let angle = back.angle;
    let body = 10;
    let at = kit.frame.sheets.len();
    kit.frame.sheets.push(Sheet { surface: back, elems: Vec::new(), body, wedge: angle > 0.0, leaning: angle > 0.0 });
    let hp = -canvas.z;
    let b = kit.set.round("panel", "edge").min(hp).clamp(0.01, 8.0);
    let (w, f, l) = (WIDTH, FRONT, BACK);
    let up = [0.0, 0.0, 1.0];
    let (left, right, towards, away) = ([-1.0, 0.0, 0.0], [1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, -1.0, 0.0]);
    let on = move |u: f32, v: f32, z: f32| [x + u, y + v, z];
    let m = kit.frame.mesh.of(0, body, RAISED).cut();
    m.quad([on(b, 0.0, 0.0), on(w - b, 0.0, 0.0), on(w - b, f - b, 0.0), on(b, f - b, 0.0)], up, up);
    let m = kit.frame.mesh.of(0, body, RAISED);
    m.quad([on(b, 0.0, 0.0), on(b, f - b, 0.0), on(0.0, f, -b), on(0.0, 0.0, -b)], up, left);
    m.quad([on(w - b, f - b, 0.0), on(w - b, 0.0, 0.0), on(w, 0.0, -b), on(w, f, -b)], up, right);
    m.quad([on(b, f - b, 0.0), on(w - b, f - b, 0.0), on(w, f, -b), on(0.0, f, -b)], up, towards);
    let m = kit.frame.mesh.of(at, body, RAISED).cut();
    m.quad([[b, b, 0.0], [w - b, b, 0.0], [w - b, l, 0.0], [b, l, 0.0]], up, up);
    let m = kit.frame.mesh.of(at, body, RAISED);
    m.quad([[b, b, 0.0], [b, l, 0.0], [0.0, l, -b], [0.0, 0.0, -b]], up, left);
    m.quad([[w - b, l, 0.0], [w - b, b, 0.0], [w, 0.0, -b], [w, l, -b]], up, right);
    m.quad([[w - b, b, 0.0], [b, b, 0.0], [0.0, 0.0, -b], [w, 0.0, -b]], up, away);
    // the sides of the whole console, down to the canvas
    let down = |p: [f32; 3]| [p[0], p[1], canvas.z];
    let front = |u: f32, v: f32| [x + u, y + v, -b];
    let m = kit.frame.mesh.of(0, body, RAISED);
    for (u, n) in [(0.0, left), (w, right)] {
        let (p, q) = (back.world([u, 0.0, -b]), back.world([u, l, -b]));
        m.quad([p, q, down(q), down(p)], n, n);
        let (p, q) = (front(u, 0.0), front(u, f));
        m.quad([p, q, down(q), down(p)], n, n);
    }
    let (p, q) = (back.world([0.0, 0.0, -b]), back.world([w, 0.0, -b]));
    m.quad([p, q, down(q), down(p)], away, away);
    let (p, q) = (front(0.0, f), front(w, f));
    m.quad([p, q, down(q), down(p)], towards, towards);

    let (sin, cos) = angle.sin_cos();
    kit.elem((0, 4, body), (Rect::new(x, y - l * cos, w, l * cos + f), 0.0), (canvas.z, 0.0), None, 0.0);
    // the crease where the two panels meet, darkened on both
    kit.elem((0, 5, body), (Rect::new(x, y, w, 0.0), 0.0), (0.0, 0.0), None, 0.0);
    kit.elem((at, 5, body), (Rect::new(0.0, l, w, 0.0), 0.0), (0.0, 0.0), None, 0.0);
    // the crease's strength goes where a solid's hole would
    for s in [0, at] {
        if let Some(e) = kit.frame.sheets[s].elems.iter_mut().rfind(|e| e.id[0] == 5) {
            e.rz[3] = 0.5 * sin;
        }
    }
    let level = Face { sheet: 0, level: 0.0, z: 0.0, token: RAISED };
    (level, (x, y), at)
}

/// The console's two faces, for a ring round the whole desk: sheet, surface, rectangle. The leaning one is
/// the first sheet after the level one.
pub fn faces(app: &App) -> [(usize, Surface, Rect); 2] {
    let ((x, y), back) = place(app);
    [(0, Surface::LEVEL, Rect::new(x, y, WIDTH, FRONT)), (1, back, Rect::new(0.0, 0.0, WIDTH, BACK))]
}

/// A piece of the tray's floor with nothing on it, between the first two dials: its sheet, rectangle and
/// depth. For the shimmer figure.
pub fn bare_floor(app: &App) -> (Surface, Rect, f32) {
    let (_, back) = place(app);
    let (left, right) = (strip_mid(0) + DIAL_R + 20.0, strip_mid(1) - DIAL_R - 20.0);
    (back, Rect::new(left, 75.0, right - left, 70.0), app.set().h("tray", "floor"))
}

pub fn draw(kit: &mut Kit, canvas: Face) {
    let (front, (x, y), back) = console(kit, canvas);
    let lean = Face { sheet: back, level: 0.0, z: 0.0, token: RAISED };
    let radius = kit.set.corner("key", "radius");
    // a key of the level panel; on is sunk, with accent lettering
    let key = |kit: &mut Kit, id: &str, r: Rect, on: bool| {
        let st = kit.app.state(id, on);
        let top = kit.part(id, "key", st, r, (front, front.z), RAISED);
        board::tint(kit, top, r.grow(-2.0), (radius - 2.0).max(0.0), st);
        kit.hot((top.sheet, top.z), id, r, false);
        if kit.app.focus == id {
            let clear = board::reach(kit, "key");
            board::focus_ring(kit, front, r, radius, clear);
        }
        (top, if on { ACCENT_TEXT } else { board::lettering(st) })
    };
    for i in 0..STRIPS {
        let r = Rect::new(x + strip_mid(i) - 36.0, y + 14.0, 72.0, 28.0);
        let on = kit.app.desk.mute[i];
        let (top, colour) = key(kit, &format!("desk.mute.{i}"), r, on);
        kit.label(top, if on { "Muted" } else { "Mute" }, TEXT, if on { 700 } else { 500 }, r.centre(), colour);
    }
    for k in 0..3 {
        let r = Rect::new(x + 20.0 + 48.0 * k as f32, y + 56.0, 40.0, 28.0);
        let playing = kit.app.desk.playing;
        let (top, colour) = key(kit, &format!("desk.key.{k}"), r, k == 1 && playing);
        let (x, y) = r.centre();
        match k {
            0 => {
                kit.rect(top, Rect::new(x - 8.0, y - 6.0, 2.0, 12.0), 0.0, colour);
                kit.triangle(top, [(x - 6.0, y), (x + 1.0, y - 6.0), (x + 1.0, y + 6.0)], colour);
                kit.triangle(top, [(x + 1.0, y), (x + 8.0, y - 6.0), (x + 8.0, y + 6.0)], colour);
            }
            1 if playing => {
                kit.rect(top, Rect::new(x - 5.0, y - 6.0, 4.0, 12.0), 1.0, colour);
                kit.rect(top, Rect::new(x + 2.0, y - 6.0, 4.0, 12.0), 1.0, colour);
            }
            1 => kit.triangle(top, [(x - 4.0, y - 7.0), (x + 7.0, y), (x - 4.0, y + 7.0)], colour),
            _ => {
                kit.triangle(top, [(x - 8.0, y - 6.0), (x - 1.0, y), (x - 8.0, y + 6.0)], colour);
                kit.triangle(top, [(x - 1.0, y - 6.0), (x + 6.0, y), (x - 1.0, y + 6.0)], colour);
                kit.rect(top, Rect::new(x + 6.0, y - 6.0, 2.0, 12.0), 0.0, colour);
            }
        }
    }
    // the dials stand in one shallow tray, the place a lining goes
    let tray = Rect::new(SIDE + 6.0, 50.0, WIDTH - 2.0 * SIDE - 12.0, 119.0);
    let lined = kit.set.v("use", "velvet") > 0.5 && kit.set.material("tray") == Material::Velvet;
    let (floor, lip, round) = (kit.set.h("tray", "floor"), kit.set.round("tray", "lip"), kit.set.corner("tray", "radius"));
    let foot = kit.set.round("tray", "foot");
    let bed = kit.dent(lean, (tray, round), floor, (lip, foot), true, if lined { VELVET } else { WELL });
    kit.hot((bed.sheet, bed.z), "lining", tray, false);
    let ink = if lined { VELVET_INK } else { INK };

    for i in 0..STRIPS {
        let (volume, muted, level) = (kit.app.desk.volume[i], kit.app.desk.mute[i], kit.app.level(i));
        let mid = strip_mid(i);
        kit.label(lean.on(), NAMES[i], TEXT, 600, (mid, 28.0), INK);
        let id = format!("desk.dial.{i}");
        let st = if muted { St::Disabled } else { kit.app.state(&id, false) };
        let centre = (mid, 99.0);
        let d = board::dial(kit, &id, st, bed, centre, DIAL_R, volume);
        // a muted dial is dim but its value stays readable
        kit.value(bed.on(), &format!("{volume} %"), (mid, 150.0), ink);
        if kit.app.focus == id {
            // just outside the value arc; the text accent is too dark on velvet
            let (width, gap) = (kit.set.v("ink", "ring"), kit.set.v("ink", "ring_gap"));
            let r = d.arc + gap + width;
            kit.ring(bed.on(), Rect::round(centre, r), r, width, if lined { VELVET_INK } else { ACCENT_TEXT });
        }
        let gauge = Rect::new(mid - 29.0, 188.0, 58.0, 146.0);
        let round = kit.set.corner("shape", "readout");
        kit.gauge(lean, (gauge, round), true, |kit, inside| {
            let bar = Rect::new(mid - 16.0, gauge.y + 11.0, 12.0, gauge.h - 22.0);
            board::scale(kit, inside, gauge.x - 4.0, bar, level, FILL);
            for (share, figure) in [(1.0, "100"), (0.5, "50"), (0.0, "0")] {
                // in ink: a gauge floor is deep enough to take the caption colour below 4.5
                kit.label(inside.on(), figure, TEXT, 500, (mid + 12.0, bar.y + bar.h * (1.0 - share)), INK);
            }
        });
        kit.hot((lean.sheet, lean.z), &format!("gauge.{i}"), gauge, false);
    }
}
