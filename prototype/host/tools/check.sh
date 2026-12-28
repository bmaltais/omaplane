#!/usr/bin/env bash
# The whole check, under 30 s: build/host with foot in it, by pictures and state.
#   tools/check.sh [HOST] [PICTURES-DIR]     (default build/host, build/shots)
set -euo pipefail
cd "$(dirname "$0")/.."
bin=$(realpath "${1:-build/host}")
shots=$(realpath -m "${2:-build/shots}")
mkdir -p "$shots"
source tools/env.sh
source tools/type.sh

fail() { echo "FAIL: $*"; cat "$work/host.err"; exit 1; }
same() { [[ $(magick compare -metric AE "$1" "$2" null: 2>&1 | cut -d' ' -f1) == 0 ]]; }
list() { cmd list; echo "$reply"; }
shot() { cmd shot "$1" "$shots/$2.png"; }
ticks() { awk '{print $14 + $15}' "/proc/$1/stat"; }
foot_app() { start_app "$1.log" timeout 40 foot --log-level=error -W 80x24 bash --norc --noprofile; }
gone() { for _ in $(seq 50); do kill -0 "$1" 2>/dev/null || return 0; sleep 0.1; done; return 1; }

start_host "$bin"
foot_app one; one=$app
cmd wait 1 || fail "foot did not draw"
cmd focus 1
shot 1 start

type_text "echo hello"$'\n'
type_text "echo Hi >$work/out"$'\n'
shot 1 typed
[[ $(cat "$work/out") == Hi ]] || fail "the shell did not get the keys"
same "$shots/start.png" "$shots/typed.png" && fail "typing changed no pixel"
echo "ok typing, with shift"

# drag over "hello" in the output line
cmd motion 1 0 48; cmd button 272 down; cmd motion 1 20 48; cmd motion 1 31 48; cmd button 272 up
shot 1 selected
same "$shots/typed.png" "$shots/selected.png" && fail "selecting changed no pixel"
echo "ok selection"

cmd resize 1 700 500; cmd settle
shot 1 resized
[[ $(magick identify -format %wx%h "$shots/resized.png") == 700x500 ]] || fail "resize: $(magick identify "$shots/resized.png")"
echo "ok resize"

# 10 s with foot open and nothing to do
cmd settle
sleep 0.5
foot_pid=$(list | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2)
h0=$(ticks "$host_pid") f0=$(ticks "$foot_pid")
sleep 10
h1=$(ticks "$host_pid") f1=$(ticks "$foot_pid")
echo "idle 10 s: host $((h1 - h0)) ticks, foot $((f1 - f0)) ticks"
((h1 - h0 <= 1)) || fail "the host was busy at rest"

foot_app two; two=$app
cmd wait 2 || fail "the second foot did not draw"
two_pid=$(list | grep -o 'win=2 pid=[0-9]*' | cut -d= -f3)
cmd focus 2
kill -9 "$foot_pid" 2>/dev/null
gone "$one" || fail "the first foot would not die"
type_text "echo two >$work/two"$'\n'
cmd settle
[[ $(cat "$work/two") == two ]] || fail "the second foot stopped working"
[[ $(list) != *"win=1 "* ]] || fail "the killed app's window stayed"
shot 2 second
echo "ok one app killed, the other goes on (pid $two_pid)"

for case in stride huge shrunk-pool loop wrong-object garbage destroyed-buffer; do
  timeout 8 python3 -I tools/rogue.py "$case" >>"$work/rogue.log" 2>&1 || { cat "$work/rogue.log"; fail "rogue $case"; }
done
cmd settle
shot 2 after-rogue
same "$shots/second.png" "$shots/after-rogue.png" || fail "a rogue client changed another's picture"
sed "s/^/   /" "$work/rogue.log"
echo "ok rogue clients ended, foot untouched"

cmd close 2
gone "$two" || fail "foot did not close when asked"
cmd settle
[[ $(list) == "ok objects=0 surfaces=0 popups=0 "* ]] || fail "left over: $(list)"
echo "ok closed, nothing left"
cmd quit
for _ in $(seq 50); do kill -0 "$host_pid" 2>/dev/null || break; sleep 0.1; done
kill -0 "$host_pid" 2>/dev/null && fail "the host did not quit"
[[ ! -s $work/host.err ]] || { grep -q -i "sanitizer\|trap" "$work/host.err" && fail "errors on stderr"; }
echo "PASS"
