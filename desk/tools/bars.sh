#!/usr/bin/env bash
# A bar that comes after omaplane's window stays under it, as at login (../outside/src/hyprland.blood): the desk in
# a Hyprland of the check's own, itself a window of a hidden sway, with a bar started over it. The same Hyprland
# with the option as shipped shows the bar, so the check can fail. About 15 s. Needs Hyprland, quickshell, gcc.
#   tools/bars.sh
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  [ -x build/desk ] || tools/build.sh
  exec timeout 60 tools/headless.sh tools/bars.sh "$@"
fi
dir=$OMAPLANE_HEADLESS/bars
mkdir "$dir"
fail() {
  echo "bars: $1"
  exit 1
}
inner=
desk=
bar=
tidy() {
  # shellcheck disable=SC2086 # those not started: no word
  kill $bar $desk $inner 2>/dev/null || true
  wait 2>/dev/null || true
}
trap tidy EXIT

# Hyprland asks for xdg_wm_base 6 and sway has 5: asked for as 5, in this Hyprland alone
gcc -shared -fPIC -O1 -o "$dir/five.so" tools/five.c -lwayland-client
echo 'hl.config({ misc = { disable_hyprland_logo = true }, animations = { enabled = false } })' >"$dir/hypr.lua"
cat >"$dir/bar.qml" <<'Q'
import QtQuick
import Quickshell
import Quickshell.Wayland
PanelWindow {
  anchors { top: true; left: true; right: true }
  implicitHeight: 40
  color: "red"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.namespace: "late-bar"
}
Q
LD_PRELOAD=$dir/five.so Hyprland -c "$dir/hypr.lua" >"$dir/hypr.log" 2>&1 &
inner=$!
for _ in $(seq 100); do
  lock=$(find "$XDG_RUNTIME_DIR/hypr" -name hyprland.lock 2>/dev/null | head -1 || true)
  [ -n "$lock" ] && [[ $(hyprctl -i 0 monitors 2>/dev/null) == *Monitor* ]] && break
  kill -0 "$inner" 2>/dev/null || fail "Hyprland did not start: $(grep -v '^ ' "$dir/hypr.log" | tail -5)"
  sleep 0.1
done
[ -n "${lock:-}" ] || fail "Hyprland did not start"
HYPRLAND_INSTANCE_SIGNATURE=$(basename "$(dirname "$lock")")
WAYLAND_DISPLAY=$(sed -n 2p "$lock")
export HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY

# the bar's opacity as Hyprland draws it, 0 or 1, once it is there
late_bar() {
  local seen
  quickshell -p "$dir/bar.qml" >"$dir/bar.log" 2>&1 &
  bar=$!
  for _ in $(seq 100); do
    seen=$(hyprctl layers | sed -n 's/.* a: \([0-9.]*\), namespace: late-bar.*/\1/p')
    [ -n "$seen" ] && break
    sleep 0.1
  done
  sleep 0.5
  seen=$(hyprctl layers | sed -n 's/.* a: \([0-9.]*\), namespace: late-bar.*/\1/p')
  kill "$bar"
  wait "$bar" 2>/dev/null || true
  bar=
  echo "${seen:-none}"
}

full() { [[ $(hyprctl clients) == *'fullscreen: 2'* ]]; }
build/desk --demo-sound >"$dir/desk.log" 2>&1 &
desk=$!
for _ in $(seq 100); do
  full && break
  sleep 0.1
done
full || fail "no full screen window: $(tail -5 "$dir/desk.log")"
seen=$(late_bar)
[ "$seen" = 0 ] || fail "a bar that came later is over the desk (opacity $seen)"
hyprctl eval 'hl.config({ layers = { allow_new_top_layers_over_existing_fullscreen = true } })' >/dev/null
seen=$(late_bar)
[ "$seen" = 1 ] || fail "the check cannot tell: the bar is not seen with the option as shipped (opacity $seen)"
echo "bars: ok"
