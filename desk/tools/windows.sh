#!/usr/bin/env bash
# All windows of a flat desktop spread out (`view.windows`), in a hidden sway: by its keys, pointed at and pressed,
# left again, a window that comes and one that goes meanwhile, and a filled one among the others. Where the windows
# go is a unit test (src/spread_tests.blood).
#   tools/windows.sh [OUT]
# shellcheck disable=SC2329,SC2016  # the parts are run by name, by window.sh's checks
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"

term='foot -o csd.preferred=none -o pad=0x0'
glass=(--do 'app.close console' --do 'look Glass')
entries() {
  entry test-one One "$term -W 70x20 sh -c 'printf \"\\033]0;first words\\007\"; seq 1 15; exec cat'"
  entry test-two Two "$term -W 70x20 sh -c 'printf \"\\033]0;second words\\007\"; ls /usr/include; exec cat'"
  entry test-late Late "sh -c 'sleep 6; exec $term -W 60x18'"
  entry test-short Short "$term -W 50x14 sh -c 'sleep 9'"
  entry test-three Three "$term -W 60x18 sh -c 'printf \"\\033]0;third words\\007\"; seq 100 120; exec cat'"
}

windows() { await "$1" windows "$2"; }
super_e() { press -M logo -k e -m logo; }
shot() { grim "$out/$1.png"; }
# the middle of the window named $1 in the view
there() {
  last windows | grep -o "\[$1 [0-9]*,[0-9]*,[0-9]*,[0-9]*" | cut -d' ' -f2 | awk -F, '{printf "%d %d", $1 + $3 / 2, $2 + $4 / 2}'
}

part_view() {
  # on top of one another
  run "${glass[@]}" --do 'app.start test-one' --do 'app.start test-two' --do 'app.start test-three' \
    --do 'app.move slab.1 300 200' --do 'app.move slab.2 520 330' --do 'app.move slab.3 720 450'
  until_ "they run" "slab.3 running"
  sleep 1.5
  settle
  shot before
  local was keys_were
  click 600 500
  await "a window has the keys" plane "keys=slab."
  settle
  was=$(plane | grep -o '| slab.*')
  keys_were=$(plane | grep -o 'keys=[^ ]*')
  super_e
  windows "Super+E spreads them" "up true rest true"
  settle
  shot spread
  has "three of them" windows "[slab.3 "
  local x y
  read -r x y <<<"$(there slab.1)"
  point "to $x $y"
  windows "pointed at" "chosen slab.1"
  settle
  shot pointed
  press -k Escape
  windows "Esc leaves" "up false"
  settle
  [ "$(plane | grep -o 'keys=[^ ]*')" = "$keys_were" ] || fail "Esc: the keys were $keys_were: $(plane)"
  shot back
  [ "$(plane | grep -o '| slab.*')" = "$was" ] || fail "a window moved or changed its size: $was, now $(plane)"
  # by the Mac's key on the bare desktop, walked with the arrows, taken with Enter
  press -M ctrl -k Up -m ctrl
  has "Ctrl+Up is the app's while it has the keys" windows "up false"
  click 1700 500
  await "the desk has the keys" plane "keys= "
  press -M ctrl -k Up -m ctrl
  windows "Ctrl+Up on the desktop" "up true rest true"
  press -k Right
  press -k Right
  has "an arrow chooses" windows "chosen slab."
  local chosen
  chosen=$(last windows | grep -o 'chosen [^ ]*' | cut -d' ' -f2)
  press -k Return
  windows "Enter goes there" "up false"
  await "it has the keys" plane "keys=$chosen "
  # pressed on
  super_e
  windows "open again" "up true rest true"
  settle
  read -r x y <<<"$(there slab.1)"
  click "$x" "$y"
  windows "a press leaves" "up false"
  await "the pressed one has the keys" plane "keys=slab.1 "
  # a minimised one stays in the dock and is not among them; its icon brings it back and leaves the view
  press -M logo -k m -m logo
  await "one is minimised" plane "slab.1 parked"
  settle
  super_e
  windows "open with one minimised" "up true rest true"
  [[ "$(last windows)" != *"[slab.1 "* ]] || fail "the minimised one is among them: $(last windows)"
  settle
  read -r x y <<<"$(last dock | grep -oE '\[One:1\*? [0-9]+,[0-9]+' | grep -oE '[0-9]+,[0-9]+' | tr , ' ')"
  click "${x:-0}" "${y:-0}"
  windows "the dock leaves" "up false"
  await "and does what it does" plane "keys=slab.1 "
  # the search finds it by the Mac's name too
  settle
  press -M logo -k space -m logo
  press "mission"
  has "found" search "Show all windows"
  press -k Return
  windows "and opens it" "up true rest true"
}

part_more() {
  # one comes while the view is open, and one goes
  run "${glass[@]}" --do 'app.start test-one' --do 'app.start test-short' --do 'app.start test-late'
  until_ "they run" "slab.2 running"
  sleep 0.5
  settle
  super_e
  windows "open" "up true rest true"
  has "the late one is not there yet" plane "slab.3 silent"
  windows "the one that came is taken in" "[slab.3 "
  windows "at rest with it" "up true rest true"
  settle
  shot came
  for _ in $(seq 100); do [[ "$(last windows)" == *"[slab.2 "* ]] || break; sleep 0.1; done
  [[ "$(last windows)" != *"[slab.2 "* ]] || fail "the one that went is still there: $(last windows)"
  windows "open still, at rest" "up true rest true"
  settle
  shot gone
  press -k Escape
  windows "back" "up false"
  settle
  # filled, among the others
  run "${glass[@]}" --do 'app.start test-one' --do 'app.start test-two' --do 'app.move slab.1 300 200' --do 'app.move slab.2 700 350'
  until_ "they run" "slab.2 running"
  sleep 1
  click 900 500
  await "it has the keys" plane "keys=slab.2 "
  press -M logo -k f -m logo
  await "maximised" plane "large=slab.2 "
  sleep 1
  settle
  shot filled
  super_e
  windows "with a filled one" "up true rest true"
  settle
  shot filled-spread
  press -k Escape
  windows "back" "up false"
  settle
  shot filled-back
  await "still filled" plane "large=slab.2 "
  # a press on the wallpaper leaves, and the desk's icons come back
  mkdir -p "$HOME/Desktop" && echo a >"$HOME/Desktop/made-for-the-check.txt"
  run "${glass[@]}" --do 'app.start test-one' --do 'app.start test-two'
  until_ "they run" "slab.2 running"
  sleep 1
  settle
  super_e
  windows "open" "up true rest true"
  click 40 40
  windows "a press beside them leaves" "up false"
}

# as the Windows-like look has them: even rows of cards, each as high as the others, over a veil; a press on a
# card goes to its window, and Esc leaves all as it was
part_rows() {
  run --do 'app.close console' --do 'look Skylight' --do 'app.start test-one' --do 'app.start test-two' --do 'app.start test-three'
  until_ "they run" "slab.3 running"
  sleep 1.5
  settle
  shot rows-before
  super_e
  windows "spread" "up true rest true factor 1.0 "
  settle
  shot rows
  local high
  high=$(last windows | grep -o '\[slab\.[0-9]* [0-9]*,[0-9]*,[0-9]*,[0-9]*' | awk -F, '{print $4}' | sort -u | wc -l)
  [ "$high" = 1 ] || fail "not one height: $(last windows)"
  [ "$(differ "$out/rows-before.png" "$out/rows.png" "400x300+0+0")" -gt 0 ] || fail "no veil over the desktop"
  press -k Escape
  windows "left" "up false"
  settle
  super_e
  windows "again" "up true rest true"
  # shellcheck disable=SC2046
  click $(there slab.1)
  windows "a press on a card leaves" "up false"
  await "and goes to its window" plane "focus=slab.1 "

  # one that fills the screen is a card like the others, and a card's close key closes its window in the view
  local x y
  run --do 'app.close console' --do 'look Skylight' --do 'app.start test-one' --do 'app.start test-two'
  until_ "they run" "slab.2 running"
  sleep 1.5
  settle
  read -r x y <<<"$(at "$(of slab.2 1)" "$(of slab.2 2)")"
  double $((x + $(of slab.2 3) / 2)) $((y - 16))
  await "filled" plane "large=slab.2 "
  settle
  super_e
  windows "with a filled one" "up true rest true"
  settle
  shot rows-filled
  # shellcheck disable=SC2046
  point "to $(last windows | grep -o '\[slab\.1 [0-9,]*' | cut -d' ' -f2 | awk -F, '{printf "%d %d", $1 + $3 - 20, $2 - 20}')"
  settle
  shot rows-shut
  point down
  point up
  holds "the close key closes its window" eval '[[ "$(last windows)" != *"[slab.1 "* ]]'
  windows "and the view stays" "up true rest true"
}

checks windows "$@" -- view more rows
