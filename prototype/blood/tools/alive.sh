#!/usr/bin/env bash
# The window in hidden sways, driven by injected keys and pointer. Five parts, each in its own sway, side by
# side:
#   looks    switched by their keys, each picture equal to the one drawn offscreen with the same keys; the
#            same switches repeated without the memory growing
#   pointer  a key pointed at, held and let go, a dial dragged and wheeled, meters while it plays, another
#            size, closed by the compositor
#   keys     Tab, Shift+Tab, arrows with and without Shift, a key held, Enter, Esc, M
#   view     Space, I, K, O, L, Ctrl+wheel, Esc, Ctrl+0, F, each at rest equal to its offscreen picture
#   hits     clicks, drags and pans with the view leaning and zoomed
# Each part also checks that no frame is drawn once things have settled. Pictures, logs and results go to OUT.
#   tools/alive.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD
parts=(looks pointer keys view hits)

if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-build/alive}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o build/pointer
  start=$SECONDS
  for p in "${parts[@]}"; do
    timeout 100 tools/headless.sh "$here/tools/alive.sh" --part "$p" "$out" >"$out/$p.out" 2>&1 &
    pids+=("$!")
  done
  bad=0
  for i in "${!parts[@]}"; do
    status=0
    wait "${pids[$i]}" || status=$?
    cat "$out/${parts[$i]}.out"
    [ "$status" = 0 ] || { echo "FAILED: part ${parts[$i]} exit $status"; bad=1; }
  done
  echo "alive: ${#parts[@]} parts in $((SECONDS - start)) s, pictures in $out"
  exit "$bad"
fi

part=$2 out=$3/$2
mkdir -p "$out"
failed=0
say() { echo "$part: $*"; }
fail() { say "FAILED: $*"; failed=1; }

frames() { grep -c '^frame' "$out/desk.log" || true; }
state() { grep '^state' "$out/desk.log" | tail -1; }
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
# presses keys one at a time (wtype's arguments) and waits until settled
press() { wtype -s 150 -d 30 "$@"; settle; }
# a command of the pointer's
point() { echo "$*" >&3; sleep 0.07; }
click() { point "to $1 $2"; point down; point up; settle; }
# what differs by more than 1 of 255 (or by more than $3), in pixels
apart() {
  magick "$1" "$2" -alpha off -compose difference -composite -separate -evaluate-sequence max -threshold "${3:-0.5%}" -format '%[fx:round(mean*w*h)]' info:
}
# the window is the picture drawn offscreen with these options
same() {
  local name=$1 d
  shift
  grim "$out/$name.png"
  build/desk "$@" --shot "$out/$name-offscreen.png" >/dev/null
  d=$(apart "$out/$name.png" "$out/$name-offscreen.png")
  [ "$d" = 0 ] || fail "$name: $d pixels differ from offscreen $*"
}
# the state line holds this
has() { [[ "$(state) " == *" $1 "* ]] || fail "expected '$1' in: $(state)"; }
# nothing is drawn when nothing moves
rest() {
  local a t
  settle
  a=$(frames) t=$(ticks)
  sleep "${1:-1}"
  [ "$a" = "$(frames)" ] || fail "frames at rest: $a -> $(frames)"
  [ $(($(ticks) - t)) -le 2 ] || fail "CPU at rest: $(($(ticks) - t)) ticks"
}
ticks() { awk '{ print $14 + $15 }' "/proc/$desk/stat"; }
rss() { awk '/^VmRSS/ { print $2 }' "/proc/$desk/status"; }
# where a thing is, with these view options
at() { local id=$1; shift; build/desk "$@" --where "$id"; }

build/desk --stats >"$out/desk.log" 2>&1 &
desk=$!
pointer=
trap 'kill "$desk" $pointer 2>/dev/null || true' EXIT
for _ in $(seq 100); do grep -q '^frame' "$out/desk.log" && break; sleep 0.1; done
mkfifo "$out/pointer.fifo"
build/pointer <"$out/pointer.fifo" &
pointer=$!
exec 3>"$out/pointer.fifo"
rm "$out/pointer.fifo"
point "to 1500 900"
settle

case $part in
looks)
  grim "$out/start.png"
  # switching in the window leaves nothing behind: each picture is the one a fresh start with those keys draws
  pressed=
  for k in 4 g v 2 3 a n; do
    press "$k"
    pressed+=$k
    same "keys-$pressed" --keys "$pressed"
  done
  press 1aaaaaaan
  [ "$(apart "$out/start.png" <(grim -))" = 0 ] || fail "back to the start by keys"
  # every look, each with every accent by day and by night, and both materials off and on
  cycle() {
    local set
    for set in 1 2 3 4; do wtype -s 150 -d 8 "${set}aaaaaaaanaaaaaaaangvgv"; done
    press 1
  }
  cycle
  m0=$(rss) f0=$(frames)
  cycle
  cycle
  m1=$(rss)
  say "switched $((2 * (4 * 22 + 1))) times more ($(($(frames) - f0)) frames): resident $m0 -> $m1 kB"
  [ $((m1 - m0)) -lt 2048 ] || fail "memory grows with switching"
  [ "$(apart "$out/start.png" <(grim -))" = 0 ] || fail "the repeats left something behind"
  rest 3
  ;;
pointer)
  rest
  read -r x y <<<"$(at desk.mute.0)"
  a=$(frames)
  point "to $x $y"
  settle
  n=$(($(frames) - a))
  say "a key pointed at rises in $n frames"
  [ "$n" -ge 3 ] && [ "$n" -le 20 ] || fail "pointed: $n frames"
  has "hover desk.mute.0"
  same pointed --hover desk.mute.0
  point "to $((x + 3)) $y"
  rest
  point down
  settle
  has "pressed desk.mute.0"
  same pressed --press desk.mute.0 --focus desk.mute.0
  # off the key it comes up again, back on it goes down
  point "to 1500 900"
  settle
  has "pressed none"
  point "to $x $y"
  settle
  has "pressed desk.mute.0"
  a=$(frames)
  point up
  settle
  say "let go, it settles in $(($(frames) - a)) frames"
  has "mute true,false,false,true"
  # interrupted: pressed and let go before it is down, then pointed away, it ends where it belongs
  point down
  point up
  point "to 1500 900"
  settle
  has "mute false,false,false,true"
  same interrupted --focus desk.mute.0
  # the second dial (Music, 45 %): take it on its right, carry it a quarter turn clockwise
  read -r x y <<<"$(at desk.dial.1)"
  point "to $((x + 18)) $y"
  point down
  point "to $((x + 13)) $((y + 12))"
  point "to $x $((y + 17))"
  point up
  point "to 1500 900"
  settle
  v=$(state | sed 's/.* volume [0-9]*,\([0-9]*\),.*/\1/')
  say "dial dragged from 45 to $v"
  [ "$v" -gt 70 ] && [ "$v" -le 80 ] || fail "drag: $v"
  point "to $x $y"
  point "wheel 3"
  point "wheel -1"
  settle
  has "volume 72,$((v + 2)),60,30"
  point "to 1500 900"
  rest
  # the meters move while it plays, and only then
  read -r x y <<<"$(at desk.key.1)"
  point "to $x $y"
  point down
  point up
  sleep 1
  a=$(frames)
  sleep 1
  n=$(($(frames) - a))
  say "playing: $n frames a second"
  [ "$n" -ge 10 ] && [ "$n" -le 40 ] || fail "meters: $n frames a second"
  point down
  point up
  point "to 1500 900"
  rest
  has "playing false"
  export SWAYSOCK
  SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
  a=$(frames)
  swaymsg -q output '*' resolution 1280x720
  sleep 0.5
  settle
  [ "$(frames)" -gt "$a" ] || fail "no frame at another size"
  grim "$out/resized.png"
  swaymsg -q '[app_id=desk-blood]' kill
  status=0
  timeout 10 tail --pid="$desk" -f /dev/null || status=timeout
  [ "$status" = timeout ] || { wait "$desk" || status=$?; }
  say "closed by the compositor: exit $status"
  [ "$status" = 0 ] || fail "close"
  ;;
keys)
  press -k Tab
  has "focus desk.dial.2"
  same tab --focus desk.dial.2
  press -M shift -k Tab -k Tab -m shift
  has "focus desk.dial.0"
  press -k Right
  has "volume 73,45,60,30"
  press -M shift -k Left -m shift
  has "volume 68,45,60,30"
  a=$(frames)
  press -P Right -s 1100 -p Right
  v=$(state | sed 's/.* volume \([0-9]*\),.*/\1/')
  say "an arrow held 1.1 s: $((v - 68)) steps"
  [ "$v" -ge 72 ] && [ "$v" -le 90 ] || fail "key repeat: 68 -> $v"
  rest
  for _ in 1 2 3 4 5 6 7; do wtype -s 100 -M shift -k Tab -m shift; done
  settle
  has "focus desk.mute.0"
  a=$(frames)
  press -k Return
  say "Enter mutes, moving for $(($(frames) - a)) frames"
  has "mute true,false,false,true"
  press -k Return
  has "mute false,false,false,true"
  press -k Tab -k Tab -k Tab -k Tab -k Tab
  has "focus desk.key.1"
  wtype -s 150 -k Return
  sleep 1
  has "playing true"
  press -k Return
  has "playing false"
  # reduced motion: a change is one picture
  press m
  has "reduced true"
  read -r x y <<<"$(at desk.mute.0)"
  a=$(frames)
  point "to $x $y"
  settle
  [ $(($(frames) - a)) = 1 ] || fail "reduced motion: $(($(frames) - a)) frames for pointing"
  press m
  press q
  timeout 5 tail --pid="$desk" -f /dev/null || fail "Q does not close"
  ;;
view)
  a=$(frames)
  press -k space
  say "Space leans in $(($(frames) - a)) frames"
  has "tilt 32.0 zoom 0.92"
  [ $(($(frames) - a)) -ge 10 ] || fail "the lean does not move"
  same leaning --tilt 32
  rest
  press -k space
  same straight
  press i
  press i
  same tilted --look 960,540,1 --tilt 10
  press -k Escape
  same escaped
  press o
  same zoomed-in --look 960,540,1.1
  press o o o
  press l l l l l
  has "zoom 0.9090909"
  press o
  has "zoom 1.0"
  same zoom-home
  point "to 960 540"
  point "to 961 540"
  wtype -s 100 -M ctrl -s 600 -m ctrl &
  held=$!
  sleep 0.3
  point "wheel 2"
  wait "$held"
  settle
  has "zoom 1.21"
  press -M ctrl -k Left -m ctrl
  has "pan 20.0,0.0"
  press -k space
  press -M ctrl -k 0 -m ctrl
  has "tilt 0.0 zoom 1.0 pan 0.0,0.0"
  point "to 1500 900"
  same home
  press 3
  press -M ctrl -k 0 -m ctrl
  same home-look
  press f
  has "fullscreen false"
  press f
  has "fullscreen true"
  rest 2
  ;;
hits)
  # leaning: the pointer finds what is drawn there
  press -k space
  read -r x y <<<"$(at desk.mute.1 --tilt 32)"
  click "$x" "$y"
  has "mute false,true,false,true"
  click "$x" "$y"
  has "mute false,false,false,true"
  read -r x y <<<"$(at desk.dial.0 --tilt 32)"
  point "to $((x + 16)) $y"
  point down
  point "to $((x + 11)) $((y + 9))"
  point "to $x $((y + 13))"
  point up
  settle
  v=$(state | sed 's/.* volume \([0-9]*\),.*/\1/')
  say "leaning, a dial dragged from 72 to $v"
  [ "$v" -gt 90 ] || fail "drag while leaning: $v"
  press -k space
  for zoom in 0.5 1.5; do
    # from 1: seven notches of 1.1 out are 0.51, four in 1.46; the numbers the window has are asked back
    if [ "$zoom" = 0.5 ]; then press lllllll; else press -M ctrl -k 0 -m ctrl; press oooo; fi
    z=$(state | sed 's/.* zoom \([0-9.]*\) .*/\1/')
    read -r x y <<<"$(at desk.mute.2 --look 960,540,"$z")"
    before=$(state | sed 's/.* mute \([a-z,]*\) .*/\1/')
    click "$x" "$y"
    after=$(state | sed 's/.* mute \([a-z,]*\) .*/\1/')
    say "at zoom $z a click: mute $before -> $after"
    [ "$before" != "$after" ] || fail "no hit at zoom $z"
    point "to 1500 900"
    rest
  done
  # pan by the bare canvas: the desk follows the pointer, text on whole pixels
  press -M ctrl -k 0 -m ctrl
  grim "$out/unpanned.png"
  point "to 300 500"
  point down
  point "to 260 470"
  point "to 220 440"
  point up
  point "to 1500 900"
  settle
  has "pan 80.0,60.0"
  grim "$out/panned.png"
  # the level panel only: a pan also turns the raised one a little, as the viewer now stands elsewhere
  magick "$out/unpanned.png" -crop 560x100+680+662 +repage "$out/a.png"
  magick "$out/panned.png" -crop 560x100+600+602 +repage "$out/b.png"
  # raised things move a fraction of a pixel more than the face, so edges are resampled; a wrong place would
  # put ink on ground
  d=$(apart "$out/a.png" "$out/b.png" 40%)
  say "panned by 80,60: the desk is where the pointer took it, $d pixels clearly differ"
  [ "$d" -le 20 ] || fail "pan: $d pixels differ"
  read -r x y <<<"$(at desk.mute.0)"
  before=$(state | sed 's/.* mute \([a-z,]*\) .*/\1/')
  click $((x - 80)) $((y - 60))
  after=$(state | sed 's/.* mute \([a-z,]*\) .*/\1/')
  [ "$before" != "$after" ] || fail "no hit after panning"
  point "to 1500 900"
  rest
  ;;
esac
[ "$failed" = 0 ]
