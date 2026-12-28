# Notes: the desk in Blood (2026-12-28, Blood 0.0.25, wgpu-native 29.0.1.1, sway 1.12, RTX 3090)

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

**A bug in the Rust reference, followed here and to be fixed there.** The merge of `recessed-desk` and
`recessed` gave element kind 6 to both the desk's own solid and the lettering (`desk.rs`, `page.rs`,
`common.wgsl`). The shader takes the desk's solid for a word: it casts no contact shading on the canvas and its
tile reach is 8 px. Tried with lettering renumbered to 7: Moulded by day changes 19 000 pixels (largest 28),
night 5 300 (61), Low 4 500 (19), along the desk's lower edge and sides. When the Rust changes, change
`LETTERING` or `DESK_SOLID` in `src/scene.blood` to match (the shaders come from `../values`).

## What is carried over, rewritten, left out

- Untouched: the four WGSL files and the four set files, read from `../values` at run time.
- Rewritten in Blood: everything else (about 3 800 lines with tests). C: `c/gpu_wgpu.c` only (wgpu calls).
- A look is resolved once, at start, into one struct (`src/look.blood`): only the numbers the desk is drawn
  from. The numbers of parts the desk lacks (switch, slider, menu...) and of movement are read and not kept.
- Picking a look sets its own materials again, as in the Rust; after G or V the title says `(changed)`.
  `--no-glass` and `--velvet` are not changes, as there.
- Left out: settings and board views, the tuner, your own presets (key 5), undo, X (put back).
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
wgpu-native's C interface may not allow (read, not tried). Try that before anything large depends on Blood.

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

`c/gpu_wgpu.c` (behind `c/gpu.h`) is still C: it takes the WGSL as it is, with the Rust's compiler. It is being
rewritten in Blood straight on Vulkan on `prototype/blood-pure`, because wgpu-native 29 cannot take in other apps'
pictures (decided 2026-12-28 after research, not checked here).

## Blood: how it went

Good: C is called directly (`extern service`, `[T]` arrives as pointer and count), `@repr(C)` structs go
straight to the card, errors name the fix, and the first picture that compiled was already right.

Gaps and surprises met (none needed more than a small way round; nothing reported upstream):

- A closure that captures cannot be kept in a local, so small local helpers become free functions:
  `let k: u64 = 2` then `let twice = { (x: u64) -> u64 => x * k }` gives "unsupported closure".
- `assert` takes no message (`assert 1 == 2, "which key"` is a syntax error), and `dbg` is stripped in release
  builds, so `Look.v` cannot say which number a set file lacks. It traps.
- A package may not contain a symbolic link ("a load reads only a package's own regular files"), so the
  wgpu-native library is copied into `vendor/`.
- Literal suffixes are written `4u64`; `4_u64` is a syntax error.
- I saw no `include_str` in the guide: the shaders are read at run time. Shipping needs them beside the
  program or turned into source at build time.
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
