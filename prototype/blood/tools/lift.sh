#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329
# Apps that float over the plane, in two hidden sways. Pictures and logs go to OUT.
#   tools/lift.sh [OUT]
# day: a drag that lies down on free ground or stays floating, its shadow, the trade of places both ways, resize
#      against a neighbour, the menu, Alt+E, the cube on a floating window, and undo of each.
# night: leaning and at night: a click reaches the one on top; reduced motion trades at once.
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

entries() { :; }
# the windows' bodies are REST thick (the look's panel.rest, set here): one that rests on something is that far up,
# a held one HOVER (on_the_plane.blood) farther
REST=10
HELD=$((REST + 26))
# the two apps, each writing what happens to it
two() {
  run --change panel.rest=$REST --app "python3 -I $here/tools/asker.py $dir/one.log" --app "python3 -I $here/tools/asker.py $dir/two.log" \
    --do 'app.move slab.1 -76 91' --do 'app.move slab.2 1300 100' "$@"
  # placing an app that has no window yet brings an empty slab of 720x480, which is put beside the desk: the first
  # is dragged to its place once both windows are there
  until_ "two apps" "slab.2 running at=1300,100 size=480x320"
  until_ "the first" "slab.1 running at=-76,91 size=480x320"
  settle
  carry 1 60 80
  is "set up" 1 "60,80 480x320"
}

last() { grep "^$1" "$dir/desk.log" | tail -1; }
# whether slab.N floats, and how high it is drawn (0: it lies)
floats() { [[ "$(plane)" =~ \|\ slab\.$1\ [^|]*\ floating ]]; }
up() {
  local h
  h=$(last apps | grep -o "| $1 [0-9]*x[0-9]* at [^|]*" | grep -o ' up [0-9]*' | awk '{print $2}')
  echo "${h:-0}"
}
# the lift of the cube and where it is
lift() { last things: | sed 's/.* lift \([0-9]*\)[.0-9]* .*/\1/'; }
cube() { last things: | sed 's/.* at \(-*[0-9]*\)[.0-9]*,\(-*[0-9]*\)[.0-9]* .*/\1,\2/'; }
# drags from x y to x y by the pointer
drag() {
  point "to $1 $2"
  point down
  point "to $((($1 + $3) / 2)) $((($2 + $4) / 2))"
  point "to $3 $4"
  sleep 0.25
  point up
  settle
}
# moves slab.N by its bar to x y
carry() {
  local x y
  x=$(of "slab.$1" 1) y=$(of "slab.$1" 2)
  drag $((x + 100)) $((y - 20)) $(($2 + 100)) $(($3 - 20))
}
is() { [ "$(place "slab.$2")" = "$3" ] || fail "$1: slab.$2 at $(place "slab.$2"), not $3"; }
flies() { floats "$2" && [ "$(up "$2")" = "$3" ] || fail "$1: slab.$2 is not floating $3 up: $(up "$2") $(plane)"; }
lies() { ! floats "$2" && [ "$(up "$2")" = 0 ] || fail "$1: slab.$2 is not lying: $(up "$2") $(plane)"; }
# Ctrl+Z is the plane's with the pointer on bare ground
undo() {
  point "to 1800 900"
  wtype -s 100 -M ctrl -k z -m ctrl
  settle
}
# pixels of the rectangle x y w h of the screen that are not the askers' own colour
shaded() {
  grim -t ppm - | magick - -crop "$3x$4+$1+$2" +repage -fill black +opaque '#305070' -fill white -opaque '#305070' \
    -format '%[fx:w*h-round(mean*w*h)]' info:
}

part_day() {
  local n m a b x y s
  two --change cube.brightness=0 --change cube.paused=1 --do 'thing.start cube' --do 'app.move thing.3 350 640'

  # a lying one stops short of its neighbour below when it is resized
  carry 2 60 520
  lies "dragged to free ground" 2
  is "dragged to free ground" 2 "60,520 480x320"
  drag 300 408 300 700
  [ "$(of slab.1 4)" = 362 ] || fail "resized onto its neighbour: $(place slab.1), 24 short of it is 362 high"
  undo
  is "undo of the resize" 1 "60,80 480x320"
  undo
  is "undo of the drag" 2 "1300,100 480x320"

  # beside it no shadow; let go over it, it floats and the other stays
  n=$(shaded 517 80 23 320)
  [ "$n" = 0 ] || fail "a shadow with nothing floating: $n pixels"
  point "to 1400 80"
  point down
  point "to 700 60"
  point "to 120 20"
  sleep 0.4
  [ "$(up 2)" = "$HELD" ] || fail "carried over it, $(up 2) up: $(last apps)"
  grim "$dir/held.png"
  point up
  settle
  flies "let go over another" 2 $REST
  is "let go over another" 2 "20,40 480x320"
  is "the other stays" 1 "60,80 480x320"
  n=$(shaded 517 80 23 290)
  [ "$n" -gt 1000 ] || fail "no shadow on the one below: $n pixels"
  say "its shadow lies on $n pixels beside it"
  grim "$dir/float.png"
  undo
  lies "undo of the drag over" 2
  is "undo of the drag over" 2 "1300,100 480x320"
  carry 2 20 40
  flies "dragged over again" 2 $REST

  # a click where both are is the top one's; one on the lower picture trades them, keys and pointer at once
  click 300 200
  logged "a click reaches the top one" "$dir/two.log" '^press 280 160'
  settle
  : >"$dir/one.log"
  s=$(wc -l <"$dir/desk.log")
  click 530 398
  wtype -k x
  sleep 0.2
  grim "$dir/trading.png"
  logged "the click at once" "$dir/one.log" '^press 470 318'
  logged "and the keys" "$dir/one.log" '^key x$'
  settle
  # the one that went under lies on the ground, the other on it
  [ "$(up 1),$(up 2)" = "$REST,0" ] || fail "the trade: $(up 1),$(up 2) up: $(last apps)"
  # on the way the floating one stepped aside, and it is back
  n=$(tail -n +"$s" "$dir/desk.log" | grep '^apps' | grep -o '| 2 [^|]*' | awk '{print $9}' | sort -u | wc -l)
  [ "$n" -gt 5 ] || fail "nothing stepped aside: $n places seen"
  floats 1 && fail "in use, but not floating: $(plane)"
  is "after the trade" 2 "20,40 480x320"
  grim "$dir/traded.png"
  : >"$dir/one.log"
  click 300 200
  logged "now it is on top" "$dir/one.log" '^press 240 120'
  # and back by the bar of the floating one
  sleep 0.5
  click 250 20
  settle
  [ "$(up 1),$(up 2)" = "0,$REST" ] || fail "the trade back: $(up 1),$(up 2) up"

  # the menu of its bar, and Alt+E puts it down on the nearest place with room
  point "to 250 20"
  point rdown
  point rup
  until_menu "Put down"
  wtype -k Escape
  settle
  wtype -M alt -k e -m alt
  settle
  lies "put down" 2
  x=$(of slab.2 1) y=$(of slab.2 2)
  # 24 px between the outlines, on one side at least
  ((x >= 60 + 480 + 32 + 24 || x + 480 + 32 + 24 <= 60 || y >= 80 + 320 + 16 + 38 + 24 || y + 320 + 16 + 38 + 24 <= 80)) ||
    fail "put down onto the other: $(plane)"
  wtype -M ctrl -k Escape -m ctrl
  point "to 1800 900"
  undo
  flies "undo of put down" 2 $REST
  is "undo of put down" 2 "20,40 480x320"

  # the floating one over the cube: the cube is on it, and goes along at the next drag
  [ "$(lift)" = 0 ] || fail "the cube is up: $(last things:)"
  carry 2 100 420
  flies "over the cube and the other" 2 $REST
  a=$(lift)
  [ "$a" = $((2 * REST)) ] || fail "the cube on the floating one: lift $a: $(last things:)"
  grim "$dir/cube.png"
  b=$(cube)
  carry 2 140 420
  [ "$(cube)" = "$((${b%,*} + 40)),${b#*,}" ] || fail "the cube did not ride: $(cube), was $b"

  # reaching the pointer's row: Lift on a lying one, Put down, and their undo
  wtype -M ctrl -k Escape -m ctrl
  point "to 110 60"
  click 110 60
  settle
  wtype -M alt -k e -m alt
  settle
  floats 1 || fail "Alt+E did not lift it: $(plane)"
  point "to 1800 900"
  wtype -M ctrl -k Escape -m ctrl
  undo
  # still in use under the floating one, so still up, but not floating
  floats 1 && fail "undo of lift: $(plane)"
  grim "$dir/put-down.png"

  # over the console nothing of it comes through, its raised back and dials included
  carry 1 720 330
  floats 1 || fail "let go over the console: $(plane)"
  say "over the console it is $(up 1) up"
  grim "$dir/console.png"
  read -r x y <<<"$(seen 1 6 6)"
  n=$(magick "$dir/console.png" -crop "468x308+$x+$y" +repage -unique-colors -format %w info:)
  [ "$n" -lt 40 ] || fail "the console shows through the window over it: $n colours, $(last apps)"
}
until_menu() {
  for _ in $(seq 100); do
    [[ "$(last menu)" == *"$1"* ]] && return 0
    sleep 0.1
  done
  fail "no menu row $1: $(last menu)"
}

part_night() {
  local x y n f
  two --night
  carry 2 160 140
  flies "floating at night" 2 $REST
  grim "$dir/night.png"
  # leaning: what is seen of the floating one is where the pointer finds it
  wtype -M ctrl -k Escape -m ctrl
  wtype -k space -s 900
  settle
  grim "$dir/lean.png"
  : >"$dir/two.log"
  read -r x y <<<"$(seen 2 100 60)"
  click "$x" "$y"
  logged "leaning, the click" "$dir/two.log" '^press (99|100|101) (59|60|61)$'

  two --reduced
  carry 2 20 40
  click 300 200
  settle
  f=$(frames)
  click 530 398
  settle
  n=$(($(frames) - f))
  [ "$(up 1),$(up 2)" = "$REST,0" ] && ((n <= 8)) || fail "reduced motion: $n frames, $(up 1),$(up 2) up"
}

checks lift "$@" -- day night
