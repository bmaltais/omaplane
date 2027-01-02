# Notes: the desk in Blood (2026-12-28, Blood 0.0.25, Vulkan 1.3, sway 1.12, RTX 3090)

## Where it stands

- One program with everything: the desk and the board of parts, looks and undo, turning, and ordinary apps on
  slabs beside the desk (`./start.sh --app foot`). `../launch` is in the workspace, not used yet.
- Steps 1 (text), 2 (looks) and 3 (movement, keyboard, lean and zoom) of the plan are done; settings (step 5)
  without their panel.
- The comparison with the Rust (`compare.sh`, `settings.sh`) is gone: it guarded the port, which is finished, and
  every look the owner changes on purpose would differ. No saved pictures replace it: `alive.sh` holds the window
  against the offscreen pictures, and looks are judged by eye. When last run: at most 1 of 255 apart without
  lettering.
- `tools/alive.sh` (injected keys and pointer, eleven hidden sways side by side): every key, hits and drags at rest,
  leaning, zoomed, panned and turned, on desk and board, text editing, undo, window pictures equal to the offscreen
  ones, no frame and no CPU tick once settled, memory steady, another size, close.
- Movement cannot be compared as pictures (the Rust cannot be stopped at a time): the curve, the times and an
  interrupted movement are tested against the Rust's numbers (`../engine/src/anim_tests.blood`).

## The shape (what the next step builds on)

- **The plane** (`Plane`, `plane.blood`): the values (`Model`), the parts, the apps and their slabs.
  `Plane.start(commands)` starts an app on our socket; its window gets a slab by itself.
- **A view** (`Viewer`, `p.v`): page, camera, window size, pointer, focus, drag, which app has the keys
  (`p.v.hands`). Several windows may later look at one plane.
- **A slab is a part** (`APP`, name `slab.N`, `item` the window's number), after the page's own parts, so it is
  pointed at, focused, walked to and named as every part is. `layout` (input.blood) lists them; page parts keep
  their numbers, a slab is found again by its window.
- **A key goes to one place:** the app that has the keys (all but `Ctrl+Esc`), else the focused text field, else
  the page's keys.
- The board's page does not list or draw the slabs; their apps run on but get no frame callbacks there.

Still tied to one view, to change before a second window: the desk is centred in the window (so are the slabs'
first places), `parts` holds only the page shown, and `Plane.sync` answers one view's redraw.

## The console in the desk

- `console.mix` knows nothing of the desk; `desk.blood` turns its elements into parts and `sounding.blood` carries
  the messages. Matching a process to a slab is the desk's: parent processes, then the start's session, then
  `OMAPLANE_START`.
- New slabs keep clear of the four columns' place too (`room_kept`), so the console always has room for two apps.
  What the user moves counts where it lies.
- The console is an app (`console_app.blood`): where it is, whether it is open and floats and how high are its
  object's (on_the_plane.blood), as any window's; `Scene.stand` is where it is drawn. Closed, the mixer is shut and
  the loop does not redial.
- `console.at_start` off: the console starts closed (keeping.blood, `Plane.recall`).
- `tools/headless.sh` unsets `PULSE_*` and `PIPEWIRE_*`: no hidden desk reaches the person's sound. A check that
  wants sound starts a server of its own and hands it in (`tools/sound.sh`).
- A part is found again by its name after a relayout: column parts change their numbers when a column comes.
- Checks written against the old desk run with `--demo-sound`.

## Where it feels different from the Rust

- Keys as the Rust's desk view: Space leans, Enter presses. Held Space or Enter do not repeat (the Rust's do).
- Tab goes through the 7 keys and 4 dials; the Rust also stops on the lining and the meters, with no ring.
  Pressing those does not move the focus here.
- Shift with an arrow turns a dial 5 steps (the Rust's desk view: 1).
- Zoom and pan come from `prototype/lean` (the Rust version has only the lean key): O and L, I and K, dragging bare canvas.
  New here: Ctrl and the wheel, Ctrl and the arrows; a drag keeps the taken point under the pointer.
- Ctrl+0 brings the view home and leaves the look alone (since 2026-12-29; `look.reset` picks Moulded): straight down, with a slab beside the desk
  both in the window. Esc looks straight down and keeps the pan.
- As in the Rust: text goes to outlines at once when the view leaves rest and fades back over 180 ms. The two
  renderings at 100 % differ by up to 131 of 255 on glyph edges (about 4500 pixels by more than 8): the atlas is
  hinted, the outlines are not. Leaving rest it is covered by the movement; not judged by a person.

The Rust's element kind of lettering is 8 since 64b0520 (6 was both lettering and the leaning desk's solid);
`../engine/src/lists.blood` follows.

Board, beyond the Rust: menu items show a focus ring; the live field's text starts at the left, scrolls, and has a
selection; `B` switches (the Rust's `b`), `N` stays night.

## Turning (Blood only; the Rust has none)

The view has a turn beside tilt, zoom and pan (`View.turn`, degrees clockwise): the plane turns about the point
at the window's middle, then leans away from the viewer. No shader and no uniform layout changed: the sun, the
fill light and the way to the eye are turned against the plane on the processor (`engine.geom.into_plane`), so
they stay put for the viewer and shadows fall to the lower right at every turn.

- Right drag, or `Ctrl` and left drag: 0.4° a px across, 0.25° a px up. The near side follows the hand (drag
  right: against the clock; drag up: leans further), as MapLibre does. Under 4 px it is a click and does nothing.
- Let go within 4° of a quarter turn, it settles there; within 2° of straight down it looks straight down
  (added: `I` and `K` step by 5°, so a dragged lean could otherwise never be nought again).
- `E` `R`: 15° (`Shift` 5°); held, six such steps a second, never more than two ahead (reduced motion: the same, in jumps). `Ctrl+0` undoes the turn
  the short way; `Esc` and `Space` keep it.
- Not at turn 0, all text is outlines. Turn 0 is pixel for pixel as before, but for the line of keys.
- A held arrow of a slider or dial repeats; a held `Z` or `Ctrl+Z` does not.
- The title and keys are part of the plane and turn away with it. A line fixed to the window is a later
  decision. `B` shows the other page straight, not turned.
- Not judged by a person: the drag's direction and speed, held keys, text at 45° (Slug's coverage width grows
  by up to 1.4 there, so edges are a little softer). No touchpad, and not on Hyprland.

## What is carried over, rewritten, left out

- Untouched: the four WGSL files and the four set files, read from `../looks` at run time.
- Rewritten in Blood: everything else (about 3 800 lines with tests). No C of ours in the program.
- A set's numbers become one struct in `../kit/src/look.blood` (the board's parts in `look_parts.blood`), at start and
  after a change of a setting.
- Picking a look sets its own materials again, as in the Rust; after G or V the title says `(changed)`.
  `--no-glass` and `--velvet` are not changes, as there.
- Left out: the settings' panel, the tuner, your own presets' key (5), X (put back), the editor's messages in the
  window. On the board: the cards and menus only as drawn (a
  press chooses a menu item; nothing opens or closes); the system clipboard, input methods and dead keys in the
  field, double click and `Ctrl` with arrows by words.
- Only the parts that move are tweened (`../engine/src/anim.blood`); the solid layer is rebuilt each frame of a movement,
  a lean rebuilds tiles and globals, a zoom past 100 % also the meshes (finer curves).
- Design, not translation (these would help the Rust too): two layers, so a drag rebuilds and sends only
  about 75 quads plus text (and, when a value's box changes, the tiles), while the Rust rebuilds the whole page
  each frame; tiles filled by count-then-fill, no list per tile; kept buffers.

## Speed: Rust against Blood (first try; not measured since, git history has the long account)

`tools/speed.sh` (removed since, with `speed.py`; `--speed` stays in the program with no user), 2026-12-28 12:47, **provisional** (other work on the machine). Moulded by day, 1920x1080, 4x MSAA,
no lettering in either, same shaders; microseconds per frame, middle value (slowest 1 %). "Like for like" is the
first port (f6e8365), a translation. The dial rows are not the same work: the Rust rebuilds the whole page.

| Case | | Rust now | Blood like for like | Blood now |
|---|---|---|---|---|
| 1 desk, all rebuilt | processor | 506 (736) | 511 (744) | 254 (437) |
| | of it building / handing | 356 / 148 | 370 / 139 | 114 / 138 |
| | card | 301 | 303 | 278 |
| 10 desks, all rebuilt | processor | 3808 (7812) | 4822 (6388) | 2265 (3976) |
| | card | 1665 | 1664 | 1559 |
| 100 desks, all rebuilt | processor | 70314 (82681) | 46603 (54034) | 21584 (24253) |
| | of it building / handing | 59940 / 9444 | 37712 / 8816 | 12883 / 8509 |
| | card | 4274 | 4263 | 3992 |
| 1 dial turning, 1 desk | processor | 506 (736) | 49 (124) | 49 (143) |
| | card | 301 | 284 | 103 (111) |
| 1 dial turning, 10 desks | processor | 3808 | 74 (211) | 68 (195) |
| | card | 1665 | 1649 | 214 (220) |
| 1 dial turning, 100 desks | processor | 70314 | 272 (658) | 233 (521) |
| | card | 4274 | 3945 | 359 (367) |
| At rest, 3 s | | no frame, 0 ticks | no frame, 0 ticks | no frame, 0 to 1 ticks |
| Start to first frame, ms (middle of 5) | | 231 (266 with text) | 214 | 211 |
| Memory, MiB: resident / private | | 285 / 116 | 140 / 47 | 140 / 44 |
| Card memory, MiB | | 485 | 495 | 495 |

No gain is shown to be the language's: they came from design (two layers, the solid one kept as a finished
picture; directions round outlines tabled) that the Rust can take over. Memory is half and a clean build 2 s
against 50 s because wgpu comes built and there is no winit. Blood's program 7.8 MB against 11.0 (before text).

Ideas not tried: redraw only a scissor round what changed; on hover or press rebuild only that part's vertices;
keep the runs' strings and profile lists; write into mapped buffers; a cheaper shadow loop (helps the Rust too).
Tried, no gain: `--lto thin`, `BLOOD_CPU=native`, `--pgo`, indices pushed as triples.

## Numbers before the blocks (2026-12-29, `tools/measure.sh`)

To compare with after the split (step 2.7). `tools/measure.sh` again, about 100 s; it says the scene and the
movement (`tools/measure.py`). Ryzen 5 5600X, RTX 3090 (driver 620.85.02), Blood 0.0.26, the desk of
`tools/build.sh`, 1920x1080 a view, in hidden sessions, the desktop idle with its own omaplane open.

| Drawing, views | run | pictures | processor us, median / 95th | card us, median / 95th | card MHz | memory MiB | card MiB | start ms |
|---|---|---|---|---|---|---|---|---|
| Everyday, 1 | 1 | 310 | 1255 / 1418 | 3526 / 7427 | 1080 | 360 | 628 | 245 |
| Everyday, 1 | 2 | 310 | 1243 / 1506 | 3021 / 7280 | 765 | 314 | 628 | 236 |
| Everyday, 3 | 1 | 310 | 4918 / 5108 | 1823 / 2168 | 1530 | 318 | 1380 | 254 |
| Everyday, 3 | 2 | 310 | 4858 / 5217 | 1692 / 2015 | 1515 | 318 | 1380 | 246 |
| Movie, 1 | 1 | 310 | 1265 / 1498 | 3843 / 5367 | 1065 | 316 | 664 | 242 |
| Movie, 1 | 2 | 310 | 1257 / 1448 | 4525 / 8355 | 1035 | 317 | 664 | 244 |
| Movie, 3 | 1 | 310 | 1250 / 3408 | 2843 / 3247 | 1905 | 320 | 1482 | 255 |
| Movie, 3 | 2 | 310 | 1247 / 3375 | 2839 / 3233 | 1905 | 321 | 1482 | 250 |

The two runs differ by at most: processor median 1 %, processor 95th 6 %, card median 15 %, card 95th 36 %, memory 13 %, card memory 0 %, start 4 %.
Binary 7.18 MB. Clean build (shaders and Blood) 6.5 s.

How far to believe them. The processor medians of the two runs agree within 1 %. The card's do not: it changes
its clock with the load (765 to 1905 MHz here), and the same picture took up to 15 % longer at the median and
36 % at the 95th. So a card difference of less than that says nothing; run it again. A processor time has in it
any wait for the card to be done with the picture before, which is why it is higher in some rows than in
others (which view's picture goes first decides who waits). With three views the pictures are those of the
view that is dragged. The first session of a run holds some 45 MiB more in memory.

## Numbers after the engine's move (2026-12-30, `tools/measure.sh`)

The same scene, computer and settings, with `engine/` a package of its own and the desk drawing by `Scene.send`.

| Drawing, views | processor us, median, runs 1 and 2 | before | card memory MiB | start ms |
|---|---|---|---|---|
| Everyday, 1 | 1258, 1218 | 1255, 1243 | 628 | 234, 238 |
| Everyday, 3 | 4889, 4890 | 4918, 4858 | 1380 | 240, 245 |
| Movie, 1 | 1244, 1224 | 1265, 1257 | 664 | 243, 248 |
| Movie, 3 | 1258, 1255 | 1250, 1247 | 1482 | 250, 254 |

No slower: all within what two runs differ by. Binary 7.17 MB (7.18), clean build 7.2 s (6.5; one build each).

## Before the project moves over

The plane hosts ordinary Linux apps, so the program must be a Wayland compositor. Rust has Smithay; no counterpart
was seen for Blood (wlroots or `libwayland-server` through C), and the apps' buffers must reach the card, which
wgpu-native's C interface does not allow; hence Vulkan (below). A host in Blood is tried on `prototype/blood-host`.

## Text

HarfBuzz, FreeType and fontconfig, called from Blood (`extern service`, no C of ours): shaping of every script, the
Rust's slight hinting, a font for any character. No Blood package gave glyphs. Level text is a hinted bitmap a
glyph in the atlas, text on the leaning panel is drawn from outlines (`slug.wgsl`), as in the Rust. What differs
from the Rust is the dot of "i" in a few places, which FreeType's auto-hinter puts a row higher than swash does
(LIGHT and LCD targets the same); at 13 px it cannot be told apart at six times enlargement. A dial turn with text:
building 8 µs against 2.5, card unchanged; a frame allocates nothing once its strings have been seen. Hebrew and
Japanese come out (`--say`). Not done: mixed directions (FriBidi), emoji, fake bold and italic, ellipsis and
wrapping, a text field, the atlas's smaller levels and the cross-fade for a moving view.

## The window and the graphics card

`../outside/src/window.blood` calls libwayland-client, libxkbcommon and libc directly (with key repeat, the wheel and a time
limit on the wait, about 470 lines and 75 of tests); protocol tables are data in Blood, held against `wayland-scanner`
by a test; one dispatcher takes every event. Awkward: no `offset_of`; a Blood value has no address to give C, so
what C keeps is `calloc`ed; `std.Unsafe` can only be provided at `main`, in a test or a needs-free export.


## Blood: how it went

Good: C is called directly (`extern service`, `[T]` arrives as pointer and count), `@repr(C)` structs go
straight to the card, errors name the fix, and the first picture that compiled was already right.

Gaps and surprises met (none needed more than a small way round; nothing reported upstream):

- A closure that captures cannot be kept in a local, so small local helpers become free functions:
  `let k: u64 = 2` then `let twice = { (x: u64) -> u64 => x * k }` gives "unsupported closure".
- `assert` takes no message (`assert 1 == 2, "which key"` is a syntax error), and `dbg` is stripped in release
  builds, so `Look.v` cannot say which number a set file lacks. It traps.
- A package may not contain a symbolic link ("a load reads only a package's own regular files").
- Literal suffixes are written `4u64`; `4_u64` is a syntax error.
- I saw no `include_str` in the guide: the shaders are turned into source at build time.
- `std`'s `sin` and `cos` are Blood's own software versions and slow in a hot loop.
- There is no `blood fmt`.
- A `priv fn` in one file and a `pub fn` of the same name in another of the same namespace collide.
- `@derive(Clone)` is refused (every non-linear type has `clone`); the lint wants no `Copy` over 64 bytes.
- `catch` takes a block of arms only, and `str` has `byte(i)`, no `bytes()`.
- `std.f32.pow`, `cbrt`, `atan2` gave the Rust's accent colours to the byte, all 48 of them.
- C's structs are read through `std.ffi.Ptr`, which needs `std.Unsafe` in every function up the call chain, and no
  `needs` set can be named once; FreeType's fields are read by offsets (64-bit Linux).
- `Map.get` raises where an `Option` was expected (`lookup` gives one); no `f32.total_cmp`.
- A struct update from a view (`Event { mods: 1, ..queue.back() }`) is refused; no `struct pollfd` needed:
  one `u64` does.

## Not verified

- A person has not used this version's window: not the feel, the key repeat on their keyboard, a real wheel or
  touchpad. Nothing ran on Hyprland; full screen off and on was only seen in sway.
- The speed figures: provisional, from before movement and lean (no speed work was done).
- Scale other than 1, a lost or outdated surface; text on a real screen or with other fonts or FreeType.

## The graphics card: Vulkan straight from Blood (2026-12-28)

`../engine/src/gpu.blood` (what it does) and `../engine/src/vk.blood` (functions and structures) replace `c/gpu_wgpu.c`, `c/gpu.h`
and wgpu-native. No C of ours is left in the program (`tools/pointer.c` and `c/gen` are the checks' pointer).

**Needs of the driver:** Vulkan 1.3 with `dynamicRendering`, `synchronization2` and `robustBufferAccess`, 8
storage buffers a shader stage, and for a window `VK_KHR_wayland_surface` and `VK_KHR_swapchain`. No other
extension, so Intel (ANV), AMD (RADV) and NVIDIA drivers of the last years should do; only an RTX 3090 with
620.85.02 has run it.

**How:** one buffer, always mapped, a region for each use; one frame on its way at a time (a write waits for the
last submit); atlas rectangles go through a staging region into the next submit; barriers are the coarse kind.
The shaders are the Rust version's WGSL, made SPIR-V by naga 30.0.2 (the Rust's) at build time and put into the
program (`../engine/tools/shaders.sh` writes `../engine/src/spv.blood`, so run it, or `tools/build.sh`, before `blood check`).

**Checked:** offscreen pictures are pixel for pixel wgpu's by day and night (the Rust comparison is unchanged:
largest difference 1 of 255, text masked); `tools/alive.sh` gives the same five pictures and frame counts. A
trial merge with `prototype/blood` at 6512fdc (text, four looks) gave pixel for pixel its own wgpu build in 7
settings, and passed its `alive.sh`: so the atlas, curve and band uploads work. `tools/validate.sh` (validation
layer with synchronisation checks) reported nothing anywhere. A test holds the structures' sizes and offsets
against `vulkan_core.h`.

**Before and after** (one quick run each, `SPEED_QUICK=1 tools/speed.sh`, other jobs on the machine:
PROVISIONAL):

| | wgpu-native | Vulkan |
|---|---|---|
| Program | 7.84 MB | 0.77 MB (shaders inside now) |
| Start to first frame | 210 ms | 199 ms |
| Memory, resident / private, MiB | 140 / 47 | 132 / 40 |
| Card memory, MiB | 495 | 270 |
| Processor, one dial turning (1 desk), µs | 52 | 16 |
| Processor, all rebuilt, 1 / 10 / 100 desks, µs | 254 / 2258 / 20790 | 211 / 2295 / 22892 |
| Card time, all rebuilt, 1 / 10 / 100 desks, µs | 304 / 1667 / 3983 | 310 / 1676 / 3996 |

**Lines** (no blanks or comments): 527 of C became 895 + 192 of Blood and 94 of test.

**Blood on the way** (nothing needed C):

- No pointer to a Blood value or slice. Structures that point at others are written into `calloc`ed memory
  (`keep`), and slices are copied by `memcpy` declared once for each element type.
- `MutPtr.write` wants `Copy`, so the large structures are `Copy` and `blood-lint.json` allows
  `large_copy_struct`.
- `@derive(abi.C)` writes a structure's C form with its offsets: the layout test is a few lines a structure.
- No `include_str` or `include_bytes`: the SPIR-V is a generated `const` array (27 000 words build in 1 s).

**Not verified:** Intel and AMD; a real outdated or lost surface (the code for it ran only when forced, a new
surface before every picture); suspend; a window hidden for long; Hyprland, and no person has seen the window;
the staging region filling up (`Card.flush` never ran); scale other than 1.

## Apps' pictures on the card (2026-12-28)

`../engine/src/gpu_dmabuf.blood` imports them; a picture reaches the desk only once the app has drawn it (the host waits).
`tools/card.sh`, parts side by side in hidden sways, about 80 s: a late and a never finished drawing, a client
that breaks every rule, 1000 pictures and a kill (no descriptor or card memory stays), eight greedy clients, a
cropped and stretched picture, also in the desk's shadow, straight and leaning (a card picture gets shadows like
any other). `check.sh` runs it after the other parts: beside all of them, injected keys got lost. Each app is
started through `setpriv` (it ends with us) and `prlimit` (it gets the open file limit we had). Under `tools/validate.sh` it takes about 70 s under load and says nothing. How far it is and what is
missing: `../host/NOTES.md`.

## A video player and a browser (2026-12-28)

`tools/daily.sh`, hidden sways side by side, about a minute: mpv 0.41 (1080p60 H.264, `--vo=gpu-next
--gpu-context=waylandvk`, nvdec) beside foot, Chromium 159 on an offline page, and test windows for out of view.
Every picture comes from the card (0 bytes copied). Its bounds are wide (shared machine): read the figures.

| | new pictures/s | processor desk / apps | our card time, a frame | lost |
|---|---|---|---|---|
| mpv straight, leaning | 60 | 2-3 % / 5-9 % | 105-130 µs | none (mpv's counts) |
| mpv, view moving | 60 | 4-5 % / 4-8 % | 190-200 µs | none |
| Chromium, video in a page | 57-60 | 2-3 % / 45-60 % | 120 µs (to 800 in some runs) | 3-5 frames/s by Chromium; about 3 without us |
| Chromium, scrolling | 56-61 | 2 % / 8-18 % | 120 µs (to 900) | |

From an input to the next picture handed to the screen (not to the glass): wheel 3-7 ms in the middle (24 worst),
key 9-16 ms (33 worst). Typing, a `select` menu and a context menu work. Chromium reports everything
accelerated; its log skips VA-API on NVIDIA, so video is probably decoded by the processor. Neither program asked
for a protocol we lack. mpv's first start makes its Vulkan device in about 3 s and may lose a few frames.

**Out of view** (`src/sight.blood`, asked per view): no frame callbacks, and the desk draws nothing for it. With
the film out of view: 60 to 0 pictures/s, desk 2 to 0 %, mpv 5-7 to 2-4 %, card 13 to 4-6 % (whole machine;
decoding goes on). The film goes on, and mpv counts frames it could not show as dropped. foot, mpv and Chromium
bear it, so nobody gets a callback a second. `vkcube` blocks in the driver's present and so cannot hear a close:
a close or a resize sends callbacks for 500 ms.

Left: the program on a real screen under Hyprland, and hours
of use, are untried.

`tools/headless.sh` ends everything started in its session on every way out (sway has a capability, so it is
ended by its number). On a shared machine run the checks with `JOBS=3` (the pictures' jobs on the card).

## Actions (2026-12-28, `prototype/blood-actions`)

- **One door.** A key, a click or a drag makes a `desk.act.Call`; `Page.act` checks it against the table and does
  it. Typing into the board's text field and into apps is input, not an action.
- **The plane is fixed.** It is laid out as in a 1920x1080 window: the desk's place no longer follows the window's
  size, and a window of another size only looks from another place (`desk.scene.home_pan`). The title and key lines
  stay at the window's corner while it looks at home.
- **A slab is named by its own number** (`slab.N`), not the window's: it is there before the window is.
- **Back** remembers a view before `app.go` and `view.home`, not before pans, zooms or turns.
- **Own copy:** `ghostty` is started with `--gtk-single-instance=false` (`launch.OWN_COPY`, a data list). A running
  browser takes a start over and opens its window outside: the slab says it ended. So can apps started over D-Bus.
- **Undo** takes back everything done to the plane ("Undo", below).
- **Left:** the card holds 256 app surfaces sent from memory (`../engine/src/gpu_apps.blood` `SLOTS`; those on the card are not
  counted); the empty slab is 720x480 whatever the app will be; asked in one go
  (`--do`), `view.back` returns to the framing of a slab still empty.

## The title bar and the large app (2026-12-28, `prototype/blood-actions`)

- `bar.blood`: the bar, its keys as one list (`BAR_KEYS`; the third place is kept for minimize) and
  `slab_spot`, what lies under a point of a slab. `Page.under` is the one hit answer, `Page.grab_at` what a press
  takes hold of there; pointer shapes ask these two.
- The bar was first filled with the accent; over a whole screen, all day, that was too loud. Now the accent is on
  the icon tile and a 2 px line. (The window with the keys has the outline too since 2026-12-29, below.)
- The rim's sides and corners resize (it moved the slab before there was a bar). A slab without a window has no
  size to change, so its rim moves it; the large one is neither moved nor resized.
- `large.blood`: `app.maximize`, also the answer to `xdg_toplevel` maximize and fullscreen (rebuilt since: "The
  window in front" below).
- A drag that would overlap goes to the nearest free place (as `app.move` always has), so a drag into a
  neighbour ends elsewhere than the pointer.
- Proven by `tools/apps.sh`. Seen once by hand, not in the checks
  (Chromium 159, Papers, a bare GTK 4.24 window): Chromium asks `xdg-decoration` for client side and draws its
  close key although answered server side; with `custom_chrome_frame` false in a scratch profile it asks for
  server side and draws none. GTK 4 never asks `xdg-decoration`; it asks KDE's older protocol, which the host
  offers since (`../host/NOTES.md`), so plain GTK 4 windows draw no bar. libadwaita header bars stay.
- `tools/check.sh` once failed here with "Out of Memory" on the card (another program held 9 GB of it) and
  passed on the next run.

## Settings without their display (2026-12-28, `prototype/blood-settings`, against the Rust at ff3a81a)

The first half of step 5 of the plan: the table, the look files, `edit` and undo, presets, search. The panel,
the cards on things and the menus only show and call `desk.editor.Editor`; a setting is its place in the table.
Its table, searches and preset files matched the Rust's byte for byte while both were held side by side.

Differences from the Rust, all on purpose or small:

- A set file that is wrong is said with path and line (a missing number by name); the Rust stops with a panic on
  a missing one and takes `nan`, which is refused here.
- A preset file is written beside the old one and renamed over it; a new one is readable by you alone (0600).
- A line break in a preset's name becomes a space.
- Not carried over: undo of a dial's reset (the Rust's undo list also holds things' values; the display step
  knows those), and the lists of what a thing's card shows (`things.rs`), which belong to the cards.
- `--no-glass` and `--velvet` still set every built-in, as the desk did before.

A picture with `tray.lip=4`, velvet and Low is 2 pixels, 4 of 255, from the Rust's (the tray's far edge; one
MSAA sample). Blood at b76fc99 draws the same from a set file with those numbers, so it is in the drawing.


## Apps on slabs (2026-12-28, `prototype/blood-apps`, joined on `prototype/blood-parts`)

- The desk takes `../host` and `../launch` as packages (a workspace, `../workspace.blood`). The window always
  opens its socket (`omaplane-N`).
- `hands.blood` is what one view's pointer and keys do to the apps. Pointer places come only from the camera's
  own unproject, so lean, zoom and turn need no code.
- **Pictures** go through a staging buffer into one image a surface, the changed rectangle only, with up to five
  mip levels. A dmabuf later replaces `Shows.picture` and nothing else. A quad is read texel for texel only when
  its corners land on whole pixels at one texel each; else filtered from the levels.
- Slab places are whole units, so the app stays sharp after a move. At most 64 slabs and 4096 px an app side.
- **Left:** move and resize from the keyboard; a new app's slab may start off the screen (`app.go` it);
  with the view panned to desk and slab the title at the top left is off the screen; an app that insists on its own
  title bar shows it under ours (above); clipboard and IME (the host has none); popups are not depth
  tested (they lie over everything); a window bigger than the screen is not limited by a configure; `Ctrl` with a
  click never reaches an app (it is the view's); killing the desk (not closing it) leaves the socket file, which
  the next start takes over.
- **Cost of an app frame** on this machine, typing in a terminal: processor about 0.2 ms, card under 1 ms;
  a whole new 700x480 picture about 2 ms and 4 ms.

## The front layer (2026-12-28, `prototype/blood-front`)

What stays level and sharp before the person while the plane moves: the search now, a dock later.

Chosen:

- **A second page of the same parts**, built by the same `Scene` with no canvas, drawn by the same two pipelines
  from a second buffer and set of bindings. No new shader for solids or ink, and the shared WGSL is untouched.
- **A kept picture of the plane.** While the layer is up the plane is resolved into `base`, only when it changed;
  a frame is `base`, shadow, layer, icons. A frame where only the layer changed does not draw the plane. Nothing
  is made until the layer is first shown. Cost: one window-sized image (8 MiB at 1920x1080) and 9 MiB of buffer.
- **The shadow is one quad** with two rounded boxes in its fragment shader (broad and close), not the elements'
  tiles: the layer floats well above, and it falls the same on apps' pictures.
- **Rise and settle** move the layer by the viewport (no rebuild) and fade it by laying `base` over it again.
- **A face under each panel.** A sample at a corner of a sunken row slipped between two triangles and showed
  the plane: 2 pixels changed as the desk leaned.
- **Icons** keep their colours: a sheet of their own (7.2 MiB: 360 of 32 px, 60 of 64, 35 of 128 and 3 of 256), PNG by the image package, SVG by
  librsvg and cairo, loaded by one thread. Omarchy's theme recolours its own icons, so many look warm.
- Text is drawn from bitmaps: the layer's view is the board's (the far eye), at zoom 1.

Measured here (RTX 3090): 154 installed apps, 128 icon files, none failed; finding 20 ms, decoding 55 ms,
sending 53 ms. 500 shows: resident memory did not grow by a kB. 41 frames of choosing and typing on the layer
drew the plane not once. A terminal's frame while the layer is up takes the card 590 us against 130 us without:
the layer's pass clears the depth, so the plane's kept solid layer is drawn again each time. Before a dock that
stays up, give the layer a depth image of its own (32 MiB at 1080p).
## The search (2026-12-28, `prototype/blood-front`)

One field over open apps, installed apps, settings and actions. Order (`search.blood`, tested): launch's fit
classes, plus its use boost; an open app gets 2 points over its own entry; what was picked for the same letters
first. Settings and actions are matched by name, group, what they do and search words; one letter only by name.

Chosen: no list of its own in the search (actions carry a `title` and `words` in their table; `setting.step` and
`search` were added there); use and picks go in launch's history file; `Terminal=true` starts in `foot` unless
`LAUNCH_TERMINAL` names another; "runs outside" is a short list of programs (`SINGLE`) looked for in `/proc` when
the search opens. Beyond the brief, for a right hand on the mouse: `Tab` moves, `Space` takes in an empty field.

Measured here (RTX 3090, 126 app rows, 21 keystroke states of real queries and more): finding 0.2 to 2 ms, key to
picture handed on under 3 ms; opening 6 to 10 ms (5 of them `/proc`), 24 ms once in the first run.

Left: nothing is seen on the owner's screen yet; `Super+Space` needs a rule in their Hyprland settings; a title
that changes while the search is up is not redrawn; settings' rows show a letter, not an icon.

## One shadow from the sun (2026-12-28, `prototype/blood-sun`, issue 46)

One rule for every object's shadow on every other; `desk_shadow`, the things' own and the slabs' sweeps are gone.

- **An object** is what carries a group number (the high bits of the mesh's object numbers: the console and
  what stands on its faces, each slab) or a thing. The canvas and its relief are group 0 and throw none; its
  raised parts still shade it by their elements. A new mesh casts by having a group; a new shape, by `shape_at`.
- **The sun's picture** (2048x1024, two channels of 16 bits, 7 levels, 11 MB): each object in its own tile, at
  1.5 px of the plane per texel (coarser when they do not all fit): how much is covered, and that times the
  height. The mesh is one draw of all of it, the greatest kept where faces overlap; a thing is marched down the
  sun's ray. sun.wgsl reads a tile at the mip level whose cubic spline is as wide as the penumbra, the height of
  what is between from the same picture (two lookups), 24 taps an object that covers the point.
- **Why this and not a depth picture:** a filtered depth picture (VSM, ESM, moments) leaks where two objects and
  the ground share a filter (GPU Gems 3 ch. 8), and percentage-closer soft shadows cost many random taps, noisy
  on large flat pale faces. A tile per object filters only that object: the soft shadow is its outline blurred
  as wide as its distance says (Soler and Sillion, SIGGRAPH 1998), no noise, no bands, the same at every view.
  Its errors: one mean height per point for an object's penumbra, and two part shadows multiply.
- **Fine relief** (keys, dials, wells) keeps the elements' formula, which now falls on its own object only,
  as does the elements' contact shading ("Shade beside objects" below has what falls beside one).
- **Softness** is a value of the object: 1 for solids, 0.22 for things (they hang high; 1 makes every shape
  the same oval).
- **It looks different:** a lying window's shadow is narrower, as its sides slope (the old one swept the whole
  outline down, as a box); a thing's is a little crisper; the light dashed line along the foot of a slab's
  shaded side is gone.
- **Cost** (RTX 3090, 1080p, card time of a picture): everything built anew 0.28 ms (0.37 before) for the desk,
  0.50 (0.49) with things and a floating console; a dial turning unchanged. A turning cube now 0.69 ms a picture
  (0.15 before): the whole picture, not the cube alone. Card memory 292 MiB (282).
- **Lamps** have no picture: see "Shade beside objects, and lamps past every object" below.

**A stander and what carries it** (2026-12-28, `prototype/blood-seat`, issue 46). Its way of placing a floating
window as if lying, and of moving what stood on it to match, is gone (see "One true perspective" below). What
stays:

- `object.blood` `footing_of`: what a stander stands on and how high (between two, coming down off an edge, it
  goes over smoothly).
- A held thing's place is sought from the highest height down (`Sight.held`): a bisection alone lost a high app
  near its edge, where the low heights are off it.
- The shadow that was cut at the same line was gone already with the one shadow from the sun.

## Shadows on apps (2026-12-28, `prototype/blood-shade`)

- **The app's surface is a material:** its colour is the picture, and one number (`AppSurface.glow`) says how
  much of it is its own light; "Shadows on apps" (`app.shadows`, only in Blood) is that from the other side.
  Roughness, a sheen or a glass cover would join that struct (pushed to the shader, so no caller changes).
- **The same shadow as the slab's top** because it is the same code: `fs_app_lit` calls common.wgsl's `occlude`
  at the slab top's height (cast and contact shadow), and dims the colour in linear light by what that leaves
  of a level face's light. No glint, no dither, no change where nothing is in the way. Shared WGSL untouched.
- **Cost:** only the part of a picture where the sun's picture can darken it (`lit_rects`, sun.blood) uses the
  shadow shader, the rest is the quad and shader of before.
- **Readability:** full shadow leaves about 76 % of a screen's light at 50 % (73 % Recessed), 52 % (46 %) at
  100 %. Black on a mid grey at 4.5 falls to 3.5 to 3.7 at 50 %; 5.8 and more stays at 4.5 or more. Any
  darkening takes a pair that is just 4.5 below it, so 50 % stands as asked.
- **Left:** an app's own menu casts no shadow (the host drops a popup's geometry, so a GTK menu would cast from
  its invisible margin, over the shadow it draws itself).
  The value is not kept between runs (no habit is). A person has not judged it on their screen.

## Search and title bars over apps' own pictures (2026-12-28, `prototype/blood-front` joined into `-dmabuf`)

- **Lending:** an app's picture is taken from it and given back only in a picture that draws the plane
  (`Card.plane`). Under the front layer with nothing of the plane new, the kept picture is used and no app's
  memory is read. A new picture marks the plane changed, so it shows under the search.
- **The answer to large or put back** is the first commit that carries the acknowledgement (`Pending.acked`): a
  commit set aside for the card and applied after it is not. Before, the slab could be taken as answered while
  still large and moved off its neighbours. `card.sh` part `putback` drives that order (it fails without this).
- **Out of view** also: wholly under the large app's window. A slab whose bar alone is in view counts as in view
  (`outline` has the bar). `Large`, like `Close` and `Resize`, gives an app out of view 500 ms of callbacks.
- **Object kinds** of `host.wire` are numbered by hand in two files; both lines had taken 21 and 22, which merged
  cleanly and crashed on the first app. A test holds them apart.
- `daily.sh` types `aaaaaand quick brown fox` itself: six `a`s are its six key latency samples, then
  `nd quick brown fox`.
## Things and lamps (2026-12-28, `prototype/blood-cube`)

- Things are their own list (`Plane.things`): things.blood (what holds for any, actions), things_hands.blood
  (pointer), thing_light.blood (what the card gets), gpu_things.blood.
- What a thing is belongs to its app (2026-12-29, issue 46): `../apps/cube`, a package that knows nothing of the desk,
  speaking `../thing` (plain values both ways). The desk keeps each thing's state and the app's setting values and
  asks. Listed in `src/bundled.blood`, which alone names an app (`tools/check.sh` holds it to that). A new kind of
  thing is a package and a line there; a new shape still wants its case in ../engine/shaders/thing.wgsl.
- A thing is marched in the fragment shader over a quad that holds its glow, drawn after the kept picture. Its
  shadow is in the kept picture (below), so a turning or moving one draws the whole picture again.
- Lamps are a second set of shaders, patched from the WGSL by ../engine/tools/shaders.sh (it fails when the line
  is gone). Without a lamp the plain set draws: the same pictures, no cost. Colour that goes round changes in
  1/600 steps, so the solid layer is redrawn about 15 times a second, not 60.
- Lamps throw shadows from every object's solid and from the fine relief (below).
- App pictures take a lamp at no more than x1.3 (lamp_app.wgsl). White clips and grey does not, so a lit white
  page loses some contrast: 4.5:1 grey falls to about 3.9:1 under a green lamp at full strength.
- Card, offscreen full redraw of the desk at 1080p: 0 / 1 / 4 lamps 0.33 / 0.45 / 0.59 ms. Live beside two
  terminals: a cube frame 0.6 to 0.8 ms median, under 3 ms p90; processor 1.5 % of a core (1 cube), 2.3 % (4).
- Not done: a thing as a lamp on the board page; app.maximize.

Standing on windows (2026-12-28, `prototype/blood-stand`; src/stand.blood, `tools/stand.sh`):

- How high a thing stands follows from where it and the rest are, so undo needs nothing new ("Heights follow
  places", below).
- A moved window carries the things on it, as part of the same undo step. A window keeps off only the things it
  does not already touch. A closed or shrunk window lets them down where they are.
- On a window only the body and an outline that shows take the pointer; the outline shows while pointed at or
  selected.
- While an app fills the view everything is on the ground, as before.
- Not surfaces: menus that reach past their slab.
- **The console too** (`prototype/blood-lift`): level panel and leaning one, one height function (now the
  wedge of its solid, `console_solid`). On the slope a thing stands as high as its body's far side needs, which
  with its 38 px of hover clears the dials and keys, so their heights are not asked.

## The pointer (2026-12-28, `prototype/blood-actions`)

- **One answer:** `Page.look_at` (`pointing.blood`) from `Page.under` (hands.blood), `grab_at`, what is held, and what the app
  asked. The host keeps only what the app under the pointer says (`host/src/cursor.blood`).
- **Ours when the view leans or turns:** the compositor's is hidden and two quads are drawn by the front layer's
  pipeline over its kept picture of the plane, so a move builds nothing and draws the plane no more. Pixels of the
  theme's picture at twice the size are laid on the plane round the point hit, at the theme's size across (zoom
  counted up to 1.5). The arrows of a resize turn with the plane, so there they are the plane's own.
- **Lag** (hidden sway at 60 Hz, RTX 3090): the newest move in a picture is shown 18 ms later (middle), so at most
  a frame behind the compositor's pointer, which is why it is on by default. From rest it is shown at once. A move
  costs the processor 0.15 ms and the card 0.06 ms. No frames at rest. Not measured on a real screen or Hyprland.
- The front layer is now made after the first frame: made at the first lean it stopped that movement (60 ms here,
  several hundred with the machine loaded).
- **Left:** while the pointer is ours, a change of the plane (an app's frame) redraws the kept solid layer (the
  front pass clears the depth; about 0.6 ms instead of 0.13). An app's moving cursor is told it was shown every
  16 ms. An app's cursor over 256 px, or from the card (dmabuf), shows as the arrow. The theme is read once. The
  theme's-picture fallback for a compositor without cursor-shape is not run in a check.

## The cube and the lying pointer over apps' own pictures (2026-12-28, `prototype/blood-cube` joined into `-dmabuf`)

- **Object kinds** again: cursor-shape had taken 23 and 24, the dmabuf line's feedback and sync manager, and
  merged without a conflict there. Now 31 and 32; the test holds all 32 apart. The other numbered lists (bindings,
  regions of the card's buffer, roles, message letters) did not meet.
- **Lamps light a picture from the card** as one from memory: `tools/card.sh` holds the two, and an upside-down
  card buffer, pixel for pixel equal under the cube, cropped and scaled (a new picture kind for `view.py`: `flip`).
- **An app's cursor on the card** (dmabuf) has no bytes to hand on: the arrow shows. Before the join it would have
  been sent an empty picture.
- **`alive.sh` losing keys:** it typed and took its first screenshot as soon as the desk had handed a frame over,
  before sway showed the window and gave it the keyboard (the screenshot was black). It now waits for the screen.

## What fell between, now checked (2026-12-28, `tools/daily.sh` parts `cover`, `close`, `covered`, `readme`)

All held in the program; figures from one run on this machine, other work beside it.

- A film keeps 60 pictures/s under the search, beside the glowing cube (cube 60 frames/s; our card time 120 µs a
  frame against 115 without it, desk processor 4 % against 3 %), and large in a leaning view under the lying pointer.
- Filled and put back: mpv 640x360, vkcube 300x300 and Chromium 1248x858 get 1888x1026 and come back to their
  places. A slab draws each layer at the size of its own commit, so the old picture stands at its old size until
  the new one: nothing is stretched (read in the code, not seen frame by frame).
- Under the large app an app draws nothing and wakes when uncovered. The search goes to an app out of view and
  its picture is there (kept on the card). Closed by the title bar, out of view (search, "close this app") and by
  ending while covered. The desk cannot itself close a covered app but with `app.close NAME`, which nothing on
  screen offers.
- **The README's way of starting:** Omarchy's `launcher.hides` lists mpv, so the search has no row for it: the
  README now starts a film by command line. `start.sh` builds, so `readme` runs after the other parts.
- Without `/usr/share` in `XDG_DATA_DIRS` Vulkan finds no driver ("no graphics device"): the `readme` part links
  that folder's `vulkan` into its own.

## Icons on the title bars (2026-12-28, `prototype/blood-actions`)

- **One store, one sheet.** The search's loader and sheet (`front_icons.blood`, `../engine/src/gpu_front.blood`) serve the bars
  too. An icon is a quad on the slab's top drawn by the apps' own pipelines (`app.wgsl`): depth, filtering over
  the pixel's footprint and the slab's shadow come with them; no shader or pipeline is new. Drawn after the ink
  and before the apps, so menus and the large app cover it; the lifted slab's own is drawn without the depth test.
- 16 units in the bar, from the sheet's 32: at one unit a pixel each screen pixel is exactly four of the
  picture's. It takes the shadow in full (printed: `glow` 0), whatever "Shadows on apps" says.
- The sheet's slots have a clear edge now (34 px apart, 900 of them): a filtered icon would take in its
  neighbour's.
- The badges' state is the card's, not the front layer's: the plane is drawn under that layer while the layer is
  taken out of the card, and the icons were missing whenever the view leant.
- A missing icon gives the letter, not the theme's generic program picture (the search still shows that one).
- Cost (RTX 3090, card shared): a frame with four icons against four letters, 10th percentile of the card's
  time, three runs of about 370 frames each: 120, 128, 129 µs before, 121, 131, 131 µs after. Processor time
  within the noise.
- Proven by `tools/icons.sh`; validation silent over it, `bar.sh` and `search.sh`.
- **Left:** not seen on a real screen. (Sizes: "Icons by the size seen", below; no 16 px step, so a theme's
  hand-drawn 16 px one is not used.)

## Undo (2026-12-28, `prototype/blood-undo`; rules in issue 23)

- **Two places make a step:** round an action (`Page.act`) and round a held button (the window's loop). Each reads
  the plane before and after (`Page.shot`: view, the large app, each app's and thing's place) and keeps what
  differs. So a new action or drag is undone with no code of its own, and what moves by itself (the view going to a
  new app, `sync`) or is only pointed at is never a step. New state a step should cover goes into `shot` and
  `put_back`.
- **Settings** keep their old values in the editor, which has its own steps in the same order (the Rust version's `settings.rs` is its
  counterpart); a step of the plane says how many belong to it.
- **A step is absolute,** not an inverse action: it sets places and sizes as they were. A thing's turn and shape
  change by themselves too, so only a hand's counts (`turns`, `picks`).
- **A size is asked, not set.** For 1 s the asked size counts as the app's; after that what it has does. An app that
  refuses or rounds (a terminal's cells) is asked once, and a step with nothing left to do is passed over.
- **`view.back` stays** beside it: it leaves a jump (`app.go`, `view.home`) without taking back what was done there.
- **The odd second `Ctrl+Z` in `tools/things.sh`** was the cube, not undo: clicks on a paused cube did not start its
  shape's time again, so on resume it changed at once and pausing finished the change.
- **Choices to revisit:** the desk's dials, sliders and switches and `lamp.set` are not steps (not in the agreed
  list; a model value would go into `shot`); the board page switch is one; a click in an app, not only typing,
  makes `Ctrl+Z` the app's; an app's own maximize is a step only just after input to an app.
- **Not proven:** a real keyboard, Hyprland, a person's judgement of the glide; an app that takes other sizes and
  refuses just its old one is in no check.
- **Redo is not exact** for a flung cube (it is put where it was let go, spin stopped) and may not be for an app
  sized from its left that rounds its size (not checked).
- `tools/undo.sh` (four parts side by side, about 40 s). With other checks running on the machine (load
  above 10) some window checks fail to start an app in their 8 s; on a quiet machine `tools/check.sh` passes.

## Shells that stay (2026-12-28, `prototype/blood-keeper`)

- `../launch/src/keep.blood` changes only the terminal's command line: `foot -e tmux -S NAME.sock ... new-session`.
  **A tmux server per terminal**, so a shell gets exactly the environment and folder its terminal was started with
  (a shared server would give the first desk's), and nothing is shared between shells or desks. About 4 MB each.
- **Whose shell:** a note `NAME.<desk's pid>` beside the socket (place, app, terminal). A desk takes only notes
  whose process is gone, by removing them, so only one can. Terminal, not desk, keys do not end a shell
  (ghostty's close key): it comes back at the next start.
- **Why tmux has the mouse:** it does not send a burst of output to the terminal line by line, so the terminal's
  own scrollback has holes (`seq 500` in foot: 159 lines of it). With the mouse, the wheel reads tmux's whole
  history. The terminal then shows an arrow for a pointer, so OSC 22 asks for the beam.
- **Speed** (foot alone in a hidden sway, two warm runs, bare -> kept): key to foot's next picture 0.70 -> 0.83 ms
  middle, 0.8 -> 1.0 ms at 90 %; `seq 200000` 0.38 -> 0.15 s; `cat` of 40 MB 1.0-1.2 -> 1.3-2.7 s.
- Checked once by hand, the same as bare: 22 keys (but `Home`, as `tmux-256color` has it; a program that asks
  for the kitty protocol gets the old codes), mouse reports, focus, bracketed paste, wide text and emoji.
  Not tried: `Shift+PageUp`, ghostty, Alacritty, kitty, a real ssh from another computer, a person at it.
- **A keeper of our own** would lose none of the above: it holds the pty and passes bytes unchanged over a socket.
  To come back it must replay the screen: the last N bytes (simple, a wrong picture after a resize until the
  program redraws) or a terminal emulator of its own (the real work). Not built.

## The right-click menu (2026-12-28, `prototype/blood-menus`)

Ported from the Rust's (`menu.rs`, `menuview.rs`, `fan.rs`, `body.rs`); NOTES "Menus" there (git history, tag v0.1.0) has the
why of the sun, the ring and the list. Decisions of this port:

- **It lies on the front layer**, level and sharp, as the Rust's menu faces the camera over everything: it stays
  readable while the plane leans or turns. The layer's rise and fade open and close it; the search and a menu are
  never both there. The disk throws its own shadow on the plane (`front.wgsl`, a slice of a ring beside the boxes).
- **Its rows are actions** (`menu_rows.blood`), tested against the action table. Each taking is one undo step.
- Thing and app menus are suns; the ground's eight rows in four groups are too many to stay readable, so it is a
  list under "sun while readable" (the Rust's rule).
- Not ported: the centre's small drawing of the dial or key that would change (words, and a sun or moon for
  night); "Only this one", "Change its look" and settings mode (no such action or panel here); a submenu in the
  menu's own place when no ring fits (the whole menu is a list then); the `menu.disk` and `menu.upright`
  settings; the disk's own 12 px slide (the layer's rise stands for it).
- A menu at rest draws nothing; with none open the loop only asks it for a deadline.

## A full graphics card (2026-12-28, `prototype/blood-memory`)

Rule: after the first picture, a refused allocation costs only what it was for. A maker returns none, the caller
keeps what it had or goes without and notes it (`Card.refuse`); it is not asked for again until `Card.again`,
which the window's loop calls 2 s later (one picture then, none otherwise). The two layers (pipelines, buffers,
icon sheet, the icons' buffer) are made with the card, so there is no half-made layer to go without.

| asked for after the start | without it |
|---|---|
| an app's picture (image) and its descriptor set | the old picture stays at its size (the new one is made first); the slab says the card is full |
| import of an app's picture on the card (image, memory, view, set, the sets' pool) | the same, and the app is not ended (it was, before: `import_failed` is now only for a picture the card cannot take). The kept one is the app's old buffer, which it has back and may draw into |
| the kept picture under the search and the lying pointer (8 MB) | the plane drawn straight, its samples kept for the layer's pass; no fade as the layer rises |
| targets for a new window size | the old size is shown until there is room (all are made before the old go) |
| swapchain (after a resize, or lost) | nothing is shown until there is room; tried twice at once, the old one gone the second time |
| lamp and thing pipelines | all or none: the plain ones draw, no cube is seen |
| a command buffer's submit, acquire, present (the driver's own) | the picture is left out and drawn again later |

At the start: `full_at_start`, a sentence with the need (an estimate from the window's size; 294 MB said at
1080p, 277 measured). A lost device (`VK_ERROR_DEVICE_LOST`) is not handled: the desk ends with
`vulkan: ... failed (-4)`, apps with it.

`tools/memory.sh` (about 50 s): the test's full card is a file (`OMAPLANE_CARD_FULL`); while it is there, memory,
descriptor pools, pipelines and swapchains are refused, after as many asks as the number in it. Under
`tools/validate.sh`: nothing. Not reached by it: a refused submit, acquire or present (after a refused submit the
glyphs or rows it carried are not sent again), a lost surface, a real full card (what NVIDIA refuses then, and
whether the driver itself fails first, is unknown).

**What the desk takes of the card**, 1920x1080, RTX 3090, `nvidia-smi` (MiB):

| | |
|---|---|
| the one buffer: vertices 32, indices 32, glyph outlines 16, their bands 16, ink 4, near list 1, staging 4 | 105 |
| MSAA target, kept solid layer, depth: 4 samples each, 32 apiece | 96 |
| the window's 3 pictures | 24 |
| front layer: its buffer 10, the icons' sheet 5 | 15 |
| glyph atlases (coverage, colour) | 11 |
| apps' quads | 2 |
| the driver: device, pipelines, commands (the rest, by difference) | 24 |
| **all** | **277** |

Staging was 16 (now 4, the largest single upload): 289 to 277. The search adds 8, a terminal 2. Left, because
running over a region ends the desk: vertices and indices (the board at zoom 4 uses 13 of the 32), outlines and
bands. The atlases' two smaller levels are never written (3 MiB), left since removing them touches sampling.

## Started inside, opens inside (2026-12-28, `prototype/blood-inside`)

`/`, `Terminal`, Enter opened a ghostty outside: the entry runs `omarchy-launch-terminal`, which ends at
`ghostty` by name, and the ghostty already running took the window. Links went out another way:
`omarchy-launch-browser` uses `systemd-run --user`, which drops our environment.

- **Stand-ins at the two ways out**, not for Omarchy's scripts: all of them end at a terminal or at `systemd-run`,
  so a new script needs nothing. `OMARCHY_PATH` stays: the one full-path call (`omarchy-launch-tui`) lands in a
  script that calls by name again. The stand-ins are the desk's binary under other names (about 6 ms a call).
- A stand-in looks past its folder and never runs itself (by inode), and refuses after 32 passes. The started
  program keeps the folder in its `PATH`: without it, what it starts would leave.
- **`systemd-run` is given our variables, not bypassed:** units and timers stay what they were. Not
  `WAYLAND_SOCKET`: libwayland reads even a blank one as a descriptor.
- **No private session bus:** it would cost the keyring, notifications, portals and saved settings.
- **Whose window:** `setsid` and services leave the start's session, so each start carries `OMAPLANE_START`.
  Chrome writes its title over its environment, so a window that matches nothing, or a browser already inside,
  takes the oldest slab whose program has just ended well (within the 20 s a window is waited for).
- A program that ends well without a window now says so after 5 s (less with `--app-wait`), not at once.
- Stand-in shells are noted as the desk's own (`NAME` is `<desk>-p<terminal>`), and the desk takes them up when the
  window comes. The stand-ins learn whether to keep from `$XDG_RUNTIME_DIR/omaplane/<display>.desk`.


## A start shows nothing until it has something to show (2026-12-28, `prototype/blood-quiet`)

The empty slab of 720x480 that a start put up at once read as a second, odd window: the camera framed it, then the
real window came with another size and the camera moved again.

- **Apps on their way are not slabs** (`Plane.coming`): nothing draws them, hits them, keeps room for them or
  records them, so no view of the plane needed to learn about them. The listing has them (`starting`, no place).
- **One place, one move.** The slab is made with the window's size, near the point looked at when it was started.
  The view goes there only if it was asked to (`coming.blood`) and has not been moved since.
- **The empty slab after 3 s** (`SHOWN_NS`). A Chrome with a fresh profile showed its window in 0.5 s here (warm
  disk). Sooner when it fails; later, at 5 s, when the program ended well and left nothing running (it has handed
  its window to another copy, which is known by then). The window that comes later is centred where the slab
  stands, and the view stays if all of it shows.
- **A large app is put back when the window comes**, not at the start: there is nothing to show before.
- **Keys** asked for an app on its way are held for it, as an empty slab holds them: else a `q` typed early
  closed the desk. Anything that says who has the keys (a click, another app, the desk) drops the wish.
- **A splash** costs no second move: an empty slab's view no longer goes back when its only slab goes. The keys a
  splash had are still lost with it.

## Floating apps (2026-12-28, `prototype/blood-lift2`)

"Solid: lift it to cross" of `navigation.html` on `prototype/navigation` (issue 10), ported with its numbers: a level is 26 px, a
trade 650 ms (aside until .4, heights .4 to .6, back), 12 px past the edge, 24 px kept by Put down and resize. A
drag no longer snaps to the nearest free place; `app.move` (the action) still does for a lying app.

- Up: the floating, the dragged, and the last app given the keys while it lies under one of those (`Slab.to_z`,
  `Plane.using`). Undo keeps only `floats`; the trade is the view's own.
- Each height in use has a level sheet of its own, so `occlude` casts on all below; `../engine/src/gpu.blood` holds 72 sheets.
- Over the desk a floating app also rises by the panel's height there, so it cannot cut through it.
- A drag takes the things that rode when it began, not those it passes over: a cube under a floating app is on it.
- Left: scale per app, Fit here, Tidy, groups (not asked). `sight.blood` does not count a floating app as covering.

## Copy and paste (2026-12-28, `prototype/blood-clip`)

- Before: nothing went anywhere. No app was offered a selection, inside or from outside, and there was no primary
  selection at all.
- One message both ways, `host.api.Clip`: `Offer` (these types can be had) and `Take` (write that type into this
  pipe). `src/clip.blood` carries it between host and window; `../outside/src/outer_clip.blood` speaks to the desktop.
- **Our own offer comes back to us:** the source we set outside carries a type `application/x-omaplane-own;<time>`;
  an offer outside that has it is ours and is not offered inside again.
- A copy inside is checked against the last copy's serial, so a test must give the app input after anything was
  copied outside (`poke` in `tools/clip.sh`). The desk hears the desktop's copies at once (below), so this holds
  for a copy made there while you are elsewhere too.
- Tried once by hand, not in the check: a GTK 4 app reads what another app and the desktop copied, and both read
  what it copied.
- Data-control (`prototype/blood-data`): `wl-copy`, `wl-paste` and nvim run as clients of the desk's socket.
- **Outward too** (`prototype/blood-clip`): `outer_clip.blood` binds `ext_data_control_v1`, else
  `zwlr_data_control_v1` (version 2 for the primary selection), and uses it in place of `wl_data_device` and the
  primary selection, both ways, without a serial; without either it is as before. `wl_data_device`'s
  `set_selection` needed a serial newer than the desktop's last copy, so a copy made while the window had no keys
  stayed on the plane. The desk now hears every copy around, also in the background: that costs a wake-up and the
  types, never the bytes (`tools/clip.sh` holds that a picture nobody pastes is not asked for), and it claims
  nothing until an app copies. With it the desk makes no `wl_data_device`: a drag to or from the desktop around
  (not done) will need one beside it.
- Tried: `tools/clip.sh` (sway offers both, so it takes ext); once by hand with ext left unbound (wlr's) and with
  both unbound (the check as it was before): all passed. Hyprland 0.57.2 offers both by its source; not run there.
- Known limit: a clipboard manager **on the plane** that takes copies over as its own (`wl-clip-persist`) now does
  so for the desktop's copies too, in the background. With another such tool on the desktop the two could take the
  selection from each other without end. Not tried.
- Chrome, scratch profile, tried once by hand: text both ways, with the desktop and with a program on the plane.
- A terminal in a kept shell: plain double click copies to the clipboard (tmux by OSC 52); `Shift` and double
  click selects in the terminal (primary); `Shift` and middle button pastes it.

## The window in front (2026-12-28, `prototype/blood-large`, issue 25)

The owner's rule: the camera stays, the window comes to it; one movement, the same backwards.

- Off its place the window is not part of the plane: its slab has no solid and a matrix of its own
  (`geom.between`: in view space from how the camera sees it to straight and 1:1), and it is drawn last in the
  plane's pass, unlit. So search and menus lie over it through the front layer as they do over the plane. The
  front layer's own parts were not used for it: they hold level panels, not an app's pictures under a matrix.
- The app is told the new size at the start. Until its picture of that size is there, the old pictures are kept on
  the card (`Shows.hold`: an import is aliased, a sent picture copied) and shown unwarped from the top left on the
  colour of the app's edge, then the new one fades in (0.12 s). On the way home the large one stays until near home.
- While it covers the view the plane is not drawn and other apps are paused (`sight.blood`); `Ctrl` with the wheel
  or a drag goes to the app, as there is no view to move.
- The shadow on the way is the search panel's, growing from nothing, gone once flat.
- With a border (2026-12-30) it is the same flight with `Flight.flat` at 0: rim, corners and shadow stay, and the
  plane is drawn behind (`covered`: the rest rests; `hides_plane`: nothing of it is drawn). `flat` moves to 1 or
  back when the other shape is asked for. The body is grown a little (`lift_now`): its foot lies below its top, and
  perspective would show the rim about 2 px inside the border set.
- Proven by `tools/apps.sh` (with a border: its `border` part). Not in the checks: the
  held picture of a GPU client (vkcube and mpv were looked at once).

## One kind of object (2026-12-28, `prototype/blood-objects`, issue 46)

- `object.blood` holds `Object` and one rule each for height, room, the free place and riding. It names no kind
  (`tools/check.sh` looks).
- **Stored** (`prototype/blood-objects2`): `Plane.objects` is the one place for where each is, how high, whether it
  floats and whether it was lifted on purpose. A slab keeps its window, a thing its turn and shape, the console only
  its sound; all tied by number. `made.blood` makes the kinds and `on_the_plane.blood` holds the one take, move, let go,
  lift, place and close; a kind branches only where its app has something of its own (a window's resize, keys and
  large view). A closed console stays in the list, `gone`. A large window's object keeps the size it goes back to.
- **Heights:** the underside of every solid is as far over the ground as its height, so one at rest is at the top of
  what it covers, over the ground (`canvas.z`): a window's thickness comes out of that, no constant. A part as thin
  as nothing keeps 0.5 px. Held, it is its `hover` (26) higher. A wedge is met where it is covered; what stands out
  of it (keys, dials: `Scene.protrusion`) counts over all of it, as far as it is more than the other floats anyway,
  so a window over the console's bare margin alone keeps that gap.
- **What floats** was lifted (Alt+E, the menu: it stays up over bare ground) or let go of over something: then it
  comes to lie once nothing is under it. This is done inside the action that took that away (`Plane.settle`), so
  undo takes both back. Let go over a floating one it now floats over it, and no longer lies under it.
- Where the kinds differed, now one behaviour: a new window keeps off a floating console and the room the console
  grows into also when it grows or is moved; a rider whose place is taken moves aside under the console too; a cube
  between a window and a floating console rides on the higher one; one with things standing out never steps aside
  in a trade.
- With one action for all (`app.move`, `go`, `fit`, `lift`, `close`): `app.fit` works on a thing; going to the
  console or a thing larger than the window zooms out as for a window; `app.move` of the console keeps off things
  and floating windows as a window's does, and says where it went when something was in the way; taking the console
  uses it, floating or not; lifting or putting it down goes to it if it is out of sight.
- **One pick** (`prototype/blood-objects3`): `pick.blood` casts the one ray against every object's top (flat or
  wedge) and a stander's body (then a ring, now its outline); `Page.under` says what the part met does. Where it differs from before: what
  floats above a thing is met before it, as it is drawn; a thing's ring takes hold on the console too; a right
  click on a thing's ring or the ground beside it has the thing's menu (it had the ground's).
- **One state for undo, one way to keep** (`prototype/blood-objects4`): a step holds place, size (the app's own),
  floats, lifted, gone and order of use for any object, so what comes back is up again if it was. What has a card of
  its own (no window) is kept over restarts by its name; an app makes it again if it is not there (`make_again`).
- **By object, not by kind:** an object's card (name, app id, title, words, icon, whether it moves) and `hides` (the
  desk keeps it on hand: closing puts it away) are all the list, the search, the menu and `app.*` look at. An app
  hands over only what it alone has (`Page.handed_over`: the cube's rows).
- Behaviour that changed with it: cubes are kept over restarts; the console is in `app.list` while open and takes
  every `app.*` when it is focused; an app name may be any object's title or app id; a cube's menu is titled
  "Glowing cube"; the console's Close row shows Ctrl+W.

## The transport keys (2026-12-28)

`console.player` (../apps/console) works the player used last; the desk only greys the keys, shows pause and hands a press
on. Decisions, all cheap to undo:
- "Used last" is what was seen since the console was opened: a closed console holds no connection to the bus, so it forgets.
- The bus is tried once each time the console is opened; a session bus that went is not dialled again.
- The track's title is not read: the console says nothing on hover, so there is no place for it.
- A player's `Position` and `Metadata` are passed over unread; nothing of them is in a log.
- Only the root may provide a foreign service, so `console.player.Sockets` (abstract sockets) is named up to `main`,
  as `launch.Posix` is.

## Fewer window scripts, second part (2026-12-28)

`front.sh` now holds the search and the menus too, `card.sh` the rogue clients and the full card, `pointer.sh`
the pointer's shape and the lying pointer. Their parts share `window.sh`. A wait is for a line the desk prints
where there is one. Gone: the lamp and lean matrix over picture kinds from the card (drawn the same for every
source), the lying pointer's lag budget, the front layer's 500-show memory run (`alive.sh` keeps one of switching
looks; no check shows the front layer 500 times now). Still to merge: `alive`, `slab`, `actions`, `icons`,
`keeper`, `inside`.

## A budget for the window scripts (2026-12-28)

The owner: "you are overtesting". The rule now: all window scripts together may take 90 s at three hidden
sessions at once and about 2,000 lines, filled by value: what would be noticed within a day, and what has really
broken. `apps.sh` and `shells.sh` took the place of `alive`, `slab`, `actions`, `icons`, `keeper`, `inside`,
`browser` and `daily`; `front`, `card` and `pointer` were trimmed; `--speed` is gone. No longer checked in a
window: the board page's parts by pointer and keys; memory over look switching; the shadow on apps' pictures
against the slab's; icons beyond one on one bar (letters, leaning, night, covered, under a menu); a terminal
attached over ssh, a kept command's own folder and environment, shells without tmux or switched off; web app, link,
GTK and Terminal=true starts, foot inside, the slab that says an app opened outside; `./start.sh`; rogue card
clients (`host/tools/rogue_card.py rules` and `greedy` still run by hand); the front layer's demo page; the search's
settings by arrows, history file, flights to a start out of sight; the menu as a list; large pictures, resize,
swapchain and the cube on a full card.

## Fewer window scripts, last part (2026-12-28)

Under the budget: the window scripts are 1,645 lines and 227 session-seconds (76 s at three sessions), from 3,124
and 537 (179 s); `sound.sh` (281 lines, its own sound server, not in `check.sh`) is left as it was and not counted.
`undo.sh` and `bar.sh` went into `apps.sh`, whose terminal already was their scene; `stand.sh`, `lift.sh` and
`things.sh` are `objects.sh`; `clip.sh` has one desk. No rule needed a new unit test: what left the windows
(history, heights, riders, trades, the ray) is in the unit and property tests already. Speed's many desks are out
of the drawing code (offscreen pictures and a floating console's equal byte for byte).

No longer checked anywhere but by use:
- Undo: a long mixed history back and forward through real gestures; the view following a new app and a jump to
  what is put back out of view being no steps; the glide back, and reduced motion's jump; `Ctrl+Z` in the middle
  of a drag; an app that refuses a size; shapes chosen while paused; `Z` alone and `Ctrl+Y`; a click in the app
  apart from typing; an app's own maximize as a step.
- Title bar and filling the view: an app asking to be maximized or full screen (also before its first picture),
  moved or resized by its own bar; `Backspace` as `view.back`; turning round in flight; reduced motion's frame
  count; the window resized while an app fills it; a slab without a window moved or closed; an app killed while it
  fills the view.
- Cube: on and up the console, its shadow there; night: shadow and light on pictures (the x1.3 limit), a film's
  speed under it; dragging it leaning; closing the window under it; its rise being smooth; wheel size, Shift-drag,
  reduced motion, no frames out of view or on the board, the lying pointer on it, `app.go`, `app.move`,
  `app.close`, starting it from the search.
- Floating: the trade of places, resize against a neighbour, its menu and `Alt+E`, a leaning click at night, the
  console hidden under a floating window.
- Clipboard: with the desktop, pictures and several types, the primary selection, clearing, a manager taking over,
  and programs without a window (`wl-clipboard`, `nvim`).

## Apps drawn at the scale they are seen at (2026-12-28, `prototype/blood-sharp`, issue 55)

README "Apps on slabs" and `../host/NOTES.md` "Scale" say the behaviour. What was chosen, and measured (RTX 3090,
1920 x 1080 headless sway).

- **Exact when flat, steps when not.** Flat, the app is asked the zoom itself (the camera rounds it to a 120th,
  `geom.zoom_for`), and the picture is put on whole pixels at rest: a step would filter every glyph. Leaning no
  picture lies on the pixels, so few steps, kept while between 1/1.05 and 1.35 times what is seen.
- **Caps:** 4 (the camera's nearest); 4096 x 4096 a picture (64 MB a buffer, apps keep two to four); 8192 a side
  (the host's buffer limit).
- **From rest to sharp:** foot 160 ms, GTK 155 to 170, Chrome 180 to 230, mpv 205 to 225; 150 of it is the wait.
  foot at rest then draws 0 frames.
- **Card memory, MiB, zoom 1 / 2 / 3:** foot 640x432: desk 291 / 295 / 303. mpv 640x360 film: app 349 / 364 / 384.
  Chrome 668x408: app 51 / 72 / 100. The desk's own use does not grow for a card picture.
- **A film** is drawn larger by its player, to no gain where its source is small (+35 MiB at zoom 3). No protocol
  tells the desk a source's size, so it is asked like any app.
- **A terminal's grid** changes by a few columns or rows with the scale, at whole scales too (foot 80x24 at size 12:
  84 columns at 2). Only the terminal could keep it.
- **The desk's own lettering** is sharp at every zoom. The app icons on the bars are loaded at 32 px, so soft above
  zoom 2; larger ones would need levels for zoom 1.

## Heights follow places (2026-12-28, `prototype/blood-heights`)

Two faults the Blender comparison found. A window dragged onto the console went through its raised back (39 px):
over a slope its target height changed every frame and each change started the ease again, so it crept. A thing let
go near an edge hung 51 to 96 px up: the smooth way down past an edge was also used at rest.

- **One function** (`levels`, `footing`, `onto`; object.blood) for all: how far the two bodies' outlines are apart
  says how much of the way onto the other one is. While a hand moves one of the two it comes up over a stretch of
  1.5 times the height to climb (never steeper than one to one); at rest it is up or not. No clock in it.
- **Eased** only after something else changed (picked up, let go, lifted, used, one came or went, a size): then
  `z = max(what is under it needs, the eased way there)`. A `Stamp` of those things says when, so moving what is
  held never starts the ease again (lift_hands.blood `Plane.level`). Reduced motion: at once, the same function.
- **A stander's body** is a disc of 0.94 of its half size (`Object.reach`), one value for all shapes and turns, so
  that a turning thing does not bob at an edge: a ball exactly; a cube reaches 0.74 face on to 1.12 on a corner, a
  ring 1.06. A thing now stores its height (`z`).
- **A held stander goes over other standers** too, by the same rule; before they went through each other.
- **Picked up from under another**, the one on top steps aside as in a trade while the held one comes up
  (`trade` also while held, never moving the held one); what still overlaps then is passed through (`Plane.passing`).
  So a fast drag in the first quarter second can still cross the one that lay on it: the one crossing left.
- **The Blender check** measures a floating thing from where the desk puts its foot (middle less half size) to the
  highest surface under any of it: its lowest point also says how it is turned, and was up to 0.26 of the half size
  off with nothing wrong.

## One true perspective (2026-12-28, `prototype/blood-true`, issue 55)

Every object is drawn, lit, shadowed and picked by the camera's own perspective (`geom.sheet_matrix`;
`geom.raised` for places over the plane). `geom.lifted_matrix` and all that existed for it are gone: the moved
bodies, `carried`, the chord depth, the far-off eye of the Blender check. A raised window is a little larger and
shifted, as a thing of that height is. A test holds drawn, picked and lit to one place (pick_tests.blood).

- **Sharp text** is one rule for every picture (`sharp.blood` `Plane.fit`). A scale is asked in 120ths, so a
  picture may be up to width/240 px off what is seen. Seen level (straight, not turned) and at rest, a picture
  within 1/240 (and half a pixel) of the seen scale is grown about the window's middle to lie texel on pixel: up to
  about width/480 px a side off its frame, and the pointer is mapped to match. Any other is filtered into its true
  frame. A window lying straight at zoom 1 is the same as before, byte for byte.
- **While it moves** (held, gliding, its height or the camera changing) no scale is asked and nothing is snapped:
  the picture is a little soft until it rests. No step while a window is dragged over the console.
- **A terminal** is drawn once, at twice its size, and filtered to what is seen, as before; raised, that is down by
  a little under two at zoom 1 (main: by two) and up by a few percent at zoom 2. Both read well in enlarged crops.
- **Grabs** are measured on the level the window had when taken (`Page.take_window`), so a grab without movement
  moves nothing and the point taken stays under the pointer. A corner drag of a raised window therefore grows it
  by less than the pointer goes: 38 px for 40 over the console.
- **A terminal is told its scale** as its window is made, before its first picture, when its menu entry is known
  by then (the host does not configure a window that has drawn nothing).
- **Left:** the full Blender run with the desk's eye (ten scenes were run: no place differences; one lamp-shadow
  difference of 315 px on cube-on-console, at the foot of the tray's lower wall, as noted under "Against Cycles").

## Shade beside objects, and lamps past every object (2026-12-28, `prototype/blood-contact`, issue 55)

- **One solid an object** (sun.blood `Solid`, after the tiles in the sun's uniform block): a box over its
  outline from its underside to its top, the top rising past a knee (the console's leaning panel); a thing: the
  ball that hides as much. The console and the slabs push theirs where they are built. A new mesh that should
  hide the sky and lamps pushes one.
- **Sky** (sun.wgsl `sky_seen`): each solid's form factor at the lit point, Lambert's sum over the edges of the
  faces seen, cut at the point's horizon; rounded corners are pulled in across them. Every object gets it: the
  ground, other objects, things' bodies, app pictures (as far as "Shadows on apps" lets them). Only the sky is
  dimmed: the fill light throws no shadow in Cycles either. The elements' contact shading is kept within one
  object, where it shades keys and wells.
- **Against a blur of the sun picture's outlines**, measured on a 420x260 slab against rays (worst / mean miss of
  the share of the sky): lying 0.13 / 0.02 against 0.13 / 0.04 (the blur loses the far tail: 0.00 where 0.09 of
  the sky is hidden), floating at 24 px 0.04 / 0.01 against 0.04 / 0.02. The closed form is truer, needs no
  wider tile margins and nothing drawn anew.
- **A round model hid the sky as a square**: the corners of its box showed on the desk under a round stand (the
  owner saw it). The corner radius of that box is now measured from how far the model reaches, and a round one is
  asked as a box turned to face the point, so that its edge is a circle.
- **Two objects together** hide the sum of what each does, less the lesser times the cosine between their
  directions: side by side the sum, one behind the other the greater. Against rays over eight pairs it was never
  darker than the truth (0.001) and missed by 0.03 in the mean; a product was up to 0.09 darker, the plain sum
  0.15.
- **Strength:** "Shade around objects" (`light.surround`, in every set; 100 is as Cycles). At 75 the pale
  canvas above the console's tall back edge stays a touch cleaner (tried by eye, not run against Cycles); 0 costs
  nothing.
- **Lamps** (lamp.wgsl): no picture per lamp. Every solid is asked along the ray to each lamp (boxes as before,
  balls by the ray's nearest pass), and the fine relief (knobs, keys, a tray's wall) by the same element sweep
  the sun uses, from the three tiles towards the lamp. A shadow map per lamp was weighed: what is above a lamp
  does not project, its filter mixes a face with the knob on it, and it would be drawn again every frame a cube
  hops. A lamp under the plane of a leaning or floating face now lights none of it (it shone through).
- **Fixed on the way:** the crease's dark line was drawn on whatever lay over it (a stripe on a window over the
  console).
- **The night canvas** was not ours: the Blender check gave every face a mirror layer, which the desk's level
  faces do not have (they show their own colour). Without it Cycles' canvas is 31 35 41, the desk's token. The
  check now also renders the lamps white where it asks what stands before them: with coloured ones the brightest
  channel hid the other lamp's shadow.
- **Cost** (RTX 3090, 1920x1080, console, 3 windows, 2 turning cubes, `--times` live in a hidden session): the
  whole picture 0.86 ms at the card's full clock (10th percentile of 530 frames) against 0.50 without this work;
  the sky about 0.1, the lamps' shadows most of the rest. With the card idling at low clocks the median is about
  3 ms against 2.3. No new images; the sun's block is 8 KB (was 3.5). Nothing is drawn at rest. A slower
  computer: "Around" at 0 drops the sky's cost, lamp brightness 0 the lamps'; choosing that by the measured time
  is not built.
- **Against Cycles** (62 scenes, the check as corrected, the same for old and new, on this work's first base):
  53 places differed before, 28,000 pixels; 5 after, 3,400, all of which differed before: two sun edges
  (random-23, -25) and, by day, lamp light that the desk mixes into a pale face by design and Cycles adds
  (two-cubes, random-27, -29; the sky dim makes the first two a little larger). On main with "Heights follow
  places" there is a sixth, marginal one: two pixels of lamp shadow at the foot of the tray's lower wall
  (cube-on-console).
- **The check's ball and ring scenes showed cubes** (a new thing turns into the kept shape, and the picture was
  taken first); they pause it now.

## The dock as a row (2026-12-28)

Form 2 of issue 28 is the row; the model of the plane (form 1) and drawing back (form 3) come next on the same data
(`desk.dock`) and actions (`dock.*`). The model was added on 2026-12-29 (below).

- A kept app lies flat and an open one stands: the material says what dots would, and costs no extra mark.
- The one in use is the object with the keys. An object that takes none (a cube, the console) counts as in use
  while the view is where the last press took it, until a press beside the dock.
- A menu over the dock is placed above it (`floor`) and still drawn on the whole window: a smaller canvas moved
  every part of it.
- A terminal's frame on the card, idle RTX 3090 (210 MHz, so only the ratio says much): 2.5 ms without the dock,
  3.5 ms with it. The plane is not redrawn; the extra is the kept picture of the plane laid over and the tray.

## Title bars that keep their size, and the far view (2026-12-28, `prototype/blood-bars`, issue 25)

- `bar.blood` `bar_at(scale)` is the one rule, for every object; `bar_view.blood` `Page.scale_of` gives it the
  scale an object's top edge is seen at (the least of the two ways, so a leaning bar is still tall enough).
  Solids, shadows, keys, ink, icons, pictures and the pick all ask that.
- A key is 24 px at every scale from 0.35 up: 24 is the least target (WCAG 2.5.8) and was already the size at
  rest, so farther out it cannot shrink. Nearer, the bar stays 38 px and the slab's top edge comes down to the
  app's. Farther, see below.
- **Farther out the bar first gives up its slack** (2026-12-29). Kept 38 px on the screen it grew down over the
  app from the first notch: half a terminal's first line was gone at 0.9, all of it at 0.75, a browser's tabs at
  0.5, and the text seemed to jump while zooming. Now it is as tall as the room above the window is seen, down to
  25.8 px (`LEAST_TALL`: the keys and 0.9 px round them), and only past 0.679 does it cover the app (13.6 units
  at 0.5, was 38). 25.8 and not 26 so that four notches of the wheel (0.683) cover nothing. Icon, words and keys
  keep their size about the bar's middle line (`BarAt.row`, what they are measured from). A key comes before the
  rim in `slab_spot`: in a low bar it reaches up to 0.9 px under the edge, into the 6 px grip.
- Not taken: growing up out of the outline instead, into the room above. It would lie in the neighbour's rim as a
  second solid at the same height, and what is picked there would be a toss-up.
- **Far view.** From 0.45 down to 0.35 an object's parts give way to its icon and name (`BarAt.away`, smooth):
  the parts' solids sink (`Scene.relief`), their ink fades (`Scene.veil`, the fraction of the ink's colour token,
  `../engine/shaders/ink.wgsl`), the app's picture and the icons fade by alpha. What is picked goes over once, at 0.4:
  below it all of an object is the handle (click: `app.go`, drag: move, double click: a window fills the view,
  wheel: the view's zoom). Windows and the console show icon (or letter) and name; a thing has no flat top and
  keeps its look. One stretch for all: at 0.4 the console's mute keys are 11 px high. They are under 24 px
  already at 0.86, but a console that turns into a tile there would be worse than small keys.
- **A double click from far**: the first click sends the view on its way, so the second is known by time and
  place alone (`Page.far_again`), not by what is under the pointer then.
- **A narrow bar** keeps close, then maximize, then room for the name (32 units), then fit. The place kept for
  minimize is given to the words only when they would lose that room.
- Keys are the look's small keys (`look.parts.icon_key`) as solids, down while pressed or on, without fillet or
  slot (no room). Their heights change at once, not eased. A window off the plane has flat signs: the front
  layer has no solids.
- **What lies over a window rests on its keys** (`Plane.stud_bars`): a second piece of the window's object, the
  ground the keys can stand on in any view. The view does not change heights, so over the app near that corner a
  thing also rests that much higher when seen near. Keys grown farther out are no higher than at rest. Found by
  Blender's scene `console-on-window` (the console was 6.9 px into them).
- **A terminal through a zoom** keeps its rows and text in place: it is drawn once, at twice its size, and told
  no other scale by a zoom (checked once with a throwaway script: bash in foot, 12 x 48 throughout, out to 0.425
  and back, the picture at zoom 1 the same to the pixel). Nor is any other app
  asked a scale under 1 (`scale_for`), so zooming out from rest re-wraps nothing.
- **Heights and room do not follow the view.** They are the plane's (stored, undone); a zoom that moved what rests
  on a bar would be the jumping the owner complained of. So what stands out of the console (`juts`) is measured
  only while it is seen near (once at full size if it never has been).
- Cost (6 windows, hidden session, one run): solids are rebuilt each frame of a zoom or lean, 0.28 ms of the
  processor (1.0 at most), the whole frame 1.4 ms.
- Left: easing of key heights; at the middle of the stretch both looks are half there, if the view rests at 0.4.

## Settings kept over a restart (2026-12-28, `prototype/blood-keep`)

- The file (`settings_file.blood`) is patched, never rewritten from memory: a write changes the lines of what was
  changed since the last one, on the file as it is then. So hand edits, comments, unknown ids and broken lines live
  without any merge code. It is not watched (neither are preset files); an edit while the desk runs counts at the
  next start, unless that same setting is changed in the desk first.
- A habit is what `Habit.get` knows, no list of sections: that also mended "put back" on `pointer.lies` and
  `console.at_start`, which set them off.
- The command line's settings are remembered as held (saved value, forced value) and drop out when the person
  changes them; they are part of an undo step.
- Offscreen pictures read no file, so that a picture is the same on every computer. `tools/headless.sh` gives each
  hidden session its own `XDG_CONFIG_HOME`.

## Asking for attention (2026-12-28, `prototype/blood-keep`)

- A token is good when the client that asks for it has the keyboard's focus. The serial is not checked: it says
  when the person last did something, the focus already says whose doing it is. 60 s, once, not cryptographic (a
  client on our socket is one we started or one of the owner's).
- A program that runs already and answers a new start gives no window of that start's process, class or mark. Its
  activation token is what names the start: the waiting slab goes, the window that asked is gone to. A new window
  of the running program takes the start's place the same way when it asks before it is on the plane.
- Nothing is gone to while the person drags, holds a button or has the search or a menu up: it is marked.
- The mark is the accent's plate under the key's icon and a dot on the bar. No movement.
- The dock's page was not redrawn on a change of look or night (`Page.follow`); mended with this.
- Blood's lint does not take a `@c_fn` callback for a root: what only an app's request reaches looks unreached to
  it (`unwired_export` on a tested method), so the tokens' once-only rule is checked by `../host/tools/check.sh`.

## Icons by the size seen (2026-12-29, `prototype/blood-model`)

- **One way for bar, far view, dock and search.** An icon is a name (the entry's `Icon` value) and a size: 32, 64
  or 128 px, the first that is not clearly under the pixels it is seen at. The loader's thread finds the file
  (`launch` `Icons.at_least`: a PNG at least that large or an SVG before a smaller PNG, also from a theme
  inherited from) and draws it; until it is there the nearest size loaded stands in, else the letter. No folder is
  read on the program's own thread any more, and a theme's generic program picture is gone: the letter or the
  drawn sign stands, in every place.
- **Card:** one sheet, 1024 x 1578, 6.2 MiB (before: 5), with a band per size: 360, 60 and 35 icons, and the
  lying pointer's picture under them. A full band gives up what was asked for longest ago, never what the last
  two pictures asked for. All 151 apps here at 32 px: 127 icons, 45 ms on the loader.
- **The front layer's icons are filtered** when not drawn at their own size (`front.wgsl` `fs_icon`, four taps),
  so a quad of any size can show any step.
- **Far view:** the icon is up to 96 px (half the object's height, 0.6 of its width), no longer 32.
- **Drawn signs** (`sign.blood`): strokes in a box of 32, a value of the object's card, for what brings no
  picture: the console's three faders and the cube. Drawn in the ink of the day or night, on the dock's key, the
  search's row and the far view.

## The dock as a model of the plane (2026-12-29, `prototype/blood-model`)

Form 1 of issue 28, beside the row, on the same items and actions (`Target`: a key of an app, or a block of one
object; `Item.only` narrows an app to it, so `apps.press` and `apps.menu` take an object's name). Row stays the
default until both have been tried.

- **Where:** the row's place, bottom middle: one habit, one hide rule, and the screen's edge stops the pointer.
  Ground up to 360 x 190 (30 % x 24 % of the screen), tray 392 x 222 with its 16 px rim (10 px let the recess's lip
  draw a second outline).
- **Scale:** all objects with air, at least a screen's worth (one window is not blown up to the whole tray).
  Strays: while the median short side would be under 20 px, the farthest from the median centre is left out of the
  fit; the rest are then as large and as centred as without it. Hysteresis: kept while all the best view shows is
  inside and the best is under 1 / 0.75 larger. It holds still while a hand is on it and glides 0.25 s after.
- **Targets:** under 24 px a block takes a press around it, the nearest wins, then the smaller, then the higher.
- **Height** is hinted: 3 + sqrt(z + body) px, 4 to 16.
- **Cost:** redrawn only when a block, the frame or a state changed (the window check's rest step runs with it up).
  A block is 19 KB of vertices; the dock's page has 2 MiB each of vertices and indices (before 1) and draws at
  most 96 blocks; its buffer is about 2.5 MiB larger. A block whose middle is under a higher one shows no icon
  (icons are laid over the solids).
- **Night:** a block is told from the ground by its shade and icon more than by its colour.

**Against the row,** by Fitts (ID = log2(D / W + 1), from nine places over a 1920 x 1080 screen, to every window;
model W the block's short side, at least 24; a row key 44; a second window of an app needs a 28 px menu row):

| windows + console | model: blocks, mean ID | row: mean ID, windows needing two presses |
|---|---|---|
| 5 + 1 | 24-41 px, 4.37 bits, one press | 4.90 bits, 2 of 6 |
| 15 + 1 | 24-32 px, 4.56 bits, one press | 6.22 bits, 12 of 16 |

At about 0.1 s a bit that is 0.05 s at five and 0.17 s at fifteen, and the row's menu must also be read (terminals
often share a title), which Fitts does not count. For the row: its keys stay put (the model's blocks move as their
objects do, and it rescales), a kept app starts from a stable place, and it takes 64 px of height against 222.
Recommendation: **keep Row the default**; Model is the better one for a plane with many windows of few apps.

## Poses, and resting at a slant (2026-12-29, `prototype/blood-slant`)

Every object has a pose: a sheet (`geom.posed`) tipped about the line across the middle of its underside and lifted
there. Lying, floating, the console's leaning panel (`pose.carries(console_lean)`) and slanting are one thing; all
that draws, lights, picks or hands an object asks it. Turning on the plane and tipping sideways stay out.

- **Where it rests** (`skyline.blood`): the upper hull of the heights along its depth, the slope under the middle of
  its weight (averaged over 16 px, so it does not jump), then as low as goes into nothing. Level under 2 to 3 degrees,
  given up from 30 to 36, level on what is 20 to 28 px high (a window on a window). The angles fade, so a small move
  is a small change; in a fade it touches one place only. A pose is derived from places, so undo and a restart keep
  nothing more.
- **Studs** are read off the console's mesh (what is drawn), 24 px cells: the dials are mesh, not elements, and from
  elements alone a window rested 3.8 px inside a knob.
- **Held**, the tip follows softly (0.07 s) and the height is for the tip it has.
- **Default Slanted**, by looking: a window over the console reads as lying on it; level, it hangs over the front.
- **A picture's shadow** is asked as a point of the world on the ground's sheet; asked on the slab's own sheet, the
  well of its face took the picture for sunk and shaded all of it.
- **Blender** (`compare.sh --only '^slant-'`): front, middle, back, over the side, at night, with a cube on it: no
  difference, nothing in anything, films included. `tools/blender/drop.py`, by hand: the same window dropped as a
  rigid body. Front: it rests at 14.0 degrees, ours 15.8, having slid 41 px. Middle and back slide on (124 and
  440 px, 15.0 and 4.3 degrees against 21.0 and 20.0): a free body moves to where it is at ease, ours stays where it
  was put, so only the front compares.
- **Limits:** room and overlap rules use the lying outline, a little longer than the tipped one covers. Only the
  console has studs; another object's top is its solid. A slanting window over one corner of support does not roll.
  `app.go` from a script right after `app.move`, before a first frame, squares to a pose without the studs.

## The plane as the switcher (2026-12-29, `prototype/blood-back`)

Form 3 of issue 28. The row shows apps (which window of an app is a menu and reading titles); the model shows every
object, as nameless blocks in 392 x 222 px. Drawn back, the whole screen shows the real things where they are, with
large targets and names, in one gesture from inside an app. So it has no tray, thumbnails, menus, drag or hover
plates, and offers only what is open (kept apps that are closed are the dock's and the search's).

- **Key:** `Alt` + the key above `Tab`: left hand, bound by neither Hyprland nor Omarchy (they have `Alt+Tab`,
  `Alt+Space` and `Super` with that key, Tab and Space), wanted by no app, and of the window-switching family.
- **Data and actions:** the dock's items (`dock_gather`) and `app.go`; no second list. `apps.press` is not used,
  as on the object in use it means back. Order of use is `Object.used`.
- **Names** are keys of the dock's page on the front layer, in screen pixels, laid where each object will be, so
  they are there from the first frame and input is taken before the flight ends. Bars and far faces do not grow
  meanwhile: objects look as at rest, only smaller. No sharper app pictures are asked for while drawn back.
- **Zoom:** `Camera.head` goes past `ZOOM_MIN`, so the view from before comes back exactly and strays are reached.
- **Left:** undoing a choice made from a large window does not make it large again.
- **Trays** are in it (2026-12-29): in the fit, and as a last kind of thing under the others (`overview.pick`,
  `tags`), chosen by bare ground, name or number, never a step of a tap or the arrows. The name is on a plate, so the
  tray's own name, a tile's name and the far faces are not drawn twice while drawn back (`Told.unsaid`).

## Minimising: shrink in place

Option A of issue 28. From first principles: who minimises wants a thing out of the way, still running, back in one
press, without losing where it was. On a flat desktop it also uncovers; on the plane nothing is covered, and moving
aside or zooming out are there already (one must be remembered and undone by hand, the other shrinks everything).
**Kept:** running, place, size, icon and name, one press back, undo, restart. **Dropped:** going elsewhere, drawing,
keys, any resize; a tile has no keys of its own (the menu closes it).

- **The stored object is the form in effect.** Parked, its solid is the tile and the whole form is put aside
  (`Object.aside`), so room, height, riders and picking need no word about parking. The few writers of a shape
  (a window that resizes, the keys' studs, the console's columns) write the whole form or wait.
- **Top left stays**, by the icon: the eye finds it where the bar had it, and it is one rule for every outline.
- **A tile is one size on the plane** and `is_far`: all handle at any scale, drawn by one path for windows, the
  console and things (`Plane.slab_ids`, `Page.tile_face`). A small thing's tile is larger than its solid; where
  that has no room it floats.
- **Coming back** restores floating only where there is still something under it; `Page.unpark` is the one way,
  and nothing that hands keys back (view back, closing the search) calls it: a parked one takes no keys.
- **Drawn-only movement:** the rules take the new form at once, `fold` moves what is drawn (`Object.drawn`), by the
  movement speed; reduced motion or no speed: at once. While it grows, the face is the tile's.
- **Left:** a parking strip (option B) waits for groups.

**Driven by hand** (2026-12-29, `prototype/blood-tiles`), which found: the search said "open" and two windows of
one title could not be told apart; a minimised app that asked for full screen was told it had it; the desk ended
(`Anim.value` out of bounds) when a part came after the movements were counted (console minimised, `Ctrl+0`, then
the cube minimised); the kept file kept the numbers of members whose apps had ended with the desk.

## Materials as files (2026-12-29, `prototype/blood-reflect`, issue 20)

The recipe is wired, and brushed metal with it (below).

- One function draws every surface (`../engine/shaders/surface.wgsl`, `made`); a vertex carries its material's number.
- The library's numbers go into each look's set as section NAME, so settings, presets and undo needed no new path.
- A face that names no material is of the panel's (raised) or the grooves' (well), by its colour token
  (`Mesh.made`); a floor lined with another than the grooves' is a face like any other (dials are cut into it).
- `use.velvet` takes velvet out of the tray only; a part set to velvet by hand is velvet.
- Old `velvet.nap` is read as `velvet.grain`; a preset written here says `grain`, which the frozen Rust skips.
- Against main: 16 pictures (4 looks, day and night, board flat and desk leaning, velvet and glass in some) byte
  for byte; with a lit cube, day 1 of 255 at most, night the same.
- Not measured: frame time. Not seen on a real screen.

## Groups (2026-12-29, `prototype/blood-groups`, issue 30)

- A tray is an `Object` with `mat`: it holds no room against others and nothing up, only against trays, and is not
  in the heights at all. That is the one difference; drawing is a thin slab in one of eight palette slots (the
  accents washed into the raised face), dragging is `goes_with` feeding the riders of any drag.
- **Not by the rules of others:** members lie at height 0, inside the tray's 3 px (not raised by it); parking and
  lifting are refused; `Close` removes the frame; the dock leaves it out; a rename is not undone; a removed group
  is not offered by the search.
- While a tray is dragged its members are up as a held window is. Where one would come down in something that
  stays, or the tray on another tray, the whole group goes to the nearest place where none does.
- **Room, one rule** (`Plane.grow_for`, `space.place.stopped`): the tray becomes the rectangle round itself and the
  newcomer with the name's strip over it, margins stopped short of what is not its own. `behind` turns each such
  thing into forbidden ground for the newcomer (exact, as the tray is a rectangle round both), so that the free
  place function finds where it may go. A frame moved alone keeps its strip off the members it leaves.
- **Decided:** a window put under the name is not moved, the tray grows up (moved only when it cannot); a
  non-member left half on a tray is set off it; `app.move` onto a tray joins it, as a drop does; a new cube opens
  in the group in use as an app does; fitting refuses when something foreign lies between the members.
- **Sizing zone** (Fitts): taken as a window's rim (16 px inside) a tray left 8 px of its 24 px margin to move by,
  and moving is by far the more frequent. 6 inside and 10 on the bare ground beside it keeps 16 px to size with and
  gives 18 to move by (`tray_edges`; `Page.under` asks for bare ground only, so a neighbour wins).
- **A member that changes by itself** (`Plane.follow`, one function for a window, the console's columns and a cube):
  the tray's side goes with the member's side that moved, out where it grew, in only where the tray's side held it
  (within the margin), so nothing is remembered and a size set by hand stays. `space.place.stopped` gives partial
  growth; under the name the member goes below it. `Plane.against` (what lies, and foreign trays) is what a window
  may not grow onto or be sized over.
- Belonging is `Plane.belong`, not a field of the object, so that a window its shell brings back later is still
  in: the shell's note carries the number its slab had, and `Plane.renumber` moves the belonging to the new one.
- Driven by hand in a hidden session, which found: a member took no clicks (all tops are as high as the tray's,
  and of two as near the later wins: `top_met` now takes mats first), a tray's sides did nothing (the hands called
  it by a slab's name), and a kept shell came back out of its group.
- **The name** is typed in the front layer's field (`Front.naming`): whatever takes the field away keeps it, only
  `Esc` does not. Asked only of a person (`Page.by_hand`: a menu or the search), never of `--do`. Undo holds an
  object's number of the name (`Object.named`, `Plane.names`), as it holds its tint.
- In the dock's model a tray is a `Thing` that lies `under`: a plate 2.5 px high (at 1 the ground's floor hid it),
  in the fit with everything else, hit only where nothing that stands is (`desk.dock.hit_over`). Its drag is a
  block's: the group moves (undone as any).
- **Left:** several selected objects (there
  is no selection yet); the folded group.

## Brushed metal (2026-12-29, `prototype/blood-reflect`)

- `surface.wgsl`: `brushed`. Anisotropic GGX for sun, fill and lamps, roughness as Blender takes it; a metal has
  no colour of its own, it mirrors: the sky upwards, the raised face's colour round about. Cycles with the same
  numbers shows the same two fans in the same places.
- **The room** is also brighter where the sun stands and opposite (`toward`): a uniform sky gave fans no dark
  side, and Cycles' knob looks flatter than ours for it. Chosen by eye, not physics.
- A highlight is rolled off above 0.55 linear (`KNEE`), or the fans clip to flat white.
- The middle of the grain is the element of the body being drawn; the angle it has turned by is in the uniform
  block, (object, angle) for 16 dials (`palette.turns`), sent again when one changes.
- The metal's luminance is held 3 to 1 from the theme's ink (`held`), and words on it are held to 4.5 by
  `readable`. The pointer of a metal dial is the ink, not the accent: decided by pictures (the accent vanished
  into a pale fan by day).
- Night colour is 0.40, not the 0.72 of the first guess: at 0.72 the knob was plain mid grey under the hold.
- **Cost trap:** anything added to the loop over the lamps is paid by every lit pixel. The metal's numbers in it
  cost plastic 32 % of the frame; `mirrored` works them out apart, taking the lamps' visible share from the loop.
  Card time with two turning cubes, full clock: main 953 us, this 972 (plastic) and 970 (brushed dials).
- No shimmer: 1.3 degree steps of a turn change the dial off the pointer by 5 of 255 at most; a slow zoom
  0.8 of 255 on average, of which the grain is 0.3.
- Against main: the 16 pictures of the four looks and two with a lit cube, byte for byte.
- Not seen on a real screen. A metal's lamp shadow is the average share of all lamps, not its own per lamp.
  More than 16 dials: the grain of the rest does not turn.

## Random runs of actions (2026-12-29, `prototype/blood-hunt`)

A throwaway driver ran random actions and pointer events on a `Page` without a window, about 1000 a second
(not kept). Fixed from it: an empty menu trapped; a minimised app kept the keys after undo; a drag holding what
had ended brought it back as an object of nothing; a closed app taken into a group sent the tray away; undo left
members off their tray and newcomers on it; a thing grew onto its neighbour.

- A newcomer keeps off the place a gliding one is bound for (`Plane.bound`), not only off where it is now.
- **One rule for a member the desk moved** (`Plane.keep_in`: new window, resize, back from a tile, reopened, put
  back): the tray grows to it, else it stays if on the tray and not under the name, else it comes to where the tray
  holds it, else it leaves the group. A tray only grows out first and comes in afterwards, or it turns inside out.
- **What comes back from a tile takes its place:** a tile under it goes to the nearest free place, and undo puts
  both back.
- **Undo:** a tray follows a resized member from where it lands, not from places passed on the way.
- A second run (2026-12-29) still sees, rarely, and not traced to the end: a member off its tray; a window of no
  group on one; the console or a window lying in another, mostly after undo; two trays on one another; undo then
  redo giving another tray size or window place (some are the driver's: what opened or closed in between is no
  step, and undo does not bring it back).

## What a thing's app brings (2026-12-29, `prototype/blood-models`, issue 85 step 1)

- Models are triangles beside the distance-function shapes, not instead: the cube's path is untouched (its pictures
  by day and night are pixel for pixel what they were).
- A model's own shadow is a march over a height picture of it, made on the processor once a version: a shadow map
  per lamp would cost a pass each and a model is mostly ground. Its limit: an overhang shades as if solid below.
- Models write depth; the kept depth of the plane must not get it, so the pass draws on a copy of the depth.
- **A float hash in a shader is not one value per place:** a corner of the noise came out differently from the two
  cells beside it (the driver rearranges the arithmetic), which showed as squares in the clouds. In integers since.
- **A call through a stored `fn` whose result owns its contents** is taken by Blood 0.0.25 to borrow from its
  arguments (`view_escapes`); `.clone()` of the result is the way out (`Page.asked`).
- Not done: parts on a shape of the desk's are not hidden by that shape.

## Feeds and what a thing remembers (2026-12-29, `prototype/blood-feed`, issue 85)

- **A feed is not a field of `Kind` that holds the function.** Blood 0.0.25 keeps no function with `needs` as a
  value, and allows no `provide` in a plain function, so a kept function can do nothing outside. `Kind.feed` says
  there is one and which variables it gets; the function is a line in `bundled_feed` (`src/bundled.blood`), whose
  `needs` grows with what an app's feed needs.
- The process is this binary as `/proc/self/exe --feed WORD`, started with `launch.spawn` (a session of its own,
  every other descriptor closed). `PR_SET_PDEATHSIG` ends it with the desk even while it waits on the network,
  where a closed pipe is only noticed at the next write.
- `State.own` is left out of undo: undo records what the desk itself changes (place, turn, shape), and it cannot
  know what a step of an app's numbers is.
- A focused thing did not hear `Alt+P` / `Alt+E` (`page_key` looked at parts only, and a thing's row keys took
  `Alt+P` for `P`); fixed with the check that found it.

## The map and the HUD (2026-12-29, `prototype/blood-map`)

The dock stays a row (owner); the model of the plane became the map, and with it the first step of issue 87: the
dock and the map are two entries of one list (`hud.blood`: place, when, size), laid out by one function. It
replaces "as a model" above. Arranging by hand, more components and an app's own HUD are later steps.

- **A component is plain values; its page is `Tray`** (`tray.blood`), which both use: there, fading, the pointer
  at its edge, its picture. The two differ only in what is in them. The front layer has a third page (`MAP`), so a
  change to one does not build the other.
- **The map reuses the dock's actions** for its blocks (`apps.press`, `apps.new`, its menu), since a block stands
  for one object. It has no keys of its own: the row and drawing back have them.
- **Moved far enough:** 40 px at the window's middle, 8 % of zoom or 4 degrees, from where it rested; 1.5 s
  without a change is a rest. So a nudge never flashes it, however many are made one after another.
- **Not ComfyUI in three places** (read from `useMinimapInteraction.ts`): the frame is taken where it is grabbed
  and does not jump to the pointer; the wheel keeps the point under the pointer where it is; a press on bare
  ground is a flight, not a jump. Like it, the fit ignores the view (a view off the map is a dot at the rim).
- **`dock.form = Model`** in a kept file is rewritten once, as Row with `map.show = Always` (`brought_up`).
- **`M` was reduced motion's**, which is a setting one can search for; it gave the key up.
- A component at the left or right middle stays level (the dock is not turned into a column).

## The weather on the desk (2026-12-29, `prototype/blood-weather`, issue 85)

- **One turn is one day.** The land turns by the thing's own matrix (`State.turned`), as the sun goes, so that the
  sun stays where it is seen: far side in the north, front in the south. First the rim was part of it, the hour
  shown under the sun; the owner wanted it in front, time running left to right, so the ring now turns by itself
  (`Look.swing`, against the land in the north, with it in the south). The words before the land are counter-turned
  in the model's frame so that they stay flat there. The rim shows the next 24 hours, each in the block of its
  hour of the day.
- **The land is kept, not grown by the feed** (`Kind.keep`): the desk has the cost once per new heights (13 to 17
  ms) and only for a seen thing; grown in the feed it would be 540,000 numbers, and a block takes 65,536.
- **A step of the hour builds the model again, 13 to 14 ms of the main loop** (flat country, 54,000 vertices):
  painting the land about 7, the rest reading what is kept, the rim, and the desk's check, bounds, height picture
  and upload (not measured apart). Once every 3.75 s at 90 s a turn. A rim of its own part, or colours sent apart
  from the shape, would cut it.
- **Its sun is `alone`**: a lamp of the desk would shine on every window near it. A grey octagon round the thing
  was not this: it was the shade of the model's box, which grew as the land turned (`Frame.bounds`).
- `OMAPLANE_WEATHER_NOW` sets the time the feed tells, for the made-up places (`weather/build/check files`).

## Arranging the HUD (2026-12-29, `prototype/blood-hud`, issue 87 step 2)

- **The list was wrong, so it changed:** a component was wired in by name in a dozen places (the loop, the card's
  pages, the settings). Now `desk.hud.list` is one entry each, and everything alike (settings, search, pages,
  coming and going, pin, "while moving", arranging) goes over the list. Only content is per kind
  (`Holds`: dock, map, row of keys), matched in `hud_view.blood`.
- **`dock.form` and `dock.hide` are gone** for `dock.show` and `dock.stays`, so that every component has the same
  values; a kept file is rewritten once (`brought_up`).
- **One component of each.** "Add another here" offers the removed ones; no copies of one.
- **`view.all` is new** ("Show everything"): no action showed the whole plane. It is the overview's fit, staying.
- **A page on the card for each component** and one for the eight places, each with its own slice of the depth:
  sharing it, a plate drawn earlier showed through one drawn later.
- **The order in a place is a number setting** (`*.order`), renumbered for the place on each move.

## Pictures and copies on models (2026-12-29, `prototype/blood-real`)

The aim is that an app's model can look photographed; the made-up land is the demo, the weather is unchanged.

- **A picture replaces the vertex colour** unless it `multiplies`. Replacing keeps a fallback that looks right
  with a full card (the colour at each vertex); a grain needs the colour under it.
- **A model is drawn by a second pipeline only when it has pictures or copies** (`Own.rich`), so a plain one is
  drawn as before, pixel for pixel.
- **What the model's sun sees is a 2048 depth picture per thing** (`../engine/src/gpu_copies.blood`), drawn again only when the
  model, the places or the way to the sun change; without copies the ground's height picture shades as before.
  The sun is the desk's daylight, which is soft under a bright theme: a sun of the model's own is not built yet.
- **Cost** (RTX 3090 at its idle clock, the land about a third of 1920x1080, raining): 3.3 to 3.8 ms of card time
  a frame at the median, the copies about 0.3 of it, the sun's picture drawn anew every frame about 0.06. The old
  made-up land at origin/main took 4.3 ms in the same run, so the 3 ms aimed at is not met and is not the
  copies' doing: the rain keeps the whole thing drawn, with two lamps each marching the height picture.

Not built here; surroundings, haze, water and the rest followed (below).

## Surroundings and water (2026-12-29, prototype/blood-real)

- **Sun shadows** are read from the depth picture the copies and ground already draw from the sun: a search for what
  stands between, then a disc as wide as that distance times the sun's size. So the sun and the daylight march no
  height picture any more for such a model.
- **Sky seen** is worked out on the processor once a model or its copies change: from the height picture how far the
  horizon stands, and from how dense the copies are how dark it is between them, lighter towards their tops.
- **Cost**, RTX 3090, sample land with rain, about a third of 1920x1080. The card's clock falls under so light a
  load, and further the lighter the frame, so medians over a run mislead; the first seconds of a run are at full
  clock and repeat within 0.5 %. There: 0.86 ms a frame against 1.99 ms before; of it copies 0.25 ms, sun shadows,
  water, rain and lamps about 0.01 ms or less each. At the clocks it falls to: 4.5 against 5.1 ms straight down,
  2.8 against 4.9 ms leaning.
- **A dragged sun** stalled the main loop 32 ms a step: 11 ms because any setting redrew the whole desk (a thing's
  own now redraws what shows it), 22 ms because the sample grew its height field to stand a lamp. Worst frame now
  0.5 ms.

Not built: a setting for how much detail is drawn (the shader has the plain path, `rich.sky.w`, nothing sets it),
a comparison with Cycles, a check of shimmer on a turning land.

## The weather looks photographed, step 1 (2026-12-29, prototype/blood-real)

- The weather uses surroundings, copies, water and a grain picture (weather/README.md). Desk changes, all general:
  `thing.kind.Place.stretch` (a copy drawn taller), soft bodies shade a model with surroundings from its
  surroundings' sun (also over its water), and the picture of what stands round a point is made again only when the
  model's ground or the copies change, not for a model that is only painted anew.
- Measured (RTX 3090, the land about 800 px wide, playing): card 1.5 ms a frame at the median, 2.8 at p95.
  Processor 1.4 ms median, 14 ms p99, 47 ms max.
- Not done (issue 85): satellite pictures, and an hour step under 4 ms. The way seen for the second: snow, wet and
  the chosen block as uniforms (the `spare` words of rich.wgsl's `Rich`), so that no model is sent for an hour.
- The owner's target for the look (a photo of a diorama, kept in the workbench, reference only) is not met. Left,
  cheap and large first: a few large near trees with trunk, branches and a clumped crown; soft side light with
  darkening where things meet; a wooden base with grain and a lip under the cut earth; uneven ground (moss, gravel,
  tufts, fallen leaves); small warm windows by day too; blossom in spring. The person's true land, the ring and
  the hour's weather stay.

## An hour step without a new model (2026-12-29, prototype/blood-real)

- Measured, the weather playing: an hour step cost 14 ms (p99; worst 21): the sky picture made again (7 ms, because
  the lit block of the rim stands higher, so the model's ground was another), the height picture and checks of the
  whole model (3.4 ms), and the app painting its land anew (2 ms). Every frame also read the whole kept land.
- Now what changes by the hour is values the card applies (`thing.kind.Coat`, with `Model.coat` saying what each
  vertex makes of it) or a small part of its own (`Brought.Fittings`, the rim), written into its own stretch of
  the card. After: p99 0.9 ms, worst 2 ms, also with snow, rain and frost coming and going hour by hour; a step
  itself about 0.5 ms. Single frames of 5 to 8 ms were seen once in four runs on a machine also building for others.
- The coats are read by the vertex shaders from a second storage buffer by the vertex's index, so no pipeline
  has another vertex stream.

## Delete asks before closing (2026-12-29, prototype/blood-delete)

- **Who gets `Delete`** is the record `Ctrl+Z` already kept, widened from "typed into an app last" to what was
  last: the plane, an app, or a press on one window's bar or rim (`Last`, undo.blood). So a bar press now also
  makes `Ctrl+Z` over bare ground the plane's.
- **The dialog is a third page of the front layer**, after the search and the menu, not a dialog framework. It takes
  no keys from the app, so `Keep` leaves all as it was; `Close` gives the desk the keys, then calls `app.close`.
- **In the menu** `Ctrl+W` still closes at once and `Delete` asks; the row shows "Del / Ctrl+W".

Not built: dimming or marking what is asked about; the dialog stays where it opened when the view moves.

## Stepping into a thing (2026-12-29, `prototype/blood-inside`, issues 85 and 87)

- **One action with maximise** (`app.maximize`), so double click, Enter, the menu and the search mean the same for
  a window and a thing; issue 85 asks for that.
- **The others give way rather than fade or blur:** the card has no alpha or blur per object, a faded desk would
  take the eye from what was asked for, and nothing there can be used from inside. The canvas and the desk's light
  stay, so it does not read as another program. `Plane.aside` draws them nowhere.
- **The view is computed, not set:** the thing's cylinder (`Own.around`, lo, hi) is framed in the room the HUD
  leaves over its middle half; corners overlap a round thing seldom. Every later turn, lean or zoom goes through
  `Page.go`, which frames again, so all of them are about the thing and a pan does nothing.
- **Panes are data, drawn here:** an app cannot draw on the HUD, so its components look and behave as the desk's.
  A new kind of component is one variant of `thing.kind.Shows`. A choice is a row of buttons with one `on`; a
  slider was not built, as no app asks for one (the timeline covers dragging).
- **Looking round is no step of undo:** else `Ctrl+Z` would walk back through every turn before it came out.
  `Esc` is the same action as the way in, so `Ctrl+Z` after it steps in again, as after any maximise.
- **A double click takes its first click back** (state and step of undo), rather than holding every click back by
  400 ms, which an app's pause would feel.
- **The dock's D is the app's inside:** the dock is not there.

## The weather looks photographed, step 2 (2026-12-29, prototype/blood-real)

- The crispness comes from a picture painted over the ground's net and multiplied with its vertex colours, not from
  more triangles: the coat still recolours the vertices by season, snow and wet. 768 texels over the land's circle,
  about as fine as the sample land's; 240 to 280 ms once a land (release build), on the desk's loop.
- Shared with the sample land through `thing.craft`: noise, `pictured`, the cut earth and wood pictures, the rain
  streak and the cloud's three puffs. The ground painters stay apart: the sample's paints its own made-up heights.
- The desk takes 16 copied shapes (`MOST_SHAPES`, and `MOST_HERDS` follows it); with 8 a ninth shape silently took
  all copies away.
- Measured, the weather playing (flat-turns, 30 s): card 0.9 ms a frame at the median (p99 2.7), processor 0.44 ms
  (p99 1.5, worst 3.6). A first run on a loaded machine showed processor p99 5.8 ms.
- The base is round all over, so the ring may turn by itself about it.

## The outline round what is selected or pointed at (2026-12-29, `prototype/blood-outline`)

The ring was a circle on the ground with a radius from numbers the app stated: right for a low round disc and for
no other shape. Now the mark is the silhouette of what is drawn (`outline.blood`, `../engine/src/gpu_outline.blood`,
`../engine/shaders/mark.wgsl`), 3 px out and 2 px wide at every zoom and tilt, in the ink of the focus ring. No app states
anything for it.

- **One way for all objects.** The console's ring, the slabs' and trays' rings and the thing's ring are gone; each
  is marked by the same outline, the window with the keys too (its accent line stays: it says who has the keys, as
  Hyprland's active border does). The focus ring on parts stays: those are controls inside an object.
- **What is marked**: the selected object, the one pointed at, the tray a drag is over, the one the dock or map
  points at. In the overview only the chosen one. None on the board or while a window is off the plane.
- **The mask**: for each marked object, its body alone, by the vertex shaders that draw it, into a two channel mask
  (four samples, averaged): all of the silhouette, and what of it is seen. Then one pass draws the band at its
  distance from the mask. One object at a time, so a thing standing on a marked window keeps its own.
- **Hidden parts** are drawn at 35 %. That is what Blender does (`overlay_outline.hh`, alpha_occlu 0.35): it does
  not leave them out, and a selected thing behind another would else be lost.
- **Fittings turn of their own** (`Look.swing`: an angle about a line, read each frame; `Word.fitted`; the weather's
  ring of hours, a gauge's hand). The card has one quaternion and point a thing (model.wgsl `swing`), put on the
  fittings' vertices by the vertex shaders (the draw, the desk's sun, the model's own sun, the outline's mask: all
  through `draw_fittings`, whose instance number says `FITTED`) and on fitted words. Picking turns the ray back
  instead (`Own.unswung`). Bounds take the whole circle each vertex goes (`swept`), so that a turn moves no bounds
  and makes no ground picture anew; so the axis and its point are not for what moves.
- Words, lamps, spots (a sun beside its land), soft bodies, drops, balls and glow are not part of the body.
- No band in a gap too narrow to hold it clear of both sides (under about 8 px): there it came out as dashes.
- **The hand**: off every body, rays 4, 8 and 12 px round the pointer are asked of each marked stander, the same
  rays that meet bodies. The desk's own shapes are now picked by their true form (`shape_met`, mirroring
  `thing.wgsl`'s `form`), not by a disc: the disc reached 14 px past a cube and the outline would have been
  inside it. A torus is not picked through its hole.
- Not done: trees and other copies are outlined but not picked (the ray meets the land's heights); the pointer's
  cube ignores the ripple of a shape change.
- Cost: about 0.3 ms of card time a frame for a shape and 0.4 ms for the weather's land, with one object marked;
  nothing exists or runs while nothing is marked, and nothing draws a frame for it.

## Apps sound (2026-12-29, `prototype/blood-sounds`, issue 85)

- **A part like any other** (`Versions.sounds`, `Part.Sounds`): the desk names no app. What is heard is the desk's
  to say (`ambient.blood`), how it sounds is the app's values, how samples are made is `synth.blood` (pure, tested
  on the samples).
- **Four kinds of sound** (`thing.kind.Made`), not one noise with many numbers: noise, patter, calls, burst. The
  plan's "noise shaped by a few numbers, and short calls" lacked drops and thunder's once.
- **A thread of its own** plays (`play_sounds`), told over a channel only when what is heard changes. While
  nothing sounds it sleeps in `recv` and no stream is open; while a stream is open it looks every 10 ms. It may
  not read the environment (Blood's `Env` is not shareable), so the main thread finds the server once and hands it in.
- **One stream an app**, named after it, marked `omaplane.app=N` (N = 2^32 + kind), which is how the console gives
  it a column: the desk's own process is on no slab. A column whose stream closed keeps what was set on it and
  gives it to the next. Muted at its column, the stream is closed.
- **Not paused with the weather's clock:** a held hour keeps sounding, so that one can listen to it. Reduced
  motion keeps the sounds; the flashes, and so the thunder, stand with the rest.
- **Thunder by the thing's age:** a stroke in each 12 s of moving (`weather.sounds.stroke`), the flash and the
  rumble read the same number.
- **Measured** (weather in rain, stepped in, hidden session, private server, 1920x1080): the playing thread 3 to 5
  ticks of 10 ms in 10 s (under 0.5 % of a core), none while nothing sounds; 607 and 608 frames in 10 s with sound,
  591 and 607 without; frame loop 38 to 60 ticks in both. 8 s and 30 s captures of the server's monitor had no gap.
- **Not heard by anyone yet:** levels, spectra and spectrograms were judged by numbers. Birds are plain sliding
  tones with a second harmonic; if they sound false, short CC0 recordings are the next step (none were fetched).


## The weak skies (2026-12-29, prototype/blood-real)

- **Bare crowns** need no new ability: the share that sheds the leaves (`Model.coat`'s offset) draws each leaf lump
  into its own middle and lets boughs and twigs out from one point, where until then they have no area. Spring's
  blossom is lumps of its own that grow by the blossom's share.
- **A ball may be lit from one side** (`thing.kind.Lamp.lit`, `from_left`; `Slot.unlit`): the terminator is that of a
  lit sphere, across the screen's right (`dpdx` of the square), so no turn of thing or view changes the side.
- **A closed sky** is five wide flat soft bodies; the heaps fade out as it closes. 37 heaps, 5 of the layer and 6 of
  fog are just the 48 a thing may have, so none is ever cut off (which would pop).
- **Playing** (RTX 3090, 1920x1080, two runs side by side): card 1.7 ms a frame at the median (flat-turns, p99 3.9)
  and 1.0 ms (flat-winter, p99 4.4); processor 0.4 ms median, p99 under 2 ms, single frames up to 10 ms.
- Not done: the ground is still painted on the desk's loop (about 250 ms once a land); no frost at the water's edge.

## Seen from low (2026-12-29, `prototype/blood-low`, issue 85)

- **The view has a height** (`geom.View.high`): the point at the window's middle is that far over the plane. About a
  point on the plane alone, a view from nearly level cannot frame what stands up: at 85° the ray through the middle
  drops 9 px in 100, so it would have to hit the ground farther behind a model than the eye is in front of it. On the
  desk `high` is 0 (`Camera.go` sets it), so nothing there changed.
- **Framing moves the camera in its own picture** (`View.moved`): across by the pan, down by pan and height. The
  model's distance from the eye stays, and the rounds converge at every lean (by the pan alone 12 rounds reached
  two thirds of the way at 85°).
- **Limits:** the desk 50° (`geom.LEAN_MOST`), inside `thing.kind.Closeup.most` (85, never over 88), towards the
  near side still 50: from there a low view shows the thing upside down.
- **The sky is a value** (`Closeup.sky`, the model's height units): framed as a dome half as wide as the model.
  Not the clouds and the sun where they are, or the view would breathe as they move.
- **The weather asks 68°:** clouds and sun stand over the hills, the land still reads as a land and the front hour
  can still be read. At 85° the hours on top of the ring are edge on.
- **Backdrop** (`G.backdrop`, `surface.wgsl`): far from the thing the canvas fades to the theme's canvas colour,
  which is also the clear colour, so there is no horizon and no canvas edge, whatever the material or the shadows
  do there. The fade ends before the far end of the depth range.
- **Rays** that meet no ground (the sky) come from `geom.ray`, so the sun is dragged up there; a pointer that lies
  on the ground stands upright past 50°.
- **The rim from low** (`weather.app.on_rim`): a ray to a block's top or face meets the ring's own level well
  inside it, on the land, so a block was not met from 68°. It is now met on the first level from the tallest
  block's down, on the half towards the viewer; dragged from low it goes by how far the pointer goes aside.

## Soft bodies marched through (2026-12-29, `prototype/blood-sky`)

- **A march, not a sum of ellipsoids** (`model.wgsl`, `fs_soft`): the bodies a ray meets merge into one field
  (a log-sum of exponents, so none joins with a step), broken by round billows (the nearest of eight jittered
  points) into cauliflower, lit by one look towards a sun taken a little high and by how high in the body it is.
  The ray ends where the model's height picture says there is ground, so fog has no line there.
- **All are values of `thing.kind.Soft`:** `base` (cut flat below), `billows`, `streaks` (rain), `clears` (thins
  when looked down into: a real layer seen at 68° is only 2.7 times as thick as from above, too little to be a sky
  from low and leave the land from above), `pin` (what the billows are fixed to).
- **`pin` is shared by all that merge:** billows counted from each body's middle, or moved by its `seed`, are
  smeared into rings where two join. So the seed moves only the smooth swell.
- **Card time** (RTX 3090, 1920x1080): what holds it down is asking less: straight to the next body, no noise deep
  inside or far outside, longer steps the deeper in or the thinner, and no second walk of the bodies for the light.
  Holding the light over several steps was tried and rejected: it shows as blotches. Playing, card ms a frame,
  median and p99, the card shared with another program: on the desk rain 1.9, 3.4, overcast 2.5, 4.1; stepped into
  rain 3.8, 5.0, overcast 3.4, 4.8 (over the 3 ms aimed at; the rain frame without the march was 3.5).
- **Not done:** fog and clouds do not know the copies (trees, houses): where one stands in them they are tested
  against one depth per ray. A render at half size would buy many more steps.
- **The lean is told to apps** (`State.lean`), for the weather's hour on the front of its block.


## Apps of another computer (2026-12-29, `prototype/blood-far`, issue 33)

- The plane knows nothing of it: far windows are the host's (`../host/src/far.blood`) with numbers of ours and
  client 0, and `Host.scene` gives their layers as sent. `plane.blood` did not change.
- The far end must not lean on `Command.Taken` to keep damage: it forgets `changed`, and the far host reads apps
  between a picture sent and its `Taken`. So damage is moved into the far end's own list after every serve
  (`far_collect`).
- A `Window` says a frame callback that is new (by its id), else an app out of sight would be answered by no one
  and one in sight would never be told it may draw.
- A far end's runtime folder: a command over ssh may get an empty `XDG_RUNTIME_DIR` (mini2). Else
  `/run/user/UID`, else a folder of its own, removed at the end (a `SIGKILL` leaves it). In `/run/user/UID` the
  stand-ins' `omaplane/` folder stays, as a desk's does.
- Writing a 15 MB picture to a pipe: moving the unsent rest up after each 64 KiB write is quadratic (`Outbox`).
- **Measured on one computer, not a network** (scratch sshd on 127.0.0.1, 2026-12-29, Ryzen + RTX 3090 desk in a
  hidden sway, foot at 1200x792): a key to the desk having taken the picture after it, 11.5 ms median (40 keys,
  p90 12 ms). A terminal scrolling: 7 pictures a second with `ssh -C`, 17 without. A far terminal is asked for
  twice the pixels, as a local one (`GRID_SCALE`): 15 MB a picture, four times what scale 1 would send, and zlib
  is what takes the time.

## Far apps as video (2026-12-29, `prototype/blood-video`)
- **OpenH264 from Blood** (`src/openh264.blood`): `dlopen`, `dlsym` and `@indirect` calls through the C++ objects'
  tables; structures written by their offsets (printed once from `/usr/include/wels` with `offsetof`). The library's
  name (`.so.8`) stands for that layout.
- **Screen content mode** codes a scroll in a few hundred bytes to 16 KB. Camera mode codes a little faster, but
  30 times the bytes and 6 ms more to decode. Deblocking, background detection, adaptive quantization, scene
  detection and the number of slices or threads make no difference to the coding time on mini2 (8 ms for a
  synthetic scroll at 1080x780).
- **Conversion** (`../engine/src/yuv.blood`): four pixels at a time with `std.simd.i32x4` takes a third to a half of the time of
  one at a time.
- **Transparency**: chromium and GTK windows have it at their shadow and corners. Video is used while it is what
  was last sent as it is, and the host keeps it under the decoded colours (`host.core.colours`).
- **A slow link**: "quick succession" counts from when the desk took the last picture too, or a picture that takes
  0.2 s on its way would never let one follow another in time.
- Not tried: a second picture on the way while the first is in flight. Coding and the trip then overlap, which is
  what would take chromium from 15 to some 30.

## Far apps, smoother (2026-12-30, `far-smooth`)
- **It was the pictures sent as they are.** An app that damages its whole window (chromium, for a counter) sent
  3.4 MB a key, 0.3 s on the way. `ssh -C` made it worse: zlib on the old computer is slower than the link. Now the far
  end keeps each surface as it last was, sends only the box that differs, and makes it small itself (`far_pack.blood`:
  a page of text to about an eighth).
- **Two on the way did nothing alone:** the app draws only when told (`Taken`), and the desk said so only after it
  had shown a picture. The far end now tells it itself while there is room (`Guest.release`).
- Video at the first large difference, not after three large damages: the two whole pictures before it are gone.
  Only the coded box is inexact on the desk, and only it is sent again at rest.
- What costs most now: a wheel notch's exact picture at rest (450 KB, after the video one), and coding, 7 to 9 ms
  of 12 ms of building a picture on the old computer (convert 2).

## Screens and several windows (2026-12-29)

The layer to the outer compositor (`window.blood`, `outer_windows.blood`, `outer_screens.blood`) knows the screens
and a list of numbered windows; every event names its window. The desk still opens one. `tools/screens.sh` tries it
in a hidden sway with three screens.

Found, the same in sway and in Hyprland 0.57.2 (nested in the hidden sway, sandboxed without card or input
devices, through a relay that says `xdg_wm_base` 6 for sway's 5):

- `set_fullscreen(output)` before the first commit puts each of three windows on its own screen. The first size a
  window is told may be another one; the screen's size comes after the first buffer.
- With the button held and the pointer on the next screen, the motion stays with the window pressed, in its own
  coordinates, past its width. The release goes there too; then it is left and the other one entered.
- A window on a screen where nothing changes (commits without damage) gets frames at the screen's rate. One under
  another full screen window gets none. In Hyprland the one under also loses full screen and is told a new size.
- A screen unplugged goes from the list; plugged in it is back under its name, perhaps at another place.

## Recording the screen (2026-12-30, RTX 3090, 1920x1080, sway headless)

`tools/record.sh OUT minute`: a terminal printing 20 lines a second, a minute recorded with nvenc. 2642 pictures,
4.5 MB, 13 left out. Time of a picture (`--times`, "app frame"):

| | processor, median | processor, 95th | card, median | card, 95th |
|---|---|---|---|---|
| not recording (460 pictures) | 376 us | 945 us | 2.7 ms | 4.7 ms |
| recording (2472 pictures) | 610 us | 1278 us | 0.21 ms | 0.22 ms |

The card's time is lower while recording, most likely because the encoder keeps its clocks up; it does not include
the copy. The processor's extra quarter millisecond is at most the draw waiting for the copy of the picture before.

What goes through the pipe, measured with 600 pictures of 1080p60 (processor time of ffmpeg a picture): raw b g r a
straight into `h264_nvenc` 4.9 ms; converted to yuv420p by ffmpeg first 12.6 ms; given as yuv420p 2.3 ms, before
the cost of converting. So b g r a, no converting of ours; nvenc tags its colours bt470bg. With `libx264 veryfast`:
40 ms with ffmpeg's converting, 25 ms from yuv420p (a moving test picture; a desk is far easier).

- `-shortest` with a live sound source holds every fragment back until the end. So a shell tells ffmpeg to finish
  (SIGINT) when the pictures end, which also serves a desk that was killed.
- The encoders must not hold pictures back (`-delay 0`, `-tune zerolatency`), with forced keyframes as IDR, or a
  film of a still desk has no fragment for many seconds.

What ffmpeg does when the sound server goes wrong (tried with a private one, 2026-12-30):

- Stalled (`SIGSTOP`): ffmpeg soon takes no more pictures and does not end at SIGINT. Only a kill ends it, so
  every wait for it is bounded; the film loses the last seconds, which the muxer had not written.
- Ended: ffmpeg goes on with the pictures and the film is whole at the end, its sound short; meanwhile the file
  lags up to some 10 s.
- The shell that ends a film with sound must close its own copy of the pipe after SIGINT, else ffmpeg never ends.

## Recording from here (2026-12-30, RTX 3090, sway headless)

`record.here` films from a camera of its own (`src/record_here.blood`). Measured on `tools/measure.sh`'s scene (the
first view dragged, the cube and weather moving, so the film is drawn each time they move), 410 pictures of the
person's view a run, on a card that also had the desktop on it. Processor and card: a picture of the person's view,
median / 95th.

| drawing, screens, film | person's pictures/s | processor us | card us | film's pictures/s | card MiB |
|---|---|---|---|---|---|
| Everyday, 1, none | 60.7, 60.8 | 1232 / 1370 | 3383..3952 / 7480 | | 628 |
| Everyday, 1, 1080p | 60.0, 60.0 | 1282 / 1772 | 1958 / 2105 | 63.8 | 941 |
| Everyday, 1, 4K at 60 | 56.3, 57.2 | 1528..1893 / 8240 | 1807 / 1971 | 43 (the writer cannot) | 1349 |
| Everyday, 1, 4K at 30 | 60.0, 60.0 | 1464 / 2656..3703 | 1818 / 2023 | 32 | 1349 |
| Movie, 1, none | 60.8 | 1259 / 1432 | 4619 / 8152 | | 664 |
| Movie, 1, 1080p | 60.0 | 1382 / 1818 | 2928 / 3212 | 63.5 | 1012 |
| Movie, 1, 4K at 30 | 56.4, 57.5, 57.3 | 1422..2096 / 12000..13000 | 2940 / 3244 | 31 | 1418 |
| Everyday, 3, none | 57.3, 57.7 | 4873 / 5142 | 1733 / 2290 | | 1380 |
| Everyday, 3, 1080p | 53.1, 52.5 | 5047 / 5649 | 1529 / 1745 | 62 | 1694 |
| Everyday, 3, 4K at 30 | 52.7, 52.0 | 4956 / 9267 | 1744 / 2002 | 32 | 2102 |
| Everyday, 1, `record` | 61.1 | 1304 / 1619 | 2036 / 2177 | 63 | 628 |

So: a film of more than 4 million px has 30 pictures a second. The table was still short of 60 with Movie at 4K
and with three screens: the film's view, and every other screen's, built its mesh and words anew for each new app
picture, thing step or moved level. They now get the marks the view at hand gets (`others_mark`, views.blood).
The same runs after that, two each where a range is given:

| drawing, screens, film | person's pictures/s | processor us | card us | film's pictures/s |
|---|---|---|---|---|
| Everyday, 1, 1080p | 60.0, 60.1 | 1266..1312 / 1642..1926 | 1953 / 2101 | 62.5 |
| Everyday, 1, 4K at 30 | 60.0 | 1414 / 2255 | 1886 / 2071 | 32 |
| Movie, 1, 4K at 30 | 60.0, 60.0 | 1426..1490 / 1951..2364 | 2852 / 3163 | 32 |
| Everyday, 3, none | 61.6, 61.6 | 243..248 / 290..312 | 1645 / 1690 | |
| Everyday, 3, 1080p | 60.0, 60.2 | 244..1216 / 434..1602 | 1440..1830 | 62 |
| Everyday, 3, 4K at 30 | 60.1, 60.0 | 1318..1397 / 3068..3776 | 1810 / 2000 | 31 |
| Everyday, 1, `record` | 61.2 | 1343 / 1585 | 1950 / 2095 | 62 |

A 4K film's one hole is at its start: 250 to 300 ms while ffmpeg takes the first picture (about 8 pictures at 30).
After it none is missing, but for single turns of 17 ms late; "left out" counts turns that went by waiting.

A step that moves the plane (a fold, a glide, the float) must tell the other views itself: the view that takes the
last step leaves them nothing to step. A fold did not, and a second screen kept an empty tile.

The first size a window hears is the one it asked with (1920x1080), and the screen's comes after the first frame
callback, so a film waits until the window has had its size for 0.4 s.

The card's encoder refuses a 4K picture when its input is said to come at 1000 a second (no H.264 level holds
that), which also broke `record` on a 4K screen: large pictures are now said at 120.

## A window that gets no frames (2026-12-30, RTX 3090, three screens of 1920x1080)

A desk on three screens used 50 to 99 % of a core. Both causes need one of its windows to be without frames: behind
another full screen window, or on a workspace not shown. The pictures a second were right all the time. No picture was
held back (`PACE_WAIT`): 0 of some 180 a second, in sway and in Hyprland.

- The moment at which the meters are to hear that a window is not seen was waited for again after it had gone by, so
  the loop never slept: 2300 to 15000 turns a second. Any deadline the loop waits for must be cleared or moved by the
  turn that finds it past.
- `touched_plane` took marks that were there before an event for the event's doing. A hidden window is never drawn, so
  its marks stay; when it is the one that hears what is of no window (sound, apps), every such event had the other
  views build all their meshes and words: 3 ms a picture and not 0.1.

Weather, cube, vkcube and moving meters; processor in % of a core, turns of the loop a second, pictures a second of
each window seen (nested Hyprland 0.57.2 as above):

| | before | after |
|---|---|---|
| sway, 1 window | 5.5 %, 279, 61 | 5.3 %, 275, 61 |
| Hyprland, 1 | 5.2 %, 249, 60 | 5.0 %, 259, 61 |
| sway, 3 | 13.5 %, 424, 61 | 15.5 %, 586, 61 (its vkcube drew nearly twice as often) |
| Hyprland, 3 | 13.8 %, 560, 60 | 12.3 %, 393, 60 |
| sway, 3, one hidden | 86 %, 4069, 60 | 11.3 %, 450, 60 |
| Hyprland, 3, one hidden | 64 %, 2268, 60 | 11.0 %, 394, 60 |

With only the weather and meters a hidden window cost 99.7 % in sway, and 66 % in Hyprland, where the loop spends more
of its time waiting for the card.

A normal window opened on the workspace of a full screen desk takes its place in Hyprland with
`misc.on_focus_under_fullscreen = 1`: it is full screen itself, and the desk's window is told a tile's size and no
`fullscreen` state. It stays a tile when the other closes. A floating one leaves the desk full screen. The desk now reads
the state, so that `F` brings full screen back at the first press; it does not ask by itself.

## A change costs less in every view (2026-12-30, step 4.1, `tools/measure.sh`)

Kept from one picture to the next, each only while what it is made from is equal:

- **The console's part of the scene** and its studs (`still.blood`): first in every list, the lists cut back to where
  it ended. Made from its parts as laid out, the look, where it stands, the model (not the meters' levels), the
  hover, press and focus on its own parts, how far it has given way, the zoom's detail and the window's size; not
  kept while a part of it is moving. The ground under it follows the outermost window and is written each time.
- **The sun's outlines** of it (`Scene.send`): until it is built again or the way to the sun in the plane turns. A
  view that only slides measures nothing.
- **The packed materials** (`globals_kept`): until look, night or accent differ.

And marks: a window dragged, rising or gliding leaves the other views' trays (they compare what they show of places;
the dock now also compares which window has its key pressed, which only those marks had covered). What an app takes
(a key, the wheel, a drag inside it, a press on the window that has the keys) marks no other view.

`desk --check-kept` builds the kept things anew beside the kept ones and names what differs. It was silent over
dragging, typing, camera, day and night, accent, look, Movie, the console moved, sizes, screens and undo,
and it names the ground when that is not written again.

Before (main) and after, two runs each. The camera rows are the old ones; "dragged" is the window right of the
console, to and fro, and "typing" some 15 keys a second into a terminal, both with the console and three terminals.

| What | views | before | after |
|---|---|---|---|
| camera, processor us a picture, Everyday | 1 | 1207, 1238 | 621, 625 |
| camera, processor us a picture, Movie | 1 | 1250, 1226 | 642, 639 |
| dragged, processor us a picture in each view | 1 | 4317, 4346 | 791, 737 |
| dragged, processor us a picture in each view | 3 | 4830 to 4940 | 546 to 659 |
| dragged, pictures a second in each view | 3 | 58 | 60 |
| dragged, % of a core | 3 | 88, 89 | 21, 21 |
| typing, % of a core | 1 | 1, 1 | 1, 1 |
| typing, % of a core | 3 | 19, 19 | 3, 3 |

The camera is just over the 0.6 ms aimed at: a view that moves still paints all its ink and tiles again. With three
views a key makes one picture in each, of 0.1 ms in the views the app is not typed in. (A typing picture of the view
with the keys says some 3 to 7 ms: it is wall-clock time, with the wait for the screen in it.)

A thing that moves (the weather, the cube) had every view draw 60 pictures a second, also one that shows neither it
nor its light. Now only those that do (`things_mark`, `things_shown`; `views.sh` counts them). Seen on three real
screens, two of them over USB, where each picture also costs the USB driver.

And what moves by itself is drawn 20 times a second, not 60, or as often as its app says (`Look.pace`, 1 to 60;
owner, 2026-12-30): 60 while a thing is
in hand or entered, while its view moves, for 3 s after, and in a recording or a film. Apps keep their own rate: they
send a picture only when something in them changed, and none while no view shows them.

## A view draws only when what it shows changed (2026-12-30, step 4.2)

Before, a change told the other views what to build anew (`others_mark`), and a drag or an app's picture drew all of
them. Now each view takes what it is about to show of the shared things as plain values (`Showing`,
`showing.blood`), compares it with what it took last, and builds from that list only. An object counts when its
outline meets what the view sees, grown by its shadow, a lamp's reach and in Movie the bounced light. The map, dock
and overview compare the whole plane's places and words. Only the text atlas and the icons are still told (a number).
`desk --check-views` holds every resting view against a build of all of it.

Three screens of 1920x1080, cameras far apart, RTX 3090 with the desktop on it, Everyday; pictures a second in
each view, the card's time a second over all three:

| what | before | ms of the card a second | after | ms of the card a second |
|---|---|---|---|---|
| a window dragged | 61, 61, 61 | 183 to 207 | 58, 0, 0 | 144 to 183 |
| an app draws | 20, 20, 20 | 69 to 78 | 20, 0, 0 | 40 to 47 |
| the cube turns | 20, 0, 0 | 72 | 20, 0, 0 | 67 |
| the weather moves | 20, 0, 0 | 110 | 21, 0, 0 | 112 |
| at rest | 0, 0, 0 | 0 | 0, 0, 0 | 0 |

The cube and the weather already cost the others nothing (4.1). A picture of the view that does draw costs what it
did: 2 to 6 ms of the card, whose clock is low at this load, so it swings.

Three things that only showed here: a window's sync took its bar's keys off and put them back, which looked like a
change of it (`Plane.shape`); a frame an app waits for where nothing was drawn was answered only because every view
drew (a resting view's windows are now answered 16 ms later, `FRAME_OWED`); and a held window's tip eased after the
pointer stopped only because the views kept waking each other, so on one screen it stopped halfway
(`Plane.following`).

## Windows that come back where they were (2026-12-30, step 3.4b)

A desk that takes over a host makes each window's slab from the note the last desk left with it (`src/noted.blood`;
the words are in `../host/NOTES.md`). Those are made first, with their numbers, so that a newcomer is placed after
them. One that filled a view is there at once, arrived; heights are there at once; a view with no screen's name is at
once where a first window would have flown it. None of it is an undo step. The keys are with the window that had
them. Tried: `tools/apart.sh`, part `places`.

## Glass: a trial on the AI models tab (2026-12-30, RTX 3090, sway headless)
See-through glass after macOS's Liquid Glass, to see whether it looks right and what it costs before phase 5 gives
looks a material of it. The setting `models.glass`, off as shipped; with it off the pictures are those of before,
byte for byte, and nothing of it is made on the card.

How: the front layer keeps the plane without the HUD as a picture already (`base`). Under a pane it is halved twice
and blurred across and down at a quarter of the size, again only when `base` was drawn anew or the pane reaches past
what was made (64 px round it). The pane is triangles from the tab's outline, rows of them inward from the edge, each
corner with its depth and the way out (`../kit/src/glass.blood`); the tab's face gets no solid, what stands on it and is let
into it is drawn as before. The material's numbers are the constants of `../engine/shaders/glass.wgsl` (blur, tint and
its share by day and night, saturation, the edge's bend and how clear it is, the line, the glow, the light) and of
`../kit/src/glass.blood` (the rim's width, how far the muted and accent words go towards the ink).

- Words, worst case over white, black, a colourful picture and the bare plane (nominal word colour against the median
  of its box): by day 5.4:1 or more, at night 4.7:1 or more. The muted words need 65 % of the way to the ink for it.
- Cost at 1920x1080, one view, two runs in turn (card at 1000 to 1900 MHz): card and processor time a picture with
  glass are within the spread of the runs without, both while a terminal scrolls behind the open tab and while the
  camera moves. At rest nothing is drawn.
- The rim is as wide as the outline's tightest corner (15 px); wider, its inner rows cross there and leave a seam.
- Keys and cards throw no shadow on the glass (the face that took it is gone).
- With no room for `base` or the soft pictures on a full card, the tab has no face at all.

## The dock is drawn from its bar's file (2026-12-30, plan 5.9 step 1)

`[dock]` of a look is gone: the dock's numbers, clicks and settings come from `looks/bars/`. Choices that the design
left open or that differ from it:

- A theme may name fewer actions than the design lists: no `app.start` (it takes a command line; "an installed app
  only" needs the launcher where files are read) and no `setting.set` (the file does not know the id it is used
  under). Both can be opened later without breaking a file.
- A wrong or refused `click`, `middle` or `right` makes the file broken, as any wrong value does: the last good one
  stays, or the bar without the person's file.
- The dock's `show place stays order` and its `[set.*]` are the person's lines (`Habit.bars`); `Habit.hud` holds
  what they come to for the dock, so the HUD's code reads them as before. The bars' rows are at the end of the
  settings' table and are made again when the look changes.
- The file's `glass` is not read yet: the dock's glass is still the look's `[see-through] dock`.
- `[set.dots]` off leaves the key's own marks (`dot = 0`), which lie under the picture on a plateless dock.

## Editing in the viewer (2027-01-01)

- Blood 0.0.30: a struct field's default cannot be a tuple (`(f32, f32) = (0.0, 0.0)`); `check` refuses it as
  `field_default` at every place the struct is made, not only at the field. An array (`[f32; 2]`) is fine.
- A key's code may be any number, 1 too (`wtype`'s own keymap): it cannot share a field with a marker value.
- The picture is a layer over the window's parts, so the crop's frame is drawn into the preview's pixels.

## Apps' rights: the internet and sound (2027-01-01)

- Blood 0.0.30: `test` is a keyword; `derive(std.Json)` refuses `omit_empty` on a bool; a closure that captures cannot
  be kept in a `let`, in tests too; a `for` element of an array of `str` is borrowed, so pass `x.clone()` on.
- The runner has two limits for one event, `IN_MOST` (src/main.blood) and `IN_CAP` (c/shim.c): keep them equal.
- `omaplane see` does not list words parts: a check reads them from `--stats`' `bundles:` lines.
- A null output for checks: a PipeWire, WirePlumber and pipewire-pulse of one's own under `bwrap` with
  `--tmpfs /dev/snd` (`tools/radio-app.sh`).
