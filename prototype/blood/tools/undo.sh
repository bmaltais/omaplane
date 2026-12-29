#!/usr/bin/env bash
# Undo of everything done to the plane, in hidden sways. Pictures and logs go to OUT.
#   tools/undo.sh [OUT]
# walk:  one history, in order: apps and a thing moved, sized, filled, turned, views moved, settings; all the
#        way back and all the way forward again, one gesture a step (needs foot).
# rules: actions by name, what is no step, apps started and closed, what is put back out of view.
# motion: the way back animated or not, an app that will not take a size, shapes chosen while the cube is paused.
# keys:  whose Ctrl+Z it is while an app has the keys; a text field keeps its own (needs foot).
# shellcheck disable=SC2329  # parts and their helpers are called through checks (window.sh)
# shellcheck disable=SC2086  # a point is kept as two words, x y
set -euo pipefail
source "$(dirname "$0")/window.sh"

entries() {
  entry test-term Terminal 'foot -o csd.preferred=none -o pad=0x0 -W 60x20 bash --norc'
  entry test-silent Silent 'sleep 60'
  entry test-log Logger "foot -o csd.preferred=none -o pad=0x0 -W 60x20 python3 -I $here/tools/termlog.py $out/keys/term.log"
  entry test-asker Asker "python3 -I $here/tools/asker.py $out/keys/asker.log"
  entry test-flat Flat "python3 -I $here/tools/flat.py 400 300 $out/rules/flat"
}

# every start of a part keeps what the one before it said, for tools/validate.sh
run() {
  stop
  # nothing of the run before: the cubes are kept now
  rm -f "${XDG_STATE_HOME:?}/omaplane/plane"
  [ ! -f "$dir/desk.log" ] || cat "$dir/desk.log" >>"$dir/earlier.log"
  : >"$dir/desk.log"
  build/desk --demo-sound --stats --app-wait 2 "$@" >"$dir/desk.log" 2>&1 &
  desk=$!
}

# bare ground at the window's lower left, also once the view has made room for a slab
GROUND="80 1000"

things() { grep '^things' "$dir/desk.log" | tail -1; }
# a number of the things line: what follows the word $1
of_thing() { things | sed "s/.* $1 \([^ ]*\).*/\1/" | sed 's/\.0//g'; }
seen_thing() { of_thing seen | tr , ' '; }
# a wait that ends a run of one key or of the wheel
apart_() { sleep 0.9; }
press() { wtype -s 120 -d 20 "$@"; }
z() { press -M ctrl -k z -m ctrl; settle; }
zz() { press -M ctrl -M shift -k z -m shift -m ctrl; settle; }
# all that a step can change, as the program says it
snap() {
  echo "$(view) $(plane | grep -o 'large=[^ ]*') $(plane | grep -o '| slab[^|]* size=[0-9x]*' | tr '\n' ' ')" \
    "$(things | sed 's/focused [0-9]*//; s/ seen [^ ]*//') $(state | grep -o 'look [A-Za-z]* night [a-z]*')"
}
drag() { # from x y, by dx dy
  point "to $1 $2"
  point down
  for i in 1 2 3 4; do point "to $(($1 + $3 * i / 4)) $(($2 + $4 * i / 4))"; done
  point up
}
same() { # what, expected
  [ "$(snap)" = "$2" ] || fail "$1: $(snap), expected $2"
}

# like until_, for a program that has just been started: on a loaded machine that alone can take longer
started() { # what, text the plane line has
  for _ in $(seq 200); do
    [[ "$(plane) " == *"$2"* ]] && return 0
    sleep 0.1
  done
  until_ "$1" "$2"
}

# the states after each step, the first before any
S=()
N=()
step_done() { # what
  settle
  [ "$(snap)" != "${S[-1]}" ] || fail "$1 changed nothing: $(snap)"
  S+=("$(snap)")
  N+=("$1")
}
keys_back() { press -M ctrl -k Escape -m ctrl; settle; }

part_walk() {
  local x y sx sy i
  run --reduced --do 'app.start test-term' --do 'app.go slab.1' --do 'thing.start cube' --do 'app.move thing.2 2200 800'
  started "a terminal and a cube" "slab.1 running"
  until_ "the cube placed" "thing.2 still at=2200,800"
  settle
  keys_back
  S=("$(snap)") N=(start)

  read -r sx sy <<<"$(on1 100 -20)"
  drag "$sx" "$sy" 60 -40
  step_done "a drag of its bar"
  read -r sx sy <<<"$(on1 $(($(of slab.1 3) + 4)) $(($(of slab.1 4) + 4)))"
  drag "$sx" "$sy" 90 60
  step_done "a drag of its corner"
  keys_back
  read -r sx sy <<<"$(on1 100 -20)"
  double "$sx" "$sy"
  until_ "large" "size=1920x1042 "
  step_done "filling the view"
  double 200 18
  local before=${S[-2]#*middle=}
  until_ "put back" "middle=${before%% *} "
  step_done "putting it back"
  keys_back

  read -r x y <<<"$(seen_thing)"
  drag "$x" "$y" 70 20
  step_done "turning the cube"
  read -r x y <<<"$(seen_thing)"
  point "to $x $y"
  point "wheel 1"
  point "wheel 1"
  point "wheel 1"
  step_done "three notches of the wheel on the cube"
  read -r x y <<<"$(seen_thing)"
  drag "$x" $((y + $(of_thing edge) * 3 / 4)) -60 -50
  step_done "moving the cube"
  read -r x y <<<"$(seen_thing)"
  click "$x" "$y"
  step_done "the cube's next shape"

  drag $GROUND 120 -90
  step_done "a pan"
  point "to $GROUND"
  point "wheel 1"
  point "wheel 1"
  step_done "two notches of zoom"
  press eee
  step_done "three presses of E"
  press i
  step_done "a lean"
  press -k Escape
  step_done "looking straight down"
  press n
  step_done "night"
  press 2
  step_done "another look"
  # one key that does two things is one step
  press -M ctrl -k 0 -m ctrl
  step_done "Ctrl+0"

  local last=$((${#S[@]} - 1))
  grim "$dir/done.png"
  for ((i = last; i > 0; i--)); do
    z
    same "undo of ${N[$i]}" "${S[$((i - 1))]}"
  done
  grim "$dir/start.png"
  # under them is what --do did: it moved the cube there, and the view went to the terminal once it had come
  z
  z
  [[ "$(things)" != *"at 2282,882 "* && "$(things)" != *"at 2282.0,882.0 "* ]] || fail "the move asked by --do is no step: $(things)"
  zz
  zz
  # that gave the terminal the keys again, as going to it does
  keys_back
  same "redo of what --do asked" "${S[0]}"
  for ((i = 1; i <= last; i++)); do
    zz
    same "redo of ${N[$i]}" "${S[$i]}"
  done
  [ "$failed" = 0 ] || return 0
  # Z alone and Ctrl+Y are the same two
  press z
  settle
  same "Z" "${S[$((last - 1))]}"
  press -M ctrl -k y -m ctrl
  settle
  same "Ctrl+Y" "${S[$last]}"
}

# the last word of an answer to --do is in the log
answered() {
  for _ in $(seq 200); do
    grep -q "^desk: $2" "$dir/desk.log" && return 0
    sleep 0.1
  done
  logged "$1" "$dir/desk.log" "^desk: $2"
}
# x of slab 1, every value the program said since line $1
xs_since() { tail -n +"$1" "$dir/desk.log" | grep '^plane' | grep -o 'slab.1 [a-z]* at=-*[0-9]*' | sed 's/.*at=//' | uniq; }
lines() { wc -l <"$dir/desk.log"; }

part_rules() {
  local was from

  # an action is a step like a hand's; a closed app's step is passed over in silence
  run --reduced --do 'app.start test-silent' --do 'thing.start cube' --do 'app.move thing.2 2200 800' \
    --do 'app.move thing.2 2200 200' --do 'app.move slab.1 200 900' --do 'app.close slab.1' --do 'undo'
  answered "undo by name" "undo: done"
  started "the cube's move is undone, the closed app's is passed over" "thing.2 still at=2200,800 "
  [[ "$(plane)" != *slab.1* ]] || fail "undo started a closed app: $(plane)"
  run --reduced --do 'app.start test-silent' --do 'app.move slab.1 200 900' --do 'undo' --do 'undo' --do 'redo' --do 'redo'
  answered "starting is not undone" "undo: there is nothing to undo"
  answered "a second redo" "redo: there is nothing to do again"
  started "redo by name" "slab.1 starting at=200,900 "

  # also a setting's run that came back
  run --do 'setting.step app.shadows 2' --do 'setting.step app.shadows -2' --do 'undo'
  answered "a run of a setting that came back" "undo: there is nothing to undo"

  # what ends where it began is no step, and two of a key apart are two
  run --reduced
  started "up" "zoom="
  settle
  was=$(view)
  drag $GROUND 100 60
  settle
  from=$(view)
  apart_
  point "to $GROUND"
  point down
  point "to 180 940"
  point "to $GROUND"
  point up
  point "wheel 2"
  point "wheel -2"
  press nn
  z
  [ "$(view)" = "$was" ] || fail "something that ended where it began was a step: $(view), expected $was"
  zz
  [ "$(view)" = "$from" ] || fail "redo: $(view), expected $from"
  press o
  apart_
  press o
  settle
  z
  [[ "$(view)" == *"zoom=1.1"* ]] || fail "two presses of a key apart were one step: $(view)"
  z
  [ "$(view)" = "$from" ] || fail "the first of them: $(view), expected $from"

  # a view that goes to a new app is not a step, nor is a pointer passing over
  run --do 'app.start test-term'
  started "a terminal" "slab.1 running"
  settle
  was=$(view)
  [[ "$was" != *"middle=960,540 "* ]] || fail "the view did not move to the first app: $was"
  point "to 960 540"
  point "to $GROUND"
  z
  [ "$(view)" = "$was" ] || fail "the view following a new app was undone: $(view)"

  # out of view: the view goes there, and that is no step
  run --reduced --do 'app.start test-silent' --do 'app.move slab.1 5000 0' --do 'app.move slab.1 5000 600'
  started "moved away twice" "slab.1 silent at=5000,600"
  settle
  [ "$(middle)" = "960,540" ] || [[ "$(middle)" == *,540 ]] || fail "the view left home: $(view)"
  was=$(middle)
  z
  until_ "the second move undone" "at=5000,0 "
  [ "$(middle)" != "$was" ] || fail "it is out of view and the view did not go there: $(view)"
  grim "$dir/shown.png"
  from=$(middle)
  z
  [[ "$(plane)" != *"at=5000,"* ]] || fail "going there was a step of its own: $(plane)"
  [ "$(middle)" != "$from" ] || fail "back out of view and the view stayed: $(view)"

}

part_motion() {
  local x y sx sy was from n a

  # the way back glides as the way there was seen; reduced motion jumps
  for a in "" --reduced; do
    run $a --do 'app.start test-silent' --do 'app.move slab.1 200 900' --do 'app.move slab.1 900 900'
    started "moved" "at=900,900"
    settle
    n=$(lines)
    z
    until_ "back" "at=200,900"
    n=$(xs_since $((n + 1)) | wc -l)
    if [ -z "$a" ]; then
      ((n >= 4)) || fail "the way back was not animated: $n places said"
    else
      ((n == 1)) || fail "reduced motion, and $n places said"
    fi
  done
  run --do 'view.set zoom=2 seconds=0.3'
  started "zoomed" "zoom=2.0"
  settle
  n=$(frames)
  z
  [[ "$(view)" == *"zoom=1.0"* ]] || fail "view not back: $(view)"
  (($(frames) - n >= 8)) || fail "the view went back in $(($(frames) - n)) frames"

  # in the middle of a drag, what it did so far is taken back
  run --reduced --do 'thing.start cube' --do 'thing.size thing.1 120'
  started "a cube" "thing.1 still"
  settle
  read -r x y <<<"$(seen_thing)"
  was=$(of_thing at)
  point "to $x $((y + $(of_thing edge) * 3 / 4))"
  point down
  point "to $((x + 200)) $((y + 150))"
  settle
  [ "$(of_thing at)" != "$was" ] || fail "the cube was not dragged: $(things)"
  press -M ctrl -k z -m ctrl
  settle
  [ "$(of_thing at)" = "$was" ] || fail "Ctrl+Z in a drag: $(things), was at $was"
  point up
  settle
  z
  [ "$(of_thing edge)" = 96 ] || fail "the step under the drag: $(things)"

  # an app that takes no other size: nothing hangs or loops
  run --reduced --do 'app.start test-flat' --do 'app.go slab.1'
  started "a fixed app" "slab.1 running"
  settle
  keys_back
  was=$(place slab.1)
  read -r sx sy <<<"$(on1 100 -20)"
  drag "$sx" "$sy" 100 40
  settle
  from=$(place slab.1)
  apart_
  read -r sx sy <<<"$(on1 404 304)"
  drag "$sx" "$sy" 80 50
  # past the time an asked size counts
  sleep 1.2
  [ "$(place slab.1)" = "$from" ] || fail "the fixed app changed: $(place slab.1)"
  z
  [ "$(place slab.1)" = "$was" ] || fail "a refused size was in the way: $(place slab.1), expected $was"
  zz
  [ "$(place slab.1)" = "$from" ] || fail "redo: $(place slab.1), expected $from"
  # and straight after asking, it costs one press
  read -r sx sy <<<"$(on1 404 304)"
  drag "$sx" "$sy" 80 50
  press -M ctrl -k z -m ctrl
  apart_
  press -M ctrl -k z -m ctrl
  settle
  [ "$(place slab.1)" = "$was" ] || fail "after a refused size, two presses: $(place slab.1), expected $was"

  # shapes chosen while the cube is paused are steps, and stay when it goes on
  run --do 'thing.start cube'
  started "a cube" "thing.1 running"
  # most of the way through its first shape
  sleep 2.5
  read -r x y <<<"$(seen_thing)"
  point "to $x $y"
  press p
  until_ "paused" "thing.1 still"
  click "$x" "$y"
  apart_
  click "$x" "$y"
  settle
  [ "$(of_thing shape)" = "2>2" ] || fail "two clicks: $(things)"
  press p
  sleep 1.5
  [ "$(of_thing shape)" = "2>2" ] || fail "it left the chosen shape at once: $(things)"
  press -M ctrl -k z -m ctrl
  until_ "resume undone" "thing.1 still"
  settle
  z
  [[ "$(of_thing shape)" == *">1" ]] || fail "second shape undone: $(things)"
  z
  [[ "$(of_thing shape)" == *">0" ]] || fail "first shape undone: $(things)"
  apart_
  press -M ctrl -k z -m ctrl
  until_ "the pause undone" "thing.1 running"
}

# what the terminal has been sent since the last call
mark=0
got() { python3 -I -c 'import sys; print(repr(open(sys.argv[1], "rb").read()[int(sys.argv[2]):])[2:-1])' "$dir/term.log" "$mark"; }
expect() { # what, bytes
  sleep 0.3
  [ "$(got)" = "$2" ] || fail "$1: the terminal got '$(got)', expected '$2'"
  mark=$(stat -c %s "$dir/term.log")
}
zoomed_out() { point "to $GROUND"; apart_; point "wheel -1"; settle; [[ "$(view)" != *"zoom=1.0"* ]] || fail "$1: no zoom: $(view)"; }

part_keys() {
  local sx sy was
  run --reduced --do 'app.start test-log' --do 'app.go slab.1'
  started "a terminal that writes down what it gets" "slab.1 running"
  for _ in $(seq 50); do [ -f "$dir/term.log" ] && break; sleep 0.1; done
  settle
  press ab
  expect "the terminal has the keys" ab

  # typed last: over bare ground it is still the app's
  was=$(view)
  point "to $GROUND"
  z
  expect "after typing" '\x1a'
  [ "$(view)" = "$was" ] || fail "typed last, and the view moved: $(view)"

  # done to the plane last: over bare ground it is the plane's, there and forward
  zoomed_out "first"
  was=$(view)
  z
  expect "over ground after a zoom" ''
  [[ "$(view)" == *"zoom=1.0"* ]] || fail "not undone: $(view)"
  zz
  expect "forward over ground" ''
  [ "$(view)" = "$was" ] || fail "not done again: $(view), expected $was"
  [[ "$(plane)" == *" keys=slab.1 "* ]] || fail "the keys went: $(plane)"
  press z
  expect "a plain z is typing" z

  # over the app it is the app's
  zoomed_out "second"
  was=$(view)
  read -r sx sy <<<"$(seen 1 300 200)"
  point "to $sx $sy"
  z
  expect "over the app" '\x1a'
  [ "$(view)" = "$was" ] || fail "over the app, and the view moved: $(view)"

  # a click in the app is a thing done in the app (the terminal is told of it too)
  zoomed_out "third"
  read -r sx sy <<<"$(seen 1 300 200)"
  click "$sx" "$sy"
  sleep 0.3
  mark=$(stat -c %s "$dir/term.log")
  was=$(view)
  point "to $GROUND"
  z
  expect "after a click in the app" '\x1a'
  [ "$(view)" = "$was" ] || fail "clicked in the app last, and the view moved: $(view)"

  # a text field of ours keeps its own
  keys_back
  press n
  press b
  until_ "the board" "page=board"
  settle
  read -r sx sy <<<"$(build/desk --demo-sound --view board --where live.field)"
  click "$sx" "$sy"
  settle
  z
  [[ "$(state)" == *" night true "* && "$(state)" == *"view board"* ]] || fail "Ctrl+Z in the text field undid: $(state)"

  # an app's own maximize key, just pressed, is a step too
  run --reduced --do 'app.start test-asker' --do 'app.go slab.1'
  started "an app that asks for itself" "slab.1 running"
  settle
  was=$(place slab.1)
  press m
  until_ "large by its own asking" "large=slab.1 "
  until_ "and drawn so" "size=1920x1042 "
  settle
  keys_back
  z
  [[ "$(plane)" != *"large="* && "$(place slab.1)" == "$was" ]] || fail "the app's own maximize was not undone: $(plane)"
}

checks undo "$@" -- walk rules motion keys
