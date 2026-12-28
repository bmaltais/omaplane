# Text prototype (throwaway), 2026-12-27

Question (issue 19): where do text and controls come from, and does text stay sharp?

One page, a system monitor's process list, straight-on at rest (1 unit = 1 px), with a lean that goes to 30 degrees
and 50 % and back. parley and fontique shape the text in every mode; only the glyph step differs.

## Run it
    ./start.sh                live processes (names only, never command lines)
    ./start.sh --fake         synthetic list: accents, CJK, Arabic, Hebrew, emoji
    ./start.sh --night --mode 2 --size 12

Keys (also printed on start and shown on the page): `1 2 3` atlas / curves / mixed, `4 5 6 7` 11/12/13/15 px,
`N` night, `F` Adwaita/Liberation, `X` x-height snap, `P` freeze, `Space` lean and back, `I K` tilt, `O L` zoom,
`0` rest, `G` lean without zooming out, `/` filter, `Tab`, `Esc`. F1-F10 and Ctrl forms work while typing.

`tools/evidence.sh` remakes the offscreen pictures; `tools/headless.sh tools/check.sh` types and clicks in a
headless sway (build first with `cargo build --release --all-targets`). Anything that injects input refuses to
run outside `headless.sh`.

## Answer
- **Text stays sharp.** At rest, mode 1 is all but indistinguishable from Chromium at 11, 12 and 13 px, day and
  night (`evidence/rows-*`). Mode 2 is close but softer on thin horizontal strokes (hyphen, crossbars, tops of
  digits). Mode 1 is the sharpest at rest.
- **Leaned or zoomed, curves win** where text is still readable (tilt 30, or 175 %): `evidence/tilt-*`, `zoom-*`.
  At the 50 % lean, letters are about 6 px and neither is readable; curves alias more on CJK.
- **Mixed (3) gets both.** It goes to curves on the first moving frame and cross-fades back over 180 ms after the
  camera has arrived. A cross-fade on leaving was tried and dropped: the bitmaps, resampled off their grid,
  went soft for two frames. At rest the two differ by more than 10 % on about 2,000 pixels of the page.
- **Controls** need no toolkit for this page: field logic came from parley, the rest is small.

## What each library gave
- **parley 0.14** (with fontique, harfrust): font choice and fallback, shaping, bidi, tabular figures, glyph
  positions; `PlainEditor` gave caret, selection by keys and mouse, word moves, preedit and their rectangles.
  It does not give ellipsis, horizontal scroll of a field, blinking, clipboard or undo.
- **swash 0.2**: rasterising with vertical hinting, subpixel offsets, colour emoji. **skrifa**: outlines.
- **winit 0.30**: window, keys, dead keys (through xkb compose), IME events. **arboard**: clipboard.
- **Slug reference shaders** (MIT, notice in `src/slug.wgsl`): own WGSL port over storage buffers. It worked
  first time; `sluggrs` was not needed. **wgpu 30**.

## Written by hand (lines)
| piece | where | lines |
|---|---|---|
| text layout (cache, fonts, ellipsis) | `text.rs` | 156 |
| atlas (raster, packing, mips) | `atlas.rs` | 141 |
| curves (outlines to bands, Slug port) | `curves.rs`, `slug.wgsl` | 156 + 99 |
| field | `field.rs`, part of `page.rs`, `in_field` and `ime` in `input.rs` | 65 + ~50 + ~85 |
| virtual list and scrollbar | `list.rs`, rows in `page.rs` | 113 + ~25 |
| input (keys, pointer, wheel, IME, hit test on the lean) | `input.rs` | 275 |
| lighting, faces, ink shaders | `common.wgsl`, `surface.wgsl`, `ink.wgsl` | 234 |
| camera, app state, page, renderer | `camera.rs`, `app.rs`, `page.rs`, `render.rs` | 97, 122, 402, 220 |
| window and benchmark, data, main and reference | `window.rs`, `data.rs`, `main.rs`, `reference.rs` | 398, 110, 151, 28 |

## Choices that matter to the comparison
- **Coverage curve:** coverage^1.2 by day, ^1.0 by night, blended in sRGB values, the same for both glyph steps.
  Tuned until the ink over eight rows weighs what Chromium's does (`evidence/ink-weight.txt`).
- **Text is shaded with its face:** each glyph pixel runs the face's own light and shadow function, and coverage
  is computed once per pixel, so 4x MSAA does not soften it.
- **Bitmaps:** quarter-pixel x positions, baseline on a whole row, `textureLoad` at rest. Away from rest they
  are unhinted, at a stepped size, with mips.
- **Curves have one hint of their own:** outlines are stretched so that x-height is a whole pixel (key `X`,
  `evidence/curves-snap-4x.png`). It does nothing at 11 px (x is already 6.0 px) and most at 12 px (6.55).
- **Curves below 10 px per em take four samples** (one ray each way per pixel lost accents and thin strokes).
- **Scrolling moves whole pixels.** Emoji are bitmaps in all modes.
- **Look:** the lights, shadow and highlight code are `simple.wgsl`'s (`look/`), at 60 px per unit, with no grid.
  Light is divided by that on a flat unshadowed face, so faces show neumorphism-ui's token colours exactly (no
  tone map). The camera is orthographic at rest; perspective grows with the lean, so wells stay 1:1.

## Measurements
RTX 3090, headless sway 1920x1080 at 60 Hz, `--bench`, two warm runs agreeing within 0.7 ms. **The card was
shared and clocked down the whole time**, so these are upper bounds. GPU ms / CPU ms, median (p95):

| | atlas | curves | mixed |
|---|---|---|---|
| once-a-second update | 62.3 (71) / 0.65 (0.75) | 58.2 (59) / 0.57 (1.9) | 62.0 (63) / 0.63 (2.8) |
| scrolling | 3.74 (4.1) / 0.26 (0.52) | 3.59 (4.2) / 0.22 (0.34) | 3.74 (4.1) / 0.25 (0.41) |
| tilting | 3.97 (6.1) / 0.25 (0.30) | 4.11 (6.0) / 0.23 (0.26) | 4.02 (6.0) / 0.23 (0.30) |

- **The 60 ms update is real and is the card at idle:** between updates it sits in P8 (210 MHz core, 405 MHz
  memory, 35 W) and does not wake for one frame. A quarter of the pixels takes 25 ms, so it is mostly fill.
  Scrolling only reaches P3. A frame after an idle spell (a click, a blink) can therefore be several refreshes
  late on an otherwise idle card. Not tried: redrawing only the changed rectangle, or dropping MSAA for still
  frames.
- Live sampling of /proc on its own thread: 6.6 ms (p95 45, when `nvidia-smi` runs, every third time).
- Frames in 10 s at rest: 10-11 (one per update); field focused 29 in the first 10 s (caret), then about 10;
  frozen: none after the first two.
- Start to first frame: 250-350 ms.

## Checked in headless sway (`tools/check.sh`, all pass)
Plain typing; é and ñ by dead key; selection replaced; paste and copy; filter counts; Esc; arrows, Page, End;
row click, wheel, click and drag in the field; click on a row of the leaned face; the page byte-identical to its
first picture after a lean and back and after free tilt and zoom, in all three modes.

## What is wrong
- One face has one shadow height, the panel's shadow is strong, and there is no tone map; the look is not tuned.
- The ellipsis cuts from the right end of the line, which is the start of a right-to-left name.
- Hebrew falls back to a different font than Chromium picks.
- Fake bold is not done in curves mode; fake italic is. The x-height snap uses the UI font's ratio for
  fallback fonts too.
- The IME candidate area ignores the lean.
- Scale factor is ignored: on a scaled monitor the page is small, one unit still a device pixel.
- A full atlas is emptied and rebuilt; nothing is evicted one by one.
- Elements are not yet a description (role, state, label): the page is drawn by hand. The focus ring goes round
  the list, not the current row. No high contrast, no reduced motion.

## Not verified
- **Anything on the owner's real screen or under Hyprland.** All pictures are offscreen or headless sway.
- A real input method (fcitx5): preedit was rendered and fed in offscreen (`evidence/field-preedit-2x.png`),
  never received from a compositor.
- The reference is Chromium's headless shell with `--font-render-hinting=slight`, not GTK.
- Motion and the mode-3 switch as seen by eye; only still frames were examined.
- Contrast ratios of text on the shaded well floor and on the current row were not measured.
