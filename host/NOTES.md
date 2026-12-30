# The app host in Blood: where it stands (2026-12-28, Blood 0.0.25, libwayland-server, RTX 3090)

A Wayland server in Blood with no C of ours. **Tried** = run here; **read** = from documents or source only.
`tools/build.sh`, then `tools/check.sh` (about 30 s, nothing reaches the screen; needs foot and, with PyGObject,
GTK 4, GTK 3 and libadwaita).

## What works (tried)

- In `check.sh`: foot (keys, shift, selection, wheel, resize, close, what changed), two apps with one killed, seven
  badly behaved clients, a GTK 4 menu (under its button, a click chooses, Esc and a click outside close it),
  nothing left afterwards, no CPU tick at rest. It passes with `--asan` too.
- In the daily check (`daily.sh`, since gone): mpv and **Chromium 159** drawing on the card (figures in `../desk/NOTES.md`).
  GTK 4 with its default renderer draws its window (tried once, by hand).
- Also there, by `tools/bars.sh`: a bare GTK 4 or GTK 3 window draws no title bar; one that brings a header bar
  (GTK 4, GTK 3, libadwaita) keeps it. Two decoration protocols are offered, both answering "server side":
  `xdg-decoration` (foot, Chromium) and `org_kde_kwin_server_decoration` (the only one GTK speaks;
  `protocols/server-decoration.xml`). The second changed nothing for foot or Chromium 159 (tried once by hand:
  same pictures, same `xdg-decoration` exchange; Chromium's GTK binds it and makes no object).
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

## Pictures from the card (dmabuf), branch `prototype/blood-dmabuf`

Tried (2026-12-28, RTX 3090, NVIDIA 620.85.02, `vkcube --wsi wayland` 256x256): `zwp_linux_dmabuf_v1` version 4
with feedback (`src/buffers.blood`), the import without a copy (`../engine/src/gpu_dmabuf.blood`), the cube
on a slab; 0 bytes sent per frame, no validation message from the desk, no Xid; after the app was killed its
descriptors were gone (dmabufs 3 to 0) and card memory had not grown (267 MiB). Device extensions used:
external_memory_fd, external_memory_dma_buf, image_drm_format_modifier, queue_family_foreign,
physical_device_drm. All checks of both folders passed.

**Waiting for the app's drawing** (`src/sync.blood`): a commit whose picture is not drawn yet is set aside whole
and applied when it is (order kept per surface; a parent waits for its synchronised subsurfaces); the last
finished picture stays and nothing of ours blocks. With `linux-drm-syncobj` the acquire point is watched in the
event loop (`drmSyncobjEventfd`) and the release point signalled once the drawer no longer reads the buffer.
Without it the dmabuf descriptor is polled for its write fence.

- Tried: `../desk/tools/card.sh` (in `check.sh`): a client that signals late on purpose (red while
  unfinished never shows, the old picture stays, the desk draws meanwhile, the old buffer's release point is
  signalled only after) and one whose point never comes, killed while waited for. The check fails when the wait is
  taken out. No validation message from the desk. `vkcube` sets both points every frame (233 in 4 s).
- **Not tried:** the implicit-fence wait ever waiting (NVIDIA attaches no fence; no test uses it, `late.py plain`
  is written and unused), subsurfaces on the card, `create` with a buffer that can be made, bind 4 refusals,
  `import_failed` other than through the four shown cases below.

**A badly behaved or leaking app** (tried; `tools/rogue_card.py rules` is run by hand now, `churn` in `card.sh`; vkcube
drawing beside): 26 broken rules each end only that client with the protocol's code (sizes, planes, offsets,
strides, modifier, format, no dmabuf, params used twice, every explicit sync error); `create` answers `failed`;
buffers whose numbers pass but do not describe the memory (another layout or stride) are drawn as noise or
refused by the card, never past the app's memory; no validation message, no Xid. One app may have us hold 256
descriptors (unfinished params and buffers together), all apps together what the drawer says
(`Apps.allow_held`). The desk raises its soft limit of open files to fit 64 such apps (33 792, or the hard
limit) and starts apps with the limit it had: with eight apps holding 250 each, a ninth still hands over its
picture (tried with `rogue_card.py greedy`, no longer in a check). libwayland closes a pool's descriptor, so shared memory pools hold none. 1000 pictures of a new `wl_buffer` each: descriptors 62 to 62, card
memory 273 to 273 MiB; after a kill at rest and one mid-picture both are back where they were.

**Crop and size (`wp_viewporter`, `src/viewport.blood`; tried, pictures in `check.sh` and `card.sh` part `view`):**
the drawer gets each layer's source rectangle and stretches it in one sampling of the app's own picture; no
second copy. A cropped part that is filtered is taken half a texel in at its cut edges, so nothing cut off shows.

**Apps never outlive us** (tried): the desk ends their process groups when it closes, and `setpriv --pdeathsig`
sends each SIGTERM when the desk is killed or crashes (vkcube went on for ever, a core each). Not their own
children's: those end with their parents as a rule.

**Frame callbacks** are the drawer's to send (`apps.taken`): the desk sends them only to windows in view
(`../desk/NOTES.md`). A new title or app id counts as a change, so a drawer hears of it though nothing is drawn.

**mpv in a test:** only `--vo=gpu-next --gpu-context=waylandvk` (or `--vo=dmabuf-wayland`), `--ao=null`, our
socket answering (`../desk/tools/ours.sh`): else it takes the real screen.

**Left:** the same figures with shared memory, to compare; `--vo=dmabuf-wayland` (NV12) is untried.

Intel and AMD (read, not tried): they give implicit fences, so the polling path would carry clients without
syncobj; their modifiers may have several planes (compression), which are not offered. Card pictures have no mip
levels: soft only down to about half size.

## A process of its own (`desk --host`, step 3.3a of the workbench's design-host.md)

`desk --host` is the apps' Wayland server without a desk: a host started by hand, which waits for one. A desk
starts its own since step 3.3e and takes a waiting one over since 3.4a, both below (`--host-apart`, the option of
a desk that showed a hand-started host, is gone: that is the ordinary way now).

- **Words:** `src/apart_words.blood`, one SEQPACKET packet a message, over a socket in `$XDG_RUNTIME_DIR/omaplane/`
  (folder 0700, `SO_PEERCRED`). Unsafe code: `src/wire_sock.blood`, and `src/wire_shared.blood` for the files below.
- **The desk's side is a mirror**: a `Host` behind the same `Apps` handle, filled as windows of another computer
  are (`far.blood`), so `plane.blood` and the hands know no difference. A card buffer's descriptor crosses once.
- **Release:** fences and release points stay in the host. A replaced picture is held until the desk says it has
  read the message that came after it (`Got`, sent after `Imports.settle`). A full socket is not waited on: a window
  is built again later from what it is by then, and nothing is tagged for release until all has been said.
- **Without a desk** every replaced picture goes back at once, keys and buttons held are let go, and the apps get no
  frame callbacks, as out of sight.
- **Not there then:** the hand (since 3.3c), the host starting the apps (3.3d), and a desk that ends without them
  (3.4a), all below.

**Tried** (`../desk/tools/apart.sh`, about a minute; RTX 3090, hidden sway, 2026-12-30): vkcube through the host
turns; its desk killed with SIGKILL, a new one shows the same cube turning, five times; no Xid, no validation message
(`tools/validate.sh tools/apart.sh`). `late.py`'s buffer is given back once the desk has read past it. 300 new
buffers: the host's descriptors 17 after 100 and after 300, the desk's 52 and 52; back to 14 and 51 when the app is
gone.

**Commit to the desk having it** (`tools/stamp.py`, 300 commits a run, one a frame, two warm runs each; ms; the point
measured is where `plane.blood` takes the window in):

| | median | 95th | 99th |
| --- | --- | --- | --- |
| apps served by the desk | 0.025, 0.026 | 0.037, 0.036 | 0.096, 0.098 |
| through `desk --host` | 0.045, 0.044 | 0.061, 0.061 | 0.070, 0.081 |

So the second process adds about 0.02 ms at the median and at the 95th; the limit was 1 ms. Not measured: key to
foot's next picture, three views while a window is dragged, the memory of both processes (design, section 6).

## Copy and paste (`src/clipboard.blood`, check `tools/clip.sh`)

A selection is an **offer**: a list of types and a source that gives the bytes when a reader asks. The source is an
app here or whatever the drawer holds (`Apps.clips` and `Apps.clip`, `host.api.Clip`), later another computer may
be one. The reader's pipe is handed to the source, so nothing is copied, held or read by us: a source that never
answers or a reader that never reads costs the desk nothing. Types are passed on as they are (a password manager's
secret hint too); neither they nor the bytes are logged.

- Two boards, clipboard and primary selection (`zwp_primary_selection_device_manager_v1`).
- Only the app with the keys gets an offer; an older offer still asked for gets an empty pipe.
- **Data-control** (`ext_data_control_v1`, `zwlr_data_control_v1` version 2, `src/wire_control.blood`): the same
  offers for a program without a window (`wl-copy`, `wl-paste`, a clipboard manager). Every app may read, set and
  watch both selections at any time, as on Hyprland (decided 2026-12-28): the rule above holds for the plain
  protocols only. No serial; a set counts from now, so an app's earlier input no longer serves it. A source is set
  once (`used_source`). `wl-copy --clear` empties what was copied on the plane, not what was copied outside.
- **A window of one pixel** is lent the keys when it is mapped (`lend_keys`): wl-clipboard's way without
  data-control, which would else wait for ever. It hears enter and leave; who has the keys hears nothing. Any other
  program that waits in a larger window for the keys shows as an app and gets them by a click, as before.
- A copy needs a serial the app was given, not older than the selection's: a copy made elsewhere since outdates an
  app's last input, as on other compositors.
- **The source closes:** the selection here is empty. No copy is kept by us; a clipboard manager outside that has
  taken it over offers it again, and that is heard inside like any other copy.
- At most 128 types of 255 bytes, and 64 requests to the drawer's source not yet taken by the drawer.

## Drag and drop (`src/drag.blood`, `src/drag_wire.blood`)

`wl_data_device.start_drag` as the protocol says it. `drag.blood` is the order of things on plain data: what was
heard goes in (`Dnd.hear`), what is to be said comes out; `drag_wire.blood` speaks to the apps.

- A drag starts only while the button whose press its serial names is held; any other start is answered with the
  source's `cancelled`. From then on the pointer is the drag's: the app that had it gets `leave`, and every motion
  of the drawer goes to whatever surface is under it, in any window, as `enter`, `motion` and `leave` of the data
  devices.
- Action: Ctrl copies, Shift moves, else what the target prefers, else the first both can. A source that says none
  (or an app before version 3) copies.
- Let go where a type and an action are taken: `drop`, then `dnd_drop_performed`, and `dnd_finished` when the
  target says `finish`. Anywhere else: `cancelled`, the app keeps its thing. A dropped offer destroyed without
  `finish` is `cancelled` too.
- Esc calls it off (`Command.DragCancel` does, for a drawer that loses the pointer). No key reaches an app during a
  drag, only the modifiers.
- No app can keep the pointer: the drag is over at the button's release or a press of it, whatever the apps answer
  or do not, and when its source ends.
- The icon surface (`Host.drag_icon`, placed from the pointer, moved by its commits' offsets) is the drawer's to
  draw. `tools/drag.sh` shows the lot on the wire.

**Real apps** (tried by hand in a hidden session, 2026-12-29; Nemo 6.8, Chrome 159, zenity 4.2; nothing of ours
failed): a file from Nemo onto a page (the page got its name and size); a link and a picture from a page into a GTK 4
text field (the address arrives); a tab moved along Chrome's tab bar (Chrome does that itself, no drag); a tab pulled
out. For that last one Chrome would use `xdg_toplevel_drag_v1`, which we do not offer: it falls back to an ordinary
drag of its own type `chromium/x-window-drag` with a thumbnail, is told `cancelled` when let go over nothing, and then
opens the tab in a new window (Chromium's `ShouldDragWindowUsingSystemDnD` and the wire). The new window is placed
as any new window is, not where it was let go.

**Not done:** drags to and from the desktop around the desk (that needs the desk's own `start_drag` and `enter` on
the outer compositor), and `xdg_toplevel_drag_v1` (the window itself following the pointer, and staying where it is
let go).

## Scale (`src/scale.blood`)

The drawer says at what scale a window is seen (`Command.Scale`, in 120ths); the host passes it on and the window
keeps its size in units.

- `wp_fractional_scale_v1`: `preferred_scale`; the app answers with a larger buffer and `wp_viewporter`'s
  destination at its size.
- `wl_surface` 6 (`wl_compositor` 6, so from version 5 `attach` takes no offset and `offset` does):
  `preferred_buffer_scale`, the whole scale above.
- Neither: the `wl_output` it bound says that whole scale, and a mode that many times larger. One output serves all
  its windows, so it gets the largest of theirs (GTK 3).
- A window is configured at the size it has, before and after it hears a new scale, and ever after. foot, left
  to choose, keeps a size in buffer pixels, so its window shrank with every step; mpv rescales its last pixel size,
  and came back to 636x359 for a 640x360 window.
- A window that has drawn nothing yet is told the scale but not configured (the drawer tells a terminal its scale
  as its window is made, so that its first picture is already at it).

## What an app still cannot do

- Drag to or from the desktop around the desk (above).
- Show a pointer picture it keeps on the card (the arrow stands for it; shapes and shared memory pictures work),
  type through an input method, touch.
- Buffer transforms (ignored).
- Make an app draw no title bar of its own when it insists: "server side" may be ignored (Chromium with its own
  frame, see `../desk/NOTES.md`; any header bar). Also not done:
  `set_minimized`, the window menu, the `resizing` state while an app's `resize` is followed.
- Have a popup kept on screen or moved (xdg-shell version 2; constraints ignored).
- Get the user's keyboard layout: the host reads `XKB_DEFAULT_*`, not the compositor's keymap.
- X11 apps.

## How practical the rest looks

- **Browser and video:** work from the card (above). Not tried: hours of use, DRM video, sound under load.
- **X11 apps: practical and late.** Read: `xwayland-satellite` (a separate program, not installed here) needs only
  `xdg_wm_base` and `wp_viewporter`, so no X window manager of ours. Not tried.
- Overall: the protocol part is plain work that Blood does without trouble; the unknown is the behaviour of one
  app after another.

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

## xdg-activation (2026-12-28)

`xdg_activation_v1` (`src/activation.blood`). `set_serial`, `set_app_id` and `set_surface` of a token object are
taken and not asked: a token is good when its client has the keys, or when the drawer makes it (`Host.token`, for a
start). `activate` only counts (`Window.calls`, `Window.called`); what is done is the drawer's. `check.sh` asks
with no token, a good one, one of a client without the keys and a used one (`tools/activate.py`).

## Shared memory pictures through the host (step 3.3b, 2026-12-30)

- **One memory file a surface** (`src/shared.blood`), sealed against shrinking and growing. The host copies what the
  app drew into it and gives the app's buffer back; the desk checks seals and size, keeps the descriptor and maps
  the file only while it uploads (`std.ReadMap`: it is the way to a `[u8]`). A new size is a new file. The app's
  own pool never crosses.
- **No half picture:** a file is written only when the desk has read past the last message that named it for
  something drawn (`Got`). A commit before that is *owed*: its buffer is held, a newer one takes its place (the
  older goes back at once), and the window is told when the copy is made. So an app that does not wait for frames
  never queues up and is never held below its old rate. A synchronised subsurface's commit is owed until its
  parent's.
- **Keymap** crosses as a sealed file (`Keymap`): the host typed with its own layout before, which with a virtual
  keyboard made every key another.
- Words are version 2: a desk and a host of 3.3a refuse each other.
- **Limits:** a desk that reads a picture again by itself (its card was full) does not mark the file busy, so that
  one picture can be half until the app draws there again. (An app that destroys an owed buffer is mended in 3.3c.)

**Tried** (`tools/apart.sh`, about 70 s): foot typed into, scrolled by the wheel, resized by a corner, maximised,
full screen, the same text in a new desk after SIGKILL, closed by its button; a GTK menu; card and shared memory
pictures by turns; 300 sizes (descriptors 17 and 52 throughout, one file mapped in the host, none in the desk or
after the app). A slow stand-in for a desk (`tools/standin.py`) read about 240 whole pictures of an app that never
waits, none torn or changed under it.

**Measured** (RTX 3090, hidden sway, two warm runs; ms, median / 95th / 99th):

| | desk serves | through `desk --host` |
| --- | --- | --- |
| a key to foot's next picture, 200 keys | 0.693/0.778/0.896, 0.685/0.790/0.870 | 0.778/0.874/0.928, 0.780/0.875/0.974 |
| commit (shared memory) to desk, 150 commits | 0.023/0.032/0.119, 0.025/0.117/0.182 | 0.047/0.118/0.138, 0.043/0.098/0.140 |
| whole pictures taken in 3 s, never waiting (400x300) | 8821, 8614 | 11657, 11591 |

The key's figure was taken with two lines printed for it (the key in `Apps.command`, the upload in `plane.upload`),
not kept. Memory with one foot (100x30): desk 310 MB serving itself; desk 305 MB and host 25 MB apart. A 1920x1080
XRGB copy takes 1.2 ms in the host (9.8 ms with the fourth byte set pixel by pixel).

## The hand through the host (step 3.3c, 2026-12-30)

Words are version 3.

- **Pointer:** `Hand` says the shape or the app's picture, whether it waits for a frame, what is dragged and the
  layers of its icon. Cursor and icon pictures are in sealed files as windows' are (card icons as buffers; a card
  cursor is the arrow, as before). The mirror copies the cursor's bytes out when it reads the message.
- **Copy and paste:** `Clip` is `host.api.Clip` both ways, a `Take`'s pipe beside it. The host never waits: what a
  full socket does not take stays in the host's news, under the old limits; with no desk a reader's pipe is closed.
  A new desk is offered what the apps hold; what its desktop holds wins. A desktop that holds nothing does not empty
  an app's selection, and what the old desk's desktop had selected is dropped with that desk.
- **Drag:** all in the host; the mirror keeps its button down from window to window. A desk that dies calls the drag
  off before its buttons are let go. Drags to and from the desktop outside are still done by neither way.
- **Activation:** the desk makes the token and tells the host (`Token`) before it sleeps; `Window` carries `called`.
- **A refused card buffer:** `Refused`, and the host ends that app.
- **A file the card had no room for** is named in `Got` (`keep`): the host does not write it until a later `Got`
  leaves it out.
- **A buffer destroyed while its copy is owed** (the protocol allows it) is copied into the host's own memory as it
  goes (a destroy listener on libwayland's `wl_shm` buffer), and into the file once the desk has read past it.
- **A replaced card buffer** is not given back while the desk was last told to show it (its window waits for a
  file). A desk that is gone takes its apps' pending calls to the front and to be moved with it. A host that is
  gone leaves nothing of its apps' offered outside. A pointer's picture over 1024 a side is the arrow.
- **Known, not mended:** an app and the desktop outside copying at the same moment can each come to believe the
  other holds the selection, until the next copy.

**Tried** (2026-12-30): `desk/tools/clip.sh` (drag; a drag called off by Esc and by the desk's death; a successor's
offers; an app asking for the front with a start's token and without; an app killed while it pastes, while it is
pasted from and while it drags, the others and the link going on) and `desk/tools/card.sh`, both with and without
the host (`OMAPLANE_APART=1`, `tools/window.sh`). `desk/tools/apart.sh`: `standin.py keep` and `drop`; a broken
rule and a buffer the card refuses each end their app while vkcube turns on; synchronised subsurfaces in shared
memory and on the card; 0 validation messages over all of it (`tools/validate.sh tools/apart.sh`). What the host
says and a desk takes, at its edges: `src/apart_tests.blood`. 100 copies, each pasted outside: descriptors desk 57
and 57, host 22 and 22; 100 drags, each dropped and read: the same. Also passed: `apps.sh` and `views.sh` with the
host; `pointer.sh` with and without; `far.sh` and `host/tools/check.sh`. `targets.sh` has no window and no app, so
the option changes nothing there.

**Measured** (two warm runs; ms, median / 95th): a key to foot's next picture, 200 keys, desk serves 0.675/0.756 and
0.671/0.743, through the host 0.774/0.889 and 0.771/0.874: as at 3.3b. Commit to desk (median / 95th / 99th): card
0.048/0.077/0.102 and 0.045/0.065/0.076, shared memory 0.047/0.102/0.163 and 0.046/0.128/0.222.

(Until step 3.3d, below, the desk started the apps itself.)

## Apps are the host's children (step 3.3d, 2026-12-30)

Words are version 4; the host's hello says its process number.

- **A start:** the desk builds the command as before (`launch`), but with an owner set it spawns nothing: the start
  gets a number that is no process's (`launch.UNBORN` up) and waits in `Launcher.orders`. `Start` carries program,
  words, environment, folder and log file; `src/apart_procs.blood` spawns it and says `Started` (the process) or
  `NotStarted`, before any window. The desk then puts the process in the number's place (`desk/src/ordered.blood`).
- **The desk never waits:** nothing is read for an answer; one that has not come after five seconds, looked at by the
  desk's timer, is "could not start", and what is started late is ended. A slab closed before its answer is the same.
- **A command too long for one packet** (64 KB), or with something a C program cannot take, is not sent: the person
  is told, the link stays. Neither environment nor words are logged.
- **An end:** `Ended` (code or signal) comes from the host, which collects; `End` asks it to end a group. It does
  so only for one it started and whose number no other process has since taken. A group is forgotten when empty.
- **The host's number** marks starts and shell notes and stands in `omaplane-N.desk`, so a new desk on the same
  host does not open the living shells a second time.
- **Quit:** the host disconnects the apps, ends their groups (SIGTERM, after a second SIGKILL) and ends. The desk
  waits for the link to close, at most three seconds. A killed host takes its apps with it (`setpriv --pdeathsig`);
  kept shells live on in tmux.
- Terminals brought back and command lines start the same way; the link to another computer and the shells' own
  `tmux` calls stay the desk's.

**Tried** (`desk/tools/apart.sh`, parts `parent fails starts`): a cube, a terminal and a `sleep` are the host's
children, a new desk opens none anew, a killed host leaves none; a start too long, one whose log cannot be opened
and one a stopped host does not answer are each told; 100 starts and ends: descriptors host 14 and 14, desk 51 and
51, mappings as before, no zombie. `apps.sh` and `shells.sh` pass with and without the host.

## Every desk starts its own host (step 3.3e, 2026-12-30)

A desk with a window has its apps served by a host of its own. `--host-here` serves them in the desk, as a film does
(it is one run, nothing of it is to be outlived); the far end of another computer and the runs without a window are
as they were.

- **Link:** the desk makes a socket pair and starts itself as `desk --host-own NAME` with one end as standard input.
  No name is looked up, so a desk cannot attach to another's living host and two desks need nothing from each
  other. The program is `/proc/self/exe`, so a second host is the same build as the first.
- **Name:** the host takes the desk's process name (NAME): a kept shell's owner counts as alive only under that
  name (`launch/src/keep.blood`).
- **Time:** the host is started first thing, and comes up while the window does.
- **A host that is gone:** its apps are gone with it. The desk says so on the plane, starts another, tells it the
  card, keymap, modifiers and layout, key repeat and the desktop's clipboard, and kept shells come back in their
  groups. After three in a row that lived under 30 s the desk serves the apps itself; while programs of another
  computer are shown it cannot, and says to restart. One that cannot be started, or does not answer: the desk
  serves the apps itself. `OMAPLANE_NO_HOST` makes a host end at once, for the check.

The window checks run this way by default, `OMAPLANE_HERE=1` the old way (`desk/tools/window.sh`).

**Cost** (RTX 3090, hidden sway, 2026-12-30, two warm runs each way; ms, median / 95th / 99th):

| | desk serves (`--host-here`) | own host |
| --- | --- | --- |
| a key to foot's next picture, 200 keys | 0.756/0.882/0.994, 0.742/0.869/1.173 | 0.866/1.205/1.582, 0.862/1.021/1.195 |
| commit (card) to desk, 150 commits | 0.025/0.036/0.099, 0.025/0.035/0.122 | 0.049/0.080/0.105, 0.050/0.072/0.099 |
| commit (shared memory) to desk, 150 commits | 0.027/0.047/0.236, 0.026/0.035/0.136 | 0.053/0.135/0.206, 0.053/0.164/0.344 |
| pictures a second, a window dragged, three views | 57.2/56.6/56.6, 56.9/56.6/56.2 | 56.2/55.9/55.9, 56.9/56.6/56.6 |
| processor per picture in that drag, µs, median per view | 686/648/648, 679/639/676 | 713/632/596, 645/673/634 |
| memory in that drag, MiB | desk 329, 327 | desk 307 and host 48 |

The limit was 1 ms more at the median and at the 95th: kept. In the drag the three terminals only sleep, so the host
has next to nothing to do (0.0 % of a core; the desk 27 % either way). The first picture comes after 1178 ms with a
host of its own, 1172 ms with `--host-here`, 1162 ms in the build before (medians of 8 warm starts; min to max
1142-1217, 1162-1218, 1141-1191).

## The host outlives its desk (step 3.4a, 2026-12-30)

A desk that is killed, crashes or ends by SIGTERM leaves its host and apps. No new message: the words are still
version 4. Closing the last window and the quit action ask, when app windows are open, whether to leave them so
too (`../desk/src/ask.blood`, check part `quit`); else, and when closing is chosen, they end them.

- **Waiting:** without a desk the host listens at `$XDG_RUNTIME_DIR/omaplane/host-PID`; with one it does not, so a
  host with a living desk can be dialled by nobody. It lets go of keys, buttons and modifiers, takes pointer and
  keyboard focus away, calls a drag off, closes menus, gives replaced buffers back and sends no frame callbacks.
- **Ends:** a desk's own host, 5 s after it has neither desk nor app (a program that is connected, with a window or
  not, or one it started that still runs), or at once on `Quit`; it takes its socket, the apps' socket and `omaplane-N.desk` with it. One started by hand only on
  `Quit`.
- **Its error output** is still the first desk's; writing to a pipe nobody reads must not end it (SIGPIPE ignored,
  and started programs get the default again).
- **A new desk** (`desk/src/hosting.blood`) dials the waiting sockets before it starts a host of its own. The first
  to be let in has the host (it stops listening); the other sees the link close and takes the next, or starts its
  own. A socket whose process is gone is removed. A host of another version of the words hears nothing and is
  said on the error output.
- It draws nothing of the apps before the host's `All`, or 2 s. Keymap, modifiers, repeat, card, focus and the
  outside clipboard reach the host as at any start.
- **Kept shells:** their notes now end with the terminal's process, so the new desk knows which window shows which
  (closing the slab ends the shell). One whose terminal ended meanwhile is left, and opened anew.
- **A browser told to end while no desk is there** took 5.6 s to go (Chrome, once measured); why is not known.

**Not yet** (3.4c): a newer build reaching a host that is taken over (it runs the one it started
with until its last app ends); logout; a desk that is stuck. With several hosts waiting, one desk takes one; the others wait for more desks. A desk killed in
the millisecond between asking for a terminal and hearing of it leaves a note without the process, and the next
opens a second terminal on that shell.

**How Omarchy starts programs** (read, not tried): `omarchy-launch-app` (the menu's launcher and the key bindings)
runs `systemd-run --user --scope --slice=app-graphical.slice`, `uwsm-app` makes a scope too unless told otherwise,
and a uwsm service has `ExitType=cgroup` (`/usr/share/uwsm/modules/uwsm/main.py`). A scope is not bound to one
process (systemd.scope(5)), so a killed desk does not take its host along; and the host is started in a session of
its own (`launch/src/spawn.blood`), so a hang-up or Ctrl+C in the desk's terminal does not reach it. Two things do end both: logout, since
`app-graphical.slice` is `PartOf=graphical-session.target`, and probably the kernel running out of memory in that
scope (`OOMPolicy`, default `stop`), which a host in a scope of its own would escape. Neither is mended.

A desk started by *Start at login* (`omaplane.service`) starts its host with `systemd-run --scope` in
`app-graphical.slice`, as a desk started by hand is placed: a crash ends the unit's processes and not the host's,
and logout ends the slice (`../desk/tools/login.sh`, with a systemd of its own).

**Tried** (`../desk/tools/apart.sh`, parts `own other left stays popup`; RTX 3090, hidden sway): foot, Chrome and
mpv through four ends of the desk (SIGKILL and SIGTERM by turns): the same three processes and host, three windows,
each takes keys; a terminal that printed meanwhile shows its last state; descriptors the same after the fourth as
after the second (host 31, desk 58); no Xid, no validation message. Not tried: the desktop entry itself (nothing
was started in a real session), hours without a desk.

**Restart and versions** (`../desk/src/restart.blood`, check `../desk/tools/apart.sh` part `restart`): the desk
shuts its link for writing and waits for the host to close before it replaces itself. Closed outright, a picture
on its way ended the link with the last note unread, and the keys were lost.

## Places (step 3.4b, 2026-12-30)

Each window comes back as it was: number, place, size, floating, tile, group, maximised (with its border or
without), the view it filled, keys, and the start it came from.

- **Note:** the desk writes one line of text a window (`desk/src/noted.blood`) when something of it changes; the
  host keeps it on the window, does not read it, and says it to the next desk before the window. At most 4096 bytes;
  one that is longer, cut, or of another form (`place1`) is none. A reader passes over keys it does not know.
- **Words are version 5** (the `Note` message). An addition could not keep the number: a message of an unknown kind
  drops the link, and a hello's version must be equal. A host of version 4 that waits is left alone, as any other.
- **The note wins:** what a window had asked of the old desk (to be large, moved, seen) is not asked again.
- A window without a note (it came while no desk was there) is placed as a new one, after the others.
- **Not kept:** where a view of no named screen looks (it looks where a first window would have flown it), the
  focus of a desk thing, a mark of asking for attention, and a window on another computer (it ends with the desk).

