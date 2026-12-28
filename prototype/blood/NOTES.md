# Notes: steps 1 to 3 (2026-12-28, Blood 0.0.25, wgpu-native 29.0.1.1, sway 1.12, RTX 3090)

## Where it stands

- Tools, the same picture, alive: done. Text, the speed test and the verdict are open.
- Against the Rust `--view desk --set 1 --no-tuner`, day and night, 1920x1080, text masked (2.7 % of the
  pixels): largest difference 1 of 255 in any channel, mean about 0.000002, no pixel more than 2 apart. Without
  the mask the differing pixels are glyphs only. 17514 vertices and 19 elements on both sides.
- The window's first frame equals the offscreen picture exactly (largest difference 0).
- `tools/alive.sh`: a drag turns the second dial and its meter follows; a key under the pointer rises; N gives
  night; 5 s at rest: no frame, no CPU tick.

## Carried over, rewritten, left out

- Untouched: the four WGSL files and `moulded.toml`, read from `../values` at run time.
- Rewritten in Blood (about 1580 lines): set file, colours, uniforms, camera, profiles and mesh, the desk,
  ink, tiles, hit test, input. In C (about 640): wgpu calls, Wayland window.
- Left out: text (atlas, curves, shaping), movement between states (they change at once), lean and zoom,
  settings and board views, tuner, other accents (needs OKLCH), other looks (not tried; the file name is fixed in
  `main.blood`), keyboard control of the dials.
- Design, not translation (these would help the Rust too): two layers, so a drag rebuilds and sends only
  about 75 quads, while the Rust rebuilds the whole page each frame; tiles filled by count-then-fill, no list
  per tile; kept buffers.

## The way to the graphics card

wgpu-native behind `c/gpu.h` (nine functions): it takes the WGSL as it is, with the same compiler (naga) as the
Rust, so it was the short road to a correct picture. It is linked statically into the program.

Vulkan directly would take: WGSL to SPIR-V at build time (no tool for that is installed: `naga-cli` through
cargo, or Tint); in place of `gpu_wgpu.c` about 700 to 900 lines (an estimate) for device, swapchain with
`VK_KHR_wayland_surface`, a 4x pass with resolve and depth, two pipelines with alpha-to-coverage, one set of
12 bindings, mapped buffers with a fence, readback; and a flipped viewport, which wgpu does for us now. Nothing
above `gpu.h` changes. Blood's own `ui` also uses wgpu-native with C glue.

## Blood: how it went

Good: C is called directly (`extern service`, `[T]` arrives as pointer and count), `@repr(C)` structs go
straight to the card, errors name the fix, and the first picture that compiled was already right.

Gaps and surprises met (none needed more than a small way round; nothing reported upstream):

- A closure that captures cannot be kept in a local, so small local helpers become free functions:
  `let k: u64 = 2` then `let twice = { (x: u64) -> u64 => x * k }` gives "unsupported closure".
- `assert` takes no message (`assert 1 == 2, "which key"` is a syntax error), and `dbg` is stripped in release
  builds, so `Look.v` cannot say which number a set file lacks. It traps.
- A package may not contain a symbolic link ("a load reads only a package's own regular files"), so the
  wgpu-native library is copied into `vendor/`.
- Literal suffixes are written `4u64`; `4_u64` is a syntax error.
- I saw no `include_str` in the guide: the shaders are read at run time. Shipping needs them beside the
  program or turned into source at build time.

## Seen in passing (another job was running: not measurements)

- `tools/build.sh` after a one-line change: about 1 s. A fresh store with `BLOOD_OBJ_CACHE=0`: about 2 s.
  `blood check`: about 2 s.
- `build/desk` is 7.8 MB with wgpu-native inside and no text stack; it loads libwayland-client, libxkbcommon
  and the Vulkan driver. The Rust binary is 10.9 MB and has its text stack, so the two do not compare yet.
- Disk: 320 MB in `~/.local/share/omaplane-blood`; `~/.cache/blood` (2.0 GB) was there before, about 100 MB
  of it may be ours.

## Ideas for speed (none measured)

1. Split GPU from CPU time first (timestamp queries, not in `gpu.h` yet). Likely the card is nearly all of it:
   every covered pixel runs the shadow loop over the elements near it, and the CPU side of a drag is 75 quads.
2. Keep the still picture and redraw a scissor round what changed (needs the 4x target and depth stored).
3. A hover or press rebuilds and sends all 17514 vertices. Keep each part's vertex range and redo that one;
   a pressed dial stands as high as a resting one, so that rebuild can be skipped outright.
4. `Look` looks numbers up by a string key, copying the key: resolve into struct fields once at load.
5. `ink` builds the text runs' strings and `profile` two lists on every rebuild: keep them.
6. `blood build --opt 3`, `--lto thin`, `--pgo`, `BLOOD_CPU=native`; `blood profile` for where time goes.
7. Vulkan directly: less to ship and less between us and the driver; gain in frame time unknown.

## For the text work

`Scene.texts` holds every run of the view (place, size, weight, colour, sheet). `ink.wgsl` already draws
glyph quads (kinds 0 to 4); `gpu.h` needs calls for the two atlas textures (now 4x4 and empty) and the curve and
band buffers (now 16 bytes; the Rust has 16 MiB each). The palette has the muted and shaded entries.
`--mask` in `main.blood` estimates text widths only to mask them; it is not layout.

## Not verified

- A person has not seen or used the window; only a hidden sway has. Nothing ran on Hyprland.
- Resize to another size, scale other than 1, a lost or outdated surface.
- Toggling a Mute or Play key by click (written, not driven); leaving the window; Q.
- Meters do not move while "playing": there is no clock yet.
