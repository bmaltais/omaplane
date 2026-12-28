mod app;
mod atlas;
mod camera;
mod curves;
mod data;
mod field;
mod input;
mod list;
mod page;
mod reference;
mod render;
mod text;
mod window;

use app::App;

#[derive(Clone)]
pub struct Args {
    pub fake: bool,
    pub freeze: bool,
    pub bench: bool,
    pub stats: bool,
    pub shot: Option<String>,
    pub mode: usize,
    pub size: f32,
    pub night: bool,
    pub family: usize,
    pub snap: bool,
    pub tilt: f32,
    pub zoom: f32,
    pub scroll: f32,
    pub filter: String,
    pub preedit: String,
    pub focus_field: bool,
    pub anim_ms: Option<u32>,
    pub back: bool,
    pub win: (u32, u32),
    pub gamma: Option<f32>,
    pub reference: Option<String>,
}

const USAGE: &str = "text-proto [--fake] [--freeze] [--mode 1|2|3] [--size 11|12|13|15] [--night] [--font adwaita|liberation]
           [--filter TEXT] [--stats] [--bench] [--win WxH]
           offscreen: --reference FILE.html | --shot FILE.png [--tilt DEG] [--zoom K] [--scroll PX] [--anim-ms N [--back]] [--no-snap] [--gamma G]";

fn args() -> Args {
    let mut a = Args { fake: false, freeze: false, bench: false, stats: false, shot: None, mode: 0, size: 13.0, night: false, family: 0, snap: true, tilt: 0.0, zoom: 1.0, scroll: 0.0, filter: String::new(), preedit: String::new(), focus_field: false, anim_ms: None, back: false, win: (1920, 1080), gamma: None, reference: None };
    let mut it = std::env::args().skip(1);
    while let Some(k) = it.next() {
        let mut v = || it.next().unwrap_or_else(|| panic!("{k} needs a value"));
        match k.as_str() {
            "--fake" => a.fake = true,
            "--freeze" => a.freeze = true,
            "--bench" => a.bench = true,
            "--stats" => a.stats = true,
            "--night" => a.night = true,
            "--no-snap" => a.snap = false,
            "--focus-field" => a.focus_field = true,
            "--shot" => a.shot = Some(v()),
            "--mode" => a.mode = v().parse::<usize>().unwrap().clamp(1, 3) - 1,
            "--size" => a.size = v().parse().unwrap(),
            "--font" => a.family = usize::from(v() == "liberation"),
            "--filter" => a.filter = v(),
            "--preedit" => a.preedit = v(),
            "--tilt" => a.tilt = v().parse().unwrap(),
            "--zoom" => a.zoom = v().parse().unwrap(),
            "--scroll" => a.scroll = v().parse().unwrap(),
            "--anim-ms" => a.anim_ms = Some(v().parse().unwrap()),
            "--reference" => a.reference = Some(v()),
            "--back" => a.back = true,
            "--gamma" => a.gamma = Some(v().parse().unwrap()),
            "--win" => {
                let s = v();
                let (w, h) = s.split_once('x').expect("--win WxH");
                a.win = (w.parse().unwrap(), h.parse().unwrap());
            }
            _ => {
                eprintln!("{USAGE}");
                std::process::exit(2);
            }
        }
    }
    a
}

pub fn app(a: &Args) -> App {
    let mut app = App::new((a.win.0 as f32, a.win.1 as f32), a.size);
    app.mode = a.mode;
    app.night = a.night;
    app.snap = a.snap;
    app.paused = a.freeze;
    if let Some(g) = a.gamma {
        app.gamma = [g, g];
    }
    if a.family != 0 {
        app.set_family(a.family);
    }
    app
}

fn main() {
    let start = std::time::Instant::now();
    let a = args();
    if let Some(path) = &a.reference {
        reference::write(&mut app(&a), path);
        return;
    }
    let Some(path) = a.shot.clone() else {
        window::run(a, start);
        return;
    };
    // one picture, without a window
    let mut app = app(&a);
    app.set_rows(if a.fake { data::fake(0) } else { data::Proc::default().sample() });
    if a.focus_field {
        app.focus = app::Focus::Field;
    }
    if !a.filter.is_empty() {
        app.focus = app::Focus::Field;
        app.field.drive(&mut app.text, |d| d.insert_or_replace_selection(&a.filter));
        app.list.filter(&a.filter);
    }
    if !a.preedit.is_empty() {
        app.focus = app::Focus::Field;
        input::ime(&mut app, winit::event::Ime::Preedit(a.preedit.clone(), Some((a.preedit.len(), a.preedit.len()))));
    }
    app.list.scroll_by(a.scroll, false);
    app.camera = camera::Camera::new(a.tilt, a.zoom);
    if app.mode == 2 && !app.camera.at_rest() {
        app.mix = 1.0;
    }
    if let Some(ms) = a.anim_ms {
        // the lean key, then this long, in steps of a 60 Hz frame; --back: from the leaned view to rest
        if a.back {
            app.lean();
            app.step(10.0);
            app.mix = if app.mode == 2 { 1.0 } else { 0.0 };
        }
        app.lean();
        let mut left = ms as f32 / 1000.0;
        while left > 1e-4 {
            let dt = left.min(1.0 / 60.0);
            app.step(dt);
            left -= dt;
        }
        println!("tilt {:.2} zoom {:.3} mix {:.2}", app.camera.tilt, app.camera.zoom, app.mix);
    }
    let instance = render::instance(None);
    let (_, device, queue) = render::device(&instance, None);
    render::Renderer::new(device, queue, wgpu::TextureFormat::Rgba8Unorm).shot(&mut app, &path);
}
