# Leaning-surface prototype (throwaway), 2026-12-28

Question (issue 18): do controls on a leaning surface look right and stay usable, at what angle, and is a volume
dial or a slider better?

A rough mixing desk: a level panel with keys, and joined to its far edge a panel that leans (default 30 degrees)
with four strips, each with a meter, a dial and a slider for the same volume. Camera straight-on at rest, now in
perspective; the plane z = 0 is exactly one unit per pixel.

## Run it
    ./start.sh
    ./start.sh --night --neon white --angle 20 --light true

Keys are printed on start and shown on the page (`H` hides them): `1`-`6` angle 0/10/15/20/30/40, `T` light,
`M` neon strip, `N` night, `Q W E` left/middle/right, drag or arrows move, `C` 1/2/4/6 consoles, `V` dial/slider,
`D` dial drag style, `[ ]` eye distance, `P` freeze, `Space` lean the camera, `R` set trial, `F` read trial, `Esc`.
Trials are saved as one JSON line each in `~/.cache/omaplane-lean/trials.jsonl`.

`tools/evidence.sh` remakes `evidence/` offscreen and prints the contrast and size figures (build first).

## Checks
`tools/headless.sh tools/check.sh` (about 4 minutes; refuses anywhere else) builds with `--all-targets`, then
drives the window in its own headless sway with a virtual pointer and `wtype`, and reads the `state:` lines of
`--stats`. `--where "knob 0 50"` (and `mute`, `key`, `done`, `strip`, `dial`) says where a thing is seen.
282 checks: at 30 left, 30 right and 40 right, keys, slider drag (value within 2 of the knob's height, and the
knob seen under the pointer), dial drag both styles and over the bottom gap, wheel, canvas drag; a window of
another size; every key of the on-page help; Esc and restore; both trials to the end with their JSON lines
(scratch HOME, the real record checked untouched); no frames while frozen.

Found by it and fixed: a press in a slider's groove was taken at the groove's height and the drag at the
knob's, so the knob sat about 5 values off the pointer and jumped at the first move; a drag held through Esc
or Space went on into the restored values or the next round; a held Space ran through the rounds; a trial's
clock started, and an answer was taken, before the round was on the screen; in the set trial the two controls
started at different distances from their targets (now the same six each, and `distance` is in the record);
keys lit on hover in a trial that did not take them; `--tilt` and `--zoom` did nothing.

## Answer so far
Not answered: the owner has to try the window. From the size figures and still pictures:
- **10-20 degrees** costs almost nothing in size: a 13 px label and a 28 px control keep it within 2 px.
- **30** reads clearly as a sloped panel and is readable. **40** squeezes labels to 11.4 px, and in true light
  the grazing sun throws long streaks from dials and knobs across the panel.
- **Light:** `between` (the lights turn 70 % of the way with the panel) keeps the slope visible and the colours
  close to the tokens. `true` is grey-blue and flat by day at 40.
- **Neon strip:** good at night. By day the white one is hardly visible on a white face; the accent one tints
  the top pink. At night the accent one turns grey dial arcs and knob sides reddish, so a muted dial looks
  less plainly off. Whether true light plus the strip can stand in for `evened`: probably not by day (values
  9.4:1 against 12.8:1, and the strip adds little), but the two have not been compared by eye.

## How it is done
- A list of surfaces (origin, angle). Vertices and inks are in their surface's coordinates. A point is shaded by
  taking it to the world and into every surface's frame, so level keys and leaning knobs shade each other.
- An element's shadow is cast by the sun of the surface it stands on, wherever it falls, so a knob's shadow
  crosses the crease unbroken. (The wedge still takes the receiving face's sun.)
- `between`: the light rig turns by 0.7 of the surface's angle, for normals, shadows and highlights alike.
- The wedge under the panel is a convex body tested against the sun ray; its penumbra grows with the distance
  along the ray, held to 24 px. A sixth plane bevels its sharp edge at the hinge. Solids' shadows are swept
  footprints, so long ones stay whole.
- Text on the lean is drawn from curves; level text at rest from the atlas.
- The neon strip is a line light taken at its nearest point, with contact darkening instead of its own shadows.
  The tube casts no sun shadow (it fell across the labels). Its glow is a painted quad.

## Measurements
**GPU ms per frame**, 1920x1080 headless sway, meters moving, two runs, median (p95 in brackets, run 2).
RTX 3090, shared and clocked down (P3, 375-525 MHz core; P8 before the run), so upper bounds, and the clock
rises with load, so rows do not add up.

| consoles | angle 0 | angle 30 | 30, white neon |
|---|---|---|---|
| 1 | 1.01 / 1.01 (1.2) | 3.66 / 3.31 (3.9) | 4.83 / 4.65 (4.9) |
| 2 | 5.09 / 4.73 (5.3) | 5.33 / 5.32 (5.5) | 5.16 / 5.45 (5.8) |
| 4 | 5.30 / 5.35 (5.7) | 5.61 / 5.66 (5.8) | 5.68 / 5.39 (5.8) |
| 6 | 4.57 / 4.57 (5.0) | 5.49 / 5.66 (5.8) | 5.79 / 5.79 (6.0) |

CPU: 0.3 ms (1 console) to 1.2 ms (6).

**Contrast** (text core against the background in its box; median of four strips, worst in brackets):

| at 30 degrees | day label | day value | night label | night value |
|---|---|---|---|---|
| true | 10.2 (7.4) | 9.1 | 9.4 (5.4) | 8.5 |
| evened | 13.3 (9.5) | 12.6 | 12.1 (6.1) | 11.4 |
| between | 12.6 (9.0) | 11.8 | 11.5 (6.0) | 10.8 |
| between, white neon | 13.8 (10.1) | 12.0 | 9.0 (4.9) | 12.2 |
| between, accent neon | 11.2 (8.0) | 11.6 | 12.0 (6.0) | 11.4 |
| true, white neon | 11.6 (8.6) | 9.4 | 9.5 (5.0) | 10.9 |

Between at 15 / 20: labels 13.1 / 12.9 by day, 11.9 / 11.7 at night. Text at the bottom of the panel: 8.8 to 12.8
in every case at 30. Level line: 11.5-12.3. Lettering on a muted key (on the accent): 4.8-4.9.

**Sizes** (eye 2500 px, second strip, middle of a 1920x1080 window), px on screen:

| angle | 13 px label | 28 px mid-slider | far-left corner against the hinge corner: left / middle / right |
|---|---|---|---|
| 0 | 13.0 | 28.0 | 0 / 0 / 0 |
| 10 | 13.3 | 27.7 | -23 / -8 / +8 |
| 15 | 13.3 | 27.3 | -34 / -11 / +11 |
| 20 | 13.1 | 26.6 | -45 / -15 / +15 |
| 30 | 12.5 | 24.6 | -66 / -23 / +20 |
| 40 | 11.4 | 21.7 | -85 / -30 / +25 |

## What is wrong
- The panel's wedge throws a large soft triangle of shadow to the right on the canvas. It is correct for a sun
  31 degrees up and a far edge 176 px high, and it dominates the picture.
- At 40 in true light the strip of level panel just below the hinge is mottled: grazing shadows of the knobs.
- The dial's flat top and bright bevel read more like a domed button than a dial.
- The dial is hit-tested as a disc at its top height, not as a cylinder.
- Keys go down and up at once, without animation. No screen reader, high contrast or reduced motion.
- The up-and-down dial drag, pushed past an end, must come all the way back before it answers; the drag round
  the dial answers at once.
- With 4 or 6 consoles, a trial's result lines can end up behind the consoles (they are printed too). With 6,
  the outer consoles are cut off at the sides of a 1920 window.
- A double click in the read trial can answer two rounds.

## Not verified
- **The owner's real screen and Hyprland**: a real mouse, wheel, touchpad or keyboard layout, a scaled
  output, moving the window between outputs. Input was only sent by a virtual pointer and `wtype` in sway.
- The trials were run by the script, so their times and errors say nothing about dial against slider.
- The GPU times above were not measured again after the shadow change.
