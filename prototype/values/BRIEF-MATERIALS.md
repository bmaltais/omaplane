# Materials prototype: brief (issue 20, "Can one interface mix materials (velvet, glass)?")

Throwaway code, built on the values prototype in this folder. Read `NOTES.md`, then `gh issue view 20 --comments`
in this repo. The owner judges by eye: does a glass gauge cover read as glass, and does a velvet lining read as
velvet, from straight above, without hurting reading?

## What to build
1. **Materials by name.** The set files gain named materials (plastic, glass, velvet), each holding its own
   numbers (roughness, gloss and what the new ones need). A part names its material. No look number in the code.
   Plastic must look as it does now.
2. **Glass gauge cover** (the main thing). Meters and readouts, on the desk and the board, sit in their recess under
   a slightly domed clear cover: a soft highlight from the scene's one light, a bright rim, a faint tint, content
   slightly bent near the edge, the middle clear. The highlight must not lie on the figures, at any light
   direction the tuner allows. On the leaning panel the highlight follows the light treatment used there and
   shifts as the camera moves. Only the gauge's own face lies under it, so try to do it without copying the
   whole picture (for example by displacing where the ink under a cover is sampled). If that fails, use the
   simplest thing that works and report what it costs.
3. **Velvet lining** (a side test, off by default). The recesses that hold the desk's controls get a lining: no
   highlight, a soft glow where the surface turns away from the viewer, a very fine nap that does not shimmer
   while the camera moves. If the desk has no fitting recess, sink one round the dials.
4. **Keys:** `G` glass off or on, `V` velvet off or on; both on the help line. Tuner: the glass's dome, rim, tint
   and highlight strength, and the velvet's glow and nap, reachable by clicking a gauge or the lining.
5. **Small flaws of the values prototype to fix here:** the dial's focus ring crosses its value text; fields and
   scrollbars on the board touch their neighbours; "Shadow softness" and "Movement speed" touch their sliders;
   the "Level text" test line on the desk goes.

Not wanted: glass dials or knobs, glass sheets floating over other content, chrome or other materials.

## Rules
Everything under "Rules" and "Safety on this machine" in `BRIEF.md` still holds, except that this worktree may
have its own target folder. Text on or under any material keeps 4.5:1, disabled aside.
Never touch the worktree `~/github/omaplane-values`: the owner is using it.

## Done when
- `./start.sh` builds and opens; no warnings with `--all-targets`; `tools/check.sh` passes, with `G`, `V` and one
  material value in the tuner added.
- `evidence/` has: desk and board gauges with glass off and on, day and night, at 3x side by side; the same for
  velvet; the camera leaning with glass on. Look at them yourself and fix what does not read as its material.
- `--measure` gives the worst contrast under glass and on velvet, light at its lowest and highest included.
- GPU time per frame for the desk with everything off, glass on, and both on, 1920x1080.
- A shimmer figure for velvet: the largest pixel change between neighbouring frames of a slow camera move,
  against the same move without velvet.
- `NOTES.md` updated: what it shows, figures, what is wrong, what is not verified, and whether "a part names a
  material, the material holds its numbers" was enough.
