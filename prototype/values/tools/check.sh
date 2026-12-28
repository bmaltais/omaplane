#!/usr/bin/env bash
# Builds, then drives the window with keys and a virtual pointer and reads back what it did. ONLY inside
# tools/headless.sh:
#   tools/headless.sh tools/check.sh
# It refuses otherwise, because wtype would type into whatever has the focus. Presets go to a scratch
# folder, never to presets/.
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
dir=$work/presets
shipped() {
  cat sets/*.toml | sha256sum
  if [ -d presets ]; then find presets -type f -exec sha256sum {} + | sort; fi
}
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
  timeout 600 "$bin" --stats --presets "$dir" >"$work/log" 2>&1 &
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
key() { timeout 10 wtype -s 30 "$@"; sleep 0.2; }
named() { # a named key, N times
  for _ in $(seq "${2:-1}"); do timeout 10 wtype -s 20 -k "$1"; done
  sleep 0.25
}
ctrl() { key -M ctrl "$1" -m ctrl; }
# where a thing is seen: ID or ID@X, then the options that give the page it is on
to() {
  local what=$1 at
  shift
  if at=$("$bin" --presets "$dir" "$@" --where "$what"); then echo "to $at"; else echo "FAIL  not on the page: $what" >&2; echo "sleep 0"; fi
}
click() { mouse "$(to "$@")" down up; }
drag() { # from over to, then options
  local a=$1 b=$2 c=$3
  shift 3
  mouse "$(to "$a" "$@")" down "$(to "$b" "$@")" "$(to "$c" "$@")" up
}
state() { grep '^state:' "$work/log" | tail -1; }
expect() { # what, text that the state must hold
  if grep -qF -- "$2" <<<"$(state) "; then ok "$1 ($2)"; else bad "$1: wanted '$2', got: $(state)"; fi
}
frames() { grep '^frames' "$work/log" | tail -1 | awk '{ print $2 }'; }
still() { # no frame between two reports
  local a b
  sleep 1.4
  a=$(frames)
  sleep 2.1
  b=$(frames)
  if [ -n "$a" ] && [ "$a" = "$b" ]; then ok "$1: no frames while nothing moves (stays at $a)"; else bad "$1: $a then $b frames"; fi
}
holds() { # what, file, line
  if grep -qxF -- "$3" "$2" 2>/dev/null; then ok "$1"; else bad "$1: no line '$3' in $2: $(cat "$2" 2>&1)"; fi
}

mkdir -p "$dir"
printf 'name = Old\nbase = low\n\n[key]\nrest = 7\nglitter = 3\n' >"$dir/old.toml"
start
expect "starts in the settings view, flat" 'view settings way flat open none '
expect "a file with an unknown name loads, and says so" 'mine 1 [Old] '
if grep -q 'skipped unknown \[key\] glitter' "$work/log"; then ok "the unknown name is reported"; else bad "no report of the unknown name"; fi
still "settings at rest"

echo "== keyboard, changed marks, undo"
# from the first preset's tile: the next tile, save as new, copy, search, way, then the list
named Tab 7
expect "Tab reaches the first setting" 'focus s.app.accent '
named Down 2
expect "Down goes to the next" 'focus s.overall.light_direction '
named Right
expect "Right moves it" 'changes 1 [overall.light_direction] '
expect "by one step" 'light_direction=312 '
named Right 2
expect "a run of steps is one undo step" 'undo 1 '
ctrl z; expect "Ctrl+Z" 'changes 0 [] '
key -M ctrl -M shift z -m shift -m ctrl; expect "Ctrl+Shift+Z" 'light_direction=318 '
named Delete; expect "Del puts it back" 'light_direction=309 '
ctrl z; expect "and that is undone too" 'light_direction=318 '

echo "== drag, put back, wheel, home"
drag s.overall.depth@0.5 s.overall.depth@0.6 s.overall.depth@0.75
expect "a slider is dragged" 'depth=150 '
expect "the whole drag is one step" 'undo 2 '
click back.overall.depth --over depth=150 --over light_direction=318; expect "the put back key" 'depth=100 '
mouse "$(to s.overall.depth)" "wheel 2"; expect "the wheel over the panel scrolls" 'scroll 4 '
expect "and changes nothing" 'changes 1 [overall.light_direction] '
mouse "wheel -2"; expect "and back" 'scroll 0 '
ctrl 0; expect "Ctrl+0" 'changes 0 [] '
ctrl z; expect "Ctrl+0 is undone" 'light_direction=318 '
click home --over light_direction=318; expect "the Home key" 'changes 0 [] '

echo "== the look shelf"
click look.1; expect "a tile picks its preset" 'look Low '
ctrl z; expect "and undo takes it back" 'look Moulded '

echo "== hold C"
key /; key softness; named Return
expect "search finds by name and gives the focus" 'focus s.overall.softness '
named Right
expect "softness moved" 'softness=105 '
timeout 10 wtype -P c -s 1500 -p c &
sleep 0.6
expect "C held shows the preset" 'compare 1 '
expect "as it is" 'softness=100 '
wait $!
sleep 0.3
expect "let go, the changes are back" 'compare 0 '
expect "with the change" 'softness=105 '

echo "== search"
key /
key shiny
expect "letters go to the field" 'query shiny '
expect "not to the page's keys" 'night 0 '
named Down
expect "Down reaches the first result" 'focus go.overall.gloss '
named Right
expect "and Right moves its setting there" 'changes 2 [overall.softness,overall.gloss] '
named Up; expect "Up goes back to the field" 'focus search '
named Down
named Return
expect "choosing it closes the search" 'query none '
expect "and focuses the setting" 'focus s.overall.gloss '
key /; key glit; named Escape; expect "Esc empties the field" 'query none '
named Escape; expect "Esc leaves it" 'focus way.0 '
key n; expect "and N is a page key again" 'night 1 '
key n

echo "== four ways, by keyboard"
ctrl 0
key o; expect "O: unfold" 'way unfold '
named Tab 3; named Return
expect "Enter opens a group" 'open light '
named Tab 3; named Right
expect "its other setting" 'focus s.overall.softness '
named Escape; expect "Esc closes it" 'open none '
expect "and the face has the focus" 'focus group.light '
key o; expect "O: spill" 'way spill '
named Tab 3; named Return; expect "spill opens" 'open light '
named Escape; expect "and closes" 'open none '
key o; expect "O: tray" 'way tray '
named Tab 3; named Return; expect "a tray swings out" 'open light '
sleep 0.4
named Escape; expect "and back" 'open none '
key o; expect "O: flat again" 'way flat '

echo "== four ways, by pointer"
ctrl 0
click way.1; expect "unfold is chosen" 'way unfold '
click group.materials@0.04 --way unfold; expect "a face unfolds" 'open materials '
sleep 0.4
click group.glass@0.04 --way unfold --open materials; expect "and a group in it" 'open materials,glass '
sleep 0.4
still "with groups open"
click group.materials@0.04 --way unfold --open materials,glass; expect "closing takes what is in it" 'open none '
click way.2; expect "spill" 'way spill '
click group.parts@0.04 --way spill; expect "parts takes the place" 'open parts '
sleep 0.4
click group.key@0.04 --way spill --open parts; expect "a group in it" 'open parts,key '
sleep 0.4
click path.root --way spill --open parts,key; expect "the path leads back" 'open none '
click way.3; expect "tray" 'way tray '
click group.parts@0.04 --way tray; expect "a tray" 'open parts '
sleep 0.4
click group.dial@0.04 --way tray --open parts; expect "a tray over it" 'open parts,dial '
sleep 0.4
drag s.dial.edge@0.66 s.dial.edge@0.5 s.dial.edge@0.25 --way tray --open parts,dial
expect "a part's number in a tray" 'changes 1 [dial.edge] '
click groupback.parts --way tray --open parts --num dial.edge=3; expect "a closed group puts all back" 'changes 0 [] '
click s.dial.rest@0.4 --way tray --open parts,dial; expect "a tray over a tray has its face's setting too" 'changes 1 [dial.rest] '
ctrl z
click trayx.parts --way tray --open parts,dial; expect "a tray's cross closes it and what is over it" 'open none '
click way.0

echo "== presets"
rm "$dir/old.toml"
stop
start
drag s.overall.depth@0.5 s.overall.depth@0.6 s.overall.depth@0.75
click preset.saveas --over depth=150; expect "save as new asks for a name" 'focus pname '
key 'Night owl'
named Return
expect "the preset is there" 'mine 1 [Night_owl] '
expect "and in use, without changes" 'changes 0 [] '
holds "its file has the name" "$dir/night-owl.toml" 'name = Night owl'
holds "and its base" "$dir/night-owl.toml" 'base = moulded'
holds "and the number that differs" "$dir/night-owl.toml" 'depth = 150'
if [ "$(grep -c '=' "$dir/night-owl.toml")" = 3 ]; then ok "and nothing else"; else bad "more in the file: $(cat "$dir/night-owl.toml")"; fi
key /; key corners; named Return; named Right
click preset.over --over depth=150 --over corners=105; holds "overwrite" "$dir/night-owl.toml" 'corners = 105'
click preset.rename --over depth=150; key Owl; named Return
holds "rename" "$dir/night-owl.toml" 'name = Owl'
click preset.copy; expect "copy" 'mine 2 [Owl,Owl_copy] '
click preset.delete; expect "delete" 'mine 1 [Owl] '
if [ ! -e "$dir/owl-copy.toml" ]; then ok "its file is gone"; else bad "owl-copy.toml stayed"; fi
ctrl z; expect "delete is undone" 'mine 2 [Owl,Owl_copy] '
holds "with its file" "$dir/owl-copy.toml" 'name = Owl copy'
stop
start
expect "presets are loaded again" 'mine 2 [Owl,Owl_copy] '
click look.3; expect "one of my own is picked" 'look Owl_copy '
expect "with its number" 'depth=150 '

echo "== the desk beside the panel"
drag desk.dial.1@45 desk.dial.1@60 desk.dial.1@70
v=$(state | sed -n 's/.* volume \[72, \([0-9]*\), .*/\1/p')
if ((v >= 67 && v <= 73)); then ok "a desk dial is turned (45 to $v)"; else bad "a desk dial is turned: $(state)"; fi
click desk.mute.0; expect "a mute key mutes" 'mute [1, 0, 0, 1]'
click live.switch; expect "a sample below is live" 'switch 0 '
click desk.key.1; expect "play" 'playing 1 '
a=$(frames); sleep 2.1; b=$(frames)
if ((b > a + 30)); then ok "the meters move ($a to $b frames)"; else bad "meters: $a to $b frames"; fi
click desk.key.1; expect "pause" 'playing 0 '
still "desk paused"

echo "== the panel put away: the things themselves"
click look.0
ctrl 0
key p; expect "P puts the panel away" 'away 1 '
still "panel away"
mute=$("$bin" --presets "$dir" --away --where desk.mute.0)
on=(--away --card desk.mute.0 --from "${mute/ /,}")
mouse "to $mute" right; expect "a right click raises the copy of a key" 'card key '
sleep 0.4
still "the copy raised"
a=$("$bin" --presets "$dir" "${on[@]}" --where h.key.edge)
read -r ax ay <<<"$a"
mouse "to $ax $ay" down "to $((ax - 40)) $ay" up
expect "a handle is dragged and every key changes" 'changes 1 [key.edge] '
named Right; expect "and the arrows move it" 'focus h.key.edge '
ctrl z; ctrl z; expect "one drag and one step, two undos" 'changes 0 [] '
click state.2 "${on[@]}"; click h.key.pressed "${on[@]}" --state 2; named Down
expect "the pressed height is set on its state" 'changes 1 [key.pressed] '
click more "${on[@]}"; click a.key.dome@0.9 "${on[@]}" --more
expect "a number with no handle, in the card" 'changes 2 [key.pressed,key.dome] '
click groupback.key "${on[@]}" --more --num key.dome=3; expect "put back from the card" 'changes 0 [] '
named Escape; expect "Esc puts the card away" 'card none '
named Tab 3; key e; expect "E raises the focused thing's copy" 'away 1 card key '
named Escape
mouse "to 700 150" right; expect "a right click on the bare surface" 'card surface '
sleep 0.4
bare=(--away --card surface --from 700,150)
click a.app.night.1 "${bare[@]}"; expect "night, on the surface card" 'night 1 '
ctrl z
mouse "to 500 1000" down up; expect "a press outside puts it away" 'card none '
read -r sx sy <<<"$("$bin" --presets "$dir" --away --where sun)"
mouse "to $((sx - 40)) $((sy - 40))" down "to $((sx + 20)) $sy" up
expect "the sun is dragged: direction" 'light_direction=90 '
ctrl z; expect "and height, in one step" 'changes 0 [] '
named Right; expect "the arrows turn it" 'light_direction=312 '
ctrl z
key /; key button; named Down
expect "button: parts, one line each" 'focus goto.key '
named Return; expect "a result leads to the thing" 'card key '
named Escape
key /; key softness; named Return
expect "what has no thing is on the surface" 'card surface '
named Escape
key p; expect "P brings the panel back" 'away 0 '

echo "== board and desk"
key 1; key b; expect "B: the board" 'view board '
key 2; expect "2: keycaps" 'look Keycaps '
key 1; expect "1: moulded" 'look Moulded '
click live.check --view board; expect "a checkbox toggles" 'check 0 '
click name.key --view board
drag tune.key.rest@0.44 tune.key.rest@0.5 tune.key.rest@0.625 --view board; expect "the tuner's change is a change" 'changes 1 [key.rest] '
key x; expect "X puts it back" 'changes 0 [] '
key b; expect "B: the desk" 'view desk '
key b; expect "B: settings again" 'view settings '
key q; sleep 0.5
if kill -0 "$app" 2>/dev/null; then bad "Q did not close the window"; stop; else ok "Q closes the window"; wait "$app" 2>/dev/null || true; app=; fi

if [ "$(shipped)" = "$before" ]; then ok "nothing in sets/ or presets/ was written"; else bad "sets/ or presets/ changed"; fi
echo "== $passed passed, $fail failed in ${SECONDS}s"
exit $((fail > 0))
