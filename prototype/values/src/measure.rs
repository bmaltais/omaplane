//! Numbers for the notes: contrast from pictures drawn offscreen, the derived colours of each accent, and
//! where on the window a thing is seen.
use crate::app::{App, View};
use crate::colour::{self, ACCENTS, contrast as ratio, to_hex};
use crate::page::{Frame, palette};
use crate::render::Renderer;
use crate::sets::Over;

fn luminance(p: &[u8]) -> f64 {
    colour::luminance([0, 1, 2].map(|i| p[i] as f32 / 255.0)) as f64
}

/// The worst contrast of each kind of text in a picture: the colour it is written in against the ground
/// as drawn under it (the quartile of its box away from the ink, with every shade and tint).
pub fn contrast(app: &App, frame: &Frame, rgb: &[u8], into: &mut Vec<(&'static str, f64, (f32, f32))>) {
    let (w, h) = app.win;
    let inks = palette(app.set(), app.accent, app.night);
    for probe in &frame.probes {
        let [x0, y0, x1, y1] = probe.rect;
        // what a floating thing covers is not read
        let under = |hot: &crate::page::Hot| hot.id.starts_with("float.") && hot.z > probe.z + 0.2 && hot.rect.grow(2.0).has(((x0 + x1) * 0.5, (y0 + y1) * 0.5));
        if frame.hots.iter().any(under) {
            continue;
        }
        let corners = [[x0, y0], [x1, y0], [x1, y1], [x0, y1]].map(|[u, v]| app.camera.project(probe.surface.world([u, v, probe.z]), w, h));
        let lo = |f: fn(&(f32, f32)) -> f32| corners.iter().map(f).fold(f32::MAX, f32::min).floor().max(0.0) as usize;
        let hi = |f: fn(&(f32, f32)) -> f32, max: f32| corners.iter().map(f).fold(0.0, f32::max).ceil().clamp(0.0, max) as usize;
        let mut l: Vec<f64> = Vec::new();
        for y in lo(|c| c.1)..hi(|c| c.1, h) {
            for x in lo(|c| c.0)..hi(|c| c.0, w) {
                l.push(luminance(&rgb[(y * w as usize + x) * 3..]));
            }
        }
        if l.len() < 20 {
            continue;
        }
        l.sort_by(f64::total_cmp);
        let at = |q: f64| l[((l.len() - 1) as f64 * q) as usize];
        let mut ink = inks[probe.colour as usize];
        if probe.glass {
            // the letters are under the cover's flat tint as the ground is
            let g = |k: &str| app.set().v("glass", k);
            let tinted = colour::mix([ink[0], ink[1], ink[2]], [g("tint_r"), g("tint_g"), g("tint_b")], g("tint"));
            ink = [tinted[0], tinted[1], tinted[2], ink[3]];
        }
        let darker = (colour::luminance([ink[0], ink[1], ink[2]]) as f64) < at(0.5);
        // lettering covers much of its own box, so the ground is read well over to the other side
        let ground = at(if darker { 0.75 } else { 0.25 });
        // the letters' own colour, as WCAG has it: thin 13 px stems have hardly a pixel fully covered
        // Light lettering on velvet is itself shaded by the recess, so there its drawn pixels are read, not
        // its token.
        let core = if probe.what == "on velvet" { at(if darker { 0.03 } else { 0.97 }) } else { colour::luminance([ink[0], ink[1], ink[2]]) as f64 };
        let ratio = (ground.max(core) + 0.05) / (ground.min(core) + 0.05);
        let place = app.camera.project(probe.surface.world([x0, y0, probe.z]), w, h);
        match into.iter_mut().find(|f| f.0 == probe.what) {
            Some(f) if f.1 > ratio => (f.1, f.2) = (ratio, place),
            Some(_) => {}
            None => into.push((probe.what, ratio, place)),
        }
    }
}

const KINDS: [&str; 7] = ["label", "caption", "value", "accent text", "ink on accent", "under glass", "on velvet"];

/// Board and desk of the current set and theme, drawn and measured, the desk also with its velvet lining.
fn pictures(app: &mut App, r: &mut Renderer, at: bool) -> String {
    let mut found = Vec::new();
    let velvet = app.velvet;
    for (view, lined) in [(View::Board, velvet), (View::Desk, velvet), (View::Desk, true)] {
        app.velvet = lined;
        app.set_view(view);
        app.desk.playing = view == View::Desk;
        let (frame, rgb) = r.shot(app);
        contrast(app, &frame, &rgb, &mut found);
    }
    app.velvet = velvet;
    KINDS
        .iter()
        .filter_map(|k| found.iter().find(|f| f.0 == *k))
        .map(|f| format!("{} {:.1}{}", f.0, f.1, if at { format!(" @{:.0},{:.0}", f.2.0, f.2.1) } else { String::new() }))
        .collect::<Vec<_>>()
        .join("   ")
}

pub fn report(app: &mut App, r: &mut Renderer, at: bool) {
    println!("Worst contrast in the pictures (the colour of the text against the ground drawn under it), board, desk and the desk lined with velvet, accent orange");
    for set in 0..app.sets.len() {
        app.pick_set(set);
        for night in [false, true] {
            app.night = night;
            let line = pictures(app, r, at);
            println!("  {:8} {:5}  {line}", app.set().name, if night { "night" } else { "day" });
        }
    }
    println!("The same at the ends of the overall sliders");
    let (depth, height) = (Over::Depth, Over::LightHeight);
    for set in 0..app.sets.len() {
        app.pick_set(set);
        let turn = Over::LightDirection;
        for (over, v) in [(depth, 0.0), (depth, 200.0), (height, 20.0), (height, 70.0), (turn, 0.0), (turn, 90.0), (turn, 180.0), (turn, 270.0)] {
            for night in [false, true] {
                app.night = night;
                let was = app.set().over(over);
                app.over(over, v);
                let line = pictures(app, r, at);
                println!("  {:8} {:5}  {:15} {v:>3}  {line}", app.set().name, if night { "night" } else { "day" }, over.key());
                app.over(over, was);
            }
        }
    }
    println!("Every accent, set moulded (worst accent text and ink on accent in the pictures)");
    app.pick_set(0);
    for (i, (name, _)) in ACCENTS.iter().enumerate() {
        for night in [false, true] {
            app.night = night;
            app.accent = i;
            println!("  {name:8} {:5}  {}", if night { "night" } else { "day" }, pictures(app, r, at));
        }
    }
    accents();
}

/// The three colours of each accent with their contrasts, from the colour values.
pub fn accents() {
    println!("Accents: fill, ink on it, text accent. text = worst on canvas, raised, well, faces and pointed tint");
    for (i, (name, given)) in ACCENTS.iter().enumerate() {
        for night in [false, true] {
            let t = colour::theme(night);
            let a = colour::accent(i, night);
            let text = t.surfaces().iter().map(|&s| ratio(a.text, s)).fold(f32::MAX, f32::min);
            let fill = [t.canvas, t.raised, t.well].iter().map(|&s| ratio(a.fill, s)).fold(f32::MAX, f32::min);
            println!(
                "  {name:8} {:5} given {}  fill {} ({fill:.2} on the surface)  ink {} ({:.2} on the fill)  text {} ({text:.2})",
                if night { "night" } else { "day" },
                to_hex(colour::hex(*given)),
                to_hex(a.fill),
                to_hex(a.ink),
                ratio(a.ink, a.fill),
                to_hex(a.text),
            );
        }
    }
    for night in [false, true] {
        let (d, s) = (colour::derive(colour::hex(ACCENTS[0].1), night), colour::accent(0, night));
        println!("  orange by the derivation, {}: fill {} ink {} text {}; the standard's (used): {} {} {}", if night { "night" } else { "day" }, to_hex(d.fill), to_hex(d.ink), to_hex(d.text), to_hex(s.fill), to_hex(s.ink), to_hex(s.text));
    }
}

/// Where on the window a thing is seen: `ID`, or `ID@X` for a slider's knob at share X of its travel or a
/// dial's pointer at value X.
pub fn seen(app: &App, what: &str) -> Option<(f32, f32)> {
    let (id, at) = match what.split_once('@') {
        Some((id, v)) => (id, Some(v.parse::<f32>().ok()?)),
        None => (what, None),
    };
    let hot = app.hots.iter().find(|h| h.id == id)?;
    let (mut u, mut v) = hot.rect.centre();
    if let Some(x) = at {
        if hot.round {
            let (from, to) = crate::board::DIAL_SWEEP;
            let a = from + (to - from) * x / 100.0;
            let r = hot.rect.w * 0.35;
            (u, v) = (u + r * a.cos(), v + r * a.sin());
        } else {
            let (from, len) = crate::board::travel(hot.rect);
            u = from + len * x;
        }
    }
    Some(app.camera.project(hot.surface.world([u, v, hot.z]), app.win.0, app.win.1))
}
