# Notes: the desk in Blood (2026-12-28, Blood 0.0.25, Vulkan 1.3, sway 1.12, RTX 3090)

## Where it stands

- Steps 1 (text), 2 (looks) and 3 (movement, keyboard, lean and zoom) of `PLAN.md` are done.
- `tools/check.sh`: everything by one command, about 35 s: tests, check, lint, `compare.sh` and `alive.sh`.
- `tools/compare.sh` (26 cases against the Rust at 1920x1080: looks, accents, materials, pointed, pressed, focused,
  leaning 32° and -20°, zoom 50, 150 and 300 %): without lettering at most 1 of 255 apart (2 at 300 %). With
  lettering the lean and zoom pictures are 1 to 2 apart (all outlines); at rest up to 32 pixels are more than 2
  apart, in the dot of "i" and the title line. The line of keys is left out: the programs name different keys.
- `tools/alive.sh` (injected keys and pointer, five hidden sways side by side): every key, hits and drags at rest,
  leaning, zoomed and panned, window pictures equal to the offscreen ones, no frame and no CPU tick once settled,
  memory steady, another size, close.
- Movement cannot be compared as pictures (the Rust cannot be stopped at a time): the curve, the times and an
  interrupted movement are tested against the Rust's numbers (`src/anim_tests.blood`).

## Where it feels different from the Rust

- Keys as the Rust's desk view: Space leans, Enter presses. Held Space or Enter do not repeat (the Rust's do).
- Tab goes through the 7 keys and 4 dials; the Rust also stops on the lining and the meters, with no ring.
  Pressing those does not move the focus here.
- Shift with an arrow turns a dial 5 steps (the Rust's desk view: 1).
- Zoom and pan come from `../lean` (`../values` has only the lean key): O and L, I and K, dragging bare canvas.
  New here: Ctrl and the wheel, Ctrl and the arrows; a drag keeps the taken point under the pointer.
- Ctrl+0 picks Moulded as the Rust's and also brings the view straight. Esc looks straight down and keeps the pan.
- As in the Rust: text goes to outlines at once when the view leaves rest and fades back over 180 ms. The two
  renderings at 100 % differ by up to 131 of 255 on glyph edges (about 4500 pixels by more than 8): the atlas is
  hinted, the outlines are not. Leaving rest it is covered by the movement; not judged by a person.

## Turning (Blood only; the Rust has none)

The view has a turn beside tilt, zoom and pan (`View.turn`, degrees clockwise): the plane turns about the point
at the window's middle, then leans away from the viewer. No shader and no uniform layout changed: the sun, the
fill light and the way to the eye are turned against the plane on the processor (`desk.geom.into_plane`), so
they stay put for the viewer and shadows fall to the lower right at every turn.

- Right drag, or `Ctrl` and left drag: 0.4° a px across, 0.25° a px up. The near side follows the hand (drag
  right: against the clock; drag up: leans further), as MapLibre does. Under 4 px it is a click and does nothing.
- Let go within 4° of a quarter turn, it settles there; within 2° of straight down it looks straight down
  (added: `I` and `K` step by 5°, so a dragged lean could otherwise never be nought again).
- `E` `R`: 15° (`Shift` 5°); held, six such steps a second, never more than two ahead (reduced motion: the same, in jumps). `Ctrl+0` undoes the turn
  the short way; `Esc` and `Space` keep it.
- Not at turn 0, all text is outlines. Turn 0 is pixel for pixel as before, but for the line of keys.
- The title and keys are part of the plane and turn away with it. A line fixed to the window is a later
  decision.
- Not judged by a person: the drag's direction and speed, held keys, text at 45° (Slug's coverage width grows
  by up to 1.4 there, so edges are a little softer). No touchpad, and not on Hyprland.

**A bug in the Rust reference, followed here and to be fixed there.** The merge of `recessed-desk` and
`recessed` gave element kind 6 to both the desk's own solid and the lettering (`desk.rs`, `page.rs`,
`common.wgsl`). The shader takes the desk's solid for a word: it casts no contact shading on the canvas and its
tile reach is 8 px. Tried with lettering renumbered to 7: Moulded by day changes 19 000 pixels (largest 28),
night 5 300 (61), Low 4 500 (19), along the desk's lower edge and sides. When the Rust changes, change
`LETTERING` or `DESK_SOLID` in `src/scene.blood` to match (the shaders come from `../values`).

## What is carried over, rewritten, left out

- Untouched: the four WGSL files and the four set files, read from `../values` at run time.
- Rewritten in Blood: everything else (about 3 800 lines with tests). No C of ours in the program.
- A look is resolved once, at start, into one struct (`src/look.blood`): only the numbers the desk is drawn
  from. The numbers of parts the desk lacks (switch, slider, menu...) and of movement are read and not kept.
- Picking a look sets its own materials again, as in the Rust; after G or V the title says `(changed)`.
  `--no-glass` and `--velvet` are not changes, as there.
- Left out: settings and board views, the tuner, the keys for your own presets (5), undo and X (put back).
- Only the parts that move are tweened (`src/anim.blood`); the solid layer is rebuilt each frame of a movement,
  a lean rebuilds tiles and globals, a zoom past 100 % also the meshes (finer curves).
- Design, not translation (these would help the Rust too): two layers, so a drag rebuilds and sends only
  about 75 quads plus text (and, when a value's box changes, the tiles), while the Rust rebuilds the whole page
  each frame; tiles filled by count-then-fill, no list per tile; kept buffers.

## Speed: Rust against Blood (first try; not measured since, git history has the long account)

`tools/speed.sh`, 2026-12-28 12:47, **provisional** (other work on the machine). Moulded by day, 1920x1080, 4x MSAA,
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

`src/window.blood` calls libwayland-client, libxkbcommon and libc directly (with key repeat, the wheel and a time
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

- A person has not used the window: not the feel, the key repeat on their keyboard, a real wheel or touchpad.
  Nothing ran on Hyprland; full screen off and on was only seen in sway.
- The speed figures: provisional, from before movement and lean (no speed work was done).
- Scale other than 1, a lost or outdated surface; text on a real screen or with other fonts or FreeType.

## The graphics card: Vulkan straight from Blood (2026-12-28)

`src/gpu.blood` (what it does) and `src/vk.blood` (functions and structures) replace `c/gpu_wgpu.c`, `c/gpu.h`
and wgpu-native. No C of ours is left in the program (`tools/pointer.c` and `c/gen` are the checks' pointer).

**Needs of the driver:** Vulkan 1.3 with `dynamicRendering`, `synchronization2` and `robustBufferAccess`, 8
storage buffers a shader stage, and for a window `VK_KHR_wayland_surface` and `VK_KHR_swapchain`. No other
extension, so Intel (ANV), AMD (RADV) and NVIDIA drivers of the last years should do; only an RTX 3090 with
620.85.02 has run it.

**How:** one buffer, always mapped, a region for each use; one frame on its way at a time (a write waits for the
last submit); atlas rectangles go through a staging region into the next submit; barriers are the coarse kind.
The shaders are `../values`' WGSL, made SPIR-V by naga 30.0.2 (the Rust's) at build time and put into the
program (`tools/shaders.sh` writes `src/spv.blood`, so run it, or `tools/build.sh`, before `blood check`).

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

**Importing an app's picture (dmabuf with a modifier)** would still need:

- device extensions `VK_KHR_external_memory_fd`, `VK_EXT_external_memory_dma_buf`,
  `VK_EXT_image_drm_format_modifier`, `VK_EXT_queue_family_foreign`, and `VK_KHR_external_semaphore_fd` for
  explicit sync (all listed by this driver);
- asking which modifiers the card takes for each format (`vkGetPhysicalDeviceFormatProperties2`,
  `vkGetPhysicalDeviceImageFormatProperties2`), to tell the apps (`linux-dmabuf`);
- an image made from the app's planes (`VkImageDrmFormatModifierExplicitCreateInfoEXT`), its memory imported
  from the file descriptor (`vkGetMemoryFdPropertiesKHR`, `VkImportMemoryFdInfoKHR`, dedicated), and a
  barrier that takes it over from the foreign queue;
- waiting for the app to have finished drawing (a sync file from the dmabuf, or `linux-drm-syncobj`) and
  telling it when we are done;
- DRM fourcc to `VkFormat`, and in the shader a binding and a quad kind that show such a picture, with a
  descriptor for each window (today the set is written once).

**Not verified:** Intel and AMD; a real outdated or lost surface (the code for it ran only when forced, a new
surface before every picture); suspend; a window hidden for long; Hyprland, and no person has seen the window;
the staging region filling up (`Card.flush` never ran); scale other than 1.

## Settings without their display (2026-12-28, `prototype/blood-settings`, against the Rust at ff3a81a)

The first half of step 5 of `PLAN.md`: the table, the look files, `edit` and undo, presets, search. The panel,
the cards on things and the menus only show and call `desk.editor.Editor`; a setting is its place in the table.
`tools/settings.sh` builds the Rust's own `settings.rs` and `look.rs` into a small program and holds Blood against
it: 162 settings and 28 groups (words, ranges, defaults of the four looks), 27 searches, preset files byte for
byte and loaded both ways, pictures after changes.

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


## Apps on slabs (2026-12-28, `prototype/blood-apps`)

- The desk takes `../host` as a package (a workspace, `../workspace.blood`). Without `--app` nothing is opened.
- **View and plane are apart**: `plane.blood` holds apps and slabs, `hands.blood` what one view's pointer and keys
  do to them. Pointer places come only from the camera's own unproject, so lean, zoom and turn need no code.
- **Pictures** go through a staging buffer into one image a surface, the changed rectangle only, with up to five
  mip levels. A dmabuf later replaces `Shows.picture` and nothing else. A quad is read texel for texel only when
  its corners land on whole pixels at one texel each; else filtered from the levels.
- Slab places are whole units, so the app stays sharp after a move. At most 8 slabs and 4096 px an app side.
- **Left:** move and resize from the keyboard; the second app's slab may start off the screen (pan to it);
  clipboard and IME (the host has none); popups are not depth tested (they lie over everything); a window bigger
  than the screen is not limited by a configure; `Ctrl` with a click never reaches an app (it is the view's);
  killing the desk (not closing it) leaves the socket file, which the next start takes over.
- **Cost of an app frame** on this machine, typing in a terminal: processor about 0.2 ms, card under 1 ms;
  a whole new 700x480 picture about 2 ms and 4 ms.

## Shadows on apps (2026-12-28, `prototype/blood-shade`)

- **The app's surface is a material:** its colour is the picture, and one number (`AppSurface.glow`) says how
  much of it is its own light; "Shadows on apps" (`app.shadows`, only in Blood) is that from the other side.
  Roughness, a sheen or a glass cover would join that struct (pushed to the shader, so no caller changes).
- **The same shadow as the slab's top** because it is the same code: `fs_app_lit` calls common.wgsl's `occlude`
  at the slab top's height (cast and contact shadow), and dims the colour in linear light by what that leaves
  of a level face's light. No glint, no dither, no change where nothing is in the way. Shared WGSL untouched.
- **Cost:** `Scene.casts` says where the desk can throw a shadow (footprint swept away from the sun); only that
  part of a picture uses the shadow shader, the rest is the quad and shader of before. Anything new that stands
  higher than a slab must be added there. Card time, 300 app frames, fast-clock 10th percentile, middle of 6
  runs, before and after: 700x480 beside the desk 125 and 129 µs; a full screen away from it 124 and 127 µs;
  a full screen beside it 144 and 143 µs. All within the noise (the card was shared; medians swung to 850 µs).
- **Readability:** full shadow leaves about 76 % of a screen's light at 50 % (73 % Recessed), 52 % (46 %) at
  100 %. Black on a mid grey at 4.5 falls to 3.5 to 3.7 at 50 %; 5.8 and more stays at 4.5 or more. Any
  darkening takes a pair that is just 4.5 below it, so 50 % stands as asked.
- **Left:** an app's own menu casts no shadow (the host drops a popup's geometry, so a GTK menu would cast from
  its invisible margin, over the shadow it draws itself). Slabs cast none on each other: they are one height.
  The value is not kept between runs (no habit is). A person has not judged it on their screen.

