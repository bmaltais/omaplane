# The app host in Blood: where it stands (2026-12-28, Blood 0.0.25, libwayland-server, RTX 3090)

A Wayland server in Blood with no C of ours. **Tried** = run here; **read** = from documents or source only.
`tools/build.sh`, then `tools/check.sh` (about 30 s, nothing reaches the screen; needs foot and, with PyGObject,
GTK 4, GTK 3 and libadwaita).

## What works (tried)

- In `check.sh`: foot (keys, shift, selection, wheel, resize, close, what changed), two apps with one killed, seven
  badly behaved clients, a GTK 4 menu (under its button, a click chooses, Esc and a click outside close it),
  nothing left afterwards, no CPU tick at rest. It passes with `--asan` too.
- Also there, by `tools/bars.sh`: a bare GTK 4 or GTK 3 window draws no title bar; one that brings a header bar
  (GTK 4, GTK 3, libadwaita) keeps it. Two decoration protocols are offered, both answering "server side":
  `xdg-decoration` (foot, Chromium) and `org_kde_kwin_server_decoration` (the only one GTK speaks;
  `protocols/server-decoration.xml`). The second changed nothing for foot or Chromium 159 (tried once by hand:
  same pictures, same `xdg-decoration` exchange; Chromium's GTK binds it and makes no object).
- Tried once, by hand, not in the checks: **Chromium 159** draws a page, takes a click and typed text, resizes and
  closes; the same with `--disable-gpu` and without (the GPU process fails and the processor draws). GTK 4 with its
  default renderer draws its window.
- The server and a window of our own in one program, one `poll` for both: libwayland-client and -server link
  together, a second package takes `host` as a `.Path` dependency, foot drew 9 layers while the window was open in a
  hidden sway. The try was in a scratch folder and is not kept; the loop is below.

Lines of Blood, without blanks and comments: the host 1 930 (of it the `wire*.blood` files, all the unsafe code,
530), the stand-in drawer 190, tests 80. Tools (bash, Python) 450.

## Gaps met in Blood (none needed C)

- No way to read C's inline protocol tables: xdg-shell's are written by hand as data, and a test holds them
  against `wayland-scanner`. Events go through `wl_resource_post_event_array`, the generated senders being inline.
- No mutable globals: the state sits in a `std.hot` box that each callback takes and puts back. A callback that
  comes while it is out finds nothing, so it must never be out across a dispatch.
- Every `@c_fn` callback provides all its services again; `std.Unsafe` only at `main`, a test or an export.
- A closure given to `with_box` uses no services here; code that needs them takes the value out.
- C structures are built in `calloc`ed memory through `std.ffi.MutPtr`; `struct pollfd` is packed into a `u64`.

## What an app still cannot do

- Hand over a picture from the graphics card (`linux-dmabuf`); only shared memory, ARGB and XRGB.
- Clipboard and drag and drop (the objects exist, nothing is offered), primary selection.
- Set the pointer's picture (ignored), type through an input method, touch.
- Scale other than 1 (no `wp_viewporter`, no fractional scale), buffer transforms (ignored).
- Make an app draw no title bar of its own when it insists: "server side" may be ignored (Chromium with its own
  frame, see `../blood/NOTES.md`; any header bar). Also not done:
  `set_minimized`, the window menu, the `resizing` state while an app's `resize` is followed.
- Have a popup kept on screen or moved (xdg-shell version 2; constraints ignored).
- Get the user's keyboard layout: the host reads `XKB_DEFAULT_*`, not the compositor's keymap.
- X11 apps.

## How practical the rest looks

- **Pictures from the card (dmabuf): practical, the largest next piece.** Read: it needs `zwp_linux_dmabuf_v1`
  (version 4, so that Mesa and NVIDIA learn the device), the import in our Vulkan (five extensions, all listed by
  this driver; the list is in `prototype/blood/NOTES.md` on `prototype/blood-pure`), waiting for the app's drawing
  (`linux-drm-syncobj`, which NVIDIA wants) and a picture kind in the shader. Why practical: the Rust prototype
  imports on this card (through wgpu 30), and our drawing already is Vulkan from Blood. Never tried from Blood.
  The file descriptors arrive with the requests (today we close them); several planes and waiting are where a
  first try is likely to fail.
- **Chrome: works today, slowly** (tried, above): drawn by the processor and copied here. Its own card drawing
  waits for dmabuf. Not tried: its menus, video in it, hours of use. It needed no protocol we lack.
- **Video: needs `wp_viewporter` first** (tried: `mpv --vo=wlshm` refuses without it; it is small). Then software
  video works in principle, with a copy of every frame by the processor. Smooth large video wants dmabuf, NV12
  and frame timing (read). Without `--gpu-context=wayland`, mpv falls back to the real screen (`drm`) when it
  cannot use ours: never run it here without that.
- **X11 apps: practical and late.** Read: `xwayland-satellite` (a separate program, not installed here) needs only
  `xdg_wm_base` and `wp_viewporter`, so no X window manager of ours. Not tried.
- Overall: the protocol part is plain work that Blood does without trouble; the unknowns are dmabuf and the
  behaviour of one app after another.

## The calls for the next step (a terminal on a slab)

`src/apps.blood` is the handle; `src/api.blood` the plain data. Take `host` as a `.Path` dependency with
`allow_ffi: true` (a workspace), and provide `host.wire.Native` under `std.Unsafe` in `main`. In the try,
`blood check` passed on the workspace and the other package read scenes, titles, pixels and `changed`.

```
let apps = match host.apps.Apps.open("omaplane-host") { .Ok(a) => a  .Err(why) => ... }
apps.fd()                 // poll it beside the window's descriptor
apps.serve()              // when readable; never sleeps
apps.command(c)           // host.api.Command; events have left when it returns
apps.take() / put(h)      // read the state; put it back before any other call on `apps`
apps.close()
```

Start an app with `WAYLAND_DISPLAY=omaplane-host` **and `DISPLAY` removed**, or it may open on the real screen
(`std.sys.spawn_io` does not wait for the child; read, not tried).

**Picture, size, changes.** While `h` is out:

- `h.window_numbers()`; `h.windows[h.window(win) ?? ..]` has `title`, `app_id`, `pid`, `mapped`.
- `h.scene(win)`: `win_w win_h` is the window (size the slab by this; it does not change when a menu opens),
  `x y w h` the rectangle with popups, `layers` bottom first. A layer's `x y` are from the window's corner and may
  be negative or reach past it (shadows, borders): clip those with `popup: false` to the window.
- A layer's pixels: `h.surfaces[h.surface_index(l.surface) ?? ..].picture`: `w h` in pixels, `pixels` as bytes
  `b g r a` with alpha multiplied in, and `changed` (`Rect`, `w == 0` for none): what was drawn since the last
  `Taken`. A surface you have no texture for, or of a new size, is uploaded whole.
- `h.changes` goes up whenever there is something to do: pixels, a place, a popup, or an app waiting for `Taken`.
- After drawing a shown frame, `command(.Taken { win })` for each window shown: that clears `changed` and lets
  the app draw again. Not once per loop turn; a hidden slab sends none and its app rests.

Added for the desk (2026-12-28): `.Mods` and `.Repeat` (the drawer's own, instead of the host's guesses),
`.Focus { win: 0 }` for no window, `Apps.keymap(text)` (the drawer's layout), and `Apps.taken(wins)`, which
says `Taken` for several windows at once without losing what a later one drew.

**Input.**

- `.Motion { win, x, y }`: from the window's corner (a point in the `scene` picture plus `scene.x y`). `win: 0`
  when the pointer is over no app. While a button is held keep sending the same `win`, past its edges too.
- `.Button { code, down }` (272 left, 273 right), also presses over no app: they close open menus.
- `.Wheel { dx, dy }` in notches; `.Key { code, down }` in evdev codes, presses and releases; `.Focus { win }`
  on a click; `.Resize { win, w, h }`; `.Close { win }`.
- `desk`'s `window.blood` gives none of the raw material yet: it passes the left button only, no wheel, and a
  key as its character on press. It must pass button codes, the wheel, and each key's evdev code
  (`uint(args, 2)`) down and up.

**One loop.** `window.blood` blocks in `wl_display_dispatch`; it needs the two calls below
(`wl_display_prepare_read`, `dispatch_pending`, `flush`, `get_fd`, `read_events`, `cancel_read`; tried):

```
fn prepare(win) -> i32 {        // before sleeping
    while Wl.prepare_read(d) != 0 { let _ = Wl.dispatch_pending(d) }
    let _ = Wl.flush(d)
    Wl.get_fd(d)
}
fn finish(win, readable) {      // after
    if readable { let _ = Wl.read_events(d) } else { Wl.cancel_read(d) }
    let _ = Wl.dispatch_pending(d)
}
// struct pollfd { int fd; short events; short revents } as a u64, POLLIN = 1
let fds: Vec<u64> = [prepare(win).to_u32().to_u64() + (1u64 << 32), apps.fd().to_u32().to_u64() + (1u64 << 32)]
let got = Poll.poll(mut fds, 2u64, timeout)   // extern service, "poll"
finish(win, got > 0 && fds[0] >> 48 != 0)     // always, also when nothing came
if got > 0 && fds[1] >> 48 != 0 { apps.serve() }
```

Drain the window's own event queue before `prepare`, or the loop sleeps on events already read.

**Not verified:** Qt; any app over hours; a scale other than 1; two windows of one app; subsurface-heavy apps
beyond foot's title bar; many windows (lookups are linear); the Apps calls driven by a real drawer.
