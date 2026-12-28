//! Smithay side: the Wayland globals the hosted apps see and their handlers.
use std::{
    collections::HashMap,
    os::fd::OwnedFd,
    sync::Arc,
};

use smithay::{
    backend::{
        allocator::{dmabuf::Dmabuf, Buffer as _},
        drm::DrmDeviceFd,
        renderer::utils::{on_commit_buffer_handler, with_renderer_surface_state},
    },
    delegate_compositor, delegate_data_device, delegate_dmabuf, delegate_drm_syncobj, delegate_output,
    delegate_primary_selection, delegate_seat, delegate_shm, delegate_viewporter, delegate_xdg_decoration,
    delegate_xdg_shell,
    desktop::{find_popup_root_surface, get_popup_toplevel_coords, PopupKeyboardGrab, PopupKind, PopupManager, PopupPointerGrab, PopupUngrabStrategy},
    input::{pointer::{CursorImageStatus, Focus}, Seat, SeatHandler, SeatState},
    output::Output,
    reexports::{
        calloop::{Interest, LoopHandle},
        wayland_protocols::xdg::{
            decoration::zv1::server::zxdg_toplevel_decoration_v1::Mode as DecorationMode,
            shell::server::xdg_toplevel::State as ToplevelState,
        },
        wayland_server::{
            backend::{ClientData, ClientId, DisconnectReason, ObjectId},
            protocol::{wl_buffer::WlBuffer, wl_seat::WlSeat, wl_surface::WlSurface},
            Client, DisplayHandle, Resource,
        },
    },
    utils::{Logical, Rectangle, Serial, SERIAL_COUNTER},
    wayland::{
        buffer::BufferHandler,
        compositor::{
            add_blocker, add_pre_commit_hook, get_parent, is_sync_subsurface, with_states, BufferAssignment,
            CompositorClientState, CompositorHandler, CompositorState, SurfaceAttributes,
        },
        dmabuf::{get_dmabuf, DmabufGlobal, DmabufHandler, DmabufState, ImportNotifier},
        drm_syncobj::{DrmSyncobjCachedState, DrmSyncobjHandler, DrmSyncobjState},
        output::{OutputHandler, OutputManagerState},
        selection::{
            data_device::{set_data_device_focus, ClientDndGrabHandler, DataDeviceHandler, DataDeviceState, ServerDndGrabHandler},
            primary_selection::{set_primary_focus, PrimarySelectionHandler, PrimarySelectionState},
            SelectionHandler,
        },
        shell::xdg::{
            decoration::{XdgDecorationHandler, XdgDecorationState},
            PopupSurface, PositionerState, ToplevelSurface, XdgShellHandler, XdgShellState,
        },
        shm::{ShmHandler, ShmState},
        viewporter::ViewporterState,
    },
};

use crate::gpu::{Gpu, Tex};

#[derive(Default)]
pub struct ClientState {
    pub compositor: CompositorClientState,
}
impl ClientData for ClientState {
    fn initialized(&self, _: ClientId) {}
    fn disconnected(&self, _: ClientId, _: DisconnectReason) {}
}

pub struct App {
    pub dh: DisplayHandle,
    pub loop_handle: LoopHandle<'static, App>,
    pub compositor: CompositorState,
    pub xdg: XdgShellState,
    pub shm: ShmState,
    pub dmabuf: DmabufState,
    pub syncobj: Option<DrmSyncobjState>,
    pub seat_state: SeatState<App>,
    pub data_device: DataDeviceState,
    pub primary: PrimarySelectionState,
    pub popups: PopupManager,
    pub seat: Seat<App>,
    pub output: Output,
    pub gpu: Gpu,
    /// Imported dmabufs by wl_buffer.
    pub imported: HashMap<ObjectId, Arc<Tex>>,
    /// Uploaded shm surfaces: surface -> (commit number, texture).
    pub uploaded: HashMap<ObjectId, (smithay::backend::renderer::utils::CommitCounter, Arc<Tex>)>,
    /// Toplevels with the slot (which slab) each one sits on.
    pub toplevels: Vec<(usize, ToplevelSurface)>,
    /// Toplevel surfaces that have drawn at least once.
    pub mapped: std::collections::HashSet<ObjectId>,
    pub child_pids: Vec<i32>,
    pub rects: Vec<Rectangle<i32, Logical>>,
    /// The whole host window in the same coordinates as `rects` (origin at its centre).
    pub screen: Rectangle<i32, Logical>,
    pub focus: usize,
    pub cursor: CursorImageStatus,
    pub logged: std::collections::HashSet<String>,
}

impl App {
    pub fn log_once(&mut self, line: String) {
        if self.logged.insert(line.clone()) {
            eprintln!("HOST {line}");
        }
    }

    /// The host window changed size (the desktop tiles it as it likes): move and resize the apps.
    pub fn resize(&mut self, screen: Rectangle<i32, Logical>, rects: Vec<Rectangle<i32, Logical>>) {
        self.screen = screen;
        self.rects = rects;
        for (slot, t) in &self.toplevels {
            t.with_pending_state(|st| st.size = Some(self.rects[*slot].size));
            if t.is_initial_configure_sent() {
                t.send_pending_configure();
            }
        }
    }

    /// Keyboard focus and the activated state go to the toplevel in `slot`.
    pub fn focus_slot(&mut self, slot: usize) {
        self.focus = slot;
        let mut target = None;
        for (s, t) in &self.toplevels {
            t.with_pending_state(|st| {
                if *s == slot { st.states.set(ToplevelState::Activated); } else { st.states.unset(ToplevelState::Activated); }
            });
            if t.is_initial_configure_sent() {
                t.send_pending_configure();
            }
            if *s == slot && self.mapped.contains(&t.wl_surface().id()) {
                target = Some(t.wl_surface().clone());
            }
        }
        if let Some(kb) = self.seat.get_keyboard() {
            kb.set_focus(self, target, SERIAL_COUNTER.next_serial());
        }
    }

    fn slot_of(&self, surface: &WlSurface) -> usize {
        // Which of our children this client is, walking up the process tree.
        let mut pid = surface.client().and_then(|c| c.get_credentials(&self.dh).ok()).map(|c| c.pid).unwrap_or(0);
        while pid > 1 {
            if let Some(i) = self.child_pids.iter().position(|p| *p == pid) {
                return i;
            }
            let stat = std::fs::read_to_string(format!("/proc/{pid}/stat")).unwrap_or_default();
            pid = stat.rsplit(')').next().and_then(|s| s.split_whitespace().nth(1)).and_then(|s| s.parse().ok()).unwrap_or(0);
        }
        self.toplevels.len() % self.rects.len()
    }

    /// Flip or slide a popup so that it stays inside the host window.
    fn unconstrain(&self, popup: &PopupSurface, positioner: PositionerState) {
        let kind = PopupKind::Xdg(popup.clone());
        let mut geometry = positioner.get_geometry();
        if let Ok(root) = find_popup_root_surface(&kind)
            && let Some((slot, _)) = self.toplevels.iter().find(|(_, t)| *t.wl_surface() == root) {
                let mut target = self.screen;
                target.loc -= self.rects[*slot].loc;
                target.loc -= get_popup_toplevel_coords(&kind);
                geometry = positioner.get_unconstrained_geometry(target);
            }
        popup.with_pending_state(|st| {
            st.geometry = geometry;
            st.positioner = positioner;
        });
    }
}

impl CompositorHandler for App {
    fn compositor_state(&mut self) -> &mut CompositorState {
        &mut self.compositor
    }
    fn client_compositor_state<'a>(&self, client: &'a Client) -> &'a CompositorClientState {
        &client.get_data::<ClientState>().unwrap().compositor
    }
    fn new_surface(&mut self, surface: &WlSurface) {
        // Hold a commit back until its buffer is ready: explicit acquire point, else the dmabuf's own fence.
        add_pre_commit_hook::<App, _>(surface, |app, _, surface| {
            let (buf, acquire) = with_states(surface, |states| {
                let acquire = states.cached_state.get::<DrmSyncobjCachedState>().pending().acquire_point.clone();
                let buf = match states.cached_state.get::<SurfaceAttributes>().pending().buffer.as_ref() {
                    Some(BufferAssignment::NewBuffer(b)) => get_dmabuf(b).cloned().ok(),
                    _ => None,
                };
                (buf, acquire)
            });
            let Some(buf) = buf else { return };
            let Some(client) = surface.client() else { return };
            let unblock = move |app: &mut App| {
                let dh = app.dh.clone();
                app.client_compositor_state(&client).blocker_cleared(app, &dh);
            };
            if let Some(point) = acquire {
                app.log_once("explicit sync (linux-drm-syncobj) in use by a client".into());
                if let Ok((blocker, source)) = point.generate_blocker()
                    && app.loop_handle.insert_source(source, move |_, _, app| { unblock(app); Ok(()) }).is_ok() {
                        add_blocker(surface, blocker);
                    }
            } else if let Ok((blocker, source)) = buf.generate_blocker(Interest::READ)
                && app.loop_handle.insert_source(source, move |_, _, app| { unblock(app); Ok(()) }).is_ok() {
                    add_blocker(surface, blocker);
                }
        });
    }
    fn commit(&mut self, surface: &WlSurface) {
        on_commit_buffer_handler::<Self>(surface);
        if !is_sync_subsurface(surface) {
            let mut root = surface.clone();
            while let Some(p) = get_parent(&root) {
                root = p;
            }
            // Only once it has drawn: told of the output earlier, mpv sends a zero-sized viewport and dies.
            if with_renderer_surface_state(&root, |s| s.buffer().is_some()).unwrap_or(false) {
                self.output.enter(&root);
            }
        }
        if let Some((_, t)) = self.toplevels.iter().find(|(_, t)| t.wl_surface() == surface)
            && !t.is_initial_configure_sent() {
                t.send_configure();
            }
        // Keyboard focus only once a window has drawn, as desktop compositors do.
        if let Some(slot) = self.toplevels.iter().find(|(_, t)| t.wl_surface() == surface).map(|t| t.0) {
            let drawn = with_renderer_surface_state(surface, |s| s.buffer().is_some()).unwrap_or(false);
            if drawn && self.mapped.insert(surface.id()) && slot == self.focus {
                self.focus_slot(slot);
            }
        }
        self.popups.commit(surface);
        if let Some(PopupKind::Xdg(p)) = self.popups.find_popup(surface)
            && !p.is_initial_configure_sent() {
                let _ = p.send_configure();
            }
    }
}

impl XdgShellHandler for App {
    fn xdg_shell_state(&mut self) -> &mut XdgShellState {
        &mut self.xdg
    }
    fn new_toplevel(&mut self, surface: ToplevelSurface) {
        let slot = self.slot_of(surface.wl_surface());
        let size = self.rects[slot].size;
        surface.with_pending_state(|st| {
            st.size = Some(size);
            // Tiled on all sides: apps then draw no shadow border around their window.
            for s in [ToplevelState::TiledLeft, ToplevelState::TiledRight, ToplevelState::TiledTop, ToplevelState::TiledBottom] {
                st.states.set(s);
            }
        });
        eprintln!("HOST toplevel on slab {slot}: {}x{}", size.w, size.h);
        self.toplevels.push((slot, surface));
    }
    fn toplevel_destroyed(&mut self, surface: ToplevelSurface) {
        self.toplevels.retain(|(_, t)| *t != surface);
    }
    fn new_popup(&mut self, surface: PopupSurface, positioner: PositionerState) {
        self.unconstrain(&surface, positioner);
        let _ = self.popups.track_popup(PopupKind::Xdg(surface));
    }
    fn reposition_request(&mut self, surface: PopupSurface, positioner: PositionerState, token: u32) {
        self.unconstrain(&surface, positioner);
        surface.send_repositioned(token);
    }
    fn grab(&mut self, surface: PopupSurface, _: WlSeat, serial: Serial) {
        let kind = PopupKind::Xdg(surface);
        let Ok(root) = find_popup_root_surface(&kind) else { return };
        let seat = self.seat.clone();
        let Ok(mut grab) = self.popups.grab_popup(root, kind, &seat, serial) else { return };
        if let Some(kb) = seat.get_keyboard() {
            if kb.is_grabbed() && !(kb.has_grab(serial) || kb.has_grab(grab.previous_serial().unwrap_or(serial))) {
                grab.ungrab(PopupUngrabStrategy::All);
                return;
            }
            kb.set_focus(self, grab.current_grab(), serial);
            kb.set_grab(self, PopupKeyboardGrab::new(&grab), serial);
        }
        if let Some(pointer) = seat.get_pointer() {
            pointer.set_grab(self, PopupPointerGrab::new(&grab), serial, Focus::Keep);
        }
    }
}

impl XdgDecorationHandler for App {
    fn new_decoration(&mut self, toplevel: ToplevelSurface) {
        toplevel.with_pending_state(|st| st.decoration_mode = Some(DecorationMode::ServerSide));
        if toplevel.is_initial_configure_sent() {
            toplevel.send_configure();
        }
    }
    fn request_mode(&mut self, toplevel: ToplevelSurface, _: DecorationMode) {
        self.new_decoration(toplevel);
    }
    fn unset_mode(&mut self, toplevel: ToplevelSurface) {
        self.new_decoration(toplevel);
    }
}

impl BufferHandler for App {
    fn buffer_destroyed(&mut self, buffer: &WlBuffer) {
        self.imported.remove(&buffer.id());
    }
}
impl ShmHandler for App {
    fn shm_state(&self) -> &ShmState {
        &self.shm
    }
}
impl DmabufHandler for App {
    fn dmabuf_state(&mut self) -> &mut DmabufState {
        &mut self.dmabuf
    }
    fn dmabuf_imported(&mut self, _: &DmabufGlobal, buf: Dmabuf, notifier: ImportNotifier) {
        let what = format!("{:?} modifier {:#x}", buf.format().code, u64::from(buf.format().modifier));
        match self.gpu.import(&buf) {
            Ok(tex) => {
                if let Ok(buffer) = notifier.successful::<App>() {
                    self.log_once(format!("dmabuf imported into wgpu, no copy: {what} {}x{}", buf.width(), buf.height()));
                    self.imported.insert(buffer.id(), tex);
                }
            }
            Err(e) => {
                self.log_once(format!("dmabuf import FAILED: {what}: {e}"));
                notifier.failed();
            }
        }
    }
}
impl DrmSyncobjHandler for App {
    fn drm_syncobj_state(&mut self) -> Option<&mut DrmSyncobjState> {
        self.syncobj.as_mut()
    }
}

impl SeatHandler for App {
    type KeyboardFocus = WlSurface;
    type PointerFocus = WlSurface;
    type TouchFocus = WlSurface;
    fn seat_state(&mut self) -> &mut SeatState<Self> {
        &mut self.seat_state
    }
    fn focus_changed(&mut self, seat: &Seat<Self>, focused: Option<&WlSurface>) {
        let client = focused.and_then(|s| self.dh.get_client(s.id()).ok());
        set_data_device_focus(&self.dh, seat, client.clone());
        set_primary_focus(&self.dh, seat, client);
    }
    fn cursor_image(&mut self, _: &Seat<Self>, image: CursorImageStatus) {
        self.cursor = image;
    }
}

impl SelectionHandler for App {
    type SelectionUserData = ();
}
impl DataDeviceHandler for App {
    fn data_device_state(&self) -> &DataDeviceState {
        &self.data_device
    }
}
impl PrimarySelectionHandler for App {
    fn primary_selection_state(&self) -> &PrimarySelectionState {
        &self.primary
    }
}
impl ClientDndGrabHandler for App {}
impl ServerDndGrabHandler for App {
    fn send(&mut self, _: String, _: OwnedFd, _: Seat<Self>) {}
}
impl OutputHandler for App {}

/// The globals. `device` is the render node the apps and we share.
pub fn globals(dh: &DisplayHandle) -> (CompositorState, XdgShellState, ShmState) {
    XdgDecorationState::new::<App>(dh);
    ViewporterState::new::<App>(dh);
    OutputManagerState::new_with_xdg_output::<App>(dh);
    (CompositorState::new::<App>(dh), XdgShellState::new::<App>(dh), ShmState::new::<App>(dh, vec![]))
}

pub fn syncobj(dh: &DisplayHandle, node: &str) -> Option<DrmSyncobjState> {
    let file = std::fs::OpenOptions::new().read(true).write(true).open(node).ok()?;
    let fd = DrmDeviceFd::new(smithay::utils::DeviceFd::from(OwnedFd::from(file)));
    smithay::wayland::drm_syncobj::supports_syncobj_eventfd(&fd).then(|| DrmSyncobjState::new::<App>(dh, fd))
}

delegate_compositor!(App);
delegate_xdg_shell!(App);
delegate_xdg_decoration!(App);
delegate_shm!(App);
delegate_dmabuf!(App);
delegate_drm_syncobj!(App);
delegate_seat!(App);
delegate_data_device!(App);
delegate_primary_selection!(App);
delegate_output!(App);
delegate_viewporter!(App);
