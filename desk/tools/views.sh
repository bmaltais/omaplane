#!/usr/bin/env bash
# The desk on three screens (`--screens all`), in a hidden sway: a view on each with its own camera, keys to the
# view with the keyboard, an app seen in all of them, nothing drawn while nothing changes, and a screen that goes
# takes its view with it. A picture of each screen goes to build/views/. About 20 s.
#   tools/views.sh [LOG]
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  [ -x build/desk ] || tools/build.sh
  mkdir -p build/views
  exec timeout 90 tools/headless.sh tools/views.sh "$@"
fi
log=${1:-build/views/log}
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK
swaymsg -q create_output
swaymsg -q create_output
build/desk --screens all --stats --do 'app.start foot -e sleep 60' >"$log" 2>&1 &
desk=$!
trap 'kill "$desk" 2>/dev/null || true' EXIT
failed=0
fail() { echo "views: $1"; failed=1; }
pictures() { grep -c '^frame ' "$log" || true; }
of() { grep -c "of window $1\$" "$log" || true; }
turn() { grep "^$1\.state:" "$log" | tail -1 | grep -o 'turn [0-9-]*' || true; }
still() { # nothing is drawn while nothing happens
  local before
  before=$(pictures)
  sleep 1.5
  [ "$(pictures)" = "$before" ] || fail "$1: $(($(pictures) - before)) pictures of a still desk"
}
sleep 5
windows=$(grep -o 'of window [0-9]*$' "$log" | sort -u | grep -o '[0-9]*$' | tr '\n' ' ')
read -r -a w <<<"$windows"
[ "${#w[@]}" = 3 ] || fail "not three views: $windows"
still "at the start"
for n in 1 2 3; do timeout 10 grim -o "HEADLESS-$n" "build/views/HEADLESS-$n.png"; done
# the keys go to the view with the keyboard: each is turned its own way
for n in 2 3; do
  swaymsg -q focus output "HEADLESS-$n"
  sleep 0.3
  for _ in $(seq $((n - 1))); do wtype e; sleep 0.4; done
done
sleep 1.5
turns=$(for n in "${w[@]}"; do turn "$n"; done | tr '\n' ' ')
[ "$(for n in "${w[@]}"; do turn "$n"; done | sort -u | wc -l)" = 3 ] || fail "not three cameras: $turns"
still "with three cameras"
for n in 1 2 3; do timeout 10 grim -o "HEADLESS-$n" "build/views/HEADLESS-$n-turned.png"; done
swaymsg -q output HEADLESS-2 disable
sleep 1.5
kill -0 "$desk" 2>/dev/null || fail "gone with a screen"
a=$(pictures)
# the others go on
swaymsg -q focus output HEADLESS-1
sleep 0.3
wtype e
sleep 1
[ "$(pictures)" -gt "$a" ] || fail "nothing drawn after a screen went"
swaymsg -q output HEADLESS-2 enable
sleep 1
kill -0 "$desk" 2>/dev/null || fail "gone as the screen came back"
still "at the end"
kill "$desk" 2>/dev/null || true
wait "$desk" 2>/dev/null || true
trap - EXIT
grep -i -E 'panic|^desk:' "$log" | grep -v ': done ' | head -5 || true
[ "$failed" = 0 ] && echo "views: ok, turns $turns, pictures $(for n in "${w[@]}"; do of "$n"; done | tr '\n' ' ')"
exit "$failed"
