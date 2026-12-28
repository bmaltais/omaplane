# Settings prototype, stage 1: the panel (on the values and materials prototype)

Question: how should the settings app of a 3D interface work? The owner judges by hand. Throwaway code.
Brief: `BRIEF-SETTINGS.md`. The earlier notes (materials, its figures and choices) are in this file's history
(`git show 085ded2:prototype/values/NOTES.md`).

## Run
    ./start.sh                                    # opens the settings view
    tools/headless.sh tools/check.sh              # 102 checks, about 60 s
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

- Fixed after stage 1: the leaning desk shaded its own recesses, so its tray and gauges were far too dark (since the
  leaning desk was first drawn). The pictures in `evidence/` made before that still show it.

## Weak
- Everyday words find a lot: "button" 44 settings, "soft" over 30. Order helps (names first), no grouping.
- The same setting shows twice on some faces (Parts and Keys/Dials height, Materials and Glass/Velvet).
- Between desk and panel there is a wide empty strip, used only by the trays.
- Opening is animated, closing is not.
- At depth 0 the panel's keys have no edge and read as plain text.
- On the board (not the settings view), keycaps by day with the light from 0 degrees: a pressed dial's value
  is 3.6:1, in its dial's shadow. Known from the materials notes; the rest measures 4.5 or more.
- The page is laid out for 1920x1080.

## Not verified
The window on Hyprland, a real mouse and keyboard, the feel of the animations (only still pictures were
looked at), display scale other than 1, contrast with hand-tuned numbers or many user presets.
