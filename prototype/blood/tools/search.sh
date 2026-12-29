#!/usr/bin/env bash
# The search in the window, in a hidden sway, with made-up apps (terminals of ours) in a data folder of its
# own: typing and starting, going to an open app and back by two keys, a setting turned and undone, Super+Space
# while a terminal has the keys (the terminal is sent nothing of it), Esc, a click, a press beside it, and what
# is remembered. Pictures and logs go to OUT.
#   tools/search.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD

if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-build/search}")
  rm -rf "${out:?}"
  mkdir -p "$out/data/applications" "$out/share" "$out/home" "$out/bin"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  term='foot -o csd.preferred=none -o pad=0x0 -W 50x14'
  entry() { # id, name, exec, colour, more lines
    magick -size 32x32 "xc:$4" "$out/data/$1.png"
    printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\nIcon=%s\n%s' "$2" "$3" "$out/data/$1.png" "${5:-}" >"$out/data/applications/$1.desktop"
  }
  entry test-alpha 'Alpha Shell' "$term python3 -I $here/tools/termlog.py $out/alpha.log" '#3a7'
  entry test-bravo 'Bravo Notes' "$term bash --norc" '#c63'
  entry test-gamma 'Gamma Tool' 'bash --norc' '#36c' $'Terminal=true\n'
  # a program that hands its window to a copy that runs already (a sleep under that name stands for it)
  cp /usr/bin/sleep "$out/bin/firefox"
  entry test-web 'Web Stand-in' "$out/bin/firefox 60" '#999'
  start=$SECONDS
  status=0
  timeout 150 tools/headless.sh "$here/tools/search.sh" --in "$out" || status=$?
  echo "search: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

out=$2
# only the made-up apps: no real one can be listed, so none can be started. The Vulkan loader looks for its
# drivers in these folders too, so it is told where they are.
VK_DRIVER_FILES=$(printf '%s:' /usr/share/vulkan/icd.d/*.json)
export VK_DRIVER_FILES
export HOME=$out/home XDG_CONFIG_HOME=$out/home/.config XDG_CACHE_HOME=$out/cache XDG_DATA_HOME=$out/data XDG_DATA_DIRS=$out/share
export XDG_STATE_HOME=$out/state
# with no data folder but the made-up one there is no default terminal to ask for
export LAUNCH_TERMINAL='foot -e'
failed=0
say() { echo "search: $*"; }
fail() { say "FAILED: $*"; failed=1; }
desk=
pointer=
outside=
# ends the program and every app it started, each the leader of a group of its own
# shellcheck disable=SC2329  # by the trap too
stop() {
  [ -n "$desk" ] || return 0
  local kids k
  kids=$(pgrep -P "$desk" || true)
  kill "$desk" 2>/dev/null || true
  wait "$desk" 2>/dev/null || true
  for k in $kids; do kill -- "-$k" 2>/dev/null || true; done
  tools/end-shells.sh || true
  desk=
  grep 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out/desk.log" && fail "validation messages"
  return 0
}
# shellcheck disable=SC2086  # the ids are words
trap 'stop; kill $pointer $outside 2>/dev/null || true' EXIT
mkfifo "$out/pointer.fifo"
"$out/pointer" <"$out/pointer.fifo" &
pointer=$!
exec 3>"$out/pointer.fifo"
rm "$out/pointer.fifo"
"$out/bin/firefox" 120 &
outside=$!

point() { echo "$*" >&3; sleep 0.07; }
last() { grep "^$1:" "$out/desk.log" | tail -1; }
frames() { grep -c '^frame' "$out/desk.log" || true; }
settle() {
  local a b
  sleep 0.1
  a=$(frames)
  for _ in $(seq 33); do
    sleep 0.25
    b=$(frames)
    [ "$a" != "$b" ] || return 0
    a=$b
  done
  fail "never settled"
}
# until the last line of a kind (front, search, plane, state) has the text
until_() { # what, kind, text
  for _ in $(seq 250); do
    [[ "$(last "$2") " == *"$3"* ]] && return 0
    sleep 0.1
  done
  fail "$1: $(last "$2")"
}
has() { [[ "$(last "$1") " == *"$2"* ]] || fail "$3: $(last "$1")"; }
press() { wtype -s 100 -d 20 "$@"; settle; }
super_space() { press -M logo -k space -m logo; }
run() {
  stop
  : >"$out/desk.log"
  build/desk --demo-sound --stats --app-wait 5 "$@" >"$out/desk.log" 2>&1 &
  desk=$!
  until_ "no picture" state "focus "
  [ "$failed" = 0 ] || { tail -5 "$out/desk.log"; exit 1; }
  settle
}
shown() { until_ "$1: the search is not up" front "shown true t 1.0 "; }
gone() { until_ "$1: the search did not go" front "shown false t 0.0 "; }
keys() { until_ "$2: the keys" plane "keys=$1 "; }
# the middle of the nth row seen
row() {
  local px py pw
  IFS=, read -r px py pw _ <<<"$(last front | sed 's/.* panel \([0-9,]*\) .*/\1/')"
  echo "$((px + pw / 2)) $((py + 68 + 48 * $1 + 23))"
}

run
press /
shown "/"
# nothing open and nothing used: the installed apps by name
has search "4 rows, chosen 0 [Alpha Shell] Start" "the empty field"
press "alp"
has search "chosen 0 [Alpha Shell] Start" "typing"
grim "$out/typed.png"
press -k Return
gone "Enter"
keys slab.1 "started"
until_ "the started app runs" plane "slab.1 running"
settle
: >"$out/alpha.log"

# Super+Space comes before the app, which is sent nothing of it
super_space
shown "Super+Space over an app"
keys "" "the search has them"
has search "chosen 0 [Alpha Shell] Go to" "one app open"
super_space
gone "Super+Space again"
keys slab.1 "back to the app"
[ ! -s "$out/alpha.log" ] || fail "the terminal was sent $(od -An -c "$out/alpha.log" | head -3)"
press "z"
[ "$(cat "$out/alpha.log")" = z ] || fail "the terminal does not have the keys again: $(cat "$out/alpha.log")"
: >"$out/alpha.log"

super_space
press "brav"
press -k Return
keys slab.2 "a second app started"
until_ "it runs" plane "slab.2 running"
settle

# back and forth by two keys: the one in use is not on top
super_space
has search "chosen 0 [Alpha Shell] Go to | Alpha Shell (Go to) | Bravo Notes (Go to)" "the other app first"
grim "$out/empty.png"
press -k Return
keys slab.1 "Enter goes to the other"
super_space
press -k Return
keys slab.2 "and back"
super_space
press -k space
keys slab.1 "Space in the empty field takes too"
[ ! -s "$out/alpha.log" ] || fail "the terminal was sent $(od -An -c "$out/alpha.log" | head -3)"

# an open app stands before starting it again; Enter goes there, Shift+Enter starts another
super_space
press "brav"
has search "chosen 0 [Bravo Notes] Go to | Bravo Notes (Go to) | Bravo Notes (Start)" "open before installed"
press -k Return
keys slab.2 "gone to it"
# the bar over the window is part of what is looked at: half its 22 px
middle() { last plane | sed 's/.* middle=\([^ ]*\) .*/\1/'; }
of() { last plane | sed "s/.*| $1 [a-z]* at=\(-*[0-9]*\),\(-*[0-9]*\) size=\([0-9]*\)x\([0-9]*\) .*/\\$2/"; }
settle
[ "$(middle)" = "$(($(of slab.2 1) + $(of slab.2 3) / 2)),$(($(of slab.2 2) + $(of slab.2 4) / 2 - 11))" ] || fail "going there looks at $(middle)"
press "echo there >$out/there.txt" -k Return
grep -qx there "$out/there.txt" 2>/dev/null || fail "the app gone to did not get the keys"
super_space
press "brav"
press -M shift -k Return -m shift
keys slab.3 "another copy"
until_ "it runs" plane "slab.3 running"
settle

# a setting on or off: Enter turns it, the search stays; Ctrl+Z puts it back
super_space
press "night"
has search "chosen 0 [Day or night] Day" "the setting and its value"
press -k Return
has search "chosen 0 [Day or night] Night" "turned"
has state " night true " "turned"
has front "shown true " "the search stays"
grim "$out/night.png"
press -M ctrl z -m ctrl
has search "chosen 0 [Day or night] Day" "undone"
has state " night false " "undone"
# a number: Left and Right change it, seen at once, and one Ctrl+Z takes a run of them back
press -M ctrl -k BackSpace -m ctrl "depth"
has search "chosen 0 [Depth] 100 %" "a number"
press -k Right -k Right -k Right
has search "[Depth] 115 %" "Right"
press -k Left
has search "[Depth] 110 %" "Left"
has state " changed true " "changed"
grim "$out/depth.png"
press -M ctrl z -m ctrl
has search "[Depth] 100 %" "one step of undo for the run"
press -k Escape
gone "Esc"
keys slab.3 "Esc gives the keys back"

# an action, by its words
super_space
press "overview"
has search "chosen 0 [Go home] Run" "an action by a search word"
press -k Return
gone "the action"
keys "" "go home gives the keys to the desk"

# a click takes a row; the wheel scrolls
press /
shown "/ on the desk"
press "brav"
read -r x y <<<"$(row 0)"
point "to $x $y"
point down
point up
gone "a click"
keys slab.3 "a click on the row goes to the app used last"
# a press beside it closes it and does there what it would have done: on bare ground the desk has the keys
super_space
point "to 40 1040"
point down
point up
gone "a press beside it"
keys "" "a press on the ground"
settle

# what would open outside says so; a terminal app starts in a terminal of ours
press /
press "web"
has search "[Web Stand-in] Start" "the stand-in"
has search " outside" "it says that it runs already"
press -M ctrl -k BackSpace -m ctrl "gamm"
press -k Return
keys slab.4 "the terminal app"
until_ "it has its window" plane "slab.4 running"
[[ "$(last plane)" == *"app_id=foot "* ]] || fail "not in our terminal: $(last plane)"
settle

# out of sight: the view flies to it; in sight, it stays where it is
press -M ctrl -k Escape -m ctrl
press -M ctrl 0 -m ctrl
lefts=()
for _ in $(seq 40); do lefts+=(-k Left); done
press -M ctrl -M shift "${lefts[@]}" -m shift -m ctrl
[ "$(middle | cut -d, -f1)" -gt 4000 ] || fail "not panned away: $(middle)"
far=$(middle)
super_space
press "gamm" -M shift -k Return -m shift
keys slab.5 "started out there"
settle
# it started near what was looked at, so it is in sight and the view did not move
[ "$(middle)" = "$far" ] || fail "a start in sight moved the view: $far -> $(middle)"
# zoomed in so far that the new slab cannot be wholly seen: the view flies to it
press -M ctrl -k Escape -m ctrl
press oooooooooooooooo
[[ "$(last plane)" == *"zoom=4.0 "* ]] || fail "not zoomed in: $(last plane)"
press /
press "gamm" -M shift -k Return -m shift
keys slab.6 "started while zoomed in"
until_ "it runs" plane "slab.6 running"
settle
[[ "$(last plane)" == *" zoom=1.0 "* ]] || fail "a start out of sight did not fly there: $(last plane)"
[ "$(middle)" = "$(($(of slab.6 1) + $(of slab.6 3) / 2)),$(($(of slab.6 2) + $(of slab.6 4) / 2 - 11))" ] || fail "flew to $(middle)"

# what is remembered, and nothing half written beside it
history=$XDG_STATE_HOME/omaplane/launch-history
for want in $'\ttest-alpha.desktop' $'\tsetting:app.night' $'pick\tbrav\ttest-bravo.desktop' $'\taction:view.home'; do
  grep -qF "$want" "$history" || fail "not remembered: $want"
done
[ "$(find "$XDG_STATE_HOME/omaplane" -name 'launch-history*' | wc -l)" = 1 ] || fail "more than the one history file"

# a new run: nothing open, the apps used most first
run --do search
shown "--do search"
has search "4 rows, chosen 0 [Gamma Tool] Start | Gamma Tool (Start) | Bravo Notes (Start) | Alpha Shell (Start) " "the most used first"

grep -i 'panic\|cannot\|not kept' "$out/desk.log" | head -3 || true
kill -0 "$desk" 2>/dev/null || fail "the program ended: $(tail -5 "$out/desk.log")"
stop
[ "$failed" = 0 ] && say "ok"
exit "$failed"
