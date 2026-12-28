# The mixing desk in Blood

A first try at [Blood](https://github.com/anomalyco/blood) 0.0.25 (see `BRIEF.md`; findings in `NOTES.md`).
It draws the mixing desk of `../values` in its four looks, with that folder's WGSL and set files read at run
time.

## Repeat

Needs on the machine already: Clang 16+, the Wayland client, xkbcommon, HarfBuzz, FreeType and fontconfig
libraries, Adwaita Sans, a Vulkan driver,
`curl`, `unzip`; for the checks also `sway`, `grim`, `wtype`, ImageMagick, and for `blood test` also
`wayland-scanner` and the `xdg-shell.xml` of wayland-protocols. No sudo.

```sh
cd prototype/blood
tools/setup.sh     # Blood and wgpu-native from their releases into ~/.local/share/omaplane-blood (~320 MB)
tools/build.sh     # build/desk
```

`setup.sh` checks Blood against the release's `SHA256SUMS.txt` and wgpu-native against the asset digest GitHub
lists, runs no install script, and copies the library into `vendor/` (ignored by git; Blood reads only a
package's own regular files, so links are refused). `blood` keeps its caches in `~/.cache/blood`. The one Blood
package used (`image`, for PNG) is pinned in `package.lock` and fetched at the first build.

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
tools/headless.sh build/desk                                       # the window, in a hidden sway only
~/.local/share/omaplane-blood/blood/blood test                     # the Wayland declarations against C
tools/check.sh                                                     # everything, about 35 s (needs ../values built)
RUST=/path/to/values-proto tools/compare.sh                        # against the Rust pictures
tools/alive.sh                                                     # the window, by injected keys and pointer
tools/speed.sh                                                     # Rust against Blood, about six minutes
```

Options, for the window and offscreen: `--set 1-4` (the look), `--night`, `--accent NAME|#rrggbb`, `--no-glass`,
`--velvet`, `--reduced`, `--keys KEYS` (presses them first), `--no-text`, `--say TEXT`, `--stats`; as `../values`:
`--tilt DEG`, `--look X,Y,ZOOM`, `--hover ID`, `--press ID`, `--focus ID`; and `--where ID`.

In the window: drag a dial or turn the wheel on it; `Tab`, `Shift+Tab`, arrows (`Shift`: 5 steps), `Enter`;
`Space` lean, `I` `K` tilt, `O` `L` or `Ctrl` and the wheel zoom, drag bare canvas or `Ctrl` and arrows to pan,
`Ctrl+0` home, `Esc` straight down; `1` to `4` look, `N` night, `A` accent, `M` reduced motion, `G` glass, `V`
velvet, `F` full screen, `Q` close. Each picture handed to the screen prints `frame N` (with `--stats` also what
changed).

## Layout

| File | What |
|---|---|
| `src/look.blood` | a set file into one struct of resolved numbers |
| `src/anim.blood` | movement between states |
| `src/input.blood`, `live.blood` | keys and pointer; the window's loop |
| `src/colour.blood`, `palette.blood` | theme colours and accents (OKLCH); the uniform block |
| `src/geom.blood`, `mesh.blood` | camera and sheets; rounded profiles swept into vertices |
| `src/scene.blood` | the solid layer: mesh, elements, tiles, hit areas, and where ink goes |
| `src/ink.blood` | the ink layer: painted shapes and text |
| `src/font.blood`, `atlas.blood`, `curves.blood` | faces and shaping; small level text as bitmaps; leaning text as outlines |
| `src/clib.blood` | HarfBuzz, FreeType and fontconfig, called directly |
| `src/main.blood` | options, the layers and what each needs sent again; offscreen pictures |
| `src/speed.blood`, `../values/src/bench.rs` | the speed test's frame loop, the same in both (`tools/speed.py` runs them) |
| `src/gpu.blood` → `c/gpu.h` | the only way to the graphics card (`c/gpu_wgpu.c`) |
| `src/window.blood` | xdg toplevel, pointer, keys, straight on libwayland-client and libxkbcommon |
| `src/window_tests.blood` | its C structs and protocol lists against the headers and `wayland-scanner` |
| `tools/pointer.c`, `c/gen` | the checks' virtual pointer (a test tool, still C, with `wayland-scanner` output) |
