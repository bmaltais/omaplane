# Brief: the Recessed look and six additions (issue 21; approved by the owner 2026-12-28)

Work only in `~/github/omaplane-recessed/prototype/values` (branch `prototype/recessed`). The owner is trying the earlier
halves in `~/github/omaplane-settings` and `~/github/omaplane-settings-things`: do not touch those. Target picture: `~/StartFS/github/workbench/omalook/mockups/recessed.html`
(its CSS holds the exact shadows, colours and sizes). First attempt, settings only: `presets/recessed.toml` in
`~/github/omaplane-settings/prototype/values` (copy it, do not edit there).

**Goal:** the owner can reach that look with settings alone, and moves freely between it and the solid 3D looks.

1. **Glow** on the side towards the light: strength, width, colour (by day and at night). Round raised parts and inside
   recesses on the far side. A style, not real light: strength 0 in Moulded, Keycaps and Low, which must then draw
   exactly as before. It turns with the light direction. Where glows meet, or a glow meets a shadow, no hard seam.
2. **Where the accent goes**, per kind of control: switch (track or thumb), slider (fill, mark), checkbox and radio (fill or
   mark). A state is never shown by colour alone or depth alone.
3. **Sizes**: slider knob width and height, track thickness, switch width and height. Layouts make room; no overlaps at
   either end of a range; targets stay at least 24 px.
4. **Details**: the line on the slider knob on or off; strength of the outline round recesses.
5. **Shadow softness** beyond 200 %, and contact darkening, as settings.
6. **Rounded corners on the leaning desk** itself, following the Panels corner; its wedge, cast shadow and the crease must
   agree with them. If a true rounded wedge costs too much, say so and show the best cheap version.
7. **Recessed** as a third built-in look on the shelf, by day and night, compared side by side with the mock-up. At night
   the mock-up's own night colours are the target.

8. **Repairs:** text keeps 4.5 at any light direction (today accent text falls to 3.6 at 0 degrees by day and 3.7 at 180 at
   night). `tools/check.sh` takes over 80 s: split it into independent parts that run side by side, each in its own
   headless session, same checks, under a minute in all.

Every new number is a row of the one settings table, in a fitting group, found by everyday words, with undo, changed marks
and presets like the rest. Older preset files still load.

**Done when:** no build warnings; `tools/check.sh` passes with checks for the new settings; `--measure` 4.5 or more for all
three shelf looks, day and night, and at the ends of the new ranges; pictures of Moulded and Low unchanged against those
made just before (say by how much if not); GPU time per frame with the glow off and on; `evidence/recessed-*.png` with
ours beside the mock-up at 1x and 3x, day and night, looked at and corrected; NOTES.md updated.
Rules and safety: as in `BRIEF.md` and `BRIEF-SETTINGS.md`.
