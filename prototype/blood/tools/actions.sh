#!/usr/bin/env bash
# The actions in the window, in a hidden sway: apps started by desktop id (made-up entries), one that never
# shows a window and one that ends at once, closing, going to an app and back, and a window of another size
# beside a terminal. Pictures and logs go to OUT.
#   tools/actions.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD

if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-build/actions}")
  rm -rf "$out"
  mkdir -p "$out/data/applications" "$out/home"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  entry() { printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\n' "$2" "$3" >"$out/data/applications/$1.desktop"; }
  entry test-term Terminal 'foot -o csd.preferred=none -o pad=0x0 -W 60x20 bash --norc'
  entry test-silent Silent 'sleep 60'
  entry test-gone Gone 'true'
  start=$SECONDS
  status=0
  timeout 100 tools/headless.sh "$here/tools/actions.sh" --in "$out" || status=$?
  echo "actions: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

out=$2
export HOME=$out/home XDG_CONFIG_HOME=$out/home/.config XDG_CACHE_HOME=$out/cache XDG_DATA_HOME=$out/data
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK
failed=0
say() { echo "actions: $*"; }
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
plane() { grep '^plane' "$out/desk.log" | tail -1; }
frames() { grep -c '^frame' "$out/desk.log" || true; }
settle() {
  local a b
  sleep 0.15
  a=$(frames)
  for _ in $(seq 300); do
    sleep 0.3
    b=$(frames)
    [ "$a" != "$b" ] || return 0
    a=$b
  done
  fail "never settled"
}
until_() { # what, text the plane line has
  for _ in $(seq 300); do
    [[ "$(plane) " == *"$2"* ]] && return 0
    sleep 0.1
  done
  fail "$1: $(plane)"
}
run() {
  stop
  : >"$out/desk.log"
  build/desk --demo-sound --stats --app-wait 2 "$@" >"$out/desk.log" 2>&1 &
  desk=$!
}
# field 1..4 (x, y, width, height) of slab $1
of() { plane | sed "s/.*| $1 [a-z]* at=\(-*[0-9]*\),\(-*[0-9]*\) size=\([0-9]*\)x\([0-9]*\) .*/\\$2/"; }
middle() { plane | sed 's/.* middle=\([^ ]*\) .*/\1/'; }
# where on a 1920x1080 window, straight at zoom 1, the middle of slab $1 is
screen() {
  local m
  m=$(middle)
  echo "$(($(of "$1" 1) + $(of "$1" 3) / 2 - ${m%,*} + 960)) $(($(of "$1" 2) + $(of "$1" 4) / 2 - ${m#*,} + 540))"
}
# no two slabs, and no slab and the desk, lie on each other
apart() {
  local boxes n
  boxes="660 370 600 430
$(plane | grep -o 'at=[-0-9,]* size=[0-9x]*' | sed 's/at=\([-0-9]*\),\([-0-9]*\) size=\([0-9]*\)x\([0-9]*\)/\1 \2 \3 \4/' | awk '{ print $1 - 16, $2 - 38, $3 + 32, $4 + 54 }')"
  n=$(awk '{ x[NR] = $1; y[NR] = $2; w[NR] = $3; h[NR] = $4 }
    END { for (i = 1; i <= NR; i++) for (j = i + 1; j <= NR; j++)
      if (x[i] < x[j] + w[j] && x[j] < x[i] + w[i] && y[i] < y[j] + h[j] && y[j] < y[i] + h[i]) n++; print n + 0 }' <<<"$boxes")
  [ "$n" = 0 ] || fail "$1: $n overlaps: $(plane)"
}

# two real starts by desktop id, one that stays silent, one that ends
run --do 'app.start test-term' --do 'app.start test-term' --do 'app.start test-silent' --do 'app.start test-gone' \
  --do 'app.start no-such.desktop'
until_ "two terminals run" "slab.2 running"
until_ "the silent app says so" "slab.3 silent"
until_ "the ended app says so" "slab.4 ended"
settle
apart "after four starts"
grep -q "there is no app and no program called 'no-such.desktop'" "$out/desk.log" || fail "no refusal for an unknown app"
grim "$out/starts.png"

# close: a click on the silent slab gives it the keys, Ctrl+W closes it
run --do 'app.start test-silent'
until_ "a silent app" "slab.1 silent"
settle
read -r x y <<<"$(screen slab.1)"
point "to $x $y"
point down
point up
settle
[[ "$(plane)" == *"focus=slab.1 "* ]] || fail "a click did not focus the empty slab: $(plane)"
grim "$out/silent.png"
child=$(pgrep -P "$desk" sleep || true)
wtype -s 150 -M ctrl w -m ctrl
settle
[[ "$(plane)" == *"slab.1"* ]] && fail "Ctrl+W did not close it: $(plane)"
sleep 0.3
[ -n "$child" ] && [ "$(ps -o stat= -p "$child" | cut -c1)" != Z ] && [ -n "$(ps -o stat= -p "$child")" ] &&
  fail "the closed app's process goes on"

# to an app and back
run --do 'app.start test-term' --do 'app.go slab.1'
until_ "gone to it" "keys=slab.1 "
until_ "running" "slab.1 running"
settle
want="$(($(of slab.1 1) + $(of slab.1 3) / 2)),$(($(of slab.1 2) + $(of slab.1 4) / 2 - 11))"
[ "$(middle)" = "$want" ] || fail "going to it looks at $(middle), its middle is $want"
[[ "$(plane)" == *"tilt=0.0 turn=0.0 zoom=1.0 "* ]] || fail "not straight at zoom 1: $(plane)"
wtype -s 300 -d 15 "echo there >$out/typed.txt" -k Return
for _ in $(seq 50); do [ -s "$out/typed.txt" ] && break; sleep 0.1; done
grep -qx there "$out/typed.txt" 2>/dev/null || fail "the app gone to did not get the keys"
settle
grim "$out/gone-to.png"
# as close as shows all of it, its size kept; again: back
size="$(of slab.1 3)x$(of slab.1 4)"
fits=$(awk -v w="$(of slab.1 3)" -v h="$(of slab.1 4)" 'BEGIN { a = 1920 / (w + 32); b = 1080 / (h + 54); printf "%.3f", a < b ? a : b }')
near() { awk -v a="$(plane | grep -o ' zoom=[0-9.]*' | cut -d= -f2)" -v b="$1" 'BEGIN { exit !(a - b < 0.002 && b - a < 0.002) }'; }
middle_click() { # on the bar, as it is seen at zoom $1
  point "to 960 $(awk -v h="$(of slab.1 4)" -v z="$1" 'BEGIN { print int(540 - (h + 54) / 2 * z + 19 * z) }')"
  swaymsg -q seat seat0 cursor press button2
  swaymsg -q seat seat0 cursor release button2
  settle
}
middle_click 1
near "$fits" || fail "it does not fit the view: $(plane), wanted zoom $fits"
[ "$(of slab.1 3)x$(of slab.1 4)" = "$size" ] || fail "fitting changed its size: $(plane), was $size"
grim "$out/fitted.png"
middle_click "$fits"
near 1 || fail "a second time does not go back: $(plane)"
run --do 'app.start test-term' --do 'app.go slab.1' --do 'view.back'
until_ "running" "slab.1 running"
settle
[[ "$(plane)" == *" keys= "* ]] || fail "view.back kept the keys: $(plane)"
# the view before going: the desk with the slab that was still starting, 720 wide, beside it
[ "$(middle)" = "1360,540" ] || fail "view.back looks at $(middle), was 1360,540"

# another size: things stay where they are on the plane, only the view changes
places() { plane | grep -o '| slab[^|]* size=[0-9x]*'; }
was=$(places) mid=$(middle)
swaymsg -q '[app_id=omaplane]' fullscreen disable, floating enable, resize set 1280 720
settle
[ "$(places)" = "$was" ] || fail "a smaller window moved a slab: $(places), was $was"
[ "$(middle)" = "$mid" ] || fail "a smaller window looks elsewhere: $(middle), was $mid"
apart "a smaller window"
grim "$out/small.png"
wtype -s 150 f
settle
[ "$(places)" = "$was" ] && [ "$(middle)" = "$mid" ] || fail "F: $(places) middle $(middle)"
apart "after F"
grim "$out/full.png"

# the wheel: over bare ground it zooms about the pointer, over an app it scrolls, over a dial it turns
state() { grep '^state' "$out/desk.log" | tail -1; }
swaymsg -q '[app_id=omaplane]' fullscreen enable
run --do 'app.start test-term'
until_ "a terminal" "slab.1 running"
settle
view() { state | sed 's/.* zoom \([^ ]*\) pan \([^ ]*\) .*/\1 \2/'; }
dials() { state | sed 's/.* volume \([^ ]*\) .*/\1/'; }
home=$(view) vol=$(dials)
point "to 300 900"
point "wheel 2"
settle
read -r z pan <<<"$(view)"
[[ "$z" == 1.21* ]] || fail "the wheel over ground: zoom $z"
# the point of the plane at 300,900 is where it was: middle + (pointer - window's middle) / zoom
read -r hz hpan <<<"$home"
awk -v z="$z" -v p="$pan" -v h="$hpan" -v hz="$hz" 'BEGIN { split(p, a, ","); split(h, b, ",");
  dx = (a[1] + (300 - 960) / z) - (b[1] + (300 - 960) / hz); dy = (a[2] + (900 - 540) / z) - (b[2] + (900 - 540) / hz);
  exit !(dx * dx < 1 && dy * dy < 1) }' || fail "the ground under the pointer moved: $home -> $(view)"
point "wheel -2"
settle
[ "$(view)" = "$home" ] || fail "back out: $(view), was $home"
read -r x y <<<"$(screen slab.1)"
# the view is off the desk's middle by the first slab's framing
point "to $x $y"
point "wheel 2"
settle
[ "$(view)" = "$home" ] || fail "the wheel over an app moved the view: $(view)"
m=$(middle)
# the second dial's middle is at 879,404 on the plane
point "to $((879 - ${m%,*} + 960)) 404"
point "wheel 2"
settle
[ "$(view)" = "$home" ] || fail "the wheel over a dial moved the view: $(view)"
[ "$(dials)" != "$vol" ] || fail "the wheel over a dial did not turn it: $(dials)"

grep 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out/desk.log" && fail "validation messages"
stop
[ "$failed" = 0 ] && say ok
exit "$failed"
