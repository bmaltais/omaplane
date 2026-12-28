# Can Qt host ordinary apps on a slab? (throwaway prototype, 2026-12-27)

**Verdict: no, not with Qt Wayland Compositor as it ships.** Frames, buffers and sharpness pass, but
ordinary apps break in daily use: no wheel scrolling in Chromium, foot does not start, one mpv default
crashes the whole host, and popup parts outside the app's window cannot be clicked. I found no Qt
setting for these. Not tried: patching Qt, or keeping Qt Quick 3D for drawing with a wlroots or Smithay
server.

Qt 6.12.1, NVIDIA 620.85.02, RTX 3090. All in a headless sway at 1920x1080; nothing was run on the real
screen. A model server held about 14 GB of the GPU; the owner's `look` demo was running at the start and
was not found at a later check.

## Try it
`/home/bernard/github/omaplane-hosting-qt/prototype/hosting-qt/start.sh [URL]`

Chromium (throwaway profile) and ghostty on two slabs. F1 straight 1:1, F2 tilt, F3/F4 zoom out/in,
F6 switch focus, F7 turn, F8 resize loop, F9 centre on the focused slab (not tested), F10 quit. Hosted
apps get a US keyboard layout. `SECOND_APP=...` replaces ghostty.

## Results

| Check | Result | Evidence |
|---|---|---|
| 1. Frames in order | **pass**, with settings below | see next section |
| 2. Buffers are dmabuf | **pass** | Chromium, mpv GL, mpv Vulkan, ghostty: `zwp_linux_buffer_params`, Qt reports GPU buffers, host 3-4% of a core at 60 fps |
| 3. Sharp at 1:1 | **pass** | against the same app under sway: page 1100x713 0 pixels differ, terminal 640x480 0 differ; window 42 differ, all in the top 8 rows of the tab strip. `shots/straight.png`; by eye `shots/tilted-turned.png` (small "rn" reads as "m" when turned) |
| 4. Click, type | **pass** | error at most 1 px straight and tilted, 2 px turned and farther; typing and F6 work |
| 4. Scroll | **fail** (Chromium) | `wl_pointer.axis` reaches Chromium, the page gets no wheel event; direct under sway it does. Likely cause: Qt's `wl_seat` is version 4, so no `wl_pointer.frame` (inferred). ghostty scrolls |
| 4. Drag / select | **fail** in 3D | each motion with the button down is followed by one back at the press point; release lands there. Plain 2D (`HOST_FLAT=1`) is right |
| 5. Popups appear | **pass** | right place, sharp, tilt with the slab, stick out. `shots/menu-straight.png`, `shots/dropdown.png` |
| 5. Popups clickable | **fail** | inside the app's rectangle: works only with our filter (Qt gave the popup the keyboard and Chromium closed it). Outside it: clicks are lost, in 3D and in 2D. No flip or slide at the edges. Drawn under a neighbouring slab (`shots/submenu-under-slab.png`, `shots/menu-tilted-under-slab.png`). Clicking a submenu entry: not checked |
| 6. At rest | **pass**, with waste | Chromium still: 1 frame in 10 s. Pointer over empty plane adds none. ghostty idle commits 1.6/s (blink off) and Qt draws 3 frames for each, about 5 fps; host CPU 0%, GPU share 0%. Animating: 60 fps, host 4% CPU, GPU share 3-19% (clock state varies) |
| 7. Delay | **partly checked** | key to pixel, median of 60, Chromium: direct 12.0 ms, hosted 3D 13.3, hosted 2D 14.6. Headless output is a 16 ms timer, so this is not a monitor figure. Tilted: not measured. Terminal: too many missed samples to use |
| 8. Copy and paste | **pass** | both ways between Chromium and ghostty. To and from the desktop: not checked |

## Frames
The client draws a frame number as black and white blocks in 5 places. `tools/probe.cpp` captures every
frame sway composites and reads them: disagreement is a torn frame, a lower number is out of order.

| Runs of 60 s | Captures | Torn, backwards, unreadable, blank | Skipped numbers |
|---|---|---|---|
| Chromium hosted, 10 (static and resizing, light and heavy GPU) | 36045 | 0 | 122 |
| Chromium direct, 4 | 14387 | 0 | more than hosted |
| mpv GL and Vulkan hosted, 10 | 36532 | 0 | 135 |
| mpv direct, 4 | about 14000 | 0 | more than hosted when resizing |

The capture cannot see the display's scanout, a real monitor's timing, or Hyprland's handling of the Qt
window. Direct runs under sway may use explicit sync; the hosted ones cannot.

Settings needed to get there:
- `View3D.renderMode` must be Underlay or Inline. The default, Offscreen, showed every app frame twice
  and dropped the next one (30 distinct fps). Effects that need offscreen rendering are then likely lost.
- `QT_WAYLAND_CLIENT_BUFFER_INTEGRATION="wayland-egl;linux-dmabuf-v1"`, set after the window has chosen
  its own integration. Without it the compositor offers no `linux-dmabuf`.

## Blockers and gaps
- **foot does not start:** it needs `wl_data_device_manager` 3, Qt has 1.
- **Host segfaults** with `mpv --vo=gpu-next --gpu-api=vulkan` at defaults: mpv picks a 16-bit float
  buffer that Qt advertises and cannot draw (crash in `QSGBatchRenderer`). The Vulkan runs above used
  `--target-colorspace-hint=no`.
- **Keyboard stays dead** after another window on the desktop takes focus and closes
  (`tools/refocus.sh`). A fix in our code was not tried, so this may be our omission.
- Missing or old protocols: `wl_seat` 4, `wl_data_device_manager` 1, no `linux-drm-syncobj` (did not
  show in these tests), primary selection, fractional scale, XWayland.
- Ours, not Qt's: the hosted app's cursor shape is not drawn.

## Left for the owner on a real monitor
Flicker or stale frames as Hyprland flips them, sharpness on the panel, delay by feel, how the tilt
feels, three monitors.

## Size
The host is about 390 lines (C++, QML, CMake, start script). The probe (457 lines) and test scripts
(about 500) are only for measuring. `tools/headless.sh tools/<test>.sh` reruns a test; set `S` to a
scratch folder. The frame tests need `$S/counter.mkv` from `tools/make-video.py`.
