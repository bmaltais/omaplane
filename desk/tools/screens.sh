#!/usr/bin/env bash
# The window layer with several screens, in a hidden sway with three: a window on each, closed with its screen and
# opened again with it, and the pointer from one to the next with the button held. About 20 s a run: one without
# the graphics card, one with a card drawing all the windows (a target each).
#   tools/screens.sh [LOG]
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  [ -x build/desk ] || tools/build.sh
  SCREENS_OUT=$(fresh_out screens)
  export SCREENS_OUT
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$SCREENS_OUT/pointer"
  timeout 60 tools/headless.sh tools/screens.sh "$@"
  OMAPLANE_DEMO_CARD=1 timeout 60 tools/headless.sh tools/screens.sh "${1:-$SCREENS_OUT/log}.card"
  exit
fi
log=${1:-$SCREENS_OUT/log}
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK
swaymsg -q create_output
swaymsg -q create_output
build/desk --windows-demo >"$log" 2>&1 &
desk=$!
trap 'kill "$desk" 2>/dev/null || true' EXIT
sleep 3
swaymsg -q output HEADLESS-2 disable
sleep 1.5
swaymsg -q output HEADLESS-2 enable
sleep 1.5
swaymsg -q output HEADLESS-1 pos 0 0 || true
swaymsg -q output HEADLESS-2 pos 1920 0 || true
swaymsg -q output HEADLESS-3 pos 3840 0 || true
sleep 1
echo "--- the pointer" >>"$log"
# its 1920 wide range covers all three screens: a third of the place in the whole
printf 'to 320 540\nsleep 300\ndown\nsleep 300\nto 960 540\nsleep 300\nto 960 180\nsleep 300\nup\nsleep 300\nto 1600 540\n' | "$SCREENS_OUT/pointer"
echo "--- the pointer done" >>"$log"
wait "$desk"
trap - EXIT
cat "$log"
failed=0
expect() { grep -q -- "$1" "$log" || { echo "screens: not said: $1"; failed=1; }; }
for n in 1 2 3; do expect "opened on HEADLESS-$n\$"; done
expect 'closed: HEADLESS-2 is gone'
[ "$(grep -c 'opened on HEADLESS-2$' "$log")" = 2 ] || { echo "screens: HEADLESS-2 not opened again"; failed=1; }
[ "$(grep -c 'size 1920x1080' "$log")" -ge 4 ] || { echo "screens: windows not full screen"; failed=1; }
expect '^down: window'
expect '^up: window'
if [ -n "${OMAPLANE_DEMO_CARD:-}" ]; then
  expect '^window . is target [1-9]'
  grep -q 'is target 0' "$log" && { echo "screens: a window without a target"; failed=1; }
  expect ' 0 failed'
  # the covered window, pushed all the while, holds up none of the others (a wide limit: the machine is shared)
  others=$(grep '^frames in second 15:' "$log" | grep -o '[0-9]*([A-Z0-9-]*)=[0-9]*' | sed 1d)
  [ "$(echo "$others" | awk -F= '$2 >= 10' | wc -l)" = 3 ] || { echo "screens: held up: $others"; failed=1; }
fi
[ "$failed" = 0 ] && echo "screens: ok${OMAPLANE_DEMO_CARD:+ with the card}"
exit "$failed"
