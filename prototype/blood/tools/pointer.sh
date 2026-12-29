#!/usr/bin/env bash
# The pointer: its shape over the parts of a slab (also turned and leaning), an app's own picture, hidden and
# named shapes, and the same drawn lying on the plane (the compositor's hidden, one frame a move).
#   tools/pointer.sh [OUT]
set -euo pipefail
# shellcheck disable=SC2329  # the parts are run by name, by window.sh's checks
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

entries() {
  entry test-term Terminal 'foot -o csd.preferred=none -o pad=0x0 -W 60x20 bash --norc'
  entry test-asker Asker "python3 -I $here/tools/asker.py $out/app/asker.log"
}
pointed() { last pointer; }
shape() { # what, words after "pointer: "
  for _ in $(seq 60); do
    [ "$(pointed)" = "pointer: $2" ] && return 0
    sleep 0.05
  done
  fail "$1: $(pointed), wanted $2"
}
over() { point "to $1 $2"; shape "$3" "$4"; }
on() { # u v of the window, what, shape
  local x y
  read -r x y <<<"$(seen 1 "$1" "$2")"
  over "$x" "$y" "$3" "$4"
}
one() { # the app, more options
  run --do "app.start $1" --do 'app.go slab.1' "${@:2}"
  until_ "$1" "slab.1 running"
  settle
  w=$(of slab.1 3) h=$(of slab.1 4)
}
# pixels of 64x64 round a point that differ between two pictures
near() { differ "$1" "$2" "64x64+$(($3 - 24))+$(($4 - 24))"; }
magenta() { magick "$1" -crop "48x48+$(($2 - 20))+$(($3 - 20))" +repage -fuzz 8% -fill black +opaque '#ff00ff' -fill white -opaque '#ff00ff' -format '%[fx:int(mean*w*h)]' info:; }

part_slab() {
  local w h x y
  one test-term
  on 100 -20 "the bar" grab
  point down
  shape "the bar held" grabbing
  read -r x y <<<"$(seen 1 100 -20)"
  point "to $((x + 30)) $((y - 50))"
  shape "the bar dragged" grabbing
  point up
  shape "the bar let go" grab
  settle
  on $((w + 8)) $((h / 2)) "the right side" ew-resize
  on -8 $((h / 2)) "the left side" ew-resize
  on $((w / 2)) $((h + 8)) "the bottom" ns-resize
  on $((w + 8)) $((h + 8)) "the right corner" nwse-resize
  on -8 $((h + 8)) "the left corner" nesw-resize
  point down
  shape "a corner held" nesw-resize
  point up
  on $((w - 12)) -20 "the close key" pointer
  on 100 100 "the terminal" "app text"
  over 40 1040 "the ground" default
  point down
  point "to 80 1000"
  shape "the ground dragged" grabbing
  point up
  shape "the ground let go" default

  one test-term --change pointer.lies=0 --do 'view.set turn=90 x=1504 y=551'
  on $((w + 8)) $((h / 2)) "the right side, a quarter turned" ns-resize
  on $((w / 2)) $((h + 8)) "the bottom, a quarter turned" ew-resize
  on $((w + 8)) $((h + 8)) "a corner, a quarter turned" nesw-resize
  run --change pointer.lies=0 --do 'app.start test-term' --do 'app.go slab.1' --do 'view.set turn=45 tilt=30 x=1504 y=551'
  until_ "a terminal" "slab.1 running"
  settle
  w=$(of slab.1 3) h=$(of slab.1 4)
  on $((w + 8)) $((h / 2)) "the right side, turned and leaning" nwse-resize
  point "to 60 60"
  point rdown
  point "to 160 60"
  shape "the view turning" all-scroll
  point rup
}

part_app() {
  local w h x y rgb
  one test-asker
  read -r x y <<<"$(seen 1 200 150)"
  over "$x" "$y" "over the app" default
  click "$x" "$y"
  logged "the keys" "$dir/asker.log" '^press'
  sleep 0.3
  wtype -s 100 -k c
  shape "its own picture" "app picture 24x24 hot 4,6"
  sleep 0.3
  grim -c "$dir/own.png"
  rgb=$(magick "$dir/own.png" -format "%[pixel:p{$((x + 8)),$((y + 6))}]" info:)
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
  over "$x" "$y" "over it again, before it has said" default

  # the same lying on a leaning plane
  one test-asker --do 'view.set tilt=35 turn=-20'
  read -r x y <<<"$(seen 1 200 150)"
  over "$x" "$y" "over the app, lying" "lying default"
  click "$x" "$y"
  logged "the keys" "$dir/asker.log" '^press'
  sleep 0.3
  wtype -s 100 -k c
  shape "its own picture, lying" "lying app picture 24x24 hot 4,6"
  settle
  grim "$dir/own-lying.png"
  [ "$(magenta "$dir/own-lying.png" "$x" "$y")" -gt 150 ] || fail "the app's picture does not lie at the pointer"
  wtype -s 100 -k h
  shape "hidden, lying" "lying app hidden"
  settle
  grim "$dir/hidden.png"
  [ "$(magenta "$dir/hidden.png" "$x" "$y")" -lt 5 ] || fail "a hidden pointer is shown"
  wtype -s 100 -k n
  shape "by name, lying" "lying app text"
}

part_lies() {
  local w h x y n px py pw
  one test-term
  read -r x y <<<"$(seen 1 200 -20)"
  over "$x" "$y" "straight down" grab
  one test-term --do 'view.set tilt=40 turn=30'
  read -r x y <<<"$(seen 1 200 -20)"
  point "to 5 5"
  settle
  grim "$dir/away.png"
  over "$x" "$y" "leaning and turned" "lying grab"
  settle
  grim "$dir/leaning.png"
  [ "$(near "$dir/away.png" "$dir/leaning.png" "$x" "$y")" -gt 100 ] || fail "nothing drawn at the pointer"
  grim -c "$dir/with.png"
  [ "$(near "$dir/leaning.png" "$dir/with.png" "$x" "$y")" -lt 20 ] || fail "the compositor's pointer is shown too"
  rests "lying"
  n=$(frames)
  point "to $((x + 40)) $((y + 2))"
  settle
  (($(frames) - n >= 1 && $(frames) - n <= 2)) || fail "one move, $(($(frames) - n)) frames"
  wtype -s 100 -M logo -k space -m logo
  await "the search" front "shown true t 1.0 "
  IFS=, read -r px py pw _ <<<"$(last front | sed 's/.* panel \([0-9,]*\) .*/\1/')"
  over $((px + pw / 2)) $((py + 30)) "over the search" text
  wtype -s 100 -k Escape
  await "the search gone" front "shown false t 0.0 "
  over "$x" "$y" "the search gone" "lying grab"

  one test-term --night --do 'view.set tilt=40 turn=30'
  read -r x y <<<"$(seen 1 300 100)"
  over "$x" "$y" "over the terminal, at night" "lying app text"
  read -r x y <<<"$(seen 1 $((w + 8)) 200)"
  over "$x" "$y" "the right side, at night" "lying ew-resize"
  settle
  grim "$dir/night.png"
  one test-term --change pointer.lies=0 --do 'view.set tilt=40 turn=30'
  read -r x y <<<"$(seen 1 200 -20)"
  over "$x" "$y" "the setting off" grab
}

checks pointer "$@" -- slab app lies
