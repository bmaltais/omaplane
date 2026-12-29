#!/usr/bin/env bash
# The right-click menu, in two hidden sessions side by side: on the cube, on an app's title bar, on empty ground
# and on a control of the desk; by pointer, wheel and keys; as a sun with its ring and as a list; and that a right
# drag opens none, a right click in an app stays the app's, the keys go back, and an open menu at rest draws no
# frame. Pictures and logs go to OUT.
#   tools/menus.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD

if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-build/menus}")
  rm -rf "$out"
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  start=$SECONDS
  timeout 100 tools/headless.sh "$here/tools/menus.sh" --in "$out" sun &
  sun=$!
  timeout 100 tools/headless.sh "$here/tools/menus.sh" --in "$out" list &
  list=$!
  status=0
  wait "$sun" || status=1
  wait "$list" || status=1
  echo "menus: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

out=$2
part=$3
dir=$out/$part
mkdir -p "$dir/data/applications" "$dir/home"
printf '[Desktop Entry]\nType=Application\nName=Alpha Shell\nExec=foot -o csd.preferred=none -o pad=0x0 -W 50x14 python3 -I %s/tools/termlog.py %s/alpha.log\n' "$here" "$dir" >"$dir/data/applications/test-alpha.desktop"
: >"$dir/alpha.log"
export HOME=$dir/home XDG_CONFIG_HOME=$dir/home/.config XDG_CACHE_HOME=$dir/cache XDG_DATA_HOME=$dir/data
failed=0
say() { echo "menus ($part): $*"; }
fail() { say "FAILED: $*"; failed=1; }
desk=
pointer=
trap 'kill $desk $pointer 2>/dev/null || true; wait $desk 2>/dev/null || true' EXIT
mkfifo "$dir/pointer.fifo"
"$out/pointer" <"$dir/pointer.fifo" &
pointer=$!
exec 3>"$dir/pointer.fifo"
rm "$dir/pointer.fifo"

point() { echo "$*" >&3; sleep 0.07; }
key() { wtype -s 150 -d 20 "$@"; sleep 0.15; }
frames() { grep -c '^frame' "$dir/desk.log" || true; }
last() { grep "^$1:" "$dir/desk.log" | tail -1; }
until_() { # what, line, text it has
  for _ in $(seq 100); do
    [[ "$(last "$2") " == *"$3"* ]] && return 0
    sleep 0.1
  done
  fail "$1: $(last "$2")"
}
rests() {
  local a
  sleep 0.6
  a=$(frames)
  sleep 0.5
  [ "$(frames)" = "$a" ] || fail "$1: $(($(frames) - a)) frames in half a second while it should rest"
}
click() { point "to $1 $2"; point down; point up; }
right() { point "to $1 $2"; point rdown; point rup; }
# where a row of the open menu is: "row Close", "sub Ball", "centre"
spot() { last menu | grep -o "\[$1 -\?[0-9]*,-\?[0-9]*\]" | head -1 | grep -o -- '-\?[0-9]*,-\?[0-9]*' | tr , ' '; }
# opens a menu at x y and waits until it has come to rest
menu() { # x, y, what the menu line then holds
  right "$1" "$2"
  until_ "a menu at $1,$2" menu "open true kind $3"
  sleep 0.45
}
pick() { # a row, clicked
  local at
  at=$(spot "$1")
  [ -n "$at" ] || { fail "no '$1' in: $(last menu)"; return 0; }
  click $at
}
closed() { until_ "$1: closes" menu "open false"; }
none() { [[ "$(last menu)" != *"open true"* ]] || fail "$1: a menu is open: $(last menu)"; }
inside() { # every spot of the open menu lies in the window
  local x y
  for at in $(last menu | grep -o -- ' -\?[0-9]*,-\?[0-9]*\]' | tr -d ' ]'); do
    x=${at%,*} y=${at#*,}
    { [ "$x" -ge 0 ] && [ "$x" -le 1920 ] && [ "$y" -ge 0 ] && [ "$y" -le 1080 ]; } || fail "$1: off the screen at $at: $(last menu)"
  done
}

args=(--stats --do 'app.start test-alpha' --do 'thing.start cube')
[ "$part" = sun ] || args+=(--night --do 'setting.set menu.form 0')
build/desk --demo-sound "${args[@]}" >"$dir/desk.log" 2>&1 &
desk=$!
until_ "the app is there" plane "slab.1 running"
until_ "the cube is there" things "thing.2 at"
sleep 1
# the window as it is laid out: the cube, the app's title bar and window, bare ground, the second mute key
cube="1366 540" title="446 426" window="446 550" ground="300 800" mute="886 678"

if [ "$part" = sun ]; then
  # a right drag turns the view and opens nothing
  point "to $ground"
  point rdown
  for x in 320 360 400; do point "to $x 800"; done
  point rup
  until_ "a right drag turns the view" state "turn "
  [[ "$(last state)" != *"turn 0.0 "* ]] || fail "a right drag did not turn the view: $(last state)"
  none "a right drag"
  key -M ctrl -k 0 -m ctrl
  until_ "home again" state "tilt 0.0 zoom 1.0 pan 0.0,0.0 turn 0.0 "
  sleep 0.5

  # a right click in an app's window is the app's
  right $window
  until_ "the app has the keys" plane "keys=slab.1"
  for _ in $(seq 30); do grep -q '\[<2;' "$dir/alpha.log" && break; sleep 0.1; done
  grep -q '\[<2;' "$dir/alpha.log" || fail "the app did not get the right click"
  none "a right click in an app"

  # the title bar's menu takes the keys while it is open and gives them back
  menu $title "app form sun lit Fill the view"
  grim "$dir/app-sun.png"
  key x
  point "wheel -1"
  until_ "the wheel turns it" menu "lit Zoom to fit"
  key -k Up
  until_ "up turns it back" menu "lit Fill the view"
  key -k Down -k Down -k Down -k Down
  until_ "it stops at its end" menu "lit Close"
  key -k Escape
  closed "Esc"
  key z
  for _ in $(seq 30); do grep -q z "$dir/alpha.log" && break; sleep 0.1; done
  grep -q z "$dir/alpha.log" || fail "the keys did not go back to the app"
  ! grep -q x "$dir/alpha.log" || fail "a key typed at the menu reached the app"

  # fill the view and put it back, by Enter and by a click
  menu $title "app"
  key -k Return
  closed "Enter"
  until_ "fills the view" plane "large=slab.1"
  sleep 0.8
  full=$(last plane)
  [[ "$full" != *"size=300x210"* ]] || fail "Fill the view did nothing: $full"
  key -M logo -k Escape -m logo
  menu 960 20 "app"
  [[ "$(last menu)" == *"row Put it back"* ]] || fail "no way back from the filled view: $(last menu)"
  grim "$dir/large-menu.png"
  inside "at the top edge"
  pick "row Put it back"
  until_ "puts it back" plane "size=300x210"
  sleep 0.8

  # a press beside the menu closes it and does nothing else: here on the app's close key
  menu $ground "ground form list"
  grim "$dir/ground-day.png"
  click 580 426
  closed "a press outside"
  sleep 0.4
  [[ "$(last plane)" == *"slab.1 running"* ]] || fail "the press beside the menu did something: $(last plane)"

  # the ground's rows do what they say, and Undo takes them back
  menu $ground "ground"
  pick "row Night"
  until_ "Night" state "night true"
  menu $cube "thing form sun"
  grim "$dir/thing-night.png"
  key -k Escape
  closed "Esc"
  menu $ground "ground"
  pick "row Undo"
  until_ "Undo" state "night false"

  # the cube: the sun, a submenu by keys and by hover
  menu $cube "thing form sun lit Next shape"
  grim "$dir/thing-sun.png"
  key -k Down -k Down
  until_ "a submenu by turning" menu "sub Colour:Goes round:false"
  key -k Right
  until_ "gone into" menu "sub Colour:Goes round:true"
  key -k Up
  until_ "turned in the ring" menu "sub Colour:Accent:true"
  sleep 0.5
  grim "$dir/thing-ring.png"
  key -k Left
  until_ "and left" menu "lit Colour sub Colour:Accent:false"
  sleep 0.3
  at=$(spot "row Shape")
  point "to $at"
  until_ "a submenu by hover" menu "sub Shape:"
  sleep 0.4
  inside "the sun and its ring"
  pick "sub Ball"
  closed "a ring's entry"
  until_ "Ball" things "shape 0>1"

  # pause it, then an open menu draws nothing
  menu $cube "thing"
  pick "row Pause"
  until_ "pauses" plane "thing.2 still"
  rests "with no menu"
  menu $cube "thing"
  [[ "$(last menu)" == *"row Resume"* ]] || fail "no Resume: $(last menu)"
  rests "with the menu open"
  point rdown
  point rup
  closed "a right press"

  # near a corner it stays on the screen
  menu 1912 1072 "ground"
  inside "in the lower corner"
  key -k Escape
  closed "Esc"
  point "to $ground"
  point down
  for i in 1 2 3 4; do point "to $((300 + 134 * i)) $((800 - 129 * i))"; done
  point up
  sleep 0.6
  menu 1901 23 "thing form sun"
  inside "the cube in the upper corner"
  grim "$dir/corner.png"
  # close: the cube goes
  pick "row Close"
  closed "Close"
  for _ in $(seq 50); do [[ "$(last plane)" != *"thing.2"* ]] && break; sleep 0.1; done
  [[ "$(last plane)" != *"thing.2"* ]] || fail "Close did not close the cube: $(last plane)"

  # and so does an app
  key -M ctrl -k 0 -m ctrl
  until_ "home again" state "pan 0.0,0.0 turn 0.0 "
  sleep 0.5
  menu $title "app"
  pick "row Close"
  for _ in $(seq 50); do [[ "$(last plane)" != *"slab.1"* ]] && break; sleep 0.1; done
  [[ "$(last plane)" != *"slab.1"* ]] || fail "Close did not close the app: $(last plane)"
else
  # as a list, the submenu beside it
  menu $cube "thing form list"
  at=$(spot "row Glow")
  point "to $at"
  until_ "a submenu by hover" menu "sub Glow:"
  sleep 0.4
  grim "$dir/thing-list.png"
  inside "a list and its submenu"
  key -k Right -k Down
  until_ "gone into by keys" menu "sub Glow:Dimmer:true"
  key -k Escape
  until_ "Esc leaves the submenu" menu ":false"
  key p
  closed "a shortcut"
  until_ "P pauses" plane "thing.2 still"

  menu $title "app form list"
  key -M ctrl -k w -m ctrl
  closed "Ctrl+W"
  for _ in $(seq 50); do [[ "$(last plane)" != *"slab.1"* ]] && break; sleep 0.1; done
  [[ "$(last plane)" != *"slab.1"* ]] || fail "Ctrl+W did not close the app: $(last plane)"

  # the menu key opens one on the focused control while no app has the keys
  key -k Menu
  until_ "the menu key" menu "open true kind desk."
  sleep 0.3
  key -k Escape
  closed "Esc"

  # a control of the desk
  menu $mute "desk.mute.1"
  grim "$dir/control-list.png"
  key -k Return
  until_ "Mute" state "mute false,true,false,true"
  menu $ground "ground"
  at=$(spot "row Look")
  point "to $at"
  until_ "the looks" menu "sub Look:"
  sleep 0.4
  grim "$dir/ground-night.png"
fi

kill -0 "$desk" 2>/dev/null || fail "the program ended: $(tail -5 "$dir/desk.log")"
! grep 'VUID-\|SYNC-\|Validation \(Error\|Warning\)\|memory for an image' "$dir/desk.log" || fail "messages of the card"
[ "$failed" = 0 ] && say "ok"
exit "$failed"
