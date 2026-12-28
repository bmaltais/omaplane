# Settings prototype: brief (issue 21, "What is in the settings app, and how do presets work?")

Throwaway code, built in this folder on the materials prototype. Read `NOTES.md`, the "Rules" and "Safety on this
machine" parts of `BRIEF.md`, and `gh issue view 21 --comments`. Terms: `GLOSSARY.md` at the repo root.

**Goal.** The owner tries it and decides: which settings come first, how a group of settings opens, whether setting
a thing on the thing itself beats a plain list, and how presets work. If the 3D ways are not quicker or clearer
than the flat list, the list wins, so the flat list must be a good one.

## The page
A new view, `settings`, which `start.sh` opens (board and desk stay on `B`). Left: the mixing desk, live. Right: the
settings app, a panel of about 640 px made of the prototype's own elements. The whole page changes live. The desk
stays in sight whenever a setting is being changed.

## Stage 1: the panel
1. **Look shelf** at the top: one sample per preset (a key, a dial, a recess), each drawn with its own preset's
   numbers; the current one is marked by more than depth. Press to use it.
2. **Groups**, everyday ones first: Colour (accent, day or night), Light (direction, height, shadow softness),
   Shape (depth, roundness, corners, gloss), Movement (speed, reduced motion), Materials (glass, velvet), Parts
   (one group per role, holding the single numbers `tuner.rs` lists today). A closed group's face carries its one
   or two most used controls, live. A group may hold groups.
3. **Four ways to open a group**, switched by `O` and shown on the page: *flat* (everything in one scrolled list
   with headings, nothing to open), *unfold* (parts slide out below the face, later groups move down), *spill*
   (parts take over the places of the other groups; the face stays, marked open, with a path of names), *tray* (a
   level tray swings out beside the face, floating over what is there). Esc closes one level in each. The
   camera going into a group is left out on purpose: the desk would leave the screen.
4. **Search** (`/` or a click): finds settings by name and by everyday words (softer, shadow, rounder, faster,
   shiny, button). A result carries its control; what it changes is marked on the desk while the result is
   pointed at or focused. Choosing it opens the groups that hold it. While the field has the focus, letters go
   to it and not to the page's keys.
5. **Changed marks**: a setting that differs from its preset shows a mark and a way to put it back; a closed
   group shows how many inside differ, and can put them all back.
6. **Undo and redo** (Ctrl+Z, Ctrl+Shift+Z) for every change, a whole drag being one step; picking a preset and
   resetting are undoable too. **Hold `C`** to see the preset without your changes.
7. **Presets.** Built in: Moulded and Low (Keycaps leaves the shelf; its file stays). They cannot be overwritten.
   Save as new with a typed name; the user's own can also be overwritten, renamed, copied and deleted (undoable).
   A preset file holds its name, the built-in it is based on, and only the numbers that differ, so an older or
   shared file still loads when new numbers are added. Unknown names in a file are skipped with a message.
   Files go to `presets/` here (git-ignored); `--presets DIR` for tests. Accent, day or night and reduced motion
   are not in a preset.
8. **One way home**: Ctrl+0, and a key always in the panel, returns to Moulded with no changes. Undoable.
9. Every setting works by keyboard alone: Tab, arrows, Enter, Esc.

## Stage 2: settings that live on the things themselves
**The question** (owner, 2026-12-28: rethink how a 3D interface works from first principles, for the user's benefit):
is a settings app needed at all, or can settings live on the things themselves? The panel of stage 1 is the familiar
form, and the one to beat. So stage 2 must be usable with the panel closed. The points below are a starting guess,
not a drawing to copy: if light, height or real objects offer a plainly better way to the same goal, build that and
say why. Must hold: seen from above, height shows only through light and shadow; depth makes no room, what
uncovers must move sideways; nothing is reachable by a hidden gesture alone; everything also works by keyboard.

1. **The panel can be put away** (`P`, and a key on it). The things then take its place; what stays visible is small.
2. **A control**: right click (or `E` when focused), with a visible hint when pointed at. A copy about 3 times larger
   rises beside it on a surface leaning enough that its side is seen, with handles for height, edge rounding and
   corner (and gap where it has one), each showing its number. Dragging one changes the role's number everywhere,
   live. Next to it a one-of-several strip for the state (rest, pointed, pressed, on) whose height is being set, and a
   way to the role's remaining numbers. Esc or a click outside puts it away.
3. **The light**: a small sun on a dome, on the plane itself; dragging it sets direction and height together and all
   shadows follow. Also in the panel's Light group, beside the two sliders.
4. **The bare surface**: the same gesture on an empty place gives what belongs to everything: the shelf of looks,
   accent, day or night, depth, corners.
5. **What has no place**: movement speed, finding a setting, saving a look. Search (`/`) works without the panel, and
   its result leads to the thing itself where there is one. Find the smallest honest answer for the rest.
6. **Repairs to stage 1:** closing a group is animated like opening; a setting is not shown twice within one open
   group; search puts settings that act on everything first and groups the rest by role, so that "button" gives a
   short list; at depth 0 keys still read as keys (an edge line, not depth).

All of it goes through the same table and `App::edit`: same undo, changed marks and presets, no second copy of a value.

## Rules
- Measured contrast stays 4.5:1 or more in the settings view, at depth 0 and 200, light height 20 and 70, day and
  night, as in `--measure` today. Nothing clipped, overlapping or cut mid-word.
- `sets/mine.toml` in `~/github/omaplane-materials` is the owner's; do not touch that worktree or any other.
- Work only in `~/github/omaplane-settings-things`; the owner is trying stage 1 in `~/github/omaplane-settings`. Commit small, do not push. No `git stash`.
- No window outside `tools/headless.sh`. `timeout` on every run, `nice` on builds. No background job left running.

## Done when (each stage, for its part)
- `cargo build --release --all-targets` has no warnings; `tools/check.sh` passes under headless with checks added
  for the new behaviour (the old ones trimmed to what still matters; under 2 minutes).
- `tools/evidence.sh` adds `evidence/settings-*.png`: each way of opening, closed and open, day and night; search
  with results; changed marks; for stage 2 the adjust copy and the sun dome. **Look at every picture** and fix
  what is wrong before reporting.
- `NOTES.md` says how to run it, what is weak, what is not verified. Short.
