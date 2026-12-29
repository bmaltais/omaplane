#!/usr/bin/env bash
# The glowing cube in the window, in a hidden sway: started by the action, turned, moved, sized and reshaped
# with the pointer, paused, undone, stood still by reduced motion, sent out of view and closed; and that no
# frame is drawn while it rests. Pictures and logs go to OUT.
#   tools/things.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD

if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-build/things}")
  rm -rf "$out"
  mkdir -p "$out/data/applications" "$out/home"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  start=$SECONDS
  status=0
  timeout 100 tools/headless.sh "$here/tools/things.sh" --in "$out" || status=$?
  echo "things: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

out=$2
export HOME=$out/home XDG_CONFIG_HOME=$out/home/.config XDG_CACHE_HOME=$out/cache XDG_DATA_HOME=$out/data
failed=0
say() { echo "things: $*"; }
fail() { say "FAILED: $*"; failed=1; }
desk=
pointer=
stop() {
  [ -n "$desk" ] || return 0
  kill "$desk" 2>/dev/null || true
  wait "$desk" 2>/dev/null || true
  tools/end-shells.sh || true
  desk=
}
trap 'stop; kill $pointer 2>/dev/null || true' EXIT
mkfifo "$out/pointer.fifo"
"$out/pointer" <"$out/pointer.fifo" &
pointer=$!
exec 3>"$out/pointer.fifo"
rm "$out/pointer.fifo"

point() { echo "$*" >&3; sleep 0.07; }
# the wait before the first key: the program has to have taken the new keyboard
key() { wtype -s 150 -d 20 "$@"; sleep 0.15; }
frames() { grep -c '^frame' "$out/desk.log" || true; }
last() { grep "^$1:" "$out/desk.log" | tail -1; }
# frames drawn in half a second, after a moment to come to rest
drawn() {
  local a
  sleep "${1:-0.6}"
  a=$(frames)
  sleep 0.5
  echo $(($(frames) - a))
}
rests() { local n; n=$(drawn "${2:-}"); [ "$n" = 0 ] || fail "$1: $n frames in half a second while it should rest"; }
runs() { local n; n=$(drawn); [ "$n" -ge 15 ] || fail "$1: only $n frames in half a second"; }
until_() { # what, line, text it has
  for _ in $(seq 250); do
    [[ "$(last "$2") " == *"$3"* ]] && return 0
    sleep 0.1
  done
  fail "$1: $(last "$2")"
}
# a number of the things line: what follows the word $1
of() { last things | sed "s/.* $1 \([^ ]*\).*/\1/"; }
# where the cube is seen, as two whole numbers
seen() { of seen | tr , ' ' | sed 's/\.0//g'; }
at() { of at | sed 's/\.0//g'; }
drag() { # from x y, by dx dy
  point "to $1 $2"
  point down
  for i in 1 2 3 4 5 6; do point "to $(($1 + $3 * i / 6)) $(($2 + $4 * i / 6))"; done
  point up
}
run() {
  stop
  # nothing of the run before: the cubes are kept now
  rm -f "${XDG_STATE_HOME:?}/omaplane/plane"
  [ ! -f "$out/desk.log" ] || cat "$out/desk.log" >>"$out/earlier.log"
  : >"$out/desk.log"
  build/desk --demo-sound --stats --night "$@" >"$out/desk.log" 2>&1 &
  desk=$!
}

run --do 'thing.start cube'
until_ "starts" things "thing.1 at"
until_ "it is an app of the plane" plane "thing.1 running at="
grep -q 'app_id=omaplane.cube title=Glowing cube' "$out/desk.log" || fail "not listed with the apps: $(last plane)"
runs "turning"
was=$(of turned)
sleep 0.5
[ "$was" != "$(of turned)" ] || fail "it does not turn"
grim "$out/1-running.png"

# the p key, pointing at it, pauses: then nothing is drawn
read -r x y <<<"$(seen)"
point "to $x $y"
key p
until_ "p pauses" plane "thing.1 still"
rests "paused"

# a drag of its body turns it; the pointer is an open hand over it and a closed one while it is held
until_ "the hand over it" pointer grab
was=$(of turned)
unturned=$was
drag "$x" "$y" 70 20
grep -q '^pointer: grabbing' "$out/desk.log" || fail "the hand did not close: $(last pointer)"
until_ "drag turns" things "seen"
[ "$was" != "$(of turned)" ] || fail "a drag of the body did not turn it: $(last things)"
rests "after a drag, paused"

# a click takes the next shape
point "to $x $y"
point down
point up
until_ "a click: the ball" things "shape 1>1"
point down
point up
until_ "another: the ring" things "shape 2>2"
grim "$out/2-ring.png"

# the wheel sizes it
e=$(of edge)
point "wheel 2"
for _ in $(seq 30); do [ "$(of edge)" != "$e" ] && break; sleep 0.1; done
[ "${e%.*}" -lt "$(of edge | sed 's/\..*//')" ] || fail "the wheel did not make it larger: $e then $(of edge)"

# Shift and a drag of the body moves it; so does a drag from the ground beside it
was=$(at)
place0=$was
read -r x y <<<"$(seen)"
point "to $x $y"
wtype -M shift -s 900 -m shift &
shift_=$!
sleep 0.2
drag "$x" "$y" 150 90
wait "$shift_"
sleep 0.3
[ "$was" != "$(at)" ] || fail "Shift-drag did not move it: $(last things)"
was=$(at)
place1=$was
read -r x y <<<"$(seen)"
drag "$x" $((y + 68)) 60 -40
sleep 0.3
[ "$was" != "$(at)" ] || fail "a drag from the ground beside it did not move it: $(last things)"
grim "$out/3-moved.png"

# the shape chosen by hand stays when it goes on
key p
until_ "p resumes" plane "thing.1 running"
runs "resumed"
[ "$(of shape)" = "2>2" ] || fail "it left the chosen shape at once: $(last things)"

# undo takes back what was done, the last first: the resume, both moves, the size, both shapes, the turn, the pause
undo() { key -M ctrl z -m ctrl; }
stands() { # what, place
  for _ in $(seq 120); do
    [ "$(at)" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: $(last things)"
}
undo
until_ "undo pauses again" plane "thing.1 still"
undo
stands "the move by the ground undone" "$place1"
undo
stands "the move with Shift undone" "$place0"
undo
until_ "the size undone" things "edge $e "
undo
until_ "the second shape undone" things "shape 1>1"
undo
until_ "the first shape undone" things "shape 0>0"
undo
until_ "the turn undone" things "turned $unturned "
undo
until_ "the pause undone" plane "thing.1 running"
runs "running again by undo"

# reduced motion: it stands still, and no frames
key m
until_ "reduced motion" plane "thing.1 still"
rests "reduced motion"
grim "$out/4-reduced.png"
key m
until_ "motion again" plane "thing.1 running"
runs "motion again"

# the board has no things: no frames for it
key b
rests "on the board" 1.2
key b
until_ "back from the board" plane "thing.1 running"
runs "back from the board"

# out of view: nothing is drawn for it
for _ in 1 2; do drag 1700 900 -1500 -800; done
rests "out of view" 1.2
grim "$out/5-away.png"

# the view leans and the pointer lies on the plane: the cube goes on turning beside it
run --do 'thing.start cube'
until_ "starts again" things "thing.1 at"
key " "
sleep 0.8
read -r x y <<<"$(seen)"
point "to $x $y"
until_ "the lying hand" pointer "lying grab"
runs "turning under the lying pointer"
grim "$out/7-lying.png"
sleep 0.4
grim "$out/7-lying-later.png"
cmp -s "$out/7-lying.png" "$out/7-lying-later.png" && fail "the picture stood still under the lying pointer"

# app.go brings it back, app.move places it, app.close ends it
run --do 'thing.start cube' --do 'app.move thing.1 2600 300' --do 'app.go thing.1'
until_ "app.go goes to it" things "seen 960.0,540.0"
runs "gone to"
grep -q 'app.move thing.1 2600 300: done' "$out/desk.log" || fail "app.move: $(grep app.move "$out/desk.log")"
run --do 'thing.start cube' --do 'thing.start cube' --do 'app.close thing.1'
until_ "two, one closed" plane "thing.2"
[[ "$(last plane)" != *thing.1* ]] || fail "app.close left it: $(last plane)"
run --do 'thing.start cube' --do 'app.close thing.1'
until_ "closed" plane "zoom="
sleep 0.5
[[ "$(last plane)" != *thing.* ]] || fail "app.close left it: $(last plane)"
rests "closed"

# the search finds it as "Glowing cube", and Enter starts it
run
until_ "up" plane "zoom="
key /
key "glowing cube"
until_ "found" search "Glowing cube"
grim "$out/6-search.png"
key -k Return
until_ "started from the search" plane "title=Glowing cube"

grep -h 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out/earlier.log" "$out/desk.log" && fail "validation messages"
[ "$failed" = 0 ] && say "all passed"
exit "$failed"
