mod app;
mod atlas;
mod camera;
mod curves;
mod input;
mod measure;
mod page;
mod render;
mod scene;
mod text;
mod trials;
mod window;

use app::{App, Controls, Light, Neon};

#[derive(Clone)]
pub struct Args {
    pub bench: bool,
    pub stats: bool,
    shot: Option<String>,
    measure: bool,
    sizes: bool,
    /// Things whose window position is wanted.
    wanted: Vec<String>,
    angle: f32,
    light: Light,
    neon: Neon,
    night: bool,
    place: f32,
    count: usize,
    controls: Controls,
    trial: Option<trials::Kind>,
    frozen: bool,
    probe_bottom: bool,
    eye: f32,
    tilt: f32,
    zoom: f32,
    pub win: (u32, u32),
}

const USAGE: &str = "lean-proto [--angle DEG] [--light between|true|evened] [--neon off|white|accent] [--night] [--pos left|middle|right]
           [--consoles 1|2|4|6] [--controls both|dial|slider] [--frozen] [--eye PX] [--win WxH] [--stats] [--bench]
           offscreen: --shot FILE.png [--measure] [--probe-bottom] [--trial set|read] [--tilt DEG] [--zoom K] | --sizes
           | --where \"mute I|key K|done|strip I|knob I VALUE|dial I VALUE RADIUS\" (repeatable)";

fn usage() -> ! {
    eprintln!("{USAGE}");
    std::process::exit(2);
}

fn args() -> Args {
    let mut a = Args { bench: false, stats: false, shot: None, measure: false, sizes: false, wanted: Vec::new(), angle: 30.0, light: Light::Between, neon: Neon::Off, night: false, place: 0.0, count: 1, controls: Controls::Both, trial: None, frozen: false, probe_bottom: false, eye: 2500.0, tilt: 0.0, zoom: 1.0, win: (1920, 1080) };
    let mut it = std::env::args().skip(1);
    while let Some(k) = it.next() {
        let mut v = || it.next().unwrap_or_else(|| usage());
        let number = |s: String| s.parse::<f32>().unwrap_or_else(|_| usage());
        match k.as_str() {
            "--bench" => a.bench = true,
            "--stats" => a.stats = true,
            "--night" => a.night = true,
            "--frozen" => a.frozen = true,
            "--measure" => a.measure = true,
            "--sizes" => a.sizes = true,
            "--probe-bottom" => a.probe_bottom = true,
            "--shot" => a.shot = Some(v()),
            "--where" => a.wanted.push(v()),
            "--angle" => a.angle = number(v()).clamp(0.0, 44.0),
            "--eye" => a.eye = number(v()).max(800.0),
            "--tilt" => a.tilt = number(v()),
            "--zoom" => a.zoom = number(v()),
            "--light" => {
                let s = v();
                a.light = Light::ALL.into_iter().find(|l| l.name() == s).unwrap_or_else(|| usage());
            }
            "--neon" => {
                let s = v();
                a.neon = Neon::ALL.into_iter().find(|n| n.name() == s).unwrap_or_else(|| usage());
            }
            "--pos" => {
                a.place = match v().as_str() {
                    "left" => -1.0,
                    "middle" => 0.0,
                    "right" => 1.0,
                    _ => usage(),
                }
            }
            "--consoles" => {
                let n = number(v());
                a.count = app::COUNTS.into_iter().find(|&c| c as f32 == n).unwrap_or_else(|| usage());
            }
            "--controls" => {
                a.controls = match v().as_str() {
                    "both" => Controls::Both,
                    "dial" => Controls::Dial,
                    "slider" => Controls::Slider,
                    _ => usage(),
                }
            }
            "--trial" => {
                a.trial = Some(match v().as_str() {
                    "set" => trials::Kind::Set,
                    "read" => trials::Kind::Read,
                    _ => usage(),
                })
            }
            "--win" => {
                let s = v();
                let (w, h) = s.split_once('x').unwrap_or_else(|| usage());
                a.win = (w.parse().unwrap_or_else(|_| usage()), h.parse().unwrap_or_else(|_| usage()));
            }
            _ => usage(),
        }
    }
    a
}

pub fn app(a: &Args) -> App {
    let mut app = App::new((a.win.0 as f32, a.win.1 as f32));
    (app.angle, app.light, app.neon, app.night, app.count, app.controls, app.frozen, app.probe_bottom) = (a.angle, a.light, a.neon, a.night, a.count, a.controls, a.frozen, a.probe_bottom);
    app.camera.eye = a.eye;
    app.place(a.place);
    app
}

fn main() {
    let start = std::time::Instant::now();
    let a = args();
    if a.sizes {
        measure::sizes(&mut app(&a));
        return;
    }
    if !a.wanted.is_empty() {
        let mut app = app(&a);
        app.camera.go(a.tilt, a.zoom, 0.0);
        app.step(0.0);
        for what in &a.wanted {
            match measure::seen(&app, what) {
                Some((x, y)) => println!("{} {}", x.round(), y.round()),
                None => usage(),
            }
        }
        return;
    }
    let Some(path) = a.shot.clone() else {
        window::run(a, start);
        return;
    };
    // one picture, without a window
    let mut app = app(&a);
    if a.tilt != 0.0 || a.zoom != 1.0 {
        app.camera.go(a.tilt, a.zoom, 0.0);
        app.step(0.0);
        app.mix = 1.0;
    }
    if let Some(kind) = a.trial {
        app.start_trial(kind);
    }
    let instance = render::instance(None);
    let (_, device, queue) = render::device(&instance, None);
    let (frame, rgb) = render::Renderer::new(device, queue, wgpu::TextureFormat::Rgba8Unorm).shot(&mut app);
    let (w, h) = a.win;
    let mut png = png::Encoder::new(std::io::BufWriter::new(std::fs::File::create(&path).expect("cannot write the picture")), w, h);
    png.set_color(png::ColorType::Rgb);
    png.set_depth(png::BitDepth::Eight);
    png.write_header().and_then(|mut p| p.write_image_data(&rgb)).expect("cannot write the picture");
    println!("{path}: {} quads, {} vertices, {} elements", frame.inks.len(), frame.verts.len(), frame.elems.len());
    if a.measure {
        measure::contrast(&app, &frame, &rgb);
    }
}
