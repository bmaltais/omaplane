//! The window: draws only when something changed. Also the measurements (`--bench`).
use crate::app::{App, Focus, MODES};
use crate::input::{self, Pointer};
use crate::list::Row;
use crate::render::{self, Renderer};
use crate::{Args, data};
use std::sync::Arc;
use std::time::{Duration, Instant};
use winit::application::ApplicationHandler;
use winit::event::{ElementState, MouseButton, StartCause, WindowEvent};
use winit::event_loop::{ActiveEventLoop, ControlFlow, EventLoop};
use winit::window::{CursorIcon, ImePurpose, Window, WindowId};

struct Update {
    rows: Vec<Row>,
    /// Time the sample took, off the main thread.
    took: Duration,
}

struct Gpu {
    window: Arc<Window>,
    surface: wgpu::Surface<'static>,
    config: wgpu::SurfaceConfiguration,
    renderer: Renderer,
    queries: Option<(wgpu::QuerySet, wgpu::Buffer, wgpu::Buffer)>,
}

struct Page {
    args: Args,
    start: Instant,
    app: App,
    pointer: Pointer,
    gpu: Option<Gpu>,
    /// Time of the last frame of a running animation.
    last: Option<Instant>,
    ime: bool,
    frames: u64,
    stats: Instant,
    logged: String,
    /// When the caret next changes.
    blink: Option<Instant>,
    bench: Option<Bench>,
}

pub fn run(args: Args, start: Instant) {
    let events = EventLoop::<Update>::with_user_event().build().expect("no display");
    let proxy = events.create_proxy();
    let (fake, freeze) = (args.fake, args.freeze);
    std::thread::spawn(move || {
        let mut proc = data::Proc::default();
        for tick in 0.. {
            let t = Instant::now();
            let rows = if fake { data::fake(tick) } else { proc.sample() };
            if proxy.send_event(Update { rows, took: t.elapsed() }).is_err() || freeze {
                break;
            }
            std::thread::sleep(Duration::from_secs(1));
        }
    });
    let mut app = crate::app(&args);
    if args.focus_field {
        app.focus = Focus::Field;
    }
    let bench = args.bench.then(Bench::new);
    println!("{KEYS}");
    let mut page = Page { args, start, app, pointer: Pointer::default(), gpu: None, last: None, ime: false, frames: 0, stats: Instant::now(), logged: String::new(), blink: None, bench };
    events.run_app(&mut page).expect("event loop");
}

pub const KEYS: &str = "keys (list focused)
  1 2 3            text mode: atlas, curves, mixed      (F1 F2 F3 anywhere)
  4 5 6 7          row text 11, 12, 13, 15 px           (F5-F8)
  N night (F9)     F font: Adwaita / Liberation (F4)    X x-height snap of curves    P freeze values
  Space            lean to 30 deg and 50 % and back     (F10)
  I K tilt         O L zoom         0 rest              (Ctrl+Up/Down, Ctrl + -, Ctrl 0 anywhere)
  G                lean 30 deg without zooming out
  Up Down PgUp PgDn Home End   move the selection
  / or click       filter field     Tab focus     Esc back to the list, again: clear the filter
  in the field     Ctrl+A C X V, shift and ctrl with arrows";

impl Page {
    fn redraw(&self) {
        if let Some(g) = &self.gpu {
            g.window.request_redraw();
        }
    }

    fn draw(&mut self, event_loop: &ActiveEventLoop) {
        let Some(g) = &mut self.gpu else { return };
        let surface = match g.surface.get_current_texture() {
            wgpu::CurrentSurfaceTexture::Success(t) | wgpu::CurrentSurfaceTexture::Suboptimal(t) => t,
            wgpu::CurrentSurfaceTexture::Outdated | wgpu::CurrentSurfaceTexture::Lost => {
                g.surface.configure(&g.renderer.device, &g.config);
                g.window.request_redraw();
                return;
            }
            _ => return,
        };
        let t = Instant::now();
        let dt = self.last.map_or(1.0 / 60.0, |l| (t - l).as_secs_f32().min(0.05));
        self.app.step(dt);
        let frame = Renderer::frame(&mut self.app);
        let device = g.renderer.device.clone();
        let mut e = device.create_command_encoder(&Default::default());
        let queries = g.queries.as_ref().filter(|_| self.bench.is_some());
        let view = surface.texture.create_view(&Default::default());
        g.renderer.draw(&mut self.app, &frame, &view, (g.config.width, g.config.height), &mut e, queries.map(|q| &q.0));
        if let Some((set, resolve, read)) = queries {
            e.resolve_query_set(set, 0..2, resolve, 0);
            e.copy_buffer_to_buffer(resolve, 0, read, 0, 16);
        }
        g.renderer.queue.submit([e.finish()]);
        let cpu = t.elapsed().as_secs_f64() * 1e3;
        g.window.pre_present_notify();
        g.renderer.queue.present(surface);
        if self.frames == 0 {
            println!("first frame presented {:.0} ms after start", self.start.elapsed().as_secs_f64() * 1e3);
        }
        self.frames += 1;
        if let (Some(b), Some((_, _, read))) = (&mut self.bench, queries) {
            read.slice(..).map_async(wgpu::MapMode::Read, |r| r.unwrap());
            device.poll(wgpu::PollType::wait_indefinitely()).unwrap();
            let gpu = {
                let data = read.slice(..).get_mapped_range().unwrap();
                let at = |i: usize| u64::from_le_bytes(data[i * 8..i * 8 + 8].try_into().unwrap());
                at(1).saturating_sub(at(0)) as f64 * g.renderer.queue.get_timestamp_period() as f64 * 1e-6
            };
            read.unmap();
            b.frame(gpu, cpu);
        }
        // where the input method should put its candidates: under the field
        if self.app.focus == Focus::Field {
            let f = crate::page::geometry(self.app.win, self.app.row_h()).field;
            let a = self.app.field.editor.ime_cursor_area();
            g.window.set_ime_cursor_area(winit::dpi::PhysicalPosition::new(f.x as f64 + 10.0 + a.x0 - self.app.field.scroll as f64, f.y as f64), winit::dpi::PhysicalSize::new((a.x1 - a.x0).max(2.0), f.h as f64));
        }
        if self.app.moving() {
            self.last = Some(t);
            g.window.request_redraw();
        } else {
            self.last = None;
        }
        self.drive_bench(event_loop);
    }

    fn after_input(&mut self, changed: bool) {
        let Some(g) = &self.gpu else { return };
        let ime = self.app.focus == Focus::Field;
        if ime != self.ime {
            self.ime = ime;
            g.window.set_ime_allowed(ime);
            g.window.set_ime_purpose(ImePurpose::Normal);
        }
        if changed {
            g.window.request_redraw();
        }
        // for the checks in headless sway: what the input did
        if changed && self.args.stats {
            let state = format!("field {:?}: {} of {} shown, selected {:?}, mode {}, scroll {:.0}", self.app.field.text(), self.app.list.shown.len(), self.app.list.rows.len(), self.app.list.selected, self.app.mode + 1, self.app.list.target);
            if state != self.logged {
                println!("{state}");
                self.logged = state;
            }
        }
    }

    fn drive_bench(&mut self, event_loop: &ActiveEventLoop) {
        let Some(b) = &mut self.bench else { return };
        match b.phase {
            Phase::Scroll => {
                let (at, max) = (self.app.list.scroll, self.app.list.max_scroll());
                if at + 7.0 >= max {
                    b.direction = -1.0;
                } else if at <= 7.0 {
                    b.direction = 1.0;
                }
                self.app.list.scroll_by(7.0 * b.direction, false);
            }
            Phase::Tilt => {
                if !self.app.camera.moving() {
                    self.app.lean();
                }
            }
            _ => return,
        }
        if b.gpu.len() < 300 {
            self.redraw();
            return;
        }
        // the phase is full: report, and go on
        b.report(MODES[self.app.mode]);
        self.app.camera = crate::camera::Camera::new(0.0, 1.0);
        self.app.list.scroll_by(-1e9, false);
        self.app.mix = 0.0;
        if b.phase == Phase::Scroll {
            b.phase = Phase::Tilt;
        } else if self.app.mode < 2 {
            self.app.mode += 1;
            b.phase = Phase::Update;
        } else {
            event_loop.exit();
            return;
        }
        self.redraw();
    }
}

impl ApplicationHandler<Update> for Page {
    fn resumed(&mut self, event_loop: &ActiveEventLoop) {
        if self.gpu.is_some() {
            return;
        }
        let attrs = Window::default_attributes().with_title("omaplane text prototype").with_inner_size(winit::dpi::PhysicalSize::new(self.args.win.0, self.args.win.1));
        let window = Arc::new(event_loop.create_window(attrs).expect("no window"));
        let instance = render::instance(Some(Box::new(event_loop.owned_display_handle())));
        let surface = instance.create_surface(window.clone()).expect("no surface");
        let (adapter, device, queue) = render::device(&instance, Some(&surface));
        let caps = surface.get_capabilities(&adapter);
        // an encoded (non-sRGB) format: the shaders write sRGB values and blend in them
        let format = *caps.formats.iter().find(|f| matches!(f, wgpu::TextureFormat::Bgra8Unorm | wgpu::TextureFormat::Rgba8Unorm)).expect("no 8 bit Unorm surface");
        let size = window.inner_size();
        let mut config = surface.get_default_config(&adapter, size.width.max(1), size.height.max(1)).expect("surface not supported");
        config.format = format;
        config.present_mode = wgpu::PresentMode::Fifo;
        config.desired_maximum_frame_latency = 1;
        config.alpha_mode = wgpu::CompositeAlphaMode::Opaque;
        surface.configure(&device, &config);
        let queries = device.features().contains(wgpu::Features::TIMESTAMP_QUERY).then(|| {
            let buffer = |usage| device.create_buffer(&wgpu::BufferDescriptor { label: None, size: 16, usage, mapped_at_creation: false });
            (
                device.create_query_set(&wgpu::QuerySetDescriptor { label: None, ty: wgpu::QueryType::Timestamp, count: 2 }),
                buffer(wgpu::BufferUsages::QUERY_RESOLVE | wgpu::BufferUsages::COPY_SRC),
                buffer(wgpu::BufferUsages::COPY_DST | wgpu::BufferUsages::MAP_READ),
            )
        });
        if self.args.bench {
            println!("adapter: {}, {:?}, window {}x{} scale {}", adapter.get_info().name, format, size.width, size.height, window.scale_factor());
        }
        self.app.win = (config.width as f32, config.height as f32);
        self.app.relayout();
        window.set_ime_allowed(self.app.focus == Focus::Field);
        self.ime = self.app.focus == Focus::Field;
        self.gpu = Some(Gpu { window, surface, config, renderer: Renderer::new(device, queue, format), queries });
    }

    fn user_event(&mut self, _: &ActiveEventLoop, u: Update) {
        if self.app.paused && !self.app.list.rows.is_empty() {
            return;
        }
        let first = self.app.list.rows.is_empty();
        let t = Instant::now();
        self.app.set_rows(u.rows);
        if first && !self.args.filter.is_empty() {
            let q = self.args.filter.clone();
            self.app.field.drive(&mut self.app.text, |d| d.insert_or_replace_selection(&q));
            self.app.list.filter(&q);
        }
        if let Some(b) = &mut self.bench {
            b.update(u.took, t.elapsed());
        }
        self.redraw();
    }

    fn window_event(&mut self, event_loop: &ActiveEventLoop, _: WindowId, event: WindowEvent) {
        let changed = match event {
            WindowEvent::CloseRequested => return event_loop.exit(),
            WindowEvent::RedrawRequested => {
                // nothing to show before the first sample
                if !self.app.list.rows.is_empty() {
                    self.draw(event_loop);
                }
                return;
            }
            WindowEvent::Resized(s) => {
                let Some(g) = &mut self.gpu else { return };
                (g.config.width, g.config.height) = (s.width.max(1), s.height.max(1));
                g.surface.configure(&g.renderer.device, &g.config);
                self.app.win = (g.config.width as f32, g.config.height as f32);
                self.app.relayout();
                true
            }
            WindowEvent::ModifiersChanged(m) => {
                self.pointer.mods = m.state();
                false
            }
            WindowEvent::KeyboardInput { event, is_synthetic: false, .. } => input::key(&mut self.app, &self.pointer, &event),
            WindowEvent::Ime(e) => input::ime(&mut self.app, e),
            WindowEvent::CursorMoved { position, .. } => {
                let changed = input::motion(&mut self.app, &mut self.pointer, (position.x as f32, position.y as f32));
                if let Some(g) = &self.gpu {
                    g.window.set_cursor(if input::over_text(&self.app, &self.pointer) { CursorIcon::Text } else { CursorIcon::Default });
                }
                changed
            }
            WindowEvent::CursorLeft { .. } => self.app.list.hover.take().is_some(),
            WindowEvent::MouseInput { state, button: MouseButton::Left, .. } => input::press(&mut self.app, &mut self.pointer, state == ElementState::Pressed),
            WindowEvent::MouseWheel { delta, .. } => input::wheel(&mut self.app, delta),
            _ => false,
        };
        self.after_input(changed);
    }

    fn new_events(&mut self, _: &ActiveEventLoop, cause: StartCause) {
        // a caret blink is one frame; other wake-ups draw nothing
        if matches!(cause, StartCause::ResumeTimeReached { .. }) && self.blink.is_some_and(|t| Instant::now() >= t) {
            self.blink = None;
            self.redraw();
        }
    }

    fn about_to_wait(&mut self, event_loop: &ActiveEventLoop) {
        if self.blink.is_none() {
            self.blink = (self.app.focus == Focus::Field).then(|| self.app.field.next_blink()).flatten();
        }
        let mut wake = self.blink;
        if self.args.stats {
            let at = self.stats + Duration::from_secs(10);
            if Instant::now() >= at {
                println!("presented {} frames since start, {:.0} s", self.frames, self.start.elapsed().as_secs_f32());
                self.stats = Instant::now();
            }
            wake = Some(wake.map_or(at, |w| w.min(self.stats + Duration::from_secs(10))));
        }
        event_loop.set_control_flow(wake.map_or(ControlFlow::Wait, ControlFlow::WaitUntil));
        if self.bench.as_mut().is_some_and(|b| b.rest_over()) {
            println!("at rest: {} frames presented in 10 s", self.frames - self.bench.as_ref().unwrap().rest_from);
            self.bench.as_mut().unwrap().phase = Phase::Update;
            self.redraw();
        }
        if let Some(b) = &mut self.bench {
            if b.phase == Phase::Warm && self.frames > 0 && b.since.elapsed() > Duration::from_secs(3) {
                (b.phase, b.since, b.rest_from) = (Phase::Rest, Instant::now(), self.frames);
            }
            if b.phase == Phase::Update && b.gpu.len() >= b.updates {
                b.report(MODES[self.app.mode]);
                b.phase = Phase::Scroll;
                self.redraw();
            }
        }
    }
}

#[derive(Clone, Copy, PartialEq, Debug)]
enum Phase {
    Warm,
    Rest,
    Update,
    Scroll,
    Tilt,
}

struct Bench {
    phase: Phase,
    since: Instant,
    rest_from: u64,
    updates: usize,
    gpu: Vec<f64>,
    cpu: Vec<f64>,
    sample: Vec<f64>,
    apply: f64,
    direction: f32,
}

impl Bench {
    fn new() -> Bench {
        Bench { phase: Phase::Warm, since: Instant::now(), rest_from: 0, updates: 10, gpu: Vec::new(), cpu: Vec::new(), sample: Vec::new(), apply: 0.0, direction: 1.0 }
    }
    fn update(&mut self, took: Duration, apply: Duration) {
        self.sample.push(took.as_secs_f64() * 1e3);
        self.apply = apply.as_secs_f64() * 1e3;
    }
    fn rest_over(&mut self) -> bool {
        // the loop wakes with each update, so this is seen within a second
        self.phase == Phase::Rest && self.since.elapsed() >= Duration::from_secs(10)
    }
    fn frame(&mut self, gpu: f64, cpu: f64) {
        if matches!(self.phase, Phase::Warm | Phase::Rest) {
            return;
        }
        self.gpu.push(gpu);
        self.cpu.push(cpu + std::mem::take(&mut self.apply));
    }
    fn report(&mut self, mode: &str) {
        let stat = |v: &mut Vec<f64>| {
            v.sort_by(f64::total_cmp);
            let at = |q: f64| v.get(((v.len() as f64 - 1.0) * q).round() as usize).copied().unwrap_or(0.0);
            (at(0.5), at(0.95))
        };
        let (g, c, s) = (stat(&mut self.gpu), stat(&mut self.cpu), stat(&mut self.sample));
        println!("{mode:6} {:6}: GPU ms {:.3} (p95 {:.3})   CPU ms {:.3} (p95 {:.3})   {} frames", format!("{:?}", self.phase).to_lowercase(), g.0, g.1, c.0, c.1, self.gpu.len());
        if self.phase == Phase::Update {
            println!("              sampling on its own thread: ms {:.2} (p95 {:.2})", s.0, s.1);
        }
        self.gpu.clear();
        self.cpu.clear();
        self.sample.clear();
    }
}
