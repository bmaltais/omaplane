#!/usr/bin/env bash
# The transport keys' client against a bus of its own: a dbus-daemon with its own config (no service folders, so
# nothing is ever started by it) and made-up players. The person's session bus and players are never touched:
# the address is checked before everything that speaks to a bus.
#   tools/player.sh
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD

if [ -z "${PLAYER_INSIDE:-}" ]; then
  mkdir -p build
  nice "${BLOOD:-$HOME/.local/share/omaplane-blood/blood/blood}" build programs.console.main -o build/probe >/dev/null
  dir=$(mktemp -d /tmp/desk-player.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  start=$SECONDS
  status=0
  # in its own process ids, so that nothing it started outlives it
  timeout 40 bwrap --dev-bind / / --unshare-pid --proc /proc --die-with-parent \
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY XDG_RUNTIME_DIR="$dir" HOME="$dir" \
    DBUS_SESSION_BUS_ADDRESS="unix:path=$dir/bus" PLAYER_INSIDE="$dir" "$here/tools/player.sh" 2>"$dir/err" || status=$?
  [ "$status" = 0 ] || tail -20 "$dir/err"
  echo "player: in $((SECONDS - start)) s"
  exit "$status"
fi

dir=${PLAYER_INSIDE:?}
private=unix:path=$dir/bus
abstract=unix:abstract=$dir-abstract
failed=0
say() { echo "player: $*"; }
fail() { say "FAILED: $*"; failed=1; }
# nothing runs against any bus but this check's own
own() { [[ "${DBUS_SESSION_BUS_ADDRESS:-}" == "$private" ]] || { say "not the check's own bus"; exit 1; }; }
own

cat >"$dir/bus.conf" <<CONF
<busconfig>
  <type>session</type>
  <listen>$private</listen>
  <listen>$abstract</listen>
  <auth>EXTERNAL</auth>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
CONF
dbus-daemon --config-file="$dir/bus.conf" --nofork 2>"$dir/bus.log" &
daemon=$!
for _ in $(seq 50); do [ -S "$dir/bus" ] && break; sleep 0.1; done

mkfifo "$dir/fake"
python3 -I "$here/tools/fake_player.py" "$private" <"$dir/fake" >"$dir/calls" &
exec 3>"$dir/fake"
fake() { echo "$*" >&3; }

keys() { echo "previous $1 play $2 next $3 playing $4"; }
# waits for the last state the probe printed
shows() { # what, previous play next playing
  local want
  want=$(keys "$2" "$3" "$4" "$5")
  for _ in $(seq 40); do
    [ "$(grep '^previous\|^no bus' "$dir/seen" | tail -1)" = "$want" ] && return 0
    sleep 0.05
  done
  fail "$1: $(tail -n 3 "$dir/seen" | tr '\n' ';')"
}
called() { # the last call made of a player
  for _ in $(seq 40); do
    [ "$(tail -n 1 "$dir/calls")" = "$1" ] && return 0
    sleep 0.05
  done
  fail "$1: $(tr '\n' ';' <"$dir/calls")"
}
press() { echo "$1" >>"$dir/orders"; }

# one that is there before the console, paused
fake new music PlaybackStatus=Paused CanGoNext=true
sleep 0.3
: >"$dir/orders"
: >"$dir/seen"
"$here/build/probe" player "$dir/orders" 20000 >"$dir/seen" &
probe=$!
shows "a paused player" false true true false

press previous
press play
called "music PlayPause"
shows "it plays" false true true true

# one that begins later is the one the keys work
fake new video PlaybackStatus=Playing CanGoPrevious=true
shows "the one begun last" true true false true
press next
press play
called "video PlayPause"
shows "back to the one that plays" false true true true

fake set music PlaybackStatus=Paused
shows "the one that stopped last" false true true false
press next
called "music Next"
[ "$(grep -c . "$dir/calls")" = 3 ] || fail "keys it cannot do were asked: $(tr '\n' ';' <"$dir/calls")"

# an abstract socket, as some sessions have (a new client has seen neither of the two stop: either will do)
DBUS_SESSION_BUS_ADDRESS=$abstract "$here/build/probe" player /dev/null 300 >"$dir/abstract"
[[ "$(tail -1 "$dir/abstract")" == *"play true "*"playing false" ]] || fail "over an abstract socket: $(tr '\n' ';' <"$dir/abstract")"
[ "$(env -u DBUS_SESSION_BUS_ADDRESS "$here/build/probe" player /dev/null 100)" = "no bus" ] || fail "without a bus"

fake quit music
shows "the other, when one goes" true true false false
fake quit video
shows "no player" false false false false

kill "$daemon"
for _ in $(seq 40); do [ "$(tail -1 "$dir/seen")" = "no bus" ] && break; sleep 0.05; done
[ "$(tail -1 "$dir/seen")" = "no bus" ] || fail "the bus gone: $(tail -1 "$dir/seen")"
! grep -q SECRET "$dir/seen" "$dir/abstract" || fail "a track's words were said"
kill "$probe"
[ "$failed" = 0 ] && say ok
exit "$failed"
