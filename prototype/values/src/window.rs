//! The window: draws only when something changed or moves. Also the GPU times (`--bench`).
use crate::Args;
use crate::app::{App, METER_HZ, View};
use crate::input::{self, Pointer};
use crate::render::{self, Renderer};
use std::sync::Arc;
use std::time::{Duration, Instant};
use winit::application::ApplicationHandler;
use winit::event::{ElementState, MouseButton, StartCause, WindowEvent};
use winit::event_loop::{ActiveEventLoop, ControlFlow, EventLoop};
use winit::window::{CursorIcon, Fullscreen, Window, WindowId};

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
    /// Time of the last frame of a running movement.
    last: Option<Instant>,
    /// When the desk's meters next move.
    meters: Option<Instant>,
    frames: u64,
    stats: Instant,
    logged: String,
    bench: Option<Bench>,
}

pub fn run(args: Args, app: App, start: Instant) {
    let events = EventLoop::new().expect("no display");
    let bench = args.bench.then(Bench::new);
    println!("{}", keys());
    let mut page = Page { args, start, app, pointer: Pointer::default(), gpu: None, last: None, meters: None, frames: 0, stats: Instant::now(), logged: String::new(), bench };
    events.run_app(&mut page).expect("event loop");
}

/// What is said in the terminal at start: how to open a menu, and the table of keys.
fn keys() -> String {
    let table: Vec<String> = crate::menu::KEYS.iter().map(|b| format!("  {:13} {}", b.shown, b.says)).collect();
    format!("right click, the menu key or Shift+F10: a menu\nTab, arrows, Enter, Esc: move, adjust, choose, close\nkeys, settings view\n{}", table.join("\n"))
}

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
            self.app.desk.clock += 1.0 / 60.0;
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
        // what only a frame settles: where a menu was drawn, what moves
        self.log_state();
    }

    /// For the checks in headless sway: what the input did, said when it changes.
    fn log_state(&mut self) {
        if self.args.stats {
            let state = self.app.line();
            if state != self.logged {
                println!("state: {state}");
                self.logged = state;
            }
        }
    }

    fn after_input(&mut self, changed: bool) {
        if !changed {
            return;
        }
        self.redraw();
        // the pointer says it too: a cross where a click would take a thing to shape
        let takes = self.app.ui.mode.on() && self.app.hover.as_deref().is_some_and(crate::mode::takes);
        if let Some(g) = &self.gpu {
            g.window.set_cursor(if takes { CursorIcon::Crosshair } else { CursorIcon::Default });
        }
        self.log_state();
    }
}

impl ApplicationHandler for Page {
    fn resumed(&mut self, event_loop: &ActiveEventLoop) {
        if self.gpu.is_some() {
            return;
        }
        let attrs = Window::default_attributes().with_title("omaplane settings prototype").with_inner_size(winit::dpi::PhysicalSize::new(self.args.win.0, self.args.win.1));
        let attrs = attrs.with_fullscreen(self.app.fullscreen.then_some(Fullscreen::Borderless(None)));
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
            WindowEvent::KeyboardInput { event, .. } if event.state == ElementState::Released => input::key_up(&mut self.app, &input::Press::of(&event)),
            // a key already down when the window gets the focus is not a press
            WindowEvent::KeyboardInput { event, is_synthetic: false, .. } => input::key(&mut self.app, &mut self.pointer, &input::Press::of(&event)),
            WindowEvent::Focused(false) => input::unfocus(&mut self.app, &mut self.pointer),
            WindowEvent::CursorMoved { position, .. } => input::motion(&mut self.app, &mut self.pointer, (position.x as f32, position.y as f32)),
            WindowEvent::CursorLeft { .. } => input::leave(&mut self.app, &mut self.pointer),
            WindowEvent::MouseInput { state: ElementState::Pressed, button: MouseButton::Left, .. } => input::press(&mut self.app, &mut self.pointer),
            WindowEvent::MouseInput { state: ElementState::Released, button: MouseButton::Left, .. } => input::release(&mut self.app, &mut self.pointer),
            WindowEvent::MouseInput { state: ElementState::Pressed, button: MouseButton::Right, .. } => input::context(&mut self.app, &mut self.pointer),
            WindowEvent::MouseWheel { delta, .. } => input::wheel(&mut self.app, &mut self.pointer, delta),
            _ => false,
        };
        self.after_input(changed);
        if let Some(g) = &self.gpu
            && g.window.fullscreen().is_some() != self.app.fullscreen
        {
            g.window.set_fullscreen(self.app.fullscreen.then_some(Fullscreen::Borderless(None)));
        }
        if self.app.quit {
            event_loop.exit();
        }
    }

    fn new_events(&mut self, _: &ActiveEventLoop, cause: StartCause) {
        // a menu's wait is over: its submenu comes or goes
        if crate::menu::due(&mut self.app) {
            self.redraw();
        }
        // the meters' next step is one frame; other wake-ups draw nothing
        if matches!(cause, StartCause::ResumeTimeReached { .. }) && self.meters.is_some_and(|t| Instant::now() >= t) {
            self.meters = None;
            self.app.desk.clock += 1.0 / METER_HZ;
            self.redraw();
        }
    }

    fn about_to_wait(&mut self, event_loop: &ActiveEventLoop) {
        if !self.app.meters_move() || self.bench.is_some() {
            self.meters = None;
        } else if self.meters.is_none() {
            self.meters = Some(Instant::now() + Duration::from_secs_f32(1.0 / METER_HZ));
        }
        // a menu that waits wakes the loop when it is over, and draws nothing meanwhile
        let mut wake = self.meters.into_iter().chain(crate::menu::deadline(&self.app)).min();
        if self.args.stats {
            if self.stats.elapsed() >= Duration::from_secs(1) {
                println!("frames {}", self.frames);
                self.stats = Instant::now();
            }
            let at = self.stats + Duration::from_secs(1);
            wake = Some(wake.map_or(at, |w| w.min(at)));
        }
        event_loop.set_control_flow(wake.map_or(ControlFlow::Wait, ControlFlow::WaitUntil));
    }
}

/// Frames per setting: left out while the card settles, then measured.
const WARM: usize = 40;
const MEASURED: usize = 200;

/// What is timed for each set: name, view, glass, velvet.
const CASES: [(&str, View, bool, bool); 4] = [("board, glass", View::Board, true, false), ("desk, everything off", View::Desk, false, false), ("desk, glass", View::Desk, true, false), ("desk, glass, velvet", View::Desk, true, true)];

/// Each set on the board and the desk, every frame drawn.
struct Bench {
    at: usize,
    seen: usize,
    gpu: Vec<f64>,
    cpu: Vec<f64>,
}

impl Bench {
    fn new() -> Bench {
        Bench { at: 0, seen: 0, gpu: Vec::new(), cpu: Vec::new() }
    }
    /// True when everything has been measured.
    fn frame(&mut self, app: &mut App, gpu: f64, cpu: f64) -> bool {
        self.seen += 1;
        let (set, case) = (self.at / CASES.len(), CASES[self.at % CASES.len()]);
        if self.seen > WARM {
            self.gpu.push(gpu);
            self.cpu.push(cpu);
        } else if self.seen == 1 {
            app.pick_nth(set);
            app.set_view(case.1);
            app.force_materials(case.2, case.3);
            app.desk.playing = true;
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
        println!("set {:8} {:20}  GPU ms {:.3} (p95 {:.3})   CPU ms {:.3} (p95 {:.3})   {} frames", app.look, case.0, g.0, g.1, c.0, c.1, self.gpu.len());
        self.gpu.clear();
        self.cpu.clear();
        self.seen = 0;
        self.at += 1;
        self.at >= 3 * CASES.len()
    }
}
