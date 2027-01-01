#!/usr/bin/env bash
# The search, the right-click menu, the dock and the clock, in hidden sways. What the search finds in which order, what a menu
# holds and where it lies, and the dock's rules are unit tests (src/search_tests.blood, menu_state_tests, dock_tests).
#   tools/front.sh [OUT]
# shellcheck disable=SC2329  # the parts are run by name, by window.sh's checks
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
keeper=("${no_keeper[@]}")

term='foot -o csd.preferred=none -o pad=0x0 -W 50x14'
entries() {
  # each part's home is its own, and so is what its terminal was sent
  entry test-alpha 'Alpha Shell' "$term sh -c 'exec python3 -I $here/tools/termlog.py \$HOME/alpha.log'"
  entry test-bravo 'Bravo Notes' "$term bash --norc"
  # an app of several windows, each with a title of its own and an ending they share
  cat >"$out/mail.sh" <<'END'
for t in 'Inbox - MailApp' 'Invoice for October - MailApp' 'Re: a very long subject about the garden party on Saturday and what to bring - MailApp'; do
  mkdir "$HOME/mail.${t%% *}" 2>/dev/null && break
done
printf '\033]0;%s\007' "$t"
exec sleep 600
END
  entry test-mail 'Mail App' "$term sh $out/mail.sh"
}

front() { await "$1" front "$2"; }
shown() { front "$1: the search is not up" "shown true t 1.0 "; }
hidden() { front "$1: the search did not go" "shown false t 0.0 "; }
keys() { await "$2: the keys" plane "keys=$1 "; }
super_space() { press -M logo -k space -m logo; }
unheard() { [ ! -s "$HOME/alpha.log" ] || fail "$1: the terminal was sent $(od -An -c "$HOME/alpha.log" | head -3)"; }

# the plane as the switcher (Alt and the key above Tab): a tap goes to the one used before; held from inside a
# terminal, pointed and let go; Esc leaves all as it was. The terminal is sent nothing.
overview() {
  : >"$HOME/alpha.log"
  wtype -s 100 -M alt -k grave -m alt
  keys slab.1 "a tap: the one used before"
  settle
  mkfifo "$dir/held"
  # it lets go when its input ends
  wtype -s 100 -M alt -k grave - -m alt <"$dir/held" &
  local held=$! x y was
  exec 4>"$dir/held"
  await "held: drawn back" overview "up true t 1.0 "
  read -r x y <<<"$(last overview | grep -o '\[slab.2 [0-9]*,[0-9]*' | grep -o '[0-9]*,[0-9]*' | tr , ' ')"
  point "to ${x:-0} ${y:-0}"
  await "pointed at" overview "chosen slab.2 "
  exec 4>&-
  wait "$held"
  keys slab.2 "let go: there"
  settle
  was=$(view)
  press -M alt -k grave -s 500 -k Escape -m alt
  has "Esc" overview "up false "
  [ "$(view)" = "$was" ] || fail "Esc: the view was $was, is $(view)"
  keys slab.2 "Esc gives the keys back"
  unheard "the overview"
}

# a large window has its own size again only once its app has answered: drawn back still shows all about the middle
overview_large() {
  local x y held sum
  settle
  read -r x y <<<"$(at $(($(of slab.2 1) + $(of slab.2 3) - 37)) $(($(of slab.2 2) - 20)))"
  click "$x" "$y"
  await "maximised" plane "large=slab.2 "
  settle
  mkfifo "$dir/large"
  wtype -s 100 -M alt -k grave - -m alt <"$dir/large" &
  held=$!
  exec 4>"$dir/large"
  await "held over a large window" overview "up true t 1.0 "
  settle
  # the leftmost name and the rightmost, added: the screen's width when what they name is in the middle, less
  # where the empty group off to the side, which is in the view too, moves it
  sum=$(last overview | grep -o '\[[a-z.0-9]* -*[0-9]*' | awk '{print $2}' | sort -n | sed -n '1p;$p' | awk '{s += $1} END {print s + 0}')
  [ $((sum > 1500 && sum < 2220)) = 1 ] || fail "drawn back from a large window, not about the middle: $(last overview)"
  exec 4>&-
  wait "$held"
  await "large again" plane "large=slab.2 "
}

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
  press -k Escape
  hidden "Esc"
  keys slab.1 "Esc gives the keys back"
  unheard "typing in the search"
  press "z"
  logged "the terminal does not have the keys again" "$HOME/alpha.log" z

  super_space
  press "brav"
  local px py pw
  IFS=, read -r px py pw _ <<<"$(last front | sed 's/.* panel \([0-9,]*\) .*/\1/')"
  click $((px + pw / 2)) $((py + 68 + 23))
  keys slab.2 "a click on the row starts it"
  until_ "the second app runs" "slab.2 running"
  settle
  overview
  # a group the search makes is asked its name; a press beside the field keeps it and closes the layer
  super_space
  press "new gro"
  press -k Return
  front "its name is asked" "query [Group 1]"
  press "Mail"
  click 40 500
  hidden "a press beside it"
  await "the name typed" plane "title=Mail"
  # the view has gone to it
  press -M ctrl 0 -m ctrl
  overview_large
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
  # the ring is chosen here (as shipped a menu is a list: part list), wherever it fits: the cube's is too long by itself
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
  tap -k Escape
  closed "Esc"

  # a press beside the menu closes it and does nothing else: here on the app's close key
  # shellcheck disable=SC2086
  menu $ground "ground"
  click 580 426
  closed "a press outside"
  sleep 0.3
  has "the press beside the menu did something" plane "slab.1 running"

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

# the list a dock key of several windows opens: a row goes, the close key closes one, Esc and the key shut it
part_list() {
  local x y
  mkdir -p "$XDG_STATE_HOME/omaplane"
  printf 'test-mail.desktop\tapp.start test-mail.desktop\tMail App\n' >"$XDG_STATE_HOME/omaplane/dock"
  run --do 'app.start test-mail' --do 'app.start test-mail' --do 'app.start test-mail'
  await "three windows" dock "[Mail App:3*"
  until_ "they run" "slab.3 running"
  sleep 1
  settle
  tap_key "Mail App"
  await "a list" menu "open true kind dock form list"
  has "a row by its title, the shared ending gone" menu "[row Inbox "
  has "and one more" menu "[row New window "
  sleep 0.5
  rests "with the list open"
  grim "$dir/list.png"
  tap_key "Mail App"
  closed "the key pressed again"
  tap_key "Mail App"
  await "again" menu "open true"
  sleep 0.45
  tap -k Escape
  closed "Esc"
  tap_key "Mail App"
  await "again" menu "open true"
  sleep 0.45
  pick "close Invoice for October"
  await "the close key closes it" dock "[Mail App:2*"
  has "the list stays" menu "open true kind dock"
  [[ "$(last menu)" != *"row Invoice"* ]] || fail "the closed one is still listed: $(last menu)"
  sleep 0.45
  pick "row Inbox"
  closed "a row"
  await "a row goes to its window" plane "keys=slab."
  settle
  # by keys: the dock's (an app has them: by the search), then the list's
  super_space
  press "go to the dock"
  press -k Return
  await "the dock has the keys" dock "keys true"
  tap -k Return
  await "Enter: the list" menu "open true kind dock form list"
  sleep 0.45
  tap -k Down
  tap -k Return
  closed "Enter on a row"
  alive
}

# ---- the dock: start from it, go there and back, keep, hide, survive a restart; then the map ----
# where the key of an app is: "Alpha Shell", "Console"
key() { last dock | grep -o "\[$1:[0-9]*\*\? [0-9]*,[0-9]*\]" | grep -o '[0-9]*,[0-9]*\]' | tr ',]' '  '; }
dock() { await "$1" dock "$2"; }
# the middle of an app's key, into x and y
at_key() {
  read -r x y <<<"$(key "$1")"
  [ -n "$y" ] || { fail "no key '$1' in: $(last dock)"; x=0 y=0; }
}
tap_key() { at_key "$1" && click "$x" "$y"; }

part_dock() {
  mkdir -p "$XDG_STATE_HOME/omaplane"
  printf 'test-alpha.desktop\tapp.start test-alpha.desktop\tAlpha Shell\n' >"$XDG_STATE_HOME/omaplane/dock"
  run --change menu.form=0
  dock "no dock" "shown true t 1.0 "
  dock "kept, not open" "[Alpha Shell:0* "
  tap_key "Alpha Shell"
  keys slab.1 "started from the dock"
  until_ "it runs" "slab.1 running"
  dock "it is open" "[Alpha Shell:1* "
  settle
  rests "with the dock up"

  click 300 500
  keys "" "a press on the ground"
  local x y
  # the tray follows the look
  press n
  settle
  at_key Console
  grim "$out/tray.png"
  [ "$(magick "$out/tray.png" -crop "1x1+$x+$((y + 27))" -format '%[fx:mean<0.4]' info:)" = 1 ] || fail "the tray stayed in day at night"
  press n
  settle

  # keep, undo; the row by hand
  at_key Console
  right "$x" "$y"
  await "its menu" menu "open true kind dock"
  sleep 0.3
  pick "row Keep in dock"
  dock "kept" "[Console:1* "
  press -M ctrl z -m ctrl
  dock "undone" "[Console:1 "
  at_key Console
  drag "$x" "$y" $((x - 90)) "$y"
  dock "dragged among the kept, it is kept" "[Console:1* "
  [[ "$(last dock)" == *"[Console"*"[Alpha"* ]] || fail "the order: $(last dock)"

  # by the keys
  press d
  dock "d" "keys true chosen 0 "
  press -k End -k Home -k Right -k Return
  keys slab.1 "Enter on the second key"
  [ ! -s "$HOME/alpha.log" ] || fail "the app was sent what the dock took: $(od -An -c "$HOME/alpha.log" | head -3)"

  map_checks
  alive
}

# ---- the desk's own settings window kept in the dock: its key opens it, as many times as it was closed ----
part_own() {
  mkdir -p "$XDG_STATE_HOME/omaplane"
  # as one kept by an earlier version was written: a line that opens nothing
  printf 'omaplane.settings\tapp.start omaplane.settings\tSettings\n' >"$XDG_STATE_HOME/omaplane/dock"
  run --change menu.form=0
  dock "kept, not open" "[Settings:0* "
  settle
  local x y
  at_key Settings
  grim -g "$((x - 24)),$((y - 24)) 48x48" "$out/own.png"
  tap_key Settings
  dock "its key opens it" "[Settings:1* "
  press -M logo w -m logo
  dock "closed" "[Settings:0* "
  settle
  tap_key Settings
  dock "opened again" "[Settings:1* "
  alive
}

# ---- arranging the HUD by hand: a part of the dock's session ----
# into x y w h, the panel of the component of that line
panel_of() { IFS=, read -r x y w h <<<"$(last "$1" | sed 's/.* panel \([0-9,]*\) .*/\1/')"; }
# a right click on the plate of the component of that line (its corner), and its menu
plate_menu() {
  panel_of "$1"
  right $((x + 3)) $((y + 3))
  await "the menu of $1's plate" menu "row When it shows "
  sleep 0.3
}

hud_checks() {
  # shellcheck disable=SC2034 # panel_of fills all four
  local x y w h was conf=$XDG_CONFIG_HOME/omaplane/settings.conf
  cp "$conf" "$dir/before.conf"
  # arranging from the search, with no component pointed at: the empty place offers the view keys
  press /
  press "arrange"
  press -k Return
  await "the eight places" hud "arranging true "
  settle
  grim "$out/arranging.png"
  click 1848 44
  await "what can be added there" menu "row View keys "
  sleep 0.3
  pick "row View keys"
  await "added at the top right" viewkeys "shown true t 1.0 panel 16"
  press -k Escape
  await "arranging left" hud "arranging false "
  settle
  was=$(view)
  read -r x y <<<"$(last viewkeys | grep -o '\[Show everything [0-9]*,[0-9]*' | grep -o '[0-9]*,[0-9]*' | tr , ' ')"
  click "$x" "$y"
  # shellcheck disable=SC2016
  holds "a view key moves the view" eval '[ "$(view)" != "$was" ]'
  press -M ctrl z -m ctrl
  settle

  # by its plate to the other corner; the places show while it is carried
  panel_of viewkeys
  point "to $((x + 4)) $((y + 4))"
  point down
  point "to 600 500"
  point "to 60 1060"
  await "carried" hud "carried viewkeys "
  sleep 0.3
  grim "$out/carried.png"
  point up
  await "settled at the bottom left" viewkeys "panel 12,10"
  settle
  plate_menu viewkeys
  grim "$out/component-menu.png"
  pick "row When it shows"
  sleep 0.3
  pick "sub At the edge"
  await "it goes until asked for" viewkeys "shown false t 0.0 "
  plate_menu map
  pick "row Remove"
  await "the map removed" map "shown false t 0.0 "
  plate_menu dock
  pick "row Add another here"
  sleep 0.3
  pick "sub Map"
  map "added again, beside the dock" "shown true t 1.0 "
  settle
  local mx
  panel_of map
  mx=$x
  panel_of dock
  [ $((x + w)) -lt "$mx" ] || fail "the map is not beside the dock: $(last dock) / $(last map)"

  # every change is one step
  cp "$conf" "$dir/arranged.conf"
  press -M ctrl z z z z z -m ctrl
  holds "all undone" cmp -s "$conf" "$dir/before.conf"
  press -M ctrl -M shift z z z z z -m shift -m ctrl
  holds "and done again" cmp -s "$conf" "$dir/arranged.conf"
}

# ---- the map: a part of the dock's session ----
map() { await "$1" map "$2"; }
# the middle of a block of the map, into x and y
at_block() {
  read -r x y <<<"$(last map | grep -o "\[$1:[0-9]* [0-9]*,[0-9]*\]" | grep -o '[0-9]*,[0-9]*\]' | tr ',]' '  ')"
  [ -n "$y" ] || { fail "no block '$1' in: $(last map)"; x=0 y=0; }
}
mid_x() { local m; m=$(middle); echo "${m%,*}"; }
# a right drag, as `drag`
turn() {
  point "to $1 $2"
  point rdown
  point "to $((($1 + $3) / 2)) $((($2 + $4) / 2))"
  point "to $3 $4"
  sleep 0.25
  point rup
}

map_checks() {
  local x y gx gy gw gh away was conf=$XDG_CONFIG_HOME/omaplane/settings.conf
  mkdir -p "${conf%/*}"
  printf 'map.show = Always\nmenu.form = List\n' >"$conf"
  run --do 'app.start test-alpha.desktop' --do 'app.move slab.1 300 300' --do 'group.new slab.1'
  dock "the row" "shown true t 1.0 "
  map "the map with it" "shown true t 1.0 "
  until_ "the app runs" "slab.1 running"
  map "its blocks" "[Alpha Shell:1 "
  settle
  local dx dw mx
  IFS=, read -r dx _ dw _ <<<"$(last dock | sed 's/.* panel \([0-9,]*\) .*/\1/')"
  IFS=, read -r mx _ <<<"$(last map | sed 's/.* panel \([0-9,]*\) .*/\1/')"
  [ $((dx + dw)) -lt "$mx" ] || fail "the map lies over the dock: $(last dock) / $(last map)"
  grim "$out/map-day.png"
  press n
  settle
  grim "$out/map-night.png"
  press n
  settle
  rests "with the map up"

  # away: a press on a block goes there, a second one back
  drag 300 800 900 800
  settle
  # shellcheck disable=SC2034 # read by eval
  away=$(view)
  at_block Console
  click "$x" "$y"
  # shellcheck disable=SC2016 # eval reads them each time it tries
  holds "a block: the view flies to it" eval '[ "$(view)" != "$away" ]'
  settle
  at_block Console
  click "$x" "$y"
  # shellcheck disable=SC2016
  holds "pressed again: back" eval '[ "$(view)" = "$away" ]'
  settle
  at_block Console
  right "$x" "$y"
  await "a block's menu is its object's" menu "open true kind dock"
  press -k Escape

  # a block dragged takes its object along, one step of undo
  at_block Console
  # shellcheck disable=SC2034 # read by eval
  local bx=$x
  drag "$x" "$y" $((x + 24)) "$y"
  # shellcheck disable=SC2016
  holds "the object went with its block" eval 'at_block Console; [ $((x - bx)) -ge 18 ]'
  press -M ctrl z -m ctrl
  # shellcheck disable=SC2016
  holds "undone" eval 'at_block Console; [ $((x - bx)) -ge -3 ] && [ $((bx - x)) -ge -3 ]'
  settle

  # the frame dragged takes the view along, one step of undo; its corner is inside it and off the blocks
  local fx fy
  IFS=, read -r gx gy gw gh <<<"$(last map | sed 's/.* ground \([0-9,]*\) .*/\1/')"
  read -r fx fy <<<"$(last map | sed 's/.* frame \(-*[0-9]*\),\(-*[0-9]*\) .*/\1 \2/')"
  fx=$((fx + 6 > gx + 4 ? fx + 6 : gx + 4)) fy=$((fy + 6 > gy + 4 ? fy + 6 : gy + 4))
  was=$(view)
  local from
  # shellcheck disable=SC2034 # read by eval
  from=$(mid_x)
  drag "$fx" "$fy" $((fx + 30)) "$fy"
  # shellcheck disable=SC2016
  holds "the view followed the frame" eval '[ "$(mid_x)" -gt $((from + 100)) ]'
  settle
  press -M ctrl z -m ctrl
  # shellcheck disable=SC2016
  holds "one step of undo" eval '[ "$(view)" = "$was" ]'
  settle

  # the wheel zooms, the right button turns and leans and opens nothing
  point "to $((gx + gw / 2)) $((gy + gh / 2))"
  point "wheel 2"
  # shellcheck disable=SC2016
  holds "the wheel zooms" eval '[ "${was##*zoom=}" != "$(view | sed "s/.*zoom=//")" ]'
  settle
  turn $((gx + 6)) $((gy + 6)) $((gx + 86)) $((gy + 90))
  settle
  [[ "$(view)" != *"tilt=0 turn=0 "* ]] || fail "a right drag on the map did not turn: $(view)"
  [[ "$(last menu)" != *"open true"* ]] || fail "a right drag opened a menu: $(last menu)"
  grim "$out/map-turned.png"

  hud_checks

  # while moving: not at rest, nor by m until asked; there when the view has left things behind, then gone again
  run --change menu.form=0 --change map.show=1
  dock "after a restart" "shown true t 1.0 "
  # arranged as it was left
  grep -q 'viewkeys.place = Bottom left' "$conf" || fail "the file says: $(cat "$conf")"
  point "to 40 1079"
  await "the view keys at their new corner, at its edge" viewkeys "shown true t 1.0 panel 12,"
  # a desk on every screen goes to where each looked, and that shows the map for a moment
  holds "the map goes once the view rests" eval '[[ "$(last map)" == *"shown false t 0.0 "* ]]'
  point "to 960 400"
  [[ "$(last dock)" == *"[Console:1* "*"[Alpha Shell:0* "* ]] || fail "not remembered: $(last dock)"
  settle
  [[ "$(last map)" != *"shown true"* ]] || fail "the map at rest: $(last map)"
  drag 300 850 1500 850
  map "it comes while the view moves" "shown true"
  map "and goes after" "shown false t 0.0 "
  press m
  map "m shows it" "shown true t 1.0 "
  sleep 2
  has "and keeps it" map "shown true t 1.0 "
  press m
  map "m puts it away" "shown false t 0.0 "
}

# ---- a maximised window stays so: left by the dock it lies at its app's size, and its key brings it back so ----
part_kept() {
  local x y w h
  mkdir -p "$XDG_STATE_HOME/omaplane"
  printf '%s\n' $'test-alpha.desktop\tapp.start test-alpha.desktop\tAlpha Shell' $'test-bravo.desktop\tapp.start test-bravo.desktop\tBravo Notes' >"$XDG_STATE_HOME/omaplane/dock"
  run --do 'app.start test-alpha' --do 'app.start test-bravo' --do 'app.move slab.1 560 -360' --do 'app.move slab.2 560 -30' --do 'view.set 760 0'
  until_ "both run" "slab.2 running"
  settle
  w=$(of slab.1 3) h=$(of slab.1 4)
  read -r x y <<<"$(at $(($(of slab.1 1) + w - 37)) $(($(of slab.1 2) - 20)))"
  click "$x" "$y"
  until_ "maximised by its key" " large=slab.1 "
  edge_key "Bravo Notes"
  keys slab.2 "the dock went to the other"
  settle
  [[ "$(plane)" != *"large="* && "$(of slab.1 3)" = "$w" && "$(of slab.1 4)" -lt "$h" ]] || fail "it does not lie as a miniature of its large size: $(plane)"
  grim "$out/miniature.png"
  edge_key "Alpha Shell"
  until_ "and back maximised" " large=slab.1 "
  settle
  # put back by the key of its bar in front, it stays of its own size
  click 1859 17
  settle
  edge_key "Bravo Notes"
  edge_key "Alpha Shell"
  keys slab.1 "gone to after it was put back"
  settle
  [[ "$(plane)" != *"large="* && "$(of slab.1 3)x$(of slab.1 4)" = "${w}x$h" ]] || fail "put back, it did not stay so: $(plane)"
  alive
}
# a press on a key of the dock, which is away while a window fills the view until the pointer rests at its edge
edge_key() {
  point "to 960 600"
  point "to 960 1079"
  sleep 0.8
  settle
  tap_key "$1"
  settle
}

# ---- the clock: its tab opens over a large app, goes to another month and back, sets, and gives the keys back ----
clock_spot() { last clock | grep -o "\[$1 [0-9]*,[0-9]*\]" | grep -o '[0-9]*,[0-9]*' | tr , ' '; }
tap_spot() { local x y; read -r x y <<<"$(clock_spot "$1")"; click "$x" "$y"; settle; }
part_clock() {
  : >"$HOME/alpha.log"
  run --app-wait 5 --do 'app.start test-alpha.desktop'
  until_ "the app runs" "slab.1 running"
  settle
  local x y
  read -r x y <<<"$(at $(($(of slab.1 1) + $(of slab.1 3) - 37)) $(($(of slab.1 2) - 20)))"
  click "$x" "$y"
  await "maximised" plane "large=slab.1 "
  keys slab.1 "it has the keys"
  settle
  click 960 18
  await "open" clock "open true far 1.0 "
  keys "" "the clock has the keys"
  settle
  grim "$out/clock.png"
  local month
  month=$(last clock | sed 's/.* month \[\([^]]*\)\].*/\1/')
  tap_spot after
  [[ "$(last clock)" != *"month [$month]"* ]] || fail "another month: $(last clock)"
  tap_spot today
  has "today's month again" clock "month [$month]"
  press -k Next
  [[ "$(last clock)" != *"month [$month]"* ]] || fail "Page Down: $(last clock)"
  press -k Home
  has "Home" clock "month [$month]"
  tap_spot weeks
  has "a setting" clock "set false false true false "
  press -k Escape
  await "Esc closes it" clock "tab true says "
  [[ "$(last clock)" != *" open "* ]] || fail "still open: $(last clock)"
  keys slab.1 "the app has the keys again"
  has "still large" plane "large=slab.1 "
  press "z"
  logged "and what is typed" "$HOME/alpha.log" z
  [ "$(od -An -c "$HOME/alpha.log" | tr -d ' \n')" = z ] || fail "it was sent $(od -An -c "$HOME/alpha.log" | head -3)"
  # a press beside it only closes it; closed and still, nothing is drawn
  click 960 18
  await "open again" clock "open true far 1.0 "
  click 300 700
  await "closed by a press beside it" plane "keys=slab.1 "
  settle
  rests "with the clock closed again"
}

# the search, with Enter pressed only on the row named: an action of the desk or a look, never an app
choose() { # words, the row
  super_space
  settle
  wtype -s 100 "$1"
  settle
  [[ "$(last search)" == *"chosen 0 [$2]"* ]] || { fail "the search for '$1': $(last search | cut -c1-200)"; press -k Escape; return 0; }
  wtype -s 100 -k Return
}
# the search left open over a look picked in it: Esc clears its words, and again closes it
shut() {
  press -k Escape
  [[ "$(last front)" != *"shown true"* ]] || press -k Escape
}
# a press on the middle of cell (column, row) of Alpha's 50x14 terminal, where the view sees it: it says that cell
pressed_cell() { # column, row
  local x y
  : >"$HOME/alpha.log"
  read -r x y <<<"$(seen 1 $((($1 - 1) * 6 + 3)) $((($2 - 1) * 15 + 7)))"
  click "$x" "$y"
  logged "the press is not on cell $1,$2" "$HOME/alpha.log" "\[<0;$1;$2M"
}
bare() { click 150 900; settle; }
flat_picture() { point "to 1800 900"; settle; grim "$out/$1.png"; }

# On a flat desktop the search offers nothing of the 3D view (which actions those are is a unit test:
# src/act_tests.blood).
part_flat() {
  run --do 'app.close console' --do 'look Skylight'
  await "the look is there" state "look Skylight "
  settle
  local w
  for w in "lean:Lean the view" "straight:Look straight down" "map:Show or hide the map"; do
    super_space
    settle
    wtype -s 100 "${w%%:*}"
    settle
    has "the search for '${w%%:*}' is not up" search " rows, "
    [[ "$(last search)" != *"${w#*:}"* ]] || fail "'${w#*:}' on a flat desktop: $(last search | cut -c1-200)"
    shut
  done
  alive
}

# leans a flat desktop over by the action's name: a held one's search does not offer what is the 3D view's
peek() { build/desk do view.peek >"$dir/do.log" 2>&1 || fail "view.peek: $(cat "$dir/do.log")"; }

# A flat desktop leaned over (view.peek) and used so: its terminal pressed, typed in and dragged, and back to the
# pixel; filled as well. The rules of the camera's way are a unit test (../engine/src/geom_tests.blood).
part_peek() {
  : >"$HOME/alpha.log"
  run --app-wait 5 --agents all --do 'app.close console' --do 'look Glass' --do 'app.start test-alpha' --do 'app.move slab.1 560 300'
  until_ "it runs" "slab.1 running"
  sleep 1
  settle
  local x y was at
  peek
  await "leaned" plane "tilt=32.0 "
  settle
  grim "$out/leaned.png"
  pressed_cell 2 2
  pressed_cell 49 13
  wtype -s 100 xyz
  logged "what is typed" "$HOME/alpha.log" xyz
  bare
  has "a press on the bare ground does not go back" plane "tilt=32.0 "
  was=$(place slab.1)
  read -r x y <<<"$(seen 1 150 -16)"
  drag "$x" "$y" $((x + 200)) $((y + 150))
  settle
  [ "$(place slab.1)" != "$was" ] || fail "not dragged by its bar: $(plane)"
  has "leaned still" plane "tilt=32.0 "
  pressed_cell 25 7
  grim "$out/dragged.png"
  at=$(place slab.1)
  bare
  press -k Escape
  await "Esc goes back" plane "tilt=0.0 turn=0.0 zoom=1.0 "
  [ "$(place slab.1)" = "$at" ] || fail "it did not stay where it was put: $(plane)"
  # and by the action again: the picture is the one before (but for the clock in the bar)
  flat_picture before
  peek
  await "leaned again" plane "tilt=32.0 "
  settle
  choose "look at the desk" "Look at the desk from the side"
  await "said again, back" plane "tilt=0.0 turn=0.0 zoom=1.0 "
  flat_picture after
  [ "$(differ "$out/before.png" "$out/after.png" 1920x1000+0+40)" = 0 ] || fail "not the picture it was"

  # a filled one lies on the desk as the others do, and takes a press where it is seen
  pressed_cell 5 5
  settle
  press -M logo -k f -m logo
  await "filled" plane "large=slab.1 "
  sleep 1
  peek
  await "leaned, filled" plane "tilt=32.0 "
  settle
  # asked for a sharper picture while leaned, the terminal has another grid: its first cell, and one of the middle
  grim "$out/filled.png"
  : >"$HOME/alpha.log"
  read -r x y <<<"$(seen 1 3 7)"
  click "$x" "$y"
  logged "the press is not on its first cell" "$HOME/alpha.log" '\[<0;1;1M'
  read -r x y <<<"$(seen 1 960 464)"
  click "$x" "$y"
  logged "the press is not in its middle" "$HOME/alpha.log" '\[<0;1[4-6][0-9];31M'
  choose "look at the desk" "Look at the desk from the side"
  await "and back" plane "tilt=0.0 turn=0.0 zoom=1.0 "
  settle
  press -M logo -k f -m logo
  await "its own size again" plane "keys=slab.1 "
  settle

  alive
}

# From a flat desktop to a 3D one, leaned there, flat again and back: a movement each time, the camera where it was.
# The search stays open over a look picked in it, and is closed once the desk has arrived.
part_turn() {
  run --app-wait 5 --do 'app.close console' --do 'look Glass' --do 'app.start test-alpha' --do 'app.move slab.1 560 300'
  until_ "it runs" "slab.1 running"
  sleep 1
  settle
  local was
  choose "moulded" "Look: Moulded"
  settle
  shut
  point "to 100 900"
  point down
  point up
  await "the keys are the desk's" plane "keys= "
  settle
  press -k space
  await "a 3D desk, leaned" plane "tilt=32.0 "
  settle
  was=$(frames)
  choose "glass" "Look: Glass"
  await "flat" plane "tilt=0.0 turn=0.0 zoom=1.0 "
  settle
  [ $(($(frames) - was)) -gt 20 ] || fail "no movement to flat: $(($(frames) - was)) frames"
  shut
  choose "moulded" "Look: Moulded"
  await "back where it looked" plane "tilt=32.0 "
  settle
  shut
  # a key and a drag while it is on its way end it, and break nothing
  choose "glass" "Look: Glass"
  sleep 0.2
  wtype -s 100 -k Escape
  drag 150 700 260 760
  await "flat all the same" plane "tilt=0.0 turn=0.0 zoom=1.0 "
  settle
  choose "skylight" "Look: Skylight"
  settle
  has "from one flat look to the other the view stays" plane "tilt=0.0 turn=0.0 zoom=1.0 "
  # the look's switches by their keys, on a flat desktop too; an app that has the keys gets them
  local conf=$XDG_CONFIG_HOME/omaplane/settings.conf line='look.Skylight.switch.shadows = Off'
  shut
  bare
  await "the keys are the desk's again" plane "keys= "
  press 2
  holds "2 turns the shadows off" grep -qx "$line" "$conf"
  press 2
  holds "and on again, with no line left" eval '! grep -q "switch.shadows" "$conf"'
  press 5
  holds "5 makes it a 3D desk" grep -qx 'look.Skylight.app.flat = Off' "$conf"
  settle
  grim "$out/switched-3d.png"
  press 5
  await "and flat again" plane "tilt=0.0 turn=0.0 zoom=1.0 "
  holds "with no line left" eval '! grep -q "app.flat" "$conf"'
  pressed_cell 25 7
  wtype -s 100 2
  settle
  ! grep -q 'switch.shadows' "$conf" || fail "a digit typed in an app turned a switch"
  alive
}

checks front "$@" -- search menu list dock own kept clock peek turn flat
