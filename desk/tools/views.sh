#!/usr/bin/env bash
# The desk on three screens, in a hidden sway: started with one window and the setting `screens` turned to all in
# the search, then a view on each screen with its own camera, an app seen
# in all of them that is typed into from the one with the keyboard, a window moved and maximised in one and seen
# so in the others, undo from each, a window dragged over the screens' edges, nothing drawn while nothing changes, the setting turned to one and back, a window closed by the compositor, a screen that goes and comes back to the camera it had, and
# a restart, the setting kept, with all three cameras as they were. Pictures of the screens go to a fresh folder
# outside desk (fresh.sh).
# About a minute. Each desk starts a host for its apps; with OMAPLANE_HERE=1 it serves them itself, and with
# OMAPLANE_APART=1 those of a host started by hand.
#   tools/views.sh [LOG]
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  [ -x build/desk ] || tools/build.sh
  VIEWS_OUT=$(fresh_out views)
  export VIEWS_OUT
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$VIEWS_OUT/pointer"
  exec timeout 120 tools/headless.sh tools/views.sh "$@"
fi
log=${1:-$VIEWS_OUT/log}
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK
swaymsg -q create_output
swaymsg -q create_output
way=()
hostd=
[ -z "${OMAPLANE_HERE:-}" ] || way=(--host-here)
if [ -n "${OMAPLANE_APART:-}" ]; then
  build/desk --host >"$OMAPLANE_HEADLESS/host.log" 2>&1 &
  hostd=$!
  way=()
  for _ in $(seq 100); do ! grep -q 'apps at ' "$OMAPLANE_HEADLESS/host.log" || break; sleep 0.1; done
fi
# from one window on: a desk is on every screen as shipped
mkdir -p "$XDG_CONFIG_HOME/omaplane"
echo 'app.screens = One' >"$XDG_CONFIG_HOME/omaplane/settings.conf"
build/desk --stats --check-views "${way[@]}" --do "app.start foot -e tee $VIEWS_OUT/typed" >"$log" 2>&1 &
desk=$!
mkfifo "$OMAPLANE_HEADLESS/pointer.fifo"
"$VIEWS_OUT/pointer" <"$OMAPLANE_HEADLESS/pointer.fifo" &
pointer=$!
exec 3>"$OMAPLANE_HEADLESS/pointer.fifo"
trap 'kill "$desk" "$pointer" $hostd 2>/dev/null || true' EXIT
failed=0
fail() { echo "views: $1"; failed=1; }
pictures() { grep -c '^frame ' "$log" || true; }
of() { grep -c "of window $1\$" "$log" || true; }
turn() { grep "^$1\.state:" "$log" | tail -1 | grep -o 'turn [0-9-]*' || true; }
camera() { grep "^${1:+$1\\.}state:" "$log" | tail -1 | grep -o 'tilt [^ ]* zoom [^ ]* pan [^ ]* turn [^ ]*' | sed 's/\.[0-9]*//g' || true; }
desk_windows() { swaymsg -t get_tree | grep -c '"app_id": "omaplane"' || true; }
turns_now() { for n in "${w[@]}"; do turn "$n"; done | tr '\n' ' '; }
sizes() { echo "$(size_in "${w[0]}") $(size_in "${w[1]}") $(size_in "${w[2]}")"; }
undo() { # on screen $1; with `again` after it, redo
  swaymsg -q focus output "HEADLESS-$1"
  sleep 0.2
  if [ -n "${2:-}" ]; then wtype -M ctrl -M shift -k z -m shift -m ctrl; else wtype -M ctrl -k z -m ctrl; fi
  sleep 0.6
}
still() { # nothing is drawn while nothing happens; asked twice, for what is still settling
  local before
  for _ in 1 2; do
    # each view draws one picture as the clock's minute turns: not while that is near
    [ "$(date +%-S)" -lt 58 ] || sleep 3
    before=$(pictures)
    sleep 1
    [ "$(pictures)" != "$before" ] || return 0
  done
  fail "$1: $(($(pictures) - before)) pictures of a still desk"
}
apps_of() { grep "^$1\.apps:" "$log" | tail -1; }
# the window of the app as view $1 has it: its size, its place on the plane, where its left top corner is seen
size_in() { apps_of "$1" | sed -n 's/.* | [^ ]* \([0-9]*x[0-9]*\) at .*/\1/p'; }
at_in() { apps_of "$1" | sed -n 's/.* at \([^ ]*\) menus .*/\1/p'; }
seen_in() { apps_of "$1" | sed -n 's/.* seen \(-*[0-9]*\)[.0-9]*,\(-*[0-9]*\).*/\1 \2/p'; }
# the pointer is over all three screens side by side: the point $2 $3 of screen $1
point() { echo "$*" >&3; sleep 0.07; }
to() { point "to $(((1920 * ($1 - 1) + $2) / 3)) $3"; }
# the bar of the app's window as view $2 on screen $1 sees it
bar() { local x y; read -r x y <<<"$(seen_in "$2")"; to "$1" $((x + 90)) $((y - 16)); }
double() { point down; point up; point down; point up; sleep 0.8; }
shots() { for n in 1 2 3; do timeout 10 grim -o "HEADLESS-$n" "$VIEWS_OUT/$1-$n.png" 2>/dev/null || true; done; }
type_into() { # screen, view, word
  local x y
  swaymsg -q focus output "HEADLESS-$1"
  read -r x y <<<"$(seen_in "$2")"
  to "$1" $((x + 60)) $((y + 60))
  point down
  point up
  sleep 0.3
  wtype -d 15 "$3" -k Return
  sleep 0.5
  grep -qx "$3" "$VIEWS_OUT/typed" || fail "typed on screen $1, the app did not get $3"
}
# `screens` turned to its other value in the search of screen $1
toggle() {
  swaymsg -q focus output "HEADLESS-$1"
  sleep 0.2
  wtype /
  sleep 0.3
  wtype -d 10 screens
  sleep 0.3
  wtype -k Return
  sleep 0.5
  wtype -k Escape
  sleep 0.8
}
sleep 3
[ "$(desk_windows)" = 1 ] || fail "not one window at the start: $(desk_windows)"
toggle 1
windows=$(grep -o 'of window [0-9]*$' "$log" | sort -u | grep -o '[0-9]*$' | tr '\n' ' ')
read -r -a w <<<"$windows"
[ "${#w[@]}" = 3 ] || fail "not three views: $windows"
still "at the start"
shots start
type_into 2 "${w[1]}" two
type_into 3 "${w[2]}" three
# moved in one, seen moved in another
was=$(at_in "${w[1]}")
bar 1 "${w[0]}"
point down
for _ in 1 2 3; do read -r x y <<<"$(seen_in "${w[0]}")"; to 1 $((x + 190)) $((y + 40)); sleep 0.2; done
point up
sleep 0.8
[ "$(at_in "${w[1]}")" != "$was" ] && [ "$(at_in "${w[1]}")" = "$(at_in "${w[0]}")" ] || fail "moved on screen 1: at $(at_in "${w[0]}") there, $(at_in "${w[1]}") on screen 2, was $was"
still "after the move"
shots moved
normal=$(size_in "${w[0]}")
bar 1 "${w[0]}"
double
large=$(size_in "${w[0]}")
mini=$(size_in "${w[1]}")
[ "${large%x*}" = 1920 ] && [ "${mini%x*}" = "${normal%x*}" ] && [ "$mini" != "$normal" ] && [ "$(size_in "${w[2]}")" = "$mini" ] ||
  fail "maximised on screen 1: $large there, $mini and $(size_in "${w[2]}") elsewhere, was $normal"
still "with a maximised window"
shots maximised
type_into 2 "${w[1]}" mini
bar 2 "${w[1]}"
double
[ "$(size_in "${w[1]}")" = "$large" ] && [ "$(size_in "${w[0]}")" = "$mini" ] && [ "$(size_in "${w[2]}")" = "$mini" ] ||
  fail "taken over by screen 2: $(size_in "${w[0]}") $(size_in "${w[1]}") $(size_in "${w[2]}")"
still "after the take over"
shots taken
type_into 2 "${w[1]}" full
bar 2 "${w[1]}"
double
[ "$(size_in "${w[0]}") $(size_in "${w[1]}") $(size_in "${w[2]}")" = "$normal $normal $normal" ] ||
  fail "restored: $(size_in "${w[0]}") $(size_in "${w[1]}") $(size_in "${w[2]}"), was $normal"
still "restored"
shots restored
# the keys go to the view with the keyboard: each gives them back from the app, and is turned its own way
for n in 1 2 3; do
  swaymsg -q focus output "HEADLESS-$n"
  sleep 0.3
  wtype -M ctrl -k Escape -m ctrl
  sleep 0.4
done
for n in 2 3; do
  swaymsg -q focus output "HEADLESS-$n"
  sleep 0.3
  for _ in $(seq $((n - 1))); do wtype e; sleep 0.4; done
done
sleep 1
turns=$(for n in "${w[@]}"; do turn "$n"; done | tr '\n' ' ')
[ "$(for n in "${w[@]}"; do turn "$n"; done | sort -u | wc -l)" = 3 ] || fail "not three cameras: $turns"
still "with three cameras"
shots turned
# from screens 2 and 3 their own camera moves, the other screens' passed over
for n in 2 3; do
  i=$((n - 1))
  o=$((4 - n))
  was=$(turn "${w[$i]}")
  other=$(turn "${w[$o]}")
  undo "$n"
  [ "$(turn "${w[$i]}")" != "$was" ] && [ "$(turn "${w[$o]}")" = "$other" ] && [ "$(sizes)" = "$normal $normal $normal" ] ||
    fail "undo on screen $n: $(turns_now), was $turns, $(sizes)"
  undo "$n" again
  [ "$(turns_now)" = "$turns" ] || fail "redo on screen $n: $(turns_now), was $turns"
done
# from screen 1 the others' camera moves are passed over to the last thing done to the plane, the restore done on
# screen 2: it fills that one again, and no camera moves
undo 1
[ "$(sizes)" = "$mini $large $mini" ] && [ "$(turns_now)" = "$turns" ] || fail "undo on screen 1: $(sizes), $(turns_now)"
shots undone
undo 1 again
[ "$(sizes)" = "$normal $normal $normal" ] && [ "$(turns_now)" = "$turns" ] || fail "redo on screen 1: $(sizes), $(turns_now)"
still "after undo"
# a drag by the bar goes on over the screens' edges, seen by three cameras: Esc puts it back; let go on screen 3 it
# lies there under the pointer, and one undo from screen 1 takes it back
was=$(at_in "${w[0]}")
for end in Escape drop; do
  bar 1 "${w[0]}"
  point down
  read -r x y <<<"$(seen_in "${w[0]}")"
  to 1 $((x + 120)) $((y - 16))
  to 2 960 400
  to 3 960 400
  sleep 0.2
  [ "$(at_in "${w[0]}")" != "$was" ] || fail "not dragged to screen 3"
  [ "$end" = drop ] || { wtype -k Escape; sleep 0.3; }
  point up
  sleep 0.4
  [ "$end" = drop ] || { [ "$(at_in "${w[0]}")" = "$was" ] || fail "Esc on screen 3: at $(at_in "${w[0]}"), was $was"; }
done
last=$(grep '^pointer:' "$log" | tail -1 || true)
[[ $last == *grab* ]] || fail "let go on screen 3, the bar is not under the pointer: $last"
shots dragged
swaymsg -q focus output HEADLESS-1
wtype -M ctrl -k Escape -m ctrl
sleep 0.3
undo 1
[ "$(at_in "${w[0]}")" = "$was" ] && [ "$(turns_now)" = "$turns" ] || fail "undone after the drag: at $(at_in "${w[0]}"), was $was, $(turns_now)"
# turned to one from screen 2: that view stays as it looks, the others close, the app is as it was
mine=$(camera "${w[1]}")
one=$(camera "${w[0]}")
three=$(camera "${w[2]}")
app="$(size_in "${w[1]}") at $(at_in "${w[1]}")"
toggle 2
[ "$(camera '')" = "$mine" ] && [ "$(sed -n 's/^apps:.* | [^ ]* \([0-9]*x[0-9]*\) at \([^ ]*\) menus .*/\1 at \2/p' "$log" | tail -1)" = "$app" ] ||
  fail "turned to one: $(camera ''), was $mine, $app"
[ "$(desk_windows)" = 1 ] || fail "turned to one: $(desk_windows) windows"
grep -qx 'app.screens = One' "$XDG_CONFIG_HOME/omaplane/settings.conf" || fail "the setting is not kept"
still "turned to one"
# and to all again: a view on each other screen, each with the camera it had
toggle 2
new=$(grep -o 'of window [0-9]*$' "$log" | grep -o '[0-9]*$' | sort -un | tail -2 | tr '\n' ' ')
for n in $new; do
  [ "$n" -gt "${w[2]}" ] || fail "turned to all: no new window, $new"
  if [ "$(camera "$n")" = "$one" ]; then w[0]=$n; elif [ "$(camera "$n")" = "$three" ]; then w[2]=$n; else fail "turned to all: window $n looks $(camera "$n"), not $one or $three"; fi
done
[ "$(camera "${w[1]}")" = "$mine" ] && [ "$(size_in "${w[0]}") at $(at_in "${w[0]}")" = "$app" ] ||
  fail "turned to all: $(camera "${w[1]}"), was $mine; app $(size_in "${w[0]}") at $(at_in "${w[0]}"), was $app"
! grep -q '^app.screens' "$XDG_CONFIG_HOME/omaplane/settings.conf" || fail "All is as shipped, and is kept as a change"
[ "$(desk_windows)" = 3 ] || fail "turned to all: $(desk_windows) windows"
kept=$(turn "${w[1]}")
swaymsg -q output HEADLESS-2 disable
sleep 1
kill -0 "$desk" 2>/dev/null || fail "gone with a screen"
# sway leaves the gone screen's workspace in front of the other's, where the desk's window then gets no frames:
# the others are still nevertheless
still "with a window hidden"
swaymsg -q '[workspace=1]' focus
a=$(pictures)
# the others go on
swaymsg -q focus output HEADLESS-1
sleep 0.3
wtype e
sleep 1
[ "$(pictures)" -gt "$a" ] || fail "nothing drawn after a screen went"
swaymsg -q output HEADLESS-2 enable
sleep 1.5
kill -0 "$desk" 2>/dev/null || fail "gone as the screen came back"
back=$(grep -o 'of window [0-9]*$' "$log" | tail -40 | sort -u | grep -o '[0-9]*$' | sort -n | tail -1)
[ "$back" -gt "${w[2]}" ] && [ "$(turn "$back")" = "$kept" ] || fail "the screen came back to window $back, $(turn "$back"), was $kept"
still "with the screen back"
shots back
# one window closed by the compositor's own close: the others go on
swaymsg -q focus output HEADLESS-3
sleep 0.3
swaymsg -q kill
sleep 1
kill -0 "$desk" 2>/dev/null || fail "gone with a closed window"
a=$(of "${w[2]}")
swaymsg -q focus output HEADLESS-1
sleep 0.3
wtype e
sleep 1
[ "$(of "${w[2]}")" = "$a" ] || fail "the closed window is still drawn"
still "at the end"
shots closed
# started again, each screen looks as it did, the closed one too
had=("$(camera "${w[0]}")" "$(camera "$back")" "$(camera "${w[2]}")")
kill "$desk" 2>/dev/null || true
wait "$desk" 2>/dev/null || true
filed=$(grep -c '^@screen ' "$XDG_STATE_HOME/omaplane/plane" || true)
[ "$filed" = 3 ] || fail "$filed screens in the plane's file"
first=$log
log=$first.again
build/desk --stats --check-views "${way[@]}" >"$log" 2>&1 &
desk=$!
sleep 2
read -r -a again <<<"$(grep -o 'of window [0-9]*$' "$log" | sort -u | grep -o '[0-9]*$' | tr '\n' ' ')"
[ "${#again[@]}" = 3 ] || fail "not three views after a restart: ${again[*]}"
# which window is on which screen: the one a turn on that screen moves
for n in 1 2 3; do
  before=()
  for k in "${again[@]}"; do before+=("$(camera "$k")"); done
  swaymsg -q focus output "HEADLESS-$n"
  sleep 0.3
  wtype e
  sleep 0.8
  at=
  for i in "${!again[@]}"; do [ "$(camera "${again[$i]}")" = "${before[$i]}" ] || at="$at$i"; done
  [ "${#at}" = 1 ] && [ "${before[$at]}" = "${had[$((n - 1))]}" ] ||
    fail "screen $n after a restart: ${before[${at:-0}]:-none}, was ${had[$((n - 1))]}"
done
shots again
# a thing that turns is drawn by the views that show it, and by no other
kill "$desk" 2>/dev/null || true
wait "$desk" 2>/dev/null || true
cat >"$XDG_STATE_HOME/omaplane/plane" <<'PLANE'
thing.2 app omaplane.cube id 2 open true floats false lifted false x 1600 y 400 half 200
@screen HEADLESS-1 x 1600 y 400 tilt 0.0 zoom 0.7 turn 0.0
@screen HEADLESS-2 x 1300 y 400 tilt 0.0 zoom 0.7 turn 0.0
@screen HEADLESS-3 x 9000 y 400 tilt 0.0 zoom 0.7 turn 0.0
PLANE
log=$first.cube
build/desk --stats --check-views "${way[@]}" >"$log" 2>&1 &
desk=$!
# past the seconds it moves quicker for after a start, which takes longer on a busy computer
sleep 9
read -r -a c <<<"$(grep -o 'of window [0-9]*$' "$log" | sort -u | grep -o '[0-9]*$' | sort -n | tr '\n' ' ')"
[ "$(date +%-S)" -lt 57 ] || sleep 4
a=("$(of "${c[0]}")" "$(of "${c[1]}")" "$(of "${c[2]}")")
sleep 1
b=("$(of "${c[0]}")" "$(of "${c[1]}")" "$(of "${c[2]}")")
moved=$(for n in 0 1 2; do echo $((b[n] - a[n])); done | sort -n | tr '\n' ' ')
read -r -a moved <<<"$moved"
# some twenty a second when nobody is at it, each step drawn once
if [ "${moved[0]}" != 0 ] || [ "${moved[1]}" -lt 5 ] || [ "${moved[2]}" -gt 30 ]; then
  fail "a turning cube two of three views show: ${moved[*]} pictures"
fi
kill "$desk" 2>/dev/null || true
wait "$desk" 2>/dev/null || true
kill "$pointer" $hostd 2>/dev/null || true
trap - EXIT
! grep -h -m 3 'views differ' "$first" "$first.again" "$log" || fail "a view shows a stale picture"
grep -h -i -E 'panic|^desk:' "$first" "$log" | grep -v ': done ' | head -5 || true
[ "$failed" = 0 ] && echo "views: ok, turns $turns, pictures $(log=$first; for n in "${w[@]}"; do of "$n"; done | tr '\n' ' ')"
exit "$failed"
