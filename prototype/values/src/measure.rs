//! Numbers for the notes: contrast from pictures drawn offscreen, the derived colours of each accent, and
//! where on the window a thing is seen.
use crate::app::{App, View, Way};
use crate::look::{BUILT_IN, OFF_SHELF};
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

/// The settings view in the states that show all its text: way, open groups, search, focus.
const PANEL: [(Way, &[&str], &str, &str); 6] = [
    (Way::Flat, &[], "", "look.0"),
    (Way::Unfold, &["light", "materials", "velvet", "parts", "key"], "", "look.0"),
    (Way::Unfold, &["parts", "key"], "", "back.key.edge"),
    (Way::Spill, &["parts", "key"], "", "path.root"),
    (Way::Tray, &["parts", "key"], "", "s.key.rest"),
    (Way::Flat, &[], "soft", "r.overall.softness"),
];

/// Board, desk and settings view of the current preset and theme, drawn and measured, the desk also with its
/// velvet lining.
fn pictures(app: &mut App, r: &mut Renderer, at: bool) -> String {
    let mut found = Vec::new();
    let (glass, velvet) = (app.glass(), app.velvet());
    for (view, lined) in [(View::Board, velvet), (View::Desk, velvet), (View::Desk, true)] {
        app.force_materials(glass, lined);
        app.set_view(view);
        app.desk.playing = view == View::Desk;
        let (frame, rgb) = r.shot(app);
        contrast(app, &frame, &rgb, &mut found);
    }
    app.force_materials(glass, velvet);
    app.set_view(View::Settings);
    app.desk.playing = false;
    // one setting changed, so that the changed marks are measured too
    let edge = app.work.v("key", "edge");
    app.work.put("key", "edge", edge + 1.0);
    for (way, open, query, focus) in PANEL {
        app.ui.way = way;
        app.ui.open = open.to_vec();
        app.ui.query = query.into();
        app.focus = focus.into();
        app.ui.scroll = 0;
        app.ui.reveal = true;
        app.anim.clear();
        let (frame, rgb) = r.shot(app);
        contrast(app, &frame, &rgb, &mut found);
    }
    // with the panel away: the cards of a thing and of the surface, and the search card
    app.ui.panel_away = true;
    app.ui.open.clear();
    for (thing, more, query) in [(Some(Some("desk.mute.0")), true, ""), (Some(None), false, ""), (None, false, "button")] {
        app.ui.card = None;
        app.ui.query.clear();
        app.ui.reveal = false;
        match thing {
            Some(t) => {
                crate::things::open(app, t, (320.0, 670.0));
                if let Some(c) = app.ui.card.as_mut() {
                    c.more = more;
                }
            }
            None => (app.ui.query, app.focus) = (query.into(), "search".into()),
        }
        app.anim.clear();
        let (frame, rgb) = r.shot(app);
        contrast(app, &frame, &rgb, &mut found);
    }
    (app.ui.panel_away, app.ui.card) = (false, None);
    app.work.put("key", "edge", edge);
    (app.ui.way, app.ui.open, app.ui.query) = (Way::Flat, Vec::new(), String::new());
    KINDS
        .iter()
        .filter_map(|k| found.iter().find(|f| f.0 == *k))
        .map(|f| format!("{} {:.1}{}", f.0, f.1, if at { format!(" @{:.0},{:.0}", f.2.0, f.2.1) } else { String::new() }))
        .collect::<Vec<_>>()
        .join("   ")
}

/// The ends of the ranges of the glow, the shading, the lines, the sizes and the places of the accent.
type End = (&'static str, &'static [(&'static str, &'static str, f32)]);
const ENDS: [End; 11] = [
    ("glow 0", &[("glow", "day", 0.0), ("glow", "night", 0.0)]),
    ("glow 100", &[("glow", "day", 100.0), ("glow", "night", 100.0), ("glow", "width", 32.0)]),
    ("softness 400", &[("overall", "softness", 400.0)]),
    ("contact 0", &[("overall", "contact", 0.0)]),
    ("contact 200", &[("overall", "contact", 200.0)]),
    ("lines 0", &[("ink", "recess_line", 0.0), ("ink", "edge_line", 0.0)]),
    ("lines 200", &[("ink", "recess_line", 200.0), ("ink", "edge_line", 200.0)]),
    ("sizes small", &[("size", "knob_w", 12.0), ("size", "knob_h", 14.0), ("size", "track", 4.0), ("size", "switch_w", 44.0), ("size", "switch_h", 18.0)]),
    ("sizes large", &[("size", "knob_w", 32.0), ("size", "knob_h", 30.0), ("size", "track", 20.0), ("size", "switch_w", 64.0), ("size", "switch_h", 30.0)]),
    ("accent A", &[("accent", "switch", 0.0), ("accent", "slider", 2.0), ("accent", "check", 0.0), ("knob", "line", 1.0)]),
    ("accent B", &[("accent", "switch", 1.0), ("accent", "slider", 1.0), ("accent", "check", 1.0), ("knob", "line", 0.0)]),
];

pub fn report(app: &mut App, r: &mut Renderer, at: bool) {
    println!("Worst contrast in the pictures (the colour of the text against the ground drawn under it): board, desk, desk lined with velvet and the settings view, accent orange");
    for set in 0..BUILT_IN.len() {
        app.pick_nth(set);
        for night in [false, true] {
            app.night = night;
            let line = pictures(app, r, at);
            println!("  {:8} {:5}  {line}", app.look, if night { "night" } else { "day" });
        }
    }
    println!("The same at the ends of the overall sliders");
    let (depth, height) = (Over::Depth, Over::LightHeight);
    for set in 0..BUILT_IN.len() {
        app.pick_nth(set);
        let turn = Over::LightDirection;
        for (over, v) in [(depth, 0.0), (depth, 200.0), (height, 20.0), (height, 70.0), (turn, 0.0), (turn, 90.0), (turn, 180.0), (turn, 270.0)] {
            for night in [false, true] {
                app.night = night;
                let was = app.set().over(over);
                app.over(over, v);
                let line = pictures(app, r, at);
                println!("  {:8} {:5}  {:15} {v:>3}  {line}", app.look, if night { "night" } else { "day" }, over.key());
                app.work.put("overall", over.key(), was);
            }
        }
    }
    println!("The same at the ends of the new ranges, the shelf's looks");
    for set in (0..BUILT_IN.len()).filter(|&i| BUILT_IN[i].0 != OFF_SHELF) {
        app.pick_nth(set);
        for (name, numbers) in ENDS {
            for night in [false, true] {
                app.night = night;
                let was: Vec<f32> = numbers.iter().map(|n| app.set().v(n.0, n.1)).collect();
                for n in numbers {
                    app.work.put(n.0, n.1, n.2);
                }
                let line = pictures(app, r, at);
                println!("  {:8} {:5}  {name:14}  {line}", app.look, if night { "night" } else { "day" });
                for (n, was) in numbers.iter().zip(was) {
                    app.work.put(n.0, n.1, was);
                }
            }
        }
    }
    println!("Every accent, Moulded (worst of each kind in the pictures)");
    app.pick_nth(0);
    for (i, (name, _)) in ACCENTS.iter().enumerate() {
        for night in [false, true] {
            app.night = night;
            app.accent = i;
            println!("  {name:8} {:5}  {}", if night { "night" } else { "day" }, pictures(app, r, at));
        }
    }
    accents();
}

/// GPU time of the desk with the materials off and on, offscreen. The cases take turns frame by frame, so
/// that all of them see the same clocks of a card that is shared and changes them.
pub fn gpu(app: &mut App, r: &mut Renderer) {
    const FRAMES: usize = 400;
    // glow: none, the given strength, or the look's own
    const CASES: [(&str, bool, bool, Option<f32>); 4] = [("glow off", false, false, Some(0.0)), ("glow on", false, false, Some(95.0)), ("glass", true, false, None), ("glass and velvet", true, true, None)];
    let device = r.device.clone();
    if !device.features().contains(wgpu::Features::TIMESTAMP_QUERY) {
        println!("this card gives no timestamps");
        return;
    }
    let (w, h) = (app.win.0 as u32, app.win.1 as u32);
    let size = wgpu::Extent3d { width: w, height: h, depth_or_array_layers: 1 };
    let target = device.create_texture(&wgpu::TextureDescriptor { label: None, size, mip_level_count: 1, sample_count: 1, dimension: wgpu::TextureDimension::D2, format: wgpu::TextureFormat::Rgba8Unorm, usage: wgpu::TextureUsages::RENDER_ATTACHMENT, view_formats: &[] });
    let view = target.create_view(&Default::default());
    let set = device.create_query_set(&wgpu::QuerySetDescriptor { label: None, ty: wgpu::QueryType::Timestamp, count: 2 });
    let buffer = |usage| device.create_buffer(&wgpu::BufferDescriptor { label: None, size: 16, usage, mapped_at_creation: false });
    let resolve = buffer(wgpu::BufferUsages::QUERY_RESOLVE | wgpu::BufferUsages::COPY_SRC);
    let read = buffer(wgpu::BufferUsages::COPY_DST | wgpu::BufferUsages::MAP_READ);
    app.set_view(View::Desk);
    app.desk.playing = true;
    println!("GPU ms per frame, desk, {w}x{h}, median (p95) of {FRAMES} frames each, offscreen");
    for i in 0..BUILT_IN.len() {
        app.pick_nth(i);
        let own = app.set().v("glow", "day");
        let mut times = [Vec::new(), Vec::new(), Vec::new(), Vec::new()];
        for n in 0..FRAMES + 30 {
            for (case, t) in CASES.iter().zip(&mut times) {
                app.force_materials(case.1, case.2);
                app.work.put("glow", "day", case.3.unwrap_or(own));
                let frame = Renderer::frame(app);
                let mut e = device.create_command_encoder(&Default::default());
                r.draw(app, &frame, &view, (w, h), &mut e, Some(&set));
                e.resolve_query_set(&set, 0..2, &resolve, 0);
                e.copy_buffer_to_buffer(&resolve, 0, &read, 0, 16);
                r.queue.submit([e.finish()]);
                read.slice(..).map_async(wgpu::MapMode::Read, |r| r.unwrap());
                device.poll(wgpu::PollType::wait_indefinitely()).unwrap();
                let ms = {
                    let data = read.slice(..).get_mapped_range().unwrap();
                    let at = |k: usize| u64::from_le_bytes(data[k * 8..k * 8 + 8].try_into().unwrap());
                    at(1).saturating_sub(at(0)) as f64 * r.queue.get_timestamp_period() as f64 * 1e-6
                };
                read.unmap();
                // the first frames are left out while the card settles
                if n >= 30 {
                    t.push(ms);
                }
            }
        }
        let line: Vec<String> = CASES.iter().zip(&mut times).map(|(case, t)| {
            t.sort_by(f64::total_cmp);
            let at = |q: f64| t[((t.len() - 1) as f64 * q).round() as usize];
            format!("{}: {:.3} ({:.3})", case.0, at(0.5), at(0.95))
        }).collect();
        println!("  {:8} {}", app.look, line.join("   "));
    }
}

/// How much the velvet crawls: the largest change of a pixel between neighbouring frames of a camera move,
/// on a bare piece of the tray's floor, without and with the lining. The screen rectangle is the floor's in
/// the earlier frame of each pair, so the nap passes under it as it would under an eye.
pub fn shimmer(app: &mut App, r: &mut Renderer) {
    app.set_view(View::Desk);
    (app.tuner, app.mix) = (false, 1.0);
    let glass = app.glass();
    let (w, h) = app.win;
    println!("Largest change of a pixel (of 255) between neighbouring frames of a camera move, bare tray floor, set {}", app.look);
    for (night, theme) in [(false, "day"), (true, "night")] {
        for (name, from, step) in [("slow, 0.05 degrees a frame", 8.0, 0.05), ("as the lean key moves, 0.9 degrees a frame", 0.0, 0.9)] {
            for velvet in [false, true] {
                app.night = night;
                app.force_materials(glass, velvet);
                let mut last: Option<(Vec<u8>, [usize; 4])> = None;
                let (mut most, mut all, mut count) = (0u8, 0u64, 0u64);
                for i in 0..=36 {
                    app.camera.go(from + step * i as f32, 1.0, 0.0);
                    let (_, rgb) = r.shot(app);
                    if let Some((before, [x0, y0, x1, y1])) = &last {
                        for y in *y0..*y1 {
                            for k in (y * w as usize + x0) * 3..(y * w as usize + x1) * 3 {
                                let d = rgb[k].abs_diff(before[k]);
                                (most, all, count) = (most.max(d), all + d as u64, count + 1);
                            }
                        }
                    }
                    let (sheet, floor, z) = crate::desk::bare_floor(app);
                    let at = |u: f32, v: f32| app.camera.project(sheet.world([u, v, z]), w, h);
                    let [a, b] = [at(floor.x, floor.y), at(floor.x + floor.w, floor.y)];
                    let [c, d] = [at(floor.x, floor.y + floor.h), at(floor.x + floor.w, floor.y + floor.h)];
                    let rect = [a.0.max(c.0).ceil(), a.1.max(b.1).ceil(), b.0.min(d.0).floor(), c.1.min(d.1).floor()].map(|v| v.max(0.0) as usize);
                    last = Some((rgb, rect));
                }
                println!("  {theme:5} {name:44} {}  largest {most:>3}  mean {:.2}", if velvet { "velvet " } else { "plastic" }, all as f64 / count.max(1) as f64);
            }
        }
    }
    app.camera.go(0.0, 1.0, 0.0);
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
/// dial's pointer at value X. A tile of the shelf may be named: `look.NAME`, with `_` for a space.
pub fn seen(app: &App, what: &str) -> Option<(f32, f32)> {
    let (id, at) = match what.split_once('@') {
        Some((id, v)) => (id, Some(v.parse::<f32>().ok()?)),
        None => (what, None),
    };
    let tile = id.strip_prefix("look.").and_then(|name| app.shelf().iter().position(|p| p.name.replace(' ', "_") == name));
    let id = tile.map_or_else(|| id.to_owned(), |n| format!("look.{n}"));
    let hot = app.hots.iter().find(|h| h.id == id)?;
    let (mut u, mut v) = hot.rect.centre();
    if let Some(x) = at {
        if hot.round {
            let (from, to) = crate::board::DIAL_SWEEP;
            let a = from + (to - from) * x / 100.0;
            let r = hot.rect.w * 0.35;
            (u, v) = (u + r * a.cos(), v + r * a.sin());
        } else {
            let (from, len) = crate::board::travel(hot.rect, crate::board::knob_of(app.set(), &id));
            u = from + len * x;
        }
    }
    Some(app.camera.project(hot.surface.world([u, v, hot.z]), app.win.0, app.win.1))
}
