//! The window: draws only when something changed, or when the meters move. Also the measurements (`--bench`).
use crate::app::{App, METER_HZ, Neon};
use crate::input::{self, Pointer};
use crate::render::{self, Renderer};
use crate::Args;
use std::sync::Arc;
use std::time::{Duration, Instant};
use winit::application::ApplicationHandler;
use winit::event::{ElementState, MouseButton, StartCause, WindowEvent};
use winit::event_loop::{ActiveEventLoop, ControlFlow, EventLoop};
use winit::window::{Window, WindowId};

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
    /// When the meters next move.
    meters: Option<Instant>,
    frames: u64,
    stats: Instant,
    logged: String,
    bench: Option<Bench>,
}

pub fn run(args: Args, start: Instant) {
    let events = EventLoop::new().expect("no display");
    let app = crate::app(&args);
    let bench = args.bench.then(Bench::new);
    println!("{KEYS}");
    let mut page = Page { args, start, app, pointer: Pointer::default(), gpu: None, last: None, meters: None, frames: 0, stats: Instant::now(), logged: String::new(), bench };
    events.run_app(&mut page).expect("event loop");
}

const KEYS: &str = "keys
  1 2 3 4 5 6   angle of the leaning panel: 0 10 15 20 30 40 degrees
  T             light on it: between, true, evened            M  neon strip: off, white, accent
  N             night
  Q W E         consoles at the left, middle, right           drag the canvas or arrows (Shift: far) to move
  C             1, 2, 4, 6 consoles (for cost)
  V             dial and slider, dial only, slider only       D  dial drag: round the dial, up and down
  [ ]           eye distance 1200 1800 2500 4000 8000 px      P  freeze the meters
  Space         lean the camera and back                      I K tilt   O L zoom   0 rest
  R             trial: set a value (12 rounds; Space or Done ends a round)
  F             trial: click the loudest (12 rounds)          Esc  leave a trial, clear the result
  wheel 1 step  Tab focus   + -  change   Enter  press        H  hide the key help";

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
        if self.bench.is_some() {
            self.app.clock += 1.0 / 60.0;
        }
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
        // a trial's clock starts when its round is on the screen
        self.app.shown();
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
            if b.frame(&mut self.app, gpu, cpu) {
                event_loop.exit();
            }
            g.window.request_redraw();
        }
        if self.app.moving() {
            self.last = Some(t);
            g.window.request_redraw();
        } else {
            self.last = None;
        }
    }

    fn after_input(&mut self, changed: bool) {
        if !changed {
            return;
        }
        self.redraw();
        // for the checks in headless sway: what the input did
        if self.args.stats {
            let state = self.app.state();
            if state != self.logged {
                println!("state: {state}");
                self.logged = state;
            }
        }
    }
}

impl ApplicationHandler for Page {
    fn resumed(&mut self, event_loop: &ActiveEventLoop) {
        if self.gpu.is_some() {
            return;
        }
        let attrs = Window::default_attributes().with_title("omaplane lean prototype").with_inner_size(winit::dpi::PhysicalSize::new(self.args.win.0, self.args.win.1));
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
        self.gpu = Some(Gpu { window, surface, config, renderer: Renderer::new(device, queue, format), queries });
    }

    fn window_event(&mut self, event_loop: &ActiveEventLoop, _: WindowId, event: WindowEvent) {
        let changed = match event {
            WindowEvent::CloseRequested => return event_loop.exit(),
            WindowEvent::RedrawRequested => return self.draw(event_loop),
            WindowEvent::Resized(s) => {
                let Some(g) = &mut self.gpu else { return };
                (g.config.width, g.config.height) = (s.width.max(1), s.height.max(1));
                g.surface.configure(&g.renderer.device, &g.config);
                self.app.win = (g.config.width as f32, g.config.height as f32);
                true
            }
            WindowEvent::ModifiersChanged(m) => {
                self.pointer.mods = m.state();
                false
            }
            WindowEvent::KeyboardInput { event, is_synthetic: false, .. } if event.state == ElementState::Pressed => input::key(&mut self.app, &mut self.pointer, &event),
            WindowEvent::CursorMoved { position, .. } => input::motion(&mut self.app, &mut self.pointer, (position.x as f32, position.y as f32)),
            WindowEvent::CursorLeft { .. } => self.app.hover.take().is_some(),
            WindowEvent::MouseInput { state: ElementState::Pressed, button: MouseButton::Left, .. } => input::press(&mut self.app, &mut self.pointer),
            WindowEvent::MouseInput { state: ElementState::Released, button: MouseButton::Left, .. } => input::release(&mut self.app, &mut self.pointer),
            WindowEvent::MouseWheel { delta, .. } => input::wheel(&mut self.app, &mut self.pointer, delta),
            _ => false,
        };
        self.after_input(changed);
    }

    fn new_events(&mut self, _: &ActiveEventLoop, cause: StartCause) {
        // the meters' next step is one frame; other wake-ups draw nothing
        if matches!(cause, StartCause::ResumeTimeReached { .. }) && self.meters.is_some_and(|t| Instant::now() >= t) {
            self.meters = None;
            self.app.clock += 1.0 / METER_HZ;
            self.redraw();
        }
    }

    fn about_to_wait(&mut self, event_loop: &ActiveEventLoop) {
        if !self.app.meters_move() || self.bench.is_some() {
            self.meters = None;
        } else if self.meters.is_none() {
            self.meters = Some(Instant::now() + Duration::from_secs_f32(1.0 / METER_HZ));
        }
        let mut wake = self.meters;
        if self.args.stats {
            if self.stats.elapsed() >= Duration::from_secs(5) {
                println!("presented {} frames since start, {:.0} s", self.frames, self.start.elapsed().as_secs_f32());
                self.stats = Instant::now();
            }
            let at = self.stats + Duration::from_secs(5);
            wake = Some(wake.map_or(at, |w| w.min(at)));
        }
        event_loop.set_control_flow(wake.map_or(ControlFlow::Wait, ControlFlow::WaitUntil));
    }
}

/// Frames per setting: left out while the card settles, then measured.
const WARM: usize = 40;
const MEASURED: usize = 200;

struct Bench {
    /// (angle, consoles, neon), in turn.
    settings: Vec<(f32, usize, Neon)>,
    at: usize,
    seen: usize,
    gpu: Vec<f64>,
    cpu: Vec<f64>,
}

impl Bench {
    fn new() -> Bench {
        let mut settings = Vec::new();
        for count in crate::app::COUNTS {
            settings.extend([(0.0, count, Neon::Off), (30.0, count, Neon::Off), (30.0, count, Neon::White)]);
        }
        Bench { settings, at: 0, seen: 0, gpu: Vec::new(), cpu: Vec::new() }
    }
    fn apply(&self, app: &mut App) {
        (app.angle, app.count, app.neon) = self.settings[self.at];
    }
    /// True when everything has been measured.
    fn frame(&mut self, app: &mut App, gpu: f64, cpu: f64) -> bool {
        self.seen += 1;
        // the first frames of the run also set the first setting
        if self.seen > WARM {
            self.gpu.push(gpu);
            self.cpu.push(cpu);
        } else {
            self.apply(app);
        }
        if self.gpu.len() < MEASURED {
            return false;
        }
        let stat = |v: &mut Vec<f64>| {
            v.sort_by(f64::total_cmp);
            let at = |q: f64| v[((v.len() as f64 - 1.0) * q).round() as usize];
            (at(0.5), at(0.95))
        };
        let (g, c) = (stat(&mut self.gpu), stat(&mut self.cpu));
        let (angle, count, neon) = self.settings[self.at];
        println!("angle {angle:>2}  consoles {count}  neon {:6}  GPU ms {:.3} (p95 {:.3})   CPU ms {:.3} (p95 {:.3})   {} frames", neon.name(), g.0, g.1, c.0, c.1, self.gpu.len());
        self.gpu.clear();
        self.cpu.clear();
        self.seen = 0;
        self.at += 1;
        self.at >= self.settings.len()
    }
}
