#!/usr/bin/env bash
# The front layer: its panel (drawn level over a leaning plane, keys given and taken), the search, and the
# right-click menu as a sun and as a list. What the search finds in which order, what a menu holds and where it
# lies are unit tests (src/search_tests.blood, src/menu_state_tests.blood).
#   tools/front.sh [OUT]
# shellcheck disable=SC2329  # the parts are run by name, by window.sh's checks
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

term='foot -o csd.preferred=none -o pad=0x0 -W 50x14'
entries() {
  magick -size 32x32 xc:'#3a7' "$out/data/icon.png"
  cp /usr/bin/sleep "$out/firefox"
  entry test-alpha 'Alpha Shell' "$term python3 -I $here/tools/termlog.py $out/alpha.log"
  entry test-bravo 'Bravo Notes' "$term bash --norc"
  entry test-gamma 'Gamma Tool' $'bash --norc\nTerminal=true'
  entry test-web 'Web Stand-in' "$out/firefox 60"
  sed -i "s|^Exec=.*|&\nIcon=$out/data/icon.png|" "$out"/data/applications/*.desktop
}

front() { await "$1" front "$2"; }
shown() { front "$1: the search is not up" "shown true t 1.0 "; }
hidden() { front "$1: the search did not go" "shown false t 0.0 "; }
keys() { await "$2: the keys" plane "keys=$1 "; }

part_layer() {
  run --front-demo
  front "the layer is up" "t 1.0 "
  front "twelve rows' icons are on the card" " failed 0 "
  point "to 100 1000"
  settle
  local px py pw ph
  IFS=, read -r px py pw ph <<<"$(last front | sed 's/.* panel \([0-9,]*\) .*/\1/')"
  local inside="$((pw - 36))x$((ph - 36))+$((px + 18))+$((py + 18))" x=$((px + 200))
  row_y() { echo $((py + 68 + 48 * $1 + 23)); }
  timeout 60 build/desk --demo-sound --front-demo --shot "$dir/offscreen.png" >/dev/null
  grim "$dir/shown.png"
  [ "$(differ "$dir/shown.png" "$dir/offscreen.png")" = 0 ] || fail "the window differs from the offscreen picture"
  rests "shown"
  point "to $x $(row_y 2)"
  settle
  has "no hover on the third row" front "hover front.row.2 "
  has "the plane has the pointer too" state "hover none "
  press -k Down -k Down -k Next -k Up
  has "keys through the list" front "chosen 9 first 3 "
  press "abc q"
  has "typing" front "query [abc q]"
  has "typing reached the plane" state "field [] "
  alive
  press -M ctrl a -m ctrl -k BackSpace
  has "erasing" front "query []"
  point wheel 3
  settle
  has "wheel up" front "first 0 "
  point wheel -2
  settle
  has "wheel down" front "first 2 "
  local bar=$((px + pw - 17))
  point "to $bar $(($(row_y 0) + 90))"
  point down
  point "to $bar 900"
  point up
  settle
  has "the thumb" front "first 4 "
  point "to $x $(row_y 1)"
  point wheel 9
  settle
  has "wheel to the top" front "first 0 "

  press -M ctrl -k Escape -m ctrl
  has "Ctrl+Esc gives the keys away" front "keys false "
  grim "$dir/level.png"
  press -k space
  grim "$dir/leaning.png"
  press e e
  press o o
  grim "$dir/turned.png"
  has "not turned" state " turn -30"
  local p
  for p in leaning turned; do
    [ "$(differ "$dir/level.png" "$dir/$p.png" "$inside")" = 0 ] || fail "$p: pixels of the layer changed"
    [ "$(differ "$dir/level.png" "$dir/$p.png")" -gt 1000 ] || fail "$p: the plane did not move under it"
  done
  rests "over the turned desk"
  press -M ctrl 0 -m ctrl

  click "$x" "$(row_y 1)"
  logged "a click takes the result" "$(log)" '^front: activated 1 Tidepool Editor'
  hidden "and it goes"
  rests "hidden"
  grim "$dir/hidden.png"
  timeout 60 build/desk --demo-sound --shot "$dir/bare.png" >/dev/null
  [ "$(differ "$dir/hidden.png" "$dir/bare.png")" = 0 ] || fail "gone, it differs from the plane alone"
  press /
  has "/" front "shown true t 1.0 "
  press -k Escape
  has "Esc" front "shown false t 0.0 "
  press /
  press -k Down -k Return
  logged "Enter takes the chosen one" "$(log)" '^front: activated'
  alive

  # beside a terminal: who has the keys
  run --front-demo --app "$term -o font=monospace:size=12 bash --norc"
  await "no app window" apps " | "
  settle
  local win y
  win=$(last apps | sed 's/^apps: keys [0-9]* | \([0-9]*\) .*/\1/')
  read -r x y <<<"$(last apps | sed 's/.* seen //' | awk '{ x = 0; y = 0; for (i = 1; i <= 4; i++) { split($i, p, ","); x += p[1] / 4; y += p[2] / 4 } printf "%d %d", x, y }')"
  [ "$x" -gt $((px + pw + 20)) ] || x=$((px + pw + 60))
  grim "$dir/both.png"
  click "$x" "$y"
  await "a click on the terminal gives it the keys" apps "keys $win "
  hidden "and the layer goes"
  press "echo hello >$dir/hello.txt" -k Return
  logged "the terminal is typed into" "$dir/hello.txt" hello
  grim "$dir/typed.png"
  [ "$(differ "$dir/both.png" "$dir/typed.png")" -gt 50 ] || fail "the terminal's new text is not seen beside the layer"
  press -M logo -k space -m logo
  has "Super+Space over the terminal" front "keys true "
  click $((px + 200)) $((py + 36))
  settle
  has "a click on the layer" front "keys true "
  has "the terminal kept the keys" apps "keys 0 "
  press "touch $dir/wrong"
  [ ! -e "$dir/wrong" ] || fail "keys for the layer reached the terminal"
  has "the layer was not typed into" front "query [touch "
  press -k Escape
  await "Esc gives the keys back" apps "keys $win "
  press "echo again >$dir/again.txt" -k Return
  logged "the terminal is typed into again" "$dir/again.txt" again
  alive
}

# types into an empty search what Shift+Enter or Enter then starts
super_space() { press -M logo -k space -m logo; }
start() { # letters, the app it becomes, more keys for wtype
  super_space
  press "$1" "${@:3}"
  keys "$2" "$1 started"
  until_ "it runs" "$2 running"
  settle
}

part_search() {
  export XDG_DATA_DIRS=$dir/share LAUNCH_TERMINAL='foot -e' VK_DRIVER_FILES
  VK_DRIVER_FILES=$(printf '%s:' /usr/share/vulkan/icd.d/*.json)
  "$out/firefox" 90 &
  local outside=$!
  : >"$out/alpha.log"
  run --app-wait 5
  await "no picture" state "focus "
  settle
  press /
  shown "/"
  has "the empty field" search "4 rows, chosen 0 [Alpha Shell] Start"
  press "alp"
  has "typing" search "chosen 0 [Alpha Shell] Start"
  grim "$dir/typed.png"
  press -k Return
  hidden "Enter"
  keys slab.1 "started"
  until_ "the started app runs" "slab.1 running"
  settle
  : >"$out/alpha.log"
  super_space
  shown "Super+Space over an app"
  keys "" "the search has them"
  has "one app open" search "chosen 0 [Alpha Shell] Go to"
  super_space
  hidden "Super+Space again"
  keys slab.1 "back to the app"
  [ ! -s "$out/alpha.log" ] || fail "the terminal was sent $(od -An -c "$out/alpha.log" | head -3)"
  press "z"
  logged "the terminal does not have the keys again" "$out/alpha.log" z
  : >"$out/alpha.log"

  start brav slab.2 -k Return
  super_space
  has "the other app first" search "chosen 0 [Alpha Shell] Go to | Alpha Shell (Go to) | Bravo Notes (Go to)"
  press -k space
  keys slab.1 "Space in the empty field takes too"
  [ ! -s "$out/alpha.log" ] || fail "the terminal was sent $(od -An -c "$out/alpha.log" | head -3)"
  super_space
  press "brav"
  has "open before installed" search "chosen 0 [Bravo Notes] Go to | Bravo Notes (Go to) | Bravo Notes (Start)"
  press -k Return
  keys slab.2 "gone to it"
  centre() { echo "$(($(of "$1" 1) + $(of "$1" 3) / 2)),$(($(of "$1" 2) + $(of "$1" 4) / 2 - 11))"; }
  [ "$(middle)" = "$(centre slab.2)" ] || fail "going there looks at $(middle)"
  press "echo there >$dir/there.txt" -k Return
  logged "the app gone to did not get the keys" "$dir/there.txt" there
  start brav slab.3 -M shift -k Return -m shift

  super_space
  press "night"
  has "the setting and its value" search "chosen 0 [Day or night] Day"
  press -k Return
  has "turned" search "chosen 0 [Day or night] Night"
  has "turned" state " night true "
  has "the search stays" front "shown true "
  press -M ctrl z -m ctrl
  has "undone" state " night false "
  press -M ctrl -k BackSpace -m ctrl "depth"
  has "a number" search "chosen 0 [Depth] 100 %"
  press -k Right -k Right -k Right -k Left
  has "Right and Left" search "[Depth] 110 %"
  has "changed" state " changed true "
  grim "$dir/depth.png"
  press -M ctrl z -m ctrl
  has "one step of undo for the run" search "[Depth] 100 %"
  press -k Escape
  hidden "Esc"
  keys slab.3 "Esc gives the keys back"
  super_space
  press "overview"
  has "an action by a search word" search "chosen 0 [Go home] Run"
  press -k Return
  hidden "the action"
  keys "" "go home gives the keys to the desk"

  press /
  shown "/ on the desk"
  press "brav"
  local px py pw
  IFS=, read -r px py pw _ <<<"$(last front | sed 's/.* panel \([0-9,]*\) .*/\1/')"
  click $((px + pw / 2)) $((py + 68 + 23))
  keys slab.3 "a click on the row goes to the app used last"
  super_space
  click 40 1040
  hidden "a press beside it"
  keys "" "a press on the ground"

  press /
  press "web"
  has "the stand-in" search "[Web Stand-in] Start"
  has "it says that it runs already" search " outside"
  press -M ctrl -k BackSpace -m ctrl "gamm"
  press -k Return
  keys slab.4 "the terminal app"
  until_ "it has its window" "slab.4 running"
  has "not in our terminal" plane "app_id=foot "

  # a start in sight leaves the view; one out of sight flies there
  press -M ctrl -k Escape -m ctrl
  press -M ctrl 0 -m ctrl
  local lefts=() far
  for _ in $(seq 40); do lefts+=(-k Left); done
  press -M ctrl -M shift "${lefts[@]}" -m shift -m ctrl
  [ "$(middle | cut -d, -f1)" -gt 4000 ] || fail "not panned away: $(middle)"
  far=$(middle)
  start gamm slab.5 -M shift -k Return -m shift
  [ "$(middle)" = "$far" ] || fail "a start in sight moved the view: $far -> $(middle)"
  press -M ctrl -k Escape -m ctrl
  press oooooooooooooooo
  has "not zoomed in" plane "zoom=4.0 "
  start gamm slab.6 -M shift -k Return -m shift
  has "a start out of sight did not fly there" plane " zoom=1.0 "
  [ "$(middle)" = "$(centre slab.6)" ] || fail "flew to $(middle)"

  local history=$XDG_STATE_HOME/omaplane/launch-history want
  for want in $'\ttest-alpha.desktop' $'\tsetting:app.night' $'pick\tbrav\ttest-bravo.desktop' $'\taction:view.home'; do
    grep -qF "$want" "$history" || fail "not remembered: $want"
  done
  run --do search
  shown "--do search"
  has "the most used first" search "4 rows, chosen 0 [Gamma Tool] Start | Gamma Tool (Start) | Bravo Notes (Start) | Alpha Shell (Start) "
  alive
  kill "$outside" 2>/dev/null || true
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
none() { [[ "$(last menu)" != *"open true"* ]] || fail "$1: a menu is open: $(last menu)"; }
# the window as laid out: the cube, the app's title bar and window, bare ground, the second mute key
cube="1366 540" title="446 426" window="446 550" ground="300 800" mute="886 678"
with_app() { # arguments of the desk
  export XDG_DATA_HOME=$dir/data
  mkdir -p "$XDG_DATA_HOME/applications"
  : >"$dir/alpha.log"
  printf '[Desktop Entry]\nType=Application\nName=Alpha Shell\nExec=%s python3 -I %s/tools/termlog.py %s/alpha.log\n' "$term" "$here" "$dir" >"$XDG_DATA_HOME/applications/test-alpha.desktop"
  # placed by hand: where a new one goes depends on how long it takes to start
  run --do 'app.start test-alpha' --do 'app.move slab.1 296 446' --do 'thing.start cube' "$@"
  await "the app is there" plane "slab.1 running"
  await "the cube is there" things "thing.2 at"
  sleep 0.6
}

part_menu() {
  with_app
  # a right drag turns the view and opens nothing
  point "to $ground"
  point rdown
  local x
  for x in 320 360 400; do point "to $x 800"; done
  point rup
  await "a right drag turns the view" state "turn "
  [[ "$(last state)" != *"turn 0.0 "* ]] || fail "a right drag did not turn the view: $(last state)"
  none "a right drag"
  tap -M ctrl -k 0 -m ctrl
  await "home again" state "tilt 0.0 zoom 1.0 pan 0.0,0.0 turn 0.0 "
  sleep 0.4
  # shellcheck disable=SC2086
  right $window
  await "the app has the keys" plane "keys=slab.1"
  logged "the app did not get the right click" "$dir/alpha.log" '\[<2;'
  none "a right click in an app"

  # shellcheck disable=SC2086
  menu $title "app form sun lit Fill the view"
  grim "$dir/app-sun.png"
  tap x
  point "wheel -1"
  await "the wheel turns it" menu "lit Zoom to fit"
  tap -k Up -k Down -k Down -k Down -k Down -k Down
  await "it stops at its end" menu "lit Close"
  tap -k Escape
  closed "Esc"
  tap z
  logged "the keys did not go back to the app" "$dir/alpha.log" z
  ! grep -q x "$dir/alpha.log" || fail "a key typed at the menu reached the app"

  # shellcheck disable=SC2086
  menu $title "app"
  tap -k Return
  await "fills the view" plane "large=slab.1"
  sleep 0.8
  [[ "$(plane)" != *"size=300x210"* ]] || fail "Fill the view did nothing: $(plane)"
  tap -M logo -k Escape -m logo
  menu 960 20 "app"
  has "no way back from the filled view" menu "row Put it back"
  pick "row Put it back"
  await "puts it back" plane "size=300x210"
  sleep 0.8

  # a press beside the menu closes it and does nothing else: here on the app's close key
  # shellcheck disable=SC2086
  menu $ground "ground form list"
  click 580 426
  closed "a press outside"
  sleep 0.3
  has "the press beside the menu did something" plane "slab.1 running"
  # shellcheck disable=SC2086
  menu $ground "ground"
  pick "row Night"
  await "Night" state "night true"
  # shellcheck disable=SC2086
  menu $ground "ground"
  pick "row Undo"
  await "Undo" state "night false"

  # the cube: the sun and its ring, by keys and by hover
  # shellcheck disable=SC2086
  menu $cube "thing form sun lit Next shape"
  tap -k Down -k Down -k Right -k Up
  await "into the ring and turned" menu "sub Colour:Accent:true"
  sleep 0.4
  grim "$dir/thing-ring.png"
  tap -k Left
  await "and left" menu "lit Colour sub Colour:Accent:false"
  local at
  at=$(spot "row Shape")
  point "to $at"
  await "a submenu by hover" menu "sub Shape:"
  sleep 0.4
  pick "sub Ball"
  closed "a ring's entry"
  await "Ball" things "shape 0>1"

  # paused, then an open menu draws nothing
  # shellcheck disable=SC2086
  menu $cube "thing"
  pick "row Pause"
  await "pauses" plane "thing.2 still"
  # shellcheck disable=SC2086
  menu $cube "thing"
  has "no Resume" menu "row Resume"
  rests "with the menu open"
  point rdown
  point rup
  closed "a right press"
  # shellcheck disable=SC2086
  menu $cube "thing"
  pick "row Close"
  gone "Close did not close the cube" thing.2
  alive
}

part_list() {
  with_app --night --do 'setting.set menu.form 0'
  # shellcheck disable=SC2086
  menu $cube "thing form list"
  local at
  at=$(spot "row Glow")
  point "to $at"
  await "a submenu by hover" menu "sub Glow:"
  sleep 0.4
  grim "$dir/thing-list.png"
  tap -k Right -k Down
  await "gone into by keys" menu "sub Glow:Dimmer:true"
  tap -k Escape
  await "Esc leaves the submenu" menu ":false"
  tap p
  closed "a shortcut"
  await "P pauses" plane "thing.2 still"
  # shellcheck disable=SC2086
  menu $title "app form list"
  tap -M ctrl -k w -m ctrl
  closed "Ctrl+W"
  gone "Ctrl+W did not close the app" slab.1
  # the menu key opens one on the focused control while no app has the keys
  tap -k Menu
  await "the menu key" menu "open true kind desk."
  sleep 0.3
  tap -k Escape
  closed "Esc"
  # a control of the desk
  # shellcheck disable=SC2086
  menu $mute "desk.mute.1"
  grim "$dir/control-list.png"
  tap -k Return
  await "Mute" state "mute false,true,false,true"
  alive
}

checks front "$@" -- layer search menu list
