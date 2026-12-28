#!/usr/bin/env bash
# Builds, then drives the window with keys and a virtual pointer and reads back what it did. One command:
#   tools/check.sh
# The parts run side by side, each in its own headless session (tools/headless.sh) with its own scratch
# folder. A part refuses to run outside one, because wtype would type into whatever has the focus. Presets go
# to a scratch folder, never to presets/.
#   tools/check.sh PART...   only these
set -Eeuo pipefail
cd "$(dirname "$0")/.."
export CARGO_TARGET_DIR=$PWD/target
# not through a cargo wrapper, which can turn target/ into a link shared with other worktrees
if [ -x "$HOME/.cargo/bin/cargo" ]; then PATH=$HOME/.cargo/bin:$PATH; fi
export LANG=${LANG:-en_US.UTF-8}
bin=$CARGO_TARGET_DIR/release/values-proto
PARTS=(keys ways presets things menus mode mode-tap mode-done mode-ends sun ring open-turn open-point open-list habit desk new-light new-parts)

shipped() {
  cat sets/*.toml | sha256sum
  if [ -d presets ]; then find presets -type f -exec sha256sum {} + | sort; fi
}

if [ "${1:-}" != --part ]; then
  built=$(timeout 600 nice cargo build --release --all-targets 2>&1) || { echo "$built"; exit 1; }
  if grep -E '^(warning|error)' <<<"$built"; then exit 1; fi
  if [ $# -gt 0 ]; then PARTS=("$@"); fi
  SECONDS=0
  before=$(shipped)
  logs=$(mktemp -d "${TMPDIR:-/tmp}/check.XXXXXX")
  trap 'rm -rf "$logs"' EXIT
  pids=()
  for p in "${PARTS[@]}"; do
    timeout 300 tools/headless.sh tools/check.sh --part "$p" >"$logs/$p" 2>&1 &
    pids+=($!)
  done
  for i in "${!PARTS[@]}"; do
    p=${PARTS[i]}
    status=0
    wait "${pids[i]}" || status=$?
    # a part that stopped early has not said so itself
    grep -q '^done in ' "$logs/$p" || echo "FAIL  part $p did not finish (exit $status)" >>"$logs/$p"
    echo "=== $p"
    cat "$logs/$p"
  done
  if [ "$(shipped)" = "$before" ]; then echo "ok    nothing in sets/ or presets/ was written"; else echo "FAIL  sets/ or presets/ changed"; fi | tee "$logs/shipped"
  passed=$(cat "$logs"/* | grep -c '^ok ' || true)
  fail=$(cat "$logs"/* | grep -c '^FAIL' || true)
  echo "== $passed passed, $fail failed in ${SECONDS}s"
  exit $((fail > 0))
fi

if [ -z "${OMAPLANE_HEADLESS:-}" ] || [ "${XDG_RUNTIME_DIR:-}" != "${OMAPLANE_HEADLESS:-}" ]; then
  echo "refusing: run as tools/check.sh" >&2
  exit 1
fi
work=$(mktemp -d "$XDG_RUNTIME_DIR/check.XXXXXX")
dir=$work/presets

app=
# the headless seat has no keyboard and no pointer until one is made: hold one of each open
wtype -s 600000 &
keeper=$!
mkfifo "$work/pointer"
timeout 600 "$CARGO_TARGET_DIR/release/examples/pointer" <"$work/pointer" &
pointer=$!
exec 3>"$work/pointer"
trap 'kill $app $keeper $pointer 2>/dev/null || true; wait 2>/dev/null || true; rm -rf "$work"' EXIT
# say where a part stopped early: the machine is shared, so it may be only slowness
trap 'echo "stopped at line $LINENO: $BASH_COMMAND"' ERR
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; }

start() { # options
  : >"$work/log"
  timeout 600 "$bin" --stats --presets "$dir" "$@" >"$work/log" 2>&1 &
  app=$!
  for _ in $(seq 300); do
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
until_state() { # what, text: waits for the state to hold the text, then says so as `expect`
  for _ in $(seq 150); do
    grep -qF -- "$2" <<<"$(state) " && break
    sleep 0.1
  done
  expect "$1" "$2"
}
mark() { marked=$(wc -l <"$work/log"); }
never() { # what, text that no state since `mark` may have held
  if tail -n +$((marked + 1)) "$work/log" | grep '^state:' | grep -qF -- "$2"; then bad "$1: '$2' since the mark"; else ok "$1"; fi
}
same() { # what, parts, then two lists of options: each part is seen in the same place on both pages
  local what=$1 parts=$2 part a b
  local -a one=() two=()
  shift 2
  while [ "$1" != -- ]; do one+=("$1"); shift; done
  shift
  two=("$@")
  for part in $parts; do
    a=$("$bin" --presets "$dir" "${one[@]}" --where "$part") b=$("$bin" --presets "$dir" "${two[@]}" --where "$part")
    [ "$a" = "$b" ] || { bad "$what: $part at $a, then at $b"; return; }
  done
  ok "$what"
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
holds_in() { # file, section, line
  if grep -qxF -- "$3" <<<"$(awk -v s="[$2]" '/^\[/ { in_s = $0 == s } in_s' "$1" 2>/dev/null)"; then ok "the file has [$2] $3"; else bad "no [$2] $3 in $1: $(cat "$1" 2>&1)"; fi
}
# go to a named stop, however many steps away it is
reach() { # key, ID
  for _ in $(seq 60); do
    [[ "$(state) " == *" focus $2 "* ]] && return 0
    timeout 10 wtype -s 20 -k "$1"
    sleep 0.2
  done
  bad "$1 never reaches $2: $(state)"
}
tabto() { reach Tab "$1"; }
downto() { reach Down "$1"; }

# Each new setting is found by an everyday word, changed, undone and redone; then all are saved in a preset,
# which is loaded again and copied, so that the copy shows what was read.
changed() { state | sed -n 's/.* changes [0-9]* \[\([^]]*\)\] .*/\1/p'; }
is_changed() { [[ ",$(changed)," == *",$1,"* ]]; }
new_settings() { # "section.key|words"...
  local each id word value
  declare -A set_to=()
  start
  for each in "$@"; do
    id=${each%%|*} word=${each#*|}
    # the field has the focus after the first, and there "/" is a letter
    [[ "$(state) " == *" focus search "* ]] || key /
    key "$word"
    downto "go.$id"
    named Right
    is_changed "$id" || named Left
    if is_changed "$id"; then ok "'$word' finds $id and it is changed"; else bad "$id is not changed: $(state)"; fi
    value=$(state | sed -n "s/.* tuned ${id//./\\.}=\([^ ]*\) .*/\1/p")
    set_to[$id]=$value
    ctrl z
    if is_changed "$id"; then bad "$id: undo left it changed"; else ok "$id is undone"; fi
    key -M ctrl -M shift z -m shift -m ctrl
    if is_changed "$id"; then ok "$id is done again"; else bad "$id: redo did nothing"; fi
    named Escape 2
  done
  click preset.saveas
  key 'All new'
  named Return
  expect "saved as a preset" 'mine 1 [All_new] '
  for each in "$@"; do
    id=${each%%|*}
    holds_in "$dir/all-new.toml" "${id%%.*}" "${id#*.} = ${set_to[$id]}"
  done
  stop
  start
  click look.All_new; expect "the preset is loaded again" 'look All_new '
  expect "without changes" 'changes 0 [] '
  click preset.copy
  if diff <(grep -v '^name' "$dir/all-new.toml") <(grep -v '^name' "$dir/all-new-copy.toml") >/dev/null; then
    ok "every number of it was read back"
  else bad "read back differently: $(diff "$dir/all-new.toml" "$dir/all-new-copy.toml")"; fi
  stop
}

part_keys() {
mkdir -p "$dir"
printf 'name = Old\nbase = low\n\n[key]\nrest = 7\nglitter = 3\n' >"$dir/old.toml"
start
expect "starts in the settings view, flat" 'view settings way flat open none '
expect "a file with an unknown name loads, and says so" 'mine 1 [Old] '
if grep -q 'skipped unknown \[key\] glitter' "$work/log"; then ok "the unknown name is reported"; else bad "no report of the unknown name"; fi
still "settings at rest"

echo "== keyboard, changed marks, undo"
# Tab follows the page from top to bottom: the looks, their actions, search, the ways, then the settings
tabto search
tabto way.0
named Tab
expect "Tab goes from the ways of opening to the first setting" 'focus s.app.accent '
named Down
expect "Down goes to the next setting" 'focus s.app.night '
downto s.overall.light_direction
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
click look.Low; expect "a tile picks its preset" 'look Low '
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
key d; expect "and D is a page key again" 'night 1 '
key d

stop
}

part_ways() {
start
echo "== four ways, by keyboard"
ctrl 0
key o; expect "O: unfold" 'way unfold '
tabto group.light; named Return
expect "Enter opens a group" 'open light '
tabto s.overall.softness; named Right
expect "a setting of the group, not on its face" 'changes 1 [overall.softness] '
named Escape; expect "Esc closes it" 'open none '
expect "and the face has the focus" 'focus group.light '
key o; expect "O: spill" 'way spill '
tabto group.light; named Return; expect "spill opens" 'open light '
named Escape; expect "and closes" 'open none '
key o; expect "O: tray" 'way tray '
tabto group.light; named Return; expect "a tray swings out" 'open light '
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

stop
}

part_presets() {
mkdir -p "$dir"
echo "== presets"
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
click look.Owl_copy; expect "one of my own is picked" 'look Owl_copy '
expect "with its number" 'depth=150 '
stop

echo "== a preset file from before the new settings"
dir=$work/older
mkdir -p "$dir"
printf 'name = Older\nbase = moulded\n\n[overall]\nsoftness = 150\ndepth = 80\n\n[key]\nradius = 12\n' >"$dir/older.toml"
start
click look.Older; expect "it loads" 'look Older '
expect "with its numbers" 'depth=80 '
expect "and its softness" 'softness=150 '
expect "without changes" 'changes 0 [] '
if grep -qE 'skipped|left out' "$work/log"; then bad "something of it was not taken: $(grep -E 'skipped|left out' "$work/log")"; else ok "nothing of it is left out"; fi
click preset.copy
if diff <(grep '=' "$dir/older.toml" | grep -v '^name') <(grep '=' "$dir/older-copy.toml" | grep -v '^name') >/dev/null; then
  ok "the new settings come from its built-in: the copy holds only the old numbers"
else bad "the copy differs: $(cat "$dir/older-copy.toml")"; fi

stop
}

part_things() {
start
echo "== the panel put away: the things themselves"
click look.Moulded
ctrl 0
key p; expect "P puts the panel away" 'away 1 '
still "panel away"
mute=$("$bin" --presets "$dir" --away --where desk.mute.0)
on=(--away --card desk.mute.0 --from "${mute/ /,}")
mouse "to $mute" right; expect "a right click opens a key's menu" 'pop desk.mute.0 '
click m.1 --away --menu desk.mute.0 --from "${mute/ /,}"; expect "Change its look raises the copy of a key" 'card key '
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
tabto desk.mute.2; key e; expect "E raises the focused thing's copy" 'away 1 card key '
named Escape
mouse "to 700 150" right; expect "a right click on the bare surface" 'pop surface '
key e; expect "and E, its look of everything" 'card surface '
sleep 0.4
bare=(--away --card surface --from '700,150')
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

stop
}

# the lists, by the form that is always a list
part_menus() {
start --num menu.form=0
key p
local dial at open
dial=$("$bin" --presets "$dir" --away --where desk.dial.1)
open=(--away --num menu.form=0 --menu desk.dial.1 --from "${dial/ /,}")
echo "== the menu of a thing: mouse"
mouse "to $dial" right; expect "a right click opens a dial's menu" 'pop desk.dial.1 pick mute '
still "a menu open"
click m.0 "${open[@]}"; expect "an entry is chosen by a click" 'mute [0, 1, 0, 1]'
expect "and the menu closes" 'pop none '
mouse "to $dial" right
mouse "wheel 1"; expect "the wheel goes through the entries" 'pick solo '
expect "and does not turn the dial below" 'volume [72, 45, 60, 30]'
named Return; expect "Enter takes the chosen one" 'mute [1, 0, 1, 1]'
mouse "to $dial" right
named Down; named Escape; expect "Esc changes nothing" 'mute [1, 0, 1, 1] playing 0'
expect "and closes" 'pop none '
mouse "to $dial" right; mouse "to $dial" right; expect "a right click closes it" 'pop none '
mouse "to $dial" right; mouse "to 700 180" down up; expect "a press beside it closes it" 'pop none '
expect "and nothing else" 'card none '
mouse "to $dial" right
key q; expect "a letter takes its entry" 'mute [1, 1, 1, 1]'
mouse "to $dial" right
key e; expect "E: change its look" 'card dial '
named Escape

echo "== by the keys"
tabto desk.dial.2
named Menu; expect "the menu key opens the focused thing's menu" 'pop desk.dial.2 '
named Down; named Escape
key -M shift -k F10 -m shift; expect "so does Shift+F10" 'pop desk.dial.2 '
named Down 2; named Return; expect "Reset, which is off, does nothing and stays" 'pop desk.dial.2 pick reset '
named Escape
drag desk.dial.2@60 desk.dial.2@70 desk.dial.2@80 --away
local turned
turned=$(state | grep -o 'volume \[[^]]*\]')
mouse "to $("$bin" --presets "$dir" --away --where desk.dial.2)" right
named Down 2; named Return; expect "Reset puts the dial back" 'volume [72, 45, 60, 30]'
ctrl z; expect "and undo brings the turned value again" "$turned"
key -M ctrl -M shift z -m shift -m ctrl; expect "redo resets it" 'volume [72, 45, 60, 30]'

echo "== keys on the thing under the pointer, else the focused one"
mouse "to $dial"
key q; expect "Q mutes the dial under the pointer, not the focused one" 'mute [1, 0, 1, 1]'
key x; expect "X on the one that is alone: all back on" 'mute [0, 0, 0, 0]'
key x; expect "X: only this one" 'mute [1, 0, 1, 1]'
key x
key e; expect "E raises its look" 'card dial '
key e; expect "and E puts it away" 'card none '
mouse "to 700 180"
tabto desk.dial.3
key q; expect "with the pointer on none, the focused one" 'mute [0, 0, 0, 1]'
mouse "to $("$bin" --presets "$dir" --away --where desk.key.1)"
key f; expect "F presses the key under the pointer" 'playing 1 '
key f; expect "and again" 'playing 0 '
key /; key qrfxe; expect "typing in search goes to the field" 'query qrfxe '
expect "and triggers nothing" 'mute [0, 0, 0, 1] playing 0'
expect "no card either" 'card none '
named Escape 2

echo "== the bare surface"
mouse "to 700 180" right; expect "the surface's menu" 'pop surface '
key d; expect "D: night" 'night 1 '
mouse "to 700 180" right; key z; expect "Z: undo" 'night 0 '
mouse "to 700 180" right
local looks=(--away --num menu.form=0 --menu surface --from 700,180)
click m.0 "${looks[@]}"; expect "Look opens beside the list" 'as list in look '
click m.s.1 "${looks[@]}" --sub 0; expect "a look is picked" 'look Low '
expect "and all of it closes" 'pop none '
mouse "to 700 180" right
expect "another look leaves the menus lists" 'as list '
expect "as they were chosen to be" 'habit 0,1,60,0 '
click m.0 "${looks[@]}"; click m.0 "${looks[@]}" --sub 0; expect "its own entry, clicked again, stays in" 'as list in look '
named Left; expect "Left leaves the submenu in sight" 'pick looks as list in none within 1 ring 0 moving 0 shown list '
named Right; expect "Right opens it" 'as list in look '
named Down; expect "and Down moves in it" 'pick preset(3) '
named Left; expect "Left goes back" 'pick looks as list in none '
named Return; named Escape; expect "Esc goes back one level" 'pop surface pick looks as list in none '
named Escape; expect "and then closes" 'pop none '
mouse "to 1915 1075" right; named Right; expect "a list and its submenu by a corner stay inside the window" 'in look within 1 '
named Escape 2
mouse "to 700 180" right; key 4; expect "a look's key works from the top" 'look Recessed '
mouse "to 700 180" right; key /; expect "find" 'focus search '
named Escape
mouse "to 700 180" right; key p; expect "the full list" 'away 0 '

stop
}

# holds S for so many milliseconds, meanwhile; `wait $holding` for the release
hold_s() {
  timeout 20 wtype -s 30 -P s -s "$1" -p s &
  holding=$!
}
let_go() { wait "$holding"; sleep 0.3; }

part_mode() {
start
key p
expect "settings mode is not on at start" 'mode off '
local dial mute still_at='volume [72, 45, 60, 30]' holding
dial=$("$bin" --presets "$dir" --away --where desk.dial.1)
mute=$("$bin" --presets "$dir" --away --where desk.mute.1)

echo "== hold S"
hold_s 5000; sleep 0.8
expect "S held: the mode is on" 'mode held '
still "the mode held"
let_go; expect "a long hold, not used: off again" 'mode off '
hold_s 2500; sleep 0.4
mouse "to $dial" down up
expect "held, a click picks the dial: its card" 'card dial '
expect "and does not operate it" "$still_at"
let_go; expect "let go: off at once" 'mode off '
expect "the card stays" 'card dial '
named Escape
hold_s 450; sleep 0.05
mouse "to $mute" down up
let_go; expect "used while down, however short: it was a hold" 'mode off '
expect "with the card picked" 'card key '
expect "and nothing muted" 'mute [0, 0, 0, 1]'
named Escape

stop
}

# settings mode latched: by a tap, Done and the menu's entry
part_mode_tap() {
start
key p
local dial mute still_at='volume [72, 45, 60, 30]' holding
dial=$("$bin" --presets "$dir" --away --where desk.dial.1)
mute=$("$bin" --presets "$dir" --away --where desk.mute.1)

echo "== tap S"
key s; expect "a tap: stays on" 'mode on '
still "the mode on"
drag desk.dial.1@45 desk.dial.1@60 desk.dial.1@70 --away
expect "a drag over a dial does not turn it" "$still_at"
expect "it picks it" 'card dial '
click desk.mute.1 --away
expect "the next thing, in one click" 'card key '
expect "not muted" 'mute [0, 0, 0, 1]'
expect "still on" 'mode on '
click thing.switch --away; expect "a switch is picked" 'card switch '
expect "and not turned" 'switch 1 '
mouse "to $dial" "wheel 1"; expect "the wheel turns no thing" "$still_at"
named Escape; expect "Esc: first the card" 'card none '
expect "the mode stays" 'mode on '
named Escape; expect "Esc again: the mode" 'mode off '
key s; tabto desk.dial.2
named Right; expect "in the mode the arrows turn no dial" "$still_at"
tabto desk.dial.2; named Return; expect "Enter picks the focused thing" 'card dial '
named Escape
key s; expect "another tap: off" 'mode off '
key s; hold_s 1000; let_go; expect "a hold while on leaves it on" 'mode on '

stop
}

part_mode_done() {
start
key p
local dial
dial=$("$bin" --presets "$dir" --away --where desk.dial.1)
echo "== Done, and the menu"
click desk.dial.1 --away
click mode.done --away --mode on; expect "Done: off" 'mode off '
expect "and the card away" 'card none '
key s; tabto mode.done; named Return; expect "Done by the keys" 'mode off '
mouse "to 700 180" right
click m.5 --away --menu surface --from 700,180; expect "the menu's entry turns it on" 'mode on '
mouse "to 700 180" right
# the sun opens on the last choice, so the entry is at the right
click m.5 --away --mode on --menu surface --from 700,180 --chosen 5; expect "and off" 'mode off '
mouse "to 700 180" right; key s; expect "S in a menu is a tap too" 'mode on '
expect "and closes it" 'pop none '
named Escape

stop
}

# settings mode left in the middle of something: a press, a drag, a text field, another window
part_mode_ends() {
start
key p
local dial mute still_at='volume [72, 45, 60, 30]' holding a ax ay
dial=$("$bin" --presets "$dir" --away --where desk.dial.1)
mute=$("$bin" --presets "$dir" --away --where desk.mute.1)

echo "== letting go in the middle"
hold_s 1200; sleep 0.4
mouse "to $dial" down
let_go; expect "S let go during a press: off" 'mode off '
mouse up; expect "the press still picks" 'card dial '
expect "and operates nothing" "$still_at"
named Escape
click desk.mute.1 --away; expect "after it a click operates again" 'mute [0, 1, 0, 1]'
ctrl 0
hold_s 2500; sleep 0.4
mouse "to $mute" down up
a=$("$bin" --presets "$dir" --away --card desk.mute.1 --from "${mute/ /,}" --where h.key.edge)
read -r ax ay <<<"$a"
mouse "to $ax $ay" down "to $((ax - 20)) $ay"
let_go; expect "S let go during a drag: off" 'mode off '
mouse "to $((ax - 40)) $ay" up
expect "the drag goes on to its end" 'changes 1 [key.edge] '
expect "and is over" 'pressed none '
local was
was=$(state | grep -o 'tuned [^ ]*')
mouse "to $((ax + 40)) $ay"; expect "moving on changes nothing" "$was "
ctrl z; expect "one step to undo" 'changes 0 [] '
named Escape

echo "== typing"
key /; key sss; expect "s in the search field is a letter" 'query sss '
expect "and no mode" 'mode off '
hold_s 900; sleep 0.5; expect "nor held" 'mode off '
let_go; expect "nor tapped" 'mode off '
named Escape 2

echo "== the window loses the focus"
local sock
sock=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'sway-ipc*' | head -1)
focus() { SWAYSOCK=$sock timeout 5 swaymsg workspace "$1" >/dev/null; sleep 0.5; }
hold_s 4000; sleep 0.4
expect "held" 'mode held '
focus 2; expect "focus lost while held: off" 'mode off '
focus 1; expect "back with S still down: not on again" 'mode off '
let_go; expect "nor by its release" 'mode off '
hold_s 1000; sleep 0.3; focus 2; let_go; focus 1
expect "let go elsewhere: off" 'mode off '
key s; focus 2; focus 1; expect "a mode that was tapped on stays" 'mode on '
named Escape
mouse "to $dial" down "to ${dial% *} $((${dial#* } - 20))"
focus 2; expect "focus lost in a drag ends it" 'pressed none '
focus 1
local turned
turned=$(state | grep -o 'volume \[[^]]*\]')
mouse "to ${dial% *} $((${dial#* } + 30))"; expect "and nothing is dragged after" "$turned"
mouse up

stop
}

part_sun() {
start
local dial
dial=$("$bin" --presets "$dir" --away --where desk.dial.1)
echo "== the form is a setting: found, changed, undone"
ctrl 0
key /; key 'menus open'; downto go.menu.form; named Left
expect "search finds how menus open" 'habit 1,1,60,0 '
expect "it is no change to the look" 'changes 0 [] '
ctrl z; expect "undone" 'habit 2,1,60,0 '
key -M ctrl -M shift z -m shift -m ctrl; expect "done again" 'habit 1,1,60,0 '
named Escape 3
expect "the search is left" 'focus way.0 '
ctrl z
key p

echo "== the sun"
local sun
dial=$("$bin" --presets "$dir" --away --where desk.dial.1)
sun=(--away --num menu.form=1 --menu desk.dial.1 --from "${dial/ /,}")
mouse "to 700 180"
mouse "to $dial" right; expect "a right click opens a sun" 'pop desk.dial.1 '
mouse "wheel -1" "wheel -1"; expect "a fan has a first entry and stops there" 'pick mute '
named Down; expect "in the list's order: second" 'pick solo '
named Down; expect "third" 'pick reset '
named Down 2; expect "fourth, the last, and stops there" 'pick look '
named Up 3; expect "and back to the first" 'pick mute '
named Escape
expect "Esc closes it" 'pop none '
key d; key d
mouse "to $dial" right
mouse "wheel 1"; mouse "wheel 1"; expect "the wheel turns it, a notch an entry" 'pick reset '
expect "and leaves the dial under it alone" 'volume [72, 45, 60, 30]'
mouse "wheel -1"; expect "and back" 'pick solo '
still "the sun turned"
mouse down up; expect "a click at the centre takes the chosen one" 'mute [1, 0, 1, 1]'
expect "and closes" 'pop none '
mouse "to 700 180"; mouse "to $dial" right; expect "it opens with the last choice" 'pick solo '
click m.0 "${sun[@]}" --chosen 1; expect "a ray is clicked" 'mute [1, 1, 1, 1]'
mouse "to $dial" right
named Down; named Return; expect "arrows and Enter" 'mute [1, 0, 1, 1]'
mouse "to $dial" right
key q; expect "a letter" 'mute [1, 1, 1, 1]'
mouse "to $dial" right
key t; expect "T turns the left-hand words" 'habit 2,1,60,1 '
expect "and the sun stays" 'pop desk.dial.1 '
key w; expect "W: the list" 'menu.form=0 '
expect "open as it was" 'pop desk.dial.1 '
key w; expect "W again: a sun, which is what automatic shows" 'menu.form=2 '
named Escape
ctrl z; ctrl z; ctrl z; expect "all are undone" 'habit 2,1,60,0 '
stop

echo "== automatic: a sun while it stays readable, else a list"
start --away --menu-entries 6
mouse "to 700 180" right; expect "six entries are a sun" 'pick looks as sun '
stop
start --away --menu-entries 7
mouse "to 700 180" right; expect "seven with their dividers are a list" 'pick looks as list '
key w; expect "W: a sun all the same, as it fits the circle" 'as sun '
stop
}

# the submenu of looks: a ring round the disk, with the same centre
part_ring() {
start --away
local dial holding
dial=$("$bin" --presets "$dir" --away --where desk.dial.1)
local look=(--away --menu surface --from 700,180 --sub 0)
echo "== dividers"
mouse "to $dial" right
mouse "wheel 1" "wheel 1" "wheel 1"; expect "the wheel passes a divider" 'pick look as sun '
named Escape

echo "== the ring, the hand still"
mouse "to 700 180" right; expect "the surface is a sun" 'pick looks as sun in none '
mouse down up; expect "a click at the centre opens the ring, on the look in use" 'pick preset(0) as sun in look within 1 ring 1 '
if grep -qF 'moving 1 shown ring ' "$work/log"; then ok "it slides out into place"; else bad "the ring did not move"; fi
expect "and comes to rest" 'moving 0 '
still "the ring open"
mouse "wheel -1"; expect "it has no Back ray: its first entry is its first" 'pick preset(0) '
mouse "wheel 1"; expect "the wheel slides the ring" 'pick preset(2) '
mouse "wheel 1" "wheel 1" "wheel 1"; expect "to its last and no further" 'pick look '
mouse "wheel -1" "wheel -1"; expect "and back" 'pick preset(2) '
mouse down up; expect "a click at the centre takes the ring's level item" 'look Low '
expect "and closes both" 'pop none '
ctrl z

echo "== the ring by the keys"
mouse "to 700 180" right; expect "it opens on Look" 'pick looks as sun '
named Right; expect "Right opens the ring" 'as sun in look within 1 ring 1 '
named Down; expect "Down turns it" 'pick preset(2) '
named Left; expect "Left goes back" 'pick looks as sun in none within 1 ring 0 '
mouse "wheel 1"; expect "where the wheel turns the disk again" 'pick night '
mouse "wheel -1"
named Return; expect "so does Enter open it" 'ring 1 '
named Escape; expect "Esc goes back one level" 'pop surface pick looks as sun in none '
named Return; named Down; named Return; expect "Enter takes the ring's level item" 'look Low '
ctrl z
mouse "to 700 180" right; named Right; key 4; expect "a look's key works in it" 'look Recessed '
ctrl z
mouse "to 700 180" right; named Right
key w; expect "W: the list, its submenu beside" 'as list in look within 1 ring 0 '
key w; expect "W again: the ring again" 'as sun in look within 1 ring 1 '
named Escape 2

echo "== the ring by the mouse"
mouse "to 700 180" right; mouse down up
mouse "$(to m.b "${look[@]}")"; until_state "resting on another entry of the disk takes the ring away" 'in none within 1 ring 0 moving 0 shown none '
mouse "to 700 180"; mouse down up; expect "and the centre goes in again" 'ring 1 '
mouse "$(to m.o "${look[@]}")" down up; expect "a click on the disk goes back, the ring still in sight" 'pick looks as sun in none within 1 ring 0 moving 0 shown ring '
mouse "to 700 180"; mouse down up
click m.s.1 "${look[@]}"; expect "an item of the ring is clicked" 'look Low '
ctrl z
mouse "to 700 180" right; mouse down up
mouse "to 1500 900" down up; expect "a press beside both closes them" 'pop none '
still "after the ring"

echo "== the level item is in line with the centre"
local i centre item
for i in 0 3; do
  centre=$("$bin" --presets "$dir" "${look[@]}" --chosen "$i" --where m.c)
  item=$("$bin" --presets "$dir" "${look[@]}" --chosen "$i" --where "m.s.$i")
  if ((${item#* } - ${centre#* } <= 2 && ${centre#* } - ${item#* } <= 2 && ${item% *} > ${centre% *} + 200)); then
    ok "entry $i of the ring is level with the centre, outside the disk"
  else bad "entry $i of the ring at $item, the centre at $centre"; fi
done

echo "== the ring reaches over the rim, never over the open entry"
local flat deep
flat=$("$bin" --presets "$dir" "${look[@]}" --num menu.overlap=0 --where m.s.0)
deep=$("$bin" --presets "$dir" "${look[@]}" --num menu.overlap=32 --where m.s.0)
if ((${flat% *} - ${deep% *} >= 16)); then ok "a greater overlap brings the ring further in"; else bad "overlap 0 at $flat, 32 at $deep"; fi
stop
start --away --num menu.overlap=32 --num menu.lift=40
mouse "to 700 180" right; mouse down up
mouse "$(to m.o "${look[@]}" --num menu.overlap=32 --num menu.lift=40)" down up
expect "at its highest and widest, the end of the open entry is still the disk's" 'pick looks as sun in none within 1 ring 0 '
named Escape
stop
start --away

echo "== by the edges"
local corner
for corner in "4 4" "1915 4" "4 1075" "1915 1075" "1900 500"; do
  mouse "to $corner" right; expect "a sun at $corner is inside the window, its ring in sight" 'as sun in none within 1 ring 0 moving 0 shown ring '
  named Right; expect "and with its ring" 'as sun in look within 1 ring 1 '
  named Escape 2
done
stop

echo "== where a ring cannot fit, the submenu takes the menu's place"
local narrow=(--away --win 420x1080 --menu surface --from 210,540 --sub 0)
if "$bin" --presets "$dir" "${narrow[@]}" --where m.b >/dev/null 2>&1; then bad "a ring in a narrow window"; else ok "no ring in a narrow window"; fi
if "$bin" --presets "$dir" "${narrow[@]}" --where m.0 >/dev/null 2>&1; then ok "but the submenu is there"; else bad "no submenu in a narrow window"; fi
if "$bin" --presets "$dir" "${look[@]}" --where m.b >/dev/null 2>&1; then ok "in a wide one the ring"; else bad "no ring in a wide window"; fi
start --away --in-place
mouse "to 700 180" right; mouse down up; expect "in place: on the look in use" 'pick preset(0) as sun in look within 1 ring 0 '
mouse "wheel -1"; expect "the way back is its first ray" 'pick back '
mouse down up; expect "and leads back, the hand still" 'pick looks as sun in none '
mouse down up; click m.0 --away --in-place --menu surface --from 700,180 --sub 0; expect "so does a click on it" 'in none '
stop

echo "== reduced motion"
start --away --reduced
mouse "to 700 180" right; expect "with reduced motion a menu opens" 'pick looks as sun '
mouse down up; expect "and its ring" 'ring 1 '
mouse "wheel 1"; expect "which turns" 'pick preset(2) as sun in look within 1 ring 1 '
named Escape; expect "and goes" 'ring 0 '
if grep -qF 'moving 1 ' "$work/log"; then bad "something moved: $(grep -m1 -F 'moving 1 ' "$work/log")"; else ok "all of it at once: nothing moved"; fi
stop
}

# an entry with a submenu brings its ring into sight by itself: by turning
part_open_turn() {
local at=(--away --menu surface --from 700,180)
start --away
echo "== by turning"
mouse "to 700 180" right; expect "a menu whose level entry has a submenu shows it at once" 'pick looks as sun in none within 1 ring 0 moving 0 shown ring '
still "a ring in sight"
mouse "wheel 1"; expect "the wheel still turns the disk, and the ring is gone as soon as another is level" 'pick night as sun in none within 1 ring 0 moving 0 shown none '
mouse "wheel -1"; until_state "back on it, the ring comes again after a moment" 'pick looks as sun in none within 1 ring 0 moving 0 shown ring '
named Down; expect "the arrows close it too" 'shown none '
named Up; until_state "and open it too" 'shown ring '
echo "== going in"
named Right; expect "Right goes in" 'as sun in look within 1 ring 1 '
named Escape; expect "Esc goes out, the ring still in sight" 'in none within 1 ring 0 moving 0 shown ring '
named Return; expect "Enter goes in" 'in look within 1 ring 1 '
named Left; expect "Left goes out" 'pick looks as sun in none within 1 ring 0 moving 0 shown ring '
named Escape; expect "and the next Esc closes the menu" 'pop none '
echo "== repeating the last choice costs what it did"
mouse "to 700 180" right; mouse down up; mouse down up
expect "a look, by right click, click, click" 'pop none '
mouse "to 700 180" right; expect "the menu remembers it, its ring in sight" 'pick looks as sun in none within 1 ring 0 moving 0 shown ring '
mouse down up; expect "a click goes in, on the look in use" 'pick preset(0) as sun in look '
mouse down up; expect "a click takes it" 'pop none '
mouse "to 700 180" right; mouse "wheel 1"; mouse down up; expect "night" 'night 1 '
mouse "to 700 180" right; expect "which is remembered" 'pick night as sun in none within 1 ring 0 moving 0 shown none '
mouse down up; expect "right click, click repeats it" 'night 0 '
stop

echo "== the wait: nothing is drawn in it, and turning past does not flicker"
start --away --patience 30
mouse "to 700 180" right; named Down; expect "another is level" 'shown none '
mark
timeout 10 wtype -s 5 -k Up -k Down; sleep 0.5
expect "turned onto it and on" 'pick night as sun in none within 1 ring 0 moving 0 shown none '
never "no ring on the way" 'shown ring '
named Up; expect "it rests there: not at once" 'pick looks as sun in none within 1 ring 0 moving 0 shown none '
still "waiting"
expect "still waiting" 'shown none '
until_state "then the ring" 'shown ring '
stop

echo "== reduced motion: the same waiting, no movement"
start --away --reduced --patience 10
mouse "to 700 180" right; expect "in sight at once" 'shown ring '
named Down; named Up; expect "not at once after a turn" 'shown none '
until_state "then it is" 'shown ring '
if grep -qF 'moving 1 ' "$work/log"; then bad "something moved: $(grep -m1 -F 'moving 1 ' "$work/log")"; else ok "nothing moved"; fi
stop

echo "== nothing jumps"
# not the level item: it gains its key when gone into, and its box is the wider for it
same "the ring lies the same in sight and gone into" "m.c m.s.1 m.s.2 m.s.3" "${at[@]}" -- "${at[@]}" --sub 0
same "a ring comes to a menu at the right edge without moving it" "m.c m.2 m.3" --away --menu surface --from 1915,500 --chosen 1 -- --away --menu surface --from 1915,500 --chosen 1 --peek 0
}

# by pointing
part_open_point() {
local at=(--away --menu surface --from 700,180) night=(--away --menu surface --from 700,180 --chosen 1)
local shown=("${night[@]}" --peek 0) entry other item centre x y
entry=$(to m.0 "${night[@]}")
start --away --patience 10
echo "== resting on an entry that is not level"
mouse "to 700 180" right; named Down; expect "night is level" 'pick night as sun in none within 1 ring 0 moving 0 shown none '
mouse "$entry"; expect "pointing at Look does nothing at once" 'shown none '
until_state "resting on it shows its ring, the disk unturned" 'pick night as sun in none within 1 ring 0 moving 0 shown ring '
still "a ring in sight by pointing"
centre=$("$bin" --presets "$dir" "${shown[@]}" --where m.c) item=$("$bin" --presets "$dir" "${shown[@]}" --where m.s.0)
if ((${item#* } < ${centre#* } - 40)); then ok "beside its entry, at its ray"; else bad "the ring's first at $item, the centre at $centre"; fi
echo "== from the entry to the ring, across a neighbour"
other=$(to m.1 "${shown[@]}")
mark
mouse "$other" "$(to m.s.3 "${shown[@]}")"
expect "onto the ring goes into it" 'pick preset(0) as sun in look within 1 ring 1 '
never "it never closed" 'shown none '
echo "== the wheel turns the disk the pointer is on"
mouse "wheel 1"; expect "on the ring, the ring" 'pick preset(2) as sun in look '
mouse "to 700 180"; mouse "wheel 1"; expect "at the centre, the one gone into last" 'pick preset(3) as sun in look '
mouse "$other"; mouse "wheel -1"; expect "back on the disk, the disk" 'pick looks as sun in none within 1 ring 0 '
stop

start --away
echo "== resting on another entry"
mouse "to 700 180" right; named Down; mouse "$entry"; until_state "the ring by resting" 'shown ring '
mouse "$other"; until_state "resting on another takes it away" 'pick night as sun in none within 1 ring 0 moving 0 shown none '
mouse "$entry"; until_state "and back" 'shown ring '
mouse "$(to m.s.1 "${shown[@]}")"; expect "onto the ring" 'in look within 1 ring 1 '
mouse "$other"; until_state "back on another entry and resting there: gone" 'in none within 1 ring 0 moving 0 shown none '
echo "== clicks"
mouse "$entry" down up; expect "a click on the entry goes in" 'in look within 1 ring 1 '
read -r x y <<<"${entry#to }"
mouse "to $((x + 2)) $((y + 1))" "wheel 1"; expect "the hand not quite still on it, the wheel is the ring's" 'pick preset(2) as sun in look '
mouse "$(to m.0 "${shown[@]}")" down up; expect "a click on the disk goes out, nothing taken" 'pick night as sun in none within 1 ring 0 '
expect "nothing taken" 'night 0 '
mouse "to 700 180"; mouse "$entry"; until_state "the ring once more" 'shown ring '
click m.s.1 "${shown[@]}"; expect "an item of the ring is taken at once" 'look Low '
expect "and the menu closes" 'pop none '
ctrl z
mouse "to 700 180" right; named Down; mouse "$entry"; until_state "the ring again" 'shown ring '
mouse "to 700 180" down up; expect "the centre takes the level one, not the ring's" 'night 1 '
ctrl z
echo "== by a corner the ring is turned into the window"
local corner from
for corner in "4 4" "1915 4" "4 1075"; do
  from=${corner/ /,}
  mouse "to $corner" right; named Up 6; named Down
  mouse "$(to m.0 --away --menu surface --from "$from" --chosen 1)"
  until_state "a ring by pointing at $corner is inside the window" 'as sun in none within 1 ring 0 moving 0 shown ring '
  named Escape
done
stop
}

# the same for a list
part_open_list() {
local at=(--away --num menu.form=0 --menu surface --from 700,180)
local row child other
row=$(to m.0 "${at[@]}") other=$(to m.1 "${at[@]}") child=$(to m.s.1 "${at[@]}" --sub 0)
start --away --num menu.form=0 --patience 10
echo "== a list: by pointing"
mouse "to 700 180" right; expect "a list opens none by itself" 'pick looks as list in none within 1 ring 0 moving 0 shown none '
mouse "$row"; expect "not at once" 'shown none '
until_state "resting on the entry opens it beside" 'as list in none within 1 ring 0 moving 0 shown list '
still "a list and its submenu in sight"
mark
mouse "$other" "$child"; expect "across a neighbour onto it: gone into" 'pick preset(2) as list in look '
never "it never closed" 'shown none '
mouse "wheel 1"; expect "the wheel turns the one under the pointer" 'pick preset(3) as list in look '
mouse "$other"; mouse "wheel 1"; expect "back on the first, the first" 'pick undo as list in none '
echo "== by the arrows"
named Up 2; expect "not at once" 'pick looks as list in none within 1 ring 0 moving 0 shown none '
until_state "coming to it opens it" 'shown list '
named Down; expect "and going on closes it" 'shown none '
named Up; until_state "open again" 'shown list '
named Right; expect "Right goes in" 'as list in look '
named Left; expect "Left goes out" 'pick looks as list in none within 1 ring 0 moving 0 shown list '
named Return; expect "Enter goes in" 'as list in look '
named Escape; expect "Esc goes out" 'in none within 1 ring 0 moving 0 shown list '
stop

start --away --num menu.form=0
mouse "to 700 180" right; mouse "$row"; until_state "resting opens it" 'shown list '
mouse "$other"; until_state "resting on another takes it away" 'shown none '
mouse "$row" down up; expect "a click on the entry goes in" 'as list in look '
click m.s.1 "${at[@]}" --sub 0; expect "a click on its item takes it" 'look Low '
stop
}

# how menus are shown is the person's habit: found, changed and undone like a setting, and no look touches it
part_habit() {
mkdir -p "$dir"
printf 'name = Before\nbase = low\n\n[overall]\ndepth = 80\n\n[menu]\nform = 0\ndisk = 0\ntint = 10\nupright = 1\nlift = 2\n' >"$dir/before.toml"
start
echo "== an old preset that holds how menus are shown"
if grep -qE 'skipped|left out' "$work/log"; then bad "something of it was reported: $(grep -E 'skipped|left out' "$work/log")"; else ok "it loads without a complaint"; fi
click look.Before; expect "and is picked" 'look Before '
expect "with its numbers" 'depth=80 '
expect "but not its menus" 'habit 2,1,60,0 rise 18,16 '
expect "and no changes" 'changes 0 [] '
ctrl z

echo "== each is found, changed, undone and done again"
local each id word was
for each in "menu.form|menus open|habit 1,1,60,0" "menu.disk|disk under|habit 1,0,60,0" "menu.tint|group colours|habit 1,0,65,0" "menu.upright|words upside|habit 1,0,65,1" "menu.lift|ring height|rise 20,16" "menu.overlap|ring overlap|rise 20,18"; do
  IFS='|' read -r id word was <<<"$each"
  [[ "$(state) " == *" focus search "* ]] || key /
  key "$word"
  downto "go.$id"
  named Right
  [[ "$(state) " == *"$was "* ]] || named Left
  expect "'$word' finds $id and it is changed" "$was "
  local now
  now=$(state | grep -o 'habit [^ ]* rise [^ ]*')
  ctrl z
  if [[ "$(state) " == *"$now "* ]]; then bad "$id: undo left it changed"; else ok "$id is undone"; fi
  key -M ctrl -M shift z -m shift -m ctrl; expect "$id is done again" "$now "
  named Escape 2
done
expect "none of it is a change to the look" 'changes 0 [] '

echo "== another look, a new preset, a restart"
click look.Low; expect "another look is picked" 'look Low '
expect "the menus stay as chosen" 'habit 1,0,65,1 rise 20,18 '
ctrl 0; expect "Ctrl+0 leaves them too" 'habit 1,0,65,1 rise 20,18 '
click preset.saveas; key Mine; named Return
expect "saved as a preset" 'look Mine '
if grep -q '^\[menu\]' "$dir/mine.toml"; then bad "the preset holds the menus: $(cat "$dir/mine.toml")"; else ok "the preset holds nothing of the menus"; fi
stop
}

part_desk() {
start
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

echo "== board and desk"
key 1; key b; expect "B: the board" 'view board '
key 2; expect "2: keycaps" 'look Keycaps '
key 3; expect "3: low" 'look Low '
key 4; expect "4: recessed" 'look Recessed '
key 1; expect "1: moulded" 'look Moulded '
click live.check --view board; expect "a checkbox toggles" 'check 0 '
click name.key --view board
drag tune.key.rest@0.44 tune.key.rest@0.5 tune.key.rest@0.625 --view board; expect "the tuner's change is a change" 'changes 1 [key.rest] '
key r; expect "R puts it back" 'changes 0 [] '
key b; expect "B: the desk" 'view desk '
key b; expect "B: settings again" 'view settings '
ctrl q; sleep 0.5
if kill -0 "$app" 2>/dev/null; then bad "Ctrl+Q did not close the window"; stop; else ok "Ctrl+Q closes the window"; wait "$app" 2>/dev/null || true; app=; fi
}

part_new_light() {
echo "== new settings: glow, shading, lines"
new_settings 'glow.day|neumorphism pale' 'glow.night|neumorphism dark' 'glow.width|halo spread' 'glow.day_tint|halo warm day' \
  'glow.night_tint|halo warm night' 'overall.softness|blur' 'overall.contact|crease' 'ink.edge_line|border ring' 'ink.recess_line|border wells'
}

part_new_parts() {
echo "== new settings: accent, sizes, details"
new_settings 'accent.switch|toggle orange' 'accent.slider|mark orange' 'accent.check|tick orange' 'size.knob_w|handle wide' \
  'size.knob_h|handle tall' 'knob.line|stripe' 'size.track|thick bar' 'size.switch_w|toggle wide' 'size.switch_h|toggle tall' 'panel.desk|console'
}

"part_${2//-/_}"
echo "done in ${SECONDS}s"
