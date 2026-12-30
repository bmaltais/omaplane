#!/usr/bin/env bash
# The desk on three screens (`--screens all`), in a hidden sway: a view on each with its own camera, an app seen
# in all of them that is typed into from the one with the keyboard, a window moved and maximised in one and seen
# so in the others, nothing drawn while nothing changes, a window closed by the compositor, and a screen that
# goes and comes back to the camera it had. Pictures of the screens go to build/views/. About 40 s.
#   tools/views.sh [LOG]
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  [ -x build/desk ] || tools/build.sh
  mkdir -p build/views
  rm -f build/views/*.png build/views/typed
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o build/views/pointer
  exec timeout 90 tools/headless.sh tools/views.sh "$@"
fi
log=${1:-build/views/log}
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK
swaymsg -q create_output
swaymsg -q create_output
build/desk --screens all --stats --do "app.start foot -e tee $PWD/build/views/typed" >"$log" 2>&1 &
desk=$!
mkfifo "$OMAPLANE_HEADLESS/pointer.fifo"
build/views/pointer <"$OMAPLANE_HEADLESS/pointer.fifo" &
pointer=$!
exec 3>"$OMAPLANE_HEADLESS/pointer.fifo"
trap 'kill "$desk" "$pointer" 2>/dev/null || true' EXIT
failed=0
fail() { echo "views: $1"; failed=1; }
pictures() { grep -c '^frame ' "$log" || true; }
of() { grep -c "of window $1\$" "$log" || true; }
turn() { grep "^$1\.state:" "$log" | tail -1 | grep -o 'turn [0-9-]*' || true; }
still() { # nothing is drawn while nothing happens; asked twice, for the clock's minute
  local before
  for _ in 1 2; do
    before=$(pictures)
    sleep 1.5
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
double() { point down; point up; point down; point up; sleep 1.2; }
shots() { for n in 1 2 3; do timeout 10 grim -o "HEADLESS-$n" "build/views/$1-$n.png" 2>/dev/null || true; done; }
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
  grep -qx "$3" build/views/typed || fail "typed on screen $1, the app did not get $3"
}
sleep 5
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
sleep 1.5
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
sleep 1.5
turns=$(for n in "${w[@]}"; do turn "$n"; done | tr '\n' ' ')
[ "$(for n in "${w[@]}"; do turn "$n"; done | sort -u | wc -l)" = 3 ] || fail "not three cameras: $turns"
still "with three cameras"
shots turned
kept=$(turn "${w[1]}")
swaymsg -q output HEADLESS-2 disable
sleep 1.5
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
sleep 2
kill -0 "$desk" 2>/dev/null || fail "gone as the screen came back"
back=$(grep -o 'of window [0-9]*$' "$log" | tail -40 | sort -u | grep -o '[0-9]*$' | sort -n | tail -1)
[ "$back" -gt "${w[2]}" ] && [ "$(turn "$back")" = "$kept" ] || fail "the screen came back to window $back, $(turn "$back"), was $kept"
still "with the screen back"
shots back
# one window closed by the compositor's own close: the others go on
swaymsg -q focus output HEADLESS-3
sleep 0.3
swaymsg -q kill
sleep 1.5
kill -0 "$desk" 2>/dev/null || fail "gone with a closed window"
a=$(of "${w[2]}")
swaymsg -q focus output HEADLESS-1
sleep 0.3
wtype e
sleep 1
[ "$(of "${w[2]}")" = "$a" ] || fail "the closed window is still drawn"
still "at the end"
shots closed
kill "$desk" 2>/dev/null || true
wait "$desk" 2>/dev/null || true
kill "$pointer" 2>/dev/null || true
trap - EXIT
grep -i -E 'panic|^desk:' "$log" | grep -v ': done ' | head -5 || true
[ "$failed" = 0 ] && echo "views: ok, turns $turns, pictures $(for n in "${w[@]}"; do of "$n"; done | tr '\n' ' ')"
exit "$failed"
