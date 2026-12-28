//! The mixing desk of the leaning-surface prototype: a level panel with keys and, joined to its far edge, a
//! panel that leans, with meters and dials. Its sizes come from the set.
use crate::anim::St;
use crate::app::{App, View};
use crate::board;
use crate::page::*;
use crate::scene::{Rect, Surface};
use crate::sets::{Material, Set};

const STRIPS: usize = 4;
pub const NAMES: [&str; STRIPS] = ["Browser", "Music", "Speakers", "Microphone"];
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

/// The radius of the desk's outer corners: the panels', where the desk follows them.
pub fn radius(set: &Set) -> f32 {
    if set.v("panel", "desk") > 0.5 { set.corner("panel", "radius").min(FRONT).clamp(0.0, WIDTH * 0.5) } else { 0.0 }
}

/// One of the console's two panels seen from the crease out, `inset` inside its outline, its two outer corners
/// `radius` round: points as (along the crease, away from it) and their outward directions, from the crease's
/// left end to its right. A corner that the inset swallows is a mitre.
fn rim(width: f32, length: f32, radius: f32, inset: f32, n: usize) -> Vec<([f32; 2], [f32; 2])> {
    let r = (radius - inset).max(0.0);
    let mut out = vec![([inset, 0.0], [-1.0, 0.0])];
    for (cx, from) in [(inset + r, 180.0f32), (width - inset - r, 90.0)] {
        for k in 0..=n {
            let (sin, cos) = (from - k as f32 * 90.0 / n as f32).to_radians().sin_cos();
            out.push(([cx + r * cos, length - inset - r + r * sin], [cos, sin]));
        }
    }
    out.push(([width - inset, 0.0], [1.0, 0.0]));
    out
}

/// The panel and its world's sheet-0 footprint, its sides, and the leaning panel's sheet.
fn console(kit: &mut Kit, canvas: Face) -> (Face, (f32, f32), usize) {
    let ((x, y), back) = place(kit.app);
    let angle = back.angle;
    let body = 10;
    let at = kit.frame.sheets.len();
    let hp = -canvas.z;
    // at least a pixel and a half: a thinner chamfer breaks into dashes along the slanted sides
    let b = kit.set.round("panel", "edge").min(hp).clamp(1.5, 8.0);
    let (w, f, l) = (WIDTH, FRONT, BACK);
    let radius = radius(&kit.set);
    let solid = (angle > 0.0).then_some([radius, canvas.z, f, 0.0]);
    kit.frame.sheets.push(Sheet { surface: back, elems: Vec::new(), body, wedge: solid, leaning: angle > 0.0, over: false });
    let n = kit.frame.mesh.corners(radius);
    let (cos, sin) = (angle.cos(), angle.sin());
    // each panel: its sheet and surface, where its crease's left end lies in that sheet, and which way out is
    let panels = [(0, Surface::LEVEL, f, (x, y), 1.0f32), (at, back, l, (0.0, l), -1.0)];
    let spot = |from: (f32, f32), to: f32, p: [f32; 2], z: f32| [from.0 + p[0], from.1 + to * p[1], z];
    let up = [0.0, 0.0, 1.0];
    for (sheet, _, length, from, to) in panels {
        let (outer, inner) = (rim(w, length, radius, 0.0, n), rim(w, length, radius, b, n));
        let face = kit.frame.mesh.of(sheet, body, RAISED).cut();
        for i in 1..inner.len() - 1 {
            face.triangle([inner[0].0, inner[i].0, inner[i + 1].0].map(|p| spot(from, to, p, 0.0)), up);
        }
        let edge = kit.frame.mesh.of(sheet, body, RAISED);
        for k in 0..outer.len() - 1 {
            // the mirrored panel is wound the other way round, so that each flat piece has the same diagonal
            let (i, j) = if to > 0.0 { (k, k + 1) } else { (k + 1, k) };
            let out = |k: usize| [outer[k].1[0], to * outer[k].1[1], 0.0];
            let (p, q) = (spot(from, to, inner[i].0, 0.0), spot(from, to, inner[j].0, 0.0));
            edge.quad([p, q, spot(from, to, outer[j].0, -b), spot(from, to, outer[i].0, -b)], [up, up, out(j), out(i)]);
        }
    }
    // the sides of the whole console, down to the canvas; the leaning panel's first, which wins where they meet
    let down = |p: [f32; 3]| [p[0], p[1], canvas.z];
    let side = kit.frame.mesh.of(0, body, RAISED);
    for (sheet, surface, length, from, to) in [panels[1], panels[0]] {
        let outer = rim(w, length, radius, 0.0, n);
        // outward in the world: a length along the leaning panel is shorter seen from above
        let along = if sheet == 0 { 1.0 } else { -1.0 / cos };
        let normal = |k: usize| {
            let [u, t] = outer[k].1;
            let v = t * along;
            [u / u.hypot(v), v / u.hypot(v), 0.0]
        };
        for i in 0..outer.len() - 1 {
            let j = i + 1;
            let (p, q) = (surface.world(spot(from, to, outer[i].0, -b)), surface.world(spot(from, to, outer[j].0, -b)));
            side.quad([p, q, down(q), down(p)], [normal(i), normal(j), normal(j), normal(i)]);
        }
    }
    // The two panels' edges are turned down square to their own faces, so that at each end of the crease they
    // part by a sliver: closed, or what is under the desk shows through.
    for (u, inset, out) in [(0.0, b, -1.0), (w, w - b, 1.0)] {
        let n = [out, 0.0, 0.0];
        let (top, front, lean) = ([x + inset, y, 0.0], [x + u, y, -b], back.world([u, l, -b]));
        side.quad([top, top, front, lean], [up, up, n, n]);
        side.quad([lean, front, down(front), down(lean)], [n; 4]);
    }

    let kind = if solid.is_some() { 6 } else { 4 };
    kit.elem((0, kind, body), (Rect::new(x, y - l * cos, w, l * cos + f), radius), (canvas.z, 0.0), None, 0.0);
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
