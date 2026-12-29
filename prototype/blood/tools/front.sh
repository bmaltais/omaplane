#!/usr/bin/env bash
# The search and the right-click menu, in hidden sways. What the search finds in which order, what a menu holds
# and where it lies are unit tests (src/search_tests.blood, src/menu_state_tests.blood).
#   tools/front.sh [OUT]
# shellcheck disable=SC2329  # the parts are run by name, by window.sh's checks
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

term='foot -o csd.preferred=none -o pad=0x0 -W 50x14'
entries() {
  # each part's home is its own, and so is what its terminal was sent
  entry test-alpha 'Alpha Shell' "$term sh -c 'exec python3 -I $here/tools/termlog.py \$HOME/alpha.log'"
  entry test-bravo 'Bravo Notes' "$term bash --norc"
}

front() { await "$1" front "$2"; }
shown() { front "$1: the search is not up" "shown true t 1.0 "; }
hidden() { front "$1: the search did not go" "shown false t 0.0 "; }
keys() { await "$2: the keys" plane "keys=$1 "; }
super_space() { press -M logo -k space -m logo; }
unheard() { [ ! -s "$HOME/alpha.log" ] || fail "$1: the terminal was sent $(od -An -c "$HOME/alpha.log" | head -3)"; }

part_search() {
  : >"$HOME/alpha.log"
  run --app-wait 5
  await "no picture" state "focus "
  settle
  press /
  shown "/"
  press "alp"
  has "typing" search "chosen 0 [Alpha Shell] Start"
  press -k Return
  hidden "Enter"
  keys slab.1 "started"
  until_ "the started app runs" "slab.1 running"
  settle
  : >"$HOME/alpha.log"
  super_space
  shown "Super+Space over an app"
  keys "" "the search has them"
  has "the open app" search "chosen 0 [Alpha Shell] Go to"
  press "night"
  has "a setting and its value" search "chosen 0 [Day or night] Day"
  press -k Return
  has "turned" state " night true "
  press -M ctrl z -m ctrl
  has "undone" state " night false "
  press -k Escape
  hidden "Esc"
  keys slab.1 "Esc gives the keys back"
  unheard "typing in the search"
  press "z"
  logged "the terminal does not have the keys again" "$HOME/alpha.log" z

  # a second app, then back to the first, seen in the middle
  super_space
  press "brav" -k Return
  keys slab.2 "started the second"
  until_ "it runs" "slab.2 running"
  settle
  : >"$HOME/alpha.log"
  super_space
  press -k space
  keys slab.1 "Space in the empty field takes the other app"
  unheard "Space"
  [ "$(middle)" = "$(($(of slab.1 1) + $(of slab.1 3) / 2)),$(($(of slab.1 2) + $(of slab.1 4) / 2 - 11))" ] ||
    fail "going there looks at $(middle): $(place slab.1)"
  super_space
  press "brav"
  local px py pw
  IFS=, read -r px py pw _ <<<"$(last front | sed 's/.* panel \([0-9,]*\) .*/\1/')"
  click $((px + pw / 2)) $((py + 68 + 23))
  keys slab.2 "a click on the row goes there"
  super_space
  click 40 1040
  hidden "a press beside it"
  alive
}

# ---- the menu; the cube turns, so these wait for lines, not for rest ----
tap() { wtype -s 150 -d 20 "$@"; sleep 0.15; }
right() { point "to $1 $2"; point rdown; point rup; }
# where a row of the open menu is: "row Close", "sub Ball"
spot() { last menu | grep -o "\[$1 -\?[0-9]*,-\?[0-9]*\]" | head -1 | grep -o -- '-\?[0-9]*,-\?[0-9]*' | tr , ' '; }
menu() { # x, y, what the menu line then holds
  right "$1" "$2"
  await "a menu at $1,$2" menu "open true kind $3"
  sleep 0.45
}
pick() { # a row, clicked
  local x y
  read -r x y <<<"$(spot "$1")"
  [ -n "$y" ] || { fail "no '$1' in: $(last menu)"; return 0; }
  click "$x" "$y"
}
closed() { await "$1: closes" menu "open false"; }
# the window as laid out: the cube, the app's title bar and window, bare ground
cube="1366 540" title="446 426" window="446 550" ground="300 800"

part_menu() {
  # placed by hand: where a new one goes depends on how long it takes to start
  # as suns wherever they fit: the cube's is too long for one by itself
  run --change menu.form=1 --do 'app.start test-alpha' --do 'app.move slab.1 296 446' --do 'thing.start cube'
  await "the app is there" plane "slab.1 running"
  await "the cube is there" things "thing.2 at"
  sleep 0.6
  # shellcheck disable=SC2086
  right $window
  await "the app has the keys" plane "keys=slab.1"
  logged "the app did not get the right click" "$HOME/alpha.log" '\[<2;'
  [[ "$(last menu)" != *"open true"* ]] || fail "a right click in an app opened a menu: $(last menu)"

  # shellcheck disable=SC2086
  menu $title "app form sun lit Fill the view"
  grim "$dir/app-sun.png"
  tap -k Return
  await "fills the view" plane "large=slab.1"
  sleep 0.8
  tap -M logo -k Escape -m logo
  menu 960 20 "app"
  pick "row Put it back"
  await "puts it back" plane "size=300x210"
  sleep 0.8

  # a press beside the menu closes it and does nothing else: here on the app's close key
  # shellcheck disable=SC2086
  menu $ground "ground"
  click 580 426
  closed "a press outside"
  sleep 0.3
  has "the press beside the menu did something" plane "slab.1 running"
  # shellcheck disable=SC2086
  menu $ground "ground"
  pick "row Night"
  await "Night" state "night true"

  # the cube: a submenu by hover, then paused, when an open menu draws nothing
  # shellcheck disable=SC2086
  menu $cube "thing form sun"
  local at
  at=$(spot "row Shape")
  point "to $at"
  await "a submenu by hover" menu "sub Shape:"
  sleep 0.4
  grim "$dir/thing-ring.png"
  pick "sub Ball"
  await "Ball" things ">1 morph"
  # shellcheck disable=SC2086
  menu $cube "thing"
  pick "row Pause"
  await "pauses" plane "thing.2 still"
  # shellcheck disable=SC2086
  menu $cube "thing"
  rests "with the menu open"
  pick "row Close"
  gone "Close did not close the cube" thing.2
  alive
}

checks front "$@" -- search menu
