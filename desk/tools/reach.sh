#!/usr/bin/env bash
# What a view does not show still reaches into it: two screens side by side on the plane, a shadow and then a lamp's
# light coming in from outside the second one. It must draw when they change, and `--check-views` says if a view
# keeps a stale picture. The third screen is far off and must draw nothing. About 35 s.
#   tools/reach.sh
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  [ -x build/desk ] || tools/build.sh
  mkdir -p build/reach
  rm -f build/reach/*
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o build/reach/pointer
  exec timeout 90 tools/headless.sh tools/reach.sh
fi
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK
swaymsg -q create_output
swaymsg -q create_output
desk=
pointer=
trap 'kill $desk $pointer 2>/dev/null || true' EXIT
failed=0
fail() { echo "reach: $1"; failed=1; }
mkfifo "$OMAPLANE_HEADLESS/pointer.fifo"
build/reach/pointer <"$OMAPLANE_HEADLESS/pointer.fifo" &
pointer=$!
exec 3>"$OMAPLANE_HEADLESS/pointer.fifo"
point() { echo "$*" >&3; sleep 0.07; }
# the views' windows in the order of their screens, and the pictures of one
windows() { grep -o 'of window [0-9]*$' "$log" | sort -u | grep -o '[0-9]*$' | sort -n | tr '\n' ' '; }
of() { grep -c "of window $1\$" "$log" || true; }
shot() { timeout 10 grim -o HEADLESS-2 "build/reach/$1.png"; }
# pixels of two pictures that differ by more than a grey level or two
differ() { magick "build/reach/$1.png" "build/reach/$2.png" -alpha off -compose difference -composite -separate -evaluate-sequence max -threshold 1% -format '%[fx:round(mean*w*h)]' info:; }
# a desk with the cube's middle at x $1 and half size $2, the first screen looking at it and the second from $3
start() {
  [ -z "$desk" ] || { kill "$desk" 2>/dev/null || true; wait "$desk" 2>/dev/null || true; }
  log=build/reach/$4.log
  mkdir -p "$XDG_STATE_HOME/omaplane"
  cat >"$XDG_STATE_HOME/omaplane/plane" <<PLANE
thing.2 app omaplane.cube id 2 open true floats false lifted false x $1 y 500 half $2
@screen HEADLESS-1 x -400 y 500 tilt 0.0 zoom 1.0 turn 0.0
@screen HEADLESS-2 x $3 y 500 tilt 0.0 zoom 1.0 turn 0.0
@screen HEADLESS-3 x 11000 y 500 tilt 0.0 zoom 1.0 turn 0.0
PLANE
  build/desk --demo-sound --stats --check-views --change app.screens=1 "${@:5}" >"$log" 2>&1 &
  desk=$!
  sleep 5
  read -r -a w <<<"$(windows)"
  [ "${#w[@]}" = 3 ] || fail "$4: not three views: ${w[*]}"
}
# the second screen looks from 540 to 2460 (all on the ground, which the desk lays round its home); the cube's body
# ends 40 px left of that, so only its shadow, cast to the right, is in it
start 300 200 1500 shadow
a=$(of "${w[1]}") far=$(of "${w[2]}")
shot shadow-1
sleep 1.3
shot shadow-2
[ "$(of "${w[1]}")" -gt "$a" ] || fail "shadow: the view it falls into drew nothing as the cube turned"
[ "$(of "${w[2]}")" = "$far" ] || fail "shadow: a view far off drew $(($(of "${w[2]}") - far)) pictures"
moved=$(differ shadow-1 shadow-2)
[ "$moved" -gt 100 ] || fail "shadow: nothing of it moves in the view it falls into ($moved pixels)"
echo "reach: shadow, $moved pixels changed"
# at night, the cube standing still 40 px left of the second view, its light reaching 440 px: dragged away in the
# first view, the light goes from the second
start 400 100 1500 lamp --change app.night=1 --change cube.paused=1
a=$(of "${w[1]}") far=$(of "${w[2]}")
shot lamp-1
# the first screen looks from -1360: the cube is 1760 px from its left edge
point "to $((1760 / 3)) 500"
point down
for x in 1500 1200 900 600; do point "to $((x / 3)) 500"; sleep 0.1; done
point up
sleep 1
shot lamp-2
[ "$(of "${w[1]}")" -gt "$a" ] || fail "lamp: the view it lit drew nothing as it was taken away"
[ "$(of "${w[2]}")" = "$far" ] || fail "lamp: a view far off drew $(($(of "${w[2]}") - far)) pictures"
went=$(differ lamp-1 lamp-2)
[ "$went" -gt 1000 ] || fail "lamp: its light was not in the view ($went pixels changed)"
echo "reach: lamp, $went pixels changed"
# an app on its way comes into every dock, also that of the view far off, and what becomes of it is seen there too
mkdir -p "$XDG_DATA_HOME/applications"
printf '[Desktop Entry]\nType=Application\nName=Slowcoach\nExec=sleep 2\n' >"$XDG_DATA_HOME/applications/slowcoach.desktop"
start 300 100 1500 coming --change cube.paused=1
# the keys of a view's dock
keys_of() { local line; line=$(grep "^$1\.dock: " "$log" | tail -1); echo "[${line#*\[}"; }
wtype -s 300 -d 15 /slowcoach -s 500 -k Return
for _ in $(seq 30); do
  [[ "$(keys_of "${w[2]}")" != *Slowcoach* ]] || break
  sleep 0.1
done
[[ "$(keys_of "${w[2]}")" == *Slowcoach* ]] || fail "coming: the dock far off has no key for it: $(keys_of "${w[2]}")"
sleep 4
[ "$(keys_of "${w[0]}")" = "$(keys_of "${w[2]}")" ] || fail "coming: the docks differ: $(keys_of "${w[0]}") and $(keys_of "${w[2]}")"
[ "$failed" = 1 ] || echo "reach: an app on its way is in the dock far off, and the docks agree"
kill "$desk" "$pointer" 2>/dev/null || true
wait "$desk" 2>/dev/null || true
trap - EXIT
! grep -h -m 3 -i -E 'views differ|panic' build/reach/*.log || fail "a view shows a stale picture"
[ "$failed" = 0 ] && echo "reach: ok"
exit "$failed"
