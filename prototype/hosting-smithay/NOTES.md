# Can Smithay host ordinary apps on a slab? (throwaway prototype, 2026-12-27)

**Verdict: yes, in a headless sway.** Smithay 0.7.1 plus our own wgpu 30 renderer passed all 8
checks, including every one Qt failed. App dmabufs go into wgpu as Vulkan images with no CPU copy.
No Smithay defect blocked anything. It is not yet proven on Hyprland or a real monitor.

Smithay 0.7.1, wgpu 30, winit 0.30, NVIDIA 620.85.02, RTX 3090, headless sway at 1920x1080.

## Try it
`./start.sh [URL]` (builds if needed). Chromium (throwaway profile) and foot on two slabs. F1 straight
1:1, F2 tilt, F3/F4 farther/closer, F6 switch focus, F7 turn, F10 quit. `SECOND_APP=...` replaces
foot. Use an empty workspace: the apps are sized to the host window, so half a screen gives narrow apps.

## Results

| # | Check | Result | Evidence |
|---|---|---|---|
| 1 | Chromium and foot start and draw | **pass** | Chromium: dmabuf (AB24, NVIDIA modifier), imported, explicit sync. foot: shm, copied (it renders on the CPU). mpv: dmabuf (AB4H, 16-bit float). `shots/straight.png` |
| 2 | Click and typing, straight and tilted | **pass** | 27 clicks, straight, tilted and turned+farther: at most 1 px off. Typed text exact; F6 and typing into foot work |
| 3 | Wheel scrolls a Chromium page | **pass** | page gets `wheel` and `scroll`, in all three views |
| 4 | Drag-select on a tilted slab | **pass** | "Sharp text ... rn m — s" selected, same straight, tilted and turned |
| 5 | Menus | **pass** | context menu passes the window's edge, draws over the neighbouring slab, and "Reload" clicked beyond the edge reloads, straight and tilted (`shots/menu-past-edge-tilted.png`). Dropdown: item picked. Submenus: **not checked** |
| 6 | `mpv --vo=gpu-next --gpu-api=vulkan` at defaults | **pass** | no crash (`--no-config`, its 16-bit float buffers are drawn). Needed one fix in our code, below |
| 7 | Keyboard after another window takes and returns focus | **pass** | hosted terminal, then page text field, both typed into afterwards (`tools/focus.sh`) |
| 8 | Torn or out-of-order frames, 60 s | **pass** | explicit sync (linux-drm-syncobj) **on**. mpv: 3593 captures, 0 torn, 0 backwards, 0 unreadable, 11 numbers skipped, 4 repeats. Chromium `counter.html`: 3539 captures, 0 torn, 0 backwards, 11 skipped, 3 "unreadable" where Chromium's own tab hover card covered a marker |

Captures are of what headless sway composites, not of a display's scanout.

## Obstacles and whose they are
- **Ours (triggered by an mpv quirk), fixed:** sending `wl_surface.enter` before a window had drawn
  made mpv set a 0x0 viewport and die on the protocol error.
- **wgpu:** an imported image has no way to get the Vulkan foreign-queue acquire barrier or a stated
  layout. We declare it already sampleable. Works on this driver; not run under validation layers;
  not proven on other drivers.
- **wgpu:** `texture_from_dmabuf_fd` takes one plane only, so NV12 video buffers (hardware decode
  passed straight through) cannot be imported without more work.
- **Smithay:** one error logged at quit, after the apps have gone: "Failed to signal syncobj release
  point". No visible effect. Cause not looked into.
- **Smithay, work left to us:** it gives protocol handling, not a desktop. Ours to write: pointer
  picking through the 3D view, the implicit drag grab's plane, popup stacking and edge constraint,
  focus, frame callbacks, buffer lifetime until the GPU is done.

## Gaps in our code (not attempted)
XWayland, fractional scale, cursor-shape and app cursor pictures, xdg-activation, presentation-time,
colour management, window move/resize/maximise requests, buffer rotation, key layouts other than US.
The host redraws at every refresh even at rest, and copies the whole shm buffer on each new commit.
No mipmaps, so tilted text shimmers more than it must.

## Not verified
- Anything on Hyprland or a real monitor: flicker, sharpness on the panel, delay by feel, three
  monitors, scale other than 1. (One test tour ran on the real desktop by mistake; it is not evidence.)
- Clipboard and drag-and-drop, submenus, popup flip/slide at the host window's edge, apps other than
  Chromium, foot and mpv. Delay, pixel sharpness and power were not measured.

## Size
About 1,440 lines of Rust and WGSL (`src/`), a 14-line `start.sh`. The test probe (457 lines, adapted
from the Qt prototype) and scripts are only for measuring.

## Rerun the checks
`tools/build-probe.sh`, then `S=$(mktemp -d) tools/headless.sh tools/<input|popup|focus|frames|start-check>.sh`.
`frames.sh mpv 60` needs `$S/counter.mkv` from `tools/make-video.py`; `focus.sh` needs
`SWAY_EXTRA='for_window [app_id="other"] floating enable, resize set 500 300'`. The scripts inject
pointer and keys and refuse to run outside `headless.sh`.
