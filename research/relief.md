# Can existing apps send relief (height and material)?

Research for issue #5, 2026-12-27. Nothing was built or run. "(inference)" marks reasoning no source states.

## Summary

Yes for Qt Quick and GTK 4, but only with code loaded inside the app: an unmodified app sends none. Best design: an in-app helper sends **element rectangles** (position, size, corner radius, role, state) through a small custom Wayland protocol, applied on the same commit as the picture. The engine's material set turns roles into height and material.

| Toolkit | Verdict |
|---|---|
| Qt Quick, Quickshell | Feasible without a fork |
| GTK 4 | Feasible without a fork; injection into unwilling apps relies on a side effect |
| Chromium, Firefox | In step with scrolling: needs a fork (inference). Without: page content only, lagging |
| Accessibility tree as the live source | Not feasible |
| Second height/material buffer | Possible to define, not worth it |

The spec may promise relief for apps we adapt, never for arbitrary apps. Painted app stays the default. Adapted apps must also drop their painted shadows. Omarchy's shell draws on Hyprland, not in our window, so it is not a hosted app.

## What the protocol side allows

- No protocol in the installed wayland-protocols 1.50 mentions depth, height maps, normal maps, relief or elevation (grep of `/usr/share/wayland-protocols`), and a web search found none. So it would be ours, and no toolkit speaks it.
- Extensions may add double-buffered surface state that becomes active with `wl_surface.commit` ([wayland.xml 1.26](https://gitlab.freedesktop.org/wayland/wayland/-/blob/1.26.0/protocol/wayland.xml)). That keeps relief and picture in step, *if the helper sends before the toolkit commits that frame*.
- Coordinates are surface-local. The engine is the compositor of its hosted apps (inference from the map: it hosts them as textures in its own window, #3), so it needs no global coordinates. Popups are separate surfaces and carry their own list.
- A custom protocol does nothing by itself: something in the client must bind it. This is true of the second buffer and of rectangles alike.
- A side socket instead of Wayland works, but loses the shared commit, so relief trails the picture during motion (inference).

## Rectangles or a second buffer

| | Rectangles | Height + material buffer |
|---|---|---|
| Who can produce it | Any helper that can walk the widget tree | Only code that renders the scene a second time with other shaders: app cooperation or a toolkit fork (inference) |
| Bytes per changed frame | ~200 elements × ~32 B ≈ 6 KB (estimate) | 1920×1080 RGBA8 ≈ 8 MB, plus a render pass |
| Expresses | Rounded boxes, circles, wells; a set of known shapes | Any shape |

The engine can rasterise rectangles into its own height map (inference), so the buffer adds only free-form shapes, which a material set does not need.

The list needs, per element: rect, radius, role, state, **clip rect** (scroll viewport) and **paint order** (something drawn over a button must hide its relief). Send roles, not heights: the glossary already gives height to the element and material to the material set.

## Qt Quick and Quickshell: feasible without a fork

- Item tree, geometry and `radius` are readable with public API (`QQuickWindow::contentItem`, `childItems`, `mapRectToScene`).
- [`beforeSynchronizing` / `afterSynchronizing`](https://doc.qt.io/qt-6/qquickwindow.html#afterSynchronizing) run on the render thread while the GUI thread is blocked, so a direct connection can read the items of exactly the frame being drawn and send before the swap commits it (the commit ordering is inference). `afterAnimating` runs on the GUI thread and would race the threaded render loop.
- Binding a custom protocol: [`QWaylandClientExtension`](https://doc.qt.io/qt-6/qwaylandclientextension.html) is public. Getting the window's `wl_surface` is not: `QNativeInterface::Private::QWaylandWindow::surface()` in the installed `QtGui/6.12.1/QtGui/qpa/qplatformwindow_p.h`. A compiled helper is therefore tied to the Qt version.
- Loading it: an app that cooperates imports a QML plugin. Any other Qt app loads a generic plugin named in [`QT_QPA_GENERIC_PLUGINS`](https://github.com/qt/qtbase/blob/v6.12.1/src/gui/kernel/qguiapplication.cpp). Quickshell is Qt, so both should work (inference, not run). Pure QML could send JSON over [`Quickshell.Io.Socket`](https://quickshell.org/docs/types/Quickshell.Io/Socket/), with no commit sync.
- **Which items are elements** is the weak point. Qt Quick Controls are recognisable by type; a hand-made `Rectangle` + `MouseArea` is not. Such apps need one annotation per component. Omarchy's controls are of this kind (`/usr/share/omarchy/shell/Ui/Button.qml`, `PanelSlider.qml`); `omaneu/depth` shows which shared files to edit.
- Omarchy shell's bar and panels are layer-shell/popup surfaces on the user's Hyprland session, so the engine never sees them unless it grows layer-shell support and runs that shell itself. It is a test subject, not a hosted app.
- Qt Widgets apps: the same plugin could walk `QWidget`s (inference, not studied).

Effort: medium (protocol XML, a few hundred lines of C++, annotations). Per frame: a tree walk, well under 1 ms expected, unmeasured; ~6 KB. Fragility: low for our own apps; medium for others (private surface API per Qt minor, guessing elements from class names, `Canvas`/shader-drawn controls invisible).

## GTK 4: feasible without a fork

- Public API gives everything: `gtk_window_get_toplevels`, child iteration, [`gtk_widget_compute_bounds`](https://docs.gtk.org/gtk4/method.Widget.compute_bounds.html), CSS name and classes, state flags, [`gdk_wayland_surface_get_wl_surface`](https://docs.gtk.org/gdk4-wayland/method.WaylandSurface.get_wl_surface.html). Corner radius is not readable (inference), so it comes from the role.
- Sync: send from the frame clock's [layout/paint phases](https://docs.gtk.org/gdk4/class.FrameClock.html), before GTK commits (inference).
- Surface coordinates must include the client-side shadow margin ([`gtk_native_get_surface_transform`](https://docs.gtk.org/gtk4/method.Native.get_surface_transform.html)).
- Loading: a cooperating app links the helper. For others, GTK 4 has no general module loader, but it loads every input-method module in its module path at init ([gtkimmodule.c 4.24.2](https://gitlab.gnome.org/GNOME/gtk/-/blob/4.24.2/gtk/gtkimmodule.c), `gtk_im_modules_init`), and [`GTK_PATH`](https://docs.gtk.org/gtk4/running.html) extends that path. Using it for this is a trick upstream does not promise. `LD_PRELOAD` on GTK's internal render calls will not work: the installed `libgtk-4.so` is linked `SYMBOLIC`.
- Flatpak apps would need the helper inside the sandbox (inference).

Effort: medium. Per frame: as Qt. Fragility: low for cooperating apps; medium to high for injected ones (undocumented use of a module point, app-specific CSS classes, custom-drawn widgets).

## Chromium and Firefox

- Neither offers a page or extension any Wayland access (inference), so nothing can attach state to the browser's commit without a fork.
- **Page content** rectangles are available: a content script (`getBoundingClientRect` + computed style) with [native messaging](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging), or Chromium DevTools [`DOMSnapshot.captureSnapshot`](https://chromedevtools.github.io/devtools-protocol/tot/DOMSnapshot/#method-captureSnapshot) (experimental; layout bounds and chosen computed styles). DevTools needs a debugging port, which gives full control of the browser and, in Chrome, a [non-default profile](https://developer.chrome.com/blog/remote-debugging-port).
- Both miss: the browser's own toolbar and menus, the offset of the page inside the surface, and frame sync. Scrolling is composited off the page's main thread, so reports lag (inference).
- A possible trick, untested: the page encodes rects into a pixel strip the engine reads. It still lags compositor scrolling (inference).
- Usable form: show relief only when the view has been still for a moment, drop it on any scroll or damage (inference). Good for a chosen web app in `--app` mode, not for browsing.
- A web app of our own is better served as a native app.

Effort: medium for the lagging version; very high for a fork (a browser build to maintain). Per frame: a DOM walk, milliseconds on large pages (estimate). Fragility: high.

## The accessibility tree (AT-SPI): not feasible as the live source

It does have roles, states and [`GetExtents`](https://github.com/GNOME/at-spi2-core/blob/main/xml/Component.xml) in screen, window or parent coordinates. But:

- **No signal when things scroll.** Qt ignores `LocationChanged` in its bridge ([atspiadaptor.cpp 6.12.1](https://github.com/qt/qtbase/blob/v6.12.1/src/gui/accessible/linux/atspiadaptor.cpp)). GTK's generic widget layout path emits `BoundsChanged` only when a widget's *size* changes (`size_changed` in [gtkwidget.c](https://gitlab.gnome.org/GNOME/gtk/-/blob/4.24.2/gtk/gtkwidget.c)). Chromium's [AuraLinux node](https://github.com/chromium/chromium/blob/159.0.8154.112/ui/accessibility/platform/ax_platform_node_auralinux.cc) and Firefox's [ATK wrapper](https://github.com/mozilla-firefox/firefox/blob/release/accessible/atk/AccessibleWrap.cpp) contain no `bounds-changed` signal. The engine would have to poll.
- **Never tied to a frame.** It is D-Bus beside Wayland. Chromium says its cache [may lag by a fraction of a second](https://github.com/chromium/chromium/blob/159.0.8154.112/docs/accessibility/overview.md).
- **Cost.** One or more round trips per element; 200 elements could take tens of milliseconds (estimate, unmeasured).
- **No global coordinates.** GTK 4 returns (0,0) for screen coordinates ([gtkatspiutils.c](https://gitlab.gnome.org/GNOME/gtk/-/blob/4.24.2/gtk/a11y/gtkatspiutils.c)). Window coordinates are what we want, but the engine must still match them to a surface (and allow for shadow margins).
- **Matching.** AT-SPI names processes and windows, not surfaces. PID ([`wl_client_get_credentials`](https://wayland.freedesktop.org/docs/html/apc.html) against the D-Bus peer) plus title and size is a heuristic; popups and sandboxed apps make it worse (inference).
- **No clip, paint order or radius** usable for lighting.
- **Coverage.** Qt Quick items appear only with [`Accessible`](https://doc.qt.io/qt-6/qml-qtquick-accessible.html) roles (Controls set them). The installed Omarchy shell has none: `grep -r "Accessible\." /usr/share/omarchy/shell --include=*.qml` returns 0.
- **Often off.** Qt enables it only when the a11y bus says so or `QT_LINUX_ACCESSIBILITY_ALWAYS_ON` is set ([dbusconnection.cpp](https://github.com/qt/qtbase/blob/v6.12.1/src/gui/accessible/linux/dbusconnection.cpp)); Chromium and Firefox likewise check a11y status or environment variables ([Chromium](https://github.com/chromium/chromium/blob/159.0.8154.112/ui/accessibility/platform/atk_util_auralinux.cc), [Firefox](https://github.com/mozilla-firefox/firefox/blob/release/accessible/atk/Platform.cpp)). Turning it on costs the app CPU and memory (inference).

It is the only route that needs no in-app code, so it could give approximate relief for a static window. It should not be promised.

## Costs that apply to every route

- **Painted shadows.** The picture already contains the app's shading. Real light on top doubles it, so a relief app needs a flat theme (same surface colour, no drawn shadows) when hosted.
- **Animation and rest.** Relief changes only with the picture, so the resting view stays idle (inference).
- **Untrusted input.** The engine must cap the element count and clamp sizes.

## Smallest experiment for the best option

Prove: *rectangles from an unchanged-toolkit app stay on their pixels, frame for frame, while scrolling.*

1. A protocol with one request: set the element list for a surface, applied on commit.
2. A throwaway headless compositor, in whichever technology #3 shortlists, that draws each received rect as an outline over the client's buffer and saves frames. No lighting.
3. A Qt Quick test app: 50 Controls buttons in a `ListView`, plus one annotated hand-made control; the helper loaded by `QT_QPA_GENERIC_PLUGINS`, sending from `afterSynchronizing`.
4. Drive an animated scroll and resize.

Pass: outline within 1 px of its button in **every** saved frame (also with the threaded render loop and 1.25 scale), clipped items stay clipped, helper time under 1 ms. Fail: any one-frame trail. Then repeat with a GTK 4 list if it passes. Effort: small to medium. Do it after #3, and after #9 shows that hosting works at all.

## Not verified

- Nothing was run: commit ordering in Qt and GTK, generic-plugin loading in Quickshell, the GTK module trick, and all timings.
- That the AT-SPI behaviour above is what running apps do: it is read from source (Firefox from its `release` branch; Firefox is not installed here).
- Electron, Qt Widgets, X11 apps through Xwayland, libadwaita specifics: not studied.
