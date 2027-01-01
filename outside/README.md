# Outside

All of omaplane that speaks to the compositor it runs in, a Blood package of its own, on libwayland-client and
libxkbcommon. It uses nothing else of omaplane: `../desk/tools/blocks.sh` fails on any such use, its tests' too.
The desk is its user (`../desk/src/windows_demo.blood` tries the windows alone, with the card drawing them).
Ordinary apps are on the other side: `../host` is the compositor *they* speak to.

## Interface

Provide `outside.Window` (which needs `std.Unsafe`), then use `outside.Win` and `outside.Pointer`.

| | What |
|---|---|
| windows | `Win.open` (the first, `FIRST`, full screen; 0: no compositor), `add`, `close`, `title`, `fullscreen`, `fullscreen_of` |
| drawing to one | `display`, `surface`, `surface_of`: two numbers for `VK_KHR_wayland_surface`; `frame`, `frame_of` ask when to draw; `paint` for checks without a card |
| events | `Win.next` fills an `Event`, one at a time, asleep while none waits: pointer, buttons, scrolling (a wheel in notches; a finger also by its length, and its end), keys as keysym, evdev code and character, modifiers, size, frame, close, leave, screens, scale, `TIMER`; `watch` also wakes it for the caller's files (`WATCHED`) |
| screens | `screens` (`OuterScreen`: name, place, size, mode, scale), `screen_of` a window, `screens_line` |
| keys | `keymap`: the layout as xkb's text, after `KEYMAP`; `MODS`, `REPEATS`, `KEYS_GONE` |
| clipboard | `CLIP` says to take `clips`; `clip` says back. `Clip` is an offer of types, or a wish for one of them into a pipe's end |
| pointer | `Pointer.entered`, `shape` (by name, `wp_cursor_shape_v1`), `picture` (an `Art`), `hide` |
| pointer pictures | `cursor_theme()`, `Theme.art(name, size)`: from the Xcursor files of the theme in use |

Positions are in the compositor's logical units.

## A second implementation

omaplane on the hardware itself would give the same calls and values with no compositor beneath. Not built, and
there is no layer for it. It would have to give:

- the screens (DRM/KMS): found, named, placed among each other, their modes and scales, one that comes or goes;
- a "window" filling a screen, what the card needs to draw to it (`display` and `surface` are Wayland's: the
  engine would need another way to open a target), and `FRAME` at the screen's pace;
- pointer and keys (libinput): the pointer's place kept by ourselves across screens, its picture drawn on a
  plane or into the frame, the keymap as xkb's text from a layout we choose, key repeat;
- the other ways in of this interface as nothing: no outer clipboard, every screen always full, no `CLOSE` or
  `LEAVE`;
- what a compositor did for us and no call here names: switching virtual terminals, giving up the card and
  taking it back, sleep and the session lock.

## Files

| File | What |
|---|---|
| `src/window.blood` | the connection, xdg-shell, events, pointer and keys |
| `src/outer_windows.blood`, `outer_screens.blood` | the windows as a list; each `wl_output`, placed by `xdg_output` |
| `src/outer_pointer.blood`, `xcursor.blood` | the shape or picture told to the compositor; the cursor theme's files |
| `src/hyprland.blood` | what only Hyprland is told, at `Win.open`: a bar that comes later stays under our windows |
| `src/outer_clip.blood` | clipboard and primary selection: data-control, else the core's and primary-selection |

Its tests (`src/*_tests.blood`) need no compositor: the rules on made-up objects, the protocol lists against
`wayland-scanner` and the C structs against the headers. With a compositor it is `../desk/tools/screens.sh`,
`window.sh`, `clip.sh`, `bars.sh` (in a Hyprland). The tests run with the workspace's (`blood test`).
