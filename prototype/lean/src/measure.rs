//! Numbers for the notes, from a picture drawn offscreen (contrast) and from the projection (sizes).
use crate::app::{ANGLES, App};
use crate::page::Frame;
use crate::scene::*;

fn luminance(p: &[u8]) -> f64 {
    let lin = |v: u8| {
        let c = v as f64 / 255.0;
        if c <= 0.04045 { c / 12.92 } else { ((c + 0.055) / 1.055).powf(2.4) }
    };
    0.2126 * lin(p[0]) + 0.7152 * lin(p[1]) + 0.0722 * lin(p[2])
}

/// Contrast of each kind of text: its core (the 3rd percentile of its box on the ink's side) against the
/// background in the box (the median). The ink is darker than its ground by day and on the accent fill.
pub fn contrast(app: &App, frame: &Frame, rgb: &[u8]) {
    let (w, h) = app.win;
    let mut found: Vec<(&str, Vec<f64>)> = Vec::new();
    for probe in &frame.probes {
        let [x0, y0, x1, y1] = probe.rect;
        let corners = [[x0, y0], [x1, y0], [x1, y1], [x0, y1]].map(|[u, v]| app.camera.project(probe.surface.world([u, v, 0.0]), w, h));
        let lo = |f: fn(&(f32, f32)) -> f32| corners.iter().map(f).fold(f32::MAX, f32::min).floor().max(0.0) as usize;
        let hi = |f: fn(&(f32, f32)) -> f32, max: f32| corners.iter().map(f).fold(0.0, f32::max).ceil().min(max) as usize;
        let mut l: Vec<f64> = Vec::new();
        for y in lo(|c| c.1)..hi(|c| c.1, h) {
            for x in lo(|c| c.0)..hi(|c| c.0, w) {
                l.push(luminance(&rgb[(y * w as usize + x) * 3..]));
            }
        }
        if l.is_empty() {
            continue;
        }
        l.sort_by(f64::total_cmp);
        let at = |q: f64| l[((l.len() - 1) as f64 * q) as usize];
        let ground = at(0.5);
        let darker = !app.night || probe.what == "muted key";
        let core = at(if darker { 0.03 } else { 0.97 });
        let ratio = (ground.max(core) + 0.05) / (ground.min(core) + 0.05);
        match found.iter_mut().find(|f| f.0 == probe.what) {
            Some(f) => f.1.push(ratio),
            None => found.push((probe.what, vec![ratio])),
        }
    }
    let line: Vec<String> = found
        .iter_mut()
        .map(|(what, v)| {
            v.sort_by(f64::total_cmp);
            format!("{what} {:.1} (worst {:.1})", v[v.len() / 2], v[0])
        })
        .collect();
    println!("contrast  angle {:>2}  {:7} {:5} neon {:6}  {}", app.angle, app.light.name(), if app.night { "night" } else { "day" }, app.neon.name(), line.join("   "));
}

/// On-screen heights on the leaning panel and how the outline moves between left, middle and right.
pub fn sizes(app: &mut App) {
    let (w, h) = app.win;
    println!("window {w}x{h}, eye {} px. Heights are on the second strip, middle position.", app.camera.eye);
    println!("angle  13 px label  28 px mid slider  28 px near hinge | far-left corner: x off the hinge corner at left / middle / right, far edge y");
    for angle in ANGLES {
        app.angle = angle;
        app.place(0.0);
        let cam = app.camera;
        let back = app.consoles()[0].back();
        let tall = |v: f32, len: f32| cam.project(back.world([strip_mid(1), v + len, 0.0]), w, h).1 - cam.project(back.world([strip_mid(1), v, 0.0]), w, h).1;
        let (label, control, low) = (tall(LABEL_V - 13.0, 13.0), tall(240.0, 28.0), tall(BACK - 40.0, 28.0));
        let mut off = Vec::new();
        let mut far = 0.0;
        for side in [-1.0, 0.0, 1.0] {
            app.place(side);
            let back = app.consoles()[0].back();
            let top = cam.project(back.world([0.0, 0.0, 0.0]), w, h);
            let hinge = cam.project(back.world([0.0, BACK, 0.0]), w, h);
            off.push(format!("{:+.1}", top.0 - hinge.0));
            far = top.1;
        }
        println!("{angle:>5}  {label:>11.2}  {control:>16.2}  {low:>16.2} | {}   y {far:.0}", off.join(" / "));
    }
    println!("console {WIDTH} wide; its hinge corners stand where the level panel is, at every position.");
}

/// Where on the window a thing of the first console is seen, for the headless checks: `mute I`, `key K`,
/// `done`, `strip I` (its name), `knob I VALUE`, `dial I VALUE RADIUS` (a point of its top, round from the
/// pointer of VALUE; beyond 0 to 100 is the gap and past it).
pub fn seen(app: &App, what: &str) -> Option<(f32, f32)> {
    let c = *app.consoles().first()?;
    let mut words = what.split_whitespace();
    let name = words.next()?;
    let n: Vec<f32> = words.map(|w| w.parse().ok()).collect::<Option<_>>()?;
    let i = |limit: usize| n.first().map(|&v| v as usize).filter(|&v| v < limit);
    let on_key = |r: Rect| (c.front(), r.centre(), KEY_H);
    let (surface, (u, v), h) = match (name, n.len()) {
        ("mute", 1) => on_key(mute_key(i(STRIPS)?)),
        ("key", 1) => on_key(transport_key(i(3)?)),
        ("done", 0) => on_key(done_key()),
        ("strip", 1) => (c.back(), (strip_mid(i(STRIPS)?), LABEL_V), 0.0),
        ("knob", 2) => (c.back(), (strip_mid(i(STRIPS)?), knob_v(n[1] as i32)), KNOB_H),
        ("dial", 3) => {
            let centre = dial_centre(i(STRIPS)?);
            let at = SWEEP.0 + (SWEEP.1 - SWEEP.0) * n[1] / 100.0;
            (c.back(), (centre.0 + n[2] * at.cos(), centre.1 + n[2] * at.sin()), DIAL_H)
        }
        _ => return None,
    };
    Some(app.camera.project(surface.world([u, v, h]), app.win.0, app.win.1))
}
