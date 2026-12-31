#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329
# What stands and floats over the plane, in hidden sways. The rules of heights, riders and trades are unit tests
# (src/object_tests.blood, pick_tests.blood, float_tests.blood). Pictures and logs go to OUT.
#   tools/objects.sh [OUT]
# cube:  turns, pauses (then nothing is drawn), is turned and given its next shape, casts its shadow on a window,
#        is dragged onto it and carried by it, leaves the app its clicks, and comes off by its outline.
# group: a tray drags its member along, takes in a window dropped on it and is resized by a side.
# float: a window dragged to free ground lies; over another it floats and shades it.
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"

entries() { :; }
# the windows' bodies are REST thick (the look's panel.rest, set here): one that rests on something is that far up
REST=10
# and the keys of a window's bar stand this far out of it: what lies over them rests on them
KEYS=8
asker() { echo "python3 -I $here/tools/asker.py $dir/$1.log"; }
# what follows the word $1 on the things line: at, edge, lift, seen, shape, turned
thing() { last things | sed "s/.* $1 \([^ ]*\).*/\1/; s/\.0\b//g"; }
# pixels of the rectangle x y w h of the screen that are not the askers' own colour; the faint grey of what stands
# near (the sky it hides, a level or two) is no shadow
shaded() {
  grim -t ppm - | magick - -crop "$3x$4+$1+$2" +repage -fuzz 2% -fill black +opaque '#305070' -fill white -opaque '#305070' \
    -format '%[fx:w*h-round(mean*w*h)]' info:
}

# drags from x y by dx dy in steps; `off` is how far the pointer got from the point of the cube it took
carry_cube() { # x y dx dy
  local x y sx sy ox oy d i
  point "to $1 $2"
  point down
  IFS=, read -r ox oy <<<"$(thing seen)"
  ox=$((ox - $1)) oy=$((oy - $2)) off=0
  for i in $(seq 8); do
    x=$(($1 + $3 * i / 8)) y=$(($2 + $4 * i / 8))
    point "to $x $y"
    sleep 0.1
    IFS=, read -r sx sy <<<"$(thing seen)"
    for d in $((sx - x - ox)) $((sy - y - oy)); do
      [ "${d#-}" -le "$off" ] || off=${d#-}
    done
  done
  point up
  settle
}

part_cube() {
  local x y wx wy n was off presses
  run --change "panel.rest=$REST" --change cube.brightness=0 --app "$(asker app)" --do 'app.move slab.1 1520 400' \
    --do 'thing.start cube' --do 'app.move thing.2 1300 440'
  until_ "the window" "slab.1 running at=1520,400"
  await "the cube beside it" things " at 1382.0,522.0 "
  n=$(frames)
  sleep 0.5
  [ $(($(frames) - n)) -ge 15 ] || fail "it does not turn: $(($(frames) - n)) frames in half a second"
  IFS=, read -r x y <<<"$(thing seen)"
  point "to $x $y"
  wtype -s 150 -k p
  until_ "p pauses it" "thing.2 still"
  settle
  rests "paused"
  read -r wx wy <<<"$(seen 1 0 0)"
  n=$(shaded "$wx" "$wy" 480 320)
  [ "$n" -gt 1000 ] || fail "no shadow on the window beside it: $n pixels"
  grim "$dir/beside.png"

  # a drag of its body turns it, a click gives it the next shape
  was=$(thing turned)
  drag "$x" "$y" $((x + 70)) $((y + 20))
  settle
  [ "$was" != "$(thing turned)" ] || fail "a drag did not turn it: $(last things)"
  click "$x" "$y"
  await "a click: the next shape" things "shape 1>1"
  settle
  rests "after a turn and a new shape"

  # dragged onto the window by the ground beside it, the point held staying under the pointer
  IFS=, read -r x y <<<"$(thing seen)"
  carry_cube "$x" $((y + 68)) 220 0
  [ "$(thing lift)" = "$REST" ] || fail "not up on the window: $(last things)"
  [ "$off" -le 12 ] || fail "the grabbed point left the pointer by $off px"
  grim "$dir/on.png"
  was=$(thing at)

  # the window moved by its bar carries it; one Ctrl+Z takes both back
  read -r x y <<<"$(seen 1 200 -20)"
  drag "$x" "$y" $((x + 40)) $((y + 60))
  until_ "the window moved" "slab.1 running at=1560,460"
  await "not carried" things " at $((${was%,*} + 40)).0,$((${was#*,} + 60)).0 "
  point "to 960 900"
  wtype -s 100 -M ctrl -k z -m ctrl
  until_ "one Ctrl+Z puts the window back" "slab.1 running at=1520,400"
  await "and the cube" things " at ${was%,*}.0,${was#*,}.0 "
  settle

  # beside it the app has the pointer, on it the cube has
  IFS=, read -r x y <<<"$(thing seen)"
  presses=$(grep -c '^press' "$dir/app.log" || true)
  click $((x + 84)) "$y"
  logged "a click beside it" "$dir/app.log" '^press'
  click "$x" "$y"
  await "a click on it" things "shape 2>2"
  [ "$(grep -c '^press' "$dir/app.log")" = $((presses + 1)) ] || fail "the app's clicks: $(cat "$dir/app.log")"

  # its outline shows while it is pointed at and takes it off again
  point "to 960 900"
  point "to $x $y"
  point "to $((x + 40)) $y"
  point "to $((x + 54)) $((y + 2))"
  await "no hand on its outline" pointer " grab "
  grim "$dir/outline.png"
  carry_cube $((x + 54)) $((y + 2)) -260 0
  [ "$(thing lift)" = 0 ] || fail "dragged off by its outline, not down: $(last things)"
}

# slab.N floating this far up, or lying
floats() { [[ "$(plane)" =~ \|\ slab\.$1\ [^|]*\ floating ]]; }
up() {
  local h
  h=$(last apps | grep -o "| $1 [0-9]*x[0-9]* at [^|]*" | grep -o ' up [0-9]*' | awk '{print $2}')
  echo "${h:-0}"
}
# moves slab.N by its bar to the plane's x y
move() {
  local fx fy tx ty
  read -r fx fy <<<"$(on1_of "slab.$1" 100 -20)"
  read -r tx ty <<<"$(at $(($2 + 100)) $(($3 - 20)))"
  drag "$fx" "$fy" "$tx" "$ty"
  settle
}

part_float() {
  local x y n
  run --change "panel.rest=$REST" --app "$(asker one)" --app "$(asker two)" \
    --do 'app.move slab.1 60 80' --do 'app.move slab.2 1300 100'
  until_ "two apps" "slab.2 running at=1300,100 size=480x320"
  until_ "the first" "slab.1 running at=60,80 size=480x320"
  settle
  move 2 60 520
  until_ "dragged to free ground" "slab.2 running at=60,520 "
  ! floats 2 && [ "$(up 2)" = 0 ] || fail "on free ground it is not lying: $(up 2) up: $(plane)"

  read -r x y <<<"$(at 517 80)"
  n=$(shaded "$x" "$y" 23 290)
  [ "$n" = 0 ] || fail "a shadow with nothing floating: $n pixels"
  move 2 20 40
  until_ "let go over another" "slab.2 running at=20,40 "
  floats 2 && [ "$(up 2)" = "$((REST + KEYS))" ] || fail "over another it is not floating: $(up 2) up: $(plane)"
  [ "$(place slab.1)" = "60,80 480x320" ] || fail "the other moved: $(place slab.1)"
  n=$(shaded "$x" "$y" 23 290)
  [ "$n" -gt 1000 ] || fail "no shadow on the one below: $n pixels"
  grim "$dir/float.png"
}

# A tray dragged by its bare ground takes what belongs to it along and nothing else; a window dropped on it belongs.
# The rules are unit tests (src/groups_tests.blood); here the pointer, the drawing and the listing.
part_group() {
  local x y tx ty
  run --app "$(asker one)" --app "$(asker two)" --do 'app.move slab.1 40 100' --do 'app.move slab.2 1400 100' \
    --do 'group.new slab.1'
  until_ "a group round the first" "group 1: slab.1 at="
  until_ "both placed" "slab.1 running at=40,100 "
  until_ "the second apart" "slab.2 running at=1400,100 "
  settle
  # its bare ground under the window, below the window's own rim
  read -r x y <<<"$(at 250 448)"
  read -r tx ty <<<"$(at 250 748)"
  drag "$x" "$y" "$tx" "$ty"
  until_ "the tray takes its member" "slab.1 running at=40,400 "
  [ "$(place slab.2)" = "1400,100 480x320" ] || fail "one that does not belong moved: $(place slab.2)"
  settle
  move 2 60 520
  until_ "dropped in" "group 1: slab.1 slab.2 at="
  settle
  grim "$dir/group.png"
  # a step back over bare ground, then the tray by its lower side
  point "to 1800 900"
  press -M ctrl -k z -m ctrl
  until_ "the drop undone" "group 1: slab.1 at="
  local w h
  read -r x y w h <<<"$(plane | sed 's/.*group 1: slab.1 at=\([0-9-]*\),\([0-9-]*\) size=\([0-9]*\)x\([0-9]*\) .*/\1 \2 \3 \4/')"
  read -r x y <<<"$(at $((x + w / 2)) $((y + h - 2)))"
  # down: the tray is a margin round its member (it came in to the window's own size), so it cannot shrink by 40
  drag "$x" "$y" "$x" $((y + 40))
  until_ "its side resizes it" " size=${w}x$((h + 40)) "
}

checks objects "$@" -- cube float group
