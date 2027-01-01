#!/usr/bin/env bash
# The desk started again after a fault (src/comeback.blood), in a hidden sway: killed by SEGV it is back with its
# app's window; a second time it leaves the apps at their host; a third time it stays down. A trap leaves its words
# in the log. Quit, SIGTERM and the compositor's end are the end, and a program that is gone is said. About 45 s.
#   tools/comeback.sh [OUT]
# shellcheck disable=SC2016,SC2015
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  [ -x build/desk ] || tools/build.sh
  COMEBACK_OUT=${1:-$(fresh_out comeback)}
  export COMEBACK_OUT
  mkdir -p "$COMEBACK_OUT/home/.config"
  exec timeout 100 tools/headless.sh tools/comeback.sh
fi
export HOME=$COMEBACK_OUT/home XDG_CACHE_HOME=$COMEBACK_OUT/home/cache
export OMAPLANE_WATCH=1 OMAPLANE_REOPEN=1 OMAPLANE_CHECK_TRAP=$COMEBACK_OUT/trap
# a crash made here leaves no core dump and no notice of one (1 byte: not even handed to the handler)
prlimit --pid $$ --core=1:1
mkdir -p "$XDG_CONFIG_HOME/omaplane"
printf 'chooser.asked = On\napp.shells = Off\n' >"$XDG_CONFIG_HOME/omaplane/settings.conf"
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK
log=$XDG_STATE_HOME/omaplane/desk.log
list=$XDG_STATE_HOME/omaplane/open-apps
watcher=

fail() {
  echo "comeback: $1"
  tail -15 "$log" 2>/dev/null || true
  exit 1
}
# within 10 s
holds() {
  local what=$1
  shift
  for _ in $(seq 100); do
    "$@" && return 0
    sleep 0.1
  done
  fail "$what"
}
gone() { ! kill -0 "$1" 2>/dev/null; }
# the program is `desk`, its copy below `omaplane`
desk_of() { pgrep -P "$watcher" -x 'desk|omaplane' | head -1; }
new_desk() {
  local now
  now=$(desk_of) && [ "$now" != "$1" ]
}
start() {
  build/desk --demo-sound "$@" >>"$COMEBACK_OUT/out" 2>&1 &
  watcher=$!
  holds "no desk of its own" new_desk none
}
# the list of open apps says which desk wrote it, which host it has, and its windows
listed() { [ "$(sed -n '1s/.* desk \([0-9]*\) host .*/\1/p' "$list" 2>/dev/null)" = "$1" ] && grep -q '^end [1-9]' "$list"; }
host_of() { sed -n '1s/.* host \([0-9]*\)$/\1/p' "$list"; }

# a start that is refused is not tried again
! build/desk --preset none-such >>"$COMEBACK_OUT/out" 2>&1 || fail "a preset there is none of"
[ "$(grep -c 'no preset called' "$COMEBACK_OUT/out")" = 1 ] || fail "a refused start was tried again"

start --app foot
first=$(desk_of)
holds "no window listed" listed "$first"
host=$(host_of)

t0=$(date +%s%N)
kill -SEGV "$first"
holds "not started again" new_desk "$first"
second=$(desk_of)
holds "not back with its window" listed "$second"
ms=$((($(date +%s%N) - t0) / 1000000))
[ "$(host_of)" = "$host" ] || fail "another host: $(host_of), was $host"
grep -q 'ended by a fault (signal 11)' "$log" || fail "no word of the fault"
sleep 1
grim "$COMEBACK_OUT/back.png"

kill -SEGV "$second"
holds "not started a second time" new_desk "$second"
third=$(desk_of)
grep -qa -- '--came-back.2' "/proc/$third/cmdline" || fail "not told of the second fault"
sleep 2
grim "$COMEBACK_OUT/plain.png"
[ "$(host_of)" = "$host" ] && listed "$second" || fail "the apps were not left alone"
kill -0 "$host" || fail "the apps' host is gone"

kill -SEGV "$third"
holds "started a fourth time" gone "$watcher"
sleep 1
! pgrep -P "$watcher" >/dev/null || fail "something of it goes on"
kill -0 "$host" || fail "the apps' host ended with it"
grep -q 'is not started again' "$log" || fail "no word of giving up"
echo "comeback: back in $ms ms with its window; the second time without the apps; the third time down"

# a trap at the start, once: its words are kept, and the next desk takes the apps up
: >"$COMEBACK_OUT/trap"
start
holds "no new desk after the trap" grep -q 'ended by a fault (exit 101)' "$log"
grep -q ' blood trap: ' "$log" && grep -q ' backtrace:' "$log" && grep -q ' #0 0x' "$log" || fail "the trap is not in the log"
holds "no desk after the trap" new_desk none
after=$(desk_of)
holds "the apps not taken up" listed "$after"
kill -TERM "$after"
holds "back after SIGTERM" gone "$watcher"
echo "comeback: a trap's words are in the log; SIGTERM is the end"

# no app is left for Quit to ask about
kill "$host" 2>/dev/null || true
holds "the host stays" gone "$host"
# nor is its app to be opened again
rm -f "$list"
start --agents all
desk=$(desk_of)
holds "no connection" test -S "$XDG_RUNTIME_DIR/omaplane-agents/$desk.sock"
build/desk settled 8000 >/dev/null
build/desk 'do' restart >/dev/null
holds "no restart" grep -qa -- --restarted "/proc/$desk/cmdline"
sleep 1
[ "$(desk_of)" = "$desk" ] || fail "Restart made another process"
# a trap on the way out is no reason to come back
: >"$COMEBACK_OUT/trap"
traps=$(grep -c ' blood trap: ' "$log" || true)
swaymsg -q '[pid='"$desk"'] kill'
holds "back after Quit" gone "$watcher"
sleep 1
! kill -0 "$desk" 2>/dev/null || fail "a desk after Quit"
[ "$(grep -c ' blood trap: ' "$log" || true)" -gt "$traps" ] || fail "no trap on the way out"
! grep -q 'ended by a fault' "$log" || fail "a Quit taken for a fault"
echo "comeback: Restart omaplane stays the same process; Quit is the end, whatever its way out meets"

# the program is gone when it is wanted again
mkdir -p "$COMEBACK_OUT/copy"
cp build/desk "$COMEBACK_OUT/copy/omaplane"
"$COMEBACK_OUT/copy/omaplane" --demo-sound >>"$COMEBACK_OUT/out" 2>&1 &
watcher=$!
holds "no desk of the copy" new_desk none
sleep 1
rm "$COMEBACK_OUT/copy/omaplane"
kill -SEGV "$(desk_of)"
holds "a program that is gone" gone "$watcher"
grep -q 'cannot be started again' "$log" || fail "no word of the program that is gone"
echo "comeback: a program that is gone is said, and nothing more is tried"

start
desk=$(desk_of)
sleep 1
kill -TERM "$watcher"
holds "the desk goes on without the one that stands by" gone "$desk"
start
desk=$(desk_of)
sleep 1
swaymsg -q exit 2>/dev/null || true
holds "back without a compositor" gone "$watcher"
holds "a desk without a compositor" gone "$desk"
echo "comeback: ok"
