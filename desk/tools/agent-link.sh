#!/usr/bin/env bash
# The agent connection (src/agent_link*.blood) in a hidden sway, with a home of its own: off there is no socket; the
# search's row turns it on (safe) and the sign turns it off; with `all` a program opens Settings, lists it, changes
# the look, waits until settled, takes a picture and undoes; with `safe` a close, a command line, a picture and a
# settings change are refused. The socket's rights, and what tools/agent-probe.py sends that a shell cannot.
# Pictures and logs go to OUT.
#   tools/agent-link.sh [OUT]
# the parts and what they use are run by name
# shellcheck disable=SC2329,SC2016
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

# ---- outside
if [ -z "${LINK_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out agent-link)}")
  mkdir -p "$out/home"
  # what an earlier run left would pass for this one's
  rm -f "${out:?}/started" "${out:?}/ran" "${out:?}/safe.png"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  status=0
  LINK_INSIDE=1 timeout 170 tools/headless.sh "$here/tools/agent-link.sh" "$out" || status=$?
  echo "agent-link: pictures and logs in $out"
  exit "$status"
fi

# ---- inside the hidden session
out=$1
[ "${XDG_RUNTIME_DIR:-}" = "${OMAPLANE_HEADLESS:-none}" ] || { echo "agent-link: not a hidden session" >&2 && exit 1; }
export HOME=$out/home XDG_CACHE_HOME=$out/home/cache
sockets=$XDG_RUNTIME_DIR/omaplane-agents
failed=0
say() { echo "agent-link: $*"; }
fail() { say "FAILED: $*"; failed=1; }

# an app of our own for the one start a safe connection may make
mkdir -p "$XDG_DATA_HOME/applications"
printf '[Desktop Entry]\nType=Application\nName=Link Test\nExec=sh -c "touch %s/started; sleep 60"\n' "$out" \
  >"$XDG_DATA_HOME/applications/link-test.desktop"

mkfifo "$XDG_RUNTIME_DIR/pointer.fifo"
"$out/pointer" <"$XDG_RUNTIME_DIR/pointer.fifo" &
pointer=$!
exec 3>"$XDG_RUNTIME_DIR/pointer.fifo"
desk=
trap 'kill $desk "$pointer" 2>/dev/null || true' EXIT

# waits up to 10 s for the command to hold
until_() {
  for _ in $(seq 100); do
    "$@" >/dev/null 2>&1 && return 0
    sleep 0.1
  done
  return 1
}
listening() { [ -S "$sockets/$desk.sock" ]; }
gone() { [ ! -e "$sockets/$desk.sock" ]; }
drawn() { grep -q '^frame' "$log"; }
start() { # name, the desk's options
  log=$out/$1.log
  shift
  build/desk --stats "$@" >"$log" 2>&1 &
  desk=$!
  until_ drawn || fail "no picture: $(tail -3 "$log")"
}
stop() {
  kill "$desk" 2>/dev/null || true
  wait "$desk" 2>/dev/null || true
  desk=
}
ask() { timeout 45 build/desk "$@"; }
# the answer of a request that has to be done
done_() {
  local said
  said=$(ask "$@") || fail "$* said $said"
  printf '%s\n' "$said"
}
refused() {
  local said status=0
  said=$(ask "$@") || status=$?
  [ "$status" = 1 ] && [[ $said == *'"done":false,"why":"'?* ]] || fail "$* was not refused: $status $said"
}
# a value of the answer on the standard input, by a Python expression of it as `d`
field() { python3 -I -c "import json,sys; d=json.loads(sys.stdin.read()); print($1)"; }
is() { # what, expected, got
  [ "$2" = "$3" ] || fail "$1: '$3', not '$2'"
}

# ---- off
start off
ls "$sockets"/*.sock >/dev/null 2>&1 && fail "a socket with no --agents"
status=0
ask list >"$out/off.json" 2>&1 || status=$?
is "a client with no desk to speak to" 2 "$status"
stop

# ---- the search's row turns it on, safe; the sign turns it off
start switch --do search
sleep 0.5
wtype -s 100 'let agents'
sleep 0.5
wtype -s 100 -k Return
if until_ listening; then
  is "mode from the search" safe "$(done_ hello | field 'd["agents"]')"
  refused 'do' 'agents.let off'
  done_ settled >/dev/null
  grim "$out/sign.png"
  # left of the clock's tab
  read -r x y <<<"$(grep '^clock' "$log" | tail -1 | sed -n 's/.*panel \([0-9]*\),\([0-9]*\),.*/\1 \2/p')"
  if [ -n "${x:-}" ]; then
    echo "to $((x - 34)) $((y + 13))" >&3
    sleep 0.1
    echo down >&3
    echo up >&3
    until_ gone || fail "a press on the sign left the socket"
  else
    fail "no clock tab in the log"
  fi
else
  fail "the search's row opened no socket: $(grep '^search' "$log" | tail -1)"
fi
stop

# ---- all
start all --agents all
until_ listening || fail "no socket with --agents all: $(tail -3 "$log")"
is "the folder's rights" 700 "$(stat -c %a "$sockets")"
is "the socket's rights" 600 "$(stat -c %a "$sockets/$desk.sock")"
is "mode" all "$(done_ hello | field 'd["agents"]')"
refused 'do' 'agents.let off'
done_ 'do' settings >/dev/null
done_ settled >/dev/null
before=$(done_ list)
printf '%s\n' "$before" >"$out/list.json"
[ "$(field 'sum(p["name"].startswith("set:") for p in d["parts"])' <<<"$before")" -gt 5 ] || fail "Settings is not listed"
done_ picture "$out/before.png" >/dev/null
done_ 'do' 'look 2' >/dev/null
done_ settled >/dev/null
is "the look changed" Keycaps "$(done_ list | field 'd["look"]')"
done_ picture "$out/changed.png" >/dev/null
done_ 'do' undo >/dev/null
done_ settled >/dev/null
is "undo" "$(field 'd["look"]' <<<"$before")" "$(done_ list | field 'd["look"]')"
# the screen in words, and the hand: a page of Settings pressed by its name
said=$(ask see set:page)
[[ $said == *'set:page:light "Light"'* ]] || fail "see has no Settings pages: $said"
ask steps 'press set:page:light' 'wait set:page:light 5000' >"$out/steps.log" 2>&1 || fail "steps: $(head -3 "$out/steps.log")"
grep -q '^ok: part set:page:light' "$out/steps.log" || fail "no press by name: $(head -3 "$out/steps.log")"
said=$(ask press no.such.thing) && fail "a thing that is not there was pressed"
[[ $said == 'no: there is no'*'there is: '* ]] || fail "a missing thing is not said with what is there: $said"
# one window alone, without the bars; a name of several words
said=$(ask see window Settings)
[[ $said == *'set:page:light "Light"'* && $said != *'bar dock'* ]] || fail "see window Settings: $said"
done_ press All settings >/dev/null
# the Files window comes a turn after it is asked for, and its folder is read after that: `settled` waits for both
done_ 'do' 'files.open' >/dev/null
done_ settled >/dev/null
[ "$(done_ list | field 'sum("files" in a["app_id"] for a in d["apps"])')" = 1 ] || fail "no Files window once settled"
differ=$(magick compare -metric AE "$out/before.png" "$out/changed.png" null: 2>&1 || true)
[ "${differ%% *}" != 0 ] || fail "the pictures of two looks are the same"
left() { ! ls "$sockets"/*.png >/dev/null 2>&1; }
until_ left || fail "a picture stayed beside the socket"
timeout 40 python3 -I tools/agent-probe.py "$sockets/$desk.sock" >"$out/probe.log" 2>&1 || fail "the probe: $(tail -3 "$out/probe.log")"
is "the probe" "not-json closed,not-object closed,not-utf8 closed,too-long closed,deep closed,fifth closed,split answered,beside-deaf answered,deaf dropped" \
  "$(paste -sd, "$out/probe.log")"
# ended by `quit`, it takes its socket with it
done_ 'do' quit >/dev/null
until_ gone || fail "the socket stayed after quit"
wait "$desk" 2>/dev/null || true
desk=

# ---- safe
start safe --agents safe
until_ listening || fail "no socket with --agents safe"
is "mode" safe "$(done_ hello | field 'd["agents"]')"
refused 'do' 'app.close'
refused 'do' "app.start touch $out/ran"
refused 'do' "app.start sh -c 'touch $out/ran'"
refused 'do' 'setting.set glass 0'
refused 'do' 'quit'
refused 'do' 'restart'
refused 'do' 'settings'
refused 'do' 'agents.let off'
# while the person types it does nothing: the keys are theirs
wtype -s 50 -k F13
said=$(ask 'do' 'view.all') && fail "done while the person types: $said"
[[ $said == *'the person is typing'* ]] || fail "not refused for typing: $said"
typing_over() { ask 'do' 'view.straight'; }
until_ typing_over || fail "still refused long after the last key"
refused 'do' 'keys.give'
refused 'do' 'search'
# no hand, and in words only what `list` tells
for hand in 'key Enter' 'type hello' 'press console' 'point console' 'drag console console' 'scroll console 1'; do
  # shellcheck disable=SC2086 # words of a command
  said=$(ask $hand) && fail "a safe connection's hand: $hand: $said"
  [[ $said == *'has no hand'* ]] || fail "$hand: $said"
done
said=$(ask see)
[[ $said == 'see '*'screen '* && $said != *' "Mute"'* && $said != *'result:'* && $said != *'bar top'* ]] || fail "a safe see tells too much: $said"
refused 'do' 'files.open'
# a step of what is seen it may take back; one of a setting is left for the person
done_ 'do' 'view.all' >/dev/null
done_ settled >/dev/null
done_ 'do' 'undo' >/dev/null
done_ settled >/dev/null
done_ 'do' 'look 2' >/dev/null
done_ settled >/dev/null
refused 'do' 'undo'
is "a safe undo of a setting" Keycaps "$(done_ list | field 'd["look"]')"
refused picture "$out/safe.png"
[ ! -e "$out/safe.png" ] || fail "a picture from a safe connection"
done_ 'do' 'app.start Link Test' >/dev/null
until_ test -e "$out/started" || fail "the installed app was not started"
[ ! -e "$out/ran" ] || fail "a command line ran"
# killed, it leaves its socket, and the next desk takes it away
old=$desk
kill -KILL "$desk"
wait "$desk" 2>/dev/null || true
start again --agents safe
until_ listening || fail "no socket the second time"
[ ! -e "$sockets/$old.sock" ] || fail "the dead desk's socket stayed"
stop

[ "$failed" = 0 ] && say "ok"
exit "$failed"
