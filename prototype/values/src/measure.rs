//! Numbers for the notes: contrast from pictures drawn offscreen, the derived colours of each accent, and
//! where on the window a thing is seen.
use crate::app::{App, Habit, Lettering, View, Way};
use crate::look::{BUILT_IN, OFF_SHELF};
use crate::colour::{self, ACCENTS, contrast as ratio, to_hex};
use crate::render::Renderer;
use crate::sets::Over;

fn luminance(p: &[u8]) -> f64 {
    colour::luminance([0, 1, 2].map(|i| p[i] as f32 / 255.0)) as f64
}

/// A kind of text, its worst contrast and where that was: on which page and at which pixel.
type Found = (&'static str, f64, String);

/// The worst contrast of each kind of text on the page. Three pictures: as it is; without text, which is the
/// ground; and with each piece of text a box of its colour, which is that colour as it is lit and shaded
/// there. Where the letters are (the first differs from the second), the colour is compared with the ground,
/// pixel by pixel; the figure is a tenth of the way up from the worst, so that a shadow or glow over part of
/// a line counts.
pub fn contrast(app: &mut App, r: &mut Renderer, into: &mut Vec<Found>) {
    let (_, seen) = r.shot(app);
    app.lettering = Lettering::Hidden;
    let (frame, ground) = r.shot(app);
    app.lettering = Lettering::Boxes;
    let (_, inked) = r.shot(app);
    app.lettering = Lettering::Letters;
    let (w, h) = app.win;
    for probe in &frame.probes {
        let [x0, y0, x1, y1] = probe.rect;
        // what a floating thing covers is not read
        let under = |hot: &crate::page::Hot| hot.id.starts_with("float.") && hot.z > probe.z + 0.2 && hot.rect.grow(2.0).has(((x0 + x1) * 0.5, (y0 + y1) * 0.5));
        if frame.hots.iter().any(under) {
            continue;
        }
        let [a, b, c, d] = [[x0, y0], [x1, y0], [x1, y1], [x0, y1]].map(|[u, v]| app.camera.project(probe.surface.world([u, v, probe.z]), w, h));
        let px = |v: f32, max: f32| v.clamp(0.0, max) as usize;
        let (left, right) = (px(a.0.max(d.0).ceil(), w), px(b.0.min(c.0).floor(), w));
        let (top, bottom) = (px(a.1.max(b.1).ceil(), h), px(c.1.min(d.1).floor(), h));
        let mut ratios: Vec<f64> = Vec::new();
        for y in top..bottom {
            for x in left..right {
                let at = (y * w as usize + x) * 3..(y * w as usize + x) * 3 + 3;
                // no letter here, or something covers it
                if ground[at.clone()] == seen[at.clone()] {
                    continue;
                }
                let (g, i) = (luminance(&ground[at.clone()]), luminance(&inked[at]));
                ratios.push((g.max(i) + 0.05) / (g.min(i) + 0.05));
            }
        }
        if ratios.len() < 20 {
            continue;
        }
        ratios.sort_by(f64::total_cmp);
        let ratio = ratios[ratios.len() / 10];
        let page = match app.view {
            View::Board => "board",
            View::Desk => "desk",
            View::Settings if app.ui.panel_away => "cards",
            View::Settings => app.ui.way.name(),
        };
        let place = format!("{page}:{:.0},{:.0}", a.0, a.1);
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
        contrast(app, r, &mut found);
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
        contrast(app, r, &mut found);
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
        contrast(app, r, &mut found);
    }
    menus(app, r, &mut found);
    shaping(app, r, &mut found);
    (app.ui.panel_away, app.ui.card) = (false, None);
    app.work.put("key", "edge", edge);
    (app.ui.way, app.ui.open, app.ui.query) = (Way::Flat, Vec::new(), String::new());
    KINDS
        .iter()
        .filter_map(|k| found.iter().find(|f| f.0 == *k))
        .map(|f| format!("{} {:.1}{}", f.0, f.1, if at { format!(" @{}", f.2) } else { String::new() }))
        .collect::<Vec<_>>()
        .join("   ")
}

/// The open menus, as a list and as a sun: of a dial and a mute key, of the surface with many entries, and
/// with its submenu open.
fn menus(app: &mut App, r: &mut Renderer, into: &mut Vec<Found>) {
    let was = app.habit;
    app.ui.card = None;
    app.ui.query.clear();
    for (sun, thing, at, chosen, turned, disk, below, peek) in [
        (0.0, Some("desk.dial.1"), (450.0, 400.0), 0, 0.0, 1.0, None, None),
        (0.0, None, (900.0, 300.0), 1, 0.0, 1.0, None, None),
        (0.0, None, (900.0, 300.0), 0, 0.0, 1.0, Some(0), None),
        // a list with its submenu only in sight
        (0.0, None, (900.0, 300.0), 1, 0.0, 1.0, None, Some(0)),
        (1.0, Some("desk.dial.1"), (450.0, 400.0), 0, 0.0, 1.0, None, None),
        (1.0, Some("desk.mute.0"), (330.0, 678.0), 0, 0.0, 1.0, None, None),
        (1.0, None, (900.0, 400.0), 0, 0.0, 1.0, None, None),
        (1.0, None, (900.0, 400.0), 3, 1.0, 1.0, None, None),
        (1.0, None, (900.0, 400.0), 1, 0.0, 1.0, Some(0), None),
        // the ring only in sight: by turning (the entry level), and by pointing (it is not)
        (1.0, None, (900.0, 400.0), 0, 0.0, 1.0, None, Some(0)),
        (1.0, None, (900.0, 400.0), 3, 0.0, 1.0, None, Some(0)),
        (1.0, None, (900.0, 400.0), 0, 0.0, 0.0, None, None),
    ] {
        // many entries, but not in the submenu's sun, which the surface's own menu has to be one to open
        app.ui.more_entries = if below.is_some() || peek.is_some() { 0 } else { 12 };
        app.habit = Habit { form: sun, upright: turned, disk, ..app.habit };
        crate::menu::open(app, thing, Some(at));
        if let Some(i) = below {
            crate::menu::take(app, i);
        }
        crate::menu::choose(app, chosen);
        // a submenu only in sight: the level entry's, or the pointed one's
        crate::menu::preview_level(app);
        if let Some(i) = peek {
            crate::menu::show(app, i);
            app.hover = Some(format!("m.{i}"));
        }
        app.anim.clear();
        r.shot(app);
        app.step(1.0);
        contrast(app, r, into);
    }
    (app.ui.menu, app.ui.more_entries, app.hover) = (None, 0, None);
    app.habit = was;
}

/// The menus and their group colours, at the setting's own strength and at its strongest, in the shelf's
/// looks by day and at night, for the orange, a blue and the grey accent.
pub fn menu_report(app: &mut App, r: &mut Renderer, at: bool) {
    println!("Menus: worst contrast, by look, theme, accent and strength of the group colours");
    (app.ui.panel_away, app.view) = (true, View::Settings);
    for set in (0..BUILT_IN.len()).filter(|&i| BUILT_IN[i].0 != OFF_SHELF) {
        app.pick_nth(set);
        for night in [false, true] {
            for name in ["orange", "indigo", "grey"] {
                app.night = night;
                app.accent = ACCENTS.iter().position(|a| a.0 == name).unwrap_or(0);
                let own = app.habit.tint;
                for tint in [own, 100.0] {
                    app.habit.tint = tint;
                    let mut found = Vec::new();
                    menus(app, r, &mut found);
                    println!("  {:8} {:5}  {name:6}  colours {tint:>3}  {}", app.look, if night { "night" } else { "day" }, line(&found, at));
                }
                app.habit.tint = own;
            }
        }
    }
    (app.ui.panel_away, app.accent, app.night) = (false, 0, false);
}

/// The worst of each kind of text, as printed.
fn line(found: &[Found], at: bool) -> String {
    KINDS
        .iter()
        .filter_map(|k| found.iter().find(|f| f.0 == *k))
        .map(|f| format!("{} {:.1}{}", f.0, f.1, if at { format!(" @{}", f.2) } else { String::new() }))
        .collect::<Vec<_>>()
        .join("   ")
}

/// Settings mode on, stays and held: its sign, a thing pointed at, a card up, with the panel and without.
fn shaping(app: &mut App, r: &mut Renderer, into: &mut Vec<Found>) {
    for (away, held, card, hover) in [(true, false, false, "desk.dial.1"), (true, true, true, "desk.mute.1"), (false, false, false, "panel.samples")] {
        (app.ui.panel_away, app.ui.card, app.hover) = (away, None, Some(hover.into()));
        app.ui.mode.force(held);
        if card {
            crate::things::open(app, Some("desk.dial.1"), (450.0, 400.0));
        }
        app.focus = "mode.done".into();
        app.anim.clear();
        contrast(app, r, into);
        app.ui.mode.leave();
    }
    (app.ui.panel_away, app.ui.card, app.hover) = (true, None, None);
}

/// The ends of the ranges of the glow, the shading, the lines, the sizes and the places of the accent.
type End = (&'static str, &'static [(&'static str, &'static str, f32)]);
const ENDS: [End; 12] = [
    ("glow 0", &[("glow", "day", 0.0), ("glow", "night", 0.0)]),
    ("glow 100", &[("glow", "day", 100.0), ("glow", "night", 100.0), ("glow", "width", 32.0)]),
    ("glow accent", &[("glow", "day", 100.0), ("glow", "night", 100.0), ("glow", "day_tint", 3.0), ("glow", "night_tint", 3.0)]),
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
    menu_report(app, r, at);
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
