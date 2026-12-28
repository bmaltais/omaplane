mod anim;
mod app;
mod atlas;
mod bench;
mod board;
mod body;
mod camera;
mod colour;
mod curves;
mod desk;
mod fan;
mod input;
mod look;
mod measure;
mod menu;
mod menuview;
mod mode;
mod page;
mod panel;
mod render;
mod scene;
mod sets;
mod settings;
mod text;
mod things;
mod tuner;
mod window;

use app::{App, View, Way};
use std::path::{Path, PathBuf};

#[derive(Clone)]
pub struct Args {
    pub bench: bool,
    pub stats: bool,
    pub win: (u32, u32),
}

const USAGE: &str = "values-proto [--view settings|board|desk] [--presets DIR] [--set 1-5] [--night] [--accent NAME] [--reduced] [--no-glass] [--velvet]
    [--over NAME=V] [--num SECTION.KEY=V] [--win WxH] [--stats] [--bench]
    settings view: [--way flat|unfold|spill|tray] [--open GROUP,GROUP] [--search TEXT] [--focus ID] [--scroll N] [--compare] [--naming TEXT]
        [--menu ID|surface] [--from X,Y] [--sub N] [--in-place] [--chosen N] [--menu-entries N] [--mode on|held]
        [--away] [--card ID|surface] [--state N] [--more] [--from X,Y] [--shutting GROUP] [--progress 0..1]
    board: [--no-tuner] [--role ROLE]
    offscreen: --shot FILE.png [--look X,Y,ZOOM] [--tilt DEG] [--hover ID] [--press ID] | --measure [--at] | --measure-menus [--at] | --shimmer | --gpu
             | --accents | --where ID[@X] (repeatable)";

fn usage() -> ! {
    eprintln!("{USAGE}");
    std::process::exit(2);
}

#[derive(Default)]
struct Rest {
    shot: Option<String>,
    measure: bool,
    measure_menus: bool,
    shimmer: bool,
    gpu: bool,
    at: bool,
    accents: bool,
    wanted: Vec<String>,
    look: Option<(f32, f32, f32)>,
    tilt: f32,
    /// The speed test: case, frames, warm-up, file for the times.
    speed: Option<(String, usize, usize, String)>,
}

fn args() -> (Args, Rest, App) {
    let mut a = Args { bench: false, stats: false, win: (1920, 1080) };
    let mut r = Rest::default();
    let list: Vec<String> = std::env::args().skip(1).collect();
    let presets = list.iter().position(|k| k == "--presets").and_then(|i| list.get(i + 1)).map_or_else(|| Path::new(env!("CARGO_MANIFEST_DIR")).join("presets"), PathBuf::from);
    let mut app = App::new((1920.0, 1080.0), presets).unwrap_or_else(|e| {
        eprintln!("{e}");
        std::process::exit(1);
    });
    let (mut glass, mut velvet) = (None, None);
    let mut it = list.into_iter();
    // a menu is opened on the page as it is, once all of it is known
    let (mut pop, mut pop_at, mut pop_sub, mut pop_chosen) = (None, None, None, None);
    while let Some(k) = it.next() {
        let mut v = || it.next().unwrap_or_else(|| usage());
        let number = |s: &str| s.parse::<f32>().unwrap_or_else(|_| usage());
        match k.as_str() {
            "--bench" => a.bench = true,
            "--stats" => a.stats = true,
            "--night" => app.night = true,
            "--reduced" => app.anim.reduced = true,
            "--no-tuner" => app.tuner = false,
            "--no-glass" => glass = Some(false),
            "--velvet" => velvet = Some(true),
            "--compare" => app.compare = true,
            "--naming" => {
                app.ui.naming = Some(app::Name { what: app::Naming::SaveAs, text: v(), marked: false });
                app.focus = "pname".into();
            }
            "--away" => app.ui.panel_away = true,
            "--mode" => match v().as_str() {
                "on" => app.ui.mode.force(false),
                "held" => app.ui.mode.force(true),
                _ => usage(),
            },
            "--card" => {
                let s = v();
                let thing = if s == "surface" { None } else { Some(s.as_str()) };
                things::open(&mut app, thing, (400.0, 620.0));
            }
            "--state" => {
                let n = number(&v()) as usize;
                if let Some(c) = app.ui.card.as_mut() {
                    c.state = n;
                }
            }
            "--more" => {
                if let Some(c) = app.ui.card.as_mut() {
                    c.more = true;
                }
            }
            "--from" => {
                let s = v();
                let (x, y) = s.split_once(',').unwrap_or_else(|| usage());
                pop_at = Some((number(x), number(y)));
                if let Some(c) = app.ui.card.as_mut() {
                    c.from = (number(x), number(y));
                }
            }
            "--menu" => pop = Some(v()),
            "--sub" => pop_sub = Some(number(&v()) as usize),
            "--in-place" => app.ui.in_place = true,
            "--chosen" => pop_chosen = Some(number(&v()) as usize),
            "--menu-entries" => app.ui.more_entries = number(&v()) as usize,
            "--shutting" => {
                app.ui.shutting = v().split(',').map(|g| settings::GROUPS.iter().find(|x| x.id == g).unwrap_or_else(|| usage()).id).collect();
            }
            "--progress" => app.ui.progress = Some(number(&v())),
            "--measure" => r.measure = true,
            "--no-text" => app.no_text = true,
            "--speed" => {
                let p = v();
                let p: Vec<&str> = p.split(',').collect();
                if p.len() != 4 {
                    usage();
                }
                r.speed = Some((p[0].into(), number(p[1]) as usize, number(p[2]) as usize, p[3].into()));
            }
            "--measure-menus" => r.measure_menus = true,
            "--shimmer" => r.shimmer = true,
            "--gpu" => r.gpu = true,
            "--at" => r.at = true,
            "--accents" => r.accents = true,
            "--shot" => r.shot = Some(v()),
            "--where" => r.wanted.push(v()),
            "--presets" => _ = v(),
            "--hover" => app.hover = Some(v()),
            "--press" => app.pressed = Some(v()),
            "--tilt" => r.tilt = number(&v()),
            "--set" => {
                let n = number(&v()) as usize;
                app.pick_nth(n.checked_sub(1).unwrap_or_else(|| usage()));
            }
            "--accent" => {
                let s = v();
                app.accent = colour::ACCENTS.iter().position(|c| c.0 == s).unwrap_or_else(|| usage());
            }
            "--view" => match v().as_str() {
                "settings" => app.set_view(View::Settings),
                "board" => app.set_view(View::Board),
                "desk" => app.set_view(View::Desk),
                _ => usage(),
            },
            "--way" => {
                let s = v();
                app.ui.way = Way::ALL.into_iter().find(|w| w.name() == s).unwrap_or_else(|| usage());
            }
            "--open" => {
                app.ui.open = v().split(',').map(|g| settings::GROUPS.iter().find(|x| x.id == g).unwrap_or_else(|| usage()).id).collect();
            }
            "--search" => {
                app.ui.query = v();
                app.focus = "search".into();
            }
            "--focus" => {
                app.focus = v();
                app.ui.reveal = true;
            }
            "--scroll" => app.ui.scroll = number(&v()) as usize,
            "--role" => {
                let s = v();
                app.role = board::role_of(&format!("name.{s}")).unwrap_or_else(|| usage());
            }
            "--over" => {
                let s = v();
                let (key, value) = s.split_once('=').unwrap_or_else(|| usage());
                let o = sets::Over::ALL.into_iter().find(|o| o.key() == key).unwrap_or_else(|| usage());
                app.over(o, number(value));
            }
            "--num" => {
                let s = v();
                let (name, value) = s.split_once('=').unwrap_or_else(|| usage());
                let (section, key) = name.split_once('.').unwrap_or_else(|| usage());
                app.tune(section, key, number(value));
            }
            "--look" => {
                let s = v();
                let p: Vec<f32> = s.split(',').map(number).collect();
                if p.len() != 3 {
                    usage();
                }
                r.look = Some((p[0], p[1], p[2]));
            }
            "--win" => {
                let s = v();
                let (w, h) = s.split_once('x').unwrap_or_else(|| usage());
                a.win = (w.parse().unwrap_or_else(|_| usage()), h.parse().unwrap_or_else(|_| usage()));
                app.win = (a.win.0 as f32, a.win.1 as f32);
                app.fullscreen = false;
            }
            _ => usage(),
        }
    }
    if glass.is_some() || velvet.is_some() {
        app.force_materials(glass.unwrap_or_else(|| app.glass()), velvet.unwrap_or_else(|| app.velvet()));
    }
    if let Some(id) = pop {
        // the thing's place is known from a frame
        render::Renderer::frame(&mut app);
        menu::open(&mut app, Some(id.as_str()).filter(|&id| id != "surface"), pop_at);
        // the submenu of an entry of the menu's own level
        if let Some(i) = pop_sub {
            menu::take(&mut app, i);
        }
        if let Some(i) = pop_chosen {
            menu::choose(&mut app, i);
        }
        // past its opening movement
        render::Renderer::frame(&mut app);
        app.step(1.0);
    }
    (a, r, app)
}

fn main() {
    let start = std::time::Instant::now();
    let (a, rest, mut app) = args();
    if rest.accents {
        measure::accents();
        return;
    }
    if !rest.wanted.is_empty() {
        render::Renderer::frame(&mut app);
        for what in &rest.wanted {
            match measure::seen(&app, what) {
                Some((x, y)) => println!("{} {}", x.round(), y.round()),
                None => {
                    eprintln!("no such thing: {what}");
                    std::process::exit(2);
                }
            }
        }
        return;
    }
    if rest.speed.is_none() && rest.shot.is_none() && !rest.measure && !rest.measure_menus && !rest.shimmer && !rest.gpu {
        window::run(a, app, start);
        return;
    }
    // pictures without a window
    if let Some((x, y, k)) = rest.look {
        app.camera.look = Some((x, y));
        app.camera.go(rest.tilt, k, 0.0);
        app.mix = 1.0;
    } else if rest.tilt != 0.0 {
        app.camera.go(rest.tilt, camera::LEAN.1, 0.0);
        app.mix = 1.0;
    }
    if let Some((case, frames, warm, out)) = &rest.speed {
        bench::run(&mut app, case, (*frames, *warm), out, rest.shot.as_deref());
        return;
    }
    let instance = render::instance(None);
    let (_, device, queue) = render::device(&instance, None);
    let mut renderer = render::Renderer::new(device, queue, wgpu::TextureFormat::Rgba8Unorm);
    if rest.measure_menus {
        measure::menu_report(&mut app, &mut renderer, rest.at);
        return;
    }
    if rest.measure {
        measure::report(&mut app, &mut renderer, rest.at);
        return;
    }
    if rest.gpu {
        measure::gpu(&mut app, &mut renderer);
        return;
    }
    if rest.shimmer {
        measure::shimmer(&mut app, &mut renderer);
        return;
    }
    let path = rest.shot.unwrap_or_default();
    let (frame, rgb) = renderer.shot(&mut app);
    let (w, h) = a.win;
    let mut png = png::Encoder::new(std::io::BufWriter::new(std::fs::File::create(&path).expect("cannot write the picture")), w, h);
    png.set_color(png::ColorType::Rgb);
    png.set_depth(png::BitDepth::Eight);
    png.write_header().and_then(|mut p| p.write_image_data(&rgb)).expect("cannot write the picture");
    println!("{path}: {} quads, {} vertices, {} elements", frame.inks.len(), frame.mesh.verts.len(), frame.sheets.iter().map(|s| s.elems.len()).sum::<usize>());
}
