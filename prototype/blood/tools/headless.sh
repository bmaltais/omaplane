#!/usr/bin/env bash
# Runs a command inside its own headless sway, so that nothing can reach the real screen, pointer or
# session bus. From ../values/tools/headless.sh, with a marker that tools which inject input insist on.
#   tools/headless.sh COMMAND...
set -euo pipefail
dir=$(mktemp -d "${TMPDIR:-/tmp}/desk-sway.XXXXXX")
chmod 700 "$dir"
printf 'xwayland disable\ndefault_border none\noutput * resolution %s\n' "${LOOK_OUTPUT:-1920x1080}" >"$dir/config"
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY SWAYSOCK HYPRLAND_INSTANCE_SIGNATURE
export XDG_RUNTIME_DIR="$dir" DBUS_SESSION_BUS_ADDRESS=disabled:
# shellcheck source=../../host/tools/sweep.sh
source "$(dirname "$0")/../../host/tools/sweep.sh"
# what is remembered of started apps stays in here
export XDG_STATE_HOME="$dir/state"
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 sway --unsupported-gpu -c "$dir/config" >"$dir/sway.log" 2>&1 &
sway=$!
# whatever the command started ends with it, also the apps of a desk that was killed
# (sway itself by its number: it has a capability, so what it was given cannot be read)
trap 'sweep "$dir"; kill "$sway" 2>/dev/null || true; wait "$sway" 2>/dev/null || true; rm -rf "$dir"' EXIT
for _ in $(seq 200); do
  sock=$(find "$dir" -maxdepth 1 -type s -name 'wayland-*' | head -1)
  [ -n "$sock" ] && break
  sleep 0.1
done
[ -n "${sock:-}" ] || { cat "$dir/sway.log"; exit 1; }
# A keyboard that stays: each wtype plugs in its own, and a first one that came while a program was busy starting
# lost its key (8 of 8 times). It only waits; its key is never pressed.
WAYLAND_DISPLAY=$(basename "$sock") wtype -s 3600000 -k Shift_L &
keyboard=$!
trap 'kill "$keyboard" "$sway" 2>/dev/null || true; wait "$sway" 2>/dev/null || true; rm -rf "$dir"' EXIT
OMAPLANE_HEADLESS=$dir WAYLAND_DISPLAY=$(basename "$sock") "$@"
