#!/usr/bin/env bash
# The front layer in a hidden sway, driven by injected keys and pointer. Two parts, one after the other:
#   desk   the search over the desk: the window equal to the offscreen picture; its pixels the same while the
#          plane leans, turns and zooms; the pointer and the keys on it and beside it; scrolling; rest without
#          a frame; memory over 500 shows
#   term   with a terminal beside the desk: keys and clicks go to the layer where it is and to the terminal
#          where it is not, and come back to it
#   tools/front.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD

if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-build/front}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o build/pointer
  bad=0
  for p in desk term; do
    timeout 200 tools/headless.sh "$here/tools/front.sh" --part "$p" "$out" || bad=1
  done
  exit "$bad"
fi

part=$2 out=$3/$2
mkdir -p "$out"
rm -f "${out:?}"/*
failed=0
say() { echo "$part: $*"; }
fail() { say "FAILED: $*"; failed=1; }

frames() { grep -c '^frame' "$out/desk.log" || true; }
line() { grep "^$1" "$out/desk.log" | tail -1; }
has() { [[ "$(line "$1")" == *"$2"* ]]; }
# until no new frame for 0.3 s (10 s at most)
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
until_() {
  local what=$1
  shift
  # up to 20 s: the machine may be busy
  for _ in $(seq 200); do
    "$@" 2>/dev/null && return 0
    sleep 0.1
  done
  fail "$what: $(line front:) / $(line apps:)"
}
press() { wtype -s 150 -d 30 "$@"; settle; }
point() { echo "$*" >&3; sleep 0.07; }
click() { point "to $1 $2"; point down; point up; settle; }
# pixels that are not exactly the same, of two pictures or of the same rectangle (WxH+X+Y) of both
differ() {
  local crop=()
  [ -z "${3:-}" ] || crop=(-crop "$3" +repage)
  magick \( "$1" "${crop[@]}" \) \( "$2" "${crop[@]}" \) -alpha off -compose difference -composite -separate -evaluate-sequence max -threshold 0 -format '%[fx:round(mean*w*h)]' info:
}

extra=()
[ "$part" != term ] || extra=(--app "foot -o csd.preferred=none -o pad=0x0 -o font=monospace:size=12 -W 50x16 bash --norc")
build/desk --demo-sound --stats --front-demo "${extra[@]}" >"$out/desk.log" 2>&1 &
desk=$!
pointer=
# on every way out: the desk, the pointer and whatever the desk started, by process id
# shellcheck disable=SC2329  # through cleanup, by the trap
tree() {
  local p
  for p in $(pgrep -P "$1"); do
    echo "$p"
    tree "$p"
  done
}
# shellcheck disable=SC2329  # by the trap
cleanup() {
  local all
  all="$desk $pointer $(tree "$desk")"
  # shellcheck disable=SC2086  # the ids are words
  kill $all 2>/dev/null || true
  # shellcheck disable=SC2086
  wait "$desk" $pointer 2>/dev/null || true
  # shellcheck disable=SC2086
  kill -KILL $all 2>/dev/null || true
}
trap cleanup EXIT
mkfifo "$out/pointer.fifo"
build/pointer <"$out/pointer.fifo" &
pointer=$!
exec 3>"$out/pointer.fifo"
rm "$out/pointer.fifo"
until_ "the layer is up" has front: "t 1.0 "
until_ "twelve rows' icons are on the card" has front: " failed 0 "
settle
# the panel, and the part of it inside its round corners
IFS=, read -r px py pw ph <<<"$(line front: | sed 's/.* panel \([0-9,]*\) .*/\1/')"
inside="$((pw - 36))x$((ph - 36))+$((px + 18))+$((py + 18))"
field_x=$((px + 200)) field_y=$((py + 36))
row_x=$((px + 200))
row_y() { echo $((py + 68 + 48 * $1 + 23)); }

rest() {
  local a t
  settle
  a=$(frames) t=$(awk '{ print $14 + $15 }' "/proc/$desk/stat")
  sleep 1.5
  [ "$a" = "$(frames)" ] || fail "$1: frames at rest: $a -> $(frames)"
  t=$(($(awk '{ print $14 + $15 }' "/proc/$desk/stat") - t))
  [ "$t" -le 2 ] || fail "$1: $t ticks of processor time at rest"
}

case $part in
desk)
  point "to 100 1000"
  settle
  timeout 60 build/desk --demo-sound --front-demo --shot "$out/offscreen.png" >/dev/null
  grim "$out/shown.png"
  d=$(differ "$out/shown.png" "$out/offscreen.png")
  [ "$d" = 0 ] || fail "$d pixels differ from the offscreen picture"
  rest "shown"

  # the pointer on it, not on the plane
  point "to $row_x $(row_y 2)"
  settle
  has front: "hover front.row.2 " || fail "no hover on the third row: $(line front:)"
  has state: "hover none " || fail "the plane has the pointer too: $(line state:)"
  # keys: down, a page down, up; typing; the wheel
  press -k Down -k Down
  has front: "chosen 2 " || fail "Down: $(line front:)"
  press -k Next
  has front: "chosen 10 first 3 " || fail "Page Down: $(line front:)"
  press -k Up
  has front: "chosen 9 first 3 " || fail "Up: $(line front:)"
  press "abc q"
  has front: "query [abc q]" || fail "typing: $(line front:)"
  has state: "field [] " || fail "typing reached the plane: $(line state:)"
  kill -0 "$desk" || fail "q closed the program"
  press -M ctrl a -m ctrl -k BackSpace
  has front: "query []" || fail "erasing: $(line front:)"
  point wheel 3
  settle
  has front: "first 0 " || fail "wheel up: $(line front:)"
  point wheel -2
  settle
  has front: "first 2 " || fail "wheel down: $(line front:)"
  # the thumb dragged to the end
  bar_x=$((px + pw - 17))
  # from where it is, two of its four steps down
  point "to $bar_x $(($(row_y 0) + 90))"
  point down
  point "to $bar_x 900"
  point up
  settle
  has front: "first 4 " || fail "the thumb: $(line front:)"
  point "to $row_x $(row_y 1)"
  point wheel 9
  settle
  has front: "first 0 " || fail "wheel to the top: $(line front:)"

  # Ctrl+Esc: the keys go to the plane, and its own pixels stay while the plane moves under it (a press beside
  # it closes it: tools/search.sh)
  press -M ctrl -k Escape -m ctrl
  has front: "keys false " || fail "Ctrl+Esc did not give the keys away: $(line front:)"
  grim "$out/level.png"
  press -k space
  grim "$out/leaning.png"
  press e e
  grim "$out/turned.png"
  press o o
  grim "$out/zoomed.png"
  has state: " turn -30" || fail "not turned: $(line state:)"
  for p in leaning turned zoomed; do
    d=$(differ "$out/level.png" "$out/$p.png" "$inside")
    [ "$d" = 0 ] || fail "$p: $d pixels of the layer changed"
    d=$(differ "$out/level.png" "$out/$p.png")
    [ "$d" -gt 1000 ] || fail "$p: the plane did not move under it ($d pixels)"
  done
  rest "over the turned desk"
  press -M ctrl 0 -m ctrl

  # a click on a result takes it and the layer goes
  click "$row_x" "$(row_y 1)"
  until_ "a click takes the result" grep -q '^front: activated 1 Tidepool Editor' "$out/desk.log"
  until_ "and it goes" has front: "shown false t 0.0 "
  rest "hidden"
  grim "$out/hidden.png"
  timeout 60 build/desk --demo-sound --shot "$out/bare.png" >/dev/null
  d=$(differ "$out/hidden.png" "$out/bare.png")
  # the clicks left the plane's focus and view as they were
  [ "$d" = 0 ] || fail "gone, $d pixels differ from the plane alone"

  # '/' brings it, Esc sends it, Enter takes the chosen one
  press /
  has front: "shown true t 1.0 " || fail "/: $(line front:)"
  press -k Escape
  has front: "shown false t 0.0 " || fail "Esc: $(line front:)"
  press /
  press -k Down -k Return
  until_ "Enter takes the chosen one" grep -q '^front: activated' "$out/desk.log"
  settle

  # 500 shows, after some to fill what is filled once
  cycle() { local keys=(); for _ in $(seq "$1"); do keys+=(-s "$2" / -s "$2" -k Escape); done; wtype -s 100 "${keys[@]}"; settle; }
  rss() { awk '/^VmRSS/ { print $2 }' "/proc/$desk/status"; }
  cycle 30 40
  m0=$(rss) f0=$(frames)
  for _ in $(seq 10); do cycle 50 12; done
  m1=$(rss)
  has front: "shown false " || fail "after 500 shows: $(line front:)"
  say "500 shows: $(($(frames) - f0)) frames, resident $m0 -> $m1 kB, $(line front: | sed 's/.*\(builds [0-9]*\).*/\1/')"
  [ $((m1 - m0)) -lt 4096 ] || fail "memory grows with shows: $m0 -> $m1 kB"
  rest "after 500 shows"
  ;;
term)
  apps_has() { has apps: "$1"; }
  until_ "no app window" apps_has " | "
  settle
  win=$(line apps: | sed 's/^apps: keys [0-9]* | \([0-9]*\) .*/\1/')
  read -r x y <<<"$(line apps: | sed 's/.* seen //' | awk '{ x = 0; y = 0; for (i = 1; i <= 4; i++) { split($i, p, ","); x += p[1] / 4; y += p[2] / 4 } printf "%d %d", x, y }')"
  # a point of the terminal that the panel does not cover
  [ "$x" -gt $((px + pw + 20)) ] || x=$((px + pw + 60))
  grim "$out/both.png"
  click "$x" "$y"
  until_ "a click on the terminal gives it the keys" apps_has "keys $win "
  until_ "and the layer goes" has front: "shown false t 0.0 "
  press "echo hello >$out/hello.txt" -k Return
  until_ "the terminal is typed into" grep -qx hello "$out/hello.txt"
  grim "$out/typed.png"
  d=$(differ "$out/both.png" "$out/typed.png")
  [ "$d" -gt 50 ] || fail "the terminal's new text is not seen beside the layer ($d pixels)"

  # Super+Space brings it back over the terminal
  press -M logo -k space -m logo
  has front: "keys true " || fail "Super+Space over the terminal: $(line front:)"
  click "$field_x" "$field_y"
  has front: "keys true " || fail "a click on the layer: $(line front:)"
  apps_has "keys 0 " || fail "the terminal kept the keys: $(line apps:)"
  press "touch $out/wrong"
  [ ! -e "$out/wrong" ] || fail "keys for the layer reached the terminal"
  has front: "query [touch " || fail "the layer was not typed into: $(line front:)"
  # it goes, and the terminal has the keys again
  press -k Escape
  until_ "Esc gives the keys back" apps_has "keys $win "
  press "echo again >$out/again.txt" -k Return
  until_ "the terminal is typed into again" grep -qx again "$out/again.txt"
  # where the layer was, the pointer is the terminal's or the plane's
  has front: "shown false " || fail "still shown: $(line front:)"
  rest "hidden beside a terminal"
  ;;
esac
grep -i 'error\|panic' "$out/desk.log" | head -5 || true
kill -0 "$desk" 2>/dev/null || fail "the program ended: $(tail -5 "$out/desk.log")"
grep 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out/desk.log" && fail "validation messages"
[ "$failed" = 0 ] && say "ok"
exit "$failed"
