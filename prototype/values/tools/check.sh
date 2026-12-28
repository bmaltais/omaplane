#!/usr/bin/env bash
# Builds, then drives the window with keys and a virtual pointer and reads back what it did. ONLY inside
# tools/headless.sh:
#   tools/headless.sh tools/check.sh
# It refuses otherwise, because wtype would type into whatever has the focus. S saves to a scratch file,
# never to sets/mine.toml.
if [ -z "${OMAPLANE_HEADLESS:-}" ] || [ "${XDG_RUNTIME_DIR:-}" != "${OMAPLANE_HEADLESS:-}" ]; then
  echo "refusing: run as tools/headless.sh tools/check.sh" >&2
  exit 1
fi
set -euo pipefail
cd "$(dirname "$0")/.."
export CARGO_TARGET_DIR=$PWD/target
export LANG=${LANG:-en_US.UTF-8}
built=$(timeout 600 nice cargo build --release --all-targets 2>&1) || { echo "$built"; exit 1; }
if grep -E '^(warning|error)' <<<"$built"; then exit 1; fi
bin=$CARGO_TARGET_DIR/release/values-proto
work=$(mktemp -d "$XDG_RUNTIME_DIR/check.XXXXXX")
mine=$work/mine.toml
shipped() { cat sets/moulded.toml sets/keycaps.toml sets/low.toml | sha256sum; if [ -e sets/mine.toml ]; then sha256sum <sets/mine.toml; fi; }
before=$(shipped)

app=
# the headless seat has no keyboard and no pointer until one is made: hold one of each open
wtype -s 600000 &
keeper=$!
mkfifo "$work/pointer"
timeout 600 "$CARGO_TARGET_DIR/release/examples/pointer" <"$work/pointer" &
pointer=$!
exec 3>"$work/pointer"
trap 'kill $app $keeper $pointer 2>/dev/null || true; wait 2>/dev/null || true; rm -rf "$work"' EXIT
fail=0
passed=0
ok() { echo "ok    $1"; passed=$((passed + 1)); }
bad() { echo "FAIL  $1"; fail=$((fail + 1)); }

start() {
  : >"$work/log"
  timeout 300 "$bin" --stats --mine "$mine" >"$work/log" 2>&1 &
  app=$!
  for _ in $(seq 100); do
    grep -q 'first frame' "$work/log" && break
    sleep 0.1
  done
  grep -q 'first frame' "$work/log" || { cat "$work/log"; exit 1; }
  sleep 0.8
}
stop() {
  local trouble='panicked|^error|wgpu error|validation'
  if grep -qiE "$trouble" "$work/log"; then bad "the log has an error: $(grep -iE "$trouble" "$work/log" | head -3)"; fi
  if ! kill -0 "$app" 2>/dev/null; then bad "the window had gone"; fi
  kill "$app" 2>/dev/null || true
  wait "$app" 2>/dev/null || true
  app=
}
mouse() { # pointer commands: to X Y, down, up, wheel N
  printf '%s\n' "$@" >&3
  sleep "$(awk -v n=$# 'BEGIN { print n * 0.09 + 0.2 }')"
}
key() { timeout 10 wtype -s 40 "$@"; sleep 0.25; }
# where a thing is seen: ID or ID@X, then the options that give the page it is on
to() { local what=$1; shift; echo "to $("$bin" --mine "$mine" "$@" --where "$what")"; }
click() { mouse "$(to "$@")" down up; }
drag() { # from to, then options
  local a=$1 b=$2
  shift 2
  mouse "$(to "$a" "$@")" down "$(to "$b" "$@")" up
}
state() { grep '^state:' "$work/log" | tail -1; }
expect() { # what, text that the state must hold
  if grep -qF -- "$2" <<<"$(state) "; then ok "$1 ($2)"; else bad "$1: wanted '$2', got: $(state)"; fi
}
value() { state | sed -n "s/.* $1 \([0-9]*\) .*/\1/p"; }
near() { # what, field of the state, value: within one, as a pointer lands on a whole pixel
  local v
  v=$(value "$2")
  if ((v >= $3 - 1 && v <= $3 + 1)); then ok "$1 ($2 $v)"; else bad "$1: $2 $v, wanted $3"; fi
}
frames() { grep '^frames' "$work/log" | tail -1 | awk '{ print $2 }'; }
still() { # no frame between two reports
  local a b
  sleep 1.6
  a=$(frames)
  sleep 2.2
  b=$(frames)
  if [ -n "$a" ] && [ "$a" = "$b" ]; then ok "$1: no frames while nothing moves (stays at $a)"; else bad "$1: $a then $b frames"; fi
}

start
still "board at rest"

echo "== set keys"
key 2; expect "2" 'set keycaps '
key 3; expect "3" 'set low '
key 4; expect "4 with nothing saved changes nothing" 'set low '
key 1; expect "1" 'set moulded '

echo "== page keys"
key b; expect "B" 'view desk '
key b; expect "B again" 'view board '
key n; expect "N" 'night 1 '
key n; expect "N again" 'night 0 '
key a; expect "A" 'accent indigo '
for _ in 1 2 3 4 5 6 7; do key a; done
expect "A goes round the eight accents" 'accent orange '
key g; expect "G takes the glass off" 'glass 0 '
key g; expect "G again" 'glass 1 '
key v; expect "V lines the tray with velvet" 'velvet 1 '
key v; expect "V again" 'velvet 0 '
key t; expect "T hides the tuner" 'tuner 0 '
key t; expect "T shows it" 'tuner 1 '
key m; expect "M" 'reduced 1 '
key m; expect "M again" 'reduced 0 '
key -k space; sleep 0.8; expect "Space leans the camera" 'tilt 32 '
key -k Escape; expect "Esc looks straight down" 'tilt 0 '
sleep 0.5

echo "== pointing, pressing, toggling"
mouse "$(to live.key)"; expect "a key is pointed at" 'hover live.key '
mouse down; expect "and pressed" 'pressed live.key '
mouse up; expect "letting go turns it on" ' key 1 '
click live.switch; expect "a switch toggles" 'switch 0 '
click live.check; expect "a checkbox toggles" 'check 0 '
click live.strip.2; expect "one of several is chosen" 'strip 2 '
mouse "$(to live.key)" down "to 1700 20" up; expect "let go elsewhere, a key does nothing" ' key 1 '

echo "== slider and dial"
drag live.slider@0.4 live.slider@0.8; near "a slider is dragged" slider 80
drag live.dial@65 live.dial@90; near "a dial is turned" dial 90
v=$(value dial)
mouse "wheel -2"; expect "and takes the wheel" "dial $((v + 2)) "
key -k Left; expect "and the arrows" "dial $((v + 1)) "
still "after the controls have moved"

echo "== tuner"
click name.dial; expect "a click on the board picks the role" 'role dial '
click sample.readout.0; expect "a click on a gauge picks its cover's numbers" 'role readout '
drag tune.glass.rim@0.85 tune.glass.rim@0.5 --role readout; expect "a material's number is tuned" 'tuned glass.rim=0.5 '
click name.key; expect "and another" 'role key '
drag tune.key.rest@0.44 tune.key.rest@0.625; expect "a role's height is tuned" 'tuned key.rest=12 '
drag over.depth@0.5 over.depth@0.25; expect "an overall slider moves" 'depth=50 '
key s; expect "S saves set 4" 'set mine sets 4 '
if grep -qE '^depth = 50\b' "$mine" && sed -n '/^\[key\]/,/^\[primary\]/p' "$mine" | grep -qE '^rest = 12\b'; then
  ok "the file has both numbers"
else
  bad "mine.toml lacks them"
fi
drag over.depth@0.25 over.depth@0.75 --set 4; expect "moved on after saving" 'depth=150 '
key x; expect "X: the set as loaded" 'depth=50 '
key 1; expect "the shipped set is as it was" 'depth=100 '
stop

echo "== reload"
start
key 4; expect "the saved set is loaded" 'set mine sets 4 '
expect "with its overall slider" 'depth=50 '
drag tune.key.rest@0.625 tune.key.rest@0.5 --set 4; expect "and its height: the knob was at 12" 'tuned key.rest=8 '

echo "== the desk"
key 1; expect "1" 'set moulded '
key b; expect "B" 'view desk '
click gauge.0 --view desk; expect "a desk gauge picks the meter's and the glass's numbers" 'role meter '
click lining --view desk; expect "the tray's floor picks the lining's numbers" 'role lining '
drag tune.velvet.glow@0.5667 tune.velvet.glow@0.3 --view desk --role lining; expect "and one is tuned" 'tuned velvet.glow=0.45 '
click desk.mute.0 --view desk; expect "a mute key mutes" 'mute [1, 0, 0, 1]'
drag desk.dial.1@45 desk.dial.1@70 --view desk; v=$(state | sed -n 's/.* volume \[72, \([0-9]*\), .*/\1/p')
if ((v >= 69 && v <= 71)); then ok "a desk dial is turned (45 to $v)"; else bad "a desk dial is turned: $(state)"; fi
still "desk, paused"
click desk.key.1 --view desk; expect "play" 'playing 1 '
a=$(frames)
sleep 2.2
b=$(frames)
if ((b > a + 30)); then ok "the meters move ($a to $b frames)"; else bad "meters: $a to $b frames"; fi
click desk.key.1 --view desk; expect "pause" 'playing 0 '
still "desk, paused again"
key f; sleep 0.3; key f; sleep 0.3
if kill -0 "$app" 2>/dev/null; then ok "F leaves full screen and takes it again"; else bad "F closed the window"; fi
stop
start
key q; sleep 0.5
if kill -0 "$app" 2>/dev/null; then bad "Q did not close the window"; stop; else ok "Q closes the window"; wait "$app" 2>/dev/null || true; app=; fi

if [ "$(shipped)" = "$before" ]; then ok "nothing in sets/ was written"; else bad "sets/ changed"; fi
echo "== $passed passed, $fail failed in ${SECONDS}s"
exit $((fail > 0))
