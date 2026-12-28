#!/usr/bin/env bash
# Builds, then clicks, drags, wheels and types at the window and reads back what it did. ONLY inside
# tools/headless.sh:
#   tools/headless.sh tools/check.sh
# It refuses otherwise, because wtype would type into whatever has the focus. Trials are recorded under a
# scratch HOME, never in the real ~/.cache/omaplane-lean.
if [ -z "${OMAPLANE_HEADLESS:-}" ] || [ "${XDG_RUNTIME_DIR:-}" != "${OMAPLANE_HEADLESS:-}" ]; then
  echo "refusing: run as tools/headless.sh tools/check.sh" >&2
  exit 1
fi
set -euo pipefail
cd "$(dirname "$0")/.."
export CARGO_TARGET_DIR=$PWD/target
timeout 600 nice cargo build --release --all-targets 2>&1 | tail -1

export LANG=${LANG:-en_US.UTF-8}
bin=$CARGO_TARGET_DIR/release/lean-proto
work=$(mktemp -d "$XDG_RUNTIME_DIR/check.XXXXXX")
# pictures worth a look afterwards
kept=$CARGO_TARGET_DIR/check
mkdir -p "$work/home" "$kept"
real=$HOME/.cache/omaplane-lean/trials.jsonl
record=$work/home/.cache/omaplane-lean/trials.jsonl
sum() { if [ -e "$1" ]; then sha256sum <"$1"; else echo absent; fi; }
real_before=$(sum "$real")

app=
# the headless seat has no keyboard and no pointer until one is made: hold one of each open
wtype -s 900000 &
keeper=$!
mkfifo "$work/pointer"
timeout 900 "$CARGO_TARGET_DIR/release/examples/pointer" <"$work/pointer" &
pointer=$!
exec 3>"$work/pointer"
trap 'kill $app $keeper $pointer 2>/dev/null || true; wait 2>/dev/null || true; rm -rf "$work"' EXIT
fail=0
passed=0

ok() { echo "ok    $1"; passed=$((passed + 1)); }
bad() { echo "FAIL  $1"; fail=$((fail + 1)); }

opts=()
start() { # options of the window
  opts=("$@")
  : >"$work/log"
  HOME=$work/home timeout 600 "$bin" --stats "$@" >"$work/log" 2>&1 &
  app=$!
  for _ in $(seq 100); do
    grep -q 'first frame' "$work/log" && break
    sleep 0.1
  done
  grep -q 'first frame' "$work/log" || { cat "$work/log"; exit 1; }
  sleep 0.8
  # somewhere empty, so that the first state line is there to be read
  mouse "to 1700 900"
  key 0
  sleep 0.6
}
stop() {
  local trouble='panicked|^error|wgpu error|validation'
  if grep -qiE "$trouble" "$work/log"; then bad "the log has an error: $(grep -iE "$trouble" "$work/log" | head -3)"; fi
  if ! kill -0 "$app" 2>/dev/null; then bad "the window had gone"; fi
  kill "$app" 2>/dev/null || true
  wait "$app" 2>/dev/null || true
  app=
}
mouse() { # pointer commands: to X Y, down, up, wheel N, sleep MS
  printf '%s\n' "$@" >&3
  sleep "$(awk -v n=$# 'BEGIN { print n * 0.1 + 0.25 }')"
}
key() { timeout 10 wtype -s 60 "$@"; sleep 0.3; }
chars() { local c; for c in "$@"; do key -- "$c"; done; }

# the last state line, and fields of it
state() { grep '^state:' "$work/log" | tail -1; }
field() { state | sed -n "s/.* $1 \([^ ]*\).*/\1/p"; }
vol() { state | sed -n 's/^state: volume \[\([^]]*\)\].*/\1/p' | tr -d ' ' | cut -d, -f$(($1 + 1)); }
expect() { # what, text that the state must hold
  if grep -qF -- "$2" <<<"$(state)"; then ok "$1 ($2)"; else bad "$1: wanted '$2', got: $(state)"; fi
}
near() { # what, strip, value, tolerance
  local v
  v=$(vol "$2")
  if ((v >= $3 - $4 && v <= $3 + $4)); then ok "$1: $v, wanted $3"; else bad "$1: $v, wanted $3 within $4"; fi
}

# where a thing is seen, with the options the window was started with and any more given
at() { local what=$1; shift; "$bin" "${opts[@]}" "$@" --where "$what"; }
to() { echo "to $(at "$@")"; }
click() { mouse "$(to "$@")" down up; }

# the knob's accent line must be under the pointer, with the knob's white above and below it
knob_under() { # what, x, y
  grim "$work/knob.png"
  if magick "$work/knob.png" -crop "1x13+$2+$(($3 - 6))" +repage txt:- | awk -F'[(,)]' '
      NR > 1 { y = NR - 8; r = $3; g = $4; b = $5
               if (y >= -2 && y <= 2 && r > 170 && g < 190 && b < 140 && r - b > 80) line = 1
               if ((y == -3 || y == 3) && r > 180 && g > 180 && b > 180) white++ }
      END { exit !(line && white == 2) }'; then
    ok "$1: the knob is drawn under the pointer"
  else
    bad "$1: no knob under the pointer at $2 $3"
    cp "$work/knob.png" "$kept/no-knob.png"
  fi
}
same() { # what, a, b
  local n
  n=$(magick compare -metric AE "$2" "$3" null: 2>&1 || true)
  if [ "${n%% *}" = 0 ]; then ok "$1: identical"; else bad "$1: $n pixels differ"; fi
}

echo "== keys: mute and transport"
keys_click() {
  click "mute 1"; expect "a mute key mutes" 'mute [0, 1, 0, 1]'
  click "mute 1"; expect "and unmutes" 'mute [0, 0, 0, 1]'
  mouse "$(to "mute 0")" down "to 1700 900" up
  expect "let go elsewhere, a key does nothing" 'mute [0, 0, 0, 1]'
  click "key 1"; expect "the transport key pauses" 'playing false'
  click "key 1"; expect "and plays" 'playing true'
}

slider() { # strip 0 starts at 72
  local v x y
  # held by the knob, the value is the one whose knob is under the pointer
  mouse "$(to "knob 0 72")" down
  for v in 90 100 50 25 0 60; do
    mouse "$(to "knob 0 $v")"
    near "drag to the height of $v" 0 "$v" 2
    read -r x y <<<"$(at "knob 0 $v")"
    knob_under "at $v" "$x" "$y"
  done
  mouse "to 1700 0"; near "dragged far above the groove" 0 100 0
  mouse "to 100 1079"; near "dragged far below it" 0 0 0
  mouse up
  # held off its middle, the knob keeps that offset
  mouse "$(to "knob 0 0")" down up
  read -r x y <<<"$(at "knob 0 0")"
  mouse "to $x $((y + 5))" down
  near "pressed 5 px below the knob's middle, it stays" 0 0 0
  mouse "to $x $((y - 25))"
  near "and follows from there" 0 "$(at_height 30)" 3
  mouse up
  # pressed in the groove, the knob comes under the pointer and does not jump at the first move
  click "knob 0 80"; near "click in the groove at 80" 0 80 2
  read -r x y <<<"$(at "knob 0 80")"
  knob_under "after a click in the groove" "$x" "$y"
  mouse "$(to "knob 0 30")" down; near "press in the groove at 30" 0 30 2
  local before
  before=$(vol 0)
  read -r x y <<<"$(at "knob 0 30")"
  mouse "to $((x + 1)) $y"; near "no jump at the first move" 0 "$before" 1
  mouse up
}
# the value that 30 px of pointer travel up make, at the slider's place on the window
at_height() {
  local y0 y1
  read -r _ y0 <<<"$(at "knob 0 0")"
  read -r _ y1 <<<"$(at "knob 0 100")"
  awk -v d="$1" -v a="$y0" -v b="$y1" 'BEGIN { printf "%d", d * 100 / (a - b) + 0.5 }'
}

turn() { # value the pointer is moved to (as if the dial started at V0 = $1), value wanted
  mouse "$(to "dial 2 $1 18")"
  near "dial turned to $1" 2 "$2" 1
}
dial() { # strip 2 starts at 60
  mouse "$(to "dial 2 60 18")" down
  near "pressing a dial does not change it" 2 60 0
  turn 80 80
  turn 95 95
  turn 110 100 # into the gap at the bottom
  turn 125 100
  turn 140 100 # over it
  turn 160 100 # the pointer is where 27 would be: the value stays
  turn 150 90 # back at once, by as much as the pointer goes back
  turn 130 70
  turn 100 40
  turn 60 0
  turn 40 0
  turn 50 10
  mouse up
  # from the other end, into the gap and over it
  mouse "$(to "dial 2 10 18")" down
  turn -10 0
  turn -30 0
  turn -50 0
  turn -40 10
  turn -50 0
  mouse up
  mouse "$(to "dial 2 0 0")" down up
  near "a click in the middle of a dial leaves it" 2 0 0
  key d; expect "D: up and down" 'updown 1'
  local x y
  read -r x y <<<"$(at "dial 2 0 0")"
  mouse "to $x $y" down "to $x $((y - 60))"; near "up and down: 60 px up" 2 40 1
  mouse "to $x $((y - 30))"; near "up and down: back down 30 px" 2 20 1
  mouse "to $((x + 200)) $((y - 30))"; near "up and down: sideways does nothing" 2 20 1
  mouse "to $x $((y + 90))"; near "up and down: below the start" 2 0 0
  mouse up
  key d; expect "D: round the dial" 'updown 0'
}

wheel() {
  local v
  v=$(vol 1)
  mouse "$(to "knob 1 $v")" "wheel -3"; near "wheel up on a slider" 1 $((v + 3)) 0
  mouse "wheel 5"; near "wheel down on a slider" 1 $((v - 2)) 0
  v=$(vol 3)
  mouse "$(to "dial 3 $v 18")" "wheel -2"; near "wheel up on a dial" 3 $((v + 2)) 0
  mouse "wheel 4"; near "wheel down on a dial" 3 $((v - 2)) 0
}

drag_canvas() {
  mouse "to 300 300" down "to 330 320" up
  expect "dragging the canvas moves" 'pan 30 20'
  expect "and names the place" 'place moved'
}

for set in "30 left" "30 right" "40 right"; do
  read -r angle pos <<<"$set"
  echo "== pointer at $angle degrees, console $pos"
  start --frozen --angle "$angle" --pos "$pos"
  keys_click
  slider
  dial
  wheel
  drag_canvas
  stop
done

echo "== a window of another size, as a tiling compositor gives it"
start --frozen
ipc=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -name 'sway-ipc.*.sock' | head -1)
timeout 10 swaymsg -s "$ipc" 'floating enable, resize set 1200 px 900 px, move absolute position 0 px 0 px' >/dev/null
sleep 0.8
opts+=(--win 1200x900)
click "mute 0"; expect "a key is hit where it now is" 'mute [1, 0, 0, 1]'
mouse "$(to "knob 0 72")" down "$(to "knob 0 40")" up
near "a slider too" 0 40 2
grim "$kept/resized.png"
stop

echo "== every key of the help"
start --frozen
i=1
for a in 0 10 15 20 30 40; do key "$i"; expect "key $i" "angle $a "; i=$((i + 1)); done
key 5
for l in true evened between; do key t; expect "T" "light $l "; done
for n in white accent off; do key m; expect "M" "neon $n "; done
key n; expect "N" 'night 1'; key n; expect "N again" 'night 0'
key q; expect "Q" 'place left'; key e; expect "E" 'place right'; key w; expect "W" 'place middle'
key -k Left; expect "arrow left" 'pan -20 0'
key -k Right; key -k Right; expect "arrow right" 'pan 20 0'
key -k Down; expect "arrow down" 'pan 20 20'
key -k Up; key -k Up; expect "arrow up" 'pan 20 -20'
key -M shift -k Left -m shift; expect "Shift and an arrow go far" 'pan -80 -20'
key w
for c in 2 4 6 1; do key c; expect "C" "count $c "; sleep 0.3; done
for c in dial slider both; do key v; expect "V" "controls $c "; done
key d; expect "D" 'updown 1'; key d; expect "D again" 'updown 0'
chars "["; expect "[" 'eye 1800'; chars "]"; expect "]" 'eye 2500'
key p; expect "P unfreezes" 'frozen 0'; key p; expect "P freezes" 'frozen 1'
mouse "to 1700 900"
# the meters stand where they stopped
key h; expect "H hides the help" 'help 0'; grim "$work/nohelp.png"; key h; expect "H shows it" 'help 1'
grim "$work/first.png"
if cmp -s "$work/first.png" "$work/nohelp.png"; then bad "H did not change the picture"; else ok "H changes the picture"; fi
key -k space; sleep 0.8; expect "Space leans the camera" 'tilt 30 zoom 0.50'
# keys and sliders are still hit where they are seen
mouse "$(to "mute 0" --tilt 30 --zoom 0.5)" down up; expect "a key clicked in the leaned view" 'mute [1, 0, 0, 1]'
mouse "$(to "mute 0" --tilt 30 --zoom 0.5)" down up; expect "and back" 'mute [0, 0, 0, 1]'
mouse "$(to "knob 0 72" --tilt 30 --zoom 0.5)" down "$(to "knob 0 40" --tilt 30 --zoom 0.5)" up
near "a slider dragged in the leaned view" 0 40 3
mouse "$(to "knob 0 40" --tilt 30 --zoom 0.5)" down "$(to "knob 0 72" --tilt 30 --zoom 0.5)" up
near "and back" 0 72 3
mouse "to 1700 900"
key -k space; sleep 1; expect "Space leans back" 'tilt 0 zoom 1.00'
# the focus is now on the slider of strip 0
key i; expect "I" 'tilt 5 '; key k; expect "K" 'tilt 0 '
key o; expect "O" 'zoom 1.10'; key l; expect "L" 'zoom 1.00'
key i; key i; key o; key 0; sleep 1; expect "0 rests" 'tilt 0 zoom 1.00'
expect "Tab starts from the slider used" 'focus Slider(0)'
key -k Tab; expect "Tab" 'focus Dial(1)'
key -k Tab; expect "Tab" 'focus Slider(1)'
key -M shift -k Tab -m shift; expect "Shift Tab" 'focus Dial(1)'
v=$(vol 1)
chars "+"; near "+" 1 $((v + 1)) 0
chars "="; near "=" 1 $((v + 2)) 0
chars "-"; near "-" 1 $((v + 1)) 0
for _ in 1 2 3 4 5 6; do key -k Tab; done
expect "Tab reaches the mute keys" 'focus Mute(0)'
key -k Return; expect "Enter presses" 'mute [1, 0, 0, 1]'
key -k Return; expect "and again" 'mute [0, 0, 0, 1]'
for _ in 1 2 3 4 5; do key -k Tab; done
expect "Tab reaches the transport keys" 'focus Transport(1)'
key -k Return; expect "Enter pauses" 'playing false'
key -k Return
stop

echo "== trials: leaving one restores, and only the control asked for works"
round() { state | sed -n 's/.* trial \(set\|read\) round \([0-9]*\) .*/\2/p'; }
asked() { state | sed -n 's/.* round [0-9]* \(dial\|slider\) .*/\1/p'; }
asked_strip() { state | sed -n 's/.* strip \([0-9]*\) target .*/\1/p'; }
asked_target() { state | sed -n 's/.* target \([0-9]*\)$/\1/p'; }
start --angle 30
click "mute 1"
click "knob 0 20"
before=$(state | sed 's/ playing.*//')
restored() { expect "$1: values restored" "$before playing"; expect "$1: left" 'trial none'; }
key r; expect "R starts the set trial" 'trial set round 1 '
s=$(asked_strip)
v=$(vol "$s")
if [ "$(asked)" = dial ]; then
  mouse "$(to "knob $s $v")" "wheel -3" sleep\ 100; near "the slider is dead in a dial round" "$s" "$v" 0
  mouse "$(to "dial $s $v 18")" "wheel -3"; near "the dial is not" "$s" $((v + 3 > 100 ? 100 : v + 3)) 0
else
  mouse "$(to "dial $s $v 18")" "wheel -3" sleep\ 100; near "the dial is dead in a slider round" "$s" "$v" 0
  mouse "$(to "knob $s $v")" "wheel -3"; near "the slider is not" "$s" $((v + 3 > 100 ? 100 : v + 3)) 0
fi
click "mute 2"; expect "mute keys are dead in a trial" 'mute [0, 0, 0, 0]'
chars 2 t c v
expect "keys that change the page are dead in a trial" 'angle 30 light between'
expect "and the count" 'count 1 controls both'
key -k Escape; restored "Escape"
key f; expect "F starts the read trial" 'trial read round 1 '
click "strip $(asked_strip)"; expect "a click answers" 'trial read round 2 '
key -k Escape; restored "Escape in the second round"
# a drag that is under way must not go on after Escape, or into the next round
key r
while [ "$(asked)" != slider ]; do key -k Escape; key r; done
s=$(asked_strip)
mouse "$(to "knob $s $(vol "$s")")" down
key -k Escape
mouse "$(to "knob $s 10")"
mouse up
restored "Escape while dragging"
key r
while [ "$(asked)" != slider ]; do key -k Escape; key r; done
s=$(asked_strip)
mouse "$(to "knob $s $(vol "$s")")" down
key -k space; expect "Space ends the round" 'trial set round 2 '
s2=$(vol "$s")
mouse "$(to "knob $s 10")"
mouse up
near "the drag did not go on into the next round" "$s" "$s2" 0
key -k Escape; restored "Escape"

echo "== the set trial to its end"
# from the value shown to the target, by the control asked for
set_to() { # control strip target
  local v
  v=$(vol "$2")
  if [ "$1" = slider ]; then
    click "knob $2 $3"
  else
    mouse "$(to "dial $2 $v 18")" down "$(to "dial $2 $(awk -v a="$v" -v b="$3" 'BEGIN { print a + (b - a) / 2 }') 18")" "$(to "dial $2 $3 18")" up
  fi
}
key r
for n in $(seq 12); do
  [ "$(round)" = "$n" ] || bad "wanted round $n: $(state)"
  [ "$n" = 1 ] && sleep 1.5
  control=$(asked) s=$(asked_strip) target=$(asked_target)
  set_to "$control" "$s" "$target"
  near "round $n, $control" "$s" "$target" 2
  [ "$n" = 1 ] && grim "$kept/set-trial.png"
  if ((n % 2)); then key -k space; else click "done"; fi
done
restored "the end of the set trial"
expect "results are shown" 'results 3 '
mouse "to 1700 900"
grim "$kept/set-results.png"
grep -E '^(set|dial|slider)' "$work/log" | tail -3
key -k Escape; expect "Escape clears the results" 'results 0 '

echo "== the read trial to its end"
key f
for n in $(seq 12); do
  [ "$(round)" = "$n" ] || bad "wanted round $n: $(state)"
  s=$(asked_strip)
  # one wrong answer, to see it counted
  if [ "$n" = 12 ]; then s=$(((s + 1) % 4)); fi
  if [ "$n" = 1 ]; then grim "$kept/read-trial.png"; fi
  # by its name, and by its control
  if ((n % 2)); then click "strip $s"; elif [ "$(asked)" = dial ]; then click "dial $s 50 0"; else click "knob $s 50"; fi
done
restored "the end of the read trial"
expect "results are shown" 'results 3 '
mouse "to 1700 900"
grim "$kept/read-results.png"
grep -E '^(read|dial|slider)' "$work/log" | tail -3
stop

echo "== the record"
if [ "$(wc -l <"$record")" = 2 ]; then ok "two lines written"; else bad "wanted two lines in $record"; fi
line() { sed -n "$1p" "$record" | jq -e "$2" >/dev/null; }
holds() { if line "$2" "$3"; then ok "$1"; else bad "$1: $(sed -n "$2p" "$record")"; fi; }
holds "set: 12 rounds, 6 dial, 6 slider" 1 '.trial == "set" and (.rounds | length) == 12 and ([.rounds[] | select(.control == "dial")] | length) == 6'
holds "set: every value within 2" 1 'all(.rounds[]; (.set - .target) | fabs <= 2)'
holds "set: both controls start equally far, at least 20" 1 '([.rounds[] | select(.control == "dial") | .distance] | sort) == ([.rounds[] | select(.control == "slider") | .distance] | sort) and all(.rounds[]; .distance >= 20)'
holds "set: the first round's time is its own (1.5 s waited)" 1 '.rounds[0].ms >= 1500 and .rounds[0].ms < 8000 and all(.rounds[1:][]; .ms > 0 and .ms < 8000)'
holds "read: 12 rounds, 6 dial, 6 slider" 2 '.trial == "read" and (.rounds | length) == 12 and ([.rounds[] | select(.control == "dial")] | length) == 6'
holds "read: 11 right" 2 '([.rounds[] | select(.clicked == .loudest)] | length) == 11 and .dial.right + .slider.right == 11'
holds "read: the loudest is clear by 6" 2 'all(.rounds[]; (.volumes | sort) as $v | $v[3] - $v[2] >= 6)'
cp "$record" "$kept/trials.jsonl"
if [ "$(sum "$real")" = "$real_before" ]; then ok "the real record is untouched ($real_before)"; else bad "$real changed"; fi

echo "== frames"
presented() { grep '^presented' "$work/log" | tail -1 | awk '{ print $2 }'; }
still() { # what: no frame between two reports 5 s apart
  local a b
  sleep 5.5
  a=$(presented)
  sleep 5.5
  b=$(presented)
  if [ "$a" = "$b" ]; then ok "$1: $a frames, then none"; else bad "$1: $a then $b frames"; fi
}
start --frozen
still "frozen"
mouse "to 400 400" "to 900 200" "to 1500 800"
still "frozen, after the pointer moved over the canvas"
key p
a=$(presented)
sleep 5.5
b=$(presented)
if ((b > a + 60)); then ok "with the meters moving, frames are drawn ($a to $b)"; else bad "meters: $a to $b frames"; fi
key p
still "frozen again"
key -k space
still "after the camera has leaned"
stop

echo "== $passed passed, $fail failed"
exit $((fail > 0))
