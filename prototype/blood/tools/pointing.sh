#!/usr/bin/env bash
# The pointer's shape (src/pointing.blood), in hidden sways. Pictures and logs go to OUT.
#   tools/pointing.sh [OUT]
# slab: the bar, its drag, the rim's sides and corners, a key, the ground and its drag, a control of the desk.
# turned: the arrows follow the way a side runs on the screen; the hand while the view turns.
# app: what an app asks for (tools/asker.py and foot): its own picture, a name, none; and off it again.
# shellcheck disable=SC2329  # the parts and what they use are run by name, by window.sh's checks
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

entries() {
  entry test-term Terminal 'foot -o csd.preferred=none -o pad=0x0 -W 60x20 bash --norc'
  entry test-asker Asker "python3 -I $here/tools/asker.py $out/app/asker.log"
}

pointed() { grep '^pointer: ' "$dir/desk.log" | tail -1; }
# the pointer's shape, once it is that
shape() { # what, words after "pointer: "
  for _ in $(seq 60); do
    [ "$(pointed)" = "pointer: $2" ] && return 0
    sleep 0.05
  done
  fail "$1: $(pointed), wanted $2"
}
over() { point "to $1 $2"; shape "$3" "$4"; }
# the screen point of U V of window 1, at any view
at1() { seen 1 "$1" "$2"; }

one_terminal() { # more options
  run --do 'app.start test-term' --do 'app.go slab.1' "$@"
  until_ "a terminal" "slab.1 running"
  settle
  w=$(of slab.1 3) h=$(of slab.1 4)
}
# over the point U V of the window (and the slab round it)
over1() { # u v what shape
  local x y
  read -r x y <<<"$(at1 "$1" "$2")"
  over "$x" "$y" "$3" "$4"
}

part_slab() {
  local w h sx sy
  one_terminal
  over1 100 -20 "the bar" grab
  point down
  shape "the bar held" grabbing
  read -r sx sy <<<"$(at1 100 -20)"
  point "to $((sx + 30)) $((sy - 50))"
  shape "the bar dragged" grabbing
  point up
  shape "the bar let go" grab
  settle
  over1 $((w + 8)) $((h / 2)) "the right side" ew-resize
  over1 -8 $((h / 2)) "the left side" ew-resize
  over1 $((w / 2)) $((h + 8)) "the bottom" ns-resize
  over1 $((w + 8)) $((h + 8)) "the right corner" nwse-resize
  over1 -8 $((h + 8)) "the left corner" nesw-resize
  point down
  shape "a corner held" nesw-resize
  point up
  over1 $((w - 12)) -20 "the close key" pointer
  over1 100 100 "the terminal" "app text"
  grim "$dir/slab.png"
  over 40 1040 "the ground" default
  point down
  point "to 80 1000"
  shape "the ground dragged" grabbing
  point up
  shape "the ground let go" default
}

part_turned() {
  local w h x y
  # the compositor's pointer on a turned view: the lying one off (tools/lying.sh has it on)
  one_terminal --change pointer.lies=0 --do 'view.set turn=90 x=1504 y=551'
  over1 $((w + 8)) $((h / 2)) "the right side, a quarter turned" ns-resize
  over1 $((w / 2)) $((h + 8)) "the bottom, a quarter turned" ew-resize
  over1 $((w + 8)) $((h + 8)) "a corner, a quarter turned" nesw-resize
  run --change pointer.lies=0 --do 'app.start test-term' --do 'app.go slab.1' --do 'view.set turn=45 tilt=30 x=1504 y=551'
  until_ "a terminal" "slab.1 running"
  settle
  w=$(of slab.1 3) h=$(of slab.1 4)
  over1 $((w + 8)) $((h / 2)) "the right side, turned and leaning" nwse-resize
  # a right drag turns the view
  point "to 60 60"
  point "rdown"
  point "to 160 60"
  shape "the view turning" all-scroll
  point "rup"
}

part_app() {
  local x y sx sy
  run --do 'app.start test-asker' --do 'app.go slab.1'
  until_ "the asker" "slab.1 running"
  settle
  read -r sx sy <<<"$(at1 200 150)"
  over "$sx" "$sy" "over the app" default
  click "$sx" "$sy"
  logged "the keys" "$dir/asker.log" '^press'
  sleep 0.3
  wtype -s 100 -k c
  shape "its own picture" "app picture 24x24 hot 4,6"
  sleep 0.3
  grim -c "$dir/own.png"
  # the picture's hot spot lies on the pointer: its middle is 8 right of it and 6 below
  local rgb
  rgb=$(magick "$dir/own.png" -format "%[pixel:p{$((sx + 8)),$((sy + 6))}]" info:)
  [ "$rgb" = "srgb(255,0,255)" ] || fail "the app's picture is not on the screen: $rgb"
  wtype -s 100 -k h
  shape "hidden" "app hidden"
  wtype -s 100 -k n
  shape "by name" "app text"
  wtype -s 100 -k d
  shape "the default by name" "app default"
  wtype -s 100 -k n
  shape "by name again" "app text"
  over 40 1040 "off the app" default
  over "$sx" "$sy" "over it again, before it has said" default
}

checks pointing "$@" -- slab turned app
