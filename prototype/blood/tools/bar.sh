#!/usr/bin/env bash
# The title bar in the window, in a hidden sway: a drag by the bar, a double click there and back (straight,
# and from a leaning, turned view), and the close key. Pictures and the log go to OUT.
#   tools/bar.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD

if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-build/bar}")
  rm -rf "$out"
  mkdir -p "$out/data/applications" "$out/home"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  printf '[Desktop Entry]\nType=Application\nName=Terminal\nExec=foot -o pad=0x0 -W 60x20 bash --norc\n' >"$out/data/applications/test-term.desktop"
  status=0
  timeout 90 tools/headless.sh "$here/tools/bar.sh" --in "$out" || status=$?
  echo "bar: pictures in $out"
  exit "$status"
fi

out=$2
export HOME=$out/home XDG_CONFIG_HOME=$out/home/.config XDG_CACHE_HOME=$out/cache XDG_DATA_HOME=$out/data
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK
failed=0
say() { echo "bar: $*"; }
fail() { say "FAILED: $*"; failed=1; }
desk=
pointer=
# ends the program and every app it started, each the leader of a group of its own: a program that is killed
# does not end them itself
stop() {
  [ -n "$desk" ] || return 0
  local kids k
  kids=$(pgrep -P "$desk" || true)
  kill "$desk" 2>/dev/null || true
  wait "$desk" 2>/dev/null || true
  for k in $kids; do kill -- "-$k" 2>/dev/null || true; done
  desk=
}
trap 'stop; kill $pointer 2>/dev/null || true' EXIT
mkfifo "$out/pointer.fifo"
"$out/pointer" <"$out/pointer.fifo" &
pointer=$!
exec 3>"$out/pointer.fifo"
rm "$out/pointer.fifo"

point() { echo "$*" >&3; sleep 0.07; }
plane() { grep '^plane' "$out/desk.log" | tail -1; }
frames() { grep -c '^frame' "$out/desk.log" || true; }
settle() {
  local a b
  sleep 0.15
  a=$(frames)
  for _ in $(seq 33); do
    sleep 0.3
    b=$(frames)
    [ "$a" != "$b" ] || return 0
    a=$b
  done
  fail "never settled"
}
until_() { # what, text the plane line has
  for _ in $(seq 100); do
    [[ "$(plane) " == *"$2"* ]] && return 0
    sleep 0.1
  done
  fail "$1: $(plane)"
}
run() {
  stop
  : >"$out/desk.log"
  build/desk --stats --app-wait 2 "$@" >"$out/desk.log" 2>&1 &
  desk=$!
}
of() { plane | sed "s/.*| $1 [a-z]* at=\(-*[0-9]*\),\(-*[0-9]*\) size=\([0-9]*\)x\([0-9]*\) .*/\\$2/"; }
middle() { plane | sed 's/.* middle=\([^ ]*\) .*/\1/'; }
# a point of the screen for a point of the plane, straight at zoom 1
at() {
  local m
  m=$(middle)
  echo "$(($1 - ${m%,*} + 960)) $(($2 - ${m#*,} + 540))"
}
click() { point "to $1 $2"; point down; point up; }
state() { echo "$(of slab.1 1),$(of slab.1 2) $(of slab.1 3)x$(of slab.1 4) middle=$(middle)"; }

run --do 'app.start test-term' --do 'app.go slab.1'
until_ "a terminal" "slab.1 running"
settle
grim "$out/straight.png"
x=$(of slab.1 1) y=$(of slab.1 2) w=$(of slab.1 3)

# a drag by the bar moves the app by as much
read -r sx sy <<<"$(at $((x + 100)) $((y - 20)))"
point "to $sx $sy"
point down
point "to $((sx + 30)) $((sy - 40))"
point "to $((sx + 60)) $((sy - 80))"
point up
settle
[ "$(of slab.1 1),$(of slab.1 2)" = "$((x + 60)),$((y - 80))" ] || fail "dragged to $(state), from $x,$y by +60,-80"
x=$(of slab.1 1) y=$(of slab.1 2)

# double click: it fills the view; again: all as before
double() { click "$1" "$2"; point down; point up; }
before=$(state)
sleep 0.5
read -r sx sy <<<"$(at $((x + 100)) $((y - 20)))"
double "$sx" "$sy"
until_ "large" " large=slab.1 "
until_ "the app as large as the view" "size=1888x1026 "
settle
grim "$out/large.png"
sleep 0.5
double 200 18
settle
[[ "$(plane)" != *"large="* ]] || fail "still large: $(plane)"
[ "$(state)" = "$before" ] || fail "put back: $(state), was $before"
grim "$out/back.png"

# from a leaning, turned view: the view comes back as it was
view() { plane | sed 's/.* \(tilt=[^ ]* turn=[^ ]* zoom=[^ ]*\).*/\1/'; }
wtype -s 100 -M ctrl -k Escape -m ctrl
wtype -s 200 -k space -s 800 -k e
settle
before="$(state) $(view)"
[[ "$before" != *"tilt=0.0 "* && "$before" != *"turn=0.0 "* ]] || fail "not leaning and turned: $before"
grim "$out/leaning.png"
# where the view sees a point of the bar
read -r sx sy <<<"$(python3 tools/seen.py "$(grep '^apps' "$out/desk.log" | tail -1)" 1 100 -20 | tr ',' ' ')"
sleep 0.5
double "${sx%.*}" "${sy%.*}"
until_ "large from a leaning view" " large=slab.1 "
until_ "straight on it" "tilt=0.0 turn=0.0 zoom=1.0 "
settle
sleep 0.5
double 200 18
settle
[ "$(state) $(view)" = "$before" ] || fail "put back: $(state) $(view), was $before"

# the close key asks the app to close
run --do 'app.start test-term' --do 'app.go slab.1'
until_ "a terminal" "slab.1 running"
settle
x=$(of slab.1 1) y=$(of slab.1 2) w=$(of slab.1 3)
read -r sx sy <<<"$(at $((x + w - 12)) $((y - 20)))"
point "to $sx $sy"
settle
grim "$out/close-hover.png"
point down
point up
settle
[[ "$(plane)" != *"slab.1 "*"size="* ]] || fail "the close key did not close it: $(plane)"
[ "$failed" = 0 ] && say ok
exit "$failed"
