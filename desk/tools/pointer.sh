#!/usr/bin/env bash
# The pointer: its shape over the parts of a slab (also turned and leaning), an app's own picture, hidden and
# named shapes, and the same drawn lying on the plane (the compositor's hidden, one frame a move).
#   tools/pointer.sh [OUT]
# shellcheck disable=SC2329  # the parts are run by name, by window.sh's checks
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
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

part_shapes() {
  local w h x y
  one test-term
  on 100 -20 "the bar" grab
  point down
  shape "the bar held" grabbing
  point up
  shape "the bar let go" grab
  on $((w + 8)) $((h / 2)) "the right side" ew-resize
  on $((w / 2)) $((h + 8)) "the bottom" ns-resize
  on -8 $((h + 8)) "the left corner" nesw-resize
  on $((w - 12)) -20 "the close key" pointer
  on 100 100 "the terminal" "app text"
  over 40 1040 "the ground" default
  # turned, a side's arrows turn with it
  one test-term --change pointer.lies=0 --do 'view.set turn=90 x=1504 y=551'
  on $((w + 8)) $((h / 2)) "the right side, a quarter turned" ns-resize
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

  # raised over the leaning plane it is seen larger and shifted, and a press still lands on what is seen
  wtype -s 100 -M alt -k e -m alt
  await "not raised" apps " up "
  settle
  read -r x y <<<"$(seen 1 60 70)"
  click "$x" "$y"
  logged "a press on a raised, leaning window is not where it points" "$dir/asker.log" '^press (59|60|61) (69|70|71)$'

  # seen twice as near, the app draws twice as fine at the same size, and a press is still where it points
  one test-asker --do 'view.set x=1564 y=551 zoom=2'
  logged "not asked to draw finer" "$dir/asker.log" '^scale 2'
  settle
  [ "$(of slab.1 3)x$(of slab.1 4)" = 480x320 ] || fail "drawn finer, its size changed: $(place slab.1)"
  read -r x y <<<"$(seen 1 220 140)"
  click "$x" "$y"
  logged "a press is not where it points" "$dir/asker.log" '^press (219|220|221) (139|140|141)$'
}

part_lies() {
  local w h x y n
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
}

checks pointer "$@" -- shapes app lies
