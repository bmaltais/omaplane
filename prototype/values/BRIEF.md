# Values prototype: brief (issue 12, "What are neumorphism's 3D values?")

Throwaway code. It answers one question: which numbers should the neumorphism material set give each role and
state? The owner judges by eye in a window and tunes by hand. The chosen numbers go to the Neumorphism UI Standard.

This folder began as a copy of `../lean` (branch `prototype/lean`) (a wgpu renderer with calculated soft shadows). Read `../lean/NOTES.md`, then
`src/scene.rs`, `src/page.rs`, `src/common.wgsl`, `src/surface.wgsl`. Standard: `~/github/neumorphism-ui/SPEC.md`
(read-only), tokens in its `tokens.json`. Element rules: `gh issue view 6 --comments` in this repo.

## Facts to build on
- One unit = 1 px at rest. The sun stands so that a shadow is 1.64 times the height (level surface). `UNIT` 60 px
  in the shader equals one unit of the film scene.
- The camera looks straight down at rest, so height is seen only through shadow, edge shading and top shading.
- The standard's 2D shadows, turned into heights with that sun: raised-sm about 3 px, raised-md 3.5 to 9.5,
  raised-lg about 13, sunken about 2.5 deep. The film's: key 8, slider knob 10, dial 18, wells 6 to 8, card 14.

## The three sets (starting numbers, px). Each is a TOML file in `sets/`, the only place numbers live
Height is the top face above the surface it sits on; negative is below it. Dome is + for domed, - for dished.
Gap is the slot round a part that sits in its own recess.

| | moulded: one skin, dents and bulges | keycaps: separate parts in recesses (the film) | low: thin and crisp |
|---|---|---|---|
| key rest / pointed / pressed / on | 6 / 8 / -3 / -2 | 8 / 9 / -3 / -1.5 | 3 / 4 / -1.5 / -1 |
| key edge rounding, dome, gap | 5, +1, 0 (with a 4 px concave fillet at the foot) | 4.5, -0.6, 2.5 | 1.5, 0, 1 |
| primary rest / pointed / pressed | 6 / 8 / 1 | 8 / 9 / 1 | 3 / 4 / 0.5 |
| slider knob height, edge, dome | 9, 6, +1.5 | 10, 4.2, -1.8 | 5, 1.5, 0 |
| dial height, edge, dome | 14, 8, +2 | 18, 9.6, -4.2 | 8, 2, 0 |
| switch and radio thumb height, edge, dome | 3, 3, +1 | 6, 4.8, +1.8 | 2, 1, 0 |
| well floor, lip rounding | -3, 3 | -7, 5 | -2, 1 |
| chosen segment (in its sunk strip), badge | 3 | 5 | 2 |
| panel on the canvas, edge | 10, 8 | 14, 10 | 4, 2 |
| floating: tooltip / menu / dialog, underside above the surface | 8 / 16 / 32 | same | same |
| roughness, gloss strength | 0.45, 0.3 | 0.3, 0.6 | 0.6, 0.15 |

Timing for all: press 60 ms, release and state change 160 ms with cubic-bezier(0.2, 0.8, 0.2, 1), pointed 120 ms.
With reduced motion (a key toggles it) states change at once. Lettering is printed.

## What to show
1. **Board** (the start page): every role with its states side by side, labelled, held still so they can be
   compared: columns rest, pointed, pressed, on or chosen, focused, disabled. Roles: key, primary key, icon key,
   switch, checkbox, radio, one-of-several strip, slider, dial, meter, progress, field, badge, alert, tabs, list
   with a current row, table rows, scrollbar, divider, readout. Next to it one *live* copy of each control that
   reacts to the pointer with its real movement. Also a tooltip, a menu and a dialog, each floating over content.
2. **Desk**: the mixing desk from `lean` (default angle 20, "between" light, dials only), its sizes coming from
   the same set. Its "on" keys now follow the standard: sunk, accent lettering, not a solid accent fill.
3. **Tuner**: a side panel (hide with a key) made of the prototype's own sliders. It picks a role by clicking
   that role on the board and sets height per state, edge, dome, gap, well depth, roughness and gloss, with the number
   shown as text. A key saves the current numbers to `sets/mine.toml`, which is then a fourth set. A key
   resets to the set as loaded.

Keys: `1 2 3 4` set, `B` board or desk, `N` night, `A` next accent, `T` tuner, `S` save, `X` reset, `M` reduced motion,
`Space` lean the camera, `Esc`. Show them on the page. Remove the trials, the neon strip and other lean-only
options that no longer serve.

## Rules
- The primary key is the only control with a solid accent fill (switch, slider, progress fills and checked marks
  are the standard's existing exceptions). On/off = sunk with accent lettering; one of several = sunk strip with
  the chosen item raised; current row or page = sunk with accent label. Exactly one real focus ring; the
  board's focused column is a held sample.
- A state is never shown by depth alone.
- **Any accent.** One function takes any colour and gives fill, ink on it, and text accent, per theme, in OKLCH:
  text accent keeps the hue and shifts lightness only until it has 4.5:1 on canvas, raised, well and control
  faces; ink is the dark or light ink with the better contrast, and at least 4.5:1; the fill shifts only if it
  is within 1.3:1 of the surface. `A` steps through: orange (default, must return the standard's values within
  rounding or keep them as given), indigo, emerald, amber, yellow #ffe14d, navy #14213d, pink #ff5fa2, and a grey
  close to the surface #e3e7ed.
- Curved edges and domes need smooth normals: at 3x no facets, no seam between edge and top, no hard line where a
  fillet meets the surface. A key whose top passes below the surface is a dent (moulded) or sinks in its
  recess (the others), and its shadows must not jump as it passes 0.
- Text and captions sit on 13 px or larger, 4.5:1 or better everywhere except disabled.
- All numbers of a body come from the set. No role's number in the code.

## Safety on this machine
- Never open a window outside `tools/headless.sh`; anything that injects input must refuse to run without
  `OMAPLANE_HEADLESS`. Offscreen pictures (`--shot`) need no window. The owner's screen, pointer and session
  must not be touched.
- `CARGO_TARGET_DIR` inside this folder, builds under `nice`, `timeout` on every run. Disk is 95 % full: no
  second target folder. Work only in this worktree; no `git stash`; commit, do not push.
- Start no background job, or kill every one of yours before the report.

## Done when
- `./start.sh` builds and opens the board; `cargo build --release --all-targets` has no warnings.
- `tools/evidence.sh` makes offscreen pictures of the board and desk for each set by day and night, a 3x crop of
  the key and dial states for each set side by side, and the accents in one sheet. **Look at the pictures
  yourself** and fix what is wrong before reporting: clipped or overlapping things, facets, wrong shadows.
- `--measure` prints, per set and theme, the worst contrast of label, caption, value, accent text and ink on
  accent; and per accent the three derived colours with their contrasts. Everything but disabled is at least 4.5.
- `tools/check.sh`, rewritten short (under 2 minutes), drives in headless sway: each set and page key, hover,
  press, toggle, slider and dial drag, tuner change, save and reload of `mine.toml` (in a scratch path), and no
  frames drawn when nothing moves.
- GPU time per frame for the board and desk at 1920x1080 is recorded.
- `NOTES.md` rewritten: question, how to run, figures, what is wrong, what is not verified. Keep it short.
