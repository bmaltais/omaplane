#!/usr/bin/env bash
# The whole check, under 30 s: build/host with foot in it, by pictures and state.
#   tools/check.sh [HOST] [PICTURES-DIR]     (default build/host, build/shots)
set -euo pipefail
cd "$(dirname "$0")/.."
bin=$(realpath "${1:-build/host}")
shots=$(realpath -m "${2:-build/shots}")
mkdir -p "$shots"
# shellcheck source-path=SCRIPTDIR source=env.sh
source tools/env.sh
# shellcheck source-path=SCRIPTDIR source=type.sh
source tools/type.sh

fail() { echo "FAIL: $*"; cat "$work/host.err"; exit 1; }
same() { [[ $(magick compare -metric AE "$1" "$2" null: 2>&1 | cut -d' ' -f1) == 0 ]]; }
list() { cmd list; echo "$reply"; }
shot() { cmd shot "$1" "$shots/$2.png"; }
ticks() { awk '{print $14 + $15}' "/proc/$1/stat"; }
foot_app() { start_app "$1.log" timeout 40 foot --log-level=error -W 80x24 bash --norc --noprofile; }
gone() { for _ in $(seq 50); do kill -0 "$1" 2>/dev/null || return 0; sleep 0.1; done; return 1; }

start_host "$bin"
foot_app one; one=$app
cmd wait 1 || fail "foot did not draw"
cmd focus 1
shot 1 start

type_text "echo hello"$'\n'
type_text "echo Hi >$work/out"$'\n'
shot 1 typed
[[ $(cat "$work/out") == Hi ]] || fail "the shell did not get the keys"
same "$shots/start.png" "$shots/typed.png" && fail "typing changed no pixel"
echo "ok typing, with shift"

# drag over "hello" in the output line
cmd motion 1 0 48; cmd button 272 down; cmd motion 1 20 48; cmd motion 1 31 48; cmd button 272 up
shot 1 selected
same "$shots/typed.png" "$shots/selected.png" && fail "selecting changed no pixel"
echo "ok selection"

type_text "seq 100"$'\n'
shot 1 long
cmd wheel 0 -3
shot 1 scrolled
same "$shots/long.png" "$shots/scrolled.png" && fail "the wheel scrolled nothing"
echo "ok wheel"

# one more key: the app is drawn again only where it changed, and that is what `changed` says
# (the first key also scrolls back to the bottom, which changes everything)
tap 45; cmd settle
tap 45
cmd changed 1
read -r size part < <(echo "$reply" | grep -o '[0-9]*x[0-9]* changed=[0-9,x]*' | tail -1 | sed 's/changed=//')
[[ -n ${part:-} ]] || fail "a key changed nothing: $reply"
(($(tr 'x' '*' <<<"${part#*,*,}") * 4 < $(tr 'x' '*' <<<"$size"))) || fail "one key changed $part of $size"
cmd settle
cmd changed 1
[[ $reply == ok ]] || fail "taking the picture left changes: $reply"
echo "ok what changed: $part of $size"
tap 14; tap 14; cmd settle

cmd resize 1 700 500; cmd settle
shot 1 resized
[[ $(magick identify -format %wx%h "$shots/resized.png") == 700x500 ]] || fail "resize: $(magick identify "$shots/resized.png")"
echo "ok resize"

# 4 s with foot open and nothing to do
cmd settle
sleep 0.5
foot_pid=$(list | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2)
h0=$(ticks "$host_pid") f0=$(ticks "$foot_pid")
sleep 4
h1=$(ticks "$host_pid") f1=$(ticks "$foot_pid")
echo "idle 4 s: host $((h1 - h0)) ticks, foot $((f1 - f0)) ticks"
((h1 - h0 <= 1)) || fail "the host was busy at rest"

foot_app two; two=$app
cmd wait 2 || fail "the second foot did not draw"
two_pid=$(list | grep -o 'win=2 pid=[0-9]*' | cut -d= -f3)
cmd focus 2
kill -9 "$foot_pid" 2>/dev/null
gone "$one" || fail "the first foot would not die"
type_text "echo two >$work/two"$'\n'
cmd settle
[[ $(cat "$work/two") == two ]] || fail "the second foot stopped working"
[[ $(list) != *"win=1 "* ]] || fail "the killed app's window stayed"
shot 2 second
echo "ok one app killed, the other goes on (pid $two_pid)"

# crop and size (viewporter): the shown size, and the colour at its corners and middle
pixel() { magick "$1" -format "%[hex:p{$2,$3}]" info: | cut -c1-6; }
viewed() { # mode, size, then points as x,y,colour
  start_app "$1.log" timeout 20 python3 -I tools/view.py "$1"
  cmd wait 2 || { cat "$work/$1.log"; fail "view $1 did not draw"; }
  local w at x y colour file="$shots/view-$1.png"
  w=$(list | grep -o 'win=[0-9]*' | tail -1 | cut -d= -f2)
  cmd settle
  shot "$w" "view-$1"
  [[ $(magick identify -format %wx%h "$file") == "$2" ]] || fail "view $1 is $(magick identify -format %wx%h "$file"), not $2"
  for at in "${@:3}"; do
    IFS=, read -r x y colour <<<"$at"
    [[ $(pixel "$file" "$x" "$y") == "$colour" ]] || fail "view $1 at $x,$y is $(pixel "$file" "$x" "$y"), not $colour"
  done
  { kill -9 "$app"; wait "$app"; } 2>/dev/null || true
  cmd settle
}
viewed crop 200x100 0,0,00FF00 199,99,00FF00 100,50,00FF00
viewed part 32x32 0,0,0000FF 31,31,0000FF
viewed grown 128x128 0,0,FF0000 127,0,00FF00 0,127,0000FF 127,127,FFFFFF
echo "ok crop and size"

for case in stride huge shrunk-pool loop wrong-object garbage destroyed-buffer view-twice view-outside view-size view-negative view-gone; do
  timeout 8 python3 -I tools/rogue.py "$case" >>"$work/rogue.log" 2>&1 || { cat "$work/rogue.log"; fail "rogue $case"; }
done
cmd settle
shot 2 after-rogue
same "$shots/second.png" "$shots/after-rogue.png" || fail "a rogue client changed another's picture"
sed "s/^/   /" "$work/rogue.log"
echo "ok rogue clients ended, foot untouched"

# asking for attention (xdg-activation): only what the app with the keys asked a token for is good, and once
start_app activate.log timeout 20 python3 -I tools/activate.py
cmd wait 2 || { cat "$work/activate.log"; fail "activate.py did not draw"; }
w=$(list | grep -o 'win=[0-9]*' | tail -1 | cut -d= -f2)
asked() { # calls so far, what follows
  for _ in $(seq 50); do [[ $(list) == *"win=$w "*" calls=$1$2 size="* ]] && return 0; sleep 0.1; done
  cat "$work/activate.log"
  fail "asked $1$2: $(list)"
}
asked 1 ""
cmd focus "$w"
asked 2 " good"
cmd focus 2
asked 3 ""
cmd focus "$w"
asked 4 ""
{ kill -9 "$app"; wait "$app"; } 2>/dev/null || true
cmd settle
echo "ok attention: asked without a token, with a good one, with one of an app without the keys, with a used one"

# a GTK 4 window with a drop-down menu, which is a popup
start_app menu.log env GDK_BACKEND=wayland GSK_RENDERER=cairo GTK_A11Y=none GDK_DEBUG=no-portals timeout 30 python3 tools/menu.py
menu=$app
cmd wait 2 || { cat "$work/menu.log"; fail "the GTK app did not draw"; }
# the rogues had windows too: the newest is GTK's
w=$(list | grep -o 'win=[0-9]*' | tail -1 | cut -d= -f2)
cmd focus "$w"; cmd settle
click() { cmd motion "$1" "$2" "$3"; cmd button 272 down; cmd button 272 up; cmd settle; }
# the button is at the very top: the window has no bar of its own (tools/bars.sh)
open_menu() { click "$w" 40 17; [[ $(list) == *" popups=1 "* ]] || fail "no menu"; }
closed() {
  [[ $(list) == *" popups=0 "* ]] || fail "$1 left the menu open"
  cmd list; grep -q "win=$w [^|]*focus=true" <<<"$reply" || fail "$1: the keyboard did not come back to the window"
}
chosen() { grep -c '^chose' "$work/menu.log" || true; }

open_menu
# the picture grows to hold the menu (it starts 4 px left of the button), the window stays its size
cmd list; grep -q "win=$w [^|]*size=324x200 window=320x200 " <<<"$reply" || fail "sizes with a menu open: $reply"
shot "$w" menu
read -r px py pw ph < <(list | grep -o 'popup=[^ ]*' | cut -d= -f2 | tr ',x' '  ')
read -r _ bx by bw bh < <(grep -m1 '^button' "$work/menu.log")
# under the button (its arrow touching it) and centred on it, to the pixel GTK rounds by
((py >= by + bh - 4 && py <= by + bh + 8)) || fail "the menu is at y $py, the button ends at $((by + bh))"
off=$((2 * px + pw - 2 * bx - bw))
((off >= -3 && off <= 3)) || fail "the menu is off centre under its button: ${px}+${pw} against ${bx}+${bw}"
echo "ok menu opens under its button (button ${bx},${by} ${bw}x${bh}, menu ${px},${py} ${pw}x${ph})"

# the middle of the menu is its middle item
click "$w" $((px + pw / 2)) $((py + ph / 2))
[[ $(grep '^chose' "$work/menu.log") == "chose save" ]] || fail "the click did not choose the item: $(cat "$work/menu.log")"
closed "choosing"
echo "ok a click chooses an item"

open_menu
tap 1; cmd settle
closed "Escape"
echo "ok Escape closes it"

open_menu
click "$w" 250 180
closed "a click elsewhere in its window"
open_menu
click 2 100 200
closed "a click on another app"
[[ $(chosen) == 1 ]] || fail "a click outside chose an item"
echo "ok a click outside closes it"

cmd close "$w"
gone "$menu" || fail "the GTK app did not close when asked"
cmd focus 2

cmd close 2
gone "$two" || fail "foot did not close when asked"
cmd settle
[[ $(list) == "ok objects=0 surfaces=0 popups=0 "* ]] || fail "left over: $(list)"
echo "ok closed, nothing left"
cmd quit
for _ in $(seq 50); do kill -0 "$host_pid" 2>/dev/null || break; sleep 0.1; done
kill -0 "$host_pid" 2>/dev/null && fail "the host did not quit"
if grep -i -E "sanitizer|trap" "$work/host.err" >/dev/null; then fail "errors on stderr"; fi
# who draws a window's title bar
tools/bars.sh "$bin" "$shots"
# copy and paste, and drag and drop
tools/clip.sh "$bin"
tools/drag.sh "$bin"
echo "PASS"
