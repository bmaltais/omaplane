#!/usr/bin/env bash
# Snap layouts on a flat desktop, in a hidden sway: the pane under the maximise key, the bar a drag to the top
# brings, a half at the edge and back to the former size, undo, the action, and a look without layouts. Where the
# zones lie is a unit test (kit/src/snap_tests.blood).
#   tools/snap.sh [OUT]
# shellcheck disable=SC2329  # the parts are run by name, by window.sh's checks
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

term='foot -o csd.preferred=none -o pad=0x0'
sky=(--do 'app.close console' --do 'look Skylight')
entries() {
  entry test-one One "$term -W 70x20 sh -c 'printf \"\\033]0;first words\\007\"; seq 1 15; exec cat'"
  entry test-two Two "$term -W 70x20 sh -c 'printf \"\\033]0;second words\\007\"; ls /usr/include; exec cat'"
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
  settle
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
  point up
  stands 2 "640,32 640x1000" "a third from the bar"
  settle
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

checks snap "$@" -- pane bar night none
