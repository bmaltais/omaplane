# Hosting ordinary apps when the program is written in Blood (2026-12-28)

Read only: source and documents, nothing built or run. Tags: **K** known (read or measured before),
**I** inferred, **T** only a try can settle.

## Answer first

Put the app host in its own process (Rust, Smithay), and let the Blood program draw. The host passes
each app's buffer (a dmabuf file handle) and the surface tree over a Unix socket; the Blood program
sends input and "done with this buffer" back. Import the buffers with **Vulkan called from Blood**,
replacing wgpu-native. Confidence **about 60 %**.

## The part every option shares: getting the picture to the card

Who hosts does not solve this. The process that draws must turn a dmabuf into a texture.

- **K** wgpu-native 29.0.1.1 (the newest [release](https://github.com/gfx-rs/wgpu-native/releases))
  cannot do it from C. Its `wgpu.h` has no dmabuf or external-memory import and no Vulkan handle
  getters (only Metal ones); trunk's
  [header](https://raw.githubusercontent.com/gfx-rs/wgpu-native/trunk/ffi/wgpu.h) is the same.
- **K** Underneath, wgpu-hal 29 has no `texture_from_dmabuf_fd` (added in
  [wgpu 30](https://github.com/gfx-rs/wgpu/blob/trunk/CHANGELOG.md); the Rust prototype used it), and
  its Vulkan device setup enables `VK_EXT_external_memory_dma_buf` but not
  `VK_EXT_image_drm_format_modifier`
  ([adapter.rs](https://github.com/gfx-rs/wgpu/blob/v29.0.1/wgpu-hal/src/vulkan/adapter.rs#L1282-L1291)),
  which tiled NVIDIA buffers need.
- **K** The RTX 3090 with driver 620.85.02 lists both extensions, plus `VK_EXT_queue_family_foreign`
  and `VK_KHR_external_semaphore_fd`. **K** Import without a copy already works on it through wgpu 30.

Two routes:

| Route | Work | For | Against |
|---|---|---|---|
| Vulkan from Blood | **I** 700 to 900 lines in place of `gpu_wgpu.c` (NOTES.md estimate, made for C), WGSL to SPIR-V at build time | all Blood; proper ownership barrier, multi-plane video (NV12), sync semaphores, drawing into screen buffers for a desktop | we own swapchain, memory and sync; the current wgpu calls are thrown away |
| Patch wgpu-native | **I** one import function and the extension, perhaps 150 lines of Rust | drawing code unchanged | a fork of two libraries in Rust; one plane, no barrier |

## The hosting options

**1. wlroots 0.20 from Blood** (0.20.3 installed)
- Picture: **K** `wlr_buffer_get_dmabuf` gives up to 4 planes, format and modifier (`wlr/types/wlr_buffer.h:92`,
  `wlr/render/dmabuf.h`). It can serve protocols only: the renderer may be NULL (`wlr_compositor.h`), and
  `wlr_linux_dmabuf_v1_create` takes our own format list. We then import as above. Its own Vulkan renderer
  cannot lend its device to wgpu-native.
- Blood fit: **K** the API is marked unstable (`WLR_USE_UNSTABLE`) and is used by reading struct fields and
  joining signal lists, several of them inline C. **I** Blood needs mirrored structs that break at each
  release, or a C shim, against the "our code in Blood" rule.

**2. libwayland-server alone, our own protocol code**
- Blood fit: **K** good. `std/ffi/cfn.blood` makes C function pointers for vtables, `@c_fn` exports
  callbacks, variadic imports exist (`compiler/check/foreign.blood:155`), and
  `wl_resource_post_event_array` is exported, so the inline event senders are not needed. **I** Interface
  tables come from `wayland-scanner` as generated C. Objects are opaque and the ABI stable.
- Work: **I** 5,000 to 8,000 lines of Blood for compositor, xdg-shell with popup placement, seat, shm,
  dmabuf feedback, explicit sync, clipboard and drag, text input, scale. For scale, Smithay 0.7.1's
  `wayland/` and `desktop/` modules are tens of thousands of lines (compositor 2,600, xdg-shell 3,800,
  selection 4,300), more general than we need. The hard part is behaviour with real apps, not the calls.
- Picture: our own `linux-dmabuf` code receives the handles; import as above.

**3a. Smithay in the same process, behind a C interface**
- **K** Two Rust static libraries "are likely to conflict"
  ([Rust reference](https://doc.rust-lang.org/reference/linkage.html)), so with wgpu-native kept, host and
  wgpu-native must be built as one library (which also allows the patch above). With Vulkan from Blood the
  problem goes away. **I** Least glue, but a Blood trap (bounds, `assert`) or a Rust panic ends every app.

**3b. Smithay as its own process**
- Picture: **I** handles cross with [`SCM_RIGHTS`](https://man7.org/linux/man-pages/man7/unix.7.html), no
  pixel copy. Shared-memory apps (foot) pass their pool handle or are copied once, as today.
- Work: **K** the prototype is 1,440 lines in all, about 390 of them `server.rs`. **I** Add a socket protocol
  of a few hundred lines on each side: surfaces, popups and their offsets, cursor, focus, input, buffer release.
  Picking through the 3D view moves to Blood.
- Safety: **I** if the drawing program traps, apps stay alive and it reconnects. If the host dies, apps die.

**4. Blood and others**
- **K** Blood's `pkg/` has no Wayland server; `pkg/ui/linux` is a client, mostly C. A web search found no
  compositor written in Blood.
- [xwayland-satellite](https://github.com/Supreeeme/xwayland-satellite) gives X11 apps to any compositor with
  `xdg_wm_base` and `wp_viewporter`, so X11 need not decide between options.
- libweston, Louvre and Mir exist; **not examined**.

## What comes free

"Free" means the library speaks the protocol. Drawing, picking and focus are ours in every case.

| | wlroots | libwayland | Smithay |
|---|---|---|---|
| Popups | protocol and placement helper | all ours | protocol and popup manager |
| Clipboard, drag between hosted apps | yes | ours | yes |
| Clipboard with Hyprland's apps | ours to bridge (**I**) | ours | ours to bridge (**I**) |
| IME (text-input, input-method) | protocol; forwarding ours | ours | protocol; forwarding ours |
| Fractional scale | protocol | ours | protocol |
| X11 apps | `wlr_xwayland` (built in here) or satellite | satellite | `xwayland` module or satellite |

None of clipboard, IME, submenus, X11 or fractional scale was tried in the Rust prototype.

## Safety

An app that crashes only loses its own connection, in every option (**I**). A crash of the process holding
the connections ends all apps: the whole program in 1, 2 and 3a; only the small host in 3b. Apps are
untrusted input: **I** Smithay checks it in safe Rust for the most part, Blood code would be checked and trap
(ending the process), wlroots is C.

## Later: a desktop of its own

- wlroots brings screens (KMS), input devices and seat sessions. Smithay has the same as features
  (`backend_drm`, `backend_libinput`, `backend_session_libseat`). With libwayland alone, all of it is ours.
- **I** Either way the drawing must render into buffers the screen can show, which is the same dmabuf
  import turned round. wgpu-native's C interface cannot; Vulkan from Blood can.
- **I** In 3b the host takes screens and input and shows the Blood program's frame. It is the same seam.

## Why this one, and what would overturn it

- Hosting behaviour is the large, risky part, and Smithay is the only option already shown to work here (**K**).
- The socket is a narrow seam. A Blood host on libwayland can replace the Rust later without touching the
  drawing. That is the road to all-Blood, and it need not be walked first.
- Vulkan is the one route that keeps our code in Blood and still serves a desktop.
- Against: Rust stays in the project, and there are two processes to keep in step. If no Rust at all matters
  more than time and risk, take option 2, not wlroots.
- If accepted, rewriting `gpu_wgpu.c`'s wgpu calls in Blood (the `blood-pure` plan) should wait: those
  calls would be replaced. The window half of that plan is unaffected.

**Unknown (T):** whether Blood can do the two low-level jobs cleanly (receive handles with `recvmsg`, run the
Vulkan import with its nested structures); release timing and added delay across the socket; correct frames
without validation errors.

**Smallest try that could prove it wrong:** have the Smithay prototype send one Chromium buffer (handle,
format, modifier, stride) over a socket to a small Blood program that imports it with Vulkan and writes the
pixels to a file, with validation layers on. It fails the recommendation if Blood cannot do either job without
a C shim, or the picture is wrong. Then, second: send 1,000 frames back and forth and measure the added delay.

## Local sources

- Prototype: `~/github/omaplane-hosting-smithay/prototype/hosting-smithay/` (NOTES.md, `src/server.rs`, `src/gpu.rs`)
- Blood port: `~/github/omaplane-blood/prototype/blood/` (NOTES.md, `c/gpu.h`, `vendor/wgpu/include/webgpu/wgpu.h`)
- Headers: `/usr/include/wlroots-0.20/`; Blood source: `std/ffi/cfn.blood`, `docs/guide/ffi.md`
- Issues 3, 9 and 11 of bmaltais/omaplane
