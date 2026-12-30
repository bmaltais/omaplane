# Notes (2026-12-28, Blood 0.0.25)

## Before the display can rely on a start

Our `WAYLAND_DISPLAY` reaches the process we start. Its window can still open on the host:

- **A running instance takes over** (D-Bus or a socket). On this machine `xdg-terminal-exec` gives
  `ghostty --gtk-single-instance=true`; Chromium, Chrome, Nautilus, Telegram and others do likewise, and
  Omarchy's web app scripts hand a URL to a running browser.
- **systemd user services** (`systemd-run --user` without `--scope`, `uwsm-app`) get the manager's
  environment, not ours; `omarchy-launch-browser` does this.
- The first two are met for terminals, browsers and services (`src/inside.blood`, blood's README "Started inside,
  opens inside"). A D-Bus session of our own would cost the keyring, notifications and portals: not done.

## xdg-activation (a later step)

The compositor is ours, so: make a random token in `start`, keep token to entry, add `XDG_ACTIVATION_TOKEN`
and `DESKTOP_STARTUP_ID` to that start's environment, and serve `xdg_activation_v1`; `activate(token,
surface)` then names the window's entry and may give it focus. It survives wrappers that lose the PID, not
a running instance that was never given the token.

## Left out, or read differently from the specification

- `DBusActivatable` is ignored: `Exec` is run. An entry with no `Exec` is left out.
- An entry whose program is missing is left out, as GLib does (`--skipped` says which); a program that
  appears later without any change in the `applications` folders is noticed at the next start.
- Command lines that break the quoting rules are read as GLib would (`src/exec.blood`).
- `%f`/`%u` take what `command(i, targets)` is given; addresses are not turned into local files.
- Icons: PNG and SVG only; no `.icon` files. Size distance follows the meaning, not the pseudocode's typos.
- `LANGUAGE` is not read. Desktop files changed within the file system's time step of a read are missed.
- The hide list is Omarchy's, not freedesktop's.
- Started apps are in our cgroup, not a systemd scope of their own as under Omarchy's launcher.
- Two launchers at once would overwrite each other's history.

## Blood, gaps met

- `str` cannot cross the C ABI, and there is no `char **`: strings are copied into `calloc`ed memory;
  `std.ffi.CStr` wants an arena.
- `std.sys.Command` cannot close every descriptor or give a pollable handle, so `posix_spawnp` is declared
  here (`src/spawn.blood`); no `struct pollfd` needed, one `u64` does.
- `std.text.Char` has no `to_u32`: `c | 0u32`, and back with `std.text.Char(x)`.
- A closure that names `fails` cannot be written as a parameter type; `(a, b) =>` wants a return type
  (`a, b =>` does not).

## Not verified

No real app was started, so no real window: not Terminal=true through xdg-terminal-exec, the web apps, the
AppImages. Nothing ran against a compositor. Searches were judged on this machine only (`tools/searches.tsv`:
the first run had 14 of 17; initials of the written words and the generic name's weight were then added).
