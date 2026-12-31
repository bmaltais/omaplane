#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329
# The console as an app of the plane, in a hidden sway with made-up sound. Pictures and logs go to OUT.
#   tools/console.sh [OUT]
# It is selected by its frame and dragged: it lies down on free ground and floats over a window, with its keys
# working. Its menu closes it, the search opens it, its place is kept over a restart, and undo takes a move and a
# closing back.
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"

entries() { :; }

console() { last console; }
# until the console's line has the text
is() { # what, text
  for _ in $(seq 250); do
    [[ "$(console) " == *"$2"* ]] && return 0
    sleep 0.1
  done
  fail "$1: $(console)"
}
# x y of the place on its frame that the pointer takes
frame() { console | sed 's/.* frame \(-*[0-9]*\),\(-*[0-9]*\) .*/\1 \2/'; }
# drags the frame by dx dy
carry() {
  local x y
  read -r x y <<<"$(frame)"
  drag "$x" "$y" $((x + $1)) $((y + $2))
  settle
}
undo() {
  point "to 1800 100"
  wtype -s 100 -M ctrl -k z -m ctrl
  settle
}
focus() { last state | sed 's/.* focus \([^ ]*\) .*/\1/'; }
start() {
  run "$@"
  logged "no console" "$dir/desk.log" '^console: '
  settle
}

part_day() {
  local x y mx my
  # a window right of where the console stands, its top at the crease's height
  start --app "python3 -I $here/tools/asker.py $dir/one.log" --do 'app.move slab.1 1400 640'
  until_ "the app" "slab.1 running at=1400,640"
  # the view moves to show the console and the window
  settle
  is "at the start" "open true floats false at 805,650 z 0"
  grim "$dir/start.png"

  # a click on the frame selects it
  read -r x y <<<"$(frame)"
  click "$x" "$y"
  settle
  is "clicked" "focused true"

  # to free ground: it lies down there, and undo takes it back
  carry -150 120
  is "dragged to free ground" "open true floats false at 655,770 z 0"
  grim "$dir/moved.png"
  undo
  is "undo of the drag" "floats false at 805,650"

  # over the window: it floats, and a key on it works as before
  carry 600 40
  is "dragged over the window" "open true floats true at 1405,690"
  [[ "$(console)" =~ z\ [1-9] ]] || fail "it is not up: $(console)"
  read -r x y <<<"$(frame)"
  # the mute key of the computer's first column, from the frame's place
  mx=$((x + 76)) my=$((y - 31))
  click "$mx" "$my"
  settle
  [[ "$(focus)" == desk.mute.* ]] || fail "no key at $mx,$my on the floating console: $(last state)"
  grim "$dir/floats.png"
  # the window it was laid on stays down
  [[ "$(last apps)" != *" up "* ]] || fail "the window under it rose: $(last apps)"

  # its menu closes it, and nothing of it is left
  read -r x y <<<"$(frame)"
  point "to $x $y"
  point rdown
  point rup
  logged "no menu" "$dir/desk.log" '^menu: open true kind app .*row Close '
  settle
  grim "$dir/menu.png"
  read -r x y <<<"$(last menu | sed 's/.*\[row Close \([0-9]*\),\([0-9]*\)\].*/\1 \2/')"
  click "$x" "$y"
  is "closed by the menu" "open false"
  settle
  grim "$dir/closed.png"
  undo
  is "undo of the closing" "open true floats true at 1405,690"
  wtype -s 100 -M ctrl -M shift -k z -m shift -m ctrl
  is "done again" "open false"

  # the search finds it by its words
  wtype -s 100 -d 20 /
  logged "no search" "$dir/desk.log" '^front: shown true'
  wtype -s 100 -d 20 mixer
  logged "not found" "$dir/desk.log" '^search: .*\[Console\] Open'
  wtype -s 100 -k Return
  is "opened by the search" "open true floats true at 1405,690"
  settle

  # its place and the settings are kept over a restart; with "Console at start" off it starts closed
  carry -600 150
  # where it lands off a window hangs on how high that one stands: what is kept is where it landed
  is "put where it stays" "open true floats false at "
  local put
  put=$(console | grep -o 'floats false at [0-9]*,[0-9]*')
  wtype -s 100 -k n
  logged "night" "$dir/desk.log" '^state: .* night true '
  stop
  start
  is "after a restart" "open true $put"
  await "night is not kept over a restart" state " night true "
  grim "$dir/restart.png"
  wtype -s 100 -d 20 /
  logged "no search" "$dir/desk.log" '^front: shown true'
  wtype -s 100 -d 20 'console at start'
  logged "no setting" "$dir/desk.log" '^search: .*\[Console at start\]'
  wtype -s 100 -k Return
  logged "not kept" "$XDG_CONFIG_HOME/omaplane/settings.conf" '^console.at_start = Off$'
  stop
  start
  is "with console.at_start off" "open false"
  # opened in a desk that never drew it
  wtype -s 100 -d 20 /
  logged "no search" "$dir/desk.log" '^front: shown true'
  wtype -s 100 -d 20 mixer
  logged "not found" "$dir/desk.log" '^search: .*\[Console\] Open'
  wtype -s 100 -k Return
  is "opened in a desk that started without it" "open true"
  settle
  read -r x y <<<"$(frame)"
  click $((x + 76)) $((y - 31))
  settle
  [[ "$(focus)" == desk.mute.* ]] || fail "no key on it after opening: $(last state)"
}

checks console "$@" -- day
