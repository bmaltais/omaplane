# The mixing desk in Blood

A first try at [Blood](https://github.com/anomalyco/blood) 0.0.25 (see `BRIEF.md`; findings in `NOTES.md`).
It draws the mixing desk of `../values` in its four looks, with that folder's WGSL (built in) and set files (read
at run time).

## Repeat

Needs on the machine already: Clang 16+, the Wayland client, xkbcommon, HarfBuzz, FreeType and fontconfig
libraries, Adwaita Sans, a Vulkan 1.3 driver and loader, `cargo`, `curl`, `bsdtar`; for the checks also `sway`,
`grim`, `wtype`, ImageMagick, and for `blood test` also `wayland-scanner`, the `xdg-shell.xml` of wayland-protocols
and the Vulkan headers. No sudo.

```sh
cd prototype/blood
tools/setup.sh     # Blood, naga and the validation layer into ~/.local/share/omaplane-blood
tools/build.sh     # build/desk; makes the shaders first (src/spv.blood, not in git)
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

Run from `prototype/blood` (or say `--values DIR`).

```sh
build/desk --shot desk.png [OPTIONS]                              # offscreen
tools/validate.sh build/desk --shot desk.png                       # with the Vulkan validation layer
tools/headless.sh build/desk                                       # the window, in a hidden sway only
~/.local/share/omaplane-blood/blood/blood test                     # the Wayland and Vulkan declarations against C
tools/check.sh                                                     # everything, 40 to 80 s (needs ../values built)
RUST=/path/to/values-proto tools/compare.sh                        # against the Rust pictures
tools/alive.sh                                                     # the window, by injected keys and pointer
tools/slab.sh                                                      # apps on slabs, the same way (needs foot)
tools/speed.sh                                                     # Rust against Blood, about six minutes
```

Options, for the window and offscreen: `--set 1-4` (the look), `--night`, `--accent NAME|#rrggbb`, `--no-glass`,
`--velvet`, `--reduced`, `--keys KEYS` (presses them first), `--no-text`, `--say TEXT`, `--stats`; as `../values`:
`--tilt DEG`, `--look X,Y,ZOOM`, `--turn DEG`, `--hover ID`, `--press ID`, `--focus ID`; and `--where ID`.

The settings have no panel yet; these try them (`src/cli.blood` lists them all), taken in the order written:

```sh
build/desk --find "softer shadow"                        # ids, best first
build/desk --change key.rest=10 --state --save "Mine"    # in VALUES/presets, the Rust's folder (--presets DIR)
build/desk --preset Mine --shot desk.png
RUST=/path/to/values-proto tools/settings.sh             # all of it against the Rust, about 15 s
```

In the window: drag a dial or turn the wheel on it; `Tab`, `Shift+Tab`, arrows (`Shift`: 5 steps), `Enter`;
`Space` lean, `I` `K` tilt, `E` `R` turn 15° (`Shift`: 5°), right drag or `Ctrl` and left drag turns (across) and
leans (up and down), `O` `L` or `Ctrl` and the wheel zoom, drag bare canvas or `Ctrl` and arrows to pan,
`Ctrl+0` home, `Esc` straight down; `1` to `4` look, `N` night, `A` accent, `M` reduced motion, `G` glass, `V`
velvet, `F` full screen, `Q` close. With `--stats` each picture handed to the screen prints `frame N` and what
changed.

## Apps on slabs

```sh
./start.sh --app foot                  # any ordinary Wayland app; --app may be given several times
```

The first app's slab stands to the right of the desk (the view moves so that both are in it; `Ctrl+0` comes back
there). Click a slab to give its app the keys: then every key is the app's, `Q`, `Esc`, `Tab` and `Ctrl+C`
included. A click on the ground or the desk, or `Ctrl+Esc`, takes them back; `Tab` reaches a slab from the desk
and `Enter` goes into it. Drag a slab's rim to move it, a corner to resize the app (no keys for these two yet).
The wheel scrolls the app; `Ctrl` and the wheel, or `Ctrl` and a drag, move the view even over an app. `--times`
prints what each app frame cost. Closing the window ends the apps.

The desk's shadow falls on an app's picture as it does on the slab under it. "Shadows on apps" says how much:
0 % a lit screen, which shows none, 100 % a printed sheet; 50 % to start with
(`build/desk --change app.shadows=20 --app foot`; it is yours, not a look's, and no preset holds it). Nothing
outside a shadow changes. In full shadow at 50 % the worst case of text at 4.5 to 1 falls to about 3.6.

## Layout

| File | What |
|---|---|
| `src/settings.blood` | the one table of settings: ids, words, ranges, groups; search |
| `src/sets.blood`, `look.blood` | a set file into its numbers; those into one struct of resolved numbers |
| `src/presets.blood` | your presets' files: a built-in and what differs, the same as the Rust's |
| `src/editor.blood` | the settings as you have them: `edit`, drags, undo, put back, compare, habits |
| `src/cli.blood` | those from the command line, until there is a panel |
| `tools/settings.sh`, `settings-oracle.rs` | the settings held against the Rust's own source |
| `src/anim.blood` | movement between states |
| `src/input.blood`, `live.blood` | keys and pointer; the window's loop, which also waits for the apps |
| `src/plane.blood` | the apps and their slabs: places, pictures to the card, what the camera sees of them |
| `src/hands.blood` | this view's pointer and keys on the apps: focus, clicks, move, resize |
| `src/slab.blood`, `spawn.blood` | the slab's solid and rings; starting and ending apps |
| `src/gpu_apps.blood`, `shaders/app.wgsl` | app pictures on the card: texel for pixel at rest, mip levels else; the shadow on them |
| `tools/flat.py`, `shade.py` | the check's plain app, and its shadow held against the slab's own |
| `src/colour.blood`, `palette.blood` | theme colours and accents (OKLCH); the uniform block |
| `src/geom.blood`, `mesh.blood` | camera and sheets; rounded profiles swept into vertices |
| `src/scene.blood` | the solid layer: mesh, elements, tiles, hit areas, and where ink goes |
| `src/ink.blood` | the ink layer: painted shapes and text |
| `src/font.blood`, `atlas.blood`, `curves.blood` | faces and shaping; small level text as bitmaps; leaning text as outlines |
| `src/clib.blood` | HarfBuzz, FreeType and fontconfig, called directly |
| `src/main.blood` | options, the layers and what each needs sent again; offscreen pictures |
| `src/speed.blood`, `../values/src/bench.rs` | the speed test's frame loop, the same in both (`tools/speed.py` runs them) |
| `src/gpu.blood`, `vk.blood` | the only way to the graphics card: the `Gpu` calls, straight on Vulkan |
| `src/gpu_tests.blood` | the Vulkan structures against the headers |
| `tools/shaders.sh` | `../values`' WGSL to SPIR-V inside the program |
| `src/window.blood` | xdg toplevel, pointer, keys, straight on libwayland-client and libxkbcommon |
| `src/window_tests.blood` | its C structs and protocol lists against the headers and `wayland-scanner` |
| `tools/pointer.c`, `c/gen` | the checks' virtual pointer (a test tool, still C, with `wayland-scanner` output) |
