# The desk

The program itself, in [Blood](https://github.com/anomalyco/blood) 0.0.30 (findings in `NOTES.md`).
It draws the Rust version's mixing desk (its columns now the computer's real sound, "The console" below) and the board of every part in every state (`B`, or `--view board`) in the
four looks, with the WGSL of `../engine/shaders/` (built in) and the files of `../looks` (read at run time).

## Repeat

Needs on the machine already: Clang 16+, the Wayland client, xkbcommon, HarfBuzz, FreeType and fontconfig
libraries, Adwaita Sans, a Vulkan 1.3 driver and loader, `cargo`, `curl`, `bsdtar`; for the checks also `sway`,
`grim`, `wtype`, ImageMagick, GTK 4 with PyGObject (the icons' check), and for `blood test` also `wayland-scanner`, the `xdg-shell.xml` of wayland-protocols
and the Vulkan headers. No sudo.

```sh
cd desk
tools/setup.sh     # Blood, naga and the validation layer into ~/.local/share/omaplane-blood
tools/build.sh     # build/desk; makes the shaders first (../engine/src/spv.blood, not in git)
```

`setup.sh` checks Blood against the release's `SHA256SUMS.txt` and the layer against Arch's digest, and runs no
install script. `blood` keeps its caches in `~/.cache/blood`. The Blood
packages used (`image` for PNG, `abi` for the layout test) are pinned in `package.lock` and fetched at the first build.

The compiler is `~/.local/share/omaplane-blood/blood/blood`; from this folder `check`, `lint`, `test` and
`pkg lock` work on the program. A hello program, to try the tools alone:

```sh
blood=~/.local/share/omaplane-blood/blood/blood
$blood new /tmp/hello && cd /tmp/hello && $blood build hello.main -o hello && ./hello
```

## Run

```sh
desk/start.sh            # builds and opens the desk; B shows the board (start.sh --view board)
desk/start.sh --app foot # the same with a terminal on a slab beside the desk
```

The rest from `desk` (or say `--values DIR`).

```sh
build/desk --shot desk.png [OPTIONS]                              # offscreen
tools/validate.sh build/desk --shot desk.png                       # with the Vulkan validation layer
tools/headless.sh build/desk                                       # the window, in a hidden sway only
~/.local/share/omaplane-blood/blood/blood test                     # the rules on plain data, no window
tools/check.sh                                                     # everything, before a release
tools/apps.sh                                                      # the everyday: starts, typing, clicks, title bars, filling the view, Ctrl+Z, a film, pictures, the view (needs foot, mpv, ffmpeg)
tools/superkeys.sh                                                 # Omarchy's window and app keys on the plane (needs foot)
tools/hyprkeys.sh                                                  # hypr/omaplane.lua in a Hyprland of the check's own (Omarchy, foot)
tools/shells.sh                                                    # shells that stay, and what is started inside opens inside (Omarchy, ghostty, Chrome)
tools/front.sh                                                     # the search, the right-click menu and the dock (needs foot)
tools/clip.sh                                                      # copy and paste, inside and with the desktop (needs foot, wl-clipboard)
tools/scroll.sh                                                    # a wheel's and a finger's scrolling as an app hears them (needs bwrap, ImageMagick)
tools/card.sh                                                      # pictures on the card against test clients, and a full card
tools/objects.sh                                                   # the glowing cube on a window, a floating window
tools/sample.sh                                                    # what a thing's app brings: a made-up land, its feed, and the weather
tools/sound.sh                                                     # the console's real sound and the apps' own, against a server of its own
tools/agent-link.sh                                                # agents: the socket, what safe refuses, the sign
tools/record.sh                                                    # recording the screen: the film, its sound, and how it ends
tools/film-live.sh                                                 # a film played live minds the Settings window as the desk does
tools/console.sh                                                   # the console as an app
tools/pointer.sh                                   # the pointer's shape, ours and an app's, also lying on the surface (needs foot)
tools/screens.sh                                   # the window layer with three screens: unplug, plug in, the pointer across
tools/open-beside.sh                               # an app opened on one screen while a program is maximised on another
tools/comeback.sh                                  # started again after a fault, and not after Quit or the session's end (needs foot)
tools/views.sh                                     # a window on each of three screens: the setting on and off, a camera each, keys, undo, a screen goes, a restart
tools/reach.sh                                     # a shadow and a lamp that reach into a view from outside, and a far view that draws nothing
tools/looks.sh                                     # looks and materials edited, broken and mended while the desk runs
tools/first-look.sh                                # the card that asks a new install how the desktop should look
tools/wallpaper.sh                                 # the ground's wallpaper: a look's, a broken one, your own over it
tools/omarchy-menu.sh                              # Omarchy's menu, searched, browsed and asked, with a made-up Omarchy (needs Node.js and an Omarchy to copy two files from)
tools/omarchy-ask.sh                               # the stand-ins for Omarchy's pickers, no window: never themselves, Omarchy's own when in doubt
```

`desk --check-views` (the window checks run with it) builds every resting view anew and names what differs from
what it last sent: a picture that should have been drawn.

**How to test.** A rule about places, heights, order, snapping, sizes, undo, search, menus, camera or settings is a
unit test in Blood (`src/*_tests.blood`, `blood test`, no window); where it has to hold after any run of moves, a
`verify.property` (`plane_tests.blood`, `history_tests.blood`). A window script is for what only a window shows:
drawing, real apps, keys and pointer from outside, processes, card memory; a bug there gets an assertion in one of
these, not a new script. Run only what a change touches.

Options, for the window and offscreen: `--view desk|board`, `--set 1-4` (the look), `--night`, `--accent NAME|#rrggbb`, `--no-glass`,
`--velvet`, `--reduced`, `--keys KEYS` (presses them first), `--no-text`, `--say TEXT`, `--stats`, `--app COMMAND`
(any number of times), `--do 'ACTION VALUES'` (any number of times), `--app-wait SECONDS`, `--times` and `--demo-sound`
(the console's four made-up columns, for pictures and checks that are held against them); as the Rust version had:
`--tilt DEG`, `--look X,Y,ZOOM`, `--turn DEG`, `--hover ID`, `--press ID`, `--focus ID`; and `--where ID`.

The settings are shown in a window ("Settings pages"); from the command line these try them (`src/cli.blood` lists them all), taken in the order written:

```sh
build/desk --find "softer shadow"                        # ids, best first
build/desk --change key.rest=10 --state --save "Mine"    # in ~/.local/share/omaplane/presets (--presets DIR)
build/desk --preset Mine --shot desk.png
```

`--do 'settings Desktop & Dock'` opens a page by its title as well as by its name or a setting's id.

In the window:

- **Parts:** drag a dial or a slider or turn the wheel on it, click the rest; `Tab`, `Shift+Tab`, arrows (`Shift`: 5
  steps), `Enter`.
- **View:** `Space` lean, `I` `K` tilt, `E` `R` turn 15° (`Shift`: 5°), right drag or `Ctrl` and left drag turns (a right click: [the menu](#the-right-click-menu)),
  (across) and leans (up and down), `O` `L` zoom, drag bare canvas or `Ctrl` and arrows to pan, `Esc` straight down,
  `Ctrl+0` home. The wheel over anything but a dial, a slider or an app (and `Ctrl` and the wheel over anything)
  zooms about the pointer.
- **Apps:** `Ctrl+W` closes the focused app. `Delete` asks whether to close the selected object (see "Close,
  asked first").
- **Settings:** `1` to `6` the [switches](#switches), `N` night, `A` accent, `M` the map, `G` glass, `V` velvet. The look's name and these
  keys are written along the top of the desk only if asked for (`app.keys_line`, "Show the keys along the top").
- **Undo:** `Ctrl+Z` (or `Z`) back, `Ctrl+Shift+Z` (or `Ctrl+Y`) forward again; see "Undo".
- **Search:** `/` or `Super+Space` (see "The search").
- **Dock:** `d` (see "The dock").
- **Show the desktop:** `Super+d`, also while an app has the keys (see "Show the desktop").
- **Switch:** hold `Alt` and press the key above `Tab`, also while an app has the keys (see "Drawn back").
- **Window:** `B` board or desk (the other page starts straight), `F` full screen, `Q` close.
- **Omarchy's keys:** `Super+Enter` and the like, while omaplane has the focus (see "Omarchy's window and app
  keys").
- **The board's text field** takes every letter (none of the keys above); arrows, `Home`, `End` move (`Shift`
  selects), `Backspace`, `Delete`, `Ctrl` and `A C X V`.

With `--stats` each picture handed to the screen prints `frame N` and what changed.

### Omarchy's window and app keys

While omaplane has the focus, these act on its plane, also from inside an app, which is told nothing of them.
With another window active they do what they did. "The app in use" is the one with the keys, else the focused one;
with none, the keys for it do nothing.

| key | on the plane |
|---|---|
| `Super+Space` | the search |
| `Super+Enter` | a new terminal, in the folder of the terminal in use |
| `Super+Shift+Enter`, `Super+Shift+B` | the browser |
| `Super+Shift+F` | the file manager (your default for folders) |
| `Super+Shift+N` | the editor |
| `Super+W`, `Super+Q` | close the app in use |
| `Super+F` | the app in use maximised, or back |
| `Super+D` | the desktop shown, or the windows back ("Show the desktop") |
| `Super+M` | minimise the app in use; with a tile in use, or nothing, bring it (the last one) back |
| `Super+Z` | the snap layouts of the app in use, under its maximise key (a look with `[layouts]`) |
| `Super+arrows` | use the nearest app that way; the view goes there if it is out of sight |
| `Super+C`, `Super+V` | copy and paste, by `Ctrl+Insert` and `Shift+Insert` (no `Ctrl+C` to a terminal) |

A look with Windows' keys (`[title_keys] win_keys`, Skylight) gives the arrows to the window in use instead: left and
right snap it to that half (the other way puts it back), up fills (from a half: its quarter first), down puts a filled
one back, and one that stands free is minimised. `Alt+F4` asks the window to close and `Alt+Space` opens its menu; a
key Omarchy binds stays Omarchy's (`Alt+Space` with dictation installed, `Super+Tab`, `Alt+Tab`).

Hyprland takes a bound key before any window sees it, so `hypr/omaplane.lua` binds these again. Load it with
one line at the end of `~/.config/hypr/bindings.lua`, in place of the block `omaplane: start/end` if you have
one (it binds `Super+Space` too):

```lua
pcall(dofile, os.getenv("HOME") .. "/.local/share/omaplane-app/hypr/omaplane.lua")   -- installed; from source: desk/hypr/omaplane.lua in your copy
```

**Super keys in omaplane** in Settings (`app.super_keys`, `src/keys_switch.blood`) puts that line there and takes it
out, as `../install.sh keys` and `no-keys` do. The switch says what is so: the line there and the file it names there,
whoever did that. A copy of the file from before a change lies beside it, `bindings.lua.omaplane-bak`; with the line
there more than once it writes nothing and names the doctor. It is no part of a look or of the settings' file, and
"Reset all settings" leaves it. A key you bound to a command of your own does Omarchy's thing again unless you say
what it is to do elsewhere, before that line; `false` leaves the key alone, so omaplane does not get it:

```lua
omaplane_elsewhere = { ["SUPER + SHIFT + F"] = "my-file-manager", ["SUPER + M"] = false }
```

`Super+D` is Omarchy's voice tool elsewhere. If yours shows Hyprland's desktop, which would hide omaplane as a whole,
say so there, and omaplane shows its own while it has the focus:

```lua
omaplane_elsewhere = { ["SUPER + D"] = "my-show-desktop" }
```

Inside omaplane the browser and editor are the ones Omarchy starts (`omarchy-launch-browser` and so on). One that
hands new windows to a copy of itself that already runs opens its window there, outside.

### Links from programs that started elsewhere

A herdr or tmux server started on Omarchy's desktop gives its shells that desktop's display, also when its window is
inside omaplane. **Open links here while omaplane is in front** (`app.open_inside`, `src/open_inside.blood`) has what
they open come in here, by the one rule the keys have: whether the active window is omaplane.

- A desk with a window writes `$XDG_RUNTIME_DIR/omaplane/PID.env` (folder 0700, file 0600): its process and when that
  started, its display, its stand-ins' folder and its browsers' folder. It is removed as the desk ends; one of a desk
  that crashed is not taken for another's, by the start time.
- `hypr/open-inside.sh` is copied to `~/.local/bin` as `omarchy-launch-browser`, `omarchy-launch-webapp`,
  `omarchy-launch-files`, `omarchy-launch-editor` and `xdg-terminal-exec`. With omaplane in front it reads that file
  (as `NAME=value`, known names only; never sourced) and runs the real command, found on `PATH` without its own
  folder, with that environment. In every other case and on any doubt the environment is untouched. It marks its
  environment (`OMAPLANE_OPEN_VIA`), so that a command that calls the name again is not sent round for ever.
- The switch, and `../install.sh keys` and `no-keys`, put the script there and take it away. A file or a link of the
  person's by one of the names is never written or removed. Delete the five files to be rid of it by hand.

`tools/open-inside.sh` holds it: the script among made-up commands, then a hidden session.

**What the desk complains of** (its lines that begin `desk: `, and the words and backtrace of a trap or crash) also goes to `desk.log` in
`$XDG_STATE_HOME/omaplane` (else `~/.local/state/omaplane`), each line with its time and the home folder written `~`,
so that a bug on someone's computer leaves a trace: up to 128 KiB a start (a restart, and a start after a fault, go on in the same file), the start before kept as `desk.log.old`
(`src/desk_log.blood`). No window title or typed text is put there; a line may name a file or a folder that could not
be read or written, the computer at the far end of a connection, and what `--do` was given.

## A flat desktop

The setting "Flat desktop" (`/`, then "flat"; or `--change app.flat=2`): As the look, Off, On. On, it is the same
plane, apps and places with the view held, as an ordinary desktop (`src/flat.blood`). A person's Off or On is kept
when the look changes.

- Each view looks straight down at one unit a pixel. With a view on every screen (`--screens all`) each shows its own
  piece of the plane, placed as the screens are, so that a window dragged over an edge goes on to the next screen.
  Nothing moves a view: wheel, drag, keys, actions and flights do nothing. `Ctrl` with the wheel or a press is the
  app's.
- Windows lie level, over one another; a press brings one to the front. Going to one (dock, search, an activation)
  raises it and gives it the keys on the
  screen it is on, whichever screen that was asked on; a filled one goes back to a place on the screen it fills. `Alt` and the key above `Tab` goes to the window used before.
- A new window opens wholly on the screen in use, stepped from the one used last there. A title bar stays in reach.
- A double click steps into a thing, with its app's HUD, and out again the desktop is as it was.
- A new thing opens on the screen in use too, on top of the windows there, and stays on a screen.
- Nothing of the 3D view is offered or reached by chance: going back or home, leaning, turning, zooming, fitting the
  view to a window, lifting, the map, the view keys, groups and their trays (they are there again on a 3D desk) and
  the board of parts. An action says so itself (`view3d` in `src/act.blood`, and in `src/hud_list.blood` for a
  component of the HUD), and the search, the menus, the settings pages, the desk's keys and the keys line ask it.
  Called by its name (`--do`, a binding, an agent) it is done as ever, and a component you have set yourself keeps its
  settings rows. Leaned over (below), the search has them again.
- Switched on, windows and things on no screen are brought onto one; switched off, those not moved since go back, after a
  restart too, and the cameras look where they did (these are not kept over a restart).

**The turn** (`src/peek.blood`). Changing to a flat desktop from a 3D one (by its look or the setting) is one
movement: the camera rises to straight above, windows and things that have to come onto a screen slide there, and the
bars and dock come in as it arrives. Back, it returns to where it looked, and they slide back. Its time and curve are
the look's `[move_flat]` (the four looks the others lie over say 700 ms); Reduce motion, a speed of 0 or a look that
does not say it give the change at once. The look's materials change at once as it starts. From one flat look to
another the view stays. A press or a key while it is under way ends it at once. What a desk starts as is not turned to.

**Looking from the side** (`view.peek`: by that name, from a binding or an agent; leaned over, and on a desk that is
not flat, "Look at the desk from the side" in the search). The desk leans as "Lean the
view" does, and may be turned and moved with the right drag, `Ctrl` and left drag, the wheel on the ground, a drag
of the bare ground and the keys `I` `K` `E` `R` `O` `L` (the other bare keys stay as the look has them). Windows stay
where they are and are used as on a 3D desk: pressed, typed in, scrolled, dragged by their bars (where one is let go
it stays, held on the screen as ever), minimised and closed by their keys; a filled one lies on the desk where it
fills the screen; things and the console take the hand; the search opens. The bars and dock are away, the desktop's
icons are not pressed, and nothing is tiled by a drag. Said again, or `Esc` while no app has the keys (also "Look
straight down" and "Go home"), it is straight above again, exactly as it was. A press does not go back. As it leans,
windows grow as thick as the look's `[peek] thick` says (26 px; 0: as they are), throw the sun's shadows in place of
their own, and the wallpaper lies on the desk; all by the tilt, so that straight above it is the flat desktop again.
Past the edge of its picture the lying wallpaper is seen mirrored, softer the farther, by at most the look's `[peek] soft`
px (120; 0: mirrored and sharp).
`view.peek by=DEG` leans by so much, and leaned, further. On a desk that is not flat it is `lean`.

**Tiling at the edges** (`src/tiling.blood`), as on a Mac. The setting "Tile at the edges" (`/`, then "tile"; or
`--change app.tile=2`): As the look, Off, On; of those shipped Glass has it on. On a flat desktop, a window dragged by
its bar (or a maximised one dragged away) until the pointer touches the left or right edge of a screen takes that
half of the screen, the top edge (the bar at the top with it) all of the screen, and within 64 px of a corner that
quarter. A soft pane shows where, before it is let go of (Glass: a white veil and line under the windows,
`[window] preview`). At an edge between two screens it is let go of within 14 px
of the edge, on the side it is to be tiled; dragged on, it crosses. A tiled window is an ordinary one; dragged away it has its old size again, the pointer as far along its
bar as it was (not after a restart, and not once it has been moved or resized). Tiled windows stand the look's
`tile_gap` off the edges and each other, and end where a filled window ends (see "Room for bars"): there is the
screen's edge to them.

**Snap layouts** (`src/snap.blood`; of the looks shipped Skylight has them). A look may list ways to share out a
screen, and then two things show them as small pictures, each zone a place a window goes to and fills, as at an edge:

- resting on the maximise key (`[title_keys] places_ms`) opens a pane of them under it, in place of the places below;
  `Super+Z` and `app.arrange how=layouts` open it for the app in use;
- a window dragged within `bar_reach` px of the top, about the middle, brings a bar of them in one row, over
  everything. Let go on a zone, the window goes there; between two zones it stays where it was let go. The edges and
  corners, the top edge too, do as ever.

The zone pointed at takes the accent. `app.arrange how=zone layout=2 zone=1` does it from `--do`. A window dragged
off its zone has its former size, and undo takes a snap back like any move. They need a flat desktop with tiling on.
Skylight's Settings shows tiling as the switch "Snap windows" with its parts under it: the offer after a snap
(`app.snap_offer`), the layouts when resting on the maximise key (`app.snap_hover`; `Super+Z` stays) and the bar at
the top (`app.snap_bar`), each on as shipped.

`[layouts]` has a line a layout, `name = x y w h, x y w h`: each zone's corner and size as shares (`0.5` or `1/2`) of
the room the bars leave; at most 8 layouts and 24 zones. A look that lists some replaces its base's. `[snap]` says
the pictures: `columns` of the pane, `pad`, `wide` by `high` of one, `apart`, `zone_apart`, `round`, `zone_round`,
`bar_top`, `bar_reach`, `held_wide` (a window dragged onto the bar is drawn this wide under it, no higher than half
that, so the zones are seen; 0: as it is), and the colours `face`, `line`, `zone`, `zone_line`, each `_day` and
`_night`. Where a dragged window would go is `[window]`'s: `preview_ink` (1: in the ink, not white), `preview_face` (1: a frost of the
look's face, light by day and dark by night, with its line in the ink: Skylight), `preview_line_share` (the line's
own strength) and `preview_in` (px in from the room's edges). `tools/snap.sh` tries it all.

**Snap Assist** (`src/snap_assist.blood`; `[snap] assist = 1`, of those shipped Skylight). After a window goes into a
zone, by a layout, the bar or an edge, every zone left free gets a pane, and the first one shows the screen's other
windows as cards, last used first, each its sign, title and live picture. A press on a card puts that window in the
zone, and the next free one offers the rest. The arrows choose a card and `Enter` takes it; the card pointed at has
a key that closes its window. `Esc` or a press beside the cards ends it; other keys are left alone, and with
`Super`, `Ctrl` or `Alt` they end it and go on to where they would. Minimised windows, windows of other screens and those already in a
zone are not offered. `[snap]` says the rest: `assist_in` (px a pane stands inside its zone), `assist_pad`,
`assist_round`, `card_title`, `card_high`, `card_gap`, `card_icon`, `card_ring`, `card_ring_out`, and the colours
`assist_face`, `assist_line`, `card_face`, `card_line`. Cards that do not fit are made smaller.

**Snap groups** (`src/snap_groups.blood`; `[snap] groups = 1`, of those shipped Skylight). Windows that stand in
different zones of one layout are a group, from the moment the second is put there. The edge two of them share, dragged
with the pointer, sizes both, and with them every window of the group on that line: no gap opens, none covers
another, and it stops where the first of them is at its least size. Any other edge, `Shift`, `Alt` and sizing by the
keys size one window, which then leaves its group, as does a window moved, minimised or closed. A group of one is
none, and no group is kept when the desk ends. A third window snapped after a shared edge was moved does not join,
as the zones are no longer where the others stand.

In All windows with cards in rows (Skylight's Task View) a group is one card beside the single windows, its windows
in it as they lie on the screen, under one head that says their titles. One ring goes round it, the arrows take it as
one, and a press on it brings every window of it forward, the pressed one on top with the keys. It has no close key,
and it is not carried to another desktop. A maximised window of a group has a card of its own. Checked by
`tools/windows.sh` (`group`).

The cards over an app's key on the bar have one more card for each group a window of the app is in, after the app's
own: the group's windows as they lie, with their titles and no close key. A press brings all of them forward and
gives the keys to the app's window among them. Checked by `tools/taskbar.sh` (`group`).

A window standing where tiling put it keeps its corners and shadow unless the look's `[window]` says
`zoned_square = 1` (square corners) or `zoned_shadow = 0` (none). Skylight squares it and keeps the shadow, as
measured. What stands where is not kept over a restart.

A look may say it, under `[desk]` (`../kit/src/hold.blood`); of those shipped Glass does:

| value | |
|---|---|
| `held` | 1: a flat desktop, unless the person has said Off. 0 as shipped |
| `wheel` | 0: the wheel over bare ground does nothing. 1, as shipped, zooms |
| `tile` | 1: windows dragged to an edge are tiled, unless the person has said Off. 0 as shipped |
| `tile_gap` | the px round tiled windows, 0 to 64. 0 as shipped, also 0 in Glass, as the Mac ships |
| `maximised_stays` | 1 (and unsaid): on a flat desktop a maximised window keeps its size and place when another comes over it (see "A maximised window stays maximised"). 0: it steps back to its place, scaled down |
| `minimise_to_bar` | 1: on a flat desktop a minimised window leaves it for the bar that shows the apps (below, "Minimising"). 0 as shipped: a tile where it stood |
| `bare_keys` | 0: on a flat desktop bare letters, digits (but `1` to `6`, the look's switches) and Space do nothing on the ground, and menus show no such key; `/`, `Esc` and everything with `Ctrl`, `Alt` or `Super` stay. In a menu, typing then jumps to the row by its name. 1 as shipped |
| `widgets` | 1: widgets on the ground of a flat desktop, and `widget_step`, the px of their grid (below, "Widgets on the desktop"). 0 as shipped |
| `console` | 0: a desk that remembers nothing yet starts with the console closed; it opens from the search, its key or the sound tab, and what the desk remembers of it wins. 1, as shipped, starts with it |
| `icons` | 1: the desktop folder's icons on the ground (below). 0 as shipped |
| `icon_size`, `icon_text` | a picture's side and a name's letters, px (64, 12) |
| `icon_width`, `icon_height`, `icon_gap` | a cell of the icons' grid and the gap to the screen's edges, px (100, 110, 12) |
| `icon_corner` | where the icons start: 0 (as shipped) top right, 1 top left, 2 bottom right, 3 bottom left |

### Icons on the desktop

The files and folders of the desktop folder lie on the bare ground of a flat desktop, under every window and thing.
The setting "Icons on the desktop" (`/`, then "icons"; or `--change app.desktop_icons=2`): As the look, Off, On.

- The folder is `XDG_DESKTOP_DIR` of `user-dirs.dirs`, else `~/Desktop`. Where it is not there there are no icons, and
  it is made by the first thing put there (a drop, a paste, New Folder); where that file names the home itself (it says so that there is no
  desktop, and Omarchy's does) it is `~/Desktop` too. Hidden files are left out.
- They are on the first screen, from the look's corner down a column and then the next. Each has the look's or the
  icon theme's picture for its kind (a trusted `.desktop` file its own icon and name, below) and its name on at most two lines, cut in the middle.
- A press selects, with `Ctrl` or `Shift` adds; a drag over bare ground frames what it selects; a press on bare
  ground lets go.
- A double click opens: a `.desktop` file is started as an app of the dock is, a PNG, JPEG, WebP or BMP picture in
  the viewer ("Viewer", below), anything else by the person's default program (`xdg-open`). No file is run for being executable, but an AppImage that may run is an app and is started (`appimage_runs`: its name, its mark and the right to run), here, in Files and from the search. An app started so, or by a menu's row, has the keys
  when its window comes, as one started from the search or the dock; one a script starts does not.
- A `.desktop` file is a stranger's until its owner has made it executable (`chmod +x`), or it is a link into one of
  the folders of installed apps. Until then it is an ordinary file: its own file name, a text file's picture, opened
  by the default program and its `Exec` never run. Asked again when it is started, not only when listed. A trusted one
  runs what its `Exec` says, under whatever name and icon it gives itself.
- The right button on an icon has Open, Open With, Move to Trash, Get Info, Rename, Compress, Duplicate, Make Alias, Quick Look
  and Copy, then Share where the computer can, and on one PNG or JPEG "Quick Actions > Set Desktop Picture"; with several chosen, "New Folder with Selection" first, and the rows that make sense for several act on all
  of them. The ground's own menu has New Folder, Paste (when files are on the clipboard), Get Info (of the folder),
  Change Wallpaper, Sort By and Clean Up where the look lists them (below); a look that lists none has the desk's own
  rows with New Folder, Paste and Get Info among them. See "What is done to the files".
- A drag puts icons elsewhere on the grid. The places are kept in the desk's state folder (`desktop`), by name.
  A drag let go on a folder's picture moves the chosen ones into it (see below).
- **Pictures as themselves** (`src/thumbs.blood`; `[desk] thumbs`, `thumb_edge`, `thumb_shade`, `thumb_soft`, `thumb_tone`). A PNG, JPEG or SVG
  is its own icon, in its shape, with the look's white edge and soft shadow. The small picture is the freedesktop
  thumbnail cache's (`$XDG_CACHE_HOME/thumbnails`, named by the MD5 of the file's URI, taken only when its
  `Thumb::URI` and `Thumb::MTime` are the file's) where one is there; else it is made by the decoder Quick Look
  uses, upright, 256 px at most, and kept the same way in `$XDG_CACHE_HOME/omaplane/thumbnails`, the only folder
  written. A thread of its own does it. Bounded: 32 pictures a folder, files of 32 MiB and 120 million pixels (the
  time is bounded by those, there is no timer). One that cannot be read keeps its type's icon. Films keep theirs,
  and PDFs keep theirs but where the look says `[desk] thumb_pages = 1` (Glass): a PDF is then its first page (32 a
  folder too). The page is drawn by `/usr/bin/pdftoppm`, boxed and bounded as Quick Look's is (no network, a view of
  that one file alone, 10 s, 2 GiB), started by the loop one at a time, and kept with the other small pictures.
  Without the program, `bwrap` or `prlimit`, or for a page that cannot be drawn, the badge stays.
- **Size** (`app.icon_size`: As the look, Large, Medium, Small; `[desk] icon_large`, `icon_medium`, `icon_small`):
  Skylight 96, 48 (its own), 32; Glass 96, 64, 48. The cells and the chosen one's plate grow with the picture.
- **Auto arrange** (`app.auto_arrange`): the icons one after another in the order of their places, no gaps. The
  places by hand are not written over, and come back when it is off. A drag moves nothing then (but into a folder).
- **Stacks** (`app.stacks`, `[desk] stack_step`): files piled by kind from the look's corner (Images, Documents,
  PDF Documents, Movies, Other; a look renames them by `[row_words]` `desktop.stack:pictures` and so on); folders
  and programs stay. A press opens or closes a pile; `Enter` too. A pile is not a file: nothing can be done to it.
  Places by hand are not written while stacks are on, and are as they were after.
- **The bin** (`[desk] bin_icon`: Skylight): an icon of its own, first, full or empty; `[row_words] desktop.bin`
  names it (else "Trash"). A double click or `Enter` opens the trash as the dock's key does; files dragged onto it go
  to the Trash, with Undo. It is no file: nothing else is done to it but emptying. (One emptied elsewhere shows as full until the
  desktop folder is next read.)
- **Emptying the Trash.** The bin's menu, on the desktop and on the dock's key, has "Empty Trash" (`apps.place
  which=empty-trash`; a look renames it by `[row_words]` `apps.place:empty-trash`), grey while there is nothing in it.
  A card asks first, with Cancel chosen; nothing but the person's answer to it deletes. What lies in the home trash's
  `files` and `info` then goes for good, by `/usr/bin/find -delete`, which follows no link. There is no Undo for it.
- The menu's rows that set these are `setting.set` rows in the look's `desktop_menu`, marked while that is so: Skylight
  has View (Large, Medium, Small icons, Auto arrange icons, Show desktop icons), Glass has Use Stacks. There is no
  "Align to grid": places are kept as cells.
- At most 200 are shown, and no more than the screen has cells for; a line says how many are not.
- The folder is read in a thread of its own, and again when the kernel says it changed (inotify), which it does not
  for what another machine writes to a network drive. Off, and on a desktop that is not flat, nothing is read.

**Tags** (a look whose settings file has `[tags]`, a name and a colour a line; Glass: the Mac's seven). An icon's menu
has a dot for each and "Tags…" (Get Info, which lists them). A dot puts its tag on every chosen file, or takes it off
where all have it; up to three show beside the name. They are kept as other Linux file managers keep them, comma
separated names in the extended attribute `user.xdg.tags`; every other name in it stays as it was. No dots for a link,
or on a file system without such attributes. `tools/quicklook.sh OUT tags`.

#### What is done to the files

Nothing is ever written over, and nothing is deleted.

| what | how | keys, while the desktop has them |
|---|---|---|
| Move to Trash | the home's freedesktop trash (`$XDG_DATA_HOME/Trash`). A file on another drive cannot go there: nothing happens and a notice says why | `Delete`, `Ctrl+Delete` |
| Rename | in place, the name before its ending chosen; `Enter` or a press elsewhere keeps, `Esc` leaves. Also a click on the name of the chosen icon (after `[desk] rename_ms`). An empty name leaves the old one. Refused, with the box kept open: `/`, `.`, `..`, a leading dot, more than 255 bytes, a name in use. A trusted `.desktop` file is not renamed: it shows the name it gives itself | `Enter` |
| New Folder | "untitled folder", "untitled folder 2", its name open for typing | `Ctrl+Shift+N` |
| Duplicate | "x copy", "x copy 2", beside the loop | `Ctrl+D` |
| Compress | "x.zip" for one, "Archive.zip" for more (Skylight's Compress to: ZIP, 7z or TAR; Ctrl+Shift+C is its Copy as path), packed by `bsdtar` in a hidden folder and named when whole; links as links. No row without `/usr/bin/bsdtar` | |
| Make Alias | a symbolic link "x alias" beside it | |
| New > Shortcut (`{file:new-shortcut}`: Skylight) | a card asks "Type the location of the item", then the name (the item's own offered, numbered if taken), in a field with a caret and `Ctrl+V`; `Enter` is Next and Finish, `Esc` cancels. A whole path that is there (`~` is the home) becomes a symbolic link on the desktop. Anything else is refused in the card with a sentence, a web address too: the desk starts a desktop entry only as an application, so it has no link file to make. Nothing typed is run, and no name that is there is taken | |
| New Folder with Selection | "New Folder With Items", the chosen moved into it: all, or each is put back and the folder is gone. Undo moves them out again; the folder goes only when nothing else came into it | |
| Open With | the apps whose desktop entry (or `mimeapps.list`) names the file's kind and takes a file, the default first; started by the entry's own `Exec` line with the path as one argument, never through a shell | |
| Sort By, Clean Up | only the icons' places change (by name, kind, date or size; or the gaps closed) | |
| Copy, Paste | `x-special/gnome-copied-files` and `text/uri-list`, as file managers do. A list cut there is pasted as copies | `Ctrl+C`, `Ctrl+V` |
| Cut (`[desk] cut_fade`: Skylight) | the icons fade and the clipboard says "cut", so a file manager that pastes them moves them. Here they are moved by Paste on a folder's menu (on the ground they are where they are already); another copy ends the cut | `Ctrl+X` |
| Move into a folder | by that Paste, or a drag onto the folder: `move_new`, so a name in use gets "x copy", never written over; another drive is refused with a notice. One step of Undo | |
| Share | `omarchy-menu-share`, as Quick Look does; no row without the command. Skylight has it twice, as Windows does: a key, and "Share with > LocalSend" | |
| Get Info | a window of the desk's own, one per file, with sections that fold: General (kind, size and size on disk by `du`, where, created, modified, tags), More Info (a picture's size, and where a download came from: `user.xdg.origin.url`), Name & Extension, Comments (`user.xdg.comment`, shown, not written here; only where the file system keeps such attributes), Open with, Preview (a PNG or JPEG small, or a text file's first 4 KB, read once and never run), and Sharing & Permissions (who may read and write, shown; nothing changes a file's rights). With `[desk] info_full = 1` (Glass) it also has the Mac's **Add Tags…** box under the head, for a file or folder that keeps tags: a press puts the tags in it, parted by commas, to be typed over; `Enter` or a press elsewhere in the window keeps them, `Esc` or the keys going elsewhere leaves them as they were (they then stand there in place of General's row). `[desk] info_tags` is that box's height (0: 21) and `info_tags_corner` its corner (Glass: 30 and square); `info_pale = 1` draws the sections' arrows pale. General ends with **Locked**, ticked where the owner may not write the file (shown only, as it was when the window opened), and More Info of a file says when it was last read ("Accessed"). The Mac's Stationery pad is left out: nothing true stands behind it. `[title_bar] doc_icon`, `doc_gap`: the file's sign before the window's title. It follows a rename and closes when the file is gone. `[desk] info_wide`, `info_x`, `info_y`, `info_line` (the sections' lines as a share of ink; 0: the theme's line). With `[desk] properties_wide` (Skylight: 362) it is instead a Properties dialog in the middle: the tabs General and Details, and OK, Cancel, Apply (`Esc` and `Enter` close it; nothing in it can be changed, so Apply stays pale); the menu's row says "Properties" | `Ctrl+I`, `Alt+Enter` where the look has it |
| Undo, Redo | with everything else (`Ctrl+Z`): back out of the trash or to the old name; a new folder or a copy goes to the trash | `Ctrl+Z`, `Ctrl+Shift+Z` |

A move is one `renameat2` with `RENAME_NOREPLACE`, so it fails where the name is taken. A copy is made by `cp -a`
in a hidden folder (`.omaplane-copy-*`) and takes its name only when all of it is there; one that fails is cleared
away. A desk that ends during a copy leaves that hidden folder behind. Links are moved and copied as links. What
cannot be taken back because a name is in use waits; anything else is forgotten with a notice, and a file that has
since taken the name of the one that was renamed or made is left alone. A theme's file cannot name these actions
(`desktop.file`).

A look may say how their names are drawn, under `[desktop]`; without `name_ink` they stand on plates.

| value | default | |
|---|---|---|
| `name_ink` | none | a colour: the names in it with a soft shadow and no plate; the chosen one in a dim box, its name on a pill of the accent |
| `name_weight`, `name_shadow`, `chosen_share` | 500, 0, 0.25 | the names' weight (300 to 700), the shadow's darkness and the chosen box's, 0 to 1 |
| `chosen_grow`, `name_down`, `name_idle` | -1, 4, none | how far the chosen one's box is larger than its picture (under 0: smaller), how far below the picture the name's first line begins, and the colour of the chosen name's pill while the desk has no keys (none: as with them) |
| `band` | none | the colour of the frame a drag over bare ground draws |
| `rename_ring`, `rename_weight`, `rename_wide`, `rename_lines` | 0, 400, 134, 3 | with a ring, the box a name is typed in is square with a see-through ring, wraps at that width, is that many lines high and then scrolls |
| `rename_chosen_day`, `rename_chosen_night` | the accent, let through | in the ring's box, what lies behind the chosen letters |
| `plate_wide`, `plate_high`, `plate_up` | 0, 0, 0 | over 0: a chosen icon stands on a plate of the names' ink (`chosen_share`) this wide and high, a line more for a name of two, so far over the picture; its name stays on the ground |
| `band_share`, `band_line` | 0.2, 0 | the box of choice: the share of its colour that fills it, and its line's (0: as ever) |
| `enter_opens`, `rename_f2`, `info_alt_enter`, `arrows_move`, `all_ctrl_a` | 0 | 1: `Enter` opens (else it renames), `F2` renames, `Alt+Enter` is Get Info, the arrows move the choice, `Ctrl+A` chooses all. Skylight has all five; `tools/quicklook.sh OUT keys` tries them, and that Glass's `Enter` renames |
| `name_end` | 0 | 1: a name too long for two lines is cut at its end (else in its middle) and a chosen icon's is shown whole, over what is under it |
| `hover_share` | 0 | over 0: the icon under the pointer stands on the chosen one's plate, this share of the names' ink; the pointer is followed only then, and the ink redrawn only when the icon under it changes |
| `plate_edge` | 0 | over 0: the ring of a chosen icon's plate in this share of the names' ink (else the fainter of two shares as shipped) |
| `tip_after` | 0 | over 0: ms a pointer rests on an icon before a plate says when it was made, its size and, of a folder, its first names (read by a program beside the loop; the bar draws it, so it needs a bar with tips). The bin says what it is; an app's starter says nothing |
| `field_line`, `field_day`, `field_night`, `field_corner`, `field_high`, `field_pad` | none, white, `#2b2b2b`, 4, 0, 10 | with a line said (and no `rename_ring`), the box a name is typed in is a plain one: that line, its fill by day and at night, its corner, its height (0: a line of words) and its room beside the name; the chosen words lie on the solid colour of `band` |

The ground's menu is the look's to say whole (`desktop_menu`, "The right-click menu"). What it leaves out must be in a
bar's menu, as Glass has it at the sign. A look's `[search] esc_clears = 1` makes `Esc`
empty the field first.

### Quick Look

`Space` on a chosen icon, "Quick Look" in its menu, or File in the top bar shows the file in a window of the desk's
own. It grows out of the icon and goes back into it (with reduced motion: at once). `Space`, `Esc` or the close key
close it; the arrows, or a press on another icon, show that one instead. "Open with <app>" at the top right starts
the app that opens it, as Open With does. While a name is being typed, `Space` is a letter.
A second round key (`[desk] quick_full`) gives the window what the bar and the dock leave, and back. Left of
"Open with" is a share key where the look has a `share` sign and the computer has Omarchy's
`omarchy-menu-share`, which is handed the file (LocalSend).

| The file | What is shown |
|---|---|
| PNG, JPEG, SVG | the picture, made smaller to fit, never larger (an SVG: at most 512 px square, by the reader of icons, which fetches nothing) |
| text and code | its lines, which the wheel scrolls; of a large file the first 64 KB or 2000 lines, and it says so |
| folder | its icon, how many things are in it, when it was changed |
| PDF | the first page, made by poppler's `pdftoppm` in a box (`bwrap`): it sees that file and the system's programs only, has no network, 10 s and 2 GB; without them as any other file |
| anything else, sound and film too | its icon, name, kind, size and date |

The file is only read, by three threads of its own, so that one on a drive that hangs holds neither the desk nor the
other two; nor does it hold up the desk's end or a restart, which wait half a second for the threads that only read,
once all that is kept is written, and then go without them. A pipe or a device is not opened. Nothing in a file is run or followed. Checked by `tools/quicklook.sh`.

A look's `[desk]` sizes it: `quick_ms`; `quick_share` and `quick_tall` (the most of the screen's width and of the
height the bars leave, %); `quick_least_w`, `quick_least_h`, `quick_inset` (round a picture); `quick_wide`,
`quick_text_high` (0: as its lines), `quick_text_size`, `quick_line` (a text); `quick_card_wide`, `_high`, `_icon`,
`_icon_x`, `_text`, `_name` (a folder, a file not shown). It grows out of its icon slowing down, and goes back with a
soft start and end.

A look can also make it the Mac's, as Glass does: `quick_plate` (the window is one grey plate, this share of the grey
over the wallpaper's colour, with a small grey close key, and no name in the bar over a folder's or unknown file's
card) with `quick_plate_day` and `quick_plate_night` (the grey's level); `quick_corner`; `quick_fixed = 1` (a text
in fixed-width letters, long lines wrapped, in a field); `quick_page_wide = 1` (a landscape PDF page as wide as the
window may be, not only as long as it may be high).

### Widgets on the desktop

A look with `[desk] widgets = 1` (Glass) has widgets on the ground of a flat desktop: over the wallpaper, under every
window. They are Notification Center's own (the same drawings, sizes, colours and readings, from its file), so a look
needs that file too. "Edit Widgets" in the desktop's menu, and the key of that name under Notification Center's cards
(`widgets.edit [on|off]`), take the windows out of the way and put up a pane at the screen's foot with one widget of
each kind. A press on one adds it at the first free place, down the left and then across; each widget then has a
round minus that takes it off, and can be dragged. It comes to rest on a grid of `widget_step` px (90), never over
another. "Done", `Esc` or a press on the empty desktop ends it. Outside editing a widget takes no drag.

- What is there and where is the person's: the line `look.NAME.desktop.widgets = kind@column,row@screen ...` of the
  settings file, kept by look; a look can put none there. Every change is a step of `Ctrl+Z`, and "Restore NAME" drops
  them with the look's other lines. One whose screen is gone is shown on the first.
- The desktop's icons give way to them and come back when they go.
- They are built anew only when what they say or where they are changes: the clock once a minute (or as the clock's
  seconds say), load and memory once a minute; one that a single window covers does not count.
- Each plate is solid, never see-through glass.
- `src/widgets.blood` (the grid, what is kept), `src/widgets_view.blood`; `tools/widgets.sh` tries it all.

### Show the desktop

`Super+D`, "Show the desktop" in the search, or `view.desktop [on|off]`: every window goes out of sight, on every
screen, so that the wallpaper and the desktop's icons are seen and used; again, and they are back as they were, each
in its place and size and order, a maximised one maximised, a minimised one minimised, the keys with the window that
had them. The dock, the tabs, things that stand and groups' trays stay; the console goes with the windows.

- Going to a window (the dock, the search, `Super+arrows`), or an app that starts or opens a window, ends it: all
  come back, that one in front. An app that only marks that it asks for you does not.
- What you change meanwhile (icons moved) stays.
- A window out of sight is not drawn, takes no pointer and no keys, and no key closes it. Nothing of this state is
  kept: a desk that ends like that has lost nothing.
- A look may say how it moves (`[move_desktop]`, `[move_desktop_back]`, see "Movements"; Skylight: off past the edges
  and back); Glass does, as measured on
  the Mac: the windows slide off in 350 ms and back in 450, 12 px of each stay at the screen's edge under a dark frame
  16 wide, and a press on the frame or on one of those strips brings them back. Without the movement they go and come
  at once. Off a flat desktop it takes the windows only, at once. Not on the board, nor from inside a thing.

### Switching with a pane of cards

A look with `[switch] cards = 1` (Skylight) switches when `Alt` is let go of, not at the key: while it is held, a
pane in the middle of the screen shows a live card for each window of the desk, the last used first, with its sign
and title, the chosen one ringed. A card's picture (here, in the snap offer and over the taskbar) is the window
without its title bar, and the card as wide as the window's shape asks. The key above `Tab` again goes on, with `Shift` back, the arrows too. Letting go
goes there (a minimised window comes back), `Esc` or a press beside the pane leaves all as it was, a press on a card
goes to it. The pane comes after `after` ms (150), so that a tap only switches. The cards are Snap Assist's (`[snap]`:
`card_*`, `assist_*`) with a picture `high`, `pad` round them and `gap` between them (0: the snap offer's); more windows than fit a row shrink to `least` of
their size and then wrap into rows; `margin` is left to the screen's edges. The places are `kit.look.Switch.lay`
(`kit/src/snap_tests.blood`), the walk `src/switcher.blood` (`switcher_tests.blood`), the window check
`tools/taskbar.sh`. A bar's key with `click = view.windows` (Skylight's after Start) opens "All windows" and leaves it.

### All windows

Every window of a flat desktop at once, none covering another, as the Mac's Mission Control: `view.windows [on|off]`.

- **Reached** by `Super+E` (nothing of Omarchy's is on it, so no Hyprland line is needed), by `Ctrl+Up` while no app
  has the keys (with one, the key is the app's), by "Show all windows" in the search (also found by "mission control"
  and "overview"), and by "All windows" in the menu of the sign. Off a flat desktop the action is `view.all`.
- **Where they go:** near where they lie, windows of one app near each other. As they are if they cover nothing; else
  pushed apart, and all made smaller by one factor where there is no room. Several screens show their own, all at
  once. A window that fills a screen is among the others. Minimised ones stay in the dock, as on the Mac, but where
  the look shows them (`[overview] minimised = 1`, in even rows only; Skylight, as Windows does): those are cards
  among the others, and a press on one brings its window back. The wallpaper and the dock stay; the top bar goes, and
  the desktop's icons.
- **In even rows** (`[overview] row = H`, Skylight 288): in place of the above, each window is a card as high as the
  others and as wide as its own shape, under a head with its sign and name and without its own title bar, the one
  used last first, the rows centred and at most `H` high. The cards are never faded: they fly from where the windows
  lie and back. The one pointed at or walked to has a close key at its head's end. They are live pictures over a veil of black (`veil`, a
  share) on the desktop, so the windows themselves do not move. A window of the desk's own (Settings) has no picture: its
  card shows its sign. The
  layout is `even_rows` of `src/spread.blood`.
- **Choose:** pointing gives a ring and the window's title in its middle; a press goes there. Arrows and `Enter` too.
  A press beside the windows, `Esc` or the same key: all as before. The dock does what it does, and leaves.
- **Only the drawing moves.** No window is resized or moved, nothing is added to the undo history or kept. A window
  that comes, goes or changes its title meanwhile is taken in.

The look's `[overview]` says: `ms` out and back (none with reduced movement), by the look's curve; `gap` between
windows and `margin` to the screen's edges (16, 24); `names = 1`, every window named at once; `icons = 1`, the
desktop's icons stay; `first = 1`, in even rows the first card has the ring as it opens; `head`, a card's head this high over each window with its sign and name, in place of the pill
(Skylight: 40); `pill`, `ring`, `ring_out` and `dock` as under "Drawn back". The arranging is a pure function
(`src/spread.blood`, `spread_tests.blood`), the view `src/spread_view.blood`, the window check `tools/windows.sh`.

### Desktops

A flat desktop can have up to ten. A desktop is another piece of the same plane: the screens' pieces of desktop *n*
are the first one's moved *n* strides to the right (`space/src/desktops.blood`), so which desktop a window, thing or
the console is on follows from its place, and nothing more is kept about it. The stride is the screens' width, the
widest screen again and 200; when a screen comes or goes, everything moves by the difference with its desktop.

- `desktop.new` ("New desktop" in the search, `Super+Ctrl+D` where nothing else has it), `desktop.go N`,
  `desktop.next`, `.previous`, `desktop.close [N]` (its windows go to the one on its left) and `app.desktop [APP] N`.
- Keys: `Super+Ctrl+F4` closes the one in use; `Ctrl+Left` and `Ctrl+Right` go across while no app has the keys.
  `Super+Ctrl+Left`, `Right` and `D` are Omarchy's and stay Omarchy's; omaplane has them only where they are not bound.
- Going to a window (its icon, the search, a window that asks) goes to its desktop. All screens change together.
  The slide is the look's `[desktops]` (`ms`, `x1 y1 x2 y2`); none with reduced motion.
- **The slide** (`src/desk_slide.blood`) does not cross the stride: the desktop left is drawn close beside the new
  one, `slide_gap` px between the screens' edges (48, chosen), and the view begins that much away. Its windows are
  drawn aside (`Object.off`) and nothing of it is kept; each screen slides its own width. A turn midway goes on from
  what is seen; a press ends it at once. Several desktops away is one step. The wallpaper stands still.
- The plane's file has one more line, `@desktops count N at K stride S left X span W`, which an older omaplane
  passes over. With one desktop there is no line and nothing is other than without desktops.
- **The strip** (`src/strip.blood`, `strip_draw.blood`): All windows shows the desktops, with one too, each a small
  live picture (the wallpaper and the windows there) and its name. A press goes there and leaves the view; a window's
  card dragged onto one moves the window there, onto the one more makes a desktop for it; the key for one more makes
  an empty one and the view stays; the close key of the one pointed at closes it and the view stays. Digits `1` to
  `9` and `Ctrl+Left`, `Right` go to a desktop from there. A card is now chosen as the press is let go of. A move is
  a step that undo takes back; closing a desktop is none.
- The look's `[desktops]` says the strip: `high` (0: none), `rest` (its height with names only until pointed at; 0:
  always grown), `pad` (the pictures' top below the strip's), `tile` (the pictures' height), `gap`, `inset`,
  `ground` (how much of what is under it the strip covers; 0: 0.72), `grow_ms`, and `foot`, `above` (names over the pictures), `new_tile` ("New desktop" as a picture, else a round key
  at the end), `mark` (a bar under the one in use, else a ring), `shut_left`. `bar_here = 1`: the bar's apps are the
  windows of the desktop in use only (Skylight, as Windows; Glass shows all, as the Mac). `peek = 1` (Skylight): while
  the strip points at another desktop, the windows spread below are that one's; off the strip, the one in use again.
  `lone_plain = 1` (Glass): one desktop is "Desktop". `stay = 1` (Glass): `Ctrl+Left`, `Right` go across and stay in
  All windows. The strip's pictures have the desktop's icons (no names) on the screen that has them.
- A new window opens on the desktop in use, also when its start was asked on another. The desktop's icons are on
  every desktop. A switch lets a window in the hand lie down first.
- **Move to**: a window's title menu (Skylight) and the Window menu (Glass) list the desktops, the one it is on
  greyed, and "New desktop" (`app.desktop` with the count makes one for it); the view stays. With one desktop the
  list has that one and the new one. Checked by `tools/menus.sh`. All windows' cards have no menu yet.
- Not yet: names of one's own, 3D things in the strip's pictures. The pictures
  of a desktop not in use are its windows' last frames.
- Checked by `tools/desktops.sh` (with `OMAPLANE_BEFORE=/path/to/an/older/build/desk`, one desktop is compared
  with it to the pixel).

## Drawing: Everyday or Movie

A setting (`/`, "Drawing"; or `--change app.drawing=1`), Everyday as shipped. Movie adds light that bounces between
things: what stands beside a face gives it some of its colour, and one mirror ray puts that hue into faces seen
sideways. It follows the reference's "Full" (issue 8) without its noise and blur. The desk's marks and pictures lie
flat, so that this alone would hardly show. They are therefore taken to glow, which is a choice and not physics: by
day a strong colour tints the faces round it, at night it lights them.

The plane in view is kept as a map seen from above (colour and height, 1792 by 1216, `../engine/src/gpu_movie.blood`), drawn again only
when something but the camera changed or the view leaves it, and each lit pixel looks round in it
(`../engine/shaders/movie.wgsl`). Lamps work with it. Everyday draws nothing of it and keeps no memory for it; Movie takes about
32 MB of the card. The map holds one height a place: under a floating window nothing bounces, and a floating or
slanted window counts as standing on the ground. The things (cube, lamp, weather) are not in it and are not lit by it,
and the shadow of one that moves, or the light when the view turns, stays in it as it was until it is drawn again,
which shows only as a faint tint.

On an RTX 3090 at 1920x1080, shared with other programs, two videos playing and the camera moving (card time a
picture, median / 95th; `--times`):

| | Everyday | Movie |
|---|---|---|
| the desk by day | 2.1 / 2.5 ms | 3.6 / 4.7 ms |
| close to the console, at night | 2.5 / 4.0 ms | 5.5 / 6.8 ms |

## Highlight colour, sidebar size and scroll bars

**Text highlight colour** (Settings, Appearance; held per look): the ground of chosen text in search and other one-line
fields, names being renamed, the text editor, page boxes and the PDF viewer. The terminal keeps its own. Automatic
goes by the accent; eight more as the Mac's. A look states the colours (`[day] NAME_mark` in its colours file); one
that states none paints as before while nothing is chosen.

**Sidebar icon size** (Settings): Small, Medium (the look's own), Large, for the side columns of Settings and Files:
a row, its sign and its letters together. A look may say the steps (`side_grow`, `side_grow_text` for Settings,
`column_grow`, `column_grow_text` for Files; 4 and 2 px where it says none).

**Display Downloads as** (the Downloads key's menu, and Settings; a dock with a stack, as Glass's): Folder (the
folder's picture) or Stack (the picture of the file that came last). The folder is read by Files' readers and watched
by them, so the desk never waits for a drive.

**Show scroll bars** (Settings; holds in every look): Always, or When scrolling: a bar comes with a scroll, stays a
second and fades (`src/scroll_bars.blood`, for apps' boxes, Settings, Files and the search; the search's goes without
the fade). A bar that is not seen is not pressed. There is no Automatic: nothing tells the desk a mouse from a
trackpad.

## A full graphics card

The desk takes about 280 MB of the card at 1920x1080. When the card has no more to give (a model server filled
it), the desk does not end: an app's slab keeps its last picture and says the card is full, a window of another
size keeps the old one, the search draws the plane itself, a cube or lamp is left out; each is asked for again
every 2 s. Only at the start does it end, saying how much it needs. To see it without filling the card:
`OMAPLANE_CARD_FULL=/tmp/full build/desk`, then `touch /tmp/full`, and `rm` it again.

## Files

omaplane has a file window of its own: `files.open`, or the app "Files" (`files.open ~/Documents` for a
folder). The dock's file key and the person's default file manager are as they were. It is a first version.

- **Looks.** `../looks/files/NAME.toml` lays it out, NAME as the look names its settings pages, `plain` otherwise:
  the column and its sections (`column_signs`: line signs in the accent; `pinned`), the toolbar's keys and which are
  drawn as signs (`signs`, `labelled`, `search_wide`), the views (`icons`, `list`, `columns`, `gallery`, `col_wide`), the
  list's columns and what they say (`head_modified`, `head_kind`, `dates_short`, `sizes_kb`, `folder_kind`), where
  the tabs stand (`tabs_title`, `tab_row`, `tab_here`), sizes, colours, whether the window has a title bar, what
  `Enter` does. Glass is laid out as a Mac user expects, Skylight as a Windows user does. The line signs are the
  desk's own (`src/browse_glyphs.blood`), or, by name, glyphs of the icon font: `glyphs = back @f184 cut @f038c`.
- **Capsules and the group key** (Glass: `capsules`, `capsule_high` and its other measures): keys that belong together
  stand on one floating capsule; a row too narrow leaves out what `bar_drop` names. The group key opens Group by, with
  Sort by under it.
- **Signs that are glyphs.** Wherever a look's file draws a sign in strokes (`[signs]` of a settings file, `strokes`
  of a bar's), `@hex` is instead a glyph of the Fluent System Icons (`../looks/icons/fluent/`, whose `codes.txt` names
  the codes): the regular one, filled where the key is the chosen one; `@hex!` filled at rest too.
- **Bookmarks** (`src/browse_marks.blood`; where the look's `[column]` names `bookmark`). The folders of
  `gtk-3.0/bookmarks`, as other file managers list them. "Add to Sidebar" (Skylight: "Pin to Quick access") in a
  folder's menu adds a line; a right press on such a place takes it out. Every other line stays as it was.
- **Tabs** (`src/browse_tabs.blood`). `Ctrl+T` or the `+` opens one (on the home), "Open in New Tab" one on a
  folder, `Ctrl+Tab` and `Ctrl+Shift+Tab` go round, `Ctrl+W` or its `✕` closes one (the last closes the window).
  Each keeps its folder, history, view, order and choice. Skylight's stand in the title bar, Glass's under the
  toolbar from two on. Up to 12. One is dragged along the strip to another place, or out of its window into one
  of its own with all it keeps; `Escape` puts it back.
- **Columns** (`src/browse_cols.blood`, Glass: `Ctrl+3`). A column for each folder from the home (or the top) down,
  and beside the last what the chosen file is. A press on a folder shows it in the next column; the arrows walk
  them. A folder is not dragged from a column view (the press goes into it). A folder that is chosen and not yet gone
  into (chosen in another view, typed to, `Home`, `End`) has what is in it in the next column too.
- **A name that cannot be** (a `/`, `.` or `..`, none, too long, one that is there already) stays in its box on
  `Enter`, and why is said. A press elsewhere gives it up and says why.
- **Several names at once** (`src/rename_many*.blood`). Rename with more than one file chosen (the menus, `F2`, in
  Glass `Enter`) lists every old and new name before anything is done, what changes marked, and beside one that cannot
  be done why: two files with one name, one that is there already, an empty name, a `/`, a name too long, a file that
  went away. While one cannot, nothing is renamed. Glass has a sheet after the Finder's (Replace Text, Add Text before
  or after, Format: name and number, counter or date, an example line), Skylight a window after PowerRename's (search
  and replace; case, whole words, the first or all; name, ending or both; upper, lower, title case; numbering, also as
  `${start=1,padding=3,increment=1}` in the text), drawn over the Files window (`ask_window` of the look's file). One
  set of rules is under both. The ending stays unless it is asked for. No regular expressions (the tree has no small
  safe engine for them). Nothing is written over; names that swap go by way of a free name; if one fails half way,
  those done are put back and it is said. One step of Undo and Redo takes all of them back or none. The names' rules
  (numbering, title case) follow Microsoft PowerToys' PowerRename (MIT, Copyright (c) Microsoft Corporation, read at
  commit b260b185), written anew here (its licence: `LICENSE-PowerToys`). The check: `tools/files-many.sh [OUT [glass|sky|plain]]`.
- **Resize Pictures** (`src/pictures_small*.blood`; in a picture's menu, or `files.do what=resize-pictures`, which
  asks and does nothing by itself), when all the chosen are PNG or JPEG: Small (854 × 480), Medium (1366 × 768),
  Large (1920 × 1080) or a size of one's own (an empty side follows the other); fit, fill (the middle kept) or
  stretch; only smaller (off). A size lying one way is turned for a picture standing the other. A copy is made beside
  each, `NAME (Small).png`, then `NAME (Small) (1).png`, never over a file; "Replace the originals" (off) sends the
  old one to the Trash first and gives the new one its name. JPEG stays JPEG (quality 90), PNG stays PNG. One at a
  time on the hand's thread, said in the strip where a copy is, with its stop; those made stay, and one Undo takes all
  of them back. A picture is read as Quick Look reads one (at most 256 MB and 120 million pixels) and turned as its
  EXIF says; a broken or larger one is said and the rest go on, and so is an animated PNG, which is left as it is
  (16 bits become 8). **The new file keeps what the old one says of the picture** (`src/pictures_keep.blood`): camera,
  date taken, place, captions and colour profile (JPEG: Exif, XMP, IPTC, ICC and the density; PNG: its colour, size,
  text, time and Exif pieces). It is corrected where the pixels changed (the sizes, and in a JPEG "upright"). No old
  small picture is carried: no thumbnail, maker's preview, second picture or extended XMP, so nothing cut away stays
  in the file. A broken piece is left out and the resize goes on. Not carried: a JPEG's comment, a colour profile that
  is grey or CMYK, a PNG's compressed XMP and "Raw profile type" dumps, and any piece not named here. Sizes, modes and
  names are those of Microsoft PowerToys' Image Resizer (MIT, `LICENSE-PowerToys`), written anew here.
- **Keys.** Arrows (`Shift` extends), `Enter` (opens; in Glass renames), `Ctrl+O` or `Ctrl+Down` opens,
  `Backspace`, `Alt+Up` up, `Alt+Left` and `Alt+Right` (or `Ctrl+[` and `Ctrl+]`) back and forward, `F2` rename,
  `Del` (Glass also `Ctrl+Backspace`) to the Trash, `Space` Quick Look, `Ctrl+C X V` copy, cut, paste, `Ctrl+D`
  duplicate, `Ctrl+Shift+C` copy the path, `Ctrl+Shift+N` new folder, `Ctrl+A` all, `Ctrl+H` or `Ctrl+Shift+.`
  hidden files, `Ctrl+1` icons, `Ctrl+2` list, `Ctrl+I` or `Alt+Enter` Get Info, `Ctrl+N` another window,
  `Ctrl+Z` undo, `F5` read again. `Ctrl+Shift+H D O` go to the home, Desktop and Documents. `Ctrl+Shift+G` (Skylight
  also `Ctrl+L`, `Alt+D`, or a press on the path's bed) takes a typed path. `Ctrl+F` (Skylight also `F3`, `Ctrl+E`)
  searches. Typing goes to a name. With nothing chosen `Home` is the first file and `End` the last.
  `files.do what=…` does the same in the window last used.
- **The pointer.** A box drawn over bare ground chooses what it touches (with `Ctrl` or `Shift`, adds). A list
  heading's press sorts; its left edge dragged shares the room with the column beside it (for that window, until
  it is closed). A file's menu has Open With, Open in New Tab (a folder), Compress, an alias, its path and Share
  (with `omarchy-menu-share`).
- **Size.** As any window: its edges, the maximise key (Glass's green one fills the room, not the screen), a double
  click on its bar, `Super+F`, and snapping to the sides.
- **Zip** (`src/desktop_make.blood`, `src/desktop_unpack.blood`). Compress makes `a.txt.zip` of `a.txt` in Glass and
  `a.zip` in Skylight. "Uncompress" (Skylight: "Extract All") unpacks a zip beside it into a new folder named after it,
  never over anything; in Glass a double click on a zip does so too, and an archive of one thing gives that thing, as on
  a Mac. Nothing is written outside the new folder: an entry with `..` or through a link refuses the whole archive, and
  a link that could lead out, a pipe or a device is left out. Refused too: more than 64 GiB or 200,000 files, and one
  behind a password. It is shown as a copy is, stopped by the same key, and one Undo sends it to the Trash.
- **Signs.** Desktop, Documents, Downloads, Pictures, Music and Videos carry the side column's sign on their folder.
- **Folders in place** (`src/browse_tree.blood`; the look's `disclose`, Glass). In the list a folder has a sign that
  opens it where it stands; `Right` opens, `Left` closes or goes to the folder above. Choosing, dragging, renaming,
  sorting and the rest go on in what is open. Several files of open folders are not renamed or resized together, and
  Compress takes files of one folder.
- **Home page** (`src/browse_start.blood`; where the look's `[column]` names `start`, Skylight): a place of its own
  called Home, the pinned folders as tiles (a press goes there, a dragged file is taken) over the recent files, which
  behave as in Recents. The home folder stays a place beside it (`home_called`: "Home folder"). A window still opens
  on the home folder. The bin is called by the look's `bin_called` in the column, the title and the path (Recycle Bin).
- **Icon size and digits** (`src/browse_view.blood`). Four sizes of icons (Glass: Icon Size in the ground's menu;
  Skylight: its View menu), kept per look (`$XDG_STATE_HOME/omaplane/files-icons-*`). Where `Enter` does not rename,
  `Ctrl+Shift+1..8` are Explorer's views (its tiles are icons here, its content a list) and `Ctrl+1..9` go to a tab
  when there are two or more (9: the last).
- **Tags**: a look that offers tags (`[tags]`) shows their dots beside the names here as on the desktop. A file's
  menu ends with a row of them, and the tag key shows the same: one is put on what is chosen, or taken off where all
  have it (`files.do what=tag tag=NAME`), and Undo takes it back. Only the tags' attribute is written. On a row or
  name chosen in the accent each dot has a light ring (`tag_ring`).
- **Gallery** (`src/browse_gallery.blood`; a look that names it in `views`, Glass: `Ctrl+4`). The chosen file large
  with its name, over a strip of small ones the arrows go along, the preview pane beside them. Its pictures are the
  thumbnails (kept 256 px), asked for the large one and for those in sight. Sizes (`gallery_*`) from memory.
- **Recents** (`src/browse_recents.blood`; a place the look's `[column]` names, Glass): what was opened from a Files
  window, the last first, as a list in `$XDG_STATE_HOME/omaplane/files-recent`. A file that is gone drops out. Files
  are not made, pasted or renamed there; the menu has Show in Enclosing Folder.
- **Widths and places by dragging.** The list's column widths are kept for the windows to come
  (`$XDG_STATE_HOME/omaplane/files-columns-finder`, `-explorer`); in the column view the line at a column's right
  widens it, and that folder's column stays so (`files-column-view-finder`, the last 64 folders); a tab is dragged to another place among the tabs.
- **New** (`src/browse_new.blood`; the look's `new_menu`, Skylight): the key asks Folder or Text Document. An empty
  `New Text Document.txt` is made under a name that is free, named at once, and taken back by Undo.
- **A narrow window** without a title bar (Glass under 600 wide) has no side column, and its toolbar starts after the
  window's three keys; what does not fit is left out (`bar_drop`), the folder's name cut short first.
- **Lists that scroll by themselves.** Files held near the head or foot of a list, the icons or the side column scroll
  it, faster the nearer the end, and the wheel scrolls during a drag. A button whose release is not heard (the pointer
  left with it held) ends what it began, so the wheel is not kept from the lists (`buttons_heard`, `src/hands.blood`).
- **Get Info closed** gives the keys back to the window that had them.
- **Dragging** (`src/browse_drag.blood`). The chosen files are dragged onto a folder, a place of the side column (the
  Trash too), a name of the path, the Up key, a column beside the window's own, another Files window or the desktop, and the desktop's icons onto a window. They go over
  a screen's edge as a window does, and the bare ground of every screen is the desktop (the icons stay on the first). Of the dock only its
  Trash takes them; an app's icon does not yet. A drag
  moves; it copies with the look's key (`drag_copy`: `Alt` in Glass, `Ctrl` in Skylight, where `Shift` moves) and to
  another of the column's drives. What takes them is marked (`drop`) and the pointer says copy or no; `Esc` ends it.
  It is one step of Undo. Nothing is dragged to or from another app.
- **What is in the hand** (`src/carried.blood`). A see-through picture follows the pointer until the files are let go,
  over every window, the dock and the bar, and it takes no press. In Glass, as Finder: the file's icon, or its
  thumbnail as the window shows it, with its name, held where it was pressed (a press far along a row of a list holds
  it near the icon), up to three fanned with a red count for several. In Skylight, as Explorer (from memory, not
  measured): a large icon over the pointer with a square count in its middle, and under it, in a solid box, "Move to NAME" or "Copy to
  NAME", nothing where nothing takes it. The desktop's own icons follow the pointer on the desktop and are pictured
  this way over a window, the dock or the bar. The form, sizes, how much is seen and the count's colour are the look's
  files window file (`carried*`).
- **Apps of one file** (`src/file_icons.blood`). A `Name.omaplane` shows the icon it carries, in Files and among the
  desktop's icons; without one, or a broken one, the look's general app icon. Glass and Skylight show the name without
  `.omaplane` (`hide_app_ending` of the look's file), and a rename keeps it. One lying outside `~/Applications` is read
  by the same boxed child as the listing's, off the loop: the desk never opens the file.
- **Search.** `Ctrl+F`, or `Search` in the toolbar, opens a field: what is typed is looked for in the names under the
  window's folder, off the loop, the nearest first. Links and (unless shown) hidden folders are not gone into, and it
  stops at 500 found, 40 000 looked at, 12 deep or 1.5 s. What is found is opened, dragged and trashed as listed files
  are, but not renamed there. `Esc` gives the folder back.
- **Pictures.** Among the icons a picture shows itself, as on the desktop ("Pictures as themselves" above, the same
  thread and caches), 32 at once in a window.
- **A long copy** says in every Files window what is copied, where to and how far (`du` beside the loop), with a key
  that stops it (`files.do what=stop-copy`). What was copied whole stays and Undo takes it back; of the one under way
  nothing is left under its name. A copy made with no Files window open shows nothing, as before.
- **Files are safe.** Renaming, moving and copying never write over a file (a taken name gets another one), "Delete"
  goes to the Trash, and each step is undone as the desktop's own are. Inside the Trash nothing is changed
  (files leave it only by Put Back, Undo or Empty).
- **The bin's window** (`src/browse_bin.blood`). Over the files: Put Back (Skylight: Restore) and Empty, which are in
  the menus too and are `files.do what=put-back` and `empty-bin`. Put Back moves what is chosen to where its note says
  it was, making the folder again if it is gone; where that name is taken, nothing moves and it is said. Undo sends it
  to the bin again. Empty asks first ("deleted for good. This cannot be undone"); the only other delete is the key below.
- **Delete for good** (`src/browse_bin.blood`; the look's `delete_now`: Skylight `Shift+Delete`, Glass
  `Ctrl+Alt+Backspace`, as the Finder's Option+Command+Delete; the plain look none). The chosen files, not by way of
  the Trash, after the same card as Empty's, with the file or the count named and Cancel chosen. Only the key comes to
  it: it is no `files.do`, no button and no menu row, and a `safe` agent connection has no keys. It is refused, whole,
  where a drive is mounted at or inside one of them, in the Trash, in Recents, for the home or what holds it, and for
  a file seen through a link that leads out of the window's folder (a link itself is deleted, never what it leads
  to). What changed or was mounted while the card stood is not deleted. What a card names is its own: with one up on
  two screens, each answers for its own files. Each file is looked at once more when the card is answered, all of them
  before the first goes: one saved anew under a chosen name while a large folder before it is being deleted goes too.
  There is no Undo.
- **The side column** scrolls under the pointer where its places do not all fit (many drives, a low window).
- **Drives** (`src/browse_drives.blood`). Those mounted under `/run/media` and `/mnt` are in the column, and so are
  the drives plugged in and mounted nowhere, in muted ink, by their label or else their size ("250 GB drive"). A
  press mounts one (`udisksctl mount`) and opens it. A drive inside the computer asks for an administrator's password
  in the system's own window: omaplane neither sees nor keeps it. Left out: swap, EFI, boot and recovery partitions,
  members of a raid or of LVM, what udisks is told to ignore, and encrypted containers (they cannot be unlocked
  here yet). They are listed (`lsblk`) when a window opens or reads a folder, so one just plugged in shows at the
  next of those (`F5`). There is no unmount or eject yet. Hidden sessions list none and show no mounted one (`OMAPLANE_FILES_DRIVES`, `OMAPLANE_FILES_MOUNTS`). The
  check: `tools/files-drives.sh [OUT [glass|sky|plain]]`, with made-up drives.
- **A slow drive.** Folders are read on three threads of the window's own, and rename, new folder, move and the
  Trash run on one more, so a folder that does not answer says "Still loading…" and can be left. Copies, undo, Get
  Info and Quick Look still ask a little of the drive on the desk's own loop, as the desktop's icons do.
- **Details key** (Skylight, `details` in `commands`): at the right of the command bar, turns the pane below and is
  lit while it is on.
- **Preview pane** (`src/browse_pane.blood`): View > Show Preview (`Ctrl+Shift+P`, Glass) or Details pane
  (`Alt+Shift+P`, Skylight) shows what is chosen at the right of the icons or the list: picture, name, kind, size,
  date and tags; several by their number and size. Off at first, kept, and left out of a window too narrow for it. Its
  sizes, words and key are `pane_*` of the look's file (`pane = 0`: none).
- **Not yet:** a gallery view, full screen, more than one window from the search, and Open and Save dialogs for other
  programs (the apps of one file have theirs, under "An app's files").

The check: `tools/files-window.sh [OUT [glass|sky|plain]]`, on a made-up home in a hidden session.
Every row of its menus: `tools/files-menus.sh [OUT [glass|sky|plain [1|2|3|4]]]`.

## System Monitor

A window of the desk's own, found in the search as System Monitor, Activity Monitor or Task Manager (`monitor.open`),
in Glass's sign menu and Skylight's taskbar menu, and by `Ctrl+Shift+Esc`.
It lists processes by app (icon, name, windows, sums; unfold for the processes; windows that share a process are one
line, which names them all), the rest under Background, and draws
processor, memory, disk, network and the graphics card over the last minute. Type to search (name or number), press a
heading to sort, arrows move the choice and unfold, `Enter` or a double press goes to the window.

- **The reader** is a program of its own, `omaplane-monitor` (`../monitor`): a line of JSON for each line it is sent,
  every 2 s. It runs only while the window is seen and ends with the desk. It reads `/proc` and `/sys`, and
  `nvidia-smi` at most every 5 s. No command line or environment is read. One that answers nothing for 8 s, or stops,
  is started again after 5 s, and the window says so.
- **Looks** are `looks/monitor/*.toml`: Glass has the tabs in the toolbar and totals in the foot, Skylight a side column
  (Processes, Performance, Details), the others a plain one.
- **Ending** (`Delete`, or the End key; `Shift+Delete` forces) asks first, Cancel chosen. An app with windows is asked to
  close them; End again (while its windows are the ones asked,
  or what it put up in answer) sends SIGTERM, Force SIGKILL, through `pidfd_open` with the start time compared. Only your own
  processes; never omaplane and its programs, what it runs under, Hyprland, systemd or dbus; nor a helper it runs for
  itself (what descends from the desk and belongs to no window or started program, such as a boxed app's runner),
  except what runs in its terminals.
- **Agents** can neither open nor answer that question, and there is no action for it that a look or a bar could name.

Not there yet: programs in omaplane's terminals are listed under "omaplane", apps started outside omaplane under
Background; disk and network by process; Ctrl+Shift+Esc and the menus' entries.

## Viewer

omaplane has a viewer of its own for pictures and PDF documents: one window, "Viewer", that shows one file. A picture opened in the
Files window (double click, `Ctrl+O`, Skylight's `Enter`) or from an icon on the desktop shows there, and so does
`viewer.open file=…` (a whole path, or one from `~/`). The person's default program for pictures is as it was:
"Open in default program" in the Files menu and in the viewer starts it. It is a first version.

- **Pictures.** PNG, JPEG, WebP and BMP. GIF and SVG go on opening in the default program.
- **Looks.** `../looks/viewer/NAME.toml`, NAME as for the Files window: the size, the toolbar's and the foot's keys,
  the keys to the one before and after at the sides, whether it has a title bar, the ground behind the picture, and
  what `Ctrl+0` does. Glass has no title bar, and `Ctrl+0` is actual size; elsewhere `Ctrl+0` fits.
- **Keys.** `Left` and `Right` (`PageUp`, `PageDown`, `Space`), `Home`, `End`: the folder's other pictures, by name
  with numbers by their number, hidden ones left out, stopping at the ends. `Ctrl` `+` and `-` (or `+` and `-`) and
  the wheel zoom, the wheel about the pointer; `Ctrl+0`, `Ctrl+9` fit, `Ctrl+1` actual size; a drag moves a picture
  larger than the window. `Ctrl+R` and `Ctrl+L` turn it, for the view only. `Ctrl+W` closes; `Esc` fits a zoomed
  picture, else closes. `viewer.do what=…` does the same.
- **Editing** (PNG and JPEG; the toolbar's Edit or `Ctrl+E`). Turn left and right (`Ctrl+L`, `Ctrl+R`), flip,
  crop by dragging the frame (free, the picture's own shape, 1:1, 4:3, 16:9), straighten by a slider, and light,
  contrast, saturation and warmth. Compare, or `M`, held, shows the picture as it was. Undo and Redo (`Ctrl+Z`,
  `Ctrl+Shift+Z`) are the edit's own, Reset takes it all back. `Enter` ends the crop, `Esc` ends the crop or cancels.
  "Save a copy" (`Ctrl+S`) writes `NAME (Edited).jpg` beside it, never over a file, and shows it; "Replace" sends the
  old one to the Trash and gives the new one its name. One `Ctrl+Z` in the viewer or in Files takes either back. The
  new file keeps what the old one said of the picture ("Resize Pictures" above). Cancel, closing, or going to another
  picture with edits not saved asks first (quitting omaplane does not). The edit is shown on a copy no larger than the
  window, made on the reading threads; saving does it to the whole picture on the hand's thread. An animated PNG, and
  WebP and BMP, are not edited. In Glass the tools are in the toolbar and the sliders in a panel at the right with the
  save keys under them; in Skylight Crop and Adjust and the save keys are on the bar. The sizes and colours are the
  look's file's (`edit_*`, `crop_*`). From `--do` and agents: `viewer.do what=edit|flip|crop|ratio|straighten|light|
  contrast|saturation|warmth|reset|undo-edit|redo-edit|save|replace|cancel`, with `with=` for a value. The set of
  edits follows [Microsoft's photo editor sample](https://github.com/microsoft/Windows-appsample-photo-editor) (MIT),
  written anew here.
- **Files are safe.** The viewer only reads until Save is pressed. A save never writes over a file, and what it
  replaces goes to the Trash first.
- **Limits.** A file over 128 MB or 120 million pixels is not shown or edited. One longer than 4096 px on a side is made smaller
  for the graphics card, so its actual size is not as sharp as the file. A broken, empty or vanished file says so.
- **Reading** is on two threads of its own, so a drive that hangs holds neither the desk nor the next picture.
- **Safe connections** are refused `viewer.open` and `viewer.do` (so they can neither save nor replace), and a
  look's file may not name them.
- **For other kinds of page.** The window asks only how many pages a file has, how large a page is and for its
  pixels at a scale (`src/viewer_pages.blood`); a picture is one page.
- **PDF documents** open in it from the Files window's menu ("Open in viewer") and by `viewer.open file=…`; a double
  click goes on opening them in the person's default program. The pages lie under each other and scroll; the toolbar
  has the zoom, the fits, the page number (a press on it, then the number and `Enter`) and the box to find in
  (`Ctrl+F`, `Enter` and `Shift+Enter` to the next and the one before). The wheel scrolls, with `Ctrl` it zooms; a
  drag selects text, a double press a word, a third a line, `Ctrl+C` copies. A document with a password asks for it in
  a masked field; it is given to the reader on its standard input and not kept. Scripts, attachments, links and
  actions in a PDF do nothing.
- **A PDF is read only by `omaplane-pdf`** (`../pdf/reader`, its engine taken from
  [sanguina](https://github.com/rafadc/sanguina) by Rafa de Castro, `../pdf/README.md`), in a bubblewrap box: no
  network, no home, no environment, that one file to read, bounds on memory and processor time, gone with the desk.
  The desk checks every answer (`src/pdf_wire.blood`) and keeps the pixels of seven pages at most. Without `bwrap`
  no PDF is read. From `--do` and agents: `viewer.do what=page|find with=…`, `width`, `whole`, `copy`.
- **Not yet in a PDF:** the column of small pages and contents, links, turning a page, notes, forms, printing,
  selecting all, pasting into its boxes.
- **Not yet:** maximise, full screen and snapping of the window, a second window, thumbnails, a slide show, the
  picture shown again after a restart, and noticing that the folder changed while a picture is shown.

The checks: `tools/viewer-window.sh [OUT [glass|sky|plain]]` on made-up pictures, `tools/viewer-edit.sh` (the same
arguments) for editing, and `tools/viewer-pdf.sh` on made-up PDFs, in a hidden session.

## Apps in one file

An app of omaplane's own is one file, `Name.omaplane`, in `~/Applications`. It is listed in the search by its own name
and icon (other files there are left alone), and opens with `omaplane.app file=…` or a double click in the Files
window. It is a first version. A release brings the everyday ones along, in `apps-included/` beside the program
(`tools/package.sh` names them); the person's own copy in `~/Applications`, known by its id, goes before one of those.

- **What is in it.** A zip: `app.toml` (id, name, maker, `abi = 1`, `asks = []`, `["files"]`, `["folder"]` or rights (below), `opens`, `page = true` for an app that shows a page, `[window]`, `[window.BOX]`,
  `[values.NAME]`), `app.wasm`, and possibly `icon.svg` and `looks/LOOK.toml`.
- **Make one.** `tools/pack-app.sh ../apps/NAME [OUT]` builds a folder under `apps/` by itself into
  `OUT/<its name>.omaplane` (default `build/apps`). `apps/counter` is a small sample, `apps/scribble` one with a canvas, `apps/paint` a larger one on it, `apps/markdown` one with a page, `apps/writer` one typed in, `apps/songs` one that reads a folder; `apps/calculator` and `apps/text-editor` larger ones.
- **The program** is Blood compiled to `wasm32-unknown-unknown`, with no imports. It exports `oa_state_size()`,
  `oa_start(state, event, out)` and `oa_event(state, event, out)`: a line of JSON comes in (`start`, `press`, `key`,
  `choose`, `paste`, `resize`, `values`, `tick`, `context`, `menu_row`, `edited`, `text`, `stroke`, `link`, `slide`), and the whole window as JSON goes out (`parts`, `menus`, `title`, `copy`, `state`;
  no `state` or null keeps the last). Key names are the system's (`Return`, `BackSpace`, `Escape`, the arrows, else
  the character), with `mods` a list of `ctrl`, `shift`, `alt`.
- **The person's region.** `start` says `"locale":{"decimal", "group", "offset", "region", "short_date",
  "month_first", "hours", "week_starts"}`: the marks of numbers; `offset`, the minutes the clock is ahead of UTC;
  `region` (`en_US`; by `LC_ALL`, `LC_TIME` or `LANG`, "" for none); `short_date`, how it writes a date in numbers
  (`M/d/yyyy`, `dd/MM/yyyy`, …); `month_first` (true: "December 30", else "30 December"); `hours`, 12 or 24 (the
  person's setting, else the region's); `week_starts`, `sunday` or `monday` (Settings). When any of it changes while
  the app runs (the clock's settings, summer time) it hears `{"locale":{…}}`, the same object. Fields are only ever
  added: an app takes what it knows and leaves the rest. (An app with an interface of its own, `ui = "own"`, is not told.)
- **Keys over keys.** Where parts of an app's window that take a press lie one over another, the one listed last is
  on top: it is drawn over the others, and it takes the press and the pointer. A canvas `under` the ink gives way.
- **Limits an app meets.** What it keeps (`state` in an answer): 64 KB. A window: 256 parts. The app's own state
  struct (`oa_state_size`): 64 KB.
- **The runner** (`../runner`, a program of its own beside the desk) runs one app with Wasmtime 48 LTS, which
  `../runner/fetch.sh` fetches, pinned by SHA-256, into `~/.cache/omaplane-wasmtime`. `tools/build.sh` builds it; a
  desk without it starts as ever and says of an app that it cannot be run here. It adds about 14 MB.
- **The box.** An app is a stranger's code. Each window has a runner of its own in `bwrap`: no network, no home, no
  environment; memory 64 MB, fuel for each call, answers of at most 400 KB (3 MB of an app with `page = true`; the
  runner is told with a second argument) and 256 parts, 10 s to answer. An app answers only what it is sent, one
  answer to each event (a `timer` it asks for brings a `tick` at the soonest 0.1 s later; `text` and `fonts` asks bring
  an event at once). An answer that takes the desk over 15 ms to read is followed by a rest of four times that in
  which the app is not read, so no app holds the desk more than a fifth of the time. Every
  answer is read strictly, nothing in it becomes an action, a path, a command or markup, and `copy` counts only in
  the answer to a press or a key. Safe connections are refused `omaplane.app`, and a look's file may not name it.
- **Looks.** With no file at all an app is drawn with the look's own keys, colours and type, by day and night. A
  look file holds values only:
  - `[app]`: the app's own `[values.*]`.
  - `[window]`: `width`, `height` (the whole window, its title bar counted), `min_width`, `min_height`, `resizable`,
    `maximize` (`false`: it is resized, but never fills the screen, a half or a tile),
    `radius`, `title` (`merged`: no bar), `keys = [x, y]` (where the first window key lies with no bar).
  - `[window.BOX]`: `width`, `height`, `add_width`, while box BOX shows.
  - `[box.BOX]` (`root` is the window): `gap`, `margin`, `row_height` (also of one part: `[box.ID]`), `width`,
    `width_share` (of the window, as `0.43`), `max_width`, `from`, `radius`, `in_title = true` (in the row of the
    window's keys, with a merged title), `more = true` (a row box too narrow for its boxes puts the last ones behind
    ">>"), `lines = true` (a hairline between its parts, as a card of rows has), `pop = [w, h]` (not of a box: the
    menu of that id, or a sheet, opens as a popover of that room, its rows laid out by `[place.ID]`), `scroll = true`
    (a column moved by the wheel in the room left to it, cut at its edges, with a bar in its right margin when there is
    more; a slider or switch shows only whole), `float = true` (a box in a column that takes no room of it and lies
    over what follows, at the right, `width` wide; its ground is the role `popup`'s).
  - `[place.BOX]`: `ID = [col, row, wide, high]`, `hide`.
  - `[role.NAME]`: `shape`, `radius`, `size`, `weight`, `align`, `inset` (of words; a box's ground stands in by it), `high` (a lower ground in the middle of its room), `shadow` (a soft
    one round a box or a canvas), `mark` (`arrows`: a pop-up key, whose list opens with the chosen row over it;
    `none`: no ▾; `sign`: a key's sign beside its words), `sheet` (a box shown over the window, the rest dimmed and not
    pressed), `under` (a canvas drawn under the window's words and keys, up to its top where it has no title bar;
    not in a maximised window, where it lies over them), `moves` (words, a box or a canvas the window is moved by, as by
    a title bar; in a merged title every such part is, unless it opens a menu), `shadow` on words: a shade behind them.
  - `[day]`, `[night]`: `ground`; `[day.role.NAME]`: `fill`, `hover`, `pressed`, `on`, `chosen`, `words`, `border`,
    `border_top`, `border_bottom` (without a `border`: a hairline along that edge).

  Files, the first winning: `~/.config/omaplane/looks/apps/ID/LOOK.toml`, `looks/apps/ID/LOOK.toml` beside the
  shipped looks, the app's own `looks/LOOK.toml`; LOOK is `glass`, `skylight`, …, else `plain`. A wrong value is
  said on the terminal and left out. What a file places outside the window is cut at its edge.
- **The app's own menus.** An answer may carry `menus`, a list that knows no look: `[{id, title, rows: [{id, words,
  key, on, tick, group, rows}]}]`, given whole when it changed (left out: as they were; `[]`: none). `file`, `edit`,
  `view` and `go` join the titles of those names (the desk's Close Window, Copy and Paste stay, the app's rows in groups
  of their own); a menu of another id needs a `title` and stands before Window (`window` and `help` are not to be had).
  `on` false: pale; `tick`: marked; a new `group`: a line; `rows`: one level under. `key` is only shown (the app hears
  its keys itself): `Ctrl+`, `Alt+`, `Shift+` in this order, then `A`..`Z`, `0`..`9`, `+ - = , . / ?`, `F1`..`F12`,
  `Enter`, `Esc`, `Del`, `Backspace`, `Space`, `Tab`, the arrows (`Left`, …), `Home`, `End`, `PageUp`, `PageDown`. At
  most 8 menus, 32 rows in one list, 128 in all, 64 letters of words and 24 of a title; ids as part ids, no row's
  twice. What is wrong is left out and said on the terminal. Choosing a row, or `app.menu_row id=ID`, sends
  `{"menu_row":{"id":…}}`. Where they show is the look's: titles of its top bar (`window_menu`, "Menus"), and with
  `[title_bar] menu_sign = 1` in its settings file a sign of three lines in the window's title bar that opens them in
  one list, unless `app.toml` says `menus_shown = true` (the app shows their rows itself, as the calculator does).
- **A box of text** (`"kind":"edit"`, one in a window; `apps/text-editor`). The desk holds the text and does what
  one does to it: writing, caret and choice by keys (with `shift` and `ctrl`) and pointer (twice a word, three times
  the line), wheel, undo and redo, cut, copy, paste of any length, `Tab`, and the Edit menu's Undo, Redo, Cut, Copy,
  Paste and Select All (also by the right button). The app never gets the clipboard. The box takes the keys when no
  field of the app's does; what it has no use for (`Ctrl+F`, `Escape`) the app hears as ever. Text is drawn in the
  fixed-width family, or in the part's `family`; at most 2 MB, and what would not fit is not added, which the box says.
  - The part: `id`, `role`, `wrap` (true), `size` (14), `family` (an installed font's family; none: fixed-width), and `set: {text, serial}`. With a
    family a column is a figure's width and each letter is measured, so that the caret, clicks and line breaks stand
    where the letters are; drawing is by word. A new `serial` replaces the text;
    the same one, also after the app or the desk starts again, leaves what was written since.
  - What the app hears, at most four times a second: `{"edited":{"id","bytes","line","column","selected","chars",
    "words","differs"}}`, `differs` from the text that was set, and `found` (true or false) after a search. While a
    search marks its places also `match` (the chosen one's number, from 1; 0: none of them), `matches` (counted to
    10,000) and `more` (there are more than that).
  - What it asks, in `asks`: `{"find":{"id","text","back","with","all"}}` (choose the next or the former place, going
    round at the ends, capital or small letters alike; with `with` replace the chosen one, or `all` as one step of
    Undo). It may also say `case`, `word` (whole words), `mark` (every place is marked and counted until a search
    without it; `text` "" takes the marks away) and `stay` (begin where the choice begins, for a search as one
    types). The marks' colours are the part's role's `found` and `found_now` by day and night. Then
    `{"chosen":{"id"}}` (answered by `{"chosen":{"id","value"}}`: the chosen words, "" for none, several lines or over
    400 letters), `{"text":{"id"}}` (answered by
    `{"text":{"id","value"}}`, or `{"text":{"id","long":true}}` for one over 500 KB as JSON: never a part of it), and
    `{"focus":{"id"}}` (a field's id: it has the keys, and with `all` its words are chosen, so that typing takes their
    place; the box's: the box). A `field` with `"escape":true` tells the app of `Escape` as it is left. And `{"fonts":{"find"}}`, answered by
    `{"fonts":{"names"}}`: at most eight installed families (`fc-list`, scalable ones) with `find` in their name.
  - The text lies in `~/.local/state/omaplane/apps/ID.text`, written half a second after the last change, at the
    latest after two, and when the window or the desk closes. Agents are not told it by `see`. No copy is kept of a
    file's text that has no changes.
  - **Whose it is:** an id is the app's own claim, so what is kept under it (this text, `ID.state`) is tied to the
    app's path too, noted in `apps/ID.home`. Another app with the id keeps its own (`ID@HASH`). An id noted for no one,
    or for an app that is gone, is taken over by one in `~/Applications`, or by any while nothing is kept. Two apps
    with one id are not open at once.
- **Asking later** (`ask_later = true` in `app.toml`, beside `asks` with `net`, `local` or `sound`): the desk does not
  put the question when the window opens. The app asks for it with `{"rights":{"ask":true}}` in `asks`, in the answer
  to a press or a key, when what needs it is turned on, and hears `{"rights":…}` once it is answered.
- **The wallpaper's run and the net.** An app that is the wallpaper and may use the net has `rights` in its `start`, may
  `fetch` (nothing else) from the answers to `wallpaper` lines, and hears `fetched` and `rights` between pictures. A
  `state` it answers with is kept; a window of it then hears `{"wallpaper_kept":{"state":…}}` and keeps it with its own
  choices (`apps/ebb`: the weather follows with the window closed).
- **An app's files** (`asks = ["files"]`). The app asks, the person chooses in omaplane's own chooser (the Files
  window in another dress), and that choice is the leave for that one file. The app is told a handle and the file's
  name, never a path, and reaches no other file or folder.
  - Asks: `{"file":{"do","handle","types","name"}}`, `do` one of `new`, `open` (`types`: the endings offered),
    `save` (the file of `handle`, or with none the one this window was given last; without a file it is `save_as`),
    `save_as` (`name`: offered) and `reload` (an app with no box: the file of `handle` is read again, with no chooser;
    it is heard of as `opened` with the same handle; not when its name leads elsewhere by now). Files are not
    watched, so an app that reads one offers this itself. `{"file":{"do":"edited","on":true,"name","types"}}` says there
    are unsaved changes (for an app with no box of text; the box knows of its own), with the name and endings a save is
    offered when the desk itself asks for one, as from the question at closing. `{"file":{"do":"drop","handle"}}` lets a
    handle go, as of a file the app could not read, so that no later save reaches it. Only an answer to a press, a key
    or a menu row may ask for a chooser or a write.
  - Events: `{"file":{"opened":{"id","handle","name","bytes"}}}`, `{"file":{"saved":{…}}}`, `{"file":{"new":{"id"}}}`,
    `{"file":{"cancelled":{}}}`, `{"file":{"failed":{"why"}}}`. A handle is the app's alone, made by the desk, and
    dies with the window; none is kept over a restart of the desk. An app with no box also loses its handles when it
    starts again. A window holds 16 at the most, and its oldest goes.
  - While a window's chooser is up it takes no keys, paste or Edit rows, so nothing typed is lost under the file
    chosen. The chooser has none of the Files window's menus, and changes nothing but by New Folder. A file opened or
    dropped on a busy window waits for it.
  - **Text** goes straight into and out of the box of text: UTF-8 only (anything else is refused, never saved
    damaged), at most 2 MB, line ends and a byte order mark as they were.
  - **Bytes** (an app with no box) go to and from the app's memory through the runner, not as JSON, at most 16 MB.
    The app exports `oa_data_in(state, bytes)`, called before `opened`, and `oa_data_out(state, room) -> n`, called
    after `{"file":{"write":{"handle","name"}}}`. Between desk and runner each is a line `#data N` and N bytes; `#take`
    asks for them. `tools/bytes-app` is a sample, `tools/app-bytes.sh` its check without a window.
  - **Writing** is the desk's: a new file beside the old one, flushed, then put in its place with the old one's
    rights and tags. A full disk, a missing or read-only folder or a read-only file leaves the old one whole and says
    so. A file changed by another since it was read or written, and one in the way of a new name, is asked about.
    Only regular files; through a link the file behind it is written only if the person chose that link, and the
    place is the one the name led to when it was chosen. Putting a new file in place ends hard links to the old one
    and may change its owner. A new name is held only once it is written, and an app that stops while saving is said
    to have saved nothing. On the question about a changed file `Enter` is Cancel.
  - **Closing** a window with unsaved changes of a file asks: Save, Don't Save, Cancel. Text with no file is kept as
    ever, and asked about only where it would be replaced.
  - **Open With** in the Files window and on the desktop offers the apps whose `opens` has the file's ending, and a
    file dragged onto such an app's window is given to it. The person's default apps are not changed.
  - **A double click** in the Files window on a `.md` or `.markdown` file gives it to the first app in the person's
    Applications that says `page = true` and opens that ending: the Markdown viewer. The text editor has it under Open
    With. To have the default program on a double click again, take the viewer out of `~/Applications`; for one file,
    "Open in default program". Other files, and icons on the desktop, open as ever.
  - **Agents:** a `safe` connection has no hand and is refused `app.menu_row`, `files.do` and `desktop.file`, so it
    cannot answer the chooser or a question, nor hand a file to an app; `see` shows no file's content.
  - The checks: `tools/files-app.sh [OUT [glass|sky|plain]]`. The full disk is tried by a unit test that needs a
    small file system of its own:
    `bwrap --dev-bind / / --size 65536 --tmpfs DIR --setenv OMAPLANE_FULL_DISK DIR BLOOD test --release -k "full disk"`.
- **A long list** (`"count"` on a `list`; `apps/songs`). The app says how many rows there are and gives only those
  about what is seen, each with `n`, its place. The desk scrolls through all of them and, when what is seen is not
  given, says `{"view":{"id","from","rows"}}`, once for each view. `{"show":{"id","row"}}` among the asks puts a row
  at the top. At most 200 000 rows, and 256 parts in the window as ever.
- **A canvas** (`"kind":"canvas"`, one in a window; `apps/scribble`): pixels the app drew itself, and the pointer in
  them.
  - The part: `id`, `w` and `h` (1 to 4096 each), `zoom` (screen pixels to one of the canvas, 1), `x`, `y` (the canvas
    place at the part's upper left corner, 0). It takes the room left, as a list does. A canvas smaller than that lies
    in its middle; a larger one shows from `x`, `y`. At 2, 3, 4… times its pixels stay sharp.
  - Painting: an answer says `"paint":{"id","w","h","rect":[x,y,w,h]}`, and the runner then calls the optional export
    `oa_paint(state, x, y, w, h, out)` (in Blood `mut out: [u8]`), in bands of about 1 MB, before the answer goes on.
    `out` takes the band's rows as RGBA, alpha not multiplied in. Only what was said painted is read, so a canvas
    new or of a new size is painted whole.
  - The pointer: `{"stroke":{"id","phase":"down|move|up|cancel","points":[[x,y,pressure],…],"button":"left|right",
    "mods"}}`, in canvas places, which may lie outside the canvas. One message is under way at a time and the points
    that come meanwhile go in the next. Every `down` is followed by one `up` or `cancel` (`Escape`): `up` also when
    the window loses the pointer, the canvas goes or changes size, or the window closes (the app then has 2 s to
    answer and have its `state` kept; not when omaplane ends).
  - A rectangle outside, a size past the limits or a `paint` with no `oa_paint` stops the app. The pixels go through a
    sealed file in memory that the desk makes; the runner has it as descriptor 3, the desk reads it and never maps it.

```
{"parts":[{"id":"c","kind":"canvas","w":320,"h":200,"zoom":2}],"paint":{"id":"c","w":320,"h":200,"rect":[0,0,320,200]}}
```

- **A slider** (`"kind":"slider"`, `apps/ebb`): `value`, `min`, `max` (whole numbers, 0 to 100 unless said),
  `steps` (0 to 64 places it is marked at and stops on), `low` and `high` (a sign at each end, as a key's), `words`
  (its value as the app says it) and `enabled`. It is drawn as the settings window's, and sends
  `{"slide":{"id","value"}}` while it is dragged (its role's colours by day and night: `knob`, as `white`, `way`
  gone and `rest`), the next one when the app has answered. A `switch` is drawn as the
  settings window's too, where the look gives that a size.
- **A colour of the app's own.** A `key` may say `"swatch":"#rrggbb"`: a well of paint, drawn in that colour in every
  look, with the theme's `border` and, when `on` or `chosen`, a ring of the ink (`apps/paint`). With the theme's
  `shape = "round"` it is a circle in the middle of its room.
- **A key's sign.** A `key` may say `"sign":[{"line":[x1,y1,x2,y2]},{"fill":[x,y,w,h]}]`: a small drawing in place of
  its words, in a box of 32 by 32 with whole numbers, drawn in the ink of the key; a `fill` is a solid piece with
  rounded corners. At most 48 strokes; a sign with anything wrong in it is none, and the words stand. The words stay
  the key's name: on a tag under the pointer, and for agents.
- **A page** (`"kind":"page"`, one in a window; `apps/markdown`): formatted text that the desk lays out in the look's
  letters, wraps to the part's width, scrolls (wheel, touchpad, the bar, arrows, `PageUp`, `PageDown`, `space`,
  `Home`, `End`), chooses (a drag; twice a word, three times the block, or a line of code or of a table; `Ctrl+A`) and
  copies (`Ctrl+C`, the Edit menu, the right button). Help pages and documents are meant for it.
  - The part: `id`, `role`, and `blocks`, a flat list. Blocks given replace the page's; the part given without them
    keeps it. New blocks are shown from the place the old ones were: an app with another text asks to `show` its first
    block (which then needs an `id`).
  - A block: `{"runs":…}` is a paragraph; `h` 1 to 6 makes it a heading. `list` 1 to 8 sets it in so far, with
    `mark` before it (`•`, `3.`; `☐` and `☑` are drawn as boxes); `quote` 1 to 4 gives it bars. `id` is a name to
    be shown by. `{"k":"code","text":…}` keeps its lines, `{"k":"rule"}` is a line across, `{"k":"table",
    "align":"lcr","rows":[[cell,…],…]}` a table whose first row is its head.
  - Runs (a cell too) are words, or a list of words and `{"t","b","i","s","c","a"}`: bold, italic, struck, code, and
    a link's id. A link pressed sends `{"link":{"id":…,"link":…}}`; the desk opens nothing by itself.
  - `asks`: `{"show":{"id":…,"block":…}}` puts that block at the top.
  - The app says `page = true` in `app.toml`, else its answers stop at 400 KB.
  - At most 20000 blocks, 100000 runs, 1.5 MB of letters and 64 KB in one block; a table 24 columns and 2000 cells.
    More, or anything else that is wrong, stops the app. Control letters and those that turn a line are left out.
  - Only what is seen is laid out, so a long page opens as a short one does; the bar counts blocks, not pixels.
    No agent is told its words by `see`.
  - A look's values: `[page]` `size`, `code_size`, `h1`…`h6`, `line` (a row's height in hundredths), `gap`, `margin`,
    `indent`, `width` (the widest the text is set); `[day.page]`, `[night.page]` `fill`, `words`, `heading`, `muted`,
    `link`, `code_fill`, `code_words`, `line`, `select`. Without any, the look's own colours.
- **A page that is typed in** (`"edit":true` on a `page`; `apps/writer`). `app.toml` also has `edit_page` in `asks`,
  so that an older desk says it needs a newer omaplane. The desk has the caret, what is chosen, the keys and the
  clipboard; **the app holds the text** and answers each change.
  - The desk says `{"change":{"id","from":[block,byte],"to":[block,byte],"text":"…"}}`: what is typed, pasted, cut or
    taken back. Enter is `"\n"`, Tab `"\t"`; Backspace at the very start is from `[0,0]` to `[0,0]` with no words. A
    paste over 100000 bytes is `{"change":{"id","long":true}}`. `{"caret":{"id","anchor":[…],"caret":[…]}}` says what is
    chosen when that changed, before anything else that follows from it.
  - Keys pressed before the answer is there wait, and are done in order after it, so nothing is typed into old text.
  - The app answers with `"splice":{"from":N,"gone":M,"blocks":[…]}` (only the blocks that changed) and
    `"caret":[block,byte]` (`"anchor"` too where something is chosen). `blocks` still gives the page anew.
  - A block of such a page keeps every byte's place (a tab or a control letter shows as spaces), and may have `z` (the
    letters' height, 6 to 96) and `align` `"c"` or `"r"`; a run `u` (underline), `z` and `k` (`"#rrggbb"`). Bytes are of
    the block's words, its runs one after another. A table's cells are shown, not typed in.
  - `Ctrl` keys other than `C`, `X`, `V`, `A`, the arrows, `Home`, `End`, `Backspace` and `Delete` go to the app.
  - A look's values: `[page]` `pad` (the sheet's room at each side) with `[day.page]` `paper` draws a sheet on the
    ground; `caret` is the caret's colour.
  - `--stats` ends a page with `caret B.AT from B.AT`; `--times` prints how long after a key the page showed it.
  - The check: `tools/writer-app.sh [OUT [glass|sky|plain]]`.
- **A colour off the screen.** `{"pick_colour":{}}` in `asks` brings the colour picker's loupe (Colour picker, above),
  and only in the answer to a press or a key in the app's window. The app is then told
  `{"colour_picked":{"colour":"#1E90FF"}}`, the one colour the person pressed on, or `{"colour_picked":{}}` when they
  left it: never the picture, the place or anything else of the screen. An ask while another picture or pick is under
  way, or a password field is up, is told nothing, and so is an app that was closed or started anew meanwhile. No line
  in `app.toml` is needed: the person's press on the screen is the leave. The answer to `colour_picked` counts as no
  press, so it can ask for no second colour, copy nothing and set nothing. `tools/pick-app` is the sample.
- **An app's wallpaper** (`wallpaper = true` in `app.toml`; `apps/ebb`). The app may ask to be the ground's picture,
  `{"wallpaper":{"on":true}}` in `asks`, and only the answer to a press or a key counts: no app sets itself and no
  look can name one. The window is told `{"wallpaper_is":{"on":…}}`.
  - It then runs a second time with no window, in a runner and a box of its own as ever, and goes on when the window
    is closed. It gets `start` (with what the app kept; the answer's parts are dropped), then
    `{"wallpaper":{"w":240,"h":135,"ms":N,…}}`, `ms` the time gone by, and `state` when the window's app kept another.
    Both runs hear the time in `start`, and the wallpaper's with each picture: `now_ms` (UTC, since 1970),
    `locale.offset` (the minutes the clock is ahead of UTC) and `still` (reduced motion). `OMAPLANE_TIME=HH:MM` says
    today at that time instead, standing still (the checks; the clock on the wallpaper goes by it too).
    It answers with `paint` of a canvas `wallpaper` of that size, whole, and `oa_paint` paints it. A `timer` ask says
    when the next picture is worth asking; with no `paint` the last one stays.
  - An answer with no window may also say `"weather":{"kind":…,"amount":0..100,"wind":-100..100,"thunder":…}`,
    `kind` one of `none rain snow wetsnow pellets petals maple oak birch ginkgo willow dust`: it falls over the
    picture while the app is the wallpaper (the desk draws it, as `OMAPLANE_SKY=KIND:AMOUNT:WIND:thunder` does;
    `--stats` ends `sky KIND AMOUNT wind W thunder B`). `wind` (left below 0) and `thunder` may be left out. What is
    newly chosen comes in, and the old goes out, over some seconds.
  - `"paused":true`: the app's picture is paused, and what falls is held where it is, to go on from there (an app
    that asks for no picture for 40 s is held the same way). The film grain stands too.
  - `"clock":true`: the desk draws a small clock at the bottom left, over the dock or taskbar and under the windows,
    in the look's type, by 12 or 24 hours as the person's settings say, anew once a minute.
  - And `"grain":0..100`: film grain over the picture, by the pixels of the screen (an app's own would be stretched
    with its small picture into blotches). It is the last draw of the weather's pass (`weather.wgsl`: `grain_over`),
    new in every picture of the film: 24 a second, 8 on a battery. It stands with reduced motion, and while the app's
    picture stands. The desk itself is not drawn anew for it; glass shows the ground behind it without grain.
  - At most 12 pictures a second, and fewer the slower it moves: the next waits by how far the last was from the
    one before (a step of about 4 levels of 255 is aimed at), 5 a second at the least. On a battery
    (`wallpaper.battery`, "On battery": Slower, As plugged in, Rest) at most 8, with steps of about 6; Rest keeps it
    still but for a change of what was chosen. Ebb's largest step at Medium is 10 levels at 12 a second, 15 at 8, 19 at
    6 (Slow: 4, 6, 8; Fast: 24, 35, 45).
  - The words over the ground (top bar, desktop names) are made readable from the wallpaper's picture; the desk
    looks again when the picture has changed much (the day going by), not at every picture.
  - A picture after the first rebuilds nothing: the views that show their ground are drawn again from what they kept
    (the ground and the panes' blur anew on the card), and the card writes the picture over the one it has. None while no screen shows the wallpaper (a maximised or full-screen window over
    each, with other windows over it or not; another program over omaplane; screens asleep); with reduced motion only a still one.
  - It lies over the wallpaper as a picture that fills the screen, dithered at full size. One that ends, hangs or
    answers wrongly leaves its last picture, or the wallpaper there was if it had none.
  - It comes back after a restart. It stays through a change of look, whatever wallpaper that look has. Turned off, or with another wallpaper
    chosen, the setting's own is shown again. The choice is kept in `~/.local/state/omaplane/apps/wallpaper`.
  - The checks: `tools/ebb-app.sh [OUT [glass|sky|plain [2 [measure]]]]`, and `tools/ebb-weather.sh [OUT [glass|sky|plain]]`
    for real weather, against a made-up service on this computer.
- **An app's sign in the bar** (`apps/ebb`). Any app may say one; none has to. An answer may carry
  `"bar":{"sign":[…],"parts":[…]}`: the sign drawn as a key's, and the parts of a small panel.
  - Off at first. The person turns it on in the app's menu ("Show in Menu Bar", in the words of the look), and off
    there or by the sign's right button. Settings has "Signs of apps" with the other things on the HUD: Never takes
    all of them away. The choice is kept in `~/.local/state/omaplane/apps/bar`.
  - It stands where the bar's `signs` piece says (Glass: the top bar, the panel under it; Skylight: by the clock,
    the panel over it; a look without that piece shows none). The piece's `panel_wide` and `panel_pad` size the panel.
  - It is there while the app has a window or is the wallpaper. The desk adds the panel's last key, "Open NAME".
  - Parts: `box`, `key` (a `sign`, a `swatch`), `words`, `switch`, `slider`, `tabs` and `row`, 48 at most, drawn with
    the app's look, at most 480 high; what does not fit is left out. Anything else wrong and there is no sign.
  - What is pressed comes back as `press`, `choose` or `slide` with `"bar":true`, to the window's run, or with no
    window to the wallpaper's, whose answer is read for `bar` and `state` alone. Such an answer counts as no press:
    it can copy nothing, ask for no file and set no wallpaper. A run says `bar` again, whole, when it changes (also
    in its answer to a `wallpaper` line that told it a new `state`).
  - A sign is drawn again only when it changes, never with the wallpaper's pictures.

  **The weather.** Nothing vanishes from one picture to the next: what is there dries, runs off the edge or falls
  out, also when the amount is lowered or the kind changes (reduced motion clears it at once). There is one wind, a
  slowly turning part with gusts at random, which pushes the drops and carries the snow; petals, leaves and dust have
  an air of their own, after the same wind.
  - *Rain* is a small simulation of a pane in each window (`src/sky_water.blood`), in steps of 1/40 s, at most 1200
    drops and 900 pieces of trail. A drop stands until its weight and the wind beat the grip of its edge, which
    differs from drop to drop and from place to place on the glass; then it slides, faster when heavier, takes in
    what it meets, leaves beads and a trail that breaks up, and stops when it has lost enough. Drops that touch
    flow into one, keeping their water. New rain lands slanted in the wind, more on the side it comes from. Small
    drops dry slowly. While the window is covered the pane stands still.
  - *Snow, wet snow and ice pellets* keep no state: each flake is found from its number and the time, by one row of
    a table in `engine/shaders/weather.wgsl` (size, speed, sway, turning, how the wind takes it, shape, colour). Far
    ones are smaller and slower, near ones soft. The weather has a clock of its own that stands in a pause, so that
    nothing jumps when it goes on.
  - *Petals, leaves and dust* are bodies with a state (`src/sky_fall.blood`), each window its own, at most 400, in
    steps of 1/60 s with the picture between two of them. A petal or leaf is a stiff plate in three dimensions: its
    weight, the lift of its speed and of its turning, drag by the angle at which the air meets it, the air it carries,
    a weight toward the stalk and a small twist. So it glides, stalls and slips back, or turns over and drifts off,
    now and then spinning about the upright, as its width and mass a square metre say (the dimensionless moment of
    inertia of the papers below: a maple 0.6, a willow 2.7), and it is seen as it is turned, from a little above. The
    flat plate of the papers, let go in this code, flutters at 1.1 and tumbles at 1.4 as theirs does. The screen
    stands for 1.8 m at the nearest leaves and three times that at the farthest; leaves fall at 0.4 to 0.7 m/s in
    still air, petals slower, and all of time is slowed by 0.55, as real speeds look hurried on a wallpaper. The air
    (`src/sky_air.blood`) differs by place and time: the sky's wind, eddies without sources carried along by it, and
    gusts that run across the screen, lift what they meet and let it go. Motes go with that air. A new kind or more
    of one comes in from above; of fewer, those that fell out do not come again. Another leaf is a row of `plate_of`
    and of the card's table.
  - What the bodies cost the processor, 200 of them, a picture of 24 a second: about 0.15 ms for maple leaves and at
    most 0.27 ms for the small and the narrow ones (petals, birch, willow), 0.05 ms for motes. The card takes as
    long as for the petals and leaves before.
  - Petals and leaves, after: A. Andersen, U. Pesavento and Z. J. Wang, *Analysis of transitions between fluttering,
    tumbling and steady descent of falling cards* (the equations and numbers used) and *Unsteady aerodynamics of
    fluttering and tumbling plates*, both J. Fluid Mech. 541, 2005; U. Pesavento and Z. J. Wang, *Falling paper*,
    Phys. Rev. Lett. 93, 2004. Through them: Y. Tanabe and K. Kaneko, PRL 73, 1994; A. Belmonte, H. Eisenberg and
    E. Moses, PRL 81, 1998; S. Field and others, *Chaotic dynamics of falling disks*, Nature 388, 1997. The eddies:
    R. Bridson, J. Hourihan and M. Nordenstam, *Curl-noise for procedural fluid flow*, SIGGRAPH 2007.
  - The ideas, no code: K.-C. Chen, P.-S. Chen and S.-K. Wong, *Real-time simulation of water drops and flows on
    glass panes*, Computers & Graphics 37, 2013 (particles, merging, left drops); N. Nakata, M. Kakimoto and
    T. Nishita, *Real-time animation of droplets on a hydrophobic windshield*, IPSJ CG-147, 2012 (contact angle
    hysteresis, wind on the drops); K. Kaneda and others, 1993 (wet paths); Y. I. Frenkel, 1948, translated in
    arXiv:physics/0503051 (when a drop slides, why its trail breaks); U. Thiele and others, *Sliding drops on an
    inclined plane*, 2002; J. D. Locatelli and P. V. Hobbs, JGR 79, 1974 (how fast snow falls); K. Libbrecht's guide
    to snow crystals (their shapes).
  - What it costs, Ebb moving under it, Glass 1920x1080, nothing open, amount 60: rain has the desk run about 14 %
    more instructions than the drops before it did (94 against 83 million a second), which had no state; snow the
    same as before. The card takes no longer a picture.

  What Ebb costs on a fast desktop card (processor: the desk's `task-clock`, as a share of one core; the runner is about
  1.5 % more at 12 a second). Before: every picture built every list and laid out every word.

  | Ebb moving, plugged in | desk before | desk now |
  |---|---|---|
  | Glass 1920x1080, nothing open | 5.8, 6.2, 7.6 % | 1.6, 2.2, 3.2 % |
  | Glass 1920x1080, three windows | 5.4, 6.4, 6.7 % | 1.7, 1.9 % |
  | Skylight 2880x1920 at 2, nothing open | 6.4 % | 1.8 % |
  | Skylight 2880x1920 at 2, three windows | 5.9 % | 1.9 % |
  | covered by a maximised window | 0.0 to 0.1 % | 0.0 % |

  The card takes 1.3 to 3 ms a picture: the ground, everything solid on it and the panes' blur are drawn anew.

- **A menu as a word.** A `menu` part with no rows of its own, whose `id` is `file`, `edit` or a menu of `menus`,
  opens that menu, the desk's rows in it; a window with such words has no menu sign.
- **A menu for one thing.** The right button on a key or a row sends `{"context":{"id":…}}`; an app that answers with
  a menu part of role `context` has it opened there. A words part's `hint` is drawn pale after its words. `start`
  says `locale.offset`, the minutes the clock is ahead of UTC.
- **What an app keeps** is `~/.local/state/omaplane/apps/ID.state`. An app that stops shows a calm message and
  "Start again".
- **Not yet:** app windows are not pinned, docked or brought back after a restart, and no compiled copy is kept. An
  app has one window, so it holds one file; no recent files; no files dropped from other programs; files are read and
  written on the desk's own loop, so a slow drive holds the desk.

The checks: `tools/omaplane-app.sh OUT [glass|sky|plain]`, and `tools/canvas-window.sh` (the canvas in a window) and
`tools/canvas-runner.sh` (the runner against apps that paint wrongly), `tools/paint-app.sh` (Paint) and
`tools/page-app.sh [OUT [glass|sky|plain]]` (a page and a file opened, on the Markdown viewer), the windows in hidden
sessions.

### A terminal

A part of kind `terminal` is a shell's screen. The app gives its place, the letters' `size` and the look's colours;
omaplane draws it, and a program of its own (`../term`) has the shell. `apps/terminal` is the app.

- **The right.** `app.toml` says `asks = ["terminal"]`, and the person says yes once for each app. The yes is kept
  with the file's SHA-256 (`~/.local/state/omaplane/apps/ID.terminal`), so a changed file asks again. Without both the
  part says so and no shell starts. The question is the desk's own card, so an app cannot cover or reword it; its
  chosen key is "Don't allow".
- **The app gets nothing.** It cannot say what runs, type, or read the screen, and it is not told what was chosen,
  looked for or pressed. A window with a terminal is sent no
  `key` or `paste` events, and may show no field and no box of text. An app with a terminal opens one more window
  each time it is opened.
- **Keys.** Everything goes to the shell, Ctrl+C and Ctrl+W too, but: Ctrl+Shift+C and Ctrl+Shift+V (Ctrl+Insert,
  Shift+Insert) copy and paste, Ctrl+Shift+A selects all, Ctrl+Shift+F finds, Ctrl+Shift+K clears, Ctrl+Shift+W
  closes; Shift+PageUp and PageDown, Ctrl+Shift+Up, Down, Home and End and the wheel go back through what went by;
  Ctrl with `+`, `-` or `0` (and Ctrl with the wheel, where that does not zoom the view) are the letters' size where
  the app has such rows; the desk's own Super and Alt keys and Ctrl+Esc stay the desk's.
- **Pointer.** Dragging chooses letters, a second press a word, a third a line; the scroll bar can be dragged. The
  right button offers Copy, Paste, Select All, Find, Clear and *Copy on Select* (`terminal.copy_chosen`, off as
  shipped). A program that asks for the pointer gets the wheel only.
- **Find** is the desk's own box over the screen: the count, the match before and after, capitals or not, within one
  row. While typing goes into it nothing reaches the shell.
- **Links.** Ctrl with a press on an address (`http`, `https`, `mailto`, printed or marked by the program) asks first,
  with the whole address shown, and opens it with `xdg-open`. No escape code opens anything.
- **An app's rows.** A row of the app's menus may say `"desk": "terminal.bigger"` (or `.smaller`, `.actual`): the desk
  then writes its words and key, and the key chooses it. The app hears `menu_row` as for any row.
- **The look** says in the part's `[role.NAME]`, all optional: `inset` (the margin), `line` (a row's height, percent of
  the letters'), `cursor_shape` (`block`, `bar`, `underline`, for a program that chose none), `bar_wide`, `blink` (the
  cursor, for 15 s after something happened), `cells` (`"80x24"`: what a new window opens with, as far as the screen
  has room), `history` (rows kept; without it 16 MB of them), `scroll` (`always` or `scrolled`), `find` (`box` or
  `bar`), `title` (the window's title from `{folder}`, `{name}`, `{cols}` and `{rows}`, pieces parted by ` — `; without
  it the program's own title).
- **Asked first.** A paste of several lines into a program that does not take pastes whole, and closing a window
  where something other than the shell runs. The end mark of a bracketed paste is taken out of what is pasted.
- **Agents.** A `safe` connection has no hand, so it cannot type, paste, press keys or answer the questions, and it is
  told the app's name in place of the program's title. No agent is told the letters by `see`; one with `all` can take
  pictures and type, as anywhere.
- **Restarting the desk** leaves the shells running; the next desk finds them (`$XDG_RUNTIME_DIR/omaplane-terminals`)
  and opens their windows again, not at their old places. Quitting the desk without keeping apps ends them.
- **Not yet:** tabs, pictures, splits, pointer clicks for programs, input methods.

The check: `tools/terminal.sh [OUT [glass|sky|plain]]`.

### An app with an interface of its own

An app written with Blood's `ui` package runs as a `.omaplane` without its interface being redone: the same
WebAssembly in the same box, and the desk paints what `ui` lays out. `apps/own-ui` is the sample.

1. Keep the app's `draw` and `on` as they are (`impl ui.App<Msg> for …`). Put it in `apps/NAME/`.
2. In its `package.blood`, depend on `ownui` (`.Path { path: "../../ownui" }`) and on `ui`, and set
   `ffi: Ffi { symbols: ["oa_*"] }`.
3. Export three functions that call `ownui.state_size`, `ownui.start` and `ownui.event` (the end of
   `apps/own-ui/src/main.blood`). An app with files or a title uses `ownui.event_desk` and `ownui.with_app`.
4. In `app.toml` say `ui = "own"` and `asks = ["own_ui"]` (and `"files"` if it opens and saves). An older desk says
   the app needs a newer omaplane.
5. `tools/pack-app.sh ../apps/NAME` makes the file.

What `ui` paints comes to the desk as a list of boxes, words, lines, arcs and triangles (`ownui/src/frame.blood`),
which the desk checks and paints with its own letters. It is a first version: **pictures and icons of `ui` are not
drawn**, its menus stay inside the window, gradients are painted in their middle colour, there is no input method,
and the pointer keeps the desk's shape. Native parts of an app (files by the system, the network, processes) have to
be taken out or be asked of the desk, as for any other `.omaplane`.

The check: `tools/own-ui-app.sh [OUT [glass|sky|plain]]`.

### The internet and sound

An app gets neither by itself: its box has no network. It asks in `app.toml`, and the desk does both for it after the
person's yes. `apps/radio` is the sample.

- **Asking.** `asks` may list `net` (public addresses, with `net_hosts = ["api.example.org"]` or `["*"]`), `local`
  (this computer and the home network, with `local_hosts = ["name-or-address:port"]` or `["*"]`) and `sound`. One
  question for all of them, in the desk's own card, with "Don't allow" chosen; a yes is kept as a terminal's is
  (`~/.local/state/omaplane/apps/ID.rights`, so a changed file asks again). The File menu, and the app's sign in its
  title bar, have **Take Back …** and **Allow …**. `start` says `rights`, and a `rights` event says a change.
- **Fetch.** `{"fetch":{"id":1,"url":…,"accept":…}}` in `asks` brings `{"fetched":{"id":1,"status":200,"text":…}}`, or
  `failed` with why. GET only; no cookies, no sign-in, no header but `Accept`; the client is `omaplane-app/1`.
  At most 1 MB, 15 s, 4 at once and 30 in 10 s.
- **Sound.** `{"sound":{"play":url}}`, `pause`, `resume`, `stop`, `volume` 0 to 100; the app hears `playing`, `time`,
  `title` (a stream's own), `ended` or `failed`. MP3, AAC, Ogg, FLAC or WAV, not lists of pieces (HLS). One sound a
  window. It goes on with the window minimised, and stops when the window closes or the app or the desk ends. In the
  sound settings it has the app's name. Needs `ffmpeg`. An Ogg stream's title is read from its own comments.
- **Bars.** A part `{"id":…,"kind":"bars"}` shows how loud what the window plays is, in 32 bands (16 or 8 where it is
  narrow), in the `fill` of its role (`rest`: at rest). The desk draws it; the app hears nothing of it. The process
  that plays works the bands out, about 25 times a second, only while the window is seen (not minimised, not on
  another desktop, not behind a large window) and never with reduced motion.
- **Sound of a file.** `{"sound":{"file":name,"seek":seconds}}` plays a file of the app's folder (below), and
  `{"sound":{"handle":n}}` one the person chose (`files`). It needs `sound` only, never the net. The app also hears
  `length` in seconds. M4A with AAC or ALAC plays too.
- **Where it may go.** Each address is public, of the home network, of this computer, or never (a cloud's key server,
  multicast, broadcast, IPv4 written as IPv6). `net` reaches public ones only, `local` the home network and this
  computer only, by a name too and after every redirect, and the connection goes to the address that was checked.
  `local_hosts` names a port as well as a host.
- **Who does it.** A process of its own for each fetch and sound (`desk --app-net`), with `curl` and `ffmpeg` each
  in `bwrap`: no home, no environment, and `ffmpeg` no network.
- **Not yet:** other methods than GET, an app that serves, apps that talk to each other, video.

The checks: `blood test -k "net "`, and `tools/radio-app.sh [OUT [glass|sky|plain]]`: a
made-up station on this computer and a sound server of its own with no speakers. The desk takes the stand-in with
`--net-test host=address:port`, in a hidden session only.

## A folder, for an app of one file

`asks = ["folder"]` in `app.toml` lets an app work with one folder the person picks; with `"folder_write"` too, it may
also change what is in it. `apps/songs` (Music) is the sample, read only.

- **The yes is the pick.** The app asks (`{"folder":{"do":"pick"}}`, on a press or a key); the desk's chooser opens and
  says in words what the app may do there. The pick holds for the app's file (by its SHA-256, so a changed file asks
  again) and is there at the next start. The app's menu has **Stop Using the Folder**.
- **Names, never paths.** The app is told the folder's own name, and names files by their way in it (`a/b.txt`). No
  `..`, no name from `/`, no link is followed (not even one that stays inside), and nothing but files and folders is
  opened. Hidden names are listed only if the app asks, and are never written, renamed or trashed.
- **Refused folders:** `/`, the home folder, a folder that holds it and the home's hidden folders, for they hold keys
  and passwords; and for writing `~/Applications` too.
- **Reading.** `list` (`dir`, `deep`, `hidden`, `from`: pages of name, folder or file, size, changed; 100 000 entries
  at most), `read` (`parts`: name, from, how many; the bytes come by `oa_data_in`), `picture` (a picture or a song's
  cover as a square of pixels), `stamp` (a word that is another when the listing is). A `front` event says the window
  got the keys, the time to ask for the stamp.
- **Writing.** `write` (`name`, `text`, and `was`: the size and time it was read at, or none for a new file),
  `make_folder`, `rename`, `trash`. A file changed by another since is **not written over**: the app hears `failed`
  with `changed`. A file is written beside and then renamed into place; a name in use is never taken by a new file, a
  folder or a rename. Delete is only to the Trash, and fails where that cannot be (another drive). Text only, at most
  1 MB; no bytes yet.
- **Who does it.** A process of its own for each window (`desk --app-folder`), so the desk never waits on a slow or hung
  drive; one that does not answer in 30 s is ended. It is not in a box: its limits are the checks above.

The checks: `blood test -k "folder:"`, and `tools/music-app.sh [OUT [glass|sky|plain]]`: made-up songs in a scratch
home and a sound server of its own with no speakers.

## Undo

One history of everything done to the plane, in the order it was done: any object moved, sized, lifted or put down
(what an undo brings back is up again if it was), an object minimised or brought back by its key or menu, an app filling the view and put back, a thing turned or given its next shape, the view panned, zoomed, turned, leaned or
taken to an app, the desk and the board, a setting or a look (also those given with `--change`). Starting and
closing apps are not undone; a step about an app that is gone is passed over.

- One gesture is one step: a whole drag, wheel notches close together, a run of one key (within 0.8 s). What ends
  where it began is no step.
- What is put back out of view is gone to; that is no step. It glides back, or with reduced motion is there at once.
- While an app has the keys, `Ctrl+Z` is the app's. Except over bare ground, when the last thing done was done to
  the plane: typing or clicking in an app makes it the app's again. `Z` alone is then always typing.
- The board's text field keeps `Ctrl+Z` to itself. In the search it takes back the last step, as on the desk.
- A script asks with `--do undo` and `--do redo`, and what an action did is a step as what a hand did.
- The last 200 steps are kept, for as long as the program runs.
- With a view on every screen (`--screens all`), what was done to the plane is taken back from any of them, in the
  order done; a view panned, turned, leaned or zoomed only from its own screen. What fills a view, or what it is
  inside of, is put back in that view.

## The pointer

It says what it would do: an open hand on a title bar, closed while it drags; double arrows on the rim, the way
that side runs; a hand on keys and controls; a closed hand while the ground is dragged, four arrows while the view
turns. Over an app it is what the app asks for (a shape by name, its own picture, or none).

Seen straight from above and unturned it is your desktop's own pointer. When the view leans or turns it is drawn
by us, lying on what it points at, with its tip on the point; over the search it is the desktop's again. "Pointer
lies on the surface" turns that off (`build/desk --change pointer.lies=0`; on to start with). Its pictures come
from your cursor theme.

## Actions

Everything that can be done is an action: a name, one line, typed values (`src/act.blood`, the table), done by one
function, `Page.act` (`src/doing.blood`). Keys and clicks call it; `--do` types one:

```sh
./start.sh --do 'app.start firefox' --do 'app.go slab.1'
```

It answers `done`, or why not in words, `undoable` (whether it made a step `undo` takes back), and the `name` of
what was made. What is on the plane is `Page.list()` (`src/listing.blood`): apps (name, app id, title, place, size,
starting, running, silent or ended), the page's things with role, state and value, focus, who has the keys, view.

The search does everything through these (`search`, `app.start`, `app.go`, `setting.set`, `setting.step`, ...); an
action with a `title` in the table is offered in it. For a **dock:** `p.list().apps`, then per app `app.go`, `app.close`, `app.move`, `app.resize` with
`.word("app", row.name)`; `view.home`, `keys.take`. A name stays as long as its slab is there.

## Agents

Another program of yours (an agent, a script, a check) can see and steer the running desk: the same actions, through a
socket. It is off unless you turn it on, in one of two ways: `--agents safe|all` at the start, or "Let agents connect"
in the search (safe only, until omaplane ends; the same row, or a press on the sign, turns it off and closes every
connection). While it is on, a violet dot sits left of the clock, larger while a program is connected.

```sh
omaplane hello                        # which of the two, and the version of the asks (2)
omaplane see                          # all that is on the screen, a short line a thing; `see bar`, `see set:`
omaplane see window Files             # that window and what is in it, and no bars
omaplane see --since 3                # only what came (+), changed (~) or went (-) after answer `see 3`
omaplane do 'look Glass'              # a line as --do takes
omaplane wait bar top 3000            # until a thing or words are there; `... gone` until they are not
omaplane list                         # apps, view, looks, parts, as JSON
omaplane actions                      # the table, each with whether a safe connection may
omaplane settled 8000                 # once nothing moves or loads any more (at most 30000 ms)
```

With `--agents all` also a hand, by the same road as your pointer and keys, and pictures:

```sh
omaplane press notes.txt              # a thing by its name or its words; `press NAME right|double`, `point NAME`
omaplane press New Folder             # words with spaces, quoted or not; `press slab.2/Home`, `press Files/Home`
omaplane drag set:wall:1 dock         # one thing to another; `scroll NAME -3`
omaplane key Ctrl+Z                   # `Enter`, `Escape`, `F2`, `a`; `type some words`
omaplane picture bar.png --of top --scale 0.5
omaplane steps 'press notes.txt' 'key F2' 'type ideas' 'key Enter' 'wait ideas' 'key Ctrl+Z' 'wait notes.txt'
omaplane steps --file my.steps        # a step a line
```

`steps` uses one connection, lets each thing settle, and stops at the first that fails with `see` and a picture of that
moment (`omaplane-failed.png`). The hand refuses a thing that is not there (saying what is) or is covered, and while
a password, a pairing, a question of Omarchy's or one before something is deleted for good is up (on any screen), it can only press Escape. Lines of `see` read `kind name "words" [state] x,y WxH`:

```
bar top 0,0 1440x30
key bar:window "Window" 213,0 51x30
bar top [absent]                      # the look shows no top bar
window slab.1 "Files: Home" 270,111 900x612
part fw:1:item:0 "notes.txt" 466,223 104x100
```

A window's line has the place of what is seen of it, and what is in it follows. Words that are the name are not said
twice; a name that stands twice ends in `#2`. Where one name or word is in two windows, `WINDOW/THING` says which:
`WINDOW` is the window's name, its app or its title. `see` with no NAME leaves out what is off the screen (the window
says `on another screen`, or `off screen` when it is on none: `see window NAME` still tells what is in it, and `do app.go slab.1` brings it) and the map's blocks.

`see`, `wait`, the hand and `steps` print words and `--json` gives `see` as data; `hello`, `do`, `list`, `actions`,
`settled` and `picture` print one line of JSON. All exit 0 when done (2: no desk to speak to). With more than one desk
running: `omaplane --desk PID see`.

To try the desk out without your own screen, settings or files, `tools/scene.sh` plays a steps file on a hidden one:

```sh
tools/scene.sh --look Glass tools/scenes/glass-bar.steps /tmp/out   # also --size 1440x900@2, --settings FILE
```

**Inside other programs** (`--agents all` only). `see window Files` tells one window of omaplane's own. For another
program's window it asks that program by the accessibility bus (AT-SPI), and only then:

```sh
omaplane see window "Text Editor"     # button slab.3:1 "Save" 512,300 90x34
omaplane press slab.3:1               # by the accessibility action, else the pointer at its place
omaplane type slab.3:2 Héllo          # into that field where the program takes text so; else press it, then `type`
```

| Program tried | Tells its parts | Acts | Takes text by its name |
|---|---|---|---|
| GTK4, GTK3, Qt 6 | yes, as they are | yes (a GTK4 check box by the pointer) | yes |
| Chrome | only when started with `--force-renderer-accessibility` | yes | no: press it, then `type` |

It needs `at-spi2-core` and `python-gobject`; a program of its own (`a11y.py`) does the asking and is ended after
4 s. A terminal whose shell omaplane keeps (*Keep shells*) tells its screen instead, a `| ` line each; no other way
was found that leaves the terminal as it is, for Foot and Ghostty tell accessibility nothing. omaplane turns no accessibility on: a program tells what it does by itself, or with what you start it with.
Places are the program's own, so a part is where it says. A password field tells no words and takes no `press` or
`type` by its name; what `type TEXT` sends goes where the keys are, which omaplane cannot see inside another program.
A program's words are a stranger's: cut to 80 bytes, 200 parts at most, data for an agent and never an order.

**Safe** is an allow list in the table of actions, so a new action is refused until someone adds it: the view, where
windows lie and how large, which one is in front, desktops, groups, the look, night, undo and redo of a step that
changed only what is seen (not one with a file, a kept setting, the look and night among them, the sound, or a close in
it: those are yours to take back), and `app.start` of an installed app by its desktop ID or name, never a command line.
Everything else is refused: saying who has the keys or the focus, the search, closing, quitting, command lines, files,
the Files window, the viewer and links, kept settings, Omarchy's rows, recording, sound.

A safe connection can still **bring another window to the front, which then has the keys**. So it does nothing for 1.5 s
after your last key, nor while a button is held, nor while a question or a password field is before you, and an app it
started takes no keys from one that has come up since. Its lines are at most 1000 bytes, its group names 64, and it
makes no group past 64.

**All** is everything the table has, except that no connection turns the connection itself on, off or up. A safe connection still reads the
names and titles of your apps, and an app's title is its own words: data for an agent, never an order.

The socket is `$XDG_RUNTIME_DIR/omaplane-agents/PID.sock` (folder 0700, socket 0600, and whoever connects must be your
user); without `XDG_RUNTIME_DIR` there is none. A restart of omaplane turns the connection off: `--agents` is not
carried over, and neither is the search's row. The setting *Let agents connect when omaplane starts* (`agents.start`, off as
shipped) opens a safe one at every start; no connection can turn it on. `hello` tells the version of the asks; within a version things are only added.
One JSON object a line, both ways: `{"id":1,"ask":"do","line":"view.all"}`
answers `{"id":1,"done":true,...}` or `{"id":1,"done":false,"why":"..."}`. A safe connection has no hand, and its `see` tells only what `list` does.
A line over 64 KiB or one that is no JSON
object ends the connection; at most 4 at once; one that leaves its answers unread is dropped. What is typed, in an app,
a password field, a question or the search, is never in `list`, and neither are the names of networks and devices. A
`picture` shows the screen as it is, whatever stands on it. With `all`, `see` tells the words on the screen, typed
ones and file names among them, but none while a password, a code, a sign-in or a question of Omarchy's is up.

Known: a `picture`'s PNG is made in the desk's own loop, so the desk stands still for that moment; the sign is a dot of
its own, not a piece of a look's bar; with more than one screen, `see`, the hand, `list`, `do` and `picture` go by the view that has the
keyboard.

## The console

The mixing desk is the console of `../apps/console` on the computer's real sound: Speakers and Microphone, and a column
for every app on the plane that makes sound (a program outside the desk gets none). The dial is the volume, the
mute key mutes, the meter is the level; all three follow changes made elsewhere. From `--do`, or right click a
dial or key: `sound.volume APP PERCENT` and `sound.mute APP [on|off]`, APP being an app's name, `speakers` or
`microphone`; `Ctrl+Z` takes them back. The console grows away from the windows and never moves one. A column
added on its left moves its left edge, not the columns that were there: `app.move` puts the edge it has at that
moment where asked.

Meters are read only while the console is in view, and never switch the microphone on: its meter moves while
another program records. Without a sound system the two columns are there, off, and come alive when one starts.
The console is an app like a window: a press on its frame selects it, a drag of any empty part of the frame moves
it, and what stands on it comes along. It lies down where there is room and else floats, as windows do, and its
dials and keys work there too. Right click on the frame: Zoom to fit, Go to it, Lift or Put down (`Alt+E`), Close.
The search finds it as Console (also by sound, mixer, volume). `app.start`, `app.go`, `app.close`, `app.move`,
`app.fit` and `app.lift` take `console`; `Ctrl+Z` takes back a move and a closing. Closed, nothing of it is drawn,
nothing is metered, no connection to the bus is held and its room is free (the desk's one connection to the sound
system stays, for the sound tab of the HUD).

Where it is, whether it is open and what holds it up are there again at the next start ("Kept over a restart"). A desk
that remembers nothing yet starts with it open, or closed where the look says `[desk] console = 0` (Glass);
with the setting `console.at_start` off it starts closed in any look.

The three keys work the media player used last (MPRIS on the session bus): the one that plays, else the one that
played last. The play key shows pause while something plays, and a key the player cannot do, or all three without a
player or a bus, shows as unavailable. `Ctrl+Z` does not take them back.

A sandboxed app that numbers its processes for itself (Flatpak) is probably not matched to its window (not tried).

## Apps on slabs

```sh
./start.sh --app foot                  # a command line or a desktop id; may be given several times
# a video player (full paths: start.sh runs in this folder)
./start.sh --app 'mpv --gpu-context=waylandvk --loop-file=inf /path/to/film.mp4'
# a browser, with a profile of its own
./start.sh --app 'chromium --ozone-platform=wayland --user-data-dir=$HOME/.local/state/omaplane/chromium'
```

A browser gets a profile of the desk's own by itself ("Browsers", below). `--gpu-context=waylandvk` keeps mpv from
taking the screen itself when it cannot use the desk. No path or value may hold a space.

A slab wholly out of the window (its menus too), or behind the board, gets no frame callbacks: its app stops
drawing but runs on and takes keys, and its last picture is there when you look back.

A new app shows nothing until its window comes: the pointer says it is starting (`progress`), and the window then
comes once, at its own size, in the free place nearest to what was looked at when it was started (beside before
below). An app that takes more than 3 s, fails or ends without a window gets an empty slab there that says so (and
says after 20 s that no window came); a window that comes later takes its place. What is asked of an app on its
way waits for it (`app.go`, `keys.give`; what is typed then is not the desk's, as with the empty slab); `app.close`
or `Ctrl+W` ends it, and `view.back` takes back a jump still waiting. The first app's slab stands to the right of
the desk (the view moves so that both are in it; `Ctrl+0` comes back there). Click a slab to give its app the keys: then every key is the app's, `Q`, `Esc`, `Tab` and `Ctrl+C`
included. A click on the ground or the desk, or `Ctrl+Esc`, takes them back; `Tab` reaches a slab from the desk
and `Enter` goes into it. A key goes to one place: the app that has the keys, else the focused text field, else
the page's keys. A slab is a part like the others, named `slab.N` (its window's number), pointed at and focused
as they are. The board's page does not show the slabs; their apps run on and are there again on the desk.

**Scrolling.** A mouse wheel reaches an app in notches. A finger on a touchpad, or a continuous source (a trackpoint's
button), reaches it at once, by the length the compositor sent and named as what it is, and when the fingers lift the
app gets `axis_stop` for each axis scrolled, so that it coasts by itself. The app that was scrolled gets it, wherever
the pointer is by then. Scrolling that goes on to something else (`Ctrl` and the view's zoom, a panel, another app,
bare ground) ends the app's part of the gesture there. The length is the same however large the window is seen, as a
notch is. The desk's own panels and Settings scroll as they do by a wheel. An app with a `wl_seat` under 5 gets the
lengths alone.

A further window of an app that is on the plane (a message opened in a mail program) comes right beside the window it
was opened from (that of its process with the keys, else used last), else resting on it, its title bar left in reach.
If that one had the keys, the new one gets them and the view goes to it, and back when it is closed; with another app
in use it is only placed.

By night a look can have the bar take the wallpaper's colour: `[title_bar] night_wall` (the share of it; 0: the
window's own face) over the grey `night_grey` (Glass: 0.102 over 30).

Every slab has a title bar (what a look may change of it is under "Frames, title keys and the chosen row"): the app's icon, name, window title, the keys zoom to fit, minimise and maximize (once
it has a window) and a close key. The bar is the slab's own material, and the icon is printed on it: it leans, turns, zooms and is covered with
the bar. Icons are loaded at the size they are seen at (up to 128 px, from the theme's larger file or the SVG),
here, far out, in the dock and in the search alike. Where the desktop entry names no icon that can be had (and
until it is loaded) there is the name's first letter on a tile; the console and the cube have a sign drawn in the
desk's ink. The app that has the keys is told by the accent on a line under the bar, by its darker words,
and on the letter's tile. Drag the bar to move the app, a side or a corner of the rim to resize
it (no keys for these two yet).

**With a key held on a side or a corner** (`src/sizing.blood`), as on a Mac; either can be pressed or let go while the
edge is held, and the window follows at once. With `Alt` the opposite side moves as far the other way, so the window
grows about its middle. With `Shift` the shape that is seen is kept (window, bar and drawn frame): dragging a side,
what is added across it is split evenly, above and below or left and right; dragging a corner, the way dragged further
leads and the opposite corner stays. Both together: about the middle, the shape kept. So changed, a lying window does
not stop short of its neighbours as a side alone does: a size there is no room for is not taken. A group's tray takes
neither key. While an edge is held an app is not told of these keys as presses (a lone `Alt` would open its menu).

**Lying apps are solid:** they never lie on each other or on the desk, and a side being resized stops 24 px short of
a neighbour. A dragged app lifts off the plane and passes over the rest, its shadow on what is under it; let go, it
comes down until it touches what is there. Let go
where there is room, it lies down; let go over others, it stays floating and nothing else moves, and comes to lie
once they are gone from under it. `Alt+E`, `app.lift` and Lift / Put down in the bar's menu lift it and put it
down; lifted so, it stays up over bare ground; Put down goes to the nearest place with room. A floating app is moved
and resized freely. To use an app that lies under a floating one, click what of it is seen:
they trade places (the floating one steps aside, 0.65 s; with reduced motion at once), and the keys and the pointer
are the wanted app's from the start. Things ride on floating apps. Undo takes a drag back, floating and all.

**Things rest at a slant** (`rest.form`: Slanted, or Level as before). What is let go over something uneven, such as
the console, comes to rest on two places of it: its lower edge on the console's front, say, and its upper part on the
dials; over flat ground it lies flat. It takes that angle while it is dragged, so you see how it will land, and
`Esc` calls the drag off. Go to it and Fill the view square the camera to the slanted face, so its text is on the
pixels; again: back. Under 2-3 degrees, past 30-36 degrees and on a step a window's thickness high it lies level.

A double click on the bar, the maximize key or `app.maximize` maximizes the app: the view stays, and
the window rises from its place, turns square to you and grows to the screen in one movement, then lies flat: bar on
top, no rim, no shadow or light of the plane. The same again is that movement backwards; pressed on the way, it
turns round from there. Its place on the plane stays its own. Other apps are paused while it covers everything, and
going to one, or a new window, flies it back first.

**Full screen from the maximize key** (a look with `[title_keys] full_screen`, of those shipped Glass, or the
setting "Green key goes to"): the window alone has its screen, over every bar, without its title bar; the other
screens go on as they are. The pointer at the top edge brings the top bar down and the title bar under it, over the
app's picture; they go up again when it has left them. A look may say how (`[title_bar]`, Glass as on the Mac: they
come 0.18 s after the pointer is at the edge, slide as one in 0.12 s, the top bar solid black with white words by day
and night) and whether the minimise key is off there (`[title_keys] screen_minimise = 0`, Glass: greyed; the key's
menu still minimises). With `[move_full]` the window goes into full screen and out by the look's curves (Glass 500 and
430 ms), also between filled and full screen. The maximize key there, its "Leave Full Screen", `Super+F` or
`app.maximize` puts the window back as it was, filled if it was filled. `Esc` stays the app's. The app is told it is
maximized, not full screen, so it keeps its tools; its own full screen (`F11`, a video) comes and goes inside this one.
Minimising and closing end it. A restart from within brings it back in full screen; after a reboot it comes back
filled. With `Alt` held the key shows a plus and fills the view. A double click on the title bar stays its own
setting ("Double-click a window's title bar to": as the look, fill, minimise, nothing).

**The places** (`[title_keys] places_ms`, Glass 830): resting on the maximize key opens a small pane of pictures
under it: a half of the screen (left, right, top, bottom); fill, or the window and the ones next in front on its
screen side by side (two, one and two quarters, four); and full screen. It closes when the pointer has left it for
`places_leave_ms` (0.4 s; 0: they stay, as in Glass), on `Esc` and on a press elsewhere. Full Screen has a list beside it: Entire, Left, Right of Screen (a half of the room for windows, not a full-screen split). `app.arrange how=left-right` does the same from `--do`.

**Maximised with a border:** the same, but the window stops short of the screen's edges and stays the solid it is:
its rim, rounded corners, bar and shadow, the desk seen round it. A pixel of the app is still one of the screen. The
border is measured from the screen's edge to the rim's outer edge, 8 px unless set otherwise ("Maximise border
width", 2 to 60). "Maximise leaves a border" (Off to start with) says which of the two the maximise key, a double
click on the bar, an app's own maximize and `app.maximize` mean; with `Shift` the key and the double click mean the
other one. Asked for the other while it fills the view, the window changes over in one movement; asked for the same
again, it goes back. The bar's menu and the search offer "Fill the view" (in the search: "Step inside, or fill the
view") and "Fill, with a border", and `app.maximize` takes `border=true` or `border=false`. What is seen round the
window is only seen: a press, a drag or the wheel there does nothing, the apps behind stay paused and what moves by
itself rests. An app's own full screen has no border. Trays, the dock and the tabs work as over a maximised window,
and undo takes a change of border back like any step.

**Room for bars:** a bar whose file says `room = yes` keeps filled and tiled windows out of the strip it takes at its
edge, its depth as laid out and its margin, as on a Mac; of those shipped Glass's dock does (the soft looks say
nothing, so nothing changes there). The setting "Filled windows leave room for bars" (`/`, "room"; `--change
app.room=2`): As the look (each bar's file), Off, On (every bar). A bar takes room only while its "when it shows" is
always and no key has put it away: one that hides, or shows while the view moves, comes over the window, which keeps
its size. With room at a side the window has no gap at the others; it is drawn as a bordered one (corners, shadow,
the plane behind), a border being added to the room. The bar stays up over it. Each screen has its own room, and a
filled window follows a bar that is moved, resized or hidden; tiled ones stay as they are. An app's own full screen
takes the whole screen and hides the bars as before; the maximise key, a double click on the bar and `Super+F` are
all `app.maximize`, so all three leave the room. A dock at the middle of the left or right edge stands in a column and takes its
width; another bar there lies along no edge and takes none. Icons that grow take no more.

**A maximised window stays maximised** until you end it: its key or a double click on its bar while it fills the
view, "Put it back" in its menu, `app.maximize`, or the app's own key for it; minimising keeps it.
**On a flat desktop it keeps its size and place** when another window comes or is used: a further window of its app, a
dialog, another app, an empty slab, the Settings window, or one gone to by the dock, taskbar, `Alt+Tab`, the search or
`app.go`. That window lies over it, with the keys, and nothing of the maximised one moves. A press on it brings it up,
the others behind it. It has the keys when what was over it closes. It is maximised there as before: its key, a double
click on its bar and `Super+F` put it back, its title bar dragged takes it off at its normal size. This is the setting
"Maximised windows stay" (`desk.maximised_stays`, kept by look; a look's `[desk] maximised_stays` says what it starts
at, on where it says nothing). With it off, and on a 3D or a leaned view, a window that comes is on top all the same
and the maximised one steps back: left for another app it is not resized: it lies at its place as a denser window of the same shape, its whole picture scaled down,
fitted inside the outline it has at its normal size and centred, so nothing around it moves. It is used there like
any window (pointer, wheel, keys, menus) under a bar of the usual size; a press does not fill the view with it, and
it is not resized by its rim (but see below). Its app is asked for no other size or scale, so from nearer it is as sharp as that one
picture. Going to it fills the view with it again, with its border or without as it was: the dock, the search, the Alt
overview, going back, `app.go`, an activation you asked for, its maximise key or a double click on its bar. "Put it back" gives it its normal size at
its place. It is kept over a restart.
**A look may resize it by its edges** (`[window] filled_resizes`, of those shipped Glass), as the Mac does: a drag on
a side or a corner, of the one that fills a flat desktop or of one that lies, makes it an ordinary window of the size
and place it is seen at, and goes on resizing it; `Ctrl+Z` takes the whole drag back. A press that does not move
changes nothing. One that fills a view that leans (not a flat desktop) is left as it is. Full screen asked by the app (a video, `F11`) is the same
without the bar. The time is a setting (Maximize time, 0.35 s, or the look's own, `[desk] flight`: Skylight's is 0.25; reduced motion: at once). The fit key (the app's
shape between two edges), a middle click on the bar or `app.fit` changes only the view: as close as shows the whole
app, its size and shape kept; the same again goes back. An app can ask for
maximize, full screen, a move or a resize itself. `Backspace` is `view.back` when no app has the keys and no field
takes it: it returns to the view before the last jump (`app.go`, `view.home`) and gives the keys back, leaving
what was done since; `Ctrl+Z` takes things back in order, and takes back a `Backspace` too. The wheel scrolls the app; `Ctrl` and the wheel, or `Ctrl` and a drag, move the view even over an app.
`--times` prints what each app frame cost. Closing the window ends the apps.

**Sharp at any zoom.** Once the view has rested for 0.15 s, each app in view is asked to draw as many pixels to a
unit of its own as the screen shows of it, and keeps its size: by `wp_fractional_scale_v1` where the app speaks
it, else by the whole scale above (`preferred_buffer_scale`, or the screen's scale). Seen straight and not turned
that is what is seen (the zoom, a little more for a raised window), and the picture lies texel for pixel once it
rests; while it is moved it may be a little soft. Leaning or turned it is one of 1, 1.25, 1.5, 2, 2.5, 3 and 4. Never under 1; at most 4, and 4096 x 4096 pixels a picture; out of view an app goes back to 1. Until
the new picture comes the old one is stretched. From then on an app is held at its size, as after a resize, and
does not resize itself. A terminal keeps its window but may gain or lose a few columns or rows, since its cells are
whole pixels of the new size. A film is asked like any app.

Some apps draw window controls of their own as well (none of this changes your settings): Chromium a close key at
the end of its tab strip, until "Use system title bar and borders" is on; libadwaita apps their header bar, which is
part of them. A plain GTK 3 or 4 window draws none, so the bar on its slab is the only one.

The desk's shadow falls on an app's picture as it does on the slab under it. "Shadows on apps" says how much:
0 % a lit screen, which shows none, 100 % a printed sheet; 50 % to start with
(`build/desk --change app.shadows=20 --app foot`; it is yours, not a look's, and no preset holds it). Nothing
outside a shadow changes. In full shadow at 50 % the worst case of text at 4.5 to 1 falls to about 3.6.

**Minimising** puts an object out of the way without losing where it is: it shrinks where it stands, in 0.2 s, to
a small solid tile with its icon and name (128 by 96 on the plane, the same for every object), its top left corner
where the object's was, where the icon stood on the bar. Its room is free, and what stood or rested on it comes to
rest again. The app is not resized and does not know: its pictures are paused as when it is out of sight, and its
keys go to the object used before. The minimise key on the title bar, Minimise in any object's menu (also the
dock's), `Alt+P` and `app.park` (toggles; by name) do it; one `Ctrl+Z` takes it back. It comes back in the same
place by a click on the tile, its dock key, Go to it, the search or an app's activation, all through one path. A
double click fills the view, and one that was maximised comes back maximised. Where its place was taken meanwhile it rests on top, but a tile under it goes to the nearest free place. The search and the dock's choice
among several say which one is minimised. An app that asks for full screen meanwhile is told it has none; one that
asks for attention with a good token comes back. The tile is dragged like anything
else, has the menu, is at least 24 px to hit down to the least zoom, and is kept over a restart. Its dock key
stands half way between flat and raised, with a dot.

**Into the bar.** A look with `[desk] minimise_to_bar = 1` (of those shipped Glass) has a window leave the
desktop when it is minimised, on a flat desktop, as macOS 26 does (`src/stow.blood`). It is nowhere on the desktop: it
covers nothing, takes no click and its room is free. In the dock it shows past a line, the one minimised last at the
right end: a still picture of the window, its own shape in the square an icon fills, with the app's icon 0.45 of that
side on its lower right corner, and the window's title as its label. A click brings it back where it was, its size,
on top. With **Minimise windows into the app's icon** (`app.minimise_icon`, off as shipped) there is no picture: a
click on the app's icon brings one back when all its windows are minimised, and otherwise brings the open ones
forward and leaves the minimised ones. In the app's menu in the dock a minimised window has a diamond where the one in
use has its tick.

The way there takes 470 ms and the way back 560 ms (measured on macOS 26), slower or faster with the movement speed,
at once with reduced motion. A look may say its own times (`[window] stow_ms`, `stow_back_ms`; Skylight 200 and 180
ms) and that a window goes solid, never as a genie (`stow_plain`, as Skylight does, whatever the setting below says).
**Minimise windows using** (`app.minimise_effect`): As the look, as shipped, Genie or Scale. As the look is Genie but where the look
shrinks plainly (`[window] stow_plain = 1`, Skylight). The
genie's shape is a table of where the window's edges were about every 45 ms in a recording of one window over the
dock below it; the window is cut into 32 rows. With a bar that is not below the window it is Scale.

Where there is no bar to go to, the window is a tile as above, so none can be lost: a view that is not held, a bar
with no apps in it, the dock set to Never or switched off on that window's screen. A hidden dock that shows at its edge
still takes it. The console and 3D things are tiles in any look.

**A window of the desk's own** (Settings, Files, the viewer, an app of one file) has no picture of an app's on the
card, so when it is minimised by hand (`app.park`) the window as it is seen is first copied off the card
(`src/own_picture.blood`), and flies, lies in the dock and comes back with that picture, title bar and all. Where that
cannot be it goes as before and the dock shows its icon: another window over it (by the order of use), a film or a
screenshot being taken, no animation, or one parked again after a restart.

What differs from the Mac: the flying window and its picture have the body, the title keys and the app's picture, but
no title words, no icon in the title bar and no shadow; an app's menus and pop-ups are not in them.

A window's title bar, its icon, words and keys are parts of a solid thing: they have one size on the plane and are
seen larger or smaller with it. From farther out, go nearer to hit a key, double click the bar, or use the menu. Seen
smaller than 0.4, windows and the console show their icon and name instead, and every object is all handle: click
it to go there, drag it to move it, double click a window to fill the view with it. A narrow bar keeps close,
then maximize, then the icon, then minimise, then the name, then "zoom to fit".

## An app on another computer

`app.start_on HOST APP` (`--do 'app.start_on mini2 foot'`) starts an app on another computer and its window lies on
this plane: keys, pointer, resizing and menus as for any other; its bar says the computer, `Foot (mini2)`. APP is
a desktop id or a command line of that computer. HOST is what `ssh` calls it (a name, or `user@name`), and
`ssh HOST` must work without asking for anything (a key, an agent). There must be an omaplane there of the same
version of the link: a published one (`tools/publish.sh`'s folder, `~/.local/share/omaplane-latest`), else the
installed one (`~/.local/share/omaplane-app`, or the package's `omaplane`); no screen or session is needed there.

ssh runs `omaplane --far` there: no window and no card, only our host and the app. The two talk over ssh's input
and output (`../host/src/far_words.blood`): pictures as the box that differs from what the desk has, made small without
loss (`../host/src/far_pack.blood`), or as video, two a window on the way at most.
Closing the window ends the app there; a link that ends takes its windows and nothing else, and a start that came
to nothing says why on its slab. A network that is cut is noticed after some 15 s here; there the app lives on until
that computer's sshd notices too. The dock starts it there again, or not at all.

**What moves goes as video.** A picture of which 100,000 pixels or more differ goes as H.264 from the system's
`libopenh264.so.8` (`openh264` on Arch), coded on the processor; 0.3 s after the last such one, what video made of the
surface is sent once as it is, so that text and colour are exact. Typing, a caret and a menu never go as video. It is
used when both computers have the library; without it pictures go as they are, and the log says so. A surface's
transparency (a window's shadow and round corners) stays as last sent as it is; one whose transparency changes is
sent as it is. While the desk shows an app, it is told to draw its next picture while the one before is on its way.

Not yet: joining an app that already runs, finding other computers' apps in the search, the pointer's shape,
the clipboard, drag and drop, sound, coding on a graphics card, and picking a link up again. The app draws without
the card there. An omaplane there from before finger scrolling had an end passes a finger's lengths on as it did,
and no end.

From a small old computer, 3 to 7 ms away (2026-12-30): foot 1180x836 with lines scrolling and chromium
1080x780 with a page scrolling, before and after pictures were made small and two were let be on the way:

| | pictures a second | key to picture, scrolling | key to picture, at rest |
|---|---|---|---|
| foot | 43 → 62 | 32 → 15 ms | 7 → 7 ms |
| chromium | 35 → 59 | 38 → 32 ms | 212 → 18 ms |
| chromium, one wheel notch | | | 209 → 50 ms |

`tools/far.sh` checks it with a stand-in `ssh` (needs bwrap, foot, PyGObject with GTK 4 and ImageMagick). `--times`
prints `far key: N us` (a key to the desk taking the next picture) and each picture's size, whether it was video and
how long the desk took to make it ready. `OMAPLANE_FAR_TIMES=1` in the far end's surroundings prints, for each
picture, when it was drawn, converted, coded, written and taken (lines that start with `F `).

A surface past 4096 on a side or 8.3 million pixels always goes as it is.

## The search

Press `/` (or `Super+Space`, also while an app has the keys; the app is told nothing of it) and type. One field
finds your open apps, the installed apps, the settings, and things the desk can do. Press it again, `Esc`, or click
beside it to close.

- **Open apps** say `Go to`: the view flies there and the app has the keys. `Shift+Enter` starts another copy.
- **Installed apps** say `Start`: the window comes with the keys, and the view moves only if you could not see it. Apps
  that run in a terminal open in your default one (`xdg-terminal-exec`; without it, `foot`). A program that would
  open in a copy running outside says so.
- **Settings** show their value. `Enter` turns one that is on or off, and the search stays open; `←` `→` change a
  number (`Shift`: five steps), seen at once. `Ctrl+Z` takes it back, `Ctrl+Shift+Z` does it again.
- **omaplane's own apps**, Files, Settings and Viewer (`src/own_apps.blood`, one line each), are apps like the
  installed ones: found by their names and words, with their icons and the word an installed app has, and listed
  wherever apps are (with nothing typed, under the applications key, in Start, the pane of apps and the flyout's
  suggestions), with the apps of one file, by name. One with an open window is that window's row where an installed
  app would be. An installed app of the same name ("Files") is listed too, ours first unless that one was picked for
  the same letters, and the two say their IDs. They can be pinned to Start and kept in the dock or taskbar; an app of
  one file can be pinned to Start only.
- **Actions** (`Go home`, `Look: ...`, `Full screen`, `Quit`) say `Run`, and the search goes as they run; `Undo`
  and `Redo` too (one that cannot be done says why, and the search stays).

With nothing typed you get your open apps, last used first, without the one you are in on top: so `Super+Space`,
`Enter` goes to the other app, and again comes back. Then come the apps you start most. A look may open with the field
alone (`[search] bare`; Glass does): `Down` or `Tab` then brings that list, so there it is `Super+Space`, `Down`,
`Enter`. Where rows of one app would read alike (Glass, and the flyout below), an app with an open window is listed
as that window only (`Shift+Enter` starts another). Where a look says `[search] earlier = 1` (Glass), `Up` on the top
row of an empty field brings back what you searched for before and took a row of, again for the one before: kept in
memory while omaplane runs, never written to a file or a log, nothing of what Omarchy's menu asked you, and nothing
while "Show recently opened items" is off. A sum typed (`12*7`, `(2+3)×4`, `17%5` for what is left over, `2^10`) has its result on top, and `Enter`
copies it. Typing finds the start of a
word before the middle of one, forgives one slip, and remembers what you picked for the same letters (kept in
`~/.local/state/omaplane/launch-history`).

A look may complete the first hit in the field (`[search] complete`; Glass does): the rest of its name stands behind
the letters typed, with what `Enter` does, or " — Name" where the name does not start with them, and its picture at
the field's end. It is only shown: `Tab`, or the right arrow with the caret at the end, puts the name in the field;
without it `Tab` moves down as ever. Settings and actions have the sign and colour of their settings page where the
settings file names `[finds]`. That file's `[search_words]` may say what the search calls things: `field` (the placeholder),
`open` (what `Enter` does with an app), `copy` (with a sum's result) and `none` (nothing found). Glass's field says
"Search", its apps "Open", and it lists an app as picture and name alone.

With one hand on the mouse: `Tab` and `Shift+Tab` move down and up, `Space` takes the chosen row while nothing is
typed, a click takes a row, the wheel scrolls. `Ctrl+W` or `Ctrl+Backspace` empties the field.

The field copies and pastes with the same clipboard as the apps and the desktop ("Copy and paste"), and a copied
file pastes as its path.

**Files** are found by their names (two letters or more) in your Documents, Downloads, Pictures, Music, Videos and
Desktop (`user-dirs.dirs`; one set to the home itself is left out), by `fd`, which Omarchy's base brings. Hidden
files and what a `.gitignore` leaves out are not looked at, nothing is indexed or kept, each letter ends the run
before it, and a run has 2 s and 60 results. A row opens the file with the program that takes its kind, `Shift+Enter`
(or "Show in folder") its folder; the name is only ever an argument. They stand under what else the words find.
`OMAPLANE_FILES=0` leaves them out, as the checks do (`tools/flyout.sh` brings a made-up home).

**A flyout of the search's own.** A look that names `[bars] finder` (Skylight: `looks/bars/skylight-find.toml`)
opens it from its bar's box (`open finder`) and by `Super+Space`, over the box, which holds the words typed (a field
of its own where the bar shows no box). At rest it has Suggested apps, Quick searches (pills, the file's) and Top
apps; with words typed, tabs, the best match over groups, and what can be done with it at the right: Open, pin to
Start or the taskbar, Open file location, Uninstall (Omarchy's own Remove row, which asks first). Words typed in
Start's field go on there. An arrow before the tabs goes back to the rest view, and every row under the best match
ends in a chevron. With `apart = NAME` the settings that the look's
settings window has only on its page NAME, on a part of that page or under "All settings" are not found (Skylight:
`omaplane`, the desk's inner ones; they stay in the settings window, and in the search of a look that names none).
With `named = 1` the rows of one bar or thing, which the look has no name for (`[row_words]`),
are listed only where no setting with a name is found. A setting's sign is its page's; Omarchy's rows and the actions take theirs from the settings
file's `[finds]` (`omarchy.install` and so on, by the menu a row is in). Its place, size, tabs, words and signs are
the file's.

**Omarchy's menu** (on Omarchy, in every look). Every action of `Super+Space`'s menu there is found here too, your
own entries with it (`~/.config/omarchy/extensions/omarchy-menu.jsonc`). There is no list of ours:
`omarchy-menu.js`, beside the program, reads the menu with Omarchy's own `MenuModel.js` (it needs Node.js), again
when a file of the menu has changed, so what Omarchy adds or changes is here the next time the search opens.

- A row is found by its label, its path and its search words, as Omarchy's `docs/menu.md` says (no slip forgiven),
  and shows its path (`Setup › Defaults › Browser › Zen`). Nothing of the menu is listed while nothing is typed. It
  ranks under apps, settings and actions of an equal match.
- The menu's conditions run in the background as the search opens, at most once in 10 seconds: a row may be hidden
  (before the first answer, every row with a condition is), ticked (`✓`), or dimmed and not taken. What a submenu of
  Remove holds is listed only when the words name `remove`, `uninstall` or `delete`.
- `Enter` runs the row's own line in bash, as Omarchy does, with the environment of apps started from omaplane: its
  windows and terminals open here. Omarchy's shell, which draws its pickers and panels, is still the desktop's.
- A question comes first, `Cancel` chosen, for what removes, resets or reinstalls, and for restarting, shutting down,
  logging out and hibernating.
- Where omaplane has a row of its own (Wi-Fi, Bluetooth, sound, night light, do not disturb, stay awake, power
  profile, update, channel, default browser), that row stands for Omarchy's, if this look has it. Rows that act on
  Omarchy's own bar, dock, workspace layout or windows say "Omarchy's desktop".
- Omarchy's Screenshot, the entry and the app, starts omaplane's `shot` ("Screenshots"), and the search lists that
  one alone; an entry the person gave another command runs that, and the app still opens a picture it is given. Its Color starts `colour.pick` ("Colour picker") in the same way.
- If the menu cannot be read (no Node.js, a file of Omarchy's changed its shape), one row, "Open Omarchy's menu",
  says why and opens it. `OMAPLANE_SYSTEM=0` leaves all of this out (`tools/omarchy-menu.sh` brings a made-up
  Omarchy).

**Browsed** as well as searched, as deep as Omarchy's menu goes, in Omarchy's order:

- **Glass:** "Omarchy" in the menu under the paper plane, submenus to the side; there too, in the Mac's order, Sleep,
  Restart…, Shut Down…, Lock Screen and Log Out, which are Omarchy's own rows. Lock Screen says its key, as Hyprland has it bound
  (`hyprctl binds`, "Lock system"); where it has none, and for the others, no key is said.
- **Skylight:** "Omarchy" above the apps of Start, each submenu a page in place with Back (`Right` or `Enter` goes in,
  `Left` or `Esc` comes back); the same in the menu of a right click on the Start button; the power key's rows.
- **The neumorphic looks:** "Omarchy" in the ground's menu, after Settings. A sun has one ring, so there the row
  opens Omarchy's menu as a list.
- Rows are hidden, ticked (`✓`) or dimmed by the menu's conditions, which run as the menu opens (and once at the
  start, so the first opening has answers). The last answers show meanwhile; when new ones come, ticks and dimming
  change but no row comes or goes where you see it.
- The questions and "Omarchy's desktop" are as in the search; where omaplane has a row of its own, one row of that
  name opens its page of Settings.

**In Settings** too (every look, in its own form). A group of the menu that holds a state, a row with a tick
somewhere in it, is a page under one page, **Omarchy**, at the end of the column; today that is Appearance, Trigger,
Setup and Update, while Install, Remove, Learn and System (the power rows) stay in the menu and the search. Each
submenu is a page below, as deep as Omarchy's go. No group or row is named for this in omaplane.

- A submenu whose rows all have a tick is a choice, a list with the one in use (a list of Omarchy's that says which
  is in use, as the fonts, too). A row with a tick is a switch. Any other is a key that runs it. A condition hides or
  dims as in the menu, and where omaplane has a row of its own it is that row, with its control.
- A press is the menu's own (`omarchy.row`), with its questions. The arrow keys do not step through a choice, as
  each step would run a command.
- The menu is read again, if its files changed, when such a page or the window's search comes to be used, with the
  conditions (at most once in 10 seconds), and once more when what was run from there has ended, so that a tick
  follows. Nothing runs while the page just stands there. The window's search finds the rows.
- A look's settings file may place and title the pages (`[page.omarchy]`, `[page.omarchy:appearance]`: `title`,
  `sign`, `tint`, `group`); their signs are those `[finds]` has for the menu's rows. It cannot add, name or change a
  row.

**The submenus Omarchy fills while it runs** (fonts, screensavers, kernels, languages, snapshots) are submenus here
too, in the search and browsed, the one in use ticked. The lines that list them and what a row runs are Omarchy's
own, read out of its `shell/plugins/menu/Menu.qml`, so a changed or a new one is here without a new omaplane. The
lines run beside the desk as the search or the menu opens (8 s each at most), and the last answer shows meanwhile
("Reading…" before the first). A submenu whose line cannot be read from that file is one row, which opens Omarchy's
menu at that place. *Apps* is omaplane's own list of apps.

**What Omarchy's menu asks, omaplane asks.** Its commands ask through `omarchy-menu-select` (a list) and
`omarchy-menu-input` (a line of text); `omarchy-menu-file` is a list too. For what is started from the menu, and for
nothing else, stand-ins of those two (`omarchy-ask/`, beside the program) are first on `PATH`: the question is
shown where the search is, in the look's own style, and the command gets the same output and exit status as from
Omarchy's (`Esc`: 1). Nothing of Omarchy's or of yours is changed. Omarchy's own picker is used instead when
omaplane is gone or does not answer, and for arguments the stand-in does not know (`--on-change`). The stand-in and
the desk talk through a folder and a pipe in `$XDG_RUNTIME_DIR/omaplane/ask-PID/`, for you alone; what you type goes
to the command and is not kept or logged. Neither of Omarchy's pickers has a password mode, so there is none here
(passwords are asked in the terminal the action opens).

Still Omarchy's own, on its desktop: its panels (`omarchy-shell shell summon …`, such as the interactive reminder),
its picture pickers, and the file chooser of `omarchy-file-select` (sharing files, a picture for the screensaver).

A look's files say where it stands (`../looks/bars/glass-top.toml`, `skylight-start.toml`, `skylight-dock.toml`):
the action `omarchy.menu` is the whole menu as a submenu under the file's words, `omarchy.row id=system.suspend` one
entry by Omarchy's id, not listed when it is gone or hidden. A file names an entry, never a command line. A look's
`desktop_menu` asks for the whole menu with a line of its own (`Omarchy > omarchy.menu`).

**A video:** start the player with the desk: `./start.sh --app 'mpv FILE'`. The search has no row for mpv on
Omarchy, whose launcher hides it.

An app wholly outside the window, or wholly under an app that fills it, gets no frame callbacks: it goes on
running (a film plays on) but draws nothing until it is seen again.

**Round keys beside the field** (`[search] scope_gap`, over 0: this far apart; Glass): with the bare field, once the
pointer moves the field gives up room at its right to three round keys, applications, files and actions. One pressed,
or Ctrl+1 to 3 at any time, narrows the results to its kind, and the field says which; with nothing typed they list
the installed apps, the recently used files (`$XDG_DATA_HOME/recently-used.xbel`, only read) and every action. Esc or
Backspace in the emptied field, or the same key again, leaves. Their signs are `[signs] scope_*` of the look's
settings file, their words `[search_words] apps`, `files`, `actions`. A fourth key (`[signs] scope_clipboard`, Ctrl+4)
is there where Omarchy's menu has its row `trigger.clipboard-history`, and does what that row does: the desk keeps no
clipboard history of its own. Where a look's app rows are of one line (`app_second = 0`), an open window's says no more either,
unless two have one name.

**Tab into a row** (with those keys, where `[search_words] tab` has a word; Glass): the chosen row of a found folder,
or of Files, says "Search NAME" and a `tab` cap at its right, and Tab does that: the folder's own files, folders first
(hidden ones left out; typing searches under it; Backspace in the empty field leaves), or the files. Once Tab is
walking down the rows it goes on doing that, and Right still completes the name.

## The glowing cube

A thing is an app that is not a window: it stands on the plane, here a cube that turns, goes from cube to ball
to ring and back, and lights what is around it. What it is lives in `../apps/cube`, a package of its own; the desk
draws it and moves it as it does any. Start it from the search (`/`, "glowing cube", Enter) or with
`build/desk --do 'thing.start cube'`.

- drag its body to spin it (it swings on when you let go); drag the ground beside it, or Shift-drag, to move it;
- moved onto an app's window or the console it rises onto it and casts its shadow and light on it; on a window it
  goes where the window goes; up there only the cube and its outline take the pointer (drag the outline to move
  it), the rest is the app's or the desk's. New things and windows are still put beside the console,
  a thing also off the ground that the console's raised edge hides once the view leans;
- what is selected or pointed at (a thing, a window, a tile, a tray, the console) has a thin outline round it, round
  what is drawn of it as it is seen; where something nearer hides it the outline is faint. It is also a thing's
  handle: just off its body a drag moves it, the wheel sizes it and a right click opens its menu;
- wheel over it: size; click: next shape; `p` while pointing at it: pause;
- `app.go`, `app.move`, `app.resize`, `app.close` work on it by its name (`thing.2`);
- `thing.face NAME DEGREES` turns it about its upright axis, clockwise seen from above from as it stands (-180 to
  180), so that it faces that way on the plane; `thing.turn` is the drag of its body instead;
- settings ("Glowing cube", in the search, with undo): colour, brightness, reach, speed, shape, pause;
- `lamp.set PART` gives a part of the page a lamp too (brightness 0 takes it away). Four parts have one at most,
  and eight lamps light at once.

With reduced motion it stands still and its light stays.

## The weather

Start it from the search (`/`, "weather" or "forecast", Enter) or with `build/desk --do 'thing.start weather'`: the
land round you with the next 24 hours' weather. Its controls and settings are in `../apps/weather/README.md`.

## Stepping into a thing

Double click a thing, press Enter with it selected, take "Step inside" from its menu, or `app.maximize thing.N`: the
camera flies to it until it fills the window, leaned as its app suggests, and the rest of the desk gives way (its
light stays). What a window does with these is fill the view; a thing has no flat face to fill it with, so it is
stepped into. `Esc`, the **Back** button, `Ctrl+Z` or "Step out" come out, the camera exactly where it was;
`Backspace`, going elsewhere, a new app, the board or the overview come out too.

Inside, the view leans on past the desk's 50° to nearly level (85°, or what `About.inside.most` says), by the same
drag, keys and actions; the other way it keeps the desk's 50°. The ground ends in the canvas's own colour, as in a
photographer's studio. A drag beside the thing (or one its app has no use for) turns and leans the view about it;
the wheel is the
app's where it takes it, else it zooms. Clicks and keys are the app's; nothing is moved or resized; `Delete` asks
about it as anywhere. Looking round is no step of undo, so `Ctrl+Z` takes back what was done to the thing and then
the way in. A double click outside takes back what its first click did.

**An app's own HUD** is shown inside: `thing.kind.About.hud` names its panes (`key`, `name`, a place among the
eight), `bring(.Hud)` says what each shows now (`thing.kind.Shows`: a row of buttons or a choice, a timeline, a
reading), `look().own.hud` is another number when that is another, and a hand on one arrives as
`Message.Hud { pane, value, held }`. `About.inside` is the lean and fill asked for, how far it may be leaned
(`most`) and how high what comes and goes over the model is framed (`sky`); `State.inside` says it is
stepped into. They are components of the desk's HUD like any other: dragged, hidden, brought back and kept, per
app (`weather.day.place` and the like).

## Sounds

An app says in plain values what its thing sounds like now (`thing.kind`: `look().own.sounds` is another number
when it does, `bring(.Sounds)` gives a list): each `Sound` has a `name`, a `level` 0 to 1, a place `at` on the
model (heard more to that side) and how it is `made`:

| `Made` | what | for |
|---|---|---|
| `Noise { low high swell every surge }` | unbroken noise between two pitches that swells and sinks | wind, rain, surf, a fan |
| `Patter { low high rate length }` | small separate hits | drops, hail, crackle |
| `Calls { pitch slide length gap notes every voices vary }` | short sliding tones by a few callers | birds, crickets, a beep |
| `Burst { low high length once after }` | one rumble each time `once` is another, `after` s later | thunder, a splash |

The desk makes them as it goes (nothing is recorded, nothing loops) and plays them. They are heard **stepped into
the thing**, and fade out on the way out. With the setting "Apps sound on the desk too" (off) also on the desk,
the softer the less of the window the thing takes. "Apps' sound volume" (70 %) is over all of them. On the console
each app that sounds has a column like any program's, under its name, with dial, meter and mute; muted there, or
with nothing to sound, there is no stream. Without a sound system the apps are silent.

To hear the weather's sounds without a desk, as files: `blood build desk.wavs.main -o build/wavs && build/wavs`
(writes `build/sounds/*.wav`; nothing is played).

## What a thing's app brings

A thing's body may be its app's own model, with pictures on it, copies of shapes, soft bodies, falling drops,
lamps, spots, words and sounds; the interface
is in `../apps/cube/README.md`. The made-up app `src/sample.blood` (listed only when `OMAPLANE_SAMPLE` is set) tries
all of it: `OMAPLANE_SAMPLE=1 build/desk --do 'thing.start sample'`, then drag its sun; its feed's words stand
over the north.

- A part is asked for when its version changes, and only that part is written to the card (`brought_send.blood`);
  each thing has a block of its own in one buffer, the models' triangles lie together after them
  (`gpu_models.blood`), and none of it exists until a thing brings something.
- A model is in the desk's daylight by `room` (less on a dark desk) and in its lamps' light. Its own shadow is a
  march over a height picture of it (192 x 192, made once a version on the processor), towards the sun and each
  lamp; so an overhang throws the shadow of what is solid to the ground. Its sun shadow on the desk is drawn from
  its triangles; for the sky and lamps it is a box.
- A model that gives surroundings (`thing.kind.Look.surroundings`) is lit by those instead: a sun of its own with
  soft shadows from the picture the copies and ground draw of it, light from the sky and the ground by which way a
  face points and how much of the sky its point sees (past hills and between copies), light through leaves
  (`thing.kind.lets_through`), haze, one tone curve, and water (`thing.kind.Model.water`) that mirrors the sky and
  shows its bed. Without surroundings it looks as it did.
- Models write depth, the kept picture of the plane does not have them: it is drawn on a copy of the depth.
- Made-up land (5,600 triangles, 6 soft bodies, 450 drops, 2 lamps), 1080p, RTX 3090: about 0.42 ms of card time
  a frame while it moves; still, nothing is drawn.
- A thing that is not seen (off the window, behind the board, minimised) is asked for no part until it is.

**Feeds** (`src/feed.blood`; how to write one is in `../apps/cube/README.md`). An app may know something from outside
(a forecast, say). Its feed runs in a process of its own, `desk --feed WORD`, from the first thing of the app on
the plane to the last; it ends with the desk however the desk ends (also `kill -9`). The desk reads its blocks in
the loop's own wait and never waits for it. One that ends, or writes what is no block, is started again after 1 s,
then 2, 4 and so on up to 5 minutes; a run of a minute starts the waits anew. What it said last stays. Starts,
ends and refusals are said on standard error, where the feed's own errors go too. A block that says what the last
one said changes nothing; a new one redraws only if a thing of the app is seen.

## Looks

A look is a file. The program names none: the shelf is what the folders hold. Shipped are `../looks/sets`
(Moulded, Keycaps, Low, Recessed, Glass, Skylight). Lines at the top of a look's file, above its first section:

| line | |
| --- | --- |
| `base = NAME` | the look it lies over (any look); the file then states only what differs |
| `order = N` | its place on the shelf, the lowest first; without it, after those that have one, by name |
| `offered = no` | not on the shelf; it keeps its key and can be asked for by name |
| `colours = NAME` | the colours file it takes, `looks/colours/NAME.toml` |
| `accent = NAME` | the accent it starts with (one of the eight), until you choose one |
| `settings = NAME` | the file of its settings pages (see "Settings pages") |
| `words = WORD WORD` | other names the search finds it by; a look over this one does not take them |
| `about = A LINE` | what it is, shown under its name in the search and on the card of "The first start"; not taken either |
| `chooser = N` | it has a tile on that card, at this place; a new desk is asked on the first; not taken either |
| `picture = FILE` | the tile's picture, a PNG or JPEG in `looks/pictures/` beside the look's folder; not taken either |

Skylight is a Windows-like one: a flat desktop, icons from the top left, rectangular window keys at the right. Its
bar is a taskbar over the whole bottom edge ("A bar over the whole width"). It is written in the first of `Segoe UI Variable Text`,
`Segoe UI` and `Selawik` that is to be had; Selawik is always (`looks/fonts/selawik`, SIL OFL, unchanged): the desk
reads the fonts beside its looks for itself, and installs none.

No key picks a look: the search, Settings, the right-click menu and the first start do (`--do 'look 2'` picks the
shelf's second). The first that is offered is the one the desk starts on
and goes back to. A person's choice (accent, glass, wallpaper, dock size) wins over the look's, in the look it was
made in ("Kept by look"); day or night is the person's and holds in all.

**A theme of your own with its own colours**, in `$XDG_CONFIG_HOME/omaplane` (under `~/.config` if unset):

```toml
# looks/dusk.toml: the look is called Dusk
base = moulded
colours = dusk
accent = indigo
```

```toml
# colours/dusk.toml: what it leaves out is grey
[accents]
indigo = "#7a5cff"
[day]
canvas = "#c9b6e4"
raised = "#d6c6ee"
well = "#c9b6e4"
face_hi = "#d8c9ef"
face_lo = "#c1add9"
[night]
canvas = "#221b33"
raised = "#2c2442"
```

Pick it where looks are: search "Look: Dusk", the ground's right-click menu, or `build/desk --preset Dusk`. Save a
file again and the desk shows it at once. A broken file is said with its line, and the last good one stays.

- **A look's own numbers:** write only what differs, under the section names of the base's file (`[day]` and
  `ambient = 0.45`, `[dial]` and `material = rubber`, `[glass-pane]` and `blur = 20`). A line naming a number the
  base does not have is said and skipped, so a file outlives numbers that go.
- **Colours:** `[day]` and `[night]` hold `canvas raised well face_hi face_lo ink mute disabled line outline thumb
  info edge edge_share warm cool` and, for an accent, `NAME`, `NAME_ink`, `NAME_text`; `[accents]` holds the
  eight by name (`orange indigo emerald amber yellow navy pink grey`: the places keep these names whatever colour
  a theme gives them). A look may also state any of these in sections of its own, over its colours file; your own
  `colours/NAME.toml` goes over both. Words stay readable whatever is written: ink, muted words, news and accents
  are held to 4.5 to 1 on their grounds (controls that are off to 2), mended where they fail, and that is said.
- **See-through panes:** `[see-through]` says which panes of the HUD are glass, one line a kind: `tabs`, `dock`,
  `search`, `menus`, `notices`, `dialogs` (the desk's own questions; not said: as `notices`), `map`, `models` (the
  AI models tab), `rows` (rows of keys and apps' panes; not said: as `dock`). `dock = 1` is the glass of `glass-pane`,
  `dock = glass-clear` that of `materials/glass-clear.toml`, `dock = 0` solid (also over a base that says glass).
  For the AI models tab the setting "Glass AI models tab" (As the look, Off, On) wins. See "Materials" for the
  glass files. Glass is the shipped look that states it.
- **The font:** `[font]` with `family = NAME` (`family = Segoe UI, Selawik`: the first that is installed) is what the
  interface is written in; a base's line holds until a file over it says another. Not said: the computer's own
  interface font (fontconfig's `system-ui`). A name that is not installed is said once, and fontconfig's choice for the
  first is used. A weight a font lacks is its nearest. Apps' own words are not touched.
- **Pictures of its own:** `[icons]` gives an icon's name a file, one line each: `folder = glass/folder.png`. The
  file is an SVG or PNG in `looks/icons/` beside the look's folder (your own look's in
  `$XDG_CONFIG_HOME/omaplane/icons/`); a name that leads out of it is left out and said. A name not listed, an app's
  too, is the computer's icon theme's, and `folder = none` gives back what the base drew. A picture that cannot be
  read is said once and the theme's is shown. The desk's names: `folder`, `folder-download`, `user-trash`,
  `user-trash-full`, `application-x-executable`, `application-pdf` (else as `x-office-document`),
  `x-office-document`, `x-office-spreadsheet`, `x-office-presentation`, `text-x-generic`, `text-x-script`,
  `text-html`, `image-x-generic`, `audio-x-generic`, `video-x-generic`, `package-x-generic`, `font-x-generic`,
  `omaplane-settings`, the settings window's (without it a cog is drawn), `omaplane-console`, the console's (without it
  its faders are drawn), and `omaplane`, the desk's own. Skylight adds `omaplane-start`, `omaplane-task-view` and
  `omaplane-models`, for its taskbar's keys.
  A picture changed on disk is taken up at the next start. Glass's and Skylight's are omaplane's own small 3D models,
  made with Blender by `../looks/icons/glass/render.sh` and `../looks/icons/skylight/render.sh`: Glass's are things
  of paper, plastic and metal, Skylight's rounded layers of clean colour seen straight on.
- **Things on the dock:** a line `NAME.mesh = FILE` in `[icons]` gives an icon a shape, and on the dock it is a thing
  resting on the dock's face: what you see is its picture, to the pixel, and under it lies the shade its shape
  throws under the desk's sun, by day and by night. Everywhere else, and until the file is read or if it is none,
  the picture lies flat; a picture you name for an icon takes the mesh of the look under with it, and
  `NAME.mesh = none` takes the shade away. Glass has them for `folder`, `folder-download`, `user-trash`,
  `user-trash-full`, `omaplane-settings`, `omaplane-console` and `omaplane`; at most eight a look. Skylight has none. The shade falls on the dock and what is behind it, not on other icons. A
  mesh is data alone: `OMSH`, u32 1, u32 the triangles (at most 4000), then three corners each of 8 bytes, i16
  x y z s of 32767: x y z are two sides of the icon, x right and y down from the picture's middle, z how far the
  thing stands off the face (never below 0); s is how solid it is (`../looks/icons/glass/mesh.py` writes it, z as
  the thing stands upright, without the camera's lean). The card draws their height as the sun sees them into one
  picture, only when the layer is drawn; at rest nothing is drawn.
- **Who throws a shadow:** `[shadow]` says of each kind of thing how much of its shadow it throws, 0 (none) to 1:
  `dock` the dock's pane, `dock_icons` the meshes on it (not said: 1). It is a share of what the look casts at all
  (`[overall] shadows`, the "Shadows" switch), so shadows turned off stay off. `stands` (not said: 0.15, in icon
  sides) keeps the dock's things low: one whose shape is deeper is pressed to that for its shade, so that a round
  bin throws as short a shadow as a flat folder.
- **The dock** is not a look's: a look names its bars under `[bars]`, and each is a file of its own (see "Bars").
- **Without a base:** a file in `looks/sets` without `base` states every number; one that does not is said and left
  out. A file of yours named as a shipped look (`moulded.toml`) changes that look; it needs no `base`.
- **Gone or broken:** take a look's file away and the look is gone; if it was in use, its base is shown, else the
  first of the shelf, as you left it (what you changed of the look that is gone is kept for it). What you change
  lies on top of a look and stays when its file changes; a preset may be based on any look. A look that lies over itself is refused and said once. With no look
  file that can be read, the program shows a plain grey look of its own and says so.

Your own files are taken up while the desk runs. The shipped ones are too when their folder is named
(`build/desk --values ../looks`, for work on them); else the desk keeps those it started with, since an update puts
files there that are for the next start. This is done with inotify, no polling: at rest nothing is read or drawn. `tools/looks.sh` checks it.

## The first start

A new install, one with no settings file and no remembered desk (`plane`, `open-apps`, `desktop`, `dock` in the state
folder), opens with one card in the middle: **How should your desktop look?** (`src/choose.blood`). It has a tile for
each look whose file says `chooser`, with its `picture`, its name and its `about`; the others, your own too, are names
under "Other looks". The desk behind and the card itself have the first of them on (Skylight). A press puts the look on the desk behind at once, so that the thing itself is judged, and
**Start** keeps it. `Esc` or the card's close key leave the look that is on. A press beside the card does nothing.

| key | |
| --- | --- |
| `Left` `Right` | along the tiles, the names, Start and the close key |
| `Up` `Down` | between the rows |
| `Tab` `Shift+Tab` | round all of them |
| `Enter` | puts the ringed look on; on the look that is on already, and on Start, keeps it |
| `Space` | puts the ringed look on |
| `Esc` | closes the card |

It is asked once: however the card goes, `chooser.asked = On` is written into the settings file. Until then nothing is
written, and a desk ended with the card up asks again. The card changes the look and nothing else (a new desk's console is there or closed
as the chosen look has it). With several screens it is on one, and the look changes on all. It comes again by
**Choose a look** in the search (`--do look.choose`) and by the key under the look's row in Settings
(Skylight's Personalisation has the pictures themselves instead).

**Checks and scripts are not asked:** not when the command line says what is to be done (`--do`, `--app`, `--keys`,
`--set`, `--preset`, `--change` and the like), nor in a hidden session (`tools/headless.sh`), unless it sets
`OMAPLANE_FIRST_LOOK=1`. `OMAPLANE_FIRST_LOOK=0` asks nowhere. `tools/first-look.sh` drives it.

**The pictures** are made by `tools/look-pictures.sh OUT`: each look that names one, in a hidden session with the
same made-up windows, files and icons, 640x400, under 100 KB. Look at them, then copy them to `../looks/pictures`.
The card shows them at 336x210. With `LOOK_PART=scenes LOOK_OUTPUT=1600x900` it makes the main README's larger ones
(`../docs/looks`).

## Switches

Keys `1` to `6` turn one part of the desk off or on; the same key takes it back. Each works beside the others.

| key | switch | off | |
| --- | --- | --- | --- |
| 1 | See-through | panes, bars and menus are solid | the look's |
| 2 | Shadows | none are cast, a thin line in their place | the look's |
| 3 | Raised | keys, cards and controls are flat | the look's |
| 4 | Round corners | square | the look's |
| 5 | Flat desktop | the 3D desk (the setting `app.flat`) | the look's |
| 6 | Movement | windows and panes are there at once ("Reduced motion") | yours, in every look |

They are also a row under the look in Settings, in the search by their words, and `--do 'look.switch shadows off'`
(without `on` or `off`: the other way). The keys work on a flat desktop too, where the other bare keys are dead, while
no app has the keys.

The first four are finish only, never layout: they lie over the look's numbers, which are not written over, are kept
by look (`look.Glass.switch.shadows = Off`), and "Restore the look" puts them back. A look's file says in
`[switch.see_through]`, `[switch.shadows]`, `[switch.raised]` and `[switch.corners]` how it comes (`comes = 1`: on)
and, as `section.key = value` lines, what the numbers become when it is turned the other way; a see-through pane may
name its glass (`see-through.dock = glass-dock`). `overall.shadows` (percent of every shadow that is cast) and
`overall.square = 1` (every corner square) are there for them. A look that states a switch states all of it, in
place of its base's lines. One that says nothing gets a general rule: no shadows, `overall.depth = 0`, square
corners, solid panes. A switch that would do nothing in a look is not offered there, and its key says so.

`[switch.tinted]` is no key's: it says what the setting "Glass" (`app.tinted`, Clear or Tinted) makes of the
numbers, and a look without it (all but Glass) is not offered the setting. Glass switched see-through off is solid,
tinted or not.

## Bars

The dock is drawn from the bar file of id `dock` in the look in use, and a bar along the top edge from the one of
id `top` (see "A bar along the top edge"). A look with `dock = none`, or no line, has no dock (the map, the switcher
and the apps' actions go on). No other id is drawn yet, and in a look without a `top` bar the clock, the sound and
the AI models are the program's own tabs.

A bar (a dock, a tab, a taskbar) is a pane held to an edge of the screen with pieces in a row, and it is a file of a
theme: `looks/bars/NAME.toml`, or your own in `$XDG_CONFIG_HOME/omaplane/bars/`. A look names its bars:

```toml
[bars]
dock = glass-dock     # the bar's id (its settings are dock.NAME) = the file's name; `dock = none`: no such bar
```

The file's lines are those of a look (`[section]`, `name = value`, `#`). `[bar]` is the pane. `[set.NAME]` is
something a person may set. Every other section is a piece, in the order written; `piece =` says what it is
(`apps` in the dock; `words`, `key` and `space` in the bar along the top; `line` is read and checked but not
drawn). `base = NAME` above the first
section lays the file over another bar's, and it states only what differs; a file of yours named as a shipped bar
needs none. `../looks/bars/glass-dock.toml` is an example.

| Value | Written as |
|---|---|
| a number | always a formula: `+ - * / ( )`, `round floor min max`, `if(a, b, c)` (b unless a is 0) |
| what a formula may name | this bar's settings; `screen.w screen.h look.radius look.corners clock.hours clock.seconds tab column`; `yes no start middle end top_left top top_right left right bottom_left bottom bottom_right`; in `grow_to` and `grow_reach` also `icon`, the picture's side at rest |
| `place`, `show` | the settings' words: `bottom`, `top left`; `never`, `while moving`, `at the edge`, `always` |
| `click right middle double wheel hover shift-click ctrl-click` | an action's line, as `--do` takes it; `{app}` is the app |
| text (`title`, `say`, `sign` ...) | the rest of the line, with `{readings}` |

A setting: `title`, and either `from`, `to`, `start` (plain numbers), or `kind = switch` and `start = yes`, or
`choices = Left | Centre` and `start = 1` (the first is 0); `short` (where there is little room) and `words` (what
the search finds it by) may be said. Its name is small letters, digits and `_`, and not `show`, `place`, `stays` or
`order`, which every bar has, nor `icon`.

A dock that says `full` is a bar over the whole width (below).

**What the dock takes from its file** today: of `[bar]`, `title words place show stays order padding margin radius
room` (see "Room for bars");
of its `apps` piece, `icon plate tile dot gap split squeeze line_share line_inset ends_grow label label_gap label_solid
label_tint label_tail label_fade count
grow_to grow_reach bounce bounce_ms bounce_every bounce_most bounce_asks menu options ends new_window show_all hide remove remove_past drop_files
menu_tail click middle right drag` (`new_window`, `show_all`: the words of those two rows of a key's menu, Glass: the
Mac's "New Window" and "Show All Windows"; `hide`: a row that puts the app's windows into its key, `apps.hide`, shown
only where the file has the words; `remove` with `remove_past` (a
plain number of px): a kept app's key dragged that far from the dock goes with the pointer, says the word, its place in the row closed, and let go
there is no longer kept (`Ctrl+Z` takes it back); `drop_files = yes`: the desktop's files let go on an app's key open
there, where the app takes their kind, and on the bin's go to the Trash; `line_share` above 0: the line between the parts is 1 px of the ink at that share,
ending `line_inset` inside the pane; `ends_grow`: the pictures of the places at the end are that much larger;
`label_solid = no` with `label_tint`: the name's plate is a pane of the dock's glass with that share of white, at
night near black; `count = no`: no number of open windows on a key or after its name); and the setting `size`. The other names are read and kept for later.

**What the hand does** on an app: `click`, `right`, `middle` (without a line, nothing), and `drag = order` (without
it, keys are not dragged). A file is a stranger's, so it may name only: `apps.press apps.front apps.hide apps.new apps.keep apps.move
apps.menu apps.files apps.place dock dock.option view.back view.home view.desktop view.windows view.all view.straight view.set view.pan
search night sound.volume sound.mute sound.output sound.input open settings`. Any other (`quit`, `app.start` ...)
breaks the file: it is said with its line. The keys of the dock and the rest of an app's menu are the program's.

**A person's settings** are lines of `settings.conf`, `dock.NAME = value`, only those they set: `dock.size = 96`,
`dock.show = At the edge`, `dock.place = left`, `dock.dots = Off`, `dock.grow = On`, `dock.large = 96` (Glass). Without a line the file's `start` (or its
`place`, `show` ...) counts. Each is kept for the look it was set in ("Kept by look"), and stays while that look's dock has no such
setting. `--back dock.size` (or "Put back" in the settings window) takes the line out.

**To change the dock**, write the lines that differ into a file of your own named as the shipped one:
`$XDG_CONFIG_HOME/omaplane/bars/glass-dock.toml` for Glass, `bars/skylight-dock.toml` for Skylight,
`bars/dock.toml` for the other shipped looks. It is
taken up while the desk runs. For example:

```toml
[bar]
margin = 20
[apps]
dot = 6 * dots
middle = apps.menu {app}
[set.size]
start = 80
```

A name the program does not know is said and skipped, and so is a menu's row that means nothing and an action a
theme may not name: the rest of the bar stands. A wrong value breaks the file: it is said with its line, and the
last good one stays.

### A bar along the top edge

`[bars] top = glass-top` (Glass has it, `../looks/bars/glass-top.toml`): words and signs over the ground, with no
pane of its own, as the Mac's menu bar. It is on every screen. Filled and tiled windows end under it and none goes
under it (`room = yes`), an app's own full screen covers it, and it stays when the desktop is shown.

| Of `[bar]` | Says |
|---|---|
| `tall`, `room` | its height; whether windows leave it that |
| `padding`, `padding_end` | from the left edge to the first piece's ink, and from the right |
| `capsule capsule_pad capsule_light capsule_dark` | the shape behind the key whose menu or pane is open: its height, how far past the ink, how strong under white words and black |
| `drop` | how far under the bar a menu or a pane hangs |
| `white_under` | the words are white where the ground behind the bar is darker than this grey (0 to 255), else black; one choice for the whole bar |
| `shade shade_from shade_to` | under white words the ground is darkened by `shade` (0 to 1, a formula of `behind`, the ground's grey in that column), full down to `shade_from`, gone at `shade_to` |
| `veil veil_from veil_to` | the same under black words, veiled with white |

A piece: `at` (`start`, `middle`, `end`), `gap` (the room before it, to its left), and `shown = 0` to leave it out.

- `space`: room of `wide` with nothing in it.
- `words`: `say`, `size`, `weight`, `else` (when `say` comes to nothing). In `say`: `{app.name}` (the app in use),
  `{day}` and `{time}` (as the clock says them: 12 or 24 hours, seconds), `{time:FORM}` (`yyyy MMMM MMM MM M dddd
  ddd dd d HH H hh h mm AP`), `{time:date}` (the date in short as the person's region writes it, by `LC_ALL`,
  `LC_TIME` or `LANG`: 1/2/2027 in `en_US`, 02/01/2027 in `en_GB`, 2027-01-02 where the region is not known), `{time:day-date}` and `{time:long-date}` (the long date without and with
  the year, day before month where the region says so). Dates in words (Files' list, its preview, Get Info, Quick
  Look, the tooltips, the clock's tab) go by the same region: "December 30, 2026 at 4:42 PM" in `en_US`, "30 December
  2026 at 16:42" in `en_GB`, with the month in short ("Dec") where the long date has no room in its column.
- `key`: a sign, `strokes = x y x y | x y ...` (lines in a box of 32) or `sign = {sound.sign}` / `{models.sign}`
  (the computer's speaker; the models' chip, only where there are models), with `wide` (its room), `icon` (the
  box's side) and `stroke` (the lines' thickness). `picture = NAME`: an icon's name (`[icons]`), drawn in place of the
  strokes in a bar over the whole width; the strokes stand until it is loaded.
  `off_ink` (0 to 1; Glass: 0.75): with no sound output the speaker and its cross are that share of the bar's own ink,
  white or black with its words, and not the theme's pale grey.
  `sign = {wifi.sign}` and `{battery.sign}` have a key only where the computer has Wi-Fi or a battery: the kernel's
  files are read every 30 s and nothing is run. Wi-Fi's strokes go by its strength (`strokes`, `strokes_mid` under
  two thirds, `strokes_low` under one third, `strokes_off` with no network); the battery's charge is a thick line
  over its strokes, `fill = from height to`. `OMAPLANE_MACHINE` is a folder read in place of `/` (the checks).
- `click` and `right`: an action's line. `open month`, `open sound` and `open models` hang that pane under the key;
  the clock's or the sound's tab is not there then. The wheel over the sound's key is the output's volume.
- `menu = Words > action | - | Words > action`: a menu the key opens (`-` starts a group). `menu = {app.menu}` is
  the menu of the app in use's window, and `else_menu` what it is with none in use. An app's own menus cannot be
  had: the row of menus is the desk's own actions (below).

#### Menus

A `words` piece with `say` and a `menu` or `else_menu` is a title of the bar's row of menus, as `file` to `help` in
`glass-top.toml`. `menu` is used while an app's window is in use, `else_menu` on the desktop and the desk's own
windows (where `window_menu` does not apply, below). A row that can do nothing now is left out, and a title without rows is not shown. Short of room, titles go
from the right; the first stays. With a menu open, the pointer on another title opens that one, and so do `Left` and
`Right` (in a submenu `Left` goes back first).

| In a row | Means |
|---|---|
| `{window}`, `{app}` in the action | the window in use and its app; the row is left out without one |
| `{a/b}` in the words | `a` while what the row switches is off, `b` while it is on: the window's full screen (`app.maximize`), `fullscreen`, `view.windows`, `view.desktop`, `night` or `hud.arrange` |
| `Head / Name` | `Name` in the submenu `Head` |

A row that is only one of these is the desk's own, words and all: `{history}` (Undo, Redo), `{recent}` (the apps
started and the files used of late; none where recent things are switched off), `{quit_apps}` (the open windows by
app, each asked about before it is closed), `{close}` (the window
in use), `{windows}` (its app's windows, the one in use ticked), `{desks}` (the window to another desktop: `Move to / {desks}`), `{new_folder}`, `{info}`, `{paste}`, `{copy}`, `{quick_look}`,
`{sort}`, `{clean_up}` (the desktop folder), `{close_short}` (`{close}` said "Close"), `{file:…}` (above). There is no row that copies or pastes inside an app: the desk sends
apps no keys of its own.

`{edit:undo}`, `{edit:redo}`, `{edit:cut}`, `{edit:copy}`, `{edit:paste}` and `{edit:select-all}` are the rows of an
app's Edit menu (Glass's bar has them): the action `app.edit` sends the app in use the keys it knows. Copy and Paste
are Ctrl+Insert and Shift+Insert, which terminals take too; Cut is Shift+Delete; Undo, Redo and Select All are Ctrl
with the layout's own Z and A. A terminal, and an app whose installed entry is not known, has Copy and Paste alone;
on a layout with no Z or A those rows are left out. A theme's file places the rows and cannot name `app.edit`.

#### A window's own menus

A window may give menus of its own: a list of rows under a menu's name (`file`, `edit`, `view`, `go`), each with
its words, action, key, whether it can be used and whether it is ticked (`src/window_menus.blood`). The list knows no
look. A look's files say where it shows: in a top bar, a title with `window_menu = NAME` shows the rows of that name
of the window in use, in place of its `menu`. Rows that cannot be used stay, pale; a title the window has no menu for
is not there. A title with `window_menu = others` stands for the window's other menus: one title each, by the menu's
own. A look that names none shows what it showed before. Glass names all four and `others`; no other look's bar shows
them (an app of one file then has a sign in its title bar, "Apps in one file").

| Window | Gives |
|---|---|
| Files | File (with Find, and Stop Copying while there is a copy), Edit, View (icons or list, sort, hidden files, the preview pane), Go (back, forward, up, the places): `files.do` on that window |
| The viewer | File, Edit (turn), View (size), Go (previous, next, first, last): `viewer.do` |
| Settings | File (close), Edit (Undo, Redo, Find), View (back, forward, the pages): `settings.do what=back\|forward\|find` |
| An app of one file | File (close), Edit (Copy, Paste, while it runs; with a box of text also Undo, Redo, Cut and Select All, which the desk does itself): `app.edit`, and the menus it says of itself ("Apps in one file", `app.menu_row`) |

Other programs' menus over D-Bus are not read. Tried with Qt 6.12 and LibreOffice (gtk3): both hide their own menu
bar as soon as anyone on the session bus owns `com.canonical.AppMenu.Registrar`, even under a compositor that takes
no rows (tried under sway). LibreOffice brings it back when the name goes; Qt does not (it asks once and keeps the answer,
`QGenericUnixTheme::isDBusGlobalMenuAvailable`). So omaplane does not take the name: on a desktop it shares the bus
with, it would strip programs outside it, and a look with no top bar would leave a Qt program with no menu at all.

The person's settings are `top.show` (`Never` gives the clock and sound tabs back), `clock.hours` and
`clock.seconds`; `clock.show = Never` and `audio.show = Never` leave their keys out. Where a tab would lie
(`clock.place`, `audio.order` ...) does not count while the bar has the key, and the lines are kept.

### A bar over the whole width

A dock whose `[bar]` says `full = yes` is a bar over the whole width of the screen's bottom edge, `tall` high
(16 to 128). Its `apps` piece is still the dock, with what a press, the right button and a drag do; beside it stand
pieces as in the bar along the top (`words`, `key`, `space`). `../looks/bars/skylight-dock.toml` is one, the bar of the look
`Skylight`.

- A `key` that says `field = H` is drawn as a search field `H` high across its room, 2 in from each side: a pill
  (`field_fill`, `field_line`, the darker `field_foot` at its foot, each also `_night`), its sign at the start and
  `say` after it in the quieter ink. Skylight's `[search]` is one, beside Start: it opens the pane of apps, whose
  field has the keys. The person chooses field, sign alone or none (`[set.search]`, `dock.search`), so `wide`,
  `field` and `shown` of that piece are formulas of the setting.
- Every piece and the apps' row take `at`: `start`, `middle` or `end`, a formula, so a setting of the file may
  say it (`[set.align]` with `choices = Left | Middle`, and `at = align`; the person's `dock.align` wins). The
  middle is the middle of the screen. The apps' row stands among the pieces in the order written.
- `[bar]`: `room = yes` has filled and tiled windows end at its top edge; `line = yes` draws a line of 1 px along
  that edge (`line_colour`, `line_colour_night`: its own colour); `drop` is how far over the bar the pane a key opens (`open month`, `open sound`) hangs. It has no
  `margin` and throws no shadow. It stands at the bottom wherever `dock.place` has put a dock, is not carried, and
  `dock.show` hides it as a dock.
- Of `apps`: `button` (a key's side; `gap` is what is between two), `icon`, and the running mark, a short line at
  the key's foot: `mark_wide`, `mark_wide_active` (under the app in use, in the accent), `mark_high`; `mark_plate`
  is the corner of a flat plate under the pointed key and the one in use (0: none). A minimised window stays in its
  app's key. Keys touch: each has half the gap beside it. `group_edge` shows a second edge on the plate of an app
  with several windows, in place of their number; `press_icon` is the share a held key's picture shrinks to;
  `mark_wide_asks` is the mark under an app that asks, and `flash = 0` marks no app that asks (Skylight's taskbar
  settings: Smaller taskbar buttons, `dock.small`, Show badges on taskbar apps, `dock.badges`, and Show flashing on
  taskbar apps, `dock.flash`; combining and another edge have nothing behind them and are not offered). `mark_colour`, `plate_colour`, `asks_plate`, `asks_mark`
  (each also `_night`) are colours of the bar's own, and so are `mark_colour_active` (the mark under the app in use,
  else the accent), `plate_line` (a line round the flat plate) and `plate_foot` (its darker foot); `keep` and `unkeep` are the words of the app menu's row.
- `words` with `under` says a second line, both ending at the same place. A `key` or `words` acts when the button is
  let go on it, by `click` and `right`; `menu` is not opened there. A `key` with `only_pointed = 1` draws its sign
  only while the pointer is on it (the show-desktop line).
- A right click beside all of them opens the bar's menu (`menu` of `apps`) over it.
- `right_menu` of a `key` of that bar: a menu its right click opens over it, written as `menu` is (`head / words`
  puts a row in a submenu).

**What shows over a key the pointer rests on** (`src/tips.blood`; its rules on plain data, `src/tips_lay.blood`), each
off where `[bar]` says no wait:

- `preview_after` (ms): a key of an app with open windows shows a card a window over the bar, its sign and title over
  its live picture, centred on the key and kept on the screen. On another such key the cards change at once; off keys
  and cards they stay `preview_grace` ms, so that the pointer can reach them. Windows too many for the screen get
  smaller cards, and narrower than `preview_least` they are a list of titles. The card pointed at is lit and has a
  key that closes its window (the app's own question comes as usual); a press on it goes to the window, a minimised
  one too. No key is taken from the app that has the keys; a press on the bar or beside, or a key typed, takes them away.
  With `preview_peek = yes` the card pointed at shows its window alone: the others are clear until the pointer leaves.
- `caption_tips = Close | Maximize | Minimize | Restore Down`: the keys of a window's title bar say these under the
  resting pointer (none: they have no names).
- `tip_after` (ms): any other key says its name on a plate (a piece's `tip`, which may have the {readings} of `say`;
  an app's name), in place of the dock's `label`. A key the dock's keyboard is on shows it, or its cards, at once.
- `preview_fade`, `tip_fade` (ms; none with reduced movement), and the sizes and colours (`_night`) of the cards
  (`preview_wide`, `preview_tall`, `preview_picture_wide`, `preview_picture_tall`, `preview_over`, `preview_icon`,
  `preview_size`, `preview_round`, `preview_close`, `preview_row`, `preview_fill`, `preview_line`, `preview_lit`,
  `preview_close_fill`, and `preview_strip`: the picture is then the whole window, its title bar a plate of this colour) and of the plate (`tip_tall`, `tip_pad`, `tip_over`, `tip_size`, `tip_round`, `tip_fill`,
  `tip_line`).

Its menus: `jump = yes` of the apps' piece makes a key's menu Windows' jump list (the app's picture and name, which opens one more
of it; pin or unpin; close window or windows; no rows of its windows and no "Show all windows", which the cards and
the key already do). The piece's `signs = yes` gives its rows and the bar's own menu their signs (`[row_signs]`),
`sign_words` is where their words start, and `window_signs = yes` (Glass) gives a window's row alone its sign, after
its tick. Skylight's bar menu is Task Manager (`monitor.open`, System Monitor; a row that presses an app
which is not installed is left out), a line and Taskbar settings. `bar_menu_wide` and `bar_menu_gap` of `[bar]` are the least width of the bar's own menu and how far it
stands off the bar, its left edge at the pointer. A key with `sign = {notices.sign}` is there only while there are notices or do not disturb is on, with
`strokes_off` then; the switch is asked once and is then as the desk last read or set it.

`tools/taskbar.sh` tries it.

### A pane of apps

A look that names one (`[bars] launcher`, Skylight: `../looks/bars/skylight-start.toml`) has a pane of apps over its
bar: the action `open launcher`, which that bar's Start key does. A look without the file opens the search instead.

- It stands at the left edge when the apps' row is at the start of the bar, else in the middle of the screen, `drop`
  over the bar; on a smaller screen it is shorter (`share` of the screen over the bar) and scrolls. It rises from
  behind the bar in `open_ms` and goes in `close_ms`, on the look's curves; at once with reduced movement. Closed, it
  costs nothing.
- The file is a bar's: `[bar]` is the pane (`wide`, `tall`, `margin`, the heights of `head`, `foot`, `field`,
  `heading`, the sizes, the colours by day and night). `piece = grid` (`list = pinned`) and `piece = index`
  (`list = all`) are its sections (`menu` of that one: rows before the apps, a page where one has a submenu),
  `piece = key` a key of the foot (`at = start` or `end`) with `click` or
  a `menu`. `{restart}` and `{quit}` in a menu are the desk's own two ways out; a look's file can name no other
  command.
- All apps are shown as the View key beside "All" says, one of three, the person's choice kept by look
  (`launcher.view` in the state folder; `view` of the file until then). **Category** (Skylight): a tile for each
  category with up to four of its apps' pictures (more: three, and the next four small); a press opens it, the back
  key or `Esc` returns. The categories come from the desktop entries' `Categories` (`category_of` in
  `src/start_lay.blood`); one with fewer than `least` apps is gathered in "Other", which stands last, after the
  others by their size. **Grid**: every app in cells, by name. **List**: by letter.
- While it is up the bar's key that opened it keeps its plate. Its field shows no caret over the placeholder.
- With something typed (`found = yes`, `src/start_found.blood`) the foot goes and the body shows tabs (All, Apps,
  Settings); at the left the best match large over the groups Apps, Settings and Actions; at the right the chosen
  one's picture, name and kind over what can be done with it (Open, the app's own actions, pin to Start and to the
  taskbar; a switch's Turn on or off, Open in Settings). A result that is no app has a sign, never a letter tile;
  `inner = no` leaves out the settings of single parts of the look ("Alerts: Corner"). `Right` at the end of the
  letters goes into the actions, `Left` or `Esc` back. With `found = no` the body shows the search's plain rows.
- The field has the keyboard at once. The arrows and Enter work with nothing typed and with
  something; Esc, the Start key or a press beside closes it.
- A right click on an app opens a small menu: open, pin to the pane, pin to the taskbar. The pinned apps begin as
  the dock's kept ones; once changed or dragged into another order they are the person's own list
  (`launcher` beside the dock's, in the state folder).

`tools/start.sh` tries it with made-up apps.

**Recent things** (`[bar] recent`, how many are seen; Skylight, `Recommended`): between the pinned apps and all, two
in a row, the latest first, each with how long ago (`recent_when`). They are the apps the search's and the pane's
history says were started (`$XDG_STATE_HOME/omaplane/launch-history`) and the files of the desktop's list of recently
used ones (`$XDG_DATA_HOME/recently-used.xbel`, which programs write as they open files): both are only read, the
list once each time the pane comes, files that are gone or hidden left out. With more than are seen, a key shows all
of them. `recent = 0` in the person's own file takes the section away, and the setting "Show recently opened items"
(`app.recent`, On; Skylight: Personalisation > Start; Glass: Desktop & Dock) switched off takes away apps and files
in every look, and the list is then not read at all.

**Folders of pins** (`[bar] folders`): a pin dropped in the middle of another (`folder_join`, that share of its width)
makes a folder of the two, and one dropped on a folder goes in; toward a cell's side it only moves there. A press
opens it under its name, which a press lets be typed (Enter keeps it, Esc drops it); an app dragged off its plate
leaves, and a folder with one app left is none. They are kept in the pinned list's file, one line each that begins with
an empty field, which an omaplane without folders passes over.

**A pinned app's rows** (`[bar] pin_words`, Skylight): Move to front, left and right where that moves it; Unpin from
Start; Open file location; Pin to or Unpin from taskbar; the app's own actions. Each group has a line over it and each
row its sign (`menu_signs`, `sign_*`), `menu_wide` wide. A folder's rows move it and rename it.

### A pane of tiles: the Control Centre

A look that names one (`[bars] control`, Glass: `looks/bars/glass-control.toml`) has a pane of tiles, opened by a key of
its top bar (`click = open control`). The file is a bar's: `[bar]` is the pane, with the grid (`cell`, `gap`, `columns`,
`inset` from the right edge, `drop` under the bar), the sizes and the colours; every other section is a tile, in the
order they take the first free place.

- `piece = round` (one cell), `wide` (two, a disc with a name and its state), `list` (the same, opening its choices in
  the pane), `slider` (a row), `media` (two by two, previous, play and next).
- `shows` is a word of ours, never a command: `wifi`, `bluetooth`, `dnd`, `nightlight`, `awake`, `night`, `mic`,
  `volume`, `brightness`, `power`, `output`, `media`. `brightness` (a slider) is the light of the screen with the
  focus, by the screens' commands of the Displays page and `omarchy-brightness-display`; left out where that cannot
  be set, and the screens are read only while the pane is open.
- `strokes` (and `strokes_on`, a slider's `strokes_high` and `strokes_more`) are its sign, `name` its words, `sign_on`
  its colour when on, `page` the settings page a right click opens, `press = disc` switches by the disc alone, `chevron = 1` gives a tile of a plate a right half with a chevron that opens that page,
  `more = output` gives a slider the list of outputs.

A tile whose program or device is not there is left out and the rest close up. Omarchy's rows, and `nmcli` and
`bluetoothctl` for Wi-Fi and Bluetooth (on or off and what is connected, nothing scanned for), run only while the pane
is open and under the same guard as on the settings pages. Esc closes it (out of a list first); the arrows and Space
go through the tiles. `tools/control.sh` tries it against made-up commands.

Wi-Fi and Bluetooth are switched by a press on their disc alone: `Ctrl+Z` takes back the other tiles, never those two.
The Wi-Fi disc asks before it takes the computer's only connection away, in every look. The Mac does not ask; a
computer may be reached from afar.

**Lists in the pane.** With `lists = 1` on a tile with a `chevron`, that half lists the networks (Wi-Fi) or the
devices (Bluetooth) in the pane, under a head that goes back: the settings pages' own rows and rules ("Wi-Fi and
Bluetooth"), the password typed there too. Networks are asked for, and devices looked for, only while the list is
open. The wheel moves it a row at a time. Forgetting a saved network is on the settings page.

A file may give the pane another shape (`looks/bars/skylight-quick.toml`, Skylight's quick settings):

- `radius`: all lies on one plate with this corner, `padding` in from its edges. `foot` is a strip at its foot; a
  `piece = key` stands in it (`strokes`, `click`). One with `say` is a capsule of those words under the last tile. One called `edit` is the pencil: on, a press on a tile leaves it
  out (a line at its corner) or takes it back (a cross), which is the setting `quick.wifi`, `quick.bluetooth`,
  `quick.power`, `quick.nightlight`, `quick.dnd` or `quick.night`; kept, and heeded by every look's pane.
  One called `battery` is the computer's charge at the foot's left, its picture filled as `fill` says (as the top
  bar's) with the percent beside it; left out on a computer with none.
- `tall` a tile's height where it is not `cell`, `under` the room under it for its name (a `round`, `wide` or `list`
  tile is then one cell and switches by a press anywhere on it), `corner` the tile's corner.
- `slider_tall`: each slider has a row of this height, without name and state; `knob` is its knob.
- `rows`: the most rows of tiles at once (0: all). The others are on further pages, each with a dot in the right
  margin; a press on a dot or a notch of the wheel turns. Skylight has two rows, and on the second page the
  microphone's mute and Stay awake, which the pencil cannot leave out.
- Colours: `edge` (the line round a tile) and `foot_face` beside the others. Any colour and share may have a
  `_night` of its own, and a colour the file does not say is the theme's.

Where the key that opens it is on the bar over the whole width, the pane hangs over that bar (`inset`, `drop`), and
`[move_pane]`'s `dy` brings it up from behind the bar.

### The month as a pane

A look that names a file for it (`[bars] month`, Skylight: `looks/bars/skylight-month.toml`) has the clock's key on a
bar open the month as a pane instead of the clock's tab: a head (`say`), the month's name with the two ways to the
months beside it, the days' names and six weeks, today in a round mark (`width`, `head`, `title_tall`, `names_tall`,
`row`, `mark`, `size`, `padding`, `foot`; `inset`, `drop`, `radius`; `head_weight`, the head's words' weight;
`ways_filled = 1`, the two ways as filled triangles; `fold = 1`, a key in the head that folds the month away under
it). The keys, the wheel, the week numbers and the
first day of the week are the clock's. A look that says `[desk] week_system = 1` (Skylight) starts the week as the system's
setting does (`locale first_weekday week-1stday`, asked once, Sunday where it does not say Monday or says
nothing) until the person says a day; other looks start it on Monday. `tools/taskbar.sh` tries both panes.

**A Focus session** (`session`, the foot's height; 0: no foot): less, the minutes (`session_mins`, `session_step`),
more and "Focus" under the month. "Focus" switches Omarchy's do not disturb on for that time; the foot then says
what is left and has "End session". At the end do not disturb goes off again, unless it was on before. The end time
is kept in `$XDG_STATE_HOME/omaplane/focus`, so a restart goes on with the session, and one that ran out meanwhile
is ended by the next start. It ends within a minute of its time. The words: `session_unit`, `session_start`,
`session_end`, `session_left`.

**A message of the desk's own** ("not renamed: …", a switch turned) is a line at the foot of the screen.
With `[desk] message_card = 1` (Skylight) it is a notice at the bottom right, as Windows shows one: the app line, the
title (up to the first colon) and the text. `message_wide`, `message_inset`.

**The notices over it.** Where the month's file says `notices` (the head's words; Skylight: "Notifications"), a second
plate stands `notices_gap` over the month, as wide, and comes and goes with it. They are Notification Center's notices
with its rules (below): Omarchy's two files, only read and only while the pane is open; cleared here only; nothing of
a notice is run, and a press on a card brings forward the windows of its app, if it is open. An app's icon and name,
then a card for each notice (the time it came, title, words), the newest app first. "Clear all" (`clear`) stands in
the head, and a key on a card's corner while it is pointed at clears that one. With none the pane is the head and
`none`, as low as that; with some it is as high as the room over the month (`notices_fill = 0`: as high as they are),
and the wheel over it moves one notice at a time where they are more than fit. A key with the sign `bell` (`bell_on`
when on) shows and switches Omarchy's do not disturb, the setting of the Control Centre's tile; where the computer
has none, or the file says no `bell`, there is no key. `notice_name`, `notice_in`, `notice_time`, `line`, `lines`,
`pad`, `corner`, `icon` are the cards' sizes. Under a bar of the top edge there is no such pane. The taskbar's clock
says nothing of new notices: nothing remembers what was seen, and the files are not read while it is closed.
`tools/notices.sh` tries it.

### The AI models as a pane

A look that names a file for it (`[bars] models`, Skylight: `looks/bars/skylight-models.toml`) has a bar's key for the
AI models (`click = open models`) open them as a pane of its own, not as what hangs from a tab: a head with the title
and a line under it, then all the AI models tab lists, in the look's rows, keys, meters and scrolling. It stands in
from the right edge, over the bar of the whole width or under that of the top edge, comes and goes as the bar's other
panes do (`[move_pane]`), and closes by `Esc`, a press beside or its key. As sections fold it keeps its foot and grows
upwards, and on a low screen it is no higher than what the bar leaves. `[bar]`: `width`, `inset`, `drop`, `radius`,
`head`, `size` (the title's), `foot`. It is of the glass of the bar's panes, unless the look's `[see-through]` or the
setting "Glass AI models tab" says otherwise. Without the file the key's pane is the tab's (Glass).

The key is `sign = {models.sign}`: the chip, with a dot when something runs. With `strokes` of its own the piece draws
those instead of the chip, and the dot at their corner. There is no key where there are no models.
`tools/models-tab.sh` tries it in Skylight.

### Notification Center

`looks/bars/glass-notices.toml` (`[bars] notices`): a press on the top bar's clock (`click = open notices`), the
search's row "Notification Center" or the action `notices` brings it in from the right edge, on the screen asked; the
same again, Esc or a press beside closes it. A look without the file shows the month there.

The notices are Omarchy's: its shell stays the notification service, and only its two files in
`~/.local/state/omarchy/notifications/` are read, while it is open (history.json keeps 100 closed ones for a day;
codes are already hidden there). They are stacked by app, newest first; a press on a stack unfolds it; the key on a
card's corner and the header's keys clear them **here only**, until omaplane is started again, since Omarchy has no
way to clear its history. A press on a card brings forward the windows of the app it is named after, if that app is
open (a pointed card says so on a key at its foot, where `[bar] card_key` has a word); nothing else of a notice is run, shown as markup, written to disk or said in the log. A new one shows at the
next turn of the desk (at the latest when the minute turns). With `[bar] none_plate = 0` the words
of an empty pane stand alone over the wallpaper. Where the panes are not
see-through glass, each card and widget has a solid plate of its own.

`[bar]` holds its sizes, words, colours and the time it takes; `edit` is the word of the key under the widgets that edits the desktop's ("Widgets on the desktop"). `[calendar]`, `[clock]`, `[load]` and `[battery]` are
the widgets (`piece = round`: small, two beside each other; `wide`: a row, `tall` high), in that order.
`tools/notices.sh` tries it, and the pane over Skylight's month, with a made-up home and made-up notices.

### Banners

Omarchy's shell keeps an ordinary notice off a full screen: it writes it to `history.json` with
`closed_reason = fullscreen` and shows nothing. With omaplane full screen that notice would be seen by nobody, so
omaplane shows it, where the look names a file for that (`[bars] banner`: Glass `looks/bars/glass-banner.toml`, after
the Mac's, top right; Skylight `looks/bars/skylight-banner.toml`, as Windows' toast, bottom right over the taskbar;
the other looks have none). Only a row written since omaplane started, with that reason: never one kept off by do not
disturb (`silenced`), one that was on a screen, or one from before. A code stays as hidden as the file has it. What
the shell does not write at all (transient ones, `notify-send` with no app name) cannot be shown.

A card comes in from the right edge (`open_ms`, `ease`: how sharply it slows), leaves after `stay_ms` (`close_ms`),
and stays while the pointer is on one; at most three are seen, the others wait (twelve at most). The key on its
corner takes the banner away (the notice stays in Notification Center); a press on a card does what it does there. It
never takes the keyboard. They are on the screen in use when the first comes. `[bar]`: `bottom = 1` from the bottom
up, `app_line = 1` the app's sign and name over the title; the other sizes, words and colours are Notification
Center's. The shell's folder is watched (inotify) and the file looked at no more than twice a second; nothing wakes
while nothing is written. The switch "Banners over full screen" (`notices.banner`, on) is on Settings' Notifications
page. `tools/notices.sh OUT banners` tries it.

**Day and night by the hour** (`app.night = Auto`, the third choice beside light and dark): light from `app.day_from`
(7:00) and dark from `app.night_from` (19:00), both the person's to set; Omarchy gives no sunrise or sunset to go by.
A timer on the machine's own clock wakes the desk at the hour, also after sleep and when the time is set; nothing is
asked over and over. Light or Dark, there or by `night on` and `night off`, ends Auto. An omaplane without it passes
over the line `app.night = Auto`.

### Signs of other programs

Programs that put an icon in the "system tray" (chat, sync, VPN, music; StatusNotifierItem on the session bus) show in
a look whose bar file has a `piece = signs`; a look without one never talks to the bus for them. Skylight
(`skylight-dock.toml`) has `fold = yes`: one chevron, there only while there is a sign, opens a pane of them over the
bar (`cell`, `columns`, `pad`, `over`, `round`, `icon`; the action `open signs`). Glass (`glass-top.toml`) has a key
each, left of the desk's own, and leaves out those that say they are passive.

A left press is the program's `Activate` (one that is only a menu, or cannot be activated, opens its menu; with
`menu_first = yes`, as in Glass, every one that has a menu), the right
one opens its menu as rows of the desk's own, with submenus, separators, dim rows and ticks (`ContextMenu` where it
has none), the middle one is `SecondaryActivate`. A row sends its program its own `clicked` and does nothing else.

The desk is a host only: the watcher is the shell's (Omarchy's runs one), and with none there are no signs until it
appears. What the bus says is any program's words: at most 64 items, pictures of 512 px, 300 menu rows 4 deep, words
cut, no control characters; a program that does not answer has no sign and holds nothing up. An icon is a theme's
name, a file in the program's own folder, or the pixels it gives. Not done: a name over a pointed sign, pictures in
menu rows, the recolouring of dark symbolic icons, and submenus a program fills only when each is about to show.
`tools/tray.sh` tries it, on a bus of its own with made-up programs (`tools/tray_standin.py`).

### Counts on dock icons

A program that counts something (mail, a chat) says so with `com.canonical.Unity.LauncherEntry.Update` on the session
bus, and a dock whose file has `badge` under `[apps]` draws it on that program's icon: Glass's, as the Mac's red disc
at the top right, a pill for two or three digits, `999+` above 999, growing with the icon. `badge` is the disc's
height as a share of the icon (0 or unsaid: none), with `badge_past`, `badge_up`, `badge_letter`, `badge_weight`,
`badge_fill`, `badge_ink`; `badge_shown` is the person's switch, Notifications, "Badges on Dock icons". A key shows
the count of the desktop file it stands for (`mail.desktop`, or a window's app id of that name); windows' thumbnails
show none. A count goes when its program hides it or leaves the bus. One said before the desk was started is not
known until it is said again. We also queue for the name `com.canonical.Unity`, without which some programs say
nothing.

Skylight's taskbar has the same disc at the icon's lower right (`badge_low = yes`, with `badge_up` then counted past
the icon's foot), `99+` above 99 (`badge_most`), and the switch is the Taskbar page's "Show badges on taskbar apps".
It also shows the other two things a program says:

- **Progress** (`progress_wide`, the line's width; `progress_fill`, `_night`): a line in the running mark's place,
  grey for the whole and filled from the left, on an open app's key while the program says progress.
- **Urgent** (`urgent = yes`): when a program begins to say it, its first window is marked as one that asks
  (`app.attention`), unless one of its windows has the keys. The mark goes when that window gets the keys or the
  program says no more, and "Show flashing on taskbar apps" rules its key as for any window. A program with no window
  has none to mark.

## Settings pages

**The window.** Open it from the search ("Settings"), from the right button's menu on empty ground, or with the
action `settings [PAGE]` (`--do "settings desktop"`). It is a window of the desk's own (no app behind it): it is
moved by its bar, stacked over and under others, has its key in the dock, is closed by its × or `Ctrl+W`, is gone to
when opened again, and is not opened again at the next start. Switches, sliders, accent dots and lists change the
desk at once; `Ctrl+Z` takes a change back, a whole drag as one. The column of pages and the page glide each by
themselves under the wheel; the chosen page is brought into sight, the search field stays, and a thin bar shows
where a column overflows or a page is moving. A page's sign is white on a tile of its `tint`. Two keys before a
page's name go back and forward through the pages seen (`Alt+Left`, `Alt+Right`). With `keys_room` (Glass) there is
no title bar: the column reaches the window's top with the title keys in it, and the window is moved by its top.

**Its size** is the look's to allow (`[window] resize`): `both` (Skylight, and the looks in three dimensions) or
`height` (Glass, whose width is fixed, as the Mac's), or `none`. It is resized by its edges as an app's window is,
between `wide_least` x `tall_least` and `wide_most` x `tall_most` (0: no limit), and has the maximise key, which
fills the room between the bars (with `height`, the height alone) and puts it back; with `both` it is snapped as
apps are: to the edges, by the layouts at the key and by `app.arrange`. A size given by hand is kept by look (the
line `look.NAME.window.settings = WIDExHIGH`), is cut to a smaller screen without being forgotten, is one step of
Ctrl+Z, and is dropped by "Restore NAME". Narrow, the column of pages gives way to `side_least` so that the page
keeps `page_least`; under a head, narrower still, it has its signs alone (`side_rail`), and narrower than
`side_away` it is gone, with a key in the head that puts it where the page is (a page pressed, or something typed in
the search, brings the page back); wide, the boxes go to `page_most` and stay in the middle.

**Where the pages stand** is each look's: Glass has the Mac's column (Network, General with About, Software Update,
Storage and Fonts, Accessibility, Menu Bar, Search, Lock Screen, Users & Groups, Keyboard, Mouse, Trackpad). The
Control Centre's tiles that can be left out (`quick.*`) are chosen in a box of Menu Bar, as macOS 26 has it, and
Search holds "Show recently opened items". Skylight has Windows'
(Home, System, Bluetooth & devices with Printers, Mouse, Touchpad and Keyboard, Network & internet, Personalisation
with Background, Colours, Themes, Lock screen, Taskbar and Fonts, Apps, Accounts, Time & language, Accessibility,
System update), with the desk's own settings on the page "omaplane".

**The account block** (`[window] account`) stands at the column's top (Skylight, over it; Glass, under the search field): the person's name as the
system has it (the full name in `/etc/passwd`, else the login name) with its first letter in a disc. Nothing else of
the account is read. The hidden sessions say a made-up name (`OMAPLANE_PERSON`).

**The looks as pictures**: a box that names `look.pictures` (Skylight, at the top of Personalisation) shows each
look that has a picture for the first start's card, the one in use ringed; a press puts that look on. With
`[window] preview` (Skylight) a larger picture of the desk as it is stands beside them: the wallpaper chosen, else
that of the look in use.

**The apps installed** (`apps.installed`; Skylight, Apps > Installed apps): the desk's own list by name, a row
each with **Open**. Nothing is removed from here.

Skylight's update page is headed by its state and a key that asks again (**Check for updates**).

**Suggestions under the search box** (`[window] suggest`; Skylight 6): what is typed lists so many rows of what was
found under the box, the page staying as it was; the arrows and `Enter`, or a press, go to a row's page. Else what
was found takes the page's place.

**By keys.** `Tab` goes from the search field to the column to the page and round; the arrows move through pages or
rows and, `Left` and `Right`, move a slider or a list; `Space` and `Enter` use the row in hand, which has a ring.
`Esc` lets go of it. From the big search, `Shift+Enter` on a setting opens its page with the ring on its row (`--do "settings dock.grow"`).

**Sound** is chosen on its page: the outputs and inputs there are, their volume and mute, the same state the sound
tab shows (no second reader). **Wallpaper** has small pictures of what can be chosen (the look's own, the shipped
ones, your own picture), day and night pairs as one; a press sets it (`wallpaper.set`, `wallpaper.show`). The small
pictures are made once, off the loop.

**Appearance** shows Light, Dark and Auto (`app.night`) as small pictures of the desk, drawn from the look's own
colours by day and by night, the chosen one ringed; `mini` in `[window]` is their width, and `mini_first` which of
the three stands first, as the table counts them (Glass: 2, Auto, as on the Mac).

**Searching in it.** The field at the top of the column takes the typing after a click or `Ctrl+F`. While something
is typed, the column holds only the pages with a hit and the content shows the rows found, under each page's name;
they work as on their page. A click on a page's name, there or in the column, goes to the page, and `Enter` to the
first one. It finds what the big search finds (a slip of one letter too), by a row's label as well, and a page by its
title and `words`: a page found by those alone is one row that goes to it. `Esc` or the × empties the field. Letters
typed while the field does not have the keys do nothing: they are not the desk's (`n` does not make it night).
Pasting into the field is not done yet.

**Putting back.** Everything here acts on the look in use alone, and on your own settings only where you ask for
one. A setting is *changed* when it is not as it starts: for one a look holds, the look's own value; for
a choice (`app.*`, `dock.*` and the like), the shipped one, which for some is "As the look"; for the accent, the look's
colour; for a bar's, what its file starts at. A changed row has a small **turning-back key** at its end (`back` in
`[window]`; its room is kept in every row, so nothing moves): a press puts that row back, one step of undo. By keys,
`Backspace` or `Delete` on the row in hand does the same, and a right click offers **Put back to VALUE** (`--do
"setting.put_back dock.size"`). A page with something changed has **Put this page back** at the end of its title's
line, which does not scroll: that page's rows, one step for all (`--do "settings.put_back desktop"`).
**The whole look:** under the row that picks the look, while something of it is changed: how many settings, and
**Restore Glass**; right after, the row says "Glass is as it came" with **Undo**,
until something else is changed. The same from the search ("Restore the look", `--do look.own_values`; `--do
"look.own_values Glass"` for the choices of another). Your own settings stay. The look itself is not put back by a
page, nor is starting at login: **Reset all settings…**, at the end of "All settings", does both, and asks first
(Cancel is chosen). `Ctrl+Z` takes each of these back. A look with no `back` may mark changed rows with a dot
(`mark`): one or the other.

`build/desk --pages` prints what the files come to in the look in use (with `--preset NAME`, in another).

It shows the one table of settings (`--list`) as the look would have it: which pages there are, the
boxes on them and the rows in a box. The look names a file above its first section, `settings = glass`; without the
line it is `plain`. The files are `looks/settings/NAME.toml`, or your own in `$XDG_CONFIG_HOME/omaplane/settings/`,
with the lines of a bar's file: `base = NAME` lays one over another, one of yours named as a shipped file needs none,
and they are taken up while the desk runs. `american` lies between `plain` and both `glass` and `skylight`: the words
the two would else say the British way.

| Section | Says |
|---|---|
| `[window]` | sizes in points, plain numbers, and `resize = both`, `height` or `none` (`resize wide_least tall_least wide_most tall_most side_least side_rail side_away page_least page_most account`: "Its size", above; `box_shade` over 0: the column and boxes are thin flat plates, shaded with this share of the ink, the column with `side_shade`; 0: thicker ones with the look's edge): `wide tall side side_inset side_radius side_shade side_row side_pill side_sign side_gap search search_radius margin header box_radius box_shade box_gap row row_more row_gap line_inset size size_small size_title mark back keys_room keys_x keys_y nav thumb switch_w switch_h switch_off line_shade edge_shade` (`../looks/settings/plain.toml` says what each is; `switch_w` over 0: a flat capsule switch of that size; `line_shade` over 0: the line between rows in this share of the ink), and colours `"#rrggbb"` for what a shade cannot say, by day and by night: `ground ground_night side_fill side_night box_fill box_night field_fill field_night side_idle side_idle_night` (none: the look's; `side_idle`: the chosen page's pill while the column has no keys, none: the accent's as with them). Also: `head_gap` (4, how far a box's title stands over its box); `side_frost` (0 to 1: how much of the wallpaper behind it, far out of focus, the column takes, where `side_fill` or `side_night` is said; windows under it are not seen through); `side_level` (0 to 1: how far that column stays as light as its own colour and takes the wallpaper's hue alone); `ground_night_wall` and `box_night_wall` (0 to 1: how much of the wallpaper's mean colour `ground_night` and `box_night` take); `field_shade` and `key_shade` (0 to 1: the search field and the keys as this share of ink over what they lie on, with no line) and `key_high` (how high a key is; 0: as the search field). Colours of single controls, none: as the look shades them: `control_fill control_night control_line control_line_night control_foot control_top_night` (a key's and a list's plate: fill, edge, and the 1 px line at its foot by day and at its top by night), `box_line box_line_night` (a box's edge), `switch_line switch_line_night` (the ring of a switch that is off, and a slider's rail). `switch_grow switch_press` (points a switch's knob grows under the pointer, and widens while pressed) and `knob_dot` (a dot of the accent this wide in a slider's knob). `preview` over 0: the box of the looks' pictures shows the desk as it is beside them, this wide: the wallpaper in use, by night its night picture. `wall_preview` over 0: Wallpaper's box shows it over the small pictures, this wide (Glass). A slider's row may take a third word after its two ends, a switch's id: its far left is then that switch off, and the switch has no row of its own (Glass's Magnification, "Off" to "Large"). The search field is `search` high (28) with a corner of `search_radius` (8; Glass 14, as the Mac's field, which is about 195 x 28 points and all but round at its ends), its text 30 px in |
| `[signs]` | `name = x y x y ... \| x y ...`: lines in a box of 32 |
| `[finds]` | the signs the search gives what has no picture of its own: a setting has its page's, the rest `kind = page or sign`, a kind being `setting`, `action` (or an action's name, or its first part), `look`, `wallpaper`, `device`; `tint = "#rrggbb"` for what has no colour of its own. None: no signs |
| `[row_signs]` | the sign before a row of the desktop's, an icon's and the bar's menus (and a window's, with `[menu_row] sign_windows`): `what = sign of [signs]`, `what` being the row's action, with its value where it has one (`desktop.file:trash`), and `under:` before that of a submenu's first row for its head; `words:` and the row's words for one whose action other rows have too (`words:About This Computer`). An empty value: that row has none. Drawn where the look's `[menu_row] sign_words` says where the words then start |
| `[row_strip]` | actions a file's menu begins with as keys side by side, each its sign over its row's words: `what = place`, `what` as in `[row_signs]`. A row the menu does not have is left out; Left and Right go along the keys, Down and Up leave and reach them. For the desktop's menus and the Files window's. Drawn where the look's `[menu_row] strip_high` says how high they are |
| `[page.NAME]` | `title`, `sign`, `tint = "#rrggbb"`, `words` (more for the search), `group` (the column goes by it, with a gap between two), `order` (names of its boxes, those first), `under` (the page it is a part of: not in the column, led to by a row `page.NAME` there, its name after that page's; one that no row there leads to is in the column) |
| `[cards]` | `ID = sign \| words`: the second line under that row's name (`ID` as a row has it, `page.NAME` too), and with `card` in `[window]` the sign of its card (it may be empty: none) |
| `[NAME.BOX]` | a box on that page: `title`, `note`, `head`, and every other line a row. With `head` (lines split by `\|`) the first row is the page's own: its sign beside it and these words under it |

**A head and cards** (Skylight's file). `head` over 0: the window has no title bar; a strip that high across it holds
the back key (`nav` wide), the word "Settings" and the search field, `search_wide` by `search`, `search_top` down, in
the middle; the look's title keys lie at its right and the column starts under it. The page's name stands in a line
`title_high` high, its letters `title_weight` heavy. In the column, `side_left` and `side_right` are the rows' room to
the column's edges, `side_step` from one row to the next, `side_sign_x` and `side_words` where a row's sign and words
start; `pick_w` by `pick_h` is a short bar of the accent at the chosen row, which then has a plate of `pick_fill`
(`pick_night`). `card` over 0: each row is a card that high, `row_gap` from the next, its sign `card_sign` wide at
`card_sign_x`, its name and second line from `card_words`; `line_shade` is its outline. `list_wide`: a drop-down is a
box that wide with its value and a chevron; `slider_wide`: a slider's width; `switch_word`: the room left of a switch
for On or Off; `switch_round = 1`: the knob is a disc, and off is an outline. The window first opens smaller where
`wide` and `tall` would not fit the screen.

**A row** is `ID = label | shown as | word | word`; all but the id may be left out.

- `ID` is a setting's id (`dock.size`, `app.night`), `app.look` (the look), `group.NAME` (every setting of that
  group that no row names; of two such rows the nearer group has a setting), `page.NAME` (a link to a page) or a row
  of the desk's own: `mixer.output mixer.volume mixer.mute mixer.input mixer.input_volume mixer.input_mute
  wallpaper.pictures wifi.current wifi.known wifi.other wifi.refresh bluetooth.devices bluetooth.nearby` (the last six:
  "Wi-Fi and Bluetooth", below).
- Shown as `switch slider list radio dots pictures status`; not said, or a way the kind of setting cannot be shown
  in: by its kind. `radio` and `pictures` are not drawn yet and show as the kind does.
- The words are a choice's values in order, or a slider's two ends. An end written `sign:NAME` is that sign of `[signs]`: with
  both ends so, they stand at the two ends of the slider's own line (the output volume's two speakers).

What no box names is on a last page, "All settings", so a file can be short and cannot hide a setting. A row shows a
setting: a file sets no value and names no action or command. An id there is none of is said and skipped; a wrong
value or a broken line breaks the file, which is said with its line, and the last good one stays. A file may be
64 KiB, with 64 pages, 32 boxes a page, 800 rows and 128 signs.

## Omarchy's settings

The window also holds some of Omarchy's own settings, on pages that stand where the Mac has them:

| Page | Row | Read with | Set with |
|---|---|---|---|
| Displays | Night light | `omarchy-toggle-nightlight --status` | `omarchy-toggle-nightlight`, only when it differs |
| Displays | Text size, 9 to 20 | `omarchy-display-text-size` | `omarchy-display-text-size N`, when the slider is let go |
| Notifications | Do not disturb | `omarchy-shell notifications isDnd` | `omarchy-toggle-notification-silencing`, only when it differs |
| Energy | Power mode | `omarchy-powerprofiles-list --active-state` | `omarchy-powerprofiles-set autodetect NAME` |
| Energy | Stay awake | `omarchy-toggle-idle status` | `omarchy-toggle-idle stay-awake` or `allow-idle` |
| Default Apps (Glass: Desktop & Dock) | Default web browser | `omarchy-default-browser` | `omarchy-default-browser NAME` |
| Software Update | Omarchy's version, what waits, **Update now** (omaplane's own box: below) | `omarchy-version`, `omarchy-update-available` | `omarchy-update`, in a terminal |
| Keyboard | Layouts, input methods, shortcuts | | keys for `omarchy-setup-keyboard`, `omarchy-setup-input`, `omarchy-menu-keybindings` |
| Keyboard, Mouse, Touchpad | Speed, scrolling, repeat, clicking | | **Edit file**: `omarchy-launch-editor ~/.config/hypr/input.lua`, as Omarchy's menu does |
| Mouse, Accessibility | Pointer style | `omarchy-cursors current`, `list` | `omarchy-cursors set NAME` |
| Touchpad | On or off (turning it off asks) | `omarchy-toggle-enabled hypr/touchpad-disabled-name` | `omarchy-device-touchpad on` or `off` |
| Network | Ethernet (turning it off asks) | `omarchy-network-ethernet status --json` | `omarchy-network-ethernet connect` or `disconnect` |
| Network | DNS server: DHCP, Cloudflare, Google | `omarchy-dns` | `omarchy-dns NAME` |
| Network | VPN (shown only) | `nmcli -t -f NAME,TYPE,DEVICE connection show` | |
| Network | Computer name | | `omarchy-setup-hostname`, in a terminal |
| Lock screen | Screen saver, and which | `omarchy-toggle-enabled screensaver-off`, `omarchy-screensaver-current`, `-list` | `omarchy-toggle-screensaver`, `omarchy-screensaver-set NAME` |
| Lock screen | Start it, lock now | | `omarchy-launch-screensaver force`, `omarchy-system-lock` |
| Energy | Sleep in the power menu | `omarchy-toggle-enabled suspend-off` | `omarchy-toggle-suspend` |
| Energy | Battery, charge limit | `omarchy-battery-status`, `omarchy-battery-limit status` | `omarchy-battery-limit on` or `off` |
| Users | Who; password, fingerprint, sign-in without one | | `omarchy-security-password`, `-fingerprint`, `-passwordless-login` |
| Printers | Printers | | opens `system-config-printer` |
| About | Name, processor, card, memory | `fastfetch --format json --structure Title:CPU:GPU:Memory` | |
| Storage | Free room on each disk | `df -P -k -l` | |
| General (Skylight: Time & language) | Time zone, formats | | `omarchy-menu-timezone`, `omarchy-menu-region-formats` |
| Default Apps | Terminal, editor | `omarchy-default-terminal`, `-editor` | the same with a name |
| Fonts | Font | `omarchy-font-current`, `omarchy-font-list` | `omarchy-font-set NAME` |
| Software Update | Update channel: Stable, Release candidate, Edge, Dev | `omarchy-channel-current` | `omarchy-channel-set NAME`, in a terminal, after a question |

A row that needs a thing the computer may lack (a touchpad, a battery, a fingerprint reader) is gone when
`omarchy-hw-touchpad`, `omarchy-battery-present` or `omarchy-hw-fingerprint` says no. Keys that open a tool run one
at a time each, and say under themselves when it ended with a code. Not here, as Omarchy has no command for them:
pointer speed, key repeat, tap and natural scrolling one by one, the idle times before the screen saver and the lock,
pointer size, contrast, a proxy.

A row is read when its page is opened (and only then: nothing is asked at rest, so a change made elsewhere shows
the next time), is dim until it has answered, is read back after it is set, and says under itself why it did not
work, or that the command does not answer (10 s). A row whose command is not there is not shown. What waits for an
update goes to the network, so it is asked only for its own page and by **Check**, never for what is typed in the
search. `Ctrl+Z` takes a change back. **Put this page back** and the reset leave these rows alone: what Omarchy
starts them at is not known here. No file of Omarchy's or Hyprland's is written, and no shell is used.

**Update now** starts `omarchy-update` in Omarchy's floating terminal, in a window here. The update goes on when
omaplane is closed, started again or killed, and its window comes back ("Shells that stay"). Without tmux or with
"Shells outlive the desk" off the terminal opens on the computer's own display instead, in a systemd scope of its own.
A window an update ran in is not opened again after a restart of the computer.

**Update channel:** a row says which channel `omarchy-channel-current` names (or "Unknown"), and one row for each of
the four, the one in use ticked, has a line on what it is. Picking another asks first, in the look's question dialog,
with Cancel chosen; Dev and leaving Dev say what more they do. **Switch** runs `omarchy-channel-set NAME` in the same
kind of terminal as the update, where your password and Omarchy's own question about Dev are answered; one at a time.
Its window too is not opened again after a restart. When the window is closed the channel is read anew: where it is
not the one asked for, the row says so. Dev is told from the environment the session started with, so a switch to or
from it shows only after a restart of the computer. The rows need `omarchy-channel-current`, the four also
`omarchy-channel-set` and the terminal.

`src/omarchy_list.blood` is the table and how each answer is read; `src/omarchy_run.blood` runs the commands and
knows of no window, so another pane can ask a row for its value and set it.

`OMAPLANE_SYSTEM=/a/folder` takes the commands from that folder only, `OMAPLANE_SYSTEM=0` has none of these rows.
The hidden sessions (`tools/headless.sh`) start with `0`, so a test cannot reach the computer's own commands;
`tools/settings-pages.sh OUT glass` and `OUT sky` check the computer's pages in the two looks against made-up
commands, and `tools/system-pages.sh` checks the other pages against made-up ones (the channel's switch too, in a made-up terminal and in
a real window of a hidden session), and with `--outlives` that the update's terminal outlives the desk.

## omaplane's own releases

The update page of Settings has a box for omaplane itself, in every look, and the search has **Check for a new
omaplane**, **What is new in omaplane** and, when there is one, **Update omaplane** (`omaplane.check`, `.news`,
`.update`; neither a theme nor a safe agent connection may name them).

- **Which copy runs** is told from the program's folder: install.sh's in the home folder (its files put there by hand
  too), the pacman package, a published development copy (`tools/publish.sh`) or a build. Only the first two are
  offered a look and an update. The package holds `version` and `install.sh` beside the program, so they end up in
  `~/.local/share/omaplane-app/program/` or `/usr/lib/omaplane/`.
- **A look** is one `curl` for where GitHub's `/releases/latest` leads, with a time limit of 10 s, off the loop. The
  number must be digits and dots, with at most a plain pre-release ending; anything else "could not be read". **Check
  now** looks; so does **Look for new versions once a day** (`app.update_check`, off as shipped; a failed look is
  tried again after an hour). What was found is kept in `~/.local/state/omaplane/release`.
- **Update** runs `bash <that folder>/install.sh` in Omarchy's floating terminal, as the system's update is run, and
  that window is not opened again after a restart of the computer. The restart notice does the rest.
- The rows are there under Omarchy's rows' guard: with `OMAPLANE_SYSTEM`, `curl` and the terminal are that folder's.
  `tools/self-update.sh` checks it all against a made-up GitHub and installer.

`src/release_list.blood` is the versions, the kinds of copy and the words; `src/release_run.blood` is the rest.

## Wi-Fi and Bluetooth

Two pages like the Mac's. They are there under the same guard as Omarchy's rows: a command that is not there leaves
its rows out. Their switches are the Control Centre's (`omarchy.wifi`, `omarchy.bluetooth`).

- **Wi-Fi**: the network in use, the saved ones in reach, and the others, each with its strength and a lock if it has
  one. A press joins a saved or an open one. A locked one opens a password field under it. **Forget** asks first.
- **Bluetooth**: the devices paired (a press connects or disconnects, **Forget** asks first) and, while Bluetooth is
  on, **Nearby Devices**: the others that say a name, in the order found. A press on **Connect** pairs, trusts and
  connects.

Networks are listed when the Wi-Fi page opens, after a change made on it, and by **Refresh** (which scans again);
never by a timer, never for another page. Undo, "put back" and the reset never switch, join, leave or forget.

**Devices near by** are searched for only while the Bluetooth page is seen (`bluetoothctl --timeout 30 scan on`,
started again when its time is up) and read every 2 s; the window is drawn only when the list differs. The search is
ended when the page is left, something is typed in the settings' search, the window is closed or minimised, Bluetooth
is switched off or the desk ends. A desk that is killed leaves it to its own 30 s. A device no longer heard stays in
the list until the page is left, so that no row moves under the pointer.

**Pairing** is a `bluetoothctl --agent KeyboardDisplay` of the desk's own, told `pair ADDRESS` on its standard input,
and only by a press on **Connect**. What it asks is put on a card: a number to compare (**Cancel** is chosen), a number
to type on the device (a keyboard), or a field for the device's code. A request to accept a pairing or a service that
the person did not ask for is answered no. **Cancel** on the row or the card, or leaving the page, ends the session,
and BlueZ drops the pairing with it. A number is on the card alone: in no argument, file or line said.

A device's name is any stranger's text and may hold line ends, so it may look like anything a session says. A question
is taken only from the open last line, a number to type that follows a name ends the pairing, an end told after a name
is kept for the time limit, "paired" is believed only of an address in `bluetoothctl devices Paired`, and after one
number was agreed to another is refused. A card takes no key or press for its first 400 ms, and the one with a field
comes up only while the settings window has the keys.

**Before the computer goes offline** it is asked (Cancel is chosen): switching Wi-Fi off, leaving or forgetting the
network in use, and joining another, when `nmcli` shows no other connection that reaches the internet (wired, tethered,
mobile; a cable to another machine only is none). An answer that cannot be read counts as "no other". A join with a
password looks once more when it is sent, for the cable may have gone since.

**The password** is typed into a masked field, held in one buffer of 128 bytes that is zeroed when the field closes,
joins or fails, and is handed to `nmcli --ask` on its standard input. It is in no argument, environment, file, log,
undo step or clipboard; nothing can be pasted into the field. A failed join is told in our own words, and the profile
`nmcli` made for it is deleted: only one that was not there right before the join.

A network's or a device's name is what others send over the air: it is shown cleaned, and never becomes an argument
(a network goes by its UUID or BSSID, a device by its address). `src/wireless_list.blood` has the commands and reads
their answers, `src/wireless_run.blood` runs them, `src/wireless_pair.blood` searches and pairs,
`src/settings_wireless.blood` lays out the rows.
`tools/wireless.sh` tries both pages against made-up commands.

## Displays

The Displays page shows the screens as Omarchy's monitor panel has them and changes them by the same commands
(`omarchy-monitor-state` reads; `omarchy-hyprland-monitor-resolution`, `-scaling`, `-rotate`, `-layout`,
`-internal-mirror` and `omarchy-brightness-display` set), so Omarchy alone keeps the values. Without those commands
the page has no such rows. After a change of resolution, rate, scale, rotation, arrangement or mirroring the desk
asks "Keep these changes?"; with no answer in 15 s, with Esc, or as omaplane ends, the old values are put back by the
same commands. If omaplane is killed or crashes while the question is up, nothing puts them back.

A look's settings file says which rows the page has and how: `display.map` (the screens drawn to scale, with the
words of its keys `Identify | Apply`, and for pictures first `Arrange… | Done`), `display.scale` (`| sizes | Larger
text | More space` for a row of small screens), `display.resolution` (its word marks the largest), `display.all`
(a switch without which the resolutions are not listed), `display.orientation`, `display.rate`,
`display.brightness`, `display.multiple` (with a laptop's screen only), `display.screen` (a list, where there is no
drawing), `display.name` and `display.mode`. `display.pictures` is omaplane's own: the most pictures a second of the chosen
screen (none of its own, As the screen, 60, 30 or 24), kept under the screen's name as `app.pictures_on = DP-1 60,
DVI-I-2 24` (0: as the screen), before `app.pictures`, which is for all. A view is never drawn more often than its
screen shows, as a compositor may ask for more (`Looking.kept_until`, `src/views.blood`). Of a row named in two boxes the first one's stands. Identify numbers
only the screens omaplane has a window on. `tools/displays.sh` tries the page against made-up commands.

A saved network is known by the name of its profile, so a profile renamed by hand shows its network among the others.
The keys **Forget**, **Disconnect** and **Cancel** are reached by the pointer only (a row near by connects by
`Enter` too).

## Wallpaper

An app of one file may be the wallpaper too (Apps in one file, An app's wallpaper).

The ground can show a wash of colour or a picture of your own in place of its one colour. It is fixed to the screen
(each screen fits it for itself) and does not move with the camera; shadows fall on it and panes of glass blur it.

- **By name:** search "wallpaper" (or a name): each is a row "Wallpaper: NAME", applied at once, the one in use
  marked, so that one after another can be tried; the ground's right button menu has them under "Wallpaper". They
  are the pictures (PNG, JPEG) and washes (`.toml`) in `../looks/wallpapers/`, which come with the program, and in
  `$XDG_CONFIG_HOME/omaplane/wallpapers/`, your own; yours goes in place of a shipped one of the same file name.
  The name is the file's. `NAME.night.jpg` beside `NAME.jpg` is shown in its place at night. The choice is kept as
  `wallpaper.file = wallpapers/FILE`, so it holds after an update. Where the shipped pictures come from:
  `../looks/wallpapers/SOURCES.md`.
- **Choose:** the setting "Wallpaper" (search it): As the look, None, Wash or Picture, taken up at once. For a
  picture of yours, PNG or JPEG, type its path in the search (`~/Pictures/hills.jpg`) and press Enter. By
  hand: `look.Glass.wallpaper.show = Picture` and `look.Glass.wallpaper.file = PATH` in `settings.conf` while the desk is
  not running, or
  `build/desk --do 'wallpaper.set PATH'`. As it starts it fills the screen, centred, never stretched, and covers what
  is in view: where a turned or low view sees no ground (past the horizon, or farther than is drawn), it is behind
  all. One that is missing or broken is said once and the plain ground is shown.
- **Fit:** your setting "Wallpaper's fit" (`wallpaper.fit`, every look), on the Wallpaper page under the small
  pictures. **Fill** covers the screen and leaves off what sticks out; **Fit** shows all of the picture, **Centre**
  shows it point for point in the middle, and both leave the plain ground beside it; **Stretch** puts all of it over
  all of the screen, out of its shape. A wash has no fit, and the small pictures in Settings are drawn filled.
- **A look brings one:** under `[day]` and `[night]` apart, `wallpaper = none`, `wash`, a picture, or a wash of its
  own (`NAME.toml`), a path being taken from the look's own folder. A wash's file must not lie in `looks/` itself,
  where every `.toml` is a look. Your setting wins over the look. Of the shipped looks Glass brings one, `../looks/wash-glass.toml`.
- **The wash** is up to eight soft areas by day and by night, numbers in `../looks/wash.toml`; your own
  `$XDG_CONFIG_HOME/omaplane/wash.toml` goes in its place.

A changed look or setting shows at once; a picture or wash file of its own that is edited in place is read again
with the next change of a look's file. `tools/wallpaper.sh` checks it.

## Frames, title keys and the chosen row

A look file may say these; none is required, and one that says none is drawn as before. Not rows of the settings:
they are a look's alone. Colours are `"#rrggbb"`: a set takes no alpha, and one of eight digits is refused with its line.

| value | default | |
| --- | --- | --- |
| `[window] bar` | 38 | the title bar's height, 28 to 48; the app's picture keeps its place and size |
| `radius` | 0 | a window's corner; 0: the panel's |
| `frame` | 16 | how thick a window's frame is drawn at its sides and below, 0 to 16. It is taken and resized by 16 px however thin it is drawn (unless the look says the grip, `grip_out` below); the app's picture keeps its size and place. Where the square picture would stand out of the window's corner (the frame thinner than 0.29 of it), its two lower corners are rounded by what the frame leaves of that corner; with 0 the app's picture reaches the window's edge. Menus keep their corners |
| `ring` | 1 | 0: no outline round a window, neither the one in use (its title bar tells which one it is) nor one of an app pointed at from the dock or the map (it would lie over the window in front). Things that stand, the overview's chosen one and a group a window is held over are still outlined |
| `grip_out`, `grip_in` | 0, 0 | how far outside and inside the edge that is seen (window, bar and drawn frame) a window is taken to be resized, 0 to 16 and 0 to 8. Both 0: the whole 16 px rim, as ever. Said, only that zone resizes: it reaches over the app's picture, which hears nothing of a press there, and what is left of the rim is not the window's, so a press there goes to what lies under it. The pointer's arrows and the press go by the same zone. Glass: 3 and 3, the Mac's |
| `grip_corner` | 16 | how far along the edge from a corner that corner reaches, 4 to 32, where the grip is said |
| `rim_night` | 0 | how light the line round a window is at night, 0 to 1; a window that fills the screen has none |
| `bare_radius` | 0 | the corner of a window with no title bar of its own (the settings window), 0 to 40; 0: as other windows |
| `pane_keeps` | 0 | 1: while a panel hangs from a bar (Control Centre, the calendar) the window in use keeps its title keys coloured |
| `preview`, `preview_line`, `preview_radius` | 0, 3, 30 | where a dragged window would be tiled: a white veil of this share, under the windows, with a white line of this width and this corner. 0 veil: a tinted pane with an outline |
| `filled_resizes` | 0 | 1: a maximised window is resized by its edges too, and is then maximised no longer |
| `filled_square` | 0 | 1: a window that fills the view has no corner, line, shadow or edge, also where it leaves the bars their room |
| `[title_bar] size`, `weight` | 13, 700 | the words of a title bar: their size (10 to 16) and weight |
| `[window] cascade` | 0 | how far right and down of the last one a new window of a flat desktop opens (0: a title bar's height; Skylight 26) |
| `[pointer] light` | 0 | 1: where the cursor theme's arrow is dark, its greys are turned over, so that a black arrow edged white is white edged black; a light theme stays as it is (Skylight) |
| `[pointer] hands` | 1 | 0: the pointer stays the arrow on bars, keys, the dock and whatever is dragged, where it is a hand else. Text, resizing and an app's own pointer are as ever |
| `[title_keys] left` | 0 | 1: the keys are on the left, and icon and title stand beside them |
| `close`, `maximize`, `minimise`, `fit` | 1, 2, 3, 4 | each key's place, counted from the corner on the keys' side; 0: no such key (its action stays in the window's menu and the search) |
| `size`, `step` | 24, 32 | a key's diameter and the step from one centre to the next |
| `x`, `y` | 28, 18 | the first centre: in from the frame's corner, and down from its top. The icon and title stand level with it |
| `close_colour`, `maximize_colour`, `minimise_colour`, `fit_colour` | none | a key with a colour is a flat disc of it; one without is the look's raised small key (rectangles: below) |
| `behind_day`, `behind_night`, `sign` | greys, dark | the discs of a window that is not in use; the signs on discs |
| `sign_width`, `sign_span`, `sign_share` | 1.4, 9, 1 | the signs' stroke (0.8 to 3), their size (5 to 11) and the share of the `sign` colour over the disc's |
| `hover_signs` | 0 | 1: the signs show only while the pointer is on a key |
| `wide`, `high` | 0, 32 | `wide` over 0: the keys are flat rectangles this wide and `high`, side by side in the window's corner and from its top, in the order above; `size`, `step`, `x` and `y` are not used, `sign_span` and `sign_width` are the sign's size and line in px, `behind_day`, `behind_night` and `sign_share` are not used. The second of the maximize key's two squares shows while the window fills the view |
| `close_colour` and the like, `close_press` and the like | none | on a rectangle: what it is filled with under the pointer, its sign then in `sign`; held, `close_press` (none said: the same) |
| `hover_day`, `hover_night`, `press_day`, `press_night` | 0.04, 0.06, 0.027, 0.04 | a rectangle without a colour: the share of the ink that fills it under the pointer and held (up to 0.3) |
| `sign_round` | 0 | the corner of the square sign, up to 3 |
| `full_screen` | 0 | 1: a press on the maximize key goes to full screen, with `Alt` it fills (below) |
| `places_ms` | 0 | above 0: resting on the maximize key this long (up to 3000) opens the places (below) |
| `places_leave_ms` | 400 | how long the places stay once the pointer has left them (0: until Esc or a press) |
| `screen_minimise` | 1 | 0: in full screen the minimise key is greyed and does nothing |
| `info_maximize` | 0 | Get Info's maximize key, which does nothing: 0 none, 1 greyed, 2 in its colour (for a key that is a disc) |
| `[title_bar] down_after_ms`, `down_ms`, `down_black` | 0, 0, 0 | the bars brought down in full screen: the rest at the top edge before they come, how long they slide (0: the look's time for a change), 1: the top bar is solid black then |
| `[title_bar] double_click` | 0 | what a double click on a title bar does: 0 fill the view, 1 minimise, 2 nothing |
| `[title_bar] icon`, `x` | 16, 0 | the app's icon: its width, and how far in from the window's corner it starts (0: beside the keys); the name follows it |
| `[title_bar] gap` | 8 | from the icon's tile, which begins 1 before the icon, to the name |
| `one_name` | 0 | 1: the window's title alone, else the app's name, in place of both |
| `ink_night_share`, `pale_night_share`, `behind_night_share` | 1 | under 1: by night the name in use, the one behind and the keys of a window behind are white over the bar at that share, so that they follow the bar's colour |
| `ink_day`, `ink_night`, `pale_day`, `pale_night` | the look's ink and muted ink | the name of the window in use and of the others (their icons fade with it); said with `ink_day` |
| `line_day`, `line_night` | none | a hairline under the bar, in place of the accent's line of the window in use; said with `line_day` |
| `[menu_row] fill` | 0 | 1: the chosen or pointed row is filled with the accent, its words in white or ink, whichever reads |
| `height`, `inset`, `radius` | 28, 6, 7 | a list's row: how high, how far in from the menu's sides, its corner |
| `weight`, `keys`, `title` | 500, 1, 1 | how heavy a list's words are; 0: a shortcut without a key round it, in the muted ink; 0: a list without its title |
| `words`, `gap` | 26, 9 | where a list's words start, in from its row (a list with a tick keeps 26 for it), and the room between two groups |
| `menu_radius` | 0 | a list's own corner; 0: the panel's, up to 14 |
| `sign_words`, `sign_x`, `sign` | 0, 0, 14 | a list with signs (`[row_signs]`): where its words start and the sign's middle, from the row's left end, and the sign's box; `sign_words` 0: no signs |
| `sign_windows` | 0 | a window's menu has its signs too |
| `tick_ink` | 0 | 1: a row's tick is in the words' ink (the Mac's), else in the accent |
| `strip_high`, `strip_key`, `strip_sign`, `strip_word`, `strip_text`, `strip_line` | 0, 64, 20, 42, 12, 32 | the row of keys of `[row_strip]` (0 high: none): its height, from one key to the next (wider where the word asks), the sign's and the word's middle from its top, the word's size, the lines between the keys |
| `cap_day`, `cap_night`, `shadow` | 0, 0, 1 | a shortcut's words in this share of the ink (0: the soft ink), and the menu's shadow as a share of the layer's |
| `line_inset`, `at_once` | 10, 0 | how far in from the sides the line between two groups ends; 1: a menu is there at once, without rising, and only fades as it goes |
| `open_lit` | 1 | 0: a list the pointer opens has no row lit until the pointer is on one, and none again off the rows; a key still lights the first |
| `veil_day`, `veil_night` | 0, 0 | over 0: the chosen or pointed row is flat, filled with this share of the ink, with no accent and no bar |
| `edge_day`, `edge_night` | 0, 0 | over 0: a line 1 px all round a list, this share of the ink |
| `text`, `cap_text` | 13, 0 | the size of a row's words and of a shortcut's (0: as the words) |
| `plate_in` | 0 | how far the chosen row's plate stands in from the row above and below |
| `sub_ms` | 150 | how long the pointer rests on a row before its submenu comes |
| `blink_ms` | 0 | over 0: a chosen row of a list goes dark, then lights once more, this long each, before the list goes and the row's work is done (Glass: 60, not measured) |
| `cast_ink`, `cast_soft`, `cast_down`, `cast_out` | 0 | `cast_ink` over 0: lists have a shade of their own in place of their material's, as a glass's values of these names say it (Skylight's, measured) |

A list asked for by the pointer may be placed and told so (also under `[menu_row]`):

| value | default | |
| --- | --- | --- |
| `above`, `sub_gap` | 0, 4 | over 0: the list's left edge is at the pointer and its top this far above it; how far off it a submenu stands (under 0: over its edge) |
| `faint` | 0 | over 0: shortcuts and the words of a row that is off are this share of the ink |
| `keys_spaced` | 0 | 1: a shortcut's keys are joined by spaces (`Ctrl Z`), else by `+` |
| `cast_night` | 0 | over 0: by night the shade under a list of glass is this dark, in place of its material's `cast_ink` (Glass 0.34) |
| `share_day`, `share_night` | 1, 1 | how much of the accent a chosen row is filled with |

On a flat desktop the right button opens a menu as it goes down; let go after a drag it takes the row it is on, or
closes the menu off all rows; after a click the menu stays.

A menu of something on the plane closes once the view moves, leans, turns or zooms, for what it is of moves away
under it; a menu of the dock, the bar or the HUD stays, as those do.

On a pane of glass the line between two groups is a share of the ink (twice `day_fill` or `night_fill`), not a
colour.

**The console as a pane.** `[console] frost_day` and `frost_night` (0, at most 0.5): how much of the wallpaper
behind the console shows in its two panels and sides, far out of focus; its controls stay as they are, and its
words are held against what comes of it. With no wallpaper it is solid. It shows the wallpaper only, not windows
under it.

**The search, notices and dialogs.** `[search]`, `[notices]` and `[dialogs]` set them out; px unless said.
`[dialogs] face_day = 1` lays the card over its foot white by day (Skylight).

| `[search]` | default | |
| --- | --- | --- |
| `top` | 0.14 | where its top is, a share of the window's height above the dock |
| `field`, `text` | 44, 15 | the field's height and the size of its words |
| `plain` | 0 | 1: the field is words on the pane over a hairline, reaching the pane's top, not a hollow |
| `radius` | 0 | the pane's corner; 0: the panel's |
| `inset` | 14 | between the pane's sides and the rows |
| `pitch` | 48 | a row, with what is between it and the next (2) |
| `words`, `name`, `second` | 54, 14, 12 | where a row's name starts in from the row's left (the icon is 32 at 10), its size and the second line's |
| `pill` | 0 | the chosen row: 0 washed, with a bar and its name in the accent; 1 a washed pill; 2 a pill of the accent |
| `row_radius` | 0 | the chosen row's corner; 0: as the look's rows |
| `keys` | 1 | 0: no line of keys under the rows (a note and "Nothing found" still show) |
| `second_share` | 0 | over 0: the second lines are this share of the ink, else the soft ink |
| `hint_chosen` | 0 | 1: only the chosen row says what `Enter` does; a setting's value shows on every row |
| `mark`, `mark_x` | 0, 0 | over 0: the magnifier is this wide, its middle this far from the pane's left |
| `complete`, `complete_share` | 0, 1 | 1: the first hit completes in the field, the rest of its name in this share of the ink |
| `complete_tail`, `complete_high`, `complete_radius` | the text's size, 0, 10 | the size of what follows the name, and the pill behind it (0 high: none) |
| `end_size`, `end_x` | 0, 19 | over 0: the chosen row's picture at the field's end, this wide and this far from the pane's right |
| `bare` | 0 | 1: with nothing typed the field stands alone; `Down` or `Tab` brings the rows |
| `rows`, `row_gap` | 8, 2 | rows seen at most (3 to 8), and what is between two, of the pitch |
| `app_second`, `app_hint` | 1, 1 | 0: an installed app's row says nothing under its name; an app's row says nothing at its right |
| `value_chosen` | 0 | 1: a setting's value shows on the chosen row only |
| `none_high`, `none_text` | 0, 12 | over 0: the room under the field when nothing is found, and the size of the words there |
| `place_share` | 0 | over 0: the placeholder is this share of the ink, else the soft ink |

A card is a title, its words and two keys, with a picture where the look states `icon`: that of the app in question,
else omaplane's own. `[notices]` is what omaplane tells by itself, `[dialogs]` what it asks (closing an object,
quitting).

| in both | default | |
| --- | --- | --- |
| `width` | 0 | 0: notices 420, the question at an object 340, before a quit 400. A look that states one has the words broken into lines |
| `radius` | 0 | the corner; 0: the floating things' |
| `inset`, `title`, `title_y`, `text`, `text_y` | 22, 17, 36, 13, 62 | the words' distance from the sides, the title's size and baseline from the top, the words' size and first baseline |
| `line` | 0 | from one line of those words to the next; 0: by their size |
| `app_y` | 0 | `[notices]` only: the baseline of a line over the title that names the desk; 0: none (`title_y`, `text_y` leave it room) |
| `muted` | 1 | 0: the words under the title in ink |
| `space`, `key_high`, `bottom` | 24, 32, 20 | above the keys, their height, under them |
| `key_wide`, `key_gap`, `side` | 0, 16, 24 | a key's width (0: 82, 110 on a wider card, 154 before a quit), between the two, and from the card's sides |
| `share` | 0 | 1: the two keys share the width, and lie one over the other where their words need it |
| `ring` | 1 | 0: no focus ring on the filled key, the one `Enter` takes, until an arrow or `Tab` has chosen |
| `icon`, `icon_x`, `icon_y` | 0, 22, 22 | over 0: the picture's size and place (`icon_y` 0: in the card's middle) |
| `words_x` | 0 | where the words start from the card's left; 0: `inset` |
| `title_line` | 0 | over 0: a long title is broken into lines this far apart, else it is cut |
| `key_weight` | 700 | how heavy the keys' words are |
| `key_corner`, `key_day`, `key_line_day`, `key_top_day`, `key_foot_day`, and the same `_night` | 0 | over 0 for the corner: the two keys are flat plates in these colours (fill, the line round it, the line's top and foot: where unsaid, the line, and the fill), the filled one the accent alone |
| `key_fit`, `key_pad` | 0, 16 | 1 (with `share`): keys that do not fit in halves get unequal widths before they lie one over the other; the room beside a key's words |
| `smoke` | 0 | over 0: this share of black over the whole window behind the card |
| `middle` | 0 | 1: the question stands in the middle of the window, not by what it asks about |
| `accent_first` | 0 | 1: the key Enter takes stands first, at the left |
| `sheet` | 0 | over 0 (`[dialogs]`, Glass 0.22): a question about a window comes from under its title bar, over its middle, and the window is dimmed by this share of black (the title bar is not). Keys and answers are a card's. A window that is folded, or not seen whole enough for the card, gets the card |
| `sheet_middle` | 0 | 1: that sheet stands in the middle of its window, which is dimmed whole (Glass) |
| `foot`, `foot_day`, `foot_night` | 0, 0, 0 | over 0: the keys stand in a strip this high at the card's foot, darker than the card by this share of black, with a line over it |

| `[notices]` alone | default | |
| --- | --- | --- |
| `top`, `right` | 24, 0 | from the window's top, and from its right edge (0: in the middle) |
| `above` | 0 | over 0: the notice stands this far above the window's foot (and the bar there), not at its top |
| `slide` | 0 | 1: it comes from the right edge and goes there, in the look's time for a change; 0: it rises into place |

**A window's own shadow.** `[window_shadow]` gives windows a drawn shadow in place of what the sun and the sky
would do: a box the shape of the window, moved down and blurred, that darkens the colour of what is lower (the
plane, a group's tray, a window under a floating one) by a share. Such a window casts nothing of the sun's, hides
no sky or lamp, and is flat: no glow round it and no rounded edge. Windows lying beside one another are at one
height and do not shade one another. A window filled with a border and one in full screen are as without it.

| value | default | |
| --- | --- | --- |
| `day`, `night` | 0 | how dark the shadow of the window in use is, 0 to 1 (0.4: what is under it loses 40 %) |
| `behind_day`, `behind_night` | 0 | the same for the other windows. All four 0: the sun's shadow, as without the section |
| `soft`, `behind_soft` | 20, 12 | how soft its edge is, px (the blur's sigma, 1 to 40) |
| `down`, `behind_down` | 0, 0 | how far down it is moved, px (0 to 40) |
| `line_day`, `line_night` | 0, 0 | how dark a 1 px line round the window's edge is |
| `side_soft`, `behind_side_soft` | as `soft` | the softness at the window's sides, where it is not the foot's |
| `line_alone_day` | 0 | 1: by day the line lies in place of the shadow there, one colour all round |
| `rise`, `rise_soft` | 0, 6 | over 0: a short shade of this strength and softness above the window in use, which a shadow moved down has next to none of |

A small key (`[icon_key]`) that stands less than 1 px high (after Depth) has no body on a title bar: its rim would
be drawn only here and there.

## Movements

How a thing moves is said by the look's file, one section for each movement; general code does it
(`kit/src/movement.blood`, the windows in `src/moving.blood`, the front layer's pages in `src/front.blood`). They
are played on a flat desktop only (those of full screen and the turn to it and back on any), and of those shipped Glass and Skylight say them. A movement a look does not say is as without it: a
window comes and goes at once, a page of the front layer rises and settles in the look's time for a change.

| section | the movement |
| --- | --- |
| `[move_open]`, `[move_close]` | a window comes (from `scale`, `clear`), and fades where it was as it is gone |
| `[move_tile]` | a window tiled or let out of its tile goes there; the app's picture is stretched to it until the app has drawn its new size, 0.6 s at most |
| `[move_desktop]`, `[move_desktop_back]` | showing the desktop, the windows slide off past the edges, and come back; `show`: px of each that stay, `frame` and `frame_dark`: the dark frame round the screen |
| `[move_full]`, `[move_full_back]` | a window goes into full screen, and out of it (only `ms` and the curve) |
| `[move_search]`, `[move_search_close]` | the search comes and goes |
| `[move_flat]` | the desk turns flat or back, and a flat one is leaned over (only `ms` and the curve; see "A flat desktop") |
| `[move_menu]`, `[move_menu_close]` | a menu comes (else it rises into place, or is there at once by `[menu_row] at_once`), and goes |
| `[move_notice]`, `[move_notice_close]` | a notice comes from past the right edge (`[notices] slide`), and goes |
| `[move_dialog]`, `[move_dialog_close]` | a question comes into its place and goes |

| value | default | |
| --- | --- | --- |
| `ms` | 0 | how long, at movement speed 100 %; 0: the look does not say this movement |
| `x1`, `y1`, `x2`, `y2` | the program's | the curve, as CSS `cubic-bezier`; `y` past 1 overshoots |
| `scale` | 1 | its size at the far end, about its middle |
| `clear` | 0 | how clear it is at the far end, 0 to 1 |
| `fade` | 0 | ms in which the clearness is over, straight; 0: along the curve |
| `dx`, `dy` | 0 | how far from its place the far end is, px (the front layer's pages) |

The far end is where a thing comes from, or goes to. The person's movement speed scales the times; Reduce motion,
or a speed of 0, gives the end at once. The state changes and the keys move at once: only what is drawn takes the
time. A movement begun during another starts from where things are.

## Materials

Every part is **made of** something, named in the look (`[dial] material = plastic`) and changeable as any setting
(`dial.material`, in the search: "dial material"). Shipped: `plastic`, `velvet`, `rubber`, `brushed` (metal; the dials
of Moulded, the owner's choice). A material is a small
file of numbers, `looks/materials/NAME.toml`, one recipe for all; a new one needs no code. Your own files go in
`$XDG_CONFIG_HOME/omaplane/materials/`: a new name is a new material, a shipped name changes the numbers you state.
A changed, new or removed file shows at once. A broken one is said and the last good one stays (a new broken one is
left out); a name that is not there, and a material whose file was removed, is drawn as plastic.

| number | range | |
| --- | --- | --- |
| `day_r day_g day_b night_r night_g night_b` | 0 to 1 | its own colour, all six or none (then the look's colour) |
| `roughness`, `gloss` | 0.05 to 1, 0 to 1 | how wide and how bright the highlight |
| `metal`, `aniso` | 0 or 1, 0 to 1 | a metal mirrors instead of having a colour; how much wider its highlight is across the grain than along it |
| `grain_round` | 0 or 1 | the metal's grain runs round the middle of its body (and turns with a dial), else straight |
| `glow`, `falloff`, `white` | 0 to 1.5, 0.1 to 8, 0 to 1 | velvet's edge glow: strength, how fast it dies, how white |
| `grain`, `grain_size`, `grain_long`, `grain_cross` | 0 to 0.3, 1 to 8 px, 1 to 64, 0 or 1 | the grain: strength, size, how long, a second across |
| `size`, `turn` | 16 to 8192 px (512), -180 to 180 | pictures: the width on the plane of one repeat, and its turn in degrees |
| `tint_r tint_g tint_b` | 0 to 4 (1) | pictures: their colour times this (in light), to dye or brighten them |
| `relief`, `calm` | 0 to 4 (1), 0 to 1 (0) | pictures: how strong the light catches them; how far the pattern fades to its mean colour, so that words read |
| `night_light` | 0 to 1 (0.2) | pictures: how much of their light is left at night |

**A downloaded material** (wood, leather, cloth, stone, from Poly Haven, ambientCG or the like):
1. Download it as JPG or PNG, 1K or 2K, and put its files in a folder `$XDG_CONFIG_HOME/omaplane/materials/oak/`.
2. Name it in a look: `[panel] material = oak` (panels, window frames, menus, bars), `[floating]`, `[key]`, `[ground]`.
3. To tune it, write `materials/oak.toml` beside the folder: `size`, `turn`, `tint_*`, `relief`, `calm`, `night_light`.
4. It shows at once, and again when a file changes; a broken or missing picture is said once and it is drawn plain.
5. Colour, normal (OpenGL or DirectX), roughness, metalness, height and occlusion are told by the libraries' names.

A pictured material takes its colour from the pictures (the `day_*` and `night_*` numbers do not apply), and its
roughness and metal where there are pictures of those; every other number applies. Words on it take the ink that
reads on its mean colour. Each repeat is kept at 1024 x 1024 texels, 11 MB of the card a material the look in use
names. The pictures go with what wears them: a window, a tray or the console carries its grain when it is moved,
and the ground's alone lie on the plane. A window resized by its left or top side keeps them where they are. Your
own colours file (`looks/colours/NAME.toml`, `colours = NAME` in the look) makes keys and hollows go with it.

On a material with a colour of its own, lettering, marks and the focus ring take whichever ink has 4.5:1 on it.
The console, the menus, window frames with their bars and whatever else stands raised are of `panel.material`, the
ground (when no wallpaper lies on it) of `ground.material`, grooves and fields of
`well.material`, things that float of `floating.material`, the lining of the dials of `tray.material` (`V` takes
velvet out of it). On a metal, lettering keeps the theme's ink, the metal is held back from that ink, and a dial's
pointer is in the ink too. A gauge's `glass` is its cover, not a surface. Not by material yet: fills and dividers.

**Glass for panes** (`[see-through]` of a look) is a material file of its own kind, `materials/glass-pane.toml` or
`materials/glass-NAME.toml`, six at the most: blur, tint by day and night (its share over a calm ground and over
one unlike it: a dock is clear, a menu nearly milk), saturation, rim, bend (`bend` px at the edge; with `bend_reach` above 0 it dies away inward, a third every `bend_reach` px), bright line and its width (`line_wide`, px), `bend_end` (with `bend_reach`: over the rim's width, the bend ends this deep instead, where a tight corner makes the rim narrower than its tail; without `bend_reach`: the bend is a dome's, this deep), a blur that is less near the edge (`blur_edge` px there, growing to `blur` `edge_reach` px in; 0: the same all over), glow, shade, the word
a rim that takes the colour of what lies behind in place of the bright line (`line_gain`, `line_lift` and
`line_sat`, each also `_night`: the pane's own colour there, stronger and lighter; `line_notch`: gone where the edge
faces up to the right or down to the left; Glass's dock, menus, search, notices and Control Centre, fitted to a
Mac's), the word
inks, `day_fill` and `night_fill` (the share of ink of a key, row or hollow on the pane, since no glass or raised
plastic lies on glass) and `shadow` (the pane's shadow, a multiple of the look's), `colour_past` (1: the colour behind, made stronger, is cut only after the tint
is over it), `night_add` (0 to 1: how far the rim's light adds at night instead of mixing toward white), `outline_day` and `outline_night` (a 1 px dark line just
outside menus and the search), each explained in
`glass-pane.toml`. A glass may also give the panels of components (Control Centre, Notification Center and the
like; and menus and the search, unless it is one a plate) a shade of their own in place of that shadow: `cast_ink` (the share of black; 0: none),
`cast_soft` (how softly it fades, a Gaussian in px), `cast_out` (how far past what it lies under half of it is),
`cast_down` (px it lies lower) and `cast_plates = 1` (under each card or tile, those that line up as one, instead of under the whole panel). Your own file of a name goes over the shipped one, and so does a section of that name in a look
(`[glass-menu]`). The corners of a pane are the look's `[panel]` and `[floating]` `radius`. All panes of a screen
share the soft pictures of what is behind them, made again only when that changes: one by the weakest blur on screen,
and where another glass asks for more, one softened again by the strongest, of which each pane takes the share that
gives its own blur. So a dock keeps its blur while a menu is open. The bend reaches as far out as the farthest asks. It is not the gauges' `glass` cover above, whose numbers are a look's
`[glass]` section.

## Groups

A group is an area of the plane: a low tray with its own colour, number and name, and a list of what belongs to
it. Make one by the right click menu ("New group", on a window it goes round it; on empty ground it lands empty)
or `group.new`. Made from a menu or the search, it is asked its name at once: type it and `Enter`, or click
elsewhere; `Esc` leaves it "Group N". Later: double click the name, or "Rename" in its menu. Drag it by its rim or bare ground and its members go along, with what rests on them, as one step
of undo; `Ctrl` and drag moves the frame alone. Drop a window or cube on a tray and it belongs (the tray is outlined
before you let go, and grows round it); drop it outside and it leaves. Nothing else changes belonging: not a
window that resizes. An app started while a group is in use (the one of the
object used last, or the one last gone to) opens in it; else nowhere on a tray.

- The name has a strip along the top that is its own, of one size as a title bar's words. What is
  dropped or started there stays and the tray grows up over it; where it cannot, the newcomer goes below the name.
- A window that grows or shrinks by itself (a terminal's cells, a video's size; the console's columns and a cube
  too) takes its tray's side with it, a margin off: out where it grew, and in where that side held it. A side you
  set wider stays. Where the ground is not free the tray stops and the member goes on over its rim, never under the
  name; a window that would grow onto another tray makes way instead.
- A tray never lies over another tray, nor under what is not its own: it grows, is made, moved and resized only
  where the ground is free, and what is dropped half on a tray with its middle off it is set beside it. Nothing
  else is ever pushed. With no room in or beside it, a newcomer stays out.
- Its sides and corners resize it, not smaller than what lies in it: taken from 10 px outside the edge to 6 px
  inside, so that the margin beside a member (18 of its 24 px) moves it.

- `Super` + `1`..`9` goes to the group of that number, also from inside an app; again goes back.
  `Super` + `Shift` + number puts the app in use into it; where that leaves it partly out of sight, the view goes
  to it. A number no group has does nothing.
- Right click a tray: go to it, fit to contents, rename, colour (the accents), remove (only the frame goes).
- Actions: `group.new [app]`, `group.go [group]`, `group.add group [app]`, `group.remove`, `group.fit`,
  `group.name [group] [NAME]` (without a name it is asked for), `group.colour [group] [colour]`, a group by number or name; `app.go`, `app.move`,
  `app.resize` and `app.close` work on it as `group.N`. The listing says who is in it. The search finds it by name.
- Kept over a restart with its members. A window that is closed, or ends with the desk, is forgotten; one that
  stays through a restart ("Apps that stay") is not yet put back into its group.

**Omarchy's settings (not changed by omaplane).** `Super` + number is Omarchy's workspaces, so Hyprland takes it
before omaplane sees it. To give it to omaplane while it has the focus, the same kind of rule as the one for
the other `Super` keys (`hypr/omaplane.lua`, see "Omarchy's window and app keys") is needed for
`SUPER + 1..9` and `SUPER + SHIFT + 1..9` (by key code `code:10`..`code:18`): pass the key to the window when the
active window is omaplane, else run the action bound there before (the owner's has it:
`omaplane groups: start/end`). Workspaces are then reached from inside omaplane with `Super` + `Tab` and `Super` + the wheel, which stay Omarchy's.

A closed app goes in no group. When undo puts a tray back, its members come onto it again, and what has come
onto that ground since moves off.

## Kept over a restart

***Restart omaplane*** (search, `--do restart`) starts the desk again from the program file as it now is, in the
same process, with every app and window kept; *Quit* closes the apps as before. When the file at the path the desk
was started from is another and has been still for a few seconds (looked at once a minute), a notice offers
*Restart* or *Later*; it says so when the new version cannot keep the apps. The new program is asked for its
version first (`--words`): one that cannot be run leaves the desk as it is. A notice takes clicks only. Apps left
in an omaplane of another version are told of at the start, to be closed or left. A restart keeps what a new start
keeps: not where a single window's view looked, and no window of another computer.

**Your settings** are there again at the next start, with no save to press:
`$XDG_CONFIG_HOME/omaplane/settings.conf` (else under `~/.config`) holds `look = NAME` when the look (or preset) is not Moulded,
and an `id = value` line for each thing you changed, by the ids of `build/desk --list`. A text file: edit it, or
copy it to another computer (a preset of your own is a file of its own, in `$XDG_DATA_HOME/omaplane/presets`,
else under `~/.local/share`). It is written at once, whole or not at all, and only the lines of what you changed
are touched: your comments, ids this build does not know and lines it cannot read stay (the last two are said at
start). It is read when the desk starts, not while it runs (looks and materials are: see "Looks").

**Kept by look.** Every setting is either the look's (how it looks and is laid out) or yours; which, each says
where it is declared (`Whose` in `src/settings.blood`). What you choose of a look's in one look changes nothing in
another, and is there again when you come back.

| Kept by look | Yours, the same in every look |
| --- | --- |
| accent; wallpaper and its picture; the dock and the top bar; every part of the HUD (when, where, over apps, order); menus (form, disk, colours, words, outer ring); flat desktop, tiling, room for bars, desktop icons, maximise key, double click on a title bar, minimise into the icon and its effect; maximise time and its border; whether maximised windows stay; shadows on apps; the keys line; glass of the AI models tab; the size given to the settings window | day or night; reduced motion; drawing (Everyday or Movie); the pointer lies; resting on things; reopen; shells outlive the desk; go where asked; console at start; screens; start at login; film size; clock hours, seconds, week numbers, week's first day; sounds; every app's own settings |

The numbers of a look's file that you change are the look's too. A
look's is a line `look.NAME.SETTING = VALUE`, such as `look.Glass.dock.grow = On`. The name may hold spaces and
dots; `=` in a name is written `%3D` and `%` `%25`. A look that is gone keeps
its lines. A copy of a look of yours takes its choices along; deleting one deletes them (`Ctrl+Z` brings them back).

**A file of before** had one line for all looks. At the first start its lines of a look's settings become those of
the look the file is in (`look = NAME`), and of no other: every other look starts from its own file. What that look
cannot use (`dock.align` where its dock has no alignment) stays as a comment. The file as it was is kept beside it
as `settings.conf.before-looks`. A general line written in later is taken the same way.

- The numbers of a look's file you change (depth, corners, `key.rest` ...) are kept by look as its choices are:
  `look.NAME.overall.depth = 150`. "Reset to the preset" drops them.
- Day or night, motion and the other settings of yours are no part of a look: neither choosing a preset nor
  resetting one touches them. Resetting a look (`look.own_values`) puts its choices back ("Kept by look"). **Reset all settings** (search, the settings window's "All settings" page,
  `--do settings.reset`; `Ctrl+Z` takes it back) puts look and everything else as shipped, starting at login with
  them. Windows, saved presets, files of your own and "Super keys in omaplane" (a line in Omarchy's bindings) stay;
  the sound's volumes are the computer's and stay too.
- What the command line asks (`--night`, `--set`, `--change`, `--keys` ...) holds for that run and is not written,
  until you change that setting yourself. `--do` is an action like any other and is kept. A picture (`--shot`)
  reads no file.

**What is on the plane:** `$XDG_STATE_HOME/omaplane/plane` (else under `~/.local/state`) has a line for each object the desk makes itself,
here the console and the things: place, open, floats, lifted, minimised, a thing's size, and what a thing is set
to (`own`, its app's numbers, when any is not zero). Windows are brought back by
their shells, a minimised one minimised. The console's own file of before (`omaplane/console`) is read once, while there is no `plane`.
With `--screens all` it also says where each screen's view looked (`@screen NAME x y tilt zoom turn`), and a restart
finds it there.

**What an app tells its feed** (`thing.kind.Reply.tell`, at most 4 KB, read by nothing in the desk) is kept in
`omaplane/told.WORD` beside it, handed back to the app in `Known.told`, and read by the feed's process
(`thing.kind.told`, the file named in `OMAPLANE_TOLD`), so that it survives a restart.

## After a fault

A desk that ends by a fault of its own (a trap, a signal such as SEGV or ABRT, an error) is started again by itself,
within about two seconds (longer where the system first writes a core dump), with its apps, windows and places, and
says "omaplane had to start again". The process you start only stands by (`src/comeback.blood`): it runs the desk
as its child and sleeps until that ends, so there are two processes of the name. It starts the program now on disk,
with the arguments of the start but those of one start only (`--do`, `--app` and the like), as *Restart omaplane*
does.

- **The end:** *Quit*, SIGTERM (also SIGINT, SIGHUP and SIGQUIT), logging out and the compositor's end are not
  faults. Ending the process that stands by ends the desk with it. Nor is a start that was refused, as for a
  `--preset` there is none of: an exit of 1 within 5 s of the first start.
- **Again within a minute:** it comes back without the open apps, which go on at their host, untouched, in case one
  of their windows is what ends it. *Quit* and start omaplane again to have them back. Reopening apps is left out
  too. A third fault within the minute and it stays down, says so on standard error and in `desk.log`, and how to
  start it.
- **Not brought back:** windows of `.omaplane` apps and of other computers, which end with the desk, and the
  connection for programs (`--agents`), as after a restart.
- The process that stands by is the program as it was when you started it; only the desk under it is new after an
  update, until you quit.

`tools/comeback.sh` holds it: killed by SEGV, a trap, Quit (also one that meets a trap on its way out), SIGTERM,
the compositor's end and a program that is gone, in a hidden session.
`OMAPLANE_WATCH=0` starts a desk that nothing stands by (the other checks do).

## Start at login

**Start at login** (search; off as shipped) writes `$XDG_CONFIG_HOME/systemd/user/omaplane.service` and enables it
for the graphical session; off disables and removes it. The switch shows whether the unit is enabled, also when that
was changed outside; an `omaplane.service` that omaplane did not write is left alone. Turning it on starts nothing.
It starts the program, published copy's `start.sh` or package this desk was started from (`src/at_login.blood`):
after that has moved, turn it off and on. Check: `tools/login.sh`, with a systemd of its own.

- **Way back:** *Quit* ends it until the next login, and Omarchy is there underneath. A fault of the desk is met
  as for any start ("After a fault"), and systemd does not start it a second time. The unit starts anew only when
  the process that stands by is itself gone by a fault; three such starts within a minute and it stays down
  (`systemctl --user reset-failed omaplane` lets it start again).
- **Omarchy's bars** come up after omaplane and stay under it: Hyprland is told so for the running session
  (`../outside/src/hyprland.blood`, `tools/bars.sh`). `hyprctl reload` forgets it, and an update of Omarchy
  does one and starts its shell again; `hypr/omaplane.lua`, where it is loaded, says it anew each time. Without that
  file the bars show until omaplane leaves full screen and comes back (`F` twice).
- **From a text console** (Ctrl+Alt+F3, log in): `systemctl --user disable --now omaplane`.
- **A desk that runs already** is left to run: the unit's start ends at once. Started by hand beside the unit's, a
  second desk opens, as two started by hand do. A checkout's own `build/desk` does not: over a desk that runs it
  says so and ends, as it would write that one's files. Try it in a hidden session (`tools/headless.sh`).
- **The apps** are kept by their host in a scope of its own, as for a desk started by hand: a crash, *Restart
  omaplane* and *Quit* with "Keep them running" leave them. Logout ends them, with user lingering on or off.

## The right-click menu

Right click (pressed and let go without moving; a right drag still turns the view. On a flat desktop, where nothing turns,
the menu is there as the button goes down) on:

- a thing: next shape, pause, colour, shape and glow as submenus, close;
- an app's title bar or rim, or a tile: fill the view or put it back, go to it, minimise or bring back, close;
- a control of the desk: mute, press, choose, switch, reset to its start;
- empty ground (where the look lists no rows of its own, see "Icons on the desktop"): look, night or day, undo, redo,
  search apps, home view, lean, full screen. On a flat desktop:
  wallpaper, look, night or day; undo, redo; search apps, the HUD; full screen; settings. A window's menu there
  leaves out what moves the view or lifts, and New group.

A right click inside an app's window is the app's. The `Menu` key or `Shift+F10` opens one while no app has the
keys. A menu is a **list**, its submenus beside their rows, to any depth (each on the other side at the screen's
edge, and a list longer than the window scrolls with the lit row): `↑` `↓`, the wheel or the pointer choose, `Enter`
or a click takes, `Right` goes into a submenu, `Left` or `Esc` out. Letters typed go to the row whose name starts so
(a space within a second of them is part of the name, else it takes the lit row). The setting `menu.form` makes it a **sun**
instead (`Sun`; `Auto`: while it stays readable): rows as rays, the chosen one level at the right, turned by
wheel, arrows and `Tab`, taken by `Enter`, the centre or a second click where you asked, submenus as ring
slices over the rim.
`Esc` or a press elsewhere closes it and does nothing else; its rows' shortcuts work while it is open. Every row
is an action, so `Ctrl+Z` takes back what it did. A new action needs one row in `src/menu_rows.blood`.

`tools/front.sh` checks it (part `menu`, needs foot); its rows, keys and place are unit tests.

**Menus a look says whole.** A look's bar may give, in `[bar]`, `desktop_menu` (a flat desktop's ground),
`icon_menu` (the chosen icons) and `title_menu` (a window's title bar on a flat desktop; `-`: no menu, as on the
Mac), written as a top bar's menus are ("Bars"). `{file:WHAT}` places the desk's own row for `desktop.file WHAT`,
left out where it cannot be done; a file action itself a look cannot name. `Head / {…}` puts it in a submenu.
`[row_words]` of the look's settings file renames a row by what it does (`desktop.file:trash = Delete`),
`[row_signs]` gives its drawing (an empty one: none). Without these keys the menus are the desk's. Keyed by a
setting's id (`overall.gloss = Shine`), `[row_words]` is also what the settings window and the search call it; `accent:NAME` is
what the search's line and a group's menu call the accent of that place (Glass: `accent:amber = red`).

- **Glass:** the Mac's desktop menu; an icon's is the desk's; a title bar has none. Look, Night, Undo, Redo, the
  search, the HUD, full screen and Settings are under the sign at the top bar's left, with "About This Computer".
  The top bar's File on the desktop has Finder's rows, grey while they can do nothing (`greys = yes` of the piece).
- **Skylight:** Windows' desktop menu (what it has not is under "Show more options"), file menu (Copy, Rename,
  Delete as keys) and window menu (Restore, Move, Size, Minimize, Maximize, Move to, Close).

**Move and Size** (`app.hold APP size=BOOL`): the window is held with no button down. The pointer drags it (for a
size, its right and bottom edges), the arrows step it by 10 (with `Ctrl` by 1), `Enter` or a left click keeps it,
`Esc` puts it back; every other key is swallowed meanwhile. Greyed on a window that is minimised or fills the
screen. Checked by `tools/menus.sh OUT grab`.

**Send to** (the icon menu): "Documents" (`desktop.file send-documents`) copies the chosen files into
`XDG_DOCUMENTS_DIR` under the next free name, so nothing is written over; there is no row where that folder is not
there or is the desktop itself. "Desktop (create shortcut)" (`send-link`) is Make Alias. Removable disks are not
listed. Checked by `tools/menus.sh OUT send`.

How wide a list is: `[menu_row] end` of the look's set is the room after its longest name (0: the desk's own), and
`least` the least it is wide (0: the desk's 190), `strip_least` that of a list with a row of keys, `file_least` that of
the menu of the desktop's icons. A sign or a title of a bar may say the least its own menu is wide (`menu_wide` of
the piece, at most 320; Glass's sign: 252). `plain:ROW =` in `[row_signs]` (`plain:under:search =`) gives a row that opens to the
side no chevron, as Windows' "Show more options" has none.

`Home` and `End` light the first and last row. While a submenu is open, a pointer going slantwise towards it
crosses other rows without choosing them; one it stays on is taken after 0.3 s. `tools/menus.sh` checks the looks'
menus, and with its parts `icons` (Skylight) and `icons-glass` what the desktop's icons do.

## Close, asked first

`Delete` with an object selected opens a small dialog at it, over the desk: "Close Weather?", a line on what
happens where that is not plain (a window is asked to close and may ask to save; a group's tray goes and its apps
stay; what is kept on hand comes back from the search or the dock), and `Keep` and `Close`. `Enter` closes, `Esc`
or a click outside keeps, `Tab` and the arrows choose; a held key does nothing. With nothing selected `Delete`
does nothing.

Where one types, `Delete` stays the app's: in a window with the keys, the desk takes it only after a press on that
window's bar or rim with nothing typed or clicked inside since (maximised too). The desk's text fields keep theirs.
A menu's `Delete` asks about its object; its `Close` row still closes at once. In the search and scripts it is
`app.ask_close`.

## The front layer

What stays before the person while the plane leans, turns, zooms and moves: a second page of the same parts in
window pixels, level and sharp, floating with a soft shadow. So far it holds the search (`src/front.blood` for the
layer, its keys and pointer; `src/searching.blood` for what it finds and does; `src/search.blood` for the order).

```sh
build/desk --front-demo      # twelve made-up rows with this machine's icons
build/desk --front-icons     # loads every installed app's icon and reports
build/desk --screens all     # a window on every screen for this run, as the setting "Screens" keeps it (tools/views.sh)
build/desk --windows-demo    # a grey window on every screen for 16 s, what each hears (tools/screens.sh)
tools/front.sh                                                     # the search and the right-click menu (needs foot)
```

The layer has two pages, each with its own parts, shadow, rise and fade: the dock's, and the search's or a menu's
over it. It has its own depth picture, so an app's frame under it does not redraw the plane.

## The dock

A tray at the bottom middle, level and still while the plane moves, in your look and light. It is a row of keys: in it are the apps you keep, in your order, then whatever else is
open, in the order it came. Nothing in it knows a kind: the console and cubes are in it like any window, by their
desktop entry, app id or name. It is one component of the HUD (below).

- **Look.** A kept app that is not open lies flat on the tray; an open one stands up as a key; the one in use is
  that key pressed in, with an accent mark. One being started is half up, with a grey mark. Several windows of one
  app are one key with a count. Flat against raised says running or not without a row of dots.
- **Asking:** an app that asks for attention and is not in use has a plate of the accent under its icon, and a
  dot on its bar. It stays still, until it has the keys.
- **Press:** not open: starts it, as the search does. Open: the view flies to it and it gets the keys; a maximised
  one fills the view again. Already in use and all in view: back to where you were. Several windows: a list over the key, a row a window by its title (without the ending they all share, as the app's
  name), the one in use ticked, a minimised one said; the close key at the end of the row pointed at closes that
  window and the list stays; then "New window". The key pressed again shuts it. A window that is in the dock
  ("Minimising") has a diamond before its title, and an app whose one window is there lists it too.
- **Press in Glass, as on the Mac** (`apps.front`, its bar's `click`): every window of the app comes to the front
  where it is, the one used last on top and with the keys. In front already, nothing changes: no going back and no
  list. No window moves to another screen; a screen that another app's maximised window fills shows the app's window
  over it, and a maximised one of the app's that is its top one on a screen fills it again. A minimised one stays so
  while another of them is up; with none up, the one used last comes back. Not open: starts it. Off a flat desktop
  the view flies to the one used last. `Enter` on a key and the map still do `apps.press`.
- **Middle press:** one more. **Right press:** the object's own menu rows, then New window and Keep in dock or
  Remove from dock.
- **The menu on a flat desktop** comes as the right button goes down, or after half a second on a held left button.
  It lists the app's windows by their titles, then New window, Keep or Remove, and Show all windows and Quit
  (`apps.quit`: each window is asked to close, and asks what it asks).
- **Hop** (the Mac's; Glass): an app on its way to a first window has its icon hop until the window is there
  (`bounce` px high, `bounce_ms` a hop, one every `bounce_every`, at most `bounce_most` for one that never comes
  up), and one that asks for attention hops `bounce_asks` times; its dot or accent stays. The hop it is in is
  always finished. None with reduced motion or movement at 0, and none in a look that names no `bounce`.
- **The name** over a key (Glass) has a tail to it (`label_tail`), is there at once from key to key, and fades
  over `label_fade` ms once the pointer is off them.
- **The dock's own menu:** a right click beside the keys or on a line. Where the file names rows (`menu` of the
  `apps` piece; Glass: hiding, magnification, position, minimise, Dock Settings) they are shown, else the menu
  every bar has (move, when it shows, remove, add). A row is `words > action`; `{a/b}` in the words is `a` while
  the choice is off and `b` while it is on; `head / name` puts `name` in a list under `head`. `dock.option
  hiding|magnification` turns the other way, `dock.option position|minimise TO` sets and marks it.
- **Options in a key's menu:** the rows of `options`, where the file has them, in place of Keep and Remove; in
  them `{app}` is the app (Glass: Keep in Dock, ticked when kept, and Show in Files, `apps.files`, the folder of its
  desktop entry). `menu_tail`: the menu has a tail that high down to the dock, of the menu's glass. `menu_over`, `menu_lead`: it ends that far over the dock and begins that far left of the
  icon's middle (0: 8 from the tail, and centred). `menu_least`: the least it is wide (0: 190, as any menu).
  `menu_shade`: the icon under its open menu is darkened by so much.
- **Places at the end** (the Mac's; Glass): past a line, the rows of `ends`, each `words > apps.place
  downloads|trash`. A click opens the folder or the trash in the file manager (`xdg-open`); a trash no installed app has a
  view for (`x-scheme-handler/trash`) opens as the plain folder its files lie in. The menu has Open
  alone, and they are not dragged, kept or removed. An opener (`xdg-open`, here or from anywhere
  else) is no app: nothing of it is in the dock while it works, and one that ended well leaves no empty window. The trash shows full while the home trash has anything in it
  (the kernel's watch says so; nothing is drawn meanwhile). Emptying is the file manager's.
- **The Downloads stack** (the Mac's; Glass, `stack = 5 104 100 56` of the bar's `apps`: cells side by side, a cell's
  width and height, its picture): a press on Downloads opens what is in the folder over the dock instead of the file
  manager, with "Open in Files" at the end (and how many more there are). A press on a file opens it (`xdg-open`; a
  folder in Files); a file dragged out is a Files drag, so it moves (or copies) as there, with Undo. The grid is at
  most five lines, the list at most 40 rows. The arrows go through both. The key's right press has "Sort by" (Name,
  Date Added: when the file came into the folder, Date Modified, Kind), "View content as" (Grid, List, Automatic: a
  list up to six things, else the grid) and "Open "Downloads""; both choices are settings (`dock.stack_sort`,
  `dock.stack_view`). The folder is read when the stack opens, by the Files windows' readers: the pane opens at
  once with what was read before (nothing the first time, "…" beside "Open in Files") and is filled when the answer
  comes. The Mac's fan is not there.
- **Drag** a key to order the row; drop an open app among the kept ones to keep it.
- **Pointer over a key:** it rises and its name shows; its objects on the plane are marked as the focus marks them
  (not its windows in a look with `[window] ring = 0`, as Glass).
- **Magnification** (the Mac's; off as shipped): in Glass, the settings "Magnification" (`dock.grow`) and "Magnified
  size" (`dock.large`, on the scale of "Dock size"). The key under the pointer grows the most, its neighbours less,
  to nothing `grow_reach` keys away (`grow_to`, `grow_reach` of the bar's `apps`). They are pushed aside and the row
  and its pane widen; the pane keeps its height, and the keys grow over it: upwards, at the top edge downwards. What
  is under the pointer stays under it, so the pane's ends may pass the edge of the screen until the pointer goes
  towards them. A file that says no larger picture than at rest grows nothing. Reduced motion: at once.
- **At the left or right** the dock stands in a column: keys one under another, the line across, the dots at the
  screen's side, names, menus and their tails beside it, and pictures that grow, hop or take a minimised window do so
  sideways. Its sizes are the bottom's turned a quarter (the Mac was not measured there).
- **Keys:** `d` while no app has them (else the search, "Go to the dock"). `Left` `Right` `Home` `End` (`Ctrl`: move the key),
  `Enter` press (`Shift`: one more), `Up`, `Menu` or `Shift+F10` its menu, `Esc` back. Any other key leaves.
- **Hides**, moves and goes as every component does (see "The HUD"): by default it is away while an app fills the
  view and comes when the pointer rests at its edge.
- How it looks and what a click does are its bar's file (see "Bars"); "Dock size" (group "Dock", `dock.size`) is
  yours in any look: padding, gap, seam and corners follow it in proportion. `--back dock.size` returns to the
  file's. A row with more apps than fit shrinks them together.
- The actions are `dock`, `apps.press`, `apps.front`, `apps.quit`, `apps.new`, `apps.keep`, `apps.move`,
  `apps.menu`, `apps.files`, `apps.place`, `apps.hide`, `dock.option`; keeping and moving can be undone. The kept apps and their order are one line each in
  `$XDG_STATE_HOME/omaplane/dock`.

An app asks with
`xdg_activation_v1`. Without a good token it is only marked. A good one comes from the app with the keys (a link
opened from a terminal shows in the browser) or from a start of ours (`XDG_ACTIVATION_TOKEN`): the named app is
gone to, and the view moves only if it was not all in sight. A start answered by a program that runs already leaves
no empty slab behind. `attention.go` off: such asks are marked too (our starts are still gone to). The action is
`app.attention`, and `p.list()` says `asks`.

A window's picture on the key is for later. `tools/front.sh` checks the dock and the map (part `dock`); the dock's
order, grouping, press meaning, hide rule and layout, the HUD's layout and the map's places, targets, frame and
movement threshold are unit tests.

## The map

A small model of the plane, at the bottom right: the dock says which app, the map where you are, and takes you
there. Every object is a small block in its true place and proportion, with its icon, standing as high as its
object does (less than true); each group is a flat plate in its colour; an object that asks, is in use or is
minimised is marked as on a key. The frame in it is the view: the four corners of what is seen, so it shows turn
and lean, and where the horizon is in the window it goes to the farthest ground under it.

- **When** (`map.show`; While moving is the default). While moving: it
  comes when the view has moved 40 px, zoomed 8 %, or turned or leaned 4 degrees since it rested, and something is
  out of sight; it stays while the pointer is on it or a drag from it goes on, and fades 1.5 s after the last move
  (with reduced motion it comes and goes at once). It never comes over an app that fills the view. Where it is not
  drawn it takes no input.
- **`m`** shows it and keeps it, and puts it away again; the action is `map`, found in the search as map, minimap,
  overview or navigator. On a flat desktop neither has it ("A flat desktop").
- **Drag the frame** to move the view; press bare ground to go there, or drag it to take the view along. The wheel
  zooms the view about the point of the plane under the pointer. A right drag (or Ctrl and left) turns and leans
  the view as on the plane. One drag is one step of undo.
- **Blocks:** press to fly there, again to go back; middle press for one more of its app; right press for its
  menu; drag to move the object (the plane's rules of room and height, one step of undo). A plate is pressed where
  no block is.
- The map holds all objects with some air, and at least a screen's worth of the plane. When the middle object would
  be under 14 px short, the farthest are left out of the fit and lie at the rim towards where they are; a view off
  the map shows as a dot at the rim. It keeps its scale until something leaves it or could be a third larger.
- Its size follows the window (ground from 160 by 96 to 240 by 150 px).

## The HUD

Small level things held to the view, one list of them (`src/hud_list.blood`): the dock, the map, the **clock**, the
**sound** tab, the **AI models** tab and the **view
keys** (show everything, straight and level, home, zoom in, zoom out; not shown until you put them there); inside a
thing, the back button and its app's panes instead ("Stepping into a thing"). Each has
one of eight places (the corners and the middles of the edges), when it shows (never, while moving, at the edge,
always), whether it stays over an app that fills the view, and its order among those of one place. These are
settings (`dock.show`, `dock.place`, `dock.stays`, `dock.order`, and the same for `map`, `viewkeys`, `clock`,
`audio`, the sound tab, and `models`), in the
settings app and the file like any other.

In a look with a bar along the top edge (Glass, see "Bars") the clock, the sound and the AI models are keys on that
bar, and what a tab opens hangs under its key instead. So it is with a bar over the whole width that has them
(Skylight: "A pane of tiles", "The month as a pane", "The AI models as a pane").

**The clock** says the day and the time (`clock.hours`: by region, as shipped, or 24 or 12; by region is 12 hours
with AM and PM where the C library's `t_fmt` has them for `LC_TIME`, as under en_US; names in English), in the machine's
time zone, with `clock.seconds` also the seconds. Shipped shown always at the top middle, also over a maximised app. There it is a **tab**: the screen's
top edge pushed down, 26 px high, with the material and light of the look (`src/clock_draw.blood`;
its outline is `../kit/src/tab.blood`, its words and calendar `src/clock.blood`). The title of a maximised window is cut before it, the bar's keys
stay free, and presses beside its shoulders go to what is under. In another place it is a plate. Over an app's own
full screen it is gone. A timer on the machine's clock wakes the desk when the minute (or second) turns, for one
picture, and only while the clock is up; it is right after sleep and when the time is set (a new time zone: from the next
minute).

**Open.** A click on the clock stretches it down (as a plate elsewhere: away from its edge), in the time of a
flight (`app.flight`; at once with reduced motion), over a large app too: the day and time written out with the
zone's name, a month with today in the accent, and the settings 24 or 12 hours, seconds, week numbers
(`clock.weeks`, ISO 8601, a row's Thursday) and the week's first day (`clock.week_starts`). The month's keys, the
wheel, the arrows and Page Up/Down go to other months; a press on its name or Home comes back to today. A click on
the header, beside it or `Esc` closes it and the app that had the keys has them again. No appointments.
Opening is the HUD's (`src/unfold.blood`): another component that opens says its size, spots and content.

**The sound tab** (`audio`) is a second tab just right of the clock, a speaker and nothing else: crossed out when
muted, with one, two or three waves by the volume. The clock stays in the middle of the screen. The wheel over it
changes the output's volume, 5 % a notch and never over 100 %; a right click mutes or unmutes it (**Shift** and a
right click is the component's arranging menu, as is Arrange the HUD). A click opens it (`src/sound_tab.blood`,
`src/sound_draw.blood`), one tab at a time:

- **Output**: its mute switch and volume, then every output, the one in use marked; a press makes another the
  default, and what played on the old default moves to it. A program that was put on another device stays there.
- **Microphone**: the same for the inputs (no monitors of outputs), with a live level while it is open.
- **Open mixer** goes to the console, starting it if need be.

Five devices show on each side, and the wheel scrolls the rest; of a longer list the one in use is named over the
slider too, and one that newly is in use is scrolled to. Keys: `Up` and `Down` through the devices and the
mixer's key, `Enter` or `Space` takes one, `Left` `Right` and `M` are the volume and mute of the side the keys are
on, `Esc` closes. Volume and mute are the console's actions (`sound.volume speakers 40`, `sound.mute microphone`),
and `Ctrl+Z` takes them back, on whatever is the default then; choosing a device is `sound.output NAME` and
`sound.input NAME`, not a step of undo, and the search finds the devices by their names.

It is the desk's one sound client, the console's: one connection, held also while the console is closed. The
microphone is listened to only while the tab is open or the console is in view (where it moves only while another
program records). Without a sound system, or without an output or an input, the tab says so, and it finds a sound
system that comes or restarts.
`tools/sound-tab.sh` checks it in a hidden session against a sound server of its own.

**The AI models tab** (`models`, a chip, right of the speaker) shows the models set up on this computer and on the
machines `startdgx` knows, and the paid subscriptions, as one piece that folds (`src/panel.blood`).

- **Running**, on top: each model that runs, starts or stops, on whichever machine, on a raised card with its name,
  its machine and its state. Nothing runs: no such part. In a look with keys the card has its **Stop** key (at rest
  while a start or stop we asked for is under way); with switches it has no such key, the model's line being the one
  switch, and **Open in Pi** stands there in its place. What else a running model offers is behind the card's **…**
  key (below).
- **Sections that fold**, one for the subscriptions and one a machine; opening one shuts the others, and a press on
  the open one shuts it. Shut, a section is one line: chevron, name and, at the right, how many run there and how
  many failed, its free memory or why it gives nothing, with a meter of the memory used where the machine says its
  total; for the subscriptions, the fullest of their limits. At first this computer's is open; which one is open is
  kept while omaplane runs.
- **Each machine's section lists all its models**, running ones too, in their order, as flat lines: the name, and
  at the right its kind, or that it is **Running**, **Starting…** or **Stopping…**. Pointed at, or reached by the
  keys, a line takes a tint and shows its **Start** or **Stop** key there. One that does not fit says what it needs
  and has no key; one that failed says why under its name until it runs.
- **Switches** (`list_switches`: Glass and Skylight) stand in place of the keys, always: on when the model runs or
  starts, at rest while our start or stop is under way, with the word beside it; one that does not fit has a switch
  at rest and what it needs. They are the switch of the look's Settings window, its `switch_w`, `switch_h`,
  `switch_off` and `switch_round` (`looks/settings/*.toml`).
- **Motion:** a section slides open and shut, what is under it and the tab's own edge moving with it, the chevron
  turning; the wheel glides the list by px. Lines are cut at the edge they pass under. It takes the time and curve
  of the tab's opening, and with reduced motion none. A list longer than 70 % of the window's height scrolls
  inside a tab that keeps its height. Still, it draws nothing.
- **What a running model offers**, by Omarchy's own commands, only what applies. **…** on its card unfolds a line
  of keys under it (one model's at a time); in a look with keys **Open in Pi** stands first on that line.

  | key | when | command |
  |---|---|---|
  | **Open in Pi** | a text model; Omarchy opens a local model in Pi whatever the default agent is | `omarchy-agent --inline --local-model TARGET --cli`, in a terminal window |
  | **Make default** | a text model; **Default**, at rest, when it is that already | `omarchy-default-agent --select local TARGET` |
  | **Share**, **Stop sharing** | this computer's, where Omarchy can share, or it is shared | `omarchy-models share RECIPE`, with `--off` to stop |
  | **Update** | this computer's, when the catalog has moved on from it and it is not updating | `omarchy-models update --detach RECIPE` |
  | **Show the log** | a model of this computer that failed: a press on its line, or `Right`, unfolds the key | `omarchy-models logs RECIPE`, in a terminal window that waits for `Enter` |

  `TARGET` is the recipe here and `host/recipe` elsewhere. An agent opens on another computer only where Omarchy is
  **paired** with it (`~/.local/state/omarchy/agent-local/network.json`, which the desk has `omarchy-models network
  --write` write anew each time the pane opens; its host is matched to `startdgx`'s by its first name, without
  regard to case); else the line says "Pair this computer in Omarchy to open an agent". The default local model is read from `~/.config/omarchy/defaults/local-model`. A host
  or recipe reaches a command only as letters, digits and `._-`. A command that fails says why at the top. A model
  is not removed from here.
- **Keys:** `Up` and `Down` through cards and their two keys, headings and the lines of the open section, `Enter` or
  `Space` presses or folds, `Right` opens and `Left` shuts a section or a failed model's line, `Esc` closes the tab.
- **Glass (a trial):** the setting "Glass AI models tab" (As the look, Off, On; `/`, or `--change models.glass=2`; undo
  takes it back), or a look that says `[see-through]` `models`, makes the tab see-through, closed and open: what lies under it blurred, lightly tinted and a little more saturated,
  bent in at a curved rim with a bright line where the light falls. The small words take more ink to stay readable.
  Only as a tab of the top edge; placed elsewhere it is the plate it was.

A dot on the chip and on a card says that something runs. It is a face over Omarchy's own commands and no more
(`omarchy-local-ai status`, `omarchy models start|stop`, `startdgx hosts|status|start|stop`, and the models' and
agents' commands above and below), each in a process of
its own that the desk never waits for. There is a tab only where they are found (`src/models_run.blood`), or
Omarchy's usage records (below). Open, every machine is asked every 5 seconds; closed, this computer at the start
and every 5 minutes, and no other; hidden by `models.show`, nothing. A read is given up after 20 s ("Does not
answer"), a stop after 200 s, a start after 25 minutes. A press is not a step of undo, and the search does not
start models. A start or stop under way goes on when you quit, but where Start at login runs the desk, systemd ends
its command with it. `OMAPLANE_MODELS=0` leaves it all out, as the hidden sessions do; `tools/models-tab.sh` checks
the tab against made-up commands, the real ones hidden and without a network.

The section **Subscriptions** shows the paid ones as Omarchy's agents panel does: each
one's name and plan, and for each limit window a meter, how much is used and how long until it resets. From 80 %
used the meter and the figure take the look's accent. A prepaid balance has its own line, several accounts each
their lines (by the account's name, never its address), kept figures say how old they are, and a lapsed sign-in
has a **Sign in again** key. The figures are Omarchy's records
(`~/.local/state/omarchy/agents/usage`, or under `XDG_STATE_HOME`; `src/usage.blood`), read every 5 seconds while
the tab is open. When it opens and the newest is older than 5 minutes, `omarchy-agent-usage-update` runs once, given
up after 2 minutes. Without that folder there is no such section; with it and no tools for local models, the tab
shows the subscriptions alone.

**Agents**, where `omarchy-agent-account-add` is found (`src/agents.blood`, `src/agents_run.blood`):

- **`+`** in the head (or the `+` key) lists what can be added, subscriptions and pay as you go, as
  `omarchy-agent-account-add --check` says them, each as a first sign-in or a further account. With nobody signed
  in, the pane opens on this list.
- A choice runs `omarchy-agent-account-add --events` by itself and the pane follows it: its words, a code to
  confirm, a field for a pasted code or API key (Ctrl+V), **Open page** (https only, by `xdg-open`) and **Stop**.
  For a sign-in to another account than the browser's own the key is **Copy link**, to open in a private window.
  `Esc` stops and goes back; a sign-in that has not ended 3 s after it was asked to is killed. What is pasted goes to the command's standard input and nowhere else; the field shows
  dots and is written over once sent, stopped or left.
- A press on a subscription's line shows its keys: **Open** (`omarchy-agent` in a terminal window), **Default**
  (`omarchy-default-agent --select`, the account taken into use too), **Use**, **Rename**, **Add** (a further
  account, named first) and **Forget**, which asks before `omarchy-agent-account-remove`. The default agent's line
  has a dot; the pane's foot names it. A command that fails says why at the top of the pane.
- Which command codes on which subscription, and the agents' names, are omaplane's own (after Omarchy's panel);
  addresses are never shown.

The look of the lines is the look's file: `list_title`, `list_weight`, `list_head`, `list_group` (the cards that
group rows), `list_word`, `list_meter` and `list_switches` in `bars/skylight-models.toml`; a look without such a
file takes them from its Control Centre's (`bars/glass-control.toml`).

**Arranging**, by hand:

- **Drag** a component by its plate (its rim, or between its keys). The eight places show, the nearest is marked,
  and it settles there; beside another, on the side you let go. `Esc` puts it back.
- **Right click** its plate (on the map: any bare spot): Move (it is in hand until the next click), When it shows,
  Remove, Add another here. A right click on a dock key or a block of the map is still that object's menu.
- **Arrange the HUD** (in the search, and in the menu of empty ground) shows the places: a `+` on an empty one
  offers what can be added; components are dragged by any part. `Esc`, `Enter` or a press on bare ground ends it.
- The search also has "Put the view keys on the HUD" and the like. One that was removed comes back showing always.
- Every change is one step of undo and is kept over a restart. The actions are `hud.put` and `hud.arrange`.

One function lays them out: none lies over another, all inside the window; a middle one gets the width the corners
leave (the dock's row then shows fewer keys, the last opening the search), and where there is none it stands clear
above or below them. A new component is one entry of the list; a row of action keys needs no other code.

## Drawn back

The plane as the switcher, whatever the dock is. Hold `Alt` and press the key above `Tab`: the view draws back,
straight on, until every open object is in sight, each with its icon and name; the dock is away meanwhile.

- **Choose** by pointing (a press goes at once), by the arrows, by typing the first letters of a name, or by
  pressing the key above `Tab` again (in order of last use; `Shift` back). Let go of `Alt` to go there.
- **Back:** `Esc`, or letting go with nothing chosen, gives exactly the view from before, a large window large
  again. Nothing is added to the undo history; going somewhere adds one step (`app.go`).
- **Tap:** `Alt` let go within 0.15 s goes to the object used before this one, and the next tap back.
- **Groups** are in it whole, each with its number and name on its top edge. A press on a tray's bare ground or
  name, or its number typed first of all, chooses the group and goes to it. A tap, the key pressed again and the
  arrows walk the objects only.
- **Names** keep their size on the screen however far the view draws back (also below the usual least zoom). Where
  two would overlap, the later in order of use shows its icon alone, or nothing; the chosen one always shows both,
  and the pointer takes the nearest object.

A look may say it otherwise (`[overview]`; Glass, after the Mac's Mission Control): `ms` out and back (250); `pill`,
a name only on the object pointed at, on a pill that high in its middle (27); `ring` and `ring_out`, a ring in the
accent round it (5, 1 out); `dock = 1`, the dock stays and the objects keep clear of it. A flat desktop does not draw
back: there `Alt` and the key above `Tab` goes to the window used before (see "A flat desktop"), and all windows are
shown by their own view ("All windows").

The app that had the keys is sent none of it. Not on the board, nor during a drag. The key is one constant
(`src/overview_view.blood`; the settings hold no keys). The rules are unit tests (`src/overview_tests.blood`); the
real window is a step of `tools/front.sh search`.

## Layout

The drawing is the engine's, a package of its own: [`../engine/README.md`](../engine/README.md). What speaks to the
compositor outside is another: [`../outside/README.md`](../outside/README.md). The objects on the plane, groups, undo
and the plane's file are a third: [`../space/README.md`](../space/README.md). The looks, materials, presets and
colours, and the tab with its glass pane, are a fourth: [`../kit/README.md`](../kit/README.md).

| File | What |
|---|---|
| `hud.blood`, `hud_list.blood` | where components lie, when one is up, where a dragged one settles; the list of them |
| `hud_view.blood`, `hud_draw.blood`, `tray.blood`, `keys_row.blood` | the HUD on screen and arranging it; a component's page; a row of action keys |
| `../kit/src/tab.blood`, `unfold.blood` | a tab's outline and how a component opens; an open one's keys and pointer |
| `inside.blood`, `pane.blood` | stepping into a thing and the view of it; drawing an app's reading and timeline |
| `src/settings.blood`, `../kit/src/range.blood` | the one table of settings: ids, words, ranges, groups; search. The ranges of a set's numbers |
| `../kit/src/sets.blood`, `look.blood`, `look_parts.blood`, `materials.blood` | a set file into its numbers; those into one struct of resolved numbers |
| `../kit/src/presets.blood` | your presets' files: a built-in and what differs, the same as the Rust's |
| `src/editor.blood` | the settings as you have them: `edit`, drags, undo, put back, compare, habits; the page keeps it |
| `src/cli.blood` | those from the command line, until there is a panel |
| `src/settings_file.blood` | what of them is kept over a restart: the file's text |
| `src/undo.blood` | the one history (`../space/src/history.blood`): reading the plane into it, putting it back |
| `src/act.blood`, `doing.blood` | the table of actions; the one function that does them |
| `src/starts.blood` | starting apps and their slabs |
| `src/coming.blood` | what is asked of an app that is not on the plane yet |
| `src/kept.blood`, `../launch/src/keep.blood` | shells that stay: the slabs brought back; the tmux each one runs in |
| `tools/shells.sh`, `end-shells.sh` | their window check, with what is started inside; ending a check's shells |
| `src/listing.blood`, `note.blood` | what is on the plane, as data; the words on an empty slab |
| `src/input.blood`, `live.blood` | keys and pointer; the window's loop, which also waits for the apps |
| `src/made.blood` | what each kind of object is made of; what needs both the space and the apps (a window's size, its card) |
| `src/keeping.blood` | when the plane's file is written, what of a line is the apps' or a setting's, and the settings' file |
| `src/pick.blood`, `hands.blood` | the one ray against every object; what the part it meets does, for the pointer |
| `src/console_app.blood` | the console as an app: select, move, float, close, its actions, what is kept of it |
| `tools/console.sh` | its window check |
| `src/group_hands.blood` | groups in the program: the name field, keys, menus, going to one, the tray's face |
| `src/plane.blood` | the apps and their slabs: places, pictures to the card, what the camera sees of them |
| `src/hands.blood` | this view's pointer and keys on the apps: focus, clicks, move, resize |
| `src/sizing.blood` | an edge dragged with `Alt` or `Shift` held: what size and place it asks |
| `src/tiling.blood` | a window dragged to an edge of a flat desktop: where it goes, the pane, the old size back |
| `src/dragging.blood` | a drag between two apps: where it points, its picture, the pointer's shape |
| `src/sight.blood` | which apps the camera can see, and so which are asked to draw |
| `src/sharp.blood` | the scale each app is asked to draw at, and when; where a picture lies texel for pixel |
| `tools/card.sh`, `apps.sh` | card pictures against test clients and a full card; real programs: a player, its pictures out of view |
| `src/things.blood`, `things_hands.blood` | solid things on the plane and their actions; the pointer on them |
| `src/stand.blood` | what a thing stands on, and what follows from its height |
| `tools/objects.sh` | the window check of what stands and floats |
| `src/thing_light.blood`, `../engine/src/gpu_things.blood` (packs them), `../engine/shaders/thing.wgsl` | things and lamps to the card; how a thing is drawn |
| `src/outline.blood`, `../engine/src/gpu_outline.blood`, `../engine/shaders/mark.wgsl` | the outline round what is selected or pointed at, and the pointer on it |
| `src/brought.blood`, `../engine/src/own.blood`, `../engine/src/brought_send.blood`, `../engine/src/gpu_models.blood`, `../engine/shaders/model.wgsl` | what a thing's app brings: the data, what the ray meets of it, packing it for the card, drawing it |
| `src/feed.blood`, `../thing/src/feed.blood` | apps' feeds: their processes, and the blocks they write |
| `src/sample.blood`, `tools/sample.sh` | a made-up app that brings all of it, and its window check |
| `../engine/src/sun.blood`, `card_send.blood`, `../engine/shaders/sun.wgsl`, `../engine/shaders/cast.wgsl` | the one shadow from the sun: each object's tile, and what is lit asking it; each object's solid and the sky it hides |
| `src/slab.blood`, `spawn.blood` | the slab's solid; starting and ending apps |
| `src/bar.blood`, `large.blood` | the title bar and what lies under a point of a slab; the app that fills the view |
| `src/badges.blood`, `../engine/src/gpu_badges.blood` | the apps' icons on the bars: their quads; drawn by the apps' pipelines from the front layer's sheet |
| `tools/window.sh`, `asker.py` | what the window checks share: parts side by side, pointer, waits; their plain app |
| `../kit/src/colour.blood`, `paint.blood`, `../engine/src/palette.blood`, `../kit/src/globals.blood`, `../engine/src/light.blood` | a look's colours and accents and their contrast rules (OKLCH), out of the colours files; the uniform block's layout, the look as light and materials, and packing them into it |
| `src/scene.blood`, `../engine/src/lists.blood` | the solid layer's tools: mesh, elements, hit areas; the lists the card draws, and their tiles |
| `src/part.blood` | what a part is: its kind, the values (`Model`), the pointer and focus (`Seat`), what pressing, sliding and nudging do |
| `src/parts.blood` | each kind of part built (`build_part`: solid and hit area) and painted (`paint_part`: ink; `paint_ring`) |
| `src/board.blood`, `desk.blood` | the two pages, as lists of parts |
| `src/field.blood` | the text field: caret, selection, editing, what is taken of a paste |
| `src/clip.blood` | copy and paste: between the apps and the desktop, and for the desk's own fields |
| `src/ink.blood` | the ink layer's tools: painted shapes and text |
| `src/main.blood` | options, the layers and what each needs sent again; offscreen pictures |
| `src/ref.blood` | `--scene`: the plane written out as drawn, and the films, for `tools/blender` |
| `src/front.blood`, `front_parts.blood` | the front layer: its state, events and building; the search's parts |
| `src/searching.blood`, `search.blood` | what the search finds and does; the order of its rows |
| `src/dock.blood`, `dock_row.blood`, `dock_draw.blood` | the dock: its rules on plain data; its state, events and page; how its keys look |
| `src/overview.blood`, `overview_view.blood`, `overview_draw.blood` | drawn back: its rules on plain data; the key, the view and the choice; the names |
| `src/spread.blood`, `spread_view.blood` | all windows of a flat desktop: where they go, on plain data; the view |
| `src/attention.blood`, `../host/src/activation.blood` | windows that ask for attention; the tokens that say the person asked |
| `src/map.blood`, `map_page.blood`, `map_draw.blood` | the map: places, scale, targets, the frame and when the view has moved on plain data; blocks, drags and the view; how they look |
| `src/hud.blood`, `tray.blood` | the HUD: its components as a list, where they lie and when they are up; a component's page |
| `src/ask.blood` | Delete's question before a close: who gets the key, what it says, how it is answered |
| `src/menu.blood`, `menu_rows.blood` | the right-click menu: opening, pointer, wheel, keys; its rows, as data |
| `src/menu_draw.blood`, `menu_fan.blood`, `menu_mesh.blood` | its sun, ring and list; the fan's geometry; the slices |
| `../engine/src/icon_load.blood`, `front_icons.blood`, `sign.blood` | PNG and SVG files to pictures by size, loaded by a thread; the store of them; icons drawn in ink |
| `src/pointing.blood` | the pointer's shape, and the one lying on the surface |
| `../outside/` | everything said to the compositor omaplane runs in: windows, screens, pointer and its pictures, keys, clipboard ([README](../outside/README.md)) |
| `../host/src/cursor.blood` | what an app asks its pointer to be (`set_cursor`, cursor-shape) |
| `tools/pointer.c`, `c/gen` | the checks' virtual pointer (a test tool, still C, with `wayland-scanner` output) |

## Against Blender

`tools/blender/compare.sh` (by hand, when the engine changes; not in `check.sh`; needs Blender and a card with
OptiX, a few minutes) builds the desk, has it write each scene (`--scene FILE` with `--shot PNG`: every solid as
triangles, things, pictures, lights, camera, and the picture with its passes), renders the same in Cycles at
960x540, one render at a time, and lists in `build/ref/`:

- `found.json`: per scene, where ours differs (which object is seen, sun shadow alone, lamps' shadows, brightness
  all together), what is one in another (px deep, also in every step of the films) and what rests wrong (a thing's
  gap is from its middle less half its size down to the highest surface under any of it);
- `montage.png`: the largest differences, ours beside Cycles.

`--only REGEX` runs some scenes, `--random N` (30) and `--seed N` the random ones; scenes are data in
`tools/blender/scenes.py`. The camera is the desk's own, perspective and all. Cycles has no velvet, no mirror layer
and no element occlusion within an object: a brightness difference alone is a thing to look at, not a fault.

## On another computer

`tools/publish.sh` puts the built desk in `~/.local/share/omaplane-latest`, once the checks have passed. A copy of
that folder on another x86-64 Omarchy computer runs with `start.sh`, which first fetches what is newer over ssh
(`update.sh` alone does only that, `start.sh --no-update` skips it).
On the main computer the same `start.sh` starts the published version, whichever branch it came from.

## Apps that stay

The apps run under a process of their own, not under the desk. A desk that crashes or is killed leaves them
running, and the next one (started by itself after a fault, "After a fault") shows the same windows, their pictures as they are now, where and as they were. The quit action and closing the last window ask, when app windows are
open, whether to keep them running (as a restart does, without starting again) or to close them; `--do quit` closes
them without asking, `quit keep` keeps them. `--host-here` has the desk run them itself, so that they end with it.

## Apps opened again

With "Reopen apps" on (`app.reopen`), the start after a restart of the computer, a power cut or **Close them**
opens the apps that were open, one after another, each window at its old place, size and group, maximised and
bordered as it was. Apps that a waiting host still has are there already and are not opened.

The list is `$XDG_STATE_HOME/omaplane/open-apps` (mode 600, written whole, half a second after a change and not at
rest): for each window, where it was, the desktop entry or command line that started it, and a kept terminal's
folder. No environment, nothing of what a window showed.

- An app closed with its close key or `app.close` leaves the list. One that ends by itself leaves it 20 s later,
  if the desk is still there: at a logout the apps end before the desk, and they stay listed.
- Not opened: apps of another computer; what was started from inside a terminal; one that ended within 5 s of
  being opened again; and nothing when the desk itself ended within 20 s of opening them (it says so).
- One start opens once, however many windows it had: an app with several windows brings them back itself (a
  browser, with its own "continue where you left off"), and they get the old places in order. A place no window
  takes within a minute is forgotten.
- What is inside is the app's own matter: tabs, documents, scroll positions. A terminal gets a new shell in the
  old folder (a kept shell, while it lives, is the old one: "Shells that stay").
- Films do not write the list or open from it; `OMAPLANE_REOPEN=0` stops any desk from doing either, `1` makes a
  film's desk do both.

## Shells that stay

Every terminal started here (foot, ghostty, Alacritty, kitty, and `Terminal=true` apps) runs its shell in a tmux
server of its own, with the program's settings, never yours. Closing its slab (close key, `Ctrl+W`) ends the
shell; closing the desk leaves it, and the next desk brings it back at its place and size. (A desk that is killed
leaves the terminal running too: "Apps that stay".) Without tmux,
or with "Shells outlive the desk" off (`--change app.shells=0`), a terminal is as before. A second desk takes only
shells whose desk is gone. A terminal started by something inside (a script, an app, Omarchy's launchers) is kept
too.

From another computer:

```sh
ssh HOST 'for s in /run/user/$(id -u)/omaplane/shells/*.sock; do
  echo "$s"; tmux -S "$s" ls -F "  #{pane_current_command}  #{pane_current_path}" 2>/dev/null; done'
ssh -t HOST tmux -S /run/user/1000/omaplane/shells/NAME.sock attach   # leave with Enter ~ .
```

Attached twice, the one used last gives the size.

Unlike a bare terminal (measured with foot; `NOTES.md`):

- The wheel scrolls the keeper's history (10,000 lines), so the terminal's scrollback search does not see it. A
  drag selects there and copies to the clipboard at once; `Shift` and drag is the terminal's own selection of what
  is on the screen. The pointer stays a text beam also over a program that takes the mouse.
- Desktop notifications (OSC 9 and 777), the kitty keyboard protocol and kitty pictures do not get through;
  sixel pictures do. Shell marks (OSC 133) are not the terminal's.
- `TERM` is `tmux-256color`. The shell is `$SHELL`, not one set in the terminal's own settings.
- A shell brought back still has the `WAYLAND_DISPLAY` of the desk it started under (usually the same name).

## Drag and drop

What an app lets you drag (text, a file, a browser's tab) goes to any other window on the plane, leaning or not,
whatever its zoom: it is under the pointer what the pointer would press. The drag's picture hangs under the
pointer, and the pointer says what letting go would do (copy, move, or nothing). `Ctrl` copies, `Shift` moves,
`Esc` calls it off; let go over the bare plane or over something that takes nothing, the app keeps its thing. The
wheel zooms about the pointer while you drag, and a parked window held over for a moment comes back. How the apps
are told: [../host/NOTES.md](../host/NOTES.md). A browser's tab pulled out of its
window opens as a new window when you let go, where new windows go. Not done: dragging to or from the desktop around
the desk.

## Copy and paste

What is copied in one app pastes in any other, and on the real desktop; what is copied on the desktop pastes in the
apps: text, pictures, files, any type, clipboard and primary selection (the middle button). Nothing is copied until
someone pastes. An app is offered it only while it has the keys; the desktop around is told and heard at any time,
also while our window has no keys (Hyprland and sway offer data-control; where a compositor does not, only while it
has them). Rules and what drag and drop needs: `../host/NOTES.md`.

- The desk's own fields (the search, a group's name) use it too: `Ctrl+C X V`, `Ctrl+Insert` and `Shift+Insert`
  (so Omarchy's `Super+C` and `Super+V`). A paste takes the first line, without control characters, as much as the
  field takes; in the search a `file://` address becomes its path. One that has not come in two seconds is given
  up, and a field left meanwhile gets nothing. What the desk copied is gone when it quits, unless a clipboard
  manager took it.

- `wl-copy`, `wl-paste` (also `--watch`), nvim's clipboard and clipboard managers work in a terminal on the plane,
  with no window. As on Hyprland, **every app on the plane can read and set both selections that way**, with or
  without the keys (data-control).
- When the app that copied closes, its copy is gone here; a clipboard manager on the desktop keeps what it took.
- Where the desktop has no primary selection, the middle button works between apps only.
- In a shell that stays (above), the middle button is tmux's and does nothing: `Shift` and the middle button is
  the terminal's own paste, if its settings have one.

## Started inside, opens inside

What you start from the desk, or from an app on it, opens on the desk. Every start gets the desk's screen, and
first in its `PATH` a folder of stand-ins (`$XDG_RUNTIME_DIR/omaplane/bin`, the desk's own program under other
names), for the two places a start leaves by (`../launch/src/inside.blood`):

- `ghostty`, `foot`, `footclient`, `alacritty`, `kitty`: the terminal runs as its own copy (ghostty would else hand
  the window to one already open), `footclient` as `foot`, the shell kept.
- `systemd-run --user`: a service gets the desk's variables; the manager's would put it on your screen.

So Omarchy's launchers, `xdg-terminal-exec`, `xdg-open` and `$BROWSER` need nothing of their own. `tools/shells.sh`
proves it, with copies running outside.

**Still opens outside** (or not at all). The empty slab says so when it can tell:

- A program of one copy a person, when that copy runs outside: it takes the start over, and has no switch against it
  that would keep your settings. GTK and GNOME apps (nemo, Papers, Disks, LocalSend), LibreOffice, Telegram, and
  Electron apps (VS Code, Obsidian, Discord, Antigravity, the agents' desktop apps). Close it outside, then start it
  here. The other way round too: started here first, it also takes a start made outside.
- What the session bus or a portal starts, which has the manager's environment: D-Bus activation (`gtk-launch` of a
  `DBusActivatable` entry, "show in file manager") and **portal file dialogs** (Chrome, GTK 4).
- A program named by its full path that a stand-in should have had (`/usr/bin/ghostty` in a script), terminals
  with a server (gnome-terminal, WezTerm), and `uwsm-app`.
- `hyprctl dispatch` inside does nothing: the desk is not Hyprland.

## Browsers

Chrome, Chromium and their kin started from the desk keep profiles of their own, in
`~/.local/share/omaplane/browsers` (`CHROME_CONFIG_HOME`; set it or `CHROME_USER_DATA_DIR` yourself to choose
another). With the usual profile, a browser that already runs outside takes the start over and opens its window
there, and Omarchy keeps one running without a window. So sign in once more inside. `tools/shells.sh` proves it.

## Recording the screen

The action `record` ("Record the screen" in the search, `Alt+Shift+R` also while an app has the keys, `--do record`)
starts a film of the view that has the keyboard; the same again, or a click on the red dot left of the clock's tab,
ends it, and the desk says where the file is (on the screen and on its output).

`record.here` ("Record from here" in the search) films from a camera of its own instead, which stays where the view
is while the view goes on: the plane without the HUD, search and dock, at the size of the setting "Film size,
recording from here" (`src/record_here.blood`). It goes on when its window changes size or goes.

- **In the film:** the view as shown, at the size omaplane draws it (on a scaled screen the logical size, not the
  panel's; an odd last row or column left out), at most 60 pictures a second, the pointer, and the sound of the default output (its monitor, never a microphone). Not the dot.
- **The file:** `omaplane-DATE_TIME.mp4` in the folder the XDG user folders name for videos, else `~/Videos`; never
  an existing one. h264 (`h264_nvenc` when the card takes it, else `libx264`) and aac. While it is written it is in
  fragments of 2 s, so what there is can be played if something ends badly; at the end it is made a plain mp4.
- **Time:** each picture carries the moment it was written, so a still desk is not drawn for the film and costs
  next to nothing (the last picture is said again four times a second). The rate is therefore not fixed; an editor
  that wants a fixed one needs `ffmpeg -vf fps=60` first.
- **How:** `src/record.blood` here, `../engine/src/gpu_take.blood` (the picture read back without waiting) and
  `../engine/src/record.blood` (the writer's thread). When ffmpeg is behind, pictures are left out and counted.
- **It ends by itself,** with a word, when the window changes size or goes, the desk closes, ffmpeg is missing or
  stops, or the disk is full. Without a sound system the film has no sound, which is said at its end.
- **A stuck ffmpeg** (a hung sound server or disk) is killed once it has taken nothing, or not ended, for 5 s; what
  was written can be played, without the last seconds. Closing the desk gives a film 4 s at most.
- **Limits:** a held drag of something other than a window or an app's own drag, gone onto another screen, is not
  followed there by the pointer. A sound server that ends during a film leaves the sound ending there, and until then the file may lag
  some seconds behind; nothing says so.

## Screenshots

`shot` ("Screenshot" in the search) takes a part of the screen, a window or all of it. The picture holds still and
dims under a bar of three kinds: at the foot, over the dock, in Glass and plain; at the top in Skylight
(`looks/shot/`). An **area** is drawn by a drag, moved by its middle and pulled by its edges and corners. A
**window** is the one under the pointer, which lights up; it is brought to the front and taken alone, its corners
round and nothing of the dock or the bars on it. The **screen** is all of the view that has the keyboard. Enter or
**Capture** takes it (a press on the screen or a window too), Tab and the arrows change the kind, Escape leaves.
`shot what=area|window|screen` asks for a kind at once.

The picture is a PNG named `Screenshot YYYY-MM-DD HH.MM.SS.png` in the folder `Screenshots` of the pictures folder
(`XDG_PICTURES_DIR`), never over a file that is there, and it is on the clipboard as `image/png`. A small one stays
at the foot for some seconds; a press opens it in the viewer.

None is taken while a question, a pairing or a password field is up, or while the screen is recorded. A `safe`
connection and a look may not ask for one. The picture is of the size omaplane draws at, which on a scaled screen is
not the panel's pixels. One screen at a time: an area does not reach onto the next. In a view that is leaned or
turned, a window is the box round it. omaplane takes no key for it: **Print** stays Omarchy's own screenshot, which
lies over omaplane as over any window and knows nothing of the windows inside it. To give Print to omaplane while
it has the keys would take a row for it in `hypr/omaplane.lua` and the desk answering that key with `shot`.

`tools/shot.sh` takes all three kinds in a hidden session, in Glass and Skylight, and compares the files with the
screen and the clipboard.

## Colour picker

`colour.pick` ("Colour picker" in the search; color, eyedropper and hex find it too) holds the view's picture still,
not darkened, and puts a **loupe** beside the pointer: the pixels round it enlarged with a grid, the one in the middle
framed, and below a swatch and the value. A press or `Enter` copies it and ends; `Escape` leaves. The arrows move one
pixel, with Shift ten; the wheel changes the enlargement. `Tab` changes how it is written: HEX, `rgb()`, `hsl()` or
the CSS `oklch()`; the last one used is kept with your settings (`colour.as`). The value is the pixel of the picture
as omaplane drew it, not of the enlargement; on a scaled screen that is not the panel's pixel.

A small note with the swatch says what was copied. The last ten colours are kept in `~/.local/state/omaplane/colours`,
offered under the action in the search ("#1E90FF, copy again"), and forgotten by "Clear the picked colours"
(`colour.forget`). The loupe's face is the look's (`looks/loupe/`): round in Glass, square with round corners in
Skylight. As a screenshot: not while a question or a password field is up or the screen is recorded, and no look and
no `safe` connection may ask for it. An app of one file may (Apps in one file, **A colour off the screen**).

There is no panel for mixing a colour yet. It would be a pane the desk draws in the look's face, for an app, the
settings or a text style to ask for: a field or wheel with sliders, a box for the hex, the last ten colours and the
loupe as one of its keys. Its parts that are there: the ways of writing and the last colours
(`src/colour_pick.blood`), and a pick that ends in a colour for whoever asked (`pick_done`).

The idea is that of the Mac's colour loupe and Digital Colour Meter and of PowerToys' Color Picker (Microsoft, MIT);
none of their code or pictures is here. `tools/colour-pick.sh` runs it all in a hidden session, in Glass and
Skylight, against a picture of known colours.

## A thing from a file

With `OMAPLANE_PROP=FILE` the desk has one more thing, `thing.start prop`: parts of triangles and words that the
file moves, turns and recolours along keys over the thing's age (the format is at the head of `src/prop.blood`).
Its colours are shown as written, with no light of the desk's on them; the desk throws their shadows. For films
and pictures, so that what only one film needs stays out of the desk. `tools/film2/play.sh OUT` makes one: the
icon's paper plane flying, and printed words that turn (`tools/film2/paper.py` writes the file and the film's script).
`tools/film3/film.sh OUT` makes the whole film: that clip as its opening and end, the desk's scenes recorded live in
hidden sessions, and the join with one music under them all.

## A film of the desk

`desk --movie SCRIPT --out FILE.mp4` runs the desk itself (its loop, real apps, real input) on a clock of its
own and writes a film of it: 1920x1080, h264, bt709, crf 14 (the blending and the writer are the engine's,
`../engine/src/film.blood`). Also `--rate 60`, `--samples 16`, `--from S --to S`,
`--still S FILE.png` (as often as wanted; no `--out` needed), `--scale 2` (3840x2160 with the layout of 1080p;
apps are not asked for sharper pictures for it) and `--slow N`. Run it under `tools/headless.sh`, with
`tools/build.sh --release`.

- **The same desk.** A film of a look or setting that says flat is a flat desktop. A film starts from the desk as shipped (kept settings are not read), and the person's mouse
  and keys are not heard. With `lens 0` and `shutter 0`, the view straight and unturned at zoom 1, a film picture
  is the live desk's, pixel for pixel; else edges are finer (each drawing at another point of the pixel). The
  lens and the shutter are nought unless the script sets them. HUD, search, captions and the pointer stay sharp.
  Captions and titles are drawn by the desk, on the front layer, in the look and in day or night as they are.
- **Time.** Each picture moves the desk by 1/rate s. Real programs run on real time: with any window or feed, a
  film second takes `--slow` real seconds (12; a still-only run takes 1), and they are started with
  `OMAPLANE_SLOW=N`, so that a player can run at 1/N speed. Pictures late for that are counted at the end.
- **Cost** (RTX 3090): about 0.16 s a picture of 16 drawings at 1080p; 1 drawing when nothing is soft or moving.

`desk --movie SCRIPT --live` plays the same script in the desk's ordinary window, on the machine's own time: one
drawing a picture, nothing slowed down, for a screen recorder to film. `--out`, `--still` and what goes with them
(samples, scale, slow, the lens and the shutter) are not for it. The person's settings and plane are left alone too.

A script has a line `TIME WORDS` (`#`: comment). TIME is seconds, or after `tempo BPM` it is `BAR.BEAT`, both
from 1 (the start is `1.1`; `3.2.5`: half a beat past bar 3's second). `for` is always seconds. A wrong line is
said with its number before anything is drawn. The film ends where the last line's time and `for` end, or at `--to`.

| words | |
|---|---|
| any action of `--do` | `look 4`, `app.start foot`, `search`, `night`, `undo` ... |
| `camera X Y ZOOM TILT TURN [HIGH]` | X Y: the point of the plane at the middle (home is `960 540 1 0 0`). A smooth curve through the keys, not stopping at them; it holds the last one |
| `camera here`, `camera free` | a key where the desk's view then is (on the way to it the key before holds); from `free` on the desk's own flights go on. The first key after `free` takes the camera at once: make it `here` |
| `cut camera ...` | no way from the key before |
| `focus X Y [HEIGHT]`, `focus NAME` `[for S]` | what stays sharp; until then the middle of the view |
| `lens SIZE [for S]` | the lens's radius, px: 40 gentle, 100 strong, 0 all sharp |
| `shutter SHARE` | how much of a picture's time the shutter is open, 0 to 1; 0.5 is a film's |
| `pointer X Y`, `pointer NAME` `[for S]` | to a place of the window (1920x1080) or a thing's or part's middle; shown from its first line |
| `pointer NAME X Y` `[for S]` | to the pixel X Y of that window's own picture, and stays on it while the view or the window goes |
| `scroll PX` `[for S]` | scrolls the app under the pointer by so many px, down positive, eased over S, as a finger on a touchpad does |
| `press`, `release`, `click`, `wheel N` | the left button and the wheel, where the pointer is |
| `key NAME [for S]` | `Enter`, `Escape`, `a`, `Alt+grave`, `Ctrl+Shift+z`; held for S |
| `type "TEXT" for S` | to whoever has the keyboard: click an app (or `app.go`) first, else the desk takes the letters |
| `caption "TEXT" [for S]` | one line on a plate, low in the middle, 34 px, 3.5 s unless said; a later one takes its place |
| `title "TEXT" [for S]` | the same without a plate, 120 px, in the middle |
| `wait NAME...` | the film stands, its time too, until apps of these names are on the plane (30 s at most, then it ends); with `--live` the script's time stands and the desk goes on |
| `hide`, `hide header\|map\|dock` | the desk's header line (there only with `app.keys_line` on), the map and the dock (and the HUD's other parts), or one of the three |
| `show`, `show header\|map\|dock` | what was hidden, again |

A NAME is what an action calls a thing (`slab.1`, a title, an app id), or a part's name.
