//! A virtual pointer that stays for the whole of a check, so that the window has time to see it.
//! Reads one command per line: `to X Y`, `down`, `up`, `wheel NOTCHES`, `sleep MS`.
//! It refuses to run except inside `tools/headless.sh`.
use std::io::BufRead;
use std::time::Duration;
use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::{wl_pointer, wl_registry, wl_seat};
use wayland_client::{Connection, Dispatch, QueueHandle, delegate_noop};
use wayland_protocols_wlr::virtual_pointer::v1::client::zwlr_virtual_pointer_manager_v1::ZwlrVirtualPointerManagerV1;
use wayland_protocols_wlr::virtual_pointer::v1::client::zwlr_virtual_pointer_v1::ZwlrVirtualPointerV1;

struct State;
impl Dispatch<wl_registry::WlRegistry, GlobalListContents> for State {
    fn event(_: &mut Self, _: &wl_registry::WlRegistry, _: wl_registry::Event, _: &GlobalListContents, _: &Connection, _: &QueueHandle<Self>) {}
}
delegate_noop!(State: ignore wl_seat::WlSeat);
delegate_noop!(State: ignore ZwlrVirtualPointerManagerV1);
delegate_noop!(State: ignore ZwlrVirtualPointerV1);

fn main() {
    let headless = std::env::var("OMAPLANE_HEADLESS").unwrap_or_default();
    if headless.is_empty() || std::env::var("XDG_RUNTIME_DIR").ok().as_deref() != Some(headless.as_str()) {
        eprintln!("refusing: only inside tools/headless.sh");
        std::process::exit(1);
    }
    let conn = Connection::connect_to_env().expect("no compositor");
    let (globals, mut queue) = registry_queue_init::<State>(&conn).expect("no registry");
    let qh = queue.handle();
    let seat: wl_seat::WlSeat = globals.bind(&qh, 1..=1, ()).expect("no seat");
    let manager: ZwlrVirtualPointerManagerV1 = globals.bind(&qh, 1..=2, ()).expect("no virtual pointer");
    let pointer = manager.create_virtual_pointer(Some(&seat), &qh, ());
    queue.roundtrip(&mut State).unwrap();
    let start = std::time::Instant::now();
    for line in std::io::stdin().lock().lines() {
        let line = line.unwrap();
        let f: Vec<&str> = line.split_whitespace().collect();
        let n = |i: usize| f.get(i).and_then(|s| s.parse::<i32>().ok()).unwrap_or(0);
        let t = start.elapsed().as_millis() as u32;
        match f.first().copied() {
            Some("to") => pointer.motion_absolute(t, n(1) as u32, n(2) as u32, 1920, 1080),
            Some("down") => pointer.button(t, 0x110, wl_pointer::ButtonState::Pressed),
            Some("up") => pointer.button(t, 0x110, wl_pointer::ButtonState::Released),
            Some("right") => {
                pointer.button(t, 0x111, wl_pointer::ButtonState::Pressed);
                pointer.button(t + 1, 0x111, wl_pointer::ButtonState::Released);
            }
            Some("wheel") => pointer.axis_discrete(t, wl_pointer::Axis::VerticalScroll, 15.0 * n(1) as f64, n(1)),
            Some("sleep") => std::thread::sleep(Duration::from_millis(n(1) as u64)),
            _ => continue,
        }
        pointer.frame();
        queue.roundtrip(&mut State).unwrap();
        std::thread::sleep(Duration::from_millis(80));
    }
}
