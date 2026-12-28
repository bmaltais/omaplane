# Settings prototype: the panel (stage 1), and settings on the things themselves (stage 2)

Question: does a 3D interface need a settings app, or can settings live on the things? The owner judges by hand.
Throwaway code. Brief: `BRIEF-SETTINGS.md`.

## Try stage 2
`./start.sh`, then `P` to put the panel away.
- **Right click a thing** (a key, a dial, a meter, a switch, the dials' tray...), or focus it and press `E`: a
  large copy rises with handles (drag them, or focus and use the arrows), a strip for the state whose height is
  set, and "more numbers". `Esc` or a press outside puts it away.
- **Right click the bare surface** (or "Everything"): looks, saving a look, accent, day or night, depth, movement.
- **Drag the sun** on its dome: round for direction, towards the middle for height.
- `/`: a result leads to the thing; a part with many answers is one line.

## Run
    ./start.sh                                    # opens the settings view
    tools/headless.sh tools/check.sh              # 124 checks, about 90 s
    tools/evidence.sh [settings]                  # remakes evidence/ (settings-*.png only, with the word)
    target/release/values-proto --measure [--at]  # contrast

Keys, also on the page: `/` search, `O` way of opening, `Tab` and `Up Down` move, `Left Right` adjust
(`Shift` x5), `Enter` choose, `Esc` one level, `Del` put back, `PgUp PgDn` next group, `Ctrl+Z`,
`Ctrl+Shift+Z`, hold `C` compare, `Ctrl+0` home, `N` night, `A` accent, `B` settings/board/desk.
Own presets are files in `presets/` (git-ignored), `--presets DIR` for another folder.

## For whoever adds to it
- Every setting is one row of `ALL` in `src/settings.rs`; groups and what their faces carry are `GROUPS`.
- Every change goes through `App::edit` (a drag is `begin`/`end`): undo, changed marks and presets hang on it.

## Choices to overturn
- `Up Down` move and `Left Right` adjust; the wheel only scrolls, it never changes a value.
- An open group shows what its face does not carry, so Colour and Movement do not open. A tray over a tray
  hides that face, so it lists everything.
- "Other parts, live" under the desk: the roles the desk lacks.
- `Ctrl+0` leaves accent, day/night and reduced motion alone, and those three have no changed marks.
- Choosing a preset drops unsaved changes (undo brings them back). Copy takes them along. Delete keeps the
  page's look, as changes to the built-in.
- Glass and velvet on/off are preset numbers (`[use]` in the set files). `S` and `mine.toml` are gone.

Stage 2:
- A change on a thing changes every thing of its role; there is no "just this one".
- What has no thing (movement, looks, accent, depth, materials on/off) is on the bare surface's card. Glass
  numbers are on a meter's card, velvet's on the tray's.
- The copy leans like the desk (far edge raised). A card has a fixed place right of the desk, not strictly
  beside its thing, so that it does not cover the desk.
- A click outside a card puts it away and also does what it does.
- Search: results that act on everything first; over five part results, one line per part.

- Fixed after stage 1: the leaning desk shaded its own recesses, so its tray and gauges were far too dark (since the
  leaning desk was first drawn). The pictures in `evidence/` made before that still show it.

## Weak
- With the panel away the desk and parts move at once; the panel does not slide out.
- A group in unfold opens and closes a row at a time, not as one sliding piece.
- The sun in the panel is small (radius 30) and is beside the sliders in the flat list only.
- Small things (switch thumb, slider knob) make a small copy with much empty plate. Corner handles are missing
  where a role has no corner number (dial, switch).
- A card of the bare surface or with all numbers covers a good part of the other parts.
- A card's shade darkens what is under it; captions on cards use the shade colour.
- Everyday words still find a lot ("round" 58 settings), now grouped by part.
- Contrast: 4.5 or more at depth 0 and 200 and light height 20 and 70, day and night. Light direction is not in
  the rule: accent text goes down to 3.6 at 0 degrees (day) and 3.7 at 180 (night).
- The page is laid out for 1920x1080.

## Not verified
The window on Hyprland, a real mouse (right click and handle drags are checked with a virtual pointer only, the
corner, gap and height handles not dragged at all) and keyboard, the feel of the movements (only still pictures
were looked at), display scale other than 1, GPU time of a raised card, contrast with hand-tuned numbers.
