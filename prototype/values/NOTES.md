# Settings prototype: the panel (stage 1), and settings on the things themselves (stage 2)

Question: does a 3D interface need a settings app, or can settings live on the things? The owner judges by hand.
Throwaway code. Brief: `BRIEF-SETTINGS.md`.

## Try stage 2
`./start.sh`: the panel is away, `P` brings the full list.
- **Right click a thing**: its menu (next section). Its last entry, "Change its look" (`E`), opens its card: a
  large copy rises with handles (drag them, or focus and use the arrows), a strip for the state whose height is
  set, and "more numbers". `Esc` or a press outside puts it away.
- **"Everything"** (or "Change the look of everything" in the surface's menu): looks, saving a look, accent, day or night, depth, movement.
- **Drag the sun** on its dome: round for direction, towards the middle for height.
- `/`: a result leads to the thing; a part with many answers is one line.

## Settings mode (2026-12-28, points 1 and 2 of `BRIEF-SETTINGS-MODE.md`)
**Hold `S`**, or **tap it** (or "Settings mode" in the bare surface's menu) to keep it on. While on, a click (or
`Enter`) picks a thing and raises its card; it does not operate it, and the wheel and arrows turn nothing. The
card, the panel, the bar and the sun work as always. `Esc` puts the card away, then the mode; `Done` does both.

- Tap or hold: a press of `S` with a click, the wheel or another key while down was a hold. Unused, under 0.5 s
  it was a tap (it switches the latched mode); longer, it was a look and changes nothing.
- The sign: four corners on everything that can be shaped, a ring and "Click to shape: ..." at the one a click
  would take, a frame round the window and a strip saying what is on, with `Done`. A cross for the pointer over
  a thing. All still, all forms, nothing drawn while the mode is off.
- Focus lost: a held mode ends and any drag is closed; a tapped one stays. In a text field `s` is a letter.
- `Reset` is now one undo step of its own (undoing a setting never moves a dial), so no warning triangle.

Actions besides the change itself (`c`):

| | one thing | three things |
|-|-|-|
| hold | hold S, click, c, let go, Esc (card) | hold S, (click, c) x3, let go, Esc |
| tap | S, click, c, Done | S, (click, c) x3, Done |
| menu | right click, "Settings mode", click, c, Done | the same, (click, c) x3 |
| no mode | point, E, c, Esc | (point, E, c) x3, Esc |

With a hand on the keys `E` is as short as the mode; the mode's gain is that nothing can be operated by a slip.

## Menus (2026-12-28, `BRIEF-SETTINGS-MODE.md` part 1 and `BRIEF-SUN.md`)
Right click a thing or the bare surface; `Menu` or `Shift+F10` for the focused thing. Two forms, one description
(`src/menu.rs`): entries in order, a divider before some, a submenu under some ("Look" on the surface).

**The sun** (`src/fan.rs`): words start 96 px from the centre, rows 24 px apart (14.25 degrees), the chosen one
level at the right, a first and a last entry. A divider is 0.4 of a step more; the wheel passes over it. The centre
is only as large as what it shows (radius 54, was 88): between it and the words the page stays in sight, and the
neighbouring dials are no longer hidden. Under the words lies **one arc of a disk** (`disk` in `menuview.rs`, its
mesh in `body.rs`, shadow kind 7 in `common.wgsl`), with a fine line between groups and each group's part in a
pale colour: accent, neutral, the standard's blue (a grey accent: grey, bare, blue). `W` or "menus open" changes
the form; `T` turns the left-hand words upright; the centre or `Enter` takes the chosen one.

**Automatic** (default): a sun while no word goes past upright whichever is chosen and it fits the window, else a
list; with dividers that is 6 entries in 4 groups, 7 in one group. "Sun" keeps the sun while it fits the circle.
A form chosen with `W` returns to automatic where that would show the same.

**Submenu** (one level): in the sun it takes the menu's place, its name in the centre, "Back" as first ray; the
pointer need not move (click to enter, click to leave). In a list it opens beside its entry. `Right` or `Enter`
enters, `Left` or `Esc` leaves. Each level picks its own form. Looks' keys `1` to `4` work from the top.

Settings (saved in looks, found by search, undone): form (list, sun, auto), disk under the words (none, under),
group colours (0 to 100 %, 0: a plain disk). Picking a look also takes that look's menu settings.

**Which disk:** the coloured one (`evidence/sun-slices-*.png`: gap and line, plain, coloured). Gap and line
leaves loose pills and two stray strokes; the plain disk is the calmest but its lines must be read; the colours
tell the groups at a glance and, this pale, do not read as on or chosen. Worst contrast in any menu, Moulded, Low,
Recessed, day and night, orange, indigo and grey, colours at 60 and 100 %: accent text 4.9, labels 7.3
(`--measure-menus`, half a minute).

One table of keys (`KEYS` in `src/menu.rs`) feeds the menus, the hints and the key handling. On the thing under
the pointer, else the focused one: `Q` mute, `X` only this one, `R` reset, `F` press, `E` look. On the page:
`1` to `4` looks, `D` day or night, `Z` undo, `/` search, `P` full list, `A` accent. **Moved:** close was `Q`,
now `Ctrl+Q`; full screen was `F`, now `F11`; night was `N`, now `D`; the board's "put back" was `X`, now `R`.

The Music dial: actions after the pointer is on it, none of them needing it to move. Mute 2 (right click, click),
Reset 4 (two notches), its look 5; a ray may be clicked instead. The sun opens on the last choice for that kind of
thing, so a repeated action is 2 whichever it is. A look from the bare surface: 4 (open, enter, a notch, take).

Not built: the brief's "after a choice, show its key beside the thing"; a disk for the list's child. Not tried: a
real mouse on Hyprland.

**Next: the side dial** (owner's idea, 2026-12-28, not started). A submenu opens as a second, smaller disk around
its own entry (level at the right, at the outer edge of the first), items fanned to the right; the first stays in
sight, lower and quieter, the new one higher and casting its shadow on it. Wheel, a click at the first centre and
`Enter` act on the side dial; `Esc`, `Left` or a click on the first disk go back, so no "Back" ray. Near an edge
the pair moves in or the side dial opens leftwards; if it cannot fit, the in-place form. Compare the two
(`evidence/sun-submenu-*.png`, day, night, edge) and keep one. Where: `sun()` in `src/menuview.rs` draws one dial
from `menu::level`; it would be drawn twice (parent entries with `m.sub` level, child at the entry's place, on a
slab `thickness` higher), `under()` in `src/menu.rs` adds no Back there, and `Spot` needs a parent-ray kind like
`What::Parent`. Shadow between the two: check `occlude` in `common.wgsl`, which lets an element of the same sheet
shade what lies below it.

## Run
    ./start.sh                                    # opens the settings view
    tools/check.sh [PART]                         # 328 checks side by side, about 50 s after the build
    tools/evidence.sh [settings|recessed|menus]   # remakes evidence/ (only those pictures, with a word)
    target/release/values-proto --measure [--at]  # contrast, about 2.5 min; --at: page and pixel of the worst
    target/release/values-proto --measure-menus   # only the menus, half a minute

Keys, also on the page: `/` search, `O` way of opening, `Tab` and `Up Down` move, `Left Right` adjust
(`Shift` x5), `Enter` choose, `Esc` one level, `Del` put back, `PgUp PgDn` next group, `Ctrl+Z`,
`Ctrl+Shift+Z`, hold `C` compare, `Ctrl+0` home, `D` night, `A` accent, `B` settings/board/desk, `F11` full
screen, `Ctrl+Q` close.
Own presets are files in `presets/` (git-ignored), `--presets DIR` for another folder.

## For whoever adds to it
- Every setting is one row of `ALL` in `src/settings.rs`; groups and what their faces carry are `GROUPS`.
- Every change goes through `App::edit` (a drag is `begin`/`end`): undo, changed marks and presets hang on it.

## Choices to overturn
- `Up Down` move and `Left Right` adjust; the wheel only scrolls, it never changes a value.
- An open group shows what its face does not carry, so Movement does not open. A tray over a tray hides that
  face, so it lists everything.
- Tab follows the page from top to bottom (header keys, looks, their actions, search, ways of opening, then
  settings): the order of what is seen, so it stays.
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
- The page is laid out for 1920x1080.

## Recessed and contrast (issue 21)
Recessed is the third look on the shelf; `evidence/recessed-*.png` has it right of the mock-up. About 95 %:
the same softness by day and night, tuning stopped there on the owner's word. Differences left:
- panel shadows are tighter than the mock-up's;
- a switch thumb and a slider knob show a faint ring: real light on a raised thing, kept;
- fields and strips show a double rim (outline plus edge line); the pressed primary key is darker.
The night glow (8 %) matches the mock-up's 7.5 % white; most of the night softness is the dark shadow.

Contrast is 4.5 or more in every case `--measure` draws (glow 100, every light direction, depth, accents):
- the ground under each piece of text may go towards the text's colour only as far as 4.5 allows (`readable`
  in `common.wgsl`); no slider is shortened. A level face in plain light is never changed;
- letters are never shaded or lit towards their ground; a glass cover's light stays faint over them.
At extremes (glow 100 at night) a soft darker patch shows behind words. Against the built-in looks before,
only letters that lay in shade or on the leaning desk, and a few pixels of glass rim over meter figures, differ.

GPU, desk 1920x1080, RTX 3090 (shared, about +-0.05 ms): 0.58 to 0.66 ms a frame with the glow off; on adds
0.07 ms (Recessed computes it either way, for its edge line). Text clearings are within the noise.

## Not verified
The window on Hyprland, a real mouse (right click and handle drags are checked with a virtual pointer only, the
corner, gap and height handles not dragged at all) and keyboard, the feel of the movements (only still pictures
were looked at), display scale other than 1, GPU time of a raised card, contrast with hand-tuned numbers.

## The leaning desk: round corners and its shadow (2026-12-28)
`[panel] desk` was read by nothing but its own row. Now at 1 the desk's four outer corners have the Panels
radius; the two at the crease stay square.

The old shadow's bands and chevron, checked by taking each cause out in turn:
- the wedge's distance was the greatest of six planes' (mitred at corners), and its penumbra was held to 24 px
  where 350 % asks for up to 190;
- the leaning panel's dials threw blurred shadows through the panel onto the canvas, cut off at tile edges;
- the level slab's shadow was multiplied with the wedge's.

Now `desk_shadow` in `common.wgsl`: the level slab as every panel's, the leaning part a golden section search for
the least distance-to-penumbra ratio up the sun's ray (exact and continuous, any softness), the greater of the two.
Things on the desk itself take none of it, as the panel under them takes none. Also closed: a sliver at each end
of the crease through which the canvas under the desk showed. The chamfer is at least 1.5 px (Recessed's 0.8 broke
into dashes on the slanted sides).

`desk = 0` (Moulded, Low): same geometry, but the shadow changed, since it was wrong there too; the level panel's
keys lost the wedge's faint shade (their 1 px highlights are brighter).

GPU ms per frame, desk, 1920x1080, median, before and after: Moulded 0.595, 0.460; Low 0.559, 0.426; Recessed
0.633, 0.538.

Gives up: the penumbra is one ratio along one ray, as for every panel, not an integral over the sun, so at
350 to 400 % the far edge has a wide faint halo, also on the side towards the light. The glow and edge line still
follow the footprint on the canvas, not the raised outline.

Pictures: `evidence/recessed-desk-*.png` (before and after, softness by light direction at heights 20 and 70,
3x corners and crease, camera leaning, Moulded and Low).
