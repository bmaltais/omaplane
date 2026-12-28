//! Throwaway: one window on the desktop that is a Wayland server for the apps on its command line,
//! drawing them on slabs above a plane. F1 straight, F2 tilt, F3/F4 farther/closer, F6 focus,
//! F7 turn, F10 quit.
mod gpu;
mod server;

use std::{
    collections::{HashMap, HashSet},
    os::unix::process::CommandExt,
    process::{Child, Command},
    sync::Arc,
    time::{Duration, Instant},
};

use glam::{Mat4, Vec3};
use smithay::{
    backend::{
        allocator::Buffer as _,
        input::{Axis, AxisSource, ButtonState, KeyState},
        renderer::utils::{Buffer, RendererSurfaceStateUserData},
    },
    desktop::{PopupKind, PopupManager},
    input::{
        keyboard::{FilterResult, Keycode, XkbConfig},
        pointer::{AxisFrame, ButtonEvent, CursorImageStatus, MotionEvent},
        SeatState,
    },
    output::{Mode, Output, PhysicalProperties, Scale, Subpixel},
    reexports::{
        calloop::EventLoop,
        wayland_server::{protocol::wl_surface::WlSurface, Display, ListeningSocket, Resource},
    },
    utils::{Logical, Point, Rectangle, Size, Transform, SERIAL_COUNTER},
    wayland::{
        compositor::{with_states, with_surface_tree_upward, RectangleKind, SurfaceAttributes, TraversalAction},
        dmabuf::{get_dmabuf, DmabufFeedbackBuilder, DmabufState},
        selection::{data_device::DataDeviceState, primary_selection::PrimarySelectionState},
        shell::xdg::SurfaceCachedState,
        shm::with_buffer_contents,
    },
};
use winit::{
    application::ApplicationHandler,
    event::{ElementState, MouseButton, MouseScrollDelta, WindowEvent},
    event_loop::{ActiveEventLoop, ControlFlow},
    platform::scancode::PhysicalKeyExtScancode,
    window::{Window, WindowId},
};

use crate::{
    gpu::{Gpu, Tex, Vertex},
    server::{App, ClientState},
};

const NODE: &str = "/dev/dri/renderD128";
const FOV: f32 = 0.7;

/// One surface as it lies in the scene: top-left and size in plane pixels, height above the slab face.
struct Item {
    surface: WlSurface,
    loc: Point<f64, Logical>,
    size: Size<f64, Logical>,
    z: f32,
}

fn tree(out: &mut Vec<Item>, root: &WlSurface, origin: Point<f64, Logical>, z: f32) {
    let offset = |states: &smithay::wayland::compositor::SurfaceData| {
        states.data_map.get::<RendererSurfaceStateUserData>().and_then(|d| d.lock().unwrap().view())
    };
    let mut n = 0.0;
    with_surface_tree_upward(
        root,
        origin,
        |_, states, loc| match offset(states) {
            Some(v) => TraversalAction::DoChildren(*loc + v.offset.to_f64()),
            None => TraversalAction::SkipChildren,
        },
        |surface, states, loc| {
            if let Some(v) = offset(states) {
                out.push(Item { surface: surface.clone(), loc: *loc + v.offset.to_f64(), size: v.dst.to_f64(), z: z + n });
                n += 0.05;
            }
        },
        |_, _, _| true,
    );
}

/// Everything visible, bottom to top: toplevels on their slabs, then popups raised above all of them.
fn items(app: &App) -> Vec<Item> {
    let mut out = Vec::new();
    let mut popups = Vec::new();
    for (slot, top) in &app.toplevels {
        let root = top.wl_surface();
        let geo = with_states(root, |s| s.cached_state.get::<SurfaceCachedState>().current().geometry).unwrap_or_default();
        let rect = app.rects[*slot];
        tree(&mut out, root, (rect.loc - geo.loc).to_f64(), 0.0);
        for (popup, offset) in PopupManager::popups_for_surface(root) {
            let mut depth = 1;
            let PopupKind::Xdg(ref p) = popup else { continue };
            let mut parent = p.get_parent_surface();
            while let Some(PopupKind::Xdg(pp)) = parent.as_ref().and_then(|s| app.popups.find_popup(s)) {
                parent = pp.get_parent_surface();
                depth += 1;
            }
            let origin = rect.loc + offset - popup.geometry().loc;
            popups.push((popup.wl_surface().clone(), origin, depth));
        }
    }
    for (surface, origin, depth) in popups {
        tree(&mut out, &surface, origin.to_f64(), 14.0 * depth as f32);
    }
    out
}

struct View {
    tilt: bool,
    turn: bool,
    zoom: f32,
}

impl View {
    fn matrix(&self, w: f32, h: f32) -> Mat4 {
        // At zoom 1 and no tilt, one plane pixel at height 0 is one screen pixel.
        let dist = h / 2.0 / (FOV / 2.0).tan() * self.zoom * if self.tilt { 1.1 } else { 1.0 };
        let rot = Mat4::from_rotation_y(if self.turn { 0.35 } else { 0.0 })
            * Mat4::from_rotation_x(if self.tilt { 30f32.to_radians() } else { 0.0 });
        let eye = rot.transform_point3(Vec3::new(0.0, 0.0, dist));
        let up = rot.transform_vector3(Vec3::Y);
        Mat4::perspective_rh(FOV, w / h, 10.0, 20000.0) * Mat4::look_at_rh(eye, Vec3::ZERO, up)
    }

    /// Where the ray through screen pixel `p` meets the plane at height `z`, in plane pixels.
    fn pick(&self, p: (f64, f64), w: f32, h: f32, z: f32) -> Option<(Point<f64, Logical>, f32)> {
        let inv = self.matrix(w, h).inverse();
        let ndc = (p.0 as f32 / w * 2.0 - 1.0, 1.0 - p.1 as f32 / h * 2.0);
        let a = inv.project_point3(Vec3::new(ndc.0, ndc.1, 0.0));
        let b = inv.project_point3(Vec3::new(ndc.0, ndc.1, 1.0));
        let t = (z - a.z) / (b.z - a.z);
        let hit = a + (b - a) * t;
        (t > 0.0).then(|| ((hit.x as f64, -hit.y as f64).into(), t))
    }
}

fn accepts_input(surface: &WlSurface, local: Point<f64, Logical>) -> bool {
    with_states(surface, |s| match &s.cached_state.get::<SurfaceAttributes>().current().input_region {
        None => true,
        Some(region) => region.rects.iter().fold(false, |inside, (kind, r)| {
            if r.to_f64().contains(local) { matches!(kind, RectangleKind::Add) } else { inside }
        }),
    })
}

// ---- drawing ----
fn quad(v: &mut Vec<Vertex>, p: [Vec3; 4], uv: [[f32; 2]; 4], color: [f32; 4], flags: f32) {
    for i in [0, 1, 2, 0, 2, 3] {
        v.push(Vertex { pos: p[i].to_array(), uv: uv[i], color, flags });
    }
}

/// Four corners (tl, tr, br, bl) of a plane-pixel rectangle at height z.
fn corners(x: f64, y: f64, w: f64, h: f64, z: f32) -> [Vec3; 4] {
    let (x0, y0, x1, y1) = (x as f32, -y as f32, (x + w) as f32, -(y + h) as f32);
    [Vec3::new(x0, y0, z), Vec3::new(x1, y0, z), Vec3::new(x1, y1, z), Vec3::new(x0, y1, z)]
}

const UV: [[f32; 2]; 4] = [[0.0, 0.0], [1.0, 0.0], [1.0, 1.0], [0.0, 1.0]];

fn scenery(app: &App, v: &mut Vec<Vertex>) {
    let s = app.screen;
    let (w, h) = (s.size.w as f64, s.size.h as f64);
    quad(v, corners(-w, -h, 2.0 * w, 2.0 * h, -90.0), UV, [0.16, 0.18, 0.22, 1.0], 0.0);
    for (i, r) in app.rects.iter().enumerate() {
        let (x, y, rw, rh) = (r.loc.x as f64 - 8.0, r.loc.y as f64 - 8.0, r.size.w as f64 + 16.0, r.size.h as f64 + 16.0);
        let face = if i == app.focus { [0.35, 0.55, 0.85, 1.0] } else { [0.45, 0.45, 0.48, 1.0] };
        let f = corners(x, y, rw, rh, -1.0);
        let b = corners(x, y, rw, rh, -34.0);
        quad(v, f, UV, face, 0.0);
        let dim = |k: f32| [face[0] * k, face[1] * k, face[2] * k, 1.0];
        quad(v, [b[0], b[1], f[1], f[0]], UV, dim(0.8), 0.0);
        quad(v, [f[3], f[2], b[2], b[3]], UV, dim(0.4), 0.0);
        quad(v, [b[0], f[0], f[3], b[3]], UV, dim(0.55), 0.0);
        quad(v, [f[1], b[1], b[2], f[2]], UV, dim(0.55), 0.0);
    }
}

/// The surface's current buffer as a texture, plus a hold on the buffer while the GPU reads it.
fn texture(app: &mut App, surface: &WlSurface) -> Option<(Arc<Tex>, [[f32; 2]; 4], Buffer)> {
    let (buffer, view, size, commit) = with_states(surface, |s| {
        let d = s.data_map.get::<RendererSurfaceStateUserData>()?.lock().unwrap();
        Some((d.buffer()?.clone(), d.view()?, d.buffer_size()?, d.current_commit()))
    })?;
    let tex = if let Ok(dmabuf) = get_dmabuf(&buffer) {
        let tex = app.imported.get(&buffer.id())?.clone();
        let line = format!("drawing dmabuf {:?} {}x{}", dmabuf.format().code, dmabuf.width(), dmabuf.height());
        app.log_once(line);
        tex
    } else {
        match app.uploaded.get(&surface.id()) {
            Some((c, t)) if *c == commit => t.clone(),
            _ => {
                let gpu = &app.gpu;
                let (tex, w, h) = with_buffer_contents(&buffer, |ptr, len, d| {
                    let data = unsafe { std::slice::from_raw_parts(ptr.add(d.offset as usize), len - d.offset as usize) };
                    let opaque = format!("{:?}", d.format) == "Xrgb8888";
                    (gpu.upload(data, d.stride as u32, d.width as u32, d.height as u32, opaque), d.width, d.height)
                })
                .ok()?;
                app.log_once(format!("drawing shm buffer (copied) {w}x{h}"));
                app.uploaded.insert(surface.id(), (commit, tex.clone()));
                tex
            }
        }
    };
    let (bw, bh) = (size.w as f64, size.h as f64);
    let u0 = (view.src.loc.x / bw) as f32;
    let u1 = ((view.src.loc.x + view.src.size.w) / bw) as f32;
    let mut v0 = (view.src.loc.y / bh) as f32;
    let mut v1 = ((view.src.loc.y + view.src.size.h) / bh) as f32;
    if tex.y_inverted {
        (v0, v1) = (1.0 - v0, 1.0 - v1);
    }
    Some((tex, [[u0, v0], [u1, v0], [u1, v1], [u0, v1]], buffer))
}

/// Where the two slabs' windows go in a host window of this size.
fn layout(w: i32, h: i32) -> Vec<Rectangle<i32, Logical>> {
    let even = |n: i32| n & !1;
    let top = -h / 2 + h / 14;
    vec![
        Rectangle::new((-w / 2 + w / 40, top).into(), (even(w * 55 / 100), even(h * 78 / 100)).into()),
        Rectangle::new((w / 2 - w / 40 - even(w * 36 / 100), top).into(), (even(w * 36 / 100), even(h * 56 / 100)).into()),
    ]
}

/// The nearest surface under the pointer.
struct Hit {
    distance: f32,
    surface: WlSurface,
    origin: Point<f64, Logical>,
    at: Point<f64, Logical>,
    z: f32,
}

struct State {
    window: Arc<Window>,
    app: App,
    display: Display<App>,
    events: EventLoop<'static, App>,
    socket: ListeningSocket,
    children: Vec<Child>,
    view: View,
    start: Instant,
    cursor: (f64, f64),
    held_keys: HashSet<u32>,
    held_buttons: HashSet<u32>,
    press_z: f32,
}

impl State {
    fn new(window: Arc<Window>, commands: &[String]) -> Self {
        let display: Display<App> = Display::new().unwrap();
        let dh = display.handle();
        let events: EventLoop<'static, App> = EventLoop::try_new().unwrap();
        let gpu = Gpu::new(window.clone());

        let (compositor, xdg, shm) = server::globals(&dh);
        let mut dmabuf = DmabufState::new();
        let dev = std::os::unix::fs::MetadataExt::rdev(&std::fs::metadata(NODE).expect("render node"));
        let formats = gpu.dmabuf_formats();
        eprintln!("HOST {} dmabuf format+modifier pairs offered", formats.len());
        let feedback = DmabufFeedbackBuilder::new(dev, formats).build().unwrap();
        dmabuf.create_global_with_default_feedback::<App>(&dh, &feedback);
        let syncobj = server::syncobj(&dh, NODE);
        eprintln!("HOST linux-drm-syncobj offered: {}", syncobj.is_some());

        let mut seat_state = SeatState::new();
        let mut seat = seat_state.new_wl_seat(&dh, "seat0");
        seat.add_keyboard(XkbConfig::default(), 400, 30).unwrap();
        seat.add_pointer();

        let size = window.inner_size();
        let (w, h) = (size.width as i32, size.height as i32);
        let rects = layout(w, h);
        eprintln!("HOST window {w}x{h} slabs {rects:?}");

        let output = Output::new(
            "plane-0".into(),
            PhysicalProperties { size: (600, 340).into(), subpixel: Subpixel::Unknown, make: "proto".into(), model: "plane".into() },
        );
        output.create_global::<App>(&dh);
        let mode = Mode { size: (w, h).into(), refresh: 60_000 };
        output.change_current_state(Some(mode), Some(Transform::Normal), Some(Scale::Integer(1)), Some((0, 0).into()));
        output.set_preferred(mode);

        let socket = ListeningSocket::bind_auto("hosted", 0..64).expect("socket");
        let name = socket.socket_name().unwrap().to_owned();
        let children: Vec<Child> = commands
            .iter()
            .map(|c| {
                let mut cmd = Command::new("sh");
                cmd.arg("-c").arg(format!("exec {c}")).env("WAYLAND_DISPLAY", &name).env_remove("DISPLAY").process_group(0);
                unsafe {
                    cmd.pre_exec(|| {
                        libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
                        Ok(())
                    })
                };
                cmd.spawn().expect("start app")
            })
            .collect();
        for c in &children {
            eprintln!("HOST child {}", c.id());
        }

        let app = App {
            loop_handle: events.handle(),
            compositor,
            xdg,
            shm,
            dmabuf,
            syncobj,
            data_device: DataDeviceState::new::<App>(&dh),
            primary: PrimarySelectionState::new::<App>(&dh),
            seat_state,
            popups: PopupManager::default(),
            seat,
            output,
            gpu,
            imported: HashMap::new(),
            uploaded: HashMap::new(),
            toplevels: Vec::new(),
            mapped: Default::default(),
            child_pids: children.iter().map(|c| c.id() as i32).collect(),
            rects,
            screen: Rectangle::new((-w / 2, -h / 2).into(), (w, h).into()),
            focus: 0,
            cursor: CursorImageStatus::default_named(),
            logged: Default::default(),
            dh,
        };
        Self {
            window,
            app,
            display,
            events,
            socket,
            children,
            view: View { tilt: false, turn: false, zoom: 1.0 },
            start: Instant::now(),
            cursor: (0.0, 0.0),
            held_keys: Default::default(),
            held_buttons: Default::default(),
            press_z: 0.0,
        }
    }

    fn time(&self) -> u32 {
        self.start.elapsed().as_millis() as u32
    }

    fn pump(&mut self) {
        while let Ok(Some(stream)) = self.socket.accept() {
            let _ = self.app.dh.insert_client(stream, Arc::new(ClientState::default()));
        }
        self.events.dispatch(Some(Duration::ZERO), &mut self.app).unwrap();
        self.display.dispatch_clients(&mut self.app).unwrap();
        let _ = self.app.gpu.device.poll(wgpu::PollType::Poll);
        self.app.popups.cleanup();
        let _ = self.display.flush_clients();
    }

    fn render(&mut self) {
        let size = self.window.inner_size();
        let (w, h) = (size.width.max(1) as f32, size.height.max(1) as f32);
        let mut verts = Vec::new();
        let mut runs = Vec::new();
        let mut held = Vec::new();
        scenery(&self.app, &mut verts);
        runs.push((0..verts.len() as u32, self.app.gpu.white.clone()));
        let list = items(&self.app);
        for it in &list {
            let Some((tex, uv, buffer)) = texture(&mut self.app, &it.surface) else { continue };
            let from = verts.len() as u32;
            let flags = if tex.opaque { 1.0 } else { 0.0 };
            quad(&mut verts, corners(it.loc.x, it.loc.y, it.size.w, it.size.h, it.z), uv, [1.0; 4], flags);
            runs.push((from..verts.len() as u32, tex));
            held.push(buffer);
        }
        let window = &self.window;
        let drawn = self.app.gpu.draw(
            self.view.matrix(w, h).to_cols_array_2d(),
            &verts,
            &runs,
            || window.pre_present_notify(),
            move || drop(held),
        );
        if drawn {
            let time = self.time();
            for it in &list {
                with_states(&it.surface, |s| {
                    for cb in s.cached_state.get::<SurfaceAttributes>().current().frame_callbacks.drain(..) {
                        cb.done(time);
                    }
                });
            }
            let _ = self.display.flush_clients();
        }
    }

    /// Tell the app under the pointer where it is. While a button is down the plane of the press is kept,
    /// so that a drag keeps mapping correctly outside the surface.
    fn motion(&mut self) {
        let size = self.window.inner_size();
        let (w, h) = (size.width as f32, size.height as f32);
        let mut best: Option<Hit> = None;
        for it in items(&self.app).iter().rev() {
            let Some((p, t)) = self.view.pick(self.cursor, w, h, it.z) else { continue };
            let local = p - it.loc;
            if local.x >= 0.0 && local.y >= 0.0 && local.x < it.size.w && local.y < it.size.h
                && best.as_ref().is_none_or(|b| t < b.distance)
                && accepts_input(&it.surface, local)
            {
                best = Some(Hit { distance: t, surface: it.surface.clone(), origin: it.loc, at: p, z: it.z });
            }
        }
        if self.held_buttons.is_empty() {
            self.press_z = best.as_ref().map_or(0.0, |b| b.z);
        }
        let location = match &best {
            Some(hit) if self.held_buttons.is_empty() => hit.at,
            _ => self.view.pick(self.cursor, w, h, self.press_z).map_or((0.0, 0.0).into(), |p| p.0),
        };
        let focus = best.map(|b| (b.surface, b.origin));
        let pointer = self.app.seat.get_pointer().unwrap();
        let event = MotionEvent { location, serial: SERIAL_COUNTER.next_serial(), time: self.time() };
        pointer.motion(&mut self.app, focus, &event);
        pointer.frame(&mut self.app);
    }

    fn button(&mut self, code: u32, down: bool) {
        self.motion();
        if down { self.held_buttons.insert(code); } else { self.held_buttons.remove(&code); }
        let pointer = self.app.seat.get_pointer().unwrap();
        // A click on a slab gives it the keyboard.
        if down && !pointer.is_grabbed()
            && let Some(mut root) = pointer.current_focus() {
                while let Some(p) = smithay::wayland::compositor::get_parent(&root) {
                    root = p;
                }
                let slot = self.app.toplevels.iter().find(|(_, t)| *t.wl_surface() == root).map(|t| t.0);
                if let Some(slot) = slot {
                    self.app.focus_slot(slot);
                }
            }
        let event = ButtonEvent {
            button: code,
            state: if down { ButtonState::Pressed } else { ButtonState::Released },
            serial: SERIAL_COUNTER.next_serial(),
            time: self.time(),
        };
        pointer.button(&mut self.app, &event);
        pointer.frame(&mut self.app);
        if !down {
            self.motion();
        }
    }

    fn scroll(&mut self, delta: MouseScrollDelta) {
        let mut frame = AxisFrame::new(self.time());
        match delta {
            MouseScrollDelta::LineDelta(x, y) => {
                frame = frame.source(AxisSource::Wheel);
                for (axis, v) in [(Axis::Horizontal, -x), (Axis::Vertical, -y)] {
                    if v != 0.0 {
                        frame = frame.value(axis, v as f64 * 15.0).v120(axis, (v * 120.0) as i32);
                    }
                }
            }
            MouseScrollDelta::PixelDelta(p) => {
                frame = frame.source(AxisSource::Finger).value(Axis::Horizontal, -p.x).value(Axis::Vertical, -p.y);
            }
        }
        let pointer = self.app.seat.get_pointer().unwrap();
        pointer.axis(&mut self.app, frame);
        pointer.frame(&mut self.app);
    }

    fn key(&mut self, code: u32, down: bool) {
        if down { self.held_keys.insert(code); } else { self.held_keys.remove(&code); }
        let keyboard = self.app.seat.get_keyboard().unwrap();
        let state = if down { KeyState::Pressed } else { KeyState::Released };
        let time = self.time();
        keyboard.input::<(), _>(&mut self.app, Keycode::new(code + 8), state, SERIAL_COUNTER.next_serial(), time, |_, _, _| FilterResult::Forward);
    }

    /// Host keys; evdev codes.
    fn hotkey(&mut self, code: u32, event_loop: &ActiveEventLoop) -> bool {
        match code {
            59 => self.view = View { tilt: false, turn: false, zoom: 1.0 },
            60 => self.view.tilt = !self.view.tilt,
            61 => self.view.zoom *= 1.25,
            62 => self.view.zoom /= 1.25,
            64 => {
                let next = (self.app.focus + 1) % self.app.rects.len();
                self.app.focus_slot(next);
            }
            65 => self.view.turn = !self.view.turn,
            68 => event_loop.exit(),
            _ => return false,
        }
        true
    }

    fn quit(&mut self) {
        for c in &self.children {
            unsafe { libc::kill(-(c.id() as i32), libc::SIGTERM) };
        }
        for c in &mut self.children {
            let end = Instant::now() + Duration::from_secs(3);
            while matches!(c.try_wait(), Ok(None)) && Instant::now() < end {
                // Keep answering: an app may want one more round trip before it leaves.
                let _ = self.display.dispatch_clients(&mut self.app);
                let _ = self.display.flush_clients();
                std::thread::sleep(Duration::from_millis(10));
            }
            // Whatever is left of the app's process group goes too.
            unsafe { libc::kill(-(c.id() as i32), libc::SIGKILL) };
            let _ = c.wait();
        }
        eprintln!("HOST apps stopped");
    }
}

struct Host {
    commands: Vec<String>,
    state: Option<State>,
}

impl ApplicationHandler for Host {
    fn resumed(&mut self, el: &ActiveEventLoop) {
        if self.state.is_none() {
            let attrs = Window::default_attributes()
                .with_title("hosting-smithay")
                .with_inner_size(winit::dpi::PhysicalSize::new(1920, 1080));
            let window = Arc::new(el.create_window(attrs).unwrap());
            window.request_redraw();
            self.state = Some(State::new(window, &self.commands));
        }
    }

    fn window_event(&mut self, el: &ActiveEventLoop, _: WindowId, event: WindowEvent) {
        let Some(s) = self.state.as_mut() else { return };
        match event {
            WindowEvent::CloseRequested => el.exit(),
            WindowEvent::Resized(size) => {
                s.app.gpu.resize(size.width, size.height);
                let (w, h) = (size.width as i32, size.height as i32);
                s.app.resize(Rectangle::new((-w / 2, -h / 2).into(), (w, h).into()), layout(w, h));
            }
            WindowEvent::RedrawRequested => {
                s.pump();
                s.render();
                s.window.request_redraw();
            }
            WindowEvent::CursorMoved { position, .. } => {
                s.cursor = (position.x, position.y);
                s.motion();
            }
            WindowEvent::CursorLeft { .. } if s.held_buttons.is_empty() => {
                let pointer = s.app.seat.get_pointer().unwrap();
                let event = MotionEvent { location: (0.0, 0.0).into(), serial: SERIAL_COUNTER.next_serial(), time: s.time() };
                pointer.motion(&mut s.app, None, &event);
                pointer.frame(&mut s.app);
            }
            WindowEvent::MouseInput { state, button, .. } => {
                let code = match button {
                    MouseButton::Left => 0x110,
                    MouseButton::Right => 0x111,
                    MouseButton::Middle => 0x112,
                    _ => return,
                };
                s.button(code, state == ElementState::Pressed);
            }
            WindowEvent::MouseWheel { delta, .. } => s.scroll(delta),
            WindowEvent::KeyboardInput { event, is_synthetic: false, .. } if !event.repeat => {
                let Some(code) = event.physical_key.to_scancode() else { return };
                let down = event.state == ElementState::Pressed;
                if (59..=68).contains(&code) && [59, 60, 61, 62, 64, 65, 68].contains(&code) {
                    if down {
                        s.hotkey(code, el);
                    }
                } else {
                    s.key(code, down);
                }
            }
            WindowEvent::Focused(false) => {
                // Releases that happen elsewhere never reach us.
                for code in s.held_keys.clone() {
                    s.key(code, false);
                }
                for code in s.held_buttons.clone() {
                    s.button(code, false);
                }
            }
            _ => {}
        }
        s.pump();
    }

    fn about_to_wait(&mut self, el: &ActiveEventLoop) {
        if let Some(s) = self.state.as_mut() {
            s.pump();
            match &s.app.cursor {
                CursorImageStatus::Hidden => s.window.set_cursor_visible(false),
                CursorImageStatus::Named(icon) => {
                    s.window.set_cursor_visible(true);
                    s.window.set_cursor(*icon);
                }
                // An app's own cursor picture is not drawn.
                CursorImageStatus::Surface(_) => s.window.set_cursor_visible(true),
            }
        }
        el.set_control_flow(ControlFlow::WaitUntil(Instant::now() + Duration::from_millis(1)));
    }

    fn exiting(&mut self, _: &ActiveEventLoop) {
        if let Some(mut s) = self.state.take() {
            s.quit();
        }
    }
}

fn main() {
    env_logger::init();
    let commands: Vec<String> = std::env::args().skip(1).collect();
    if commands.len() != 2 {
        eprintln!("usage: hosting-smithay 'APP COMMAND' 'SECOND APP COMMAND'");
        std::process::exit(2);
    }
    let event_loop = winit::event_loop::EventLoop::new().unwrap();
    event_loop.run_app(&mut Host { commands, state: None }).unwrap();
}
