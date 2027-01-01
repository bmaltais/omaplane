#!/usr/bin/env bash
# Snap layouts on a flat desktop, in a hidden sway: the pane under the maximise key, the bar a drag to the top
# brings, a half at the edge and back to the former size, undo, the action, a look without layouts, and the offer
# of the other windows for the zones a snap leaves free, and the shared edge of a snap group. Where the zones lie is a unit test
# (kit/src/snap_tests.blood).
#   tools/snap.sh [OUT]
# shellcheck disable=SC2329  # the parts are run by name, by window.sh's checks
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"

term='foot -o csd.preferred=none -o pad=0x0'
sky=(--do 'app.close console' --do 'look Skylight')
entries() {
  entry test-one One "$term -W 70x20 sh -c 'printf \"\\033]0;first words\\007\"; seq 1 15; exec cat'"
  entry test-two Two "$term -W 70x20 sh -c 'printf \"\\033]0;second words\\007\"; ls /usr/include; exec cat'"
  entry test-three Three "$term -W 70x20 sh -c 'printf \"\\033]0;third words\\007\"; seq 40 55; exec cat'"
}
# the offer of the other windows is up; Esc ends it
offered() { await "$1: the offer" menu "open true kind assist"; settle; }
no_offer() { await "$1: no offer" menu "open false"; settle; }
ended() { offered "$1"; press -k Escape; no_offer "Esc"; }
# the middle of the card of the window titled $1
card() { last menu | grep -oE "row $1 [0-9]+,[0-9]+" | grep -oE '[0-9]+,[0-9]+$' | tr , ' '; }
press_card() {
  local x y
  read -r x y <<<"$(card "$1")"
  point "to $x $y"
  point down
  point up
}

shot() { grim "$out/$1.png"; }
# waits until slab.$1 stands at $2 (x,y wxh)
stands() {
  for _ in $(seq 100); do
    [ "$(place "slab.$1")" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$3: slab.$1 at $(place "slab.$1"), not $2"
}
# the middle of the maximise key of slab.$1
key_of() { echo "$(($(of "slab.$1" 1) + $(of "slab.$1" 3) - 69)) $(($(of "slab.$1" 2) - 16))"; }
# takes slab.$1 by its title bar and carries it to $2 $3, without letting go
carry() {
  local x y
  x=$(($(of "slab.$1" 1) + 120)) y=$(($(of "slab.$1" 2) - 16))
  point "to $x $y"
  point down
  point "to $(((x + $2) / 2)) $(((y + $3) / 2))"
  point "to $2 $3"
  sleep 0.2
  point "to $2 $3"
  settle
}
open_two() { # look's options
  run "$@" --do 'app.start test-one' --do 'app.start test-two' --do 'app.move slab.1 300 200' --do 'app.move slab.2 700 450'
  until_ "they run" "slab.2 running"
  sleep 1.5
  settle
}

part_pane() {
  local x y px py was
  open_two "${sky[@]}"
  was=$(place slab.2)
  read -r x y <<<"$(key_of 2)"
  point "to $x $y"
  await "the pane opens at the key" menu "Layout 1, zone 1"
  settle
  shot pane
  px=$((x - 172)) py=$((y + 16))
  # quarters, the one at the bottom right
  point "to $((px + 13 + 110 + 74)) $((py + 13 + 76 + 49))"
  settle
  shot pane-pointed
  point down
  point up
  stands 2 "960,548 960x484" "a quarter from the pane"
  ended "a quarter"
  shot quarter
  # dragged off, it has its former size
  carry 2 900 500
  point up
  settle
  [ "$(of slab.2 3)x$(of slab.2 4)" = "${was#* }" ] || fail "its former size: $(place slab.2), was $was"
  # the action, and undo takes it back
  was=$(place slab.2)
  click 1800 700
  await "the desk has the keys" plane "keys= "
  press -M ctrl -k z -m ctrl
  stands 2 "960,548 960x484" "undo of the drag off"
  run "${sky[@]}" --do 'app.start test-one' --do 'app.move slab.1 300 200'
  until_ "it runs" "slab.1 running"
  sleep 1
  settle
  was=$(place slab.1)
  click 600 500
  await "the window has the keys" plane "keys=slab.1 "
  press -M logo -k z -m logo
  await "Super+Z opens the pane" menu "Layout 1, zone 1"
  settle
  shot superz
  press -k Escape
  read -r x y <<<"$(key_of 1)"
  point "to $x $y"
  await "again at the key" menu "Layout 1, zone 1"
  settle
  # a wide middle: the narrow one at the right
  point "to $((x - 172 + 13 + 220 + 85)) $((y + 16 + 13 + 76 + 32))"
  settle
  point down
  point up
  stands 1 "1387,32 533x1000" "the right of the wide middle"
  # no other window: nothing is offered
  no_offer "one window alone"
  click 100 700
  await "the desk has the keys" plane "keys= "
  press -M ctrl -k z -m ctrl
  stands 1 "$was" "undo of the snap"
  # a filled window's key opens it too
  click 600 500
  await "the window has the keys" plane "keys=slab.1 "
  press -M logo -k f -m logo
  await "maximised" plane "large=slab.1 "
  sleep 1
  settle
  point "to 1851 16"
  await "the pane at a filled window's key" menu "Layout 1, zone 1"
  settle
  shot pane-filled
  # held in at the screen's right edge: the left half
  point "to $((1920 - 8 - 344 + 13 + 23)) $((32 + 13 + 32))"
  settle
  point down
  point up
  stands 1 "0,32 960x1000" "a filled one to a half"
  rests "nothing drawn at rest"
}

part_bar() {
  local was
  open_two "${sky[@]}"
  was=$(place slab.2)
  carry 2 900 300
  shot far
  # the bar: 674 by 90 at 623 24; the middle of three columns
  point "to 905 69"
  settle
  point "to 905 69"
  settle
  shot bar
  # the window is a small picture under the bar: where it stood there is none of its dark content
  [[ "$(magick "$out/bar.png" -crop 200x100+850+320 +repage -format '%[fx:int(255*mean)]' info:)" -gt 100 ]] || fail "the dragged window keeps its size over the bar"
  point up
  stands 2 "640,32 640x1000" "a third from the bar"
  ended "a third"
  shot third
  carry 2 900 500
  point up
  settle
  [ "$(of slab.2 3)x$(of slab.2 4)" = "${was#* }" ] || fail "its former size: $(place slab.2), was $was"
  # between two zones of the bar: nothing
  was=$(place slab.2)
  carry 2 740 69
  point up
  settle
  [ "$(of slab.2 3)x$(of slab.2 4)" = "${was#* }" ] || fail "between two layouts it was tiled: $(place slab.2)"
  # the left edge: the half, as before the bar, its pane seen meanwhile
  carry 2 0 500
  shot edge
  point up
  stands 2 "0,32 960x1000" "a half at the edge"
  ended "a half"
  carry 2 900 500
  point up
  settle
  # the top edge above the bar still fills
  carry 2 960 0
  shot top
  point up
  stands 2 "0,32 1920x1000" "the screen at the top edge"
  rests "the bar is gone"
}

part_close() {
  local x y
  open_two "${sky[@]}"
  carry 2 0 500
  point up
  offered "a half"
  read -r x y <<<"$(card "first words")"
  point "to $x $y"
  settle
  # the close key at the end of the card's title row
  point "to $((x + 193)) $((y - 155))"
  settle
  shot assist-close
  point down
  point up
  no_offer "its only card closed"
  settle
  [[ "$(plane) " != *"slab.1 "* ]] || fail "the card's close key left its window: $(plane)"
}

part_night() {
  local x y
  open_two "${sky[@]}" --change app.night=1
  read -r x y <<<"$(key_of 2)"
  point "to $x $y"
  await "the pane opens at the key" menu "Layout 1, zone 1"
  point "to $((x - 172 + 36)) $((y + 16 + 45))"
  settle
  shot night-pane
  press -k Escape
  carry 2 710 69
  shot night-bar
  point "to 0 500"
  settle
  shot night-edge
  point up
  stands 2 "0,32 960x1000" "a half at the edge by night"
  offered "by night"
  shot night-assist
  read -r x y <<<"$(card "first words")"
  point "to $x $y"
  settle
  shot night-assist-pointed
}

part_assist() {
  local x y px py third
  run "${sky[@]}" --do 'app.start test-one' --do 'app.start test-two' --do 'app.start test-three' \
    --do 'app.move slab.1 300 200' --do 'app.move slab.2 700 450' --do 'app.move slab.3 1100 250'
  until_ "they run" "slab.3 running"
  sleep 1.5
  settle
  third=$(place slab.3)
  # a half: the two others are offered in the other one, the pointer on one rings it
  carry 2 0 500
  point up
  stands 2 "0,32 960x1000" "a half at the edge"
  offered "a half"
  [[ "$(last menu)" == *"row first words"* && "$(last menu)" == *"row third words"* ]] || fail "not the two others: $(last menu)"
  [[ "$(last menu)" != *"row second words"* ]] || fail "the snapped one is offered: $(last menu)"
  shot assist
  read -r x y <<<"$(card "third words")"
  point "to $x $y"
  settle
  shot assist-pointed
  # past the menu's own wait on a row pointed at
  sleep 1
  settle
  rests "nothing drawn at rest with the offer up"
  # a press on a card: that window takes the other half, and the screen is full
  press_card "first words"
  stands 1 "960,32 960x1000" "the other half from its card"
  no_offer "the screen is full"
  shot both
  rests "two halves at rest"
  # a press beside the cards ends it and moves nothing
  carry 2 900 500
  point up
  settle
  carry 1 1500 500
  point up
  settle
  carry 2 0 500
  point up
  offered "a half again"
  click 1100 900
  no_offer "a press beside"
  [ "$(place slab.3)" = "$third" ] || fail "a press beside moved one: $(place slab.3), was $third"
  # so does a key
  press -M logo -k z -m logo
  settle
  press -k Escape
  carry 2 900 500
  point up
  settle
  carry 2 0 500
  point up
  offered "a half a third time"
  press -k a
  settle
  offered "a letter is left alone"
  # the arrows choose a card, Enter takes it
  press -k Right
  settle
  shot assist-keys
  press -k Return
  stands 1 "960,32 960x1000" "a card taken by the keys"
  no_offer "the screen is full by the keys"
  # quarters: the zones fill one after another, from the pane under the maximise key
  carry 2 900 500
  point up
  settle
  read -r x y <<<"$(key_of 2)"
  point "to $x $y"
  await "the pane opens at the key" menu "Layout 1, zone 1"
  settle
  px=$((x - 172)) py=$((y + 16))
  [ "$px" -lt 1568 ] || px=1568
  [ "$px" -gt 8 ] || px=8
  point "to $((px + 13 + 110 + 74)) $((py + 13 + 76 + 49))"
  settle
  point down
  point up
  stands 2 "960,548 960x484" "a quarter from the pane"
  offered "three quarters free"
  shot assist-quarters
  press_card "first words"
  stands 1 "0,32 960x484" "the first free quarter"
  offered "two quarters free"
  [[ "$(last menu)" != *"row first words"* ]] || fail "the one just put is offered again: $(last menu)"
  shot assist-quarters-next
  press_card "third words"
  stands 3 "960,32 960x484" "the second quarter"
  no_offer "no window left"
  rests "three quarters at rest"
  # a minimised window is not offered
  open_two "${sky[@]}"
  # by its title bar's key
  click "$(($(of slab.1 1) + $(of slab.1 3) - 115))" "$(($(of slab.1 2) - 16))"
  sleep 1
  settle
  carry 2 0 500
  point up
  stands 2 "0,32 960x1000" "a half beside a minimised one"
  settle
  sleep 1
  shot minimised
  # no menu has been up in this desk: there is no line of one at all
  [[ "$(last menu)" != *"open true"* ]] || fail "a minimised window is offered: $(last menu)"
}

part_none() {
  local x y was
  # a look without layouts: no bar, its own places at its key
  open_two --do 'app.close console' --do 'look Glass'
  was=$(place slab.2)
  carry 2 905 69
  shot glass-drag
  point up
  settle
  [ "$(of slab.2 3)x$(of slab.2 4)" = "${was#* }" ] || fail "Glass tiled it: $(place slab.2)"
}

# a snapped window that is maximised and restored stands where it was snapped, and Win+Down goes on to the quarter
part_restore() {
  local x y
  run "${sky[@]}" --do 'app.start test-one' --do 'app.move slab.1 300 200'
  until_ "it runs" "slab.1 running"
  sleep 1
  settle
  click 600 500
  await "the window has the keys" plane "keys=slab.1 "
  press -M logo -k Left -m logo
  stands 1 "0,32 960x1000" "Win+Left"
  press -k Escape
  sleep 0.5
  settle
  read -r x y <<<"$(key_of 1)"
  click "$x" "$y"
  await "maximised" plane "large=slab.1 "
  sleep 1
  settle
  press -M logo -k Down -m logo
  stands 1 "0,32 960x1000" "restored from the maximise"
  sleep 0.5
  settle
  press -M logo -k Down -m logo
  stands 1 "0,548 960x484" "Win+Down again"
}

# where slab.$1 begins and ends across
span() { echo "$(of "slab.$1" 1) $(($(of "slab.$1" 1) + $(of "slab.$1" 3)))"; }
# slab.2 ends where slab.1 begins, and the two fill the screen
meet() {
  local a b c d
  settle
  read -r a b <<<"$(span 2)"
  read -r c d <<<"$(span 1)"
  [ "$a $b $d" = "0 $c 1920" ] || fail "$1: a gap or an overlap: $(place slab.2) and $(place slab.1)"
}

# two halves are a group: their shared edge sizes both, to the least size of either
part_group() {
  local x least
  open_two "${sky[@]}"
  carry 2 0 500
  point up
  offered "a half"
  press_card "first words"
  stands 1 "960,32 960x1000" "the other half from its card"
  settle
  # the edge, slowly
  point "to 959 500"
  point down
  for x in 990 1030 1100 1170 1200; do
    point "to $x 500"
    sleep 0.2
    meet "the edge at $x"
  done
  shot group-wide
  point up
  [ "$(of slab.2 3)" -gt 1180 ] && [ "$(of slab.1 3)" -lt 740 ] || fail "the edge did not size both: $(place slab.2), $(place slab.1)"
  meet "let go of"
  # again, and past the least size of each (the rim is outside the window last taken, slab.1)
  x=$(of slab.1 1)
  point "to $((x - 1)) 500"
  point down
  point "to 10 500"
  sleep 0.5
  meet "at the left one's least"
  least=$(of slab.2 3)
  [ "$least" -ge 80 ] && [ "$least" -lt 500 ] || fail "the left one's least: $(place slab.2)"
  shot group-least-left
  point "to 1915 500"
  sleep 0.5
  meet "at the right one's least"
  [ "$(of slab.1 3)" -ge 80 ] && [ "$(of slab.1 3)" -lt 500 ] || fail "the right one's least: $(place slab.1)"
  shot group-least-right
  point "to 960 500"
  point up
  meet "back in the middle"
  rests "a group at rest"
}

checks snap "$@" -- pane bar night none assist restore group close
