#!/usr/bin/env bash
# Runs a command inside its own headless sway, so that nothing can reach the real screen or pointer.
#   tools/headless.sh COMMAND...
set -euo pipefail
dir=$(mktemp -d "${TMPDIR:-/tmp}/hs-sway.XXXXXX")
chmod 700 "$dir"
printf 'xwayland disable\ndefault_border none\ndefault_floating_border none\nfocus_follows_mouse no\noutput * resolution 1920x1080 position 0 0\noutput * bg #000000 solid_color\n%s\n' "${SWAY_EXTRA:-}" >"$dir/config"
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY SWAYSOCK HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS
export XDG_RUNTIME_DIR="$dir" SWAYSOCK="$dir/sway.sock"
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 sway --unsupported-gpu -c "$dir/config" >"$dir/sway.log" 2>&1 &
sway=$!
trap 'kill "$sway" 2>/dev/null || true; wait "$sway" 2>/dev/null || true; rm -rf "$dir"' EXIT
for _ in $(seq 50); do
  sock=$(find "$dir" -maxdepth 1 -type s -name 'wayland-*' | head -1)
  [ -n "$sock" ] && break
  sleep 0.1
done
[ -n "${sock:-}" ] || { cat "$dir/sway.log"; exit 1; }
HS_HEADLESS=$(basename "$sock")
export HS_HEADLESS
WAYLAND_DISPLAY=$HS_HEADLESS "$@"
