# Notes: the port and the speed test (2026-12-28, Blood 0.0.25, wgpu-native 29.0.1.1, sway 1.12, RTX 3090)

## Where it stands

- Tools, the same picture, alive, the speed test, a first verdict: done. Text is open.
- Against the Rust `--view desk --set 1 --no-tuner`, day and night, 1920x1080, text masked (2.7 % of the
  pixels): largest difference 1 of 255 in any channel, mean about 0.000002, no pixel more than 2 apart. Without
  the mask the differing pixels are glyphs only. 17514 vertices and 19 elements on both sides.
- The window's first frame equals the offscreen picture exactly (largest difference 0).
- `tools/alive.sh`: a drag turns the second dial and its meter follows; a key under the pointer rises; N gives
  night; 5 s at rest: no frame, no CPU tick.

## Carried over, rewritten, left out

- Untouched: the four WGSL files and `moulded.toml`, read from `../values` at run time.
- Rewritten in Blood (about 1540 lines): set file, colours, uniforms, camera, profiles and mesh, the desk,
  ink, tiles, hit test, input. In C (about 690): wgpu calls, Wayland window (the window is Blood now, below).
- Left out: text (atlas, curves, shaping), movement between states (they change at once), lean and zoom,
  settings and board views, tuner, other accents (needs OKLCH), other looks (not tried; the file name is fixed in
  `main.blood`), keyboard control of the dials.
- Design, not translation (these would help the Rust too): two layers, so a drag rebuilds and sends only
  about 75 quads, while the Rust rebuilds the whole page each frame; tiles filled by count-then-fill, no list
  per tile; kept buffers.

## Speed: Rust against Blood

`tools/speed.sh` (about six minutes) measures; this is its run of 2026-12-28 12:47. **Provisional:** 3 of 34 runs
disturbed, 0.4 to 3.0 of 12 threads busy with other work, the card shared. The desk, Moulded by day, 1920x1080, 4x
MSAA, no lettering in either, same shaders. "Like for like" is the first port (commit f6e8365), a translation.

Per frame in microseconds, middle value (slowest 1 %). Processor = input + building + handing to the card; it is
also the time from an input event to the frame handed over. Layout and preparing the draw are one figure
("building"): both programs interleave them. Differences under 3 % count as equal.

| Case | | Rust now | Blood like for like | Blood now |
|---|---|---|---|---|
| 1 desk, all rebuilt | processor | 506 (736) | 511 (744) | 254 (437) |
| | of it building / handing | 356 / 148 | 370 / 139 | 114 / 138 |
| | card | 301 | 303 | 278 |
| 10 desks, all rebuilt | processor | 3808 (7812) | 4822 (6388) | 2265 (3976) |
| | card | 1665 | 1664 | 1559 |
| 100 desks, all rebuilt | processor | 70314 (82681) | 46603 (54034) | 21584 (24253) |
| | of it building / handing | 59940 / 9444 | 37712 / 8816 | 12883 / 8509 |
| | card | 4274 | 4263 | 3992 |
| 1 dial turning, 1 desk | processor | 506 (736) | 49 (124) | 49 (143) |
| | card | 301 | 284 | 103 (111) |
| 1 dial turning, 10 desks | processor | 3808 | 74 (211) | 68 (195) |
| | card | 1665 | 1649 | 214 (220) |
| 1 dial turning, 100 desks | processor | 70314 | 272 (658) | 233 (521) |
| | card | 4274 | 3945 | 359 (367) |
| At rest, 3 s | | no frame, 0 ticks | no frame, 0 ticks | no frame, 0 to 1 ticks |
| Start to first frame, ms (middle of 5) | | 231 (266 with text) | 214 | 211 |
| Memory, MiB: resident / private | | 285 / 116 | 140 / 47 | 140 / 44 |
| Card memory, MiB | | 485 | 495 | 495 |

The dial rows are **not the same work**: Rust rebuilds the whole page for one dial (its figure there is its "all
rebuilt" one), Blood only the layer with the dial's marks. The "all rebuilt" rows are the same work.

Pictures of one still state, Rust against Blood: largest difference 1 of 255 up to 10 desks; at 100 desks 12, in 2
pixels. Vertex, quad and element counts are equal in every case.

Card times are equal at like for like (a gap follows the card's clock, which drops while it waits for a slow
processor), so wgpu 30 against wgpu-native 29 makes no difference that shows.

Rust, seen on the way: glibc gives the heap back to the system after each frame and faults it in again. Two
environment variables stop that (`MALLOC_TRIM_THRESHOLD_`, `MALLOC_MMAP_THRESHOLD_`): at 100 desks 70 ms became
56 ms in this run, 76 became 58 in an earlier one. At 10 desks it swings both ways between runs. Blood has no such faults.

## What gained, and from what

| Gain (Blood, this port) | From | Would it help Rust? |
|---|---|---|
| Dial turning, processor 506 to 49 µs: two layers, only the marks rebuilt | design | yes, as much |
| Dial turning, card 284 to 103 µs (100 desks 3945 to 359): the solid layer kept as a finished picture, copied, ink drawn over it; one more 4x colour target | design | yes, once it has layers |
| All rebuilt, processor 511 to 254 µs (100 desks 46.6 to 21.6 ms): outline directions tabled once per step count and read as a view, not `sin` and `cos` at every vertex | design (works round Blood's slow `std` `sin`/`cos`, done in Blood) | yes, less: building 356 to 245 µs (100 desks 43.7 to 34.5 ms, heap kept) in a trial not kept |
| Memory halved, program 3 MB smaller | library: no winit, no text stack, no fontconfig (not told apart) | not a language matter |
| Clean build 50 s to 2 s | library: wgpu-native comes built; Rust compiles wgpu and the rest | no |
| Build after a one-line change 5 s to 1.3 s | not told apart (compiler, and much less code behind it) | no |

**No speed gain is shown to be the language's.** The translation is equal at one desk, 27 % slower at 10 and 1.5
times quicker at 100; neither gap was traced to the language. Rust's profile at one desk shows work the Blood desk
does not do (colours derived every frame, look numbers cloned as strings, hit boxes for settings) and the heap.

## Where the time goes

- Before the changes (`perf`, 10 desks, all rebuilt): Blood's software `sin`/`cos` 35 to 44 % of building, the
  sweep 36 %; `memcpy` of the upload 18 %; tiles 1.5 %; look numbers by name 0.6 % (not worth resolving once).
- Now, all rebuilt: handing over is 55 % of one desk's frame and 40 % of 100 desks' (a copy of about 100 MB).
- A dial frame's 49 µs of processor: buffer writes 5, encoder and pass 3, finish 22, submit 14.
- The card: 0.1 to 0.3 ms for a desk. Every covered pixel runs the shadow loop over the elements near it.
- Start: instance 45 to 68 ms and device 70 to 90 ms of about 210; shaders and pipelines 8 ms.

Tried, not kept: `--lto thin`, `BLOOD_CPU=native`, `--pgo` (1.5 to 3 %, counts as equal); indices pushed as triples
(no gain). The default build is already release with `--opt 3`.

Untried ideas:

- Redraw only a scissor round what changed (the kept picture is there now).
- On hover or press rebuild only that part's vertex range (today all 17514, about 250 µs); a press moves no dial.
- Keep the text runs' strings and the profile lists instead of making them each rebuild.
- Write into mapped buffers and skip a copy (matters only for very large scenes).
- Vulkan directly: at most part of 40 µs of a dial frame, maybe some of the start; about 3.7 MB less to ship.
- A cheaper shadow loop in the shader (card time; helps Rust equally).

## Size, lines, build time

Shipped, MB:

| | Rust | Blood |
|---|---|---|
| Program (stripped) | 10.96, shaders inside | 7.81 |
| Beside it | nothing needed for the shaders | shaders and set file, 0.04 |
| Of it wgpu and naga (named symbols) | 3.2 | 3.7 |
| Of it text stack (named symbols) | 2.1 | none |
| Of it window handling (named symbols) | 1.4 (winit and co) | 196 lines of C |
| System libraries | fontconfig, freetype, expat, zlib, bz2, png, brotli, m, gcc_s; Wayland, xkbcommon, Vulkan loaded at run time | wayland-client, xkbcommon, ffi, m, gcc_s; Vulkan loaded at run time |

The sizes do not compare yet: Blood has no text.

Lines of code for the same functions (no shaders, blanks, comments or tests; Rust counted item by item):

| | Rust | Blood and its C |
|---|---|---|
| Meshes | 184 | 211 |
| Rectangles, surfaces, view | 116 | 76 |
| The desk and its page | 471 | 683 |
| Reading the look file | 130 | 86 |
| Drawing on the card | 348 | 530 |
| Together | 1249 | 1586 (+27 %; by characters +22 %) |

Left out of both: window, input and state (Blood: 265 lines and 188 of C; the Rust ones also serve settings, board
and tuner, and winit does the Wayland work), colours (Blood has a fixed table), the speed test.

Build time, seconds (other work on the machine; both without downloading):

| | Rust | Blood |
|---|---|---|
| Clean, release | 50 to 52 (every crate from source, no shared cache) | 2.1 to 2.5 (own code and `std`; wgpu-native is a ready 52 MB archive) |
| After a one-line change | 4.7 to 5.6 | 1.3 to 1.4 |
| Check after a one-line change | 1.5 | under 1 |

## Verdict

**Go on** as far as text. Nothing found stops the port: the same picture, a quick start, half the memory, very
short builds. Do not expect speed or shorter code from the language: the speed came from design that the Rust can
take over, and the code is a quarter longer.

Decide again before moving the project over. The plane hosts ordinary Linux apps, so the program must be a Wayland
compositor. Rust has Smithay; no counterpart was seen for Blood, so it would be wlroots or `libwayland-server`
through C, and the apps' buffers have to reach the card, which wgpu-native's C interface may not allow (read, not
tried). Try that before anything large depends on Blood.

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
- `std`'s `sin` and `cos` are Blood's own software versions and slow in a hot loop.
- There is no `blood fmt`.

## For the text work

`Scene.texts` holds every run of the view (place, size, weight, colour, sheet). `ink.wgsl` already draws
glyph quads (kinds 0 to 4); `gpu.h` needs calls for the two atlas textures (now 4x4 and empty) and the curve and
band buffers (now 16 bytes; the Rust has 16 MiB each). The palette has the muted and shaded entries.
`--mask` in `main.blood` estimates text widths only to mask them; it is not layout.

## Not verified

- The figures: provisional (see above). Run `tools/speed.sh` again on a quiet machine.
- Input to the screen: only to the frame handed over. A hover or press rebuild was not timed.
- The trial of the direction table in Rust was measured apart; its patch is not kept.
- A person has not seen or used the window; only a hidden sway has. Nothing ran on Hyprland.
- Scale other than 1, a lost or outdated surface.
- Toggling a Mute or Play key by click (written, not driven); leaving the window.
- Meters do not move while "playing": there is no clock yet.

## The window in Blood (2026-12-28)

`src/window.blood` replaces `c/window_wayland.c`, `c/window.h` and the `xdg-shell` files of `c/gen`. The C
libraries (libwayland-client, libxkbcommon, libc) are called directly. Nothing above the boundary changed; only
`main` provides `desk.ffi.Window` and `std.Unsafe`.

**Lines** (no blanks or comments): 188 of C by hand (and 2 576 generated, 184 of them compiled) became 298 of
Blood, and 75 of tests.

**Protocol tables: written as data in Blood**, not generated. Three objects, 27 messages at version 1, no
generator step and no C. libwayland's own tables are used by address. A test compares the lists with
`wayland-scanner`'s. More of xdg-shell (popups, positioner for menus) means adding lines to the lists; a large
protocol, or the compositor side, would want a generator that writes Blood.

**How it is built**

- One "dispatcher" (`wl_proxy_add_dispatcher`) takes every event of every object, instead of a listener table
  of function pointers per object. One `@c_fn`, and no empty functions for events we ignore.
- The window's state is a `std.hot` box; C carries its handle. The callback takes the value out, works on it,
  puts it back (a closure inside `with_box_mut` may not call services).
- `std.Unsafe` can only be provided at `main`, in a test or in a needs-free export. So the boundary is a
  `service` with one `layer`, and no other file names `std.Unsafe` in a `needs` (`main` provides it).

**Checked** (hidden sway, against the C window): the five pictures of `alive.sh` (start, turned, pointed, night,
1280x720) are pixel for pixel the same; start to first frame 205 ms both (middle of 9); memory 139.5 MiB
resident and 44.5 private both; program 18 kB larger; Q, close by the compositor, many sizes, no
compositor and a compositor that goes away end as before; the same run under `blood build --asan` is silent.

**Awkward**

- No `offset_of`. The test fills memory with byte i = i, reads the struct, and takes each field's low byte as
  its offset; clang then checks `_Static_assert`s against the real header.
- A Blood value has no address to give C. Anything C keeps or follows by pointer goes into `calloc`ed memory
  with `MutPtr.write`.
- `[0u64]` does not pass as `mut [u64]` (a fixed array does not turn into a slice there); a `Vec` does.
- A data symbol's address (`&wl_seat_interface`) is written as a function: `@c_symbol(..) fn seat() ->
  std.ffi.CFn<u64>`. It works (same address as `dlsym`), but the type says function.

## The graphics card: Vulkan straight from Blood (2026-12-28)

`src/gpu.blood` (what it does) and `src/vk.blood` (functions and structures) replace `c/gpu_wgpu.c`, `c/gpu.h`
and wgpu-native. No C of ours is left in the program (`tools/pointer.c` and `c/gen` are the checks' pointer).

**Needs of the driver:** Vulkan 1.3 with `dynamicRendering`, `synchronization2` and `robustBufferAccess`, 8
storage buffers a shader stage, and for a window `VK_KHR_wayland_surface` and `VK_KHR_swapchain`. No other
extension, so Intel (ANV), AMD (RADV) and NVIDIA drivers of the last years should do; only an RTX 3090 with
620.85.02 has run it.

**How:** one buffer, always mapped, a region for each use; one frame on its way at a time (a write waits for the
last submit); atlas rectangles go through a staging region into the next submit; barriers are the coarse kind.
The shaders are `../values`' WGSL, made SPIR-V by naga 30.0.2 (the Rust's) at build time and put into the
program (`tools/shaders.sh` writes `src/spv.blood`, so run it, or `tools/build.sh`, before `blood check`).

**Checked:** offscreen pictures are pixel for pixel wgpu's by day and night (the Rust comparison is unchanged:
largest difference 1 of 255, text masked); `tools/alive.sh` gives the same five pictures and frame counts. A
trial merge with `prototype/blood` at 6512fdc (text, four looks) gave pixel for pixel its own wgpu build in 7
settings, and passed its `alive.sh`: so the atlas, curve and band uploads work. `tools/validate.sh` (validation
layer with synchronisation checks) reported nothing anywhere. A test holds the structures' sizes and offsets
against `vulkan_core.h`.

**Before and after** (one quick run each, `SPEED_QUICK=1 tools/speed.sh`, other jobs on the machine:
PROVISIONAL):

| | wgpu-native | Vulkan |
|---|---|---|
| Program | 7.84 MB | 0.77 MB (shaders inside now) |
| Start to first frame | 210 ms | 199 ms |
| Memory, resident / private, MiB | 140 / 47 | 132 / 40 |
| Card memory, MiB | 495 | 270 |
| Processor, one dial turning (1 desk), µs | 52 | 16 |
| Processor, all rebuilt, 1 / 10 / 100 desks, µs | 254 / 2258 / 20790 | 211 / 2295 / 22892 |
| Card time, all rebuilt, 1 / 10 / 100 desks, µs | 304 / 1667 / 3983 | 310 / 1676 / 3996 |

**Lines** (no blanks or comments): 527 of C became 895 + 192 of Blood and 94 of test.

**Blood on the way** (nothing needed C):

- No pointer to a Blood value or slice. Structures that point at others are written into `calloc`ed memory
  (`keep`), and slices are copied by `memcpy` declared once for each element type.
- `MutPtr.write` wants `Copy`, so the large structures are `Copy` and `blood-lint.json` allows
  `large_copy_struct`.
- `@derive(abi.C)` writes a structure's C form with its offsets: the layout test is a few lines a structure.
- No `include_str` or `include_bytes`: the SPIR-V is a generated `const` array (27 000 words build in 1 s).

**Importing an app's picture (dmabuf with a modifier)** would still need:

- device extensions `VK_KHR_external_memory_fd`, `VK_EXT_external_memory_dma_buf`,
  `VK_EXT_image_drm_format_modifier`, `VK_EXT_queue_family_foreign`, and `VK_KHR_external_semaphore_fd` for
  explicit sync (all listed by this driver);
- asking which modifiers the card takes for each format (`vkGetPhysicalDeviceFormatProperties2`,
  `vkGetPhysicalDeviceImageFormatProperties2`), to tell the apps (`linux-dmabuf`);
- an image made from the app's planes (`VkImageDrmFormatModifierExplicitCreateInfoEXT`), its memory imported
  from the file descriptor (`vkGetMemoryFdPropertiesKHR`, `VkImportMemoryFdInfoKHR`, dedicated), and a
  barrier that takes it over from the foreign queue;
- waiting for the app to have finished drawing (a sync file from the dmabuf, or `linux-drm-syncobj`) and
  telling it when we are done;
- DRM fourcc to `VkFormat`, and in the shader a binding and a quad kind that show such a picture, with a
  descriptor for each window (today the set is written once).

**Not verified:** Intel and AMD; a real outdated or lost surface (the code for it ran only when forced, a new
surface before every picture); suspend; a window hidden for long; Hyprland, and no person has seen the window;
the staging region filling up (`Card.flush` never ran); scale other than 1.
