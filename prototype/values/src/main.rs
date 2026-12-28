mod anim;
mod app;
mod atlas;
mod board;
mod body;
mod camera;
mod colour;
mod curves;
mod desk;
mod input;
mod measure;
mod page;
mod render;
mod scene;
mod sets;
mod text;
mod tuner;
mod window;

use app::{App, View};
use std::path::PathBuf;

#[derive(Clone)]
pub struct Args {
    pub bench: bool,
    pub stats: bool,
    pub win: (u32, u32),
}

const USAGE: &str = "values-proto [--set 1-4] [--night] [--accent NAME] [--view board|desk] [--no-tuner] [--no-glass] [--velvet] [--role ROLE]
    [--over NAME=V] [--num SECTION.KEY=V] [--reduced] [--win WxH] [--mine FILE] [--stats] [--bench]
    offscreen: --shot FILE.png [--look X,Y,ZOOM] [--tilt DEG] [--hover ID] [--press ID] | --measure [--at] | --shimmer | --gpu
             | --accents | --where ID[@X] (repeatable)";

fn usage() -> ! {
    eprintln!("{USAGE}");
    std::process::exit(2);
}

#[derive(Default)]
struct Rest {
    shot: Option<String>,
    measure: bool,
    shimmer: bool,
    gpu: bool,
    at: bool,
    accents: bool,
    wanted: Vec<String>,
    look: Option<(f32, f32, f32)>,
    tilt: f32,
}

fn args() -> (Args, Rest, App) {
    let mut a = Args { bench: false, stats: false, win: (1920, 1080) };
    let mut r = Rest::default();
    let list: Vec<String> = std::env::args().skip(1).collect();
    let mine = list.iter().position(|k| k == "--mine").and_then(|i| list.get(i + 1)).map_or_else(|| sets::shipped().join("mine.toml"), PathBuf::from);
    let mut app = App::new((1920.0, 1080.0), mine).unwrap_or_else(|e| {
        eprintln!("{e}");
        std::process::exit(1);
    });
    let mut it = list.into_iter();
    while let Some(k) = it.next() {
        let mut v = || it.next().unwrap_or_else(|| usage());
        let number = |s: &str| s.parse::<f32>().unwrap_or_else(|_| usage());
        match k.as_str() {
            "--bench" => a.bench = true,
            "--stats" => a.stats = true,
            "--night" => app.night = true,
            "--reduced" => app.anim.reduced = true,
            "--no-tuner" => app.tuner = false,
            "--no-glass" => app.glass = false,
            "--velvet" => app.velvet = true,
            "--measure" => r.measure = true,
            "--shimmer" => r.shimmer = true,
            "--gpu" => r.gpu = true,
            "--at" => r.at = true,
            "--accents" => r.accents = true,
            "--shot" => r.shot = Some(v()),
            "--where" => r.wanted.push(v()),
            "--mine" => _ = v(),
            "--hover" => app.hover = Some(v()),
            "--press" => app.pressed = Some(v()),
            "--tilt" => r.tilt = number(&v()),
            "--set" => {
                let n = number(&v()) as usize;
                if n < 1 || n > app.sets.len() {
                    usage();
                }
                app.cur = n - 1;
            }
            "--accent" => {
                let s = v();
                app.accent = colour::ACCENTS.iter().position(|c| c.0 == s).unwrap_or_else(|| usage());
            }
            "--view" => match v().as_str() {
                "board" => app.set_view(View::Board),
                "desk" => app.set_view(View::Desk),
                _ => usage(),
            },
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
    if rest.shot.is_none() && !rest.measure && !rest.shimmer && !rest.gpu {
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
    let instance = render::instance(None);
    let (_, device, queue) = render::device(&instance, None);
    let mut renderer = render::Renderer::new(device, queue, wgpu::TextureFormat::Rgba8Unorm);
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
