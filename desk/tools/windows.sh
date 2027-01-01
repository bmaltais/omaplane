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
  # a mail program, made up: a further window of its own when a file is there
  entry test-mail Mail "$term -W 70x20 sh -c 'printf \"\\033]0;all the mail\\007\"; ls /usr/include; while while [ ! -e \"\$HOME/open\" ]; do sleep 0.2; done; rm \"\$HOME/open\"; do $term -W 40x10 sh -c \"seq 1 8; exec cat\" 2>/dev/null & done'"
}

windows() { await "$1" windows "$2"; }
super_e() { press -M logo -k e -m logo; }
shot() { grim "$out/$1.png"; }
# x,y,w,h of the card of the window named $1 in the view
card_of() { last windows | grep -o "\[$1 [0-9]*,[0-9]*,[0-9]*,[0-9]*" | cut -d' ' -f2; }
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
# card goes to its window (a minimised one comes back), and Esc leaves all as it was
part_group() {
  run --do 'app.close console' --do 'look Skylight' --do 'app.start test-one' --do 'app.start test-two' --do 'app.start test-three' \
    --do 'app.move slab.1 100 200' --do 'app.move slab.2 650 300' --do 'app.move slab.3 1200 400'
  until_ "they run" "slab.3 running"
  sleep 1.5
  settle
  # two halves by the keys and the offer: a snap group
  click 250 350
  await "the last has the keys" plane "keys=slab.1 "
  press -M logo -k Left -m logo
  await "a half, and the offer" menu "kind assist"
  settle
  local x y
  read -r x y <<<"$(last menu | grep -oE 'row second words [0-9]+,[0-9]+' | grep -oE '[0-9]+,[0-9]+$' | tr , ' ')"
  click "$x" "$y"
  await "the other half is taken" menu "open false"
  settle
  sleep 0.5
  shot group-tiled
  # (the third over both)
  super_e
  windows "spread" "up true rest true factor 1.0 "
  settle
  shot group-cards
  # (as high as each other, the one on the left ending where the other begins)
  local l r
  IFS=, read -r -a l <<<"$(card_of slab.1)"
  IFS=, read -r -a r <<<"$(card_of slab.2)"
  [ "${l[1]},${l[3]}" = "${r[1]},${r[3]}" ] && [ $((r[0] - l[0] - l[2])) -ge 0 ] && [ $((r[0] - l[0] - l[2])) -le 3 ] || fail "the halves are not side by side in one card: $(last windows)"
  # shellcheck disable=SC2046
  click $(there slab.3)
  windows "the third's card" "up false"
  await "has the keys" plane "keys=slab.3 "
  settle
  sleep 0.5
  shot group-under
  [ "$(differ "$out/group-tiled.png" "$out/group-under.png" "1920x1000+0+0")" -gt 0 ] || fail "the third does not lie over the halves"
  # the arrows have the card as one: both ways from the third lead to it and back
  super_e
  windows "again" "up true rest true"
  press -k Right
  press -k Left
  settle
  shot group-ringed
  press -k Return
  windows "Enter on the card" "up false"
  settle
  sleep 0.5
  # a press on the card's head brings both forward too
  super_e
  windows "a third time" "up true rest true"
  # shellcheck disable=SC2046
  click $(there slab.3)
  windows "the third again" "up false"
  settle
  super_e
  windows "and open" "up true rest true"
  local left top wide
  IFS=, read -r left top wide _ <<<"$(card_of slab.1)"
  click $((left + wide)) $((top - 20))
  windows "a press on the head" "up false"
  settle
  sleep 0.5
  shot group-forward
  [ "$(differ "$out/group-tiled.png" "$out/group-forward.png" "1920x1000+0+0")" = 0 ] || fail "not both came forward as they were"
}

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
  # a minimised one is among the cards, and a press on it brings it back
  press -M logo -k m -m logo
  await "one is minimised" plane "slab.1 parked"
  settle
  super_e
  windows "open with one minimised" "up true rest true"
  has "the minimised one is a card" windows "[slab.1 "
  settle
  shot rows-minimised
  # shellcheck disable=SC2046
  click $(there slab.1)
  windows "its card leaves" "up false"
  await "and brings it back" plane "keys=slab.1 "
  [[ "$(plane)" != *"slab.1 parked"* ]] || fail "still minimised: $(plane)"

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

# the mail window in $1 and $2 is the same right of x 1300, away from what comes over it, and above its corners,
# which a window of the plane smooths by a few pixels otherwise than one that fills
beneath() { [ "$(differ "$out/$1.png" "$out/$2.png" "620x$(($3 - 12))+1300+$4")" = 0 ] || fail "$5: the maximised one changed ($1, $2)"; }
# the whole of it, but for those corners
same() { [ "$(differ "$out/$1.png" "$out/$2.png" "1920x$(($3 - 12))+0+$4")" = 0 ] || fail "$5: not as it was ($1, $2)"; }
full() { [ "$(of slab.1 3)x$(of slab.1 4)" = "1920x$1" ] || fail "$2: not at its full size: $(place slab.1)"; }
normal() { [ "$(of slab.1 3)" -lt 900 ] || fail "$1: still large: $(place slab.1)"; }
mail_max() { # look, further options
  local look=$1
  shift
  rm -f "$HOME/open"
  run --do 'app.close console' --do "look $look" "$@" --do 'app.start test-mail' --do 'app.move slab.1 300 200'
  until_ "it runs" "slab.1 running"
  sleep 1.5
  settle
  click 700 500
  await "it has the keys" plane "keys=slab.1 "
  press -M logo -k f -m logo
  await "maximised" plane "large=slab.1 "
  sleep 1
  settle
}
further() {
  touch "$HOME/open"
  others "a further window"
  sleep 1
  settle
}
# a window other than the maximised one has the keys
others() {
  for _ in $(seq 100); do
    [[ "$(plane)" == *"keys=slab."* && "$(plane)" != *"keys=slab.1 "* ]] && return 0
    sleep 0.1
  done
  fail "$1: the new window has no keys: $(plane)"
}
another() {
  press -M logo -k space -m logo
  sleep 0.3
  press "three"
  sleep 0.3
  press -k Return
  others "another app"
  sleep 1
  settle
}

# the right edge of the maximised window, under its title bar and above its corners: what comes over it is in the
# middle (Skylight's search flyout and its shadow reach 1676, and are there a moment after Enter), so none of it may
# change, not in one picture
edge() { echo "220x$((high - 40))+1700+$((low + 10))"; }
# pictures 0.05, 0.15, 0.3 and 0.6 s after what was just done, each like `ref` at that edge
watch() { # name, what
  local t
  for t in 0.05 0.1 0.15 0.3; do
    sleep "$t"
    shot "$1-$t"
  done
  for t in 0.05 0.1 0.15 0.3; do
    [ "$(differ "$out/$ref.png" "$out/$1-$t.png" "$(edge)")" = 0 ] || fail "$2: the maximised one moved or changed ($1-$t)"
  done
}
# a press on what is at x y, watched
pressed() { # name, x, y, what
  point "to $2 $3"
  point down
  echo up >&3
  watch "$1" "$4"
  settle
}
menu_row() { last menu | grep -oE "row $1 [0-9]+,[0-9]+" | grep -oE '[0-9]+,[0-9]+$' | tr , ' '; }
# Settings by the line of a menu, which `button` at x y opens
settings_by() { # name, button, x, y, the line, what
  local x y
  point "to $3 $4"
  point "${2}down"
  point "${2}up"
  settle
  read -r x y <<<"$(menu_row "$5")"
  pressed "$1" "${x:-0}" "${y:-0}" "$6"
  await "$6: Settings has the keys" plane "keys=slab."
  [[ "$(plane)" != *"keys=slab.1 "* ]] || fail "$6: the keys stayed with the maximised one: $(plane)"
  full "$high" "$6"
}
close_top() { # name, what
  wtype -M logo -k w -m logo
  watch "$1" "$2"
  settle
  await "$2: the maximised one has the keys" plane "keys=slab.1 "
}

swap_in() {
  # "a right click on the taskbar, Taskbar settings": Settings comes over the maximised window, which stays
  local look=$1 high low ref button bx by line
    high=1000 low=32 button=r bx=300 by=1056 line='Taskbar settings'
    [ "$look" = Skylight ] || high=929 low=62 bx=926 by=1040 line='Dock Settings…'
    mail_max "$look"
    ref="$look-s-max"
    shot "$ref"
    settings_by "$look-s-open" "$button" "$bx" "$by" "$line" "$look, $line"
    say "$look settings: $(plane | grep -o '| slab.2.*')"
    shot "$look-s-open"
    # open already, behind the maximised one: to the front
    click 1760 500
    await "$look: a press brings the maximised one up" plane "keys=slab.1 "
    settle
    # Glass's dock has grown by Settings' icon: its divider is further right
    [ "$look" = Skylight ] || bx=962
    settings_by "$look-s-again" "$button" "$bx" "$by" "$line" "$look, $line with Settings behind"
    close_top "$look-s-closed" "$look, Settings closed"
    if [ "$look" = Glass ]; then
      settings_by "$look-s-sign" "" 30 15 'Settings…' "Glass, the menu's Settings"
      # maximised itself, then closed
      press -M logo -k f -m logo
      sleep 1
      settle
      close_top "$look-s-big" "$look, the maximised Settings closed"
    fi
    # a further window of the same app, and another app's
    touch "$HOME/open"
    watch "$look-s-further" "$look, a further window"
    others "$look, a further window"
    settle
    close_top "$look-s-further-closed" "$look, a further window closed"
    press -M logo -k space -m logo
    press "three"
    wtype -k Return
    watch "$look-s-another" "$look, another app"
    settle
}

# with nothing maximised, Settings comes over the others and none of them moves
part_plain() {
  local look ref button bx by line x y
  for look in Skylight Glass; do
    button=r bx=300 by=1056 line='Taskbar settings'
    [ "$look" = Skylight ] || bx=926 by=1040 line='Dock Settings…'
    run --do 'app.close console' --do "look $look" --do 'app.start test-one' --do 'app.start test-two' --do 'app.move slab.1 1450 150' --do 'app.move slab.2 1450 620'
    until_ "they run" "slab.2 running"
    sleep 1.5
    click 1000 500
    await "the desk has the keys" plane "keys= "
    settle
    ref="$look-plain"
    shot "$ref"
    point "to $bx $by"
    point "${button}down"
    point "${button}up"
    settle
    read -r x y <<<"$(menu_row "$line")"
    point "to ${x:-0} ${y:-0}"
    point down
    echo up >&3
    local t
    for t in 0.05 0.1 0.15 0.3; do
      sleep "$t"
      shot "$look-plain-$t"
    done
    # the two windows themselves (the shadow of the one last used gets lighter)
    for t in 0.05 0.1 0.15 0.3; do
      local at
      for at in 1450+160 1450+630; do
        [ "$(differ "$out/$ref.png" "$out/$look-plain-$t.png" "380x250+$at")" = 0 ] || fail "$look: Settings opened and a window moved ($look-plain-$t, $at)"
      done
    done
  done
}
part_swapsky() { swap_in Skylight; }
part_swapglass() { swap_in Glass; }

stays_in() {
  # a further window of the same app, another app, and back: the maximised one keeps its size under them
  local look=$1 high=929 low=62
    [ "$look" = Glass ] || high=1000 low=32
    mail_max "$look"
    shot "$look-max"
    further
    shot "$look-child"
    full "$high" "a further window"
    beneath "$look-max" "$look-child" "$high" "$low" "a further window"
    # closed, the maximised one is still there and has the keys
    press -M logo -k w -m logo
    await "closed, the maximised one has the keys" plane "keys=slab.1 "
    full "$high" "closed"
    settle
    shot "$look-closed"
    same "$look-max" "$look-closed" "$high" "$low" "closed"
    further
    another
    shot "$look-other"
    full "$high" "another app"
    beneath "$look-max" "$look-other" "$high" "$low" "another app"
    # pressed, it comes over the others, which lie behind it
    click 60 500
    await "a press brings it up" plane "keys=slab.1 "
    settle
    shot "$look-back"
    same "$look-max" "$look-back" "$high" "$low" "brought up"
    # its own maximise key, pressed while it lies, gives it its normal size at its place
    press -M logo -k f -m logo
    sleep 1
    settle
    normal "Super+F on the one brought up"
    [ "$(of slab.1 1),$(of slab.1 2)" = "300,200" ] || fail "not at its place: $(place slab.1)"
}

part_staysglass() { stays_in Glass; }
part_stayssky() { stays_in Skylight; }

part_ways() {
  # the other ways to and from it
  mail_max Glass
  further
  # its title bar dragged: it comes off at its normal size
  drag 900 47 960 400
  sleep 1
  settle
  normal "dragged off by its bar"
  shot dragged
  click 1800 700
  await "the desk has the keys" plane "keys= "
  press -M ctrl -k z -m ctrl
  sleep 1
  settle
  full 929 "undo of the drag off"
  mail_max Skylight
  # minimised and back by its icon it is maximised still, and a further window then comes over it
  press -M logo -k m -m logo
  await "minimised" plane "slab.1 parked"
  settle
  local x y
  read -r x y <<<"$(last dock | grep -oE '\[Mail:1\*? [0-9]+,[0-9]+' | grep -oE '[0-9]+,[0-9]+' | tr , ' ')"
  click "${x:-0}" "${y:-0}"
  await "its icon brings it back maximised" plane "large=slab.1 "
  sleep 1
  settle
  further
  full 1000 "a further window over one brought back"
  # the setting off: it steps back to its place, and the new one is seen on top
  mail_max Glass --do 'setting.set desk.maximised_stays 0'
  further
  shot off
  normal "with the setting off"
}

# a snapped window resized by its edge is drawn anew at once (a stale picture fails the part at its end)
part_edge() {
  run --do 'app.close console' --do 'look Skylight' --do 'app.start test-one'
  until_ "it runs" "slab.1 running"
  sleep 1.5
  click 960 400
  await "it has the keys" plane "keys=slab.1"
  press -M logo -k Right -m logo
  await "in the right half" plane "slab.1 running at=960,32 size=960x1000"
  press -k Escape
  click 1500 500
  sleep 1
  point "to 958 500"
  point down
  point "to 860 500"
  sleep 1
  point up
  await "its left edge was dragged" plane "slab.1 running at=862,32 size=1058x1000"
}

# over a maximised window, one back from the dock comes over the one it lies on, and neither of those moves for it
back_in() { # look
  local look=$1 t
  run --do 'app.close console' --do "look $look" --agents all --do 'app.start test-two'
  until_ "it runs" "slab.1 running"
  build/desk 'do' 'app.maximize slab.1' >/dev/null || fail "$look: not maximised"
  build/desk settled >/dev/null
  build/desk 'do' 'app.start test-one' >/dev/null
  until_ "a second one" "slab.2 running"
  build/desk 'do' 'app.start test-three' >/dev/null
  until_ "a third" "slab.3 running"
  build/desk 'do' 'app.move slab.2 300 200' >/dev/null
  build/desk 'do' 'app.move slab.3 480 320' >/dev/null
  build/desk 'do' 'app.park slab.3' >/dev/null || fail "$look: not minimised"
  sleep 1.2
  settle
  shot "$look-parked"
  build/desk 'do' 'app.go slab.3' >/dev/null || fail "$look: not back"
  for t in 0.05 0.1 0.15 0.3; do
    sleep "$t"
    shot "$look-back-$t"
    # at their words, by which a movement is seen: the second's above its cursor, and the maximised one's clear of shadows
    [ "$(differ "$out/$look-parked.png" "$out/$look-back-$t.png" 24x170+301+236)" = 0 ] || fail "$look: the one under it moved ($t)"
    [ "$(differ "$out/$look-parked.png" "$out/$look-back-$t.png" 200x500+5+300)" = 0 ] || fail "$look: the maximised one moved ($t)"
  done
  sleep 1
  has "it is back" plane "slab.3 running"
}
part_backsky() { back_in Skylight; }
part_backglass() { back_in Glass; }

# maximised on a 3D desk and left there for another app, it lies whole at its place when the desk is made flat
part_madeflat() {
  run --do 'app.close console' --do 'look Recessed' --agents all --do 'app.start test-one'
  until_ "it runs" "slab.1 running"
  build/desk 'do' 'app.maximize slab.1' >/dev/null || fail "not maximised"
  build/desk settled >/dev/null
  # a second one, so that the first no longer fills the view, and the view well away from there
  build/desk 'do' 'app.start test-two' >/dev/null
  until_ "a second one" "slab.2 running"
  sleep 1
  build/desk 'do' 'view.pan 0 900' >/dev/null || fail "not moved"
  sleep 1.5
  build/desk 'do' 'look Glass' >/dev/null || fail "no Glass"
  sleep 2
  settle
  [ "$(place slab.1)" = "0,62 1920x929" ] || fail "made flat: $(place slab.1)"
}

# Skylight's show desktop moves its windows off and back: by the sliver at the far corner, a picture on the way each
# time
part_showdesk() {
  local way
  run --do 'app.close console' --do 'look Skylight' --do 'app.start test-one' --do 'app.start test-two' --do 'app.move slab.1 500 300' --do 'app.move slab.2 1400 500'
  until_ "they run" "slab.2 running"
  sleep 1.5
  settle
  shot desk-windows
  for way in off back; do
    click 1915 1056
    sleep 0.07
    shot "desk-$way-way"
    sleep 1
    shot "desk-$way"
  done
  [ "$(differ "$out/desk-windows.png" "$out/desk-off.png" 1920x1000+0+0)" -gt 100000 ] || fail "the windows did not go"
  [ "$(differ "$out/desk-off-way.png" "$out/desk-off.png" 1920x1000+0+0)" -gt 1000 ] || fail "they went without a movement"
  [ "$(differ "$out/desk-off-way.png" "$out/desk-windows.png" 1920x1000+0+0)" -gt 1000 ] || fail "nothing had moved on the way off"
  [ "$(differ "$out/desk-back-way.png" "$out/desk-back.png" 1920x1000+0+0)" -gt 1000 ] || fail "they came without a movement"
}

checks windows "$@" -- view group more staysglass stayssky madeflat ways plain swapsky swapglass rows edge showdesk backsky backglass
