# Interface prototype (Rust, wgpu): the reference for the Blood port

Throwaway code answering: does a 3D interface need a settings app, or can settings live on the things? The
owner judges by hand. **It gets no more features**: the port to Blood is compared with it. Briefs: `BRIEF*.md`.

## Keys and ways to do things
Open: `./start.sh` (settings view, the panel away). "Thing": a dial, key, meter and the like; "surface": the
bare page.

| do | pointer | keys |
|-|-|-|
| a thing's menu | right click | focus it, `Menu` or `Shift+F10` |
| the surface's menu | right click the surface | the same, nothing focused |
| close a menu | right click, or press beside it | `Esc` (one level), `Menu`, `Shift+F10` |
| turn a menu | wheel, one notch an entry | arrows, `Tab`, `Shift+Tab` |
| take an entry | click it; in a sun also the centre, or where the menu was asked for | `Enter`, `Space` |
| into a submenu | take its entry | `Right`, `Enter` |
| back from it | click the first disk (ring), "Back" (in place) | `Left`, `Esc` |
| a thing's card (large copy with handles) | menu, "Change its look"; settings mode, click | `E` |
| put a card away | press outside it | `Esc`, `E` |
| settings mode | menu, "Settings mode"; `Done` ends it | hold `S`; tap `S` to latch; `Esc` |
| full list (panel) | menu, "Full list" | `P` |
| find a setting | menu | `/`, `Down` into the results, `Enter` |
| operate a thing | click, drag, wheel | `Tab` to it, arrows (dials), `Enter` |
| move the light | drag the sun on its dome | focus it, arrows |

**On the thing under the pointer, else the focused one:** `Q` mute, `X` only this one, `R` reset (one undo step),
`F` press, `E` its card.
**On the page:** `1` to `4` looks, `5` your first own; `D` day or night; `A` accent; `M` reduced motion; `G` glass;
`V` velvet; `W` menus list or sun; `T` sun words upright; `O` way of opening groups; `C` held: compare with the
preset; `Z`, `Ctrl+Z` undo; `Ctrl+Shift+Z`, `Ctrl+Y` redo; `Ctrl+0` home; `B` settings, board, desk; `F11` full
screen; `Ctrl+Q` close. In a text field letters are letters. A menu open takes all keys (a shown key acts).
**In the panel:** `Up Down` move, `Left Right` adjust (`Shift` x5), `PgUp PgDn` next group, `Del` put back.
**Board and desk:** `Space` leans the camera, `T` the tuner, `Esc` looks straight down.

`KEYS` in `src/menu.rs` is the one table of letters; `src/input.rs` has the rest.

## Menus (`src/menu.rs`, `src/menuview.rs`, `src/fan.rs`)
One description (entries in order, dividers, a submenu under some), two forms: list and sun.

**Sun:** a tight fan, words from 96 px out, rows 24 px apart, the chosen one level at the right, a first and a
last. The centre (radius 54) shows what taking it would do. Under the words one arc of a disk, a fine line
between groups, each group tinted (accent, neutral, blue). **Automatic** (default): a sun while no word goes past
upright whichever is chosen and it fits the window (6 entries in 4 groups, 7 in one), else a list. "Sun" keeps
the sun while it fits the circle.

**Submenu of a sun: an outer ring** (the owner's form). Same centre. The first disk stands still, quieter, the
open entry marked; the submenu lies on an arc of a larger circle beside it, and the wheel slides it until the
wanted item is level: centre, "Look", "Moulded" in one line. It lies clearly higher (18 px) and reaches over the
disk's rim (16 px), only over empty disk: a long entry pushes it out. Both numbers are settings. It rises and
slides out as it opens, usable at once, not with reduced motion. Its words lie some 5.5 degrees apart: 17 stay
readable. Near an edge the whole menu moves in; where the ring cannot fit, or is not readable, the submenu takes
the menu's place with "Back" as first ray (`--in-place` forces that, for pictures). Pointing at another main
entry does nothing, to avoid accidents. A list opens its submenu beside its entry.

Pictures: `evidence/sun-ring-*.png` (ring beside in place; day, night, edge; three looks), `sun-*.png`,
`menu-list-*.png`, `sun-side-dial.png` (the dropped second dial).

## Settings mode
Nothing can be operated by a slip: a click or `Enter` picks a thing and raises its card, wheel and arrows turn
nothing; card, panel, bar and sun work as always. `Esc` puts the card away, then the mode. A press of `S` with a
click, wheel or key while down was a hold; unused and under 0.5 s a tap; longer, nothing. Focus lost ends a held
mode, not a latched one. Its signs (corners on what can be shaped, a ring and text at what a click would take, a
frame and a strip with `Done`, a cross pointer) are still, and nothing is drawn while it is off.

## Looks and the person's habits
A preset (a file in `presets/`, `--presets DIR`) holds how things look. **Not** part of it, so another look, a
new preset or `Ctrl+0` leave them: day or night, accent, reduced motion, and the menus' form, disk, group colour
strength, upright words, ring height and ring overlap. They are still found by search and undone. An old preset
that holds them loads; they are ignored.

## Contrast
4.5 or more in everything `--measure` draws (all looks, day and night, accents, ends of the sliders): the ground
under text goes towards the text's colour only as far as that allows (`readable` in `common.wgsl`); letters are
never shaded. Menus, the ring's shadow included: 4.9 or more (`--measure-menus`).

## Run
    ./start.sh
    tools/check.sh [PART]                # 437 checks in a headless sway, under a minute after the build
    tools/evidence.sh [menus|mode|settings|recessed]
    target/release/values-proto --measure [--at]     # 3 to 5 min; --at: where the worst is
    target/release/values-proto --measure-menus      # half a minute

`start.sh` and `check.sh` put `~/.cargo/bin` first: a cargo wrapper on this machine links `target/` to one shared
with other worktrees.

## For whoever adds to it
- A setting is one row of `ALL` in `src/settings.rs`; groups and their faces are `GROUPS`.
- Every change goes through `App::edit` (a drag is `begin`/`end`): undo, changed marks and presets hang on it.
- Element kinds of the renderer: 1 well, 4 solid, 5 crease, 6 leaning desk, 7 part of a ring, 8 lettering.

## Choices to overturn
- The wheel only scrolls the panel, it never changes a value there.
- An open group shows what its face does not carry; a tray over a tray lists everything.
- `Tab` follows the page from top to bottom.
- "Upright words" and the ring's two numbers are habits, like the other menu settings.
- A change on a thing changes every thing of its role. What has no thing is on the surface's card.
- A card has a fixed place right of the desk; a click outside puts it away and also does what it does.
- Choosing a preset drops unsaved changes (undo brings them back).

## Weak
- With the panel away the desk and parts move at once; a group in unfold opens a row at a time.
- The sun dial in the panel is small; small things make a copy with much empty plate; corner handles are missing
  where a role has no corner number.
- A card of the surface, or with all numbers, covers much of the other parts. The page is laid out for 1920x1080.
- Recessed (`evidence/recessed-*.png`, about 95 %): tighter panel shadows than the mock-up, faint rings on thumb
  and knob, double rims on fields; at glow 100 by night a soft dark patch behind words.
- The leaning desk's shadow is one ratio along one ray: at softness 350 to 400 % a wide faint halo.

## Not verified
A real window on Hyprland, a real mouse and keyboard (checks use a virtual pointer; corner, gap and height
handles never dragged), the feel of the movements (only still pictures were looked at), display scale other than
1, GPU time of a raised card or the ring, contrast with hand-tuned numbers, Windows and macOS.
