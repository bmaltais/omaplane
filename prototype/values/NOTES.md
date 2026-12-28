# Materials prototype (issue 20), on the values prototype (issue 12)

Question: can one interface mix materials? Does a glass cover read as glass and a velvet lining as velvet, from
straight above, without hurting reading? The owner judges by eye. Throwaway code. Briefs: `BRIEF-MATERIALS.md`,
`BRIEF.md` (the values question).

## Run
    ./start.sh                        # builds, opens the board full screen
    ./start.sh --view desk --velvet
Keys (also on the page): `G` glass, `V` velvet, `1 2 3 4` set, `B` board/desk, `N` night, `A` accent, `T` tuner,
`S` save, `X` reset, `M` reduced motion, `Space` lean, `Esc` straight down, `F` full screen, `Q` close.

    tools/evidence.sh                             # remakes evidence/
    target/release/values-proto --measure         # contrast
    target/release/values-proto --shimmer         # velvet against plastic in a camera move
    target/release/values-proto --gpu             # desk with materials off and on, offscreen
    tools/headless.sh tools/check.sh              # 62 checks, about 50 s
    tools/headless.sh target/release/values-proto --bench

Look at `evidence/glass-3x.png`, `desk-materials.png` (1x), `velvet-3x.png`, `glass-lean-3x.png`,
`glass-lights-3x.png`.

## What it shows
- **Glass** (on by default): meters and readouts sit in a shallow recess under a cover with a flat clear middle
  and a curved rim. In the rim: the scene's light as a streak, a fainter second mirroring from the underside, a
  bright edge with a dark line inside, light gathered on the far side, a faint tint. The content is pushed out
  by up to 3 px at the rim. All but the flat tint stays in the rim, so no highlight reaches the figures at any
  light direction or height. It is painted on the gauge's own face: the rim's bend moves the point at which
  the ink and the recess are sampled, so there is no copy of the picture.
- **Velvet** (off by default): a tray round the desk's dials, floor rounded up into the walls. No highlight, a
  soft glow on the turned surfaces, a nap of about 2 px fixed to the surface.
- A desk meter is now a gauge 58 px wide with a scale (it was a 12 px groove); the board's meter a 26 px window.
- The tuner takes glass (dome, rim, tint, highlight, the recess) from a click on a gauge, and velvet (glow, nap,
  the tray) from a click on the tray's floor. The other numbers are by hand, in `[glass]`, `[velvet]`,
  `[gauge]`, `[tray]` of the set files.
- Fixed: the dial's ring on its value, fields and scrollbars against their neighbours, two tuner labels against
  their sliders, the test line on the desk.

## Figures (2026-12-28, RTX 3090 shared with other work, 1920x1080)
GPU ms per frame, desk, median of 400 frames, the three cases taking turns (p95 within 0.06 of it):

| | everything off | glass | glass and velvet |
|---|---|---|---|
| moulded | 0.60 | 0.61 | 0.60 |
| keycaps | 0.62 | 0.63 | 0.64 |
| low | 0.56 | 0.57 | 0.57 |

The window bench (`--bench`) gave 0.7 to 1.8 ms and followed the card's clocks, not the materials.

Worst contrast over board and desk (with and without velvet), three sets, depth 0/200, light height 20/70,
light direction 0/90/180/270, eight accents:

| | day | night |
|---|---|---|
| under glass | 4.5 (keycaps, light height 70) | 11.7 |
| on velvet (drawn pixels of the lettering) | 4.9 | 5.1 |
| everything else | 4.5 or more, but for one below | 4.7 |

The one below: accent text 3.6 at light direction 0 (keycaps, day). It is the pressed dial's value on the board
lying in its dial's shadow, without any material; the old layout gave 2.8 to 3.1. That setting had not been
measured before.

Shimmer, largest change of a pixel (of 255) between neighbouring frames, bare tray floor, keycaps:

| camera move | plastic | velvet |
|---|---|---|
| 0.05 degrees a frame, day and night | 1 | 1 |
| 0.9 degrees a frame (lean speed), day / night | 1 / 1 | 9 / 6 |

The second is the grain passing under fixed pixels; whether it is seen as crawling is for the eye.

## Was "a part names a material, the material holds its numbers" enough?
For what a surface is made of (plastic, velvet): yes. A section says `material = velvet` and the part is drawn so.
It was not enough for the rest:
- **Glass is not what a part is made of but what covers it.** It needs its own outline, its content marked as
  lying under it, and paint order. It wants a second slot (`cover`), apart from the body's material. Here
  `[gauge] material = glass` stands for that; a key that named glass would be drawn as plastic.
- **A material brings its own colour and lettering.** The theme's inks assume one family of surfaces; velvet
  needed a colour of its own, an ink chosen against it, and a focus ring that is not the text accent.
- **A material asks for a shape.** A flat velvet face is only a dull colour; it needs walls that turn slowly
  (`[tray] foot`). A cover needs a rim wide enough to hold a highlight, and figures kept inside it.
- **Contrast rules changed with it:** on a gauge floor at a well's depth the caption colour fell to 3.6, with
  glass off too, so the scale figures are in ink.

## Choices to overturn
- Glass is on at start, velvet off. The tray is sunk whether velvet is on or not, so `V` changes the material
  alone.
- Gauge faces have their own, shallow depth (`[gauge] floor`): at a well's depth their own walls darkened them.
- The highlight is held to the rim by a mask, where real glass could mirror the light across the middle when
  the camera leans far.
- Velvet is a deep navy (in the set files), not taken from the accent.

## What looks wrong or weak
- Glass is clearest on the board's readout and at night. **On the desk by day at 1x the difference is modest:**
  a white streak against a near-white panel.
- The board's meter is so narrow that it is nearly all rim: it reads as a glossy capsule, and its ticks lie
  under the rim. At 3x the desk's ticks smear a little at the left edge.
- The bend shows only on ticks; the figures are kept clear of it.
- Velvet reads by its dark colour and grain as much as by the glow, and it changes the desk's whole balance.
- Keycaps under glass at the highest light is at 4.5 with nothing to spare.
- From the values prototype, still: keycaps' dial reads as a doughnut; navy at night barely shows its fill; the
  page is laid out for 1920x1080.

## Look numbers still in the code
As before (theme surfaces and inks, sizes and layout, `FOLLOW`, lean angle and viewing distance). New, in the
shaders: the shape of the rim line, seat and echo (their depths in px), the grain's stretch and second grid,
how much the light's side weighs in the velvet's glow. Their strengths are in the set files.

## Not verified
- The window on Hyprland, a real mouse, display scale other than 1, and how any of it looks in motion: only
  headless sway, still pictures and frame differences.
- Contrast with hand-tuned glass, velvet or role numbers, and at other roundness, corner or gloss settings.
- A floating thing over a gauge (none lies over one on these pages).
- A `mine.toml` saved by the values prototype lacks the new numbers: it is left out, with a message.
