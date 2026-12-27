# Technologies to render the look live and host Linux apps

Ticket: omaplane#3. Researched 2026-12-27, from documentation and source only: nothing was built or run.
**[I]** marks my inference. **[U]** marks what I could not verify. Effort is relative, not a time estimate.

## Summary

Shortlist:

1. **Rust: Smithay + wgpu, through Bevy.** Best hosting parts (explicit sync, fractional scale, XWayland, selections) and area lights. Costs: the glue between Smithay and Bevy is ours, and Bevy breaks its API often.
2. **Qt Quick 3D + Qt Wayland Compositor.** Least work to a sharp, quiet native UI, and installed here. Hosting is weak: no explicit sync, fractional scale or XWayland, and GPLv3.

Neither is proven on this machine. NVIDIA warns of out-of-order frames without explicit sync, so Qt must pass that test first; if it fails, keep Qt for drawing and replace its server with wlroots or Smithay.

Godot renders well but needs a compositor extension we would write or adopt from a one-star beta. Plain wlroots means writing the whole renderer.

## This machine

Qt 6.12.1 (base, declarative, wayland, quick3d), NVIDIA 620.85.02, `egl-wayland` 1.1.24, `egl-wayland2` 1.0.3, wlroots 0.20.3, Rust 1.101, Xwayland 26.1.0, Hyprland 0.57.2 (from `pacman -Q`).

## What applies to every candidate

- **Nested:** the program is an ordinary Wayland client of Hyprland and also a Wayland server on a private socket. None of the four is ruled out on this. [I]
- **NVIDIA clients send dmabufs.** `egl-wayland2` needs linux-dmabuf v4 (or v3 with wl-drm), and without `linux-drm-syncobj-v1` warns of "reduced performance and out-of-order frames" ([README](https://github.com/NVIDIA/egl-wayland2#compositor-requirements)). It takes priority over the old library when both are installed (same page), as here.
- **Zero copy** is reachable in all four through dmabuf import. Shared-memory clients are always copied to the GPU.
- **Popups and subsurfaces** are separate surfaces. Menus that overflow a window need their own slabs or a composed layer: a design job in every candidate. [I]
- **Clipboard:** hosted apps share the nested server's clipboard, not Hyprland's. A two-way bridge is needed. [I]
- **Sharp text at rest:** map one client pixel to one screen pixel, draw the slab unlit, with no tone mapping, temporal AA or resampling. [I]
- **Input:** cast a ray from the pointer to the slab, convert to surface coordinates, forward through the server's seat. Hyprland's own shortcuts win unless inhibited. [I] Input methods (fcitx) into hosted apps: [U].

## Comparison

| Criterion | Bevy/wgpu + Smithay | Qt Quick 3D + Qt Wayland Compositor | Godot 4.8 + compositor extension | wlroots + own renderer |
|---|---|---|---|---|
| Lighting | PBR, directional/point/spot and rectangular area lights | PBR, directional/point/spot, image-based; SSGI. No area light | PBR, all of those plus area lights, several GI options | Whatever we write |
| Soft shadows | PCSS behind an experimental flag; contact shadows | PCF up to 64 samples; SSAO/SSGI | PCSS, incl. area lights | Write it |
| Rounded edges, AA | Meshes; MSAA, FXAA, SMAA, TAA | Meshes (Blender via Balsam); MSAA, SSAA, temporal, progressive | Meshes; MSAA, SSAA, TAA, FXAA/SMAA | Write it |
| Sharp text (native UI) | Parley + glyph atlas; widgets are thin | Strong: native and curve rendering, full UI toolkit | Good: hinting or MSDF, full UI toolkit | Bring a text stack |
| Idle cost | Reactive mode, needs tuning | Renders on change by default | Low-processor mode | Full control |
| Client buffers on NVIDIA | dmabuf + explicit sync; we do the Vulkan import | Built in (EGL, OpenGL only); **no explicit sync** | Extension must import into Godot's Vulkan | dmabuf + explicit sync built in |
| Popups, input, clipboard | Good building blocks | Popups, input, clipboard built in; no primary selection | As good as the extension | Most complete |
| XWayland | Built in | None (use xwayland-satellite) | Extension's job | Built in |
| Fractional scale | Yes | **No** | Extension's job | Yes |
| Licence | MIT / Apache-2.0 | GPL-3.0 or commercial | MIT (extension varies) | MIT |
| Maturity | Smithay proven in COSMIC and niri; Bevy "early stages" | Long-standing, modest feature growth | Engine mature; hosting extensions are not | Very mature server library |
| Effort | High | Low for native, low for basic hosting, high to close gaps | Medium to high | Very high |

## Bevy or wgpu + Smithay

**Versions:** Smithay [0.7.1](https://github.com/Smithay/smithay/releases/tag/v0.7.1) (2026-12-16), Bevy [0.20.1](https://github.com/bevyengine/bevy/releases/tag/v0.20.1) (2026-10-28, on wgpu 30), wgpu [31.0.1](https://github.com/gfx-rs/wgpu/releases/tag/v31.0.1) (2026-12-05).

- Look: [rect lights](https://github.com/bevyengine/bevy/blob/v0.20.1/examples/3d/rect_light.rs), [PCSS](https://github.com/bevyengine/bevy/blob/v0.20.1/examples/3d/pcss.rs) (`experimental_pbr_pcss`), [contact shadows](https://github.com/bevyengine/bevy/blob/v0.20.1/examples/3d/contact_shadows.rs), [SSAO](https://github.com/bevyengine/bevy/tree/v0.20.1/crates/bevy_pbr/src/ssao), [AA modes](https://github.com/bevyengine/bevy/tree/v0.20.1/crates/bevy_anti_alias/src). Text uses [parley and swash](https://github.com/bevyengine/bevy/blob/v0.20.1/crates/bevy_text/Cargo.toml).
- Idle: [`WinitSettings::desktop_app`](https://github.com/bevyengine/bevy/blob/v0.20.1/crates/bevy_winit/src/winit_config.rs) is reactive with a 5 s timeout when focused; raw device mouse motion also counts as an event ([source](https://github.com/bevyengine/bevy/blob/v0.20.1/crates/bevy_winit/src/state.rs)). Every woken frame redraws the whole scene unless we cache it. [I]
- Import: wgpu has [`texture_from_dmabuf_fd`](https://github.com/gfx-rs/wgpu/blob/trunk/wgpu-hal/src/vulkan/device.rs) (added in 30, [changelog](https://github.com/gfx-rs/wgpu/blob/trunk/CHANGELOG.md)); wgpu 31 replaced its feature flags with automatic extension enabling. Handing the texture to Bevy's renderer is our code. [I] Smithay itself has no Vulkan renderer (GLES only), so we use only its protocol side. [I]
- Explicit sync: Smithay implements [`linux-drm-syncobj-v1`](https://github.com/Smithay/smithay/blob/v0.7.1/src/wayland/drm_syncobj/mod.rs): acquire waits as a commit blocker (no GPU semaphore needed), release is signalled when buffer references drop. We must hold them until the GPU has finished sampling. [I]
- Hosting parts: [xdg shell](https://github.com/Smithay/smithay/blob/master/src/wayland/shell/xdg/mod.rs), [popup grabs](https://github.com/Smithay/smithay/blob/v0.7.1/src/desktop/wayland/popup/manager.rs), [selections](https://github.com/Smithay/smithay/tree/master/src/wayland/selection), [fractional scale](https://github.com/Smithay/smithay/tree/master/src/wayland/fractional_scale), [XWayland WM](https://github.com/Smithay/smithay/tree/master/src/xwayland/xwm).
- Prior art: [WayVR](https://github.com/wayvr-org/wayvr) (active, GPL-3.0) runs a headless Smithay server inside its own 3D renderer and [imports the dmabufs into Vulkan](https://github.com/wayvr-org/wayvr/blob/HEAD/wayvr/src/graphics/dmabuf.rs). This is the same shape as ours; I saw no explicit sync in it, and its NVIDIA behaviour is [U]. [dway](https://github.com/wang-zi-tao/dway) is a small Bevy compositor.
- Maturity: Bevy says it is ["still in the early stages"](https://github.com/bevyengine/bevy/blob/v0.20.1/README.md), with breaking releases about every 3 months.
- **Raw wgpu** instead of Bevy gives full control of redraws and imports, at the price of writing lighting, shadows and AA. It is the fallback if Bevy resists either. [I]

## Qt Quick 3D + Qt Wayland Compositor

- Licence: both are **GPL-3.0 or commercial**, not LGPL ([compositor](https://doc.qt.io/qt-6/qtwaylandcompositor-index.html), [Quick 3D](https://doc.qt.io/qt-6/qtquick3d-index.html)). The program must be GPLv3 if distributed.
- Look: [lights](https://doc.qt.io/qt-6/qml-qtquick3d-light.html) are directional, point and spot, with PCF soft shadows. [SSGI](https://doc.qt.io/qt-6/whatsnew611.html) was added in 6.11. [AA](https://doc.qt.io/qt-6/qml-qtquick3d-sceneenvironment.html): progressive AA accumulates frames once the scene is still, which suits the resting view. The film's large area light would be imitated or baked. [I]
- Text: [native and curve rendering](https://doc.qt.io/qt-6/qml-qtquick-text.html). [2D items placed in the 3D scene](https://doc.qt.io/qt-6/qtquick3d-2d.html) render in the same pass, take input, but are not lit.
- Idle: the [scene graph](https://doc.qt.io/qt-6/qtquick-visualcanvas-scenegraph.html) starts a frame when an item is updated.
- Import: the [dmabuf integration](https://github.com/qt/qtwayland/blob/v6.12.1/src/hardwareintegration/compositor/linux-dmabuf-v1/linuxdmabufclientbufferintegration.cpp) creates EGLImages with modifiers and yields OpenGL textures only, so the compositor must use Qt's OpenGL backend. It binds them as `GL_TEXTURE_2D` yet does not filter out external-only modifiers, so some buffers (linear ones on NVIDIA) may fail to show. [I]
- **No explicit sync:** there is no syncobj code in the [6.12.1 tree](https://github.com/qt/qtwayland/tree/v6.12.1/src) or on `dev`. This is the biggest risk. [U] whether it flickers in practice here.
- **Missing protocols** (from the [extension list](https://github.com/qt/qtwayland/tree/v6.12.1/src/compositor/extensions)): fractional scale, primary selection, XWayland, pointer constraints, cursor shape, activation. Without fractional scale, a monitor scaled 1.25 or 1.5 gives blurry or wrong-sized hosted apps [I]; the owner's scale is [U].
- XWayland: [xwayland-satellite](https://github.com/Supreeeme/xwayland-satellite) (0.8.3) needs only `xdg_wm_base` and `viewporter`, both of which Qt has. Untested with Qt: [U].
- **Zero copy has a catch.** A `Texture.sourceItem` that is a [texture provider](https://doc.qt.io/qt-6/qml-qtquick3d-texture.html) is used directly, and [`WaylandQuickItem` is one](https://github.com/qt/qtwayland/blob/v6.12.1/src/compositor/compositor_api/qwaylandquickitem.cpp). But the provider holds only that surface: popups and subsurfaces are child items and would be missing. Composing the tree costs one GPU copy per client commit (Qt layer), or use one quad per surface. [I] Input through a texture works for [one such item at a time](https://doc.qt.io/qt-6/qml-qtquick3d-texture.html).
- Popups: created [automatically](https://github.com/qt/qtwayland/blob/v6.12.1/src/compositor/extensions/qwaylandquickshellsurfaceitem.cpp), but the Qt Quick integration has a ["TODO check positioner constraints"](https://github.com/qt/qtwayland/blob/v6.12.1/src/compositor/extensions/qwaylandxdgshellintegration.cpp): no flip or slide.
- Clipboard: [`retainedSelection` and `overrideSelection`](https://github.com/qt/qtwayland/blob/v6.12.1/src/compositor/compositor_api/qwaylandcompositor.h) give a ready bridge to the host clipboard through `QClipboard`. [I]
- Variant: keep Qt Quick 3D, run wlroots or Smithay beside it and wrap the imported images as Qt textures. This removes the hosting gaps, at the cost of most of Qt's "free" hosting. [I]

## Godot 4.8 + compositor extension

- [4.8](https://github.com/godotengine/godot/releases/tag/4.8-stable) (2026-12-10), MIT. [AreaLight3D](https://github.com/godotengine/godot/blob/4.8-stable/doc/classes/AreaLight3D.xml) casts PCSS soft shadows: the closest to the film out of the box. [I] [Low-processor mode](https://github.com/godotengine/godot/blob/4.8-stable/doc/classes/OS.xml) refreshes only when needed.
- Stock Godot cannot host: [`ExternalTexture`](https://github.com/godotengine/godot/blob/4.8-stable/doc/classes/ExternalTexture.xml) is Android only, and the [Wayland embedding](https://github.com/godotengine/godot/pull/107435) is for the editor to hold its own game.
- An extension can wrap a foreign `VkImage` with [`texture_create_from_extension`](https://github.com/godotengine/godot/blob/4.8-stable/doc/classes/RenderingDevice.xml).
- [godot_wayland](https://github.com/studioschade/godot_wayland) does this with embedded wlroots 0.17 and claims zero copy, but calls itself "extremely beta", shows 2D only, has no X11, IME or scroll, has one star, and GitHub detects no standard licence. NVIDIA: [U]. Explicit sync: [U].
- Out of the shortlist: it combines the work of writing a compositor with an engine we do not control, and Qt is better for native text apps. [I]

## wlroots + own renderer

- [0.20.3](https://gitlab.freedesktop.org/wlroots/wlroots/-/releases) (2026-12-15), MIT, packaged here. [README](https://gitlab.freedesktop.org/wlroots/wlroots/-/blob/0.20.3/README.md): Wayland (nested) backend, XWayland, many protocols.
- [Explicit sync](https://gitlab.freedesktop.org/wlroots/wlroots/-/blob/0.20.3/include/wlr/types/wlr_linux_drm_syncobj_v1.h), and a [Vulkan renderer that exposes its device and images](https://gitlab.freedesktop.org/wlroots/wlroots/-/blob/0.20.3/include/wlr/render/vulkan.h), so our own pipeline could sample imported clients.
- Out: nothing for lighting, shadows, text or widgets. It remains the best server to put under another renderer. [I]

## Considered briefly

- **GTK4 with [Casilda](https://gitlab.gnome.org/jpu/casilda)** (a compositor widget): GTK has no lit 3D scene graph. [I], not examined.
- **Hyprland plugin:** renders inside the host, so it is not "a window on Hyprland". Out of scope.
- **Web renderers:** a browser page cannot run a server or import dmabufs. Out. [I]
- **[Louvre](https://github.com/CuarzoSoftware/Louvre)** (C++, LGPL-2.1): another server library; not examined.

## What the prototypes must still prove

Same scene for both: one card, rounded keys, a toggle and a dial, day/night light, plus one hosted slab. Run nested on the NVIDIA card.

Gates (a failure drops or reshapes the candidate):

1. A GPU client (kitty or a browser) animates and resizes for 10 minutes with no flicker, stale or out-of-order frames. For Qt this is the explicit-sync test.
2. The buffer really arrives as a dmabuf and is not copied through the CPU.
3. At the owner's monitor scale, hosted and native text look the same as directly on Hyprland (compare screenshots pixel by pixel at rest).
4. At rest: no frames drawn, GPU use back to the desktop's baseline, with the pointer moving over an inactive area too. A blinking cursor in the hosted app must not cost a full expensive frame.
5. The look is close enough to the film, judged by the owner, including soft shadows and edges. Record frame time while tilting and flying.

Then:

6. Click, scroll and type on a tilted slab; a context menu and a submenu that overflow the window.
7. Copy and paste both ways with Hyprland apps, including an image and middle-click paste.
8. One X11 app (xwayland-satellite or built in).
9. Bevy only: how much code the Smithay-to-Bevy import and sync take, and what one version upgrade breaks.
10. Qt only: popups and subsurfaces on a slab without losing sharpness; a game or video client, as a stress on buffer import.

## Confidence

- That the Rust route can host well: medium. The parts exist and WayVR shows the shape; Bevy integration is untried here.
- That Qt is the quickest to a native UI: medium-high.
- That Qt hosting works acceptably on NVIDIA: low until gate 1.
