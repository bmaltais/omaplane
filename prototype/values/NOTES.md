# Values prototype (issue 12)

Question: which numbers should the neumorphism material set give each role and state? The owner judges by eye
and tunes by hand. Throwaway code, copied from `../lean`. The brief is `BRIEF.md`.

## Run
    ./start.sh                        # builds, opens the board full screen
    ./start.sh --set 2 --night --view desk
Keys (also on the page): `1 2 3 4` set, `B` board/desk, `N` night, `A` accent, `T` tuner, `S` save, `X` reset,
`M` reduced motion, `Space` lean, `Esc` straight down, `F` full screen, `Q` close, `Tab`, arrows, `Enter`, wheel.

The sets are `sets/{moulded,keycaps,low}.toml`; `S` writes `sets/mine.toml` (set 4, not in git). The tuner is a
panel along the bottom: eight overall sliders (depth, roundness, gloss, shadow softness, corners, light
direction, light height, movement speed) over the numbers of the role last clicked on the board.

    tools/evidence.sh                             # remakes evidence/
    target/release/values-proto --measure         # contrast
    tools/headless.sh tools/check.sh              # 53 checks, about 50 s
    tools/headless.sh target/release/values-proto --bench

## Figures (2026-12-28, RTX 3090 shared with other work, 1920x1080)
GPU ms per frame, median (p95), tuner open:

| | moulded | keycaps | low |
|---|---|---|---|
| board | 0.71 (1.76) | 1.91 (3.09) | 0.69 (2.52) |
| desk | 0.99 (2.19) | 0.99 (2.19) | 0.84 (1.79) |

CPU ms per rebuilt frame: board 8 to 10, desk 1.3 to 1.9. Frames are drawn only while something moves.

Worst contrast, all sets, both themes, accent orange: label 7.5, caption 4.7, value 12.1, accent text 5.3,
ink on accent 5.0. Over depth 0/200 and light height 20/70: nothing under 4.5. Over the eight accents
(moulded): accent text 5.7 or more by day, 5.9 at night; ink on accent 4.8 or more. It is the text's own colour
against the ground drawn under it (antialiasing not counted); disabled text is left out.

## Choices to overturn
- Height is the rim of the top face; dome and dish move the middle. A segment's height is over the strip floor.
- At 100 % a dome or dish is at most 0.8 of the part's height, so Depth 0 is flat.
- Dials, radios, round keys and thumbs stay round whatever the corners are set to.
- By day, captions on sunk floors and under floating things are darker than the standard's caption colour
  (`SHADE_MUTE`), and accent lettering sunk deeper than 8 px too: the standard's colours fall to 2.9 there.
- At Depth under 50 % a press also keeps the pointed tint.
- The accent function aims text at 5.0:1, to keep 4.5 on shaded faces. Orange keeps the standard's values.
- Roughness and gloss strength are one pair per set, not per role.

## What looks wrong or weak
- Keycaps' dial (edge 9.6, dish 4.2 on a 44 px dial) reads as a doughnut.
- Keycaps and low: pressed primary differs from rest mostly by its lost shadow and a slightly darker fill.
- A moulded key passing height 0 during a press is for an instant only its lettering.
- Navy at night: the fill is 1.3:1 on its surface, so switch and slider fills barely show.
- The page is laid out for 1920x1080: a smaller window cuts off the right and the bottom.

## Look numbers still in the code
Theme surfaces and inks (neumorphism-ui tokens), text size 13, control sizes and layout: out of the tuner's
scope. `FOLLOW` 0.7 (how far the desk's light follows its lean, `render.rs`), lean angle and viewing distance
(`camera.rs`, `app.rs`), the shade mixes above, and the shader's edge ramps and the share of an edge and dome
that casts (`page.rs`): rendering constants rather than material values. Light, penumbra, contact and motion
numbers are in the set files; the tuner scales them, finer changes are by hand.

## Not verified
- The window on Hyprland, a real mouse, and how the movement feels: only headless sway and still pictures.
- Display scale other than 1.
- Contrast at other roundness, corner, gloss and light direction settings, or with hand-tuned role numbers.
- Extreme role numbers in combination (the geometry is clamped, not swept).
