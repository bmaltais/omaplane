#!/usr/bin/env bash
# Everything, by one command: build, then side by side the tests with type check and lint, the start of the
# probe (tools/start_check.py), and on this machine's apps, read only, the comparison with GLib
# (tools/compare.py) and the written searches (tools/searches.py). Logs in build/.
# the four jobs' numbers are read by name, ${!part}
# shellcheck disable=SC2034
set -euo pipefail
cd "$(dirname "$0")/.."
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
start=$SECONDS
mkdir -p build/tmp build/state
# nothing here may reach the screen or the person's own history
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY
export TMPDIR=$PWD/build/tmp XDG_STATE_HOME=$PWD/build/state
nice timeout 120 "$blood" build programs.launch.main -o build/launch >build/build.log 2>&1 || { cat build/build.log; exit 1; }
own() { nice timeout 120 "$blood" test && nice timeout 60 "$blood" check && nice timeout 60 "$blood" lint; }
declare -A job
own >build/own.log 2>&1 &
job[own]=$!
timeout 60 python3 tools/start_check.py >build/start.log 2>&1 &
job[starts]=$!
timeout 60 python3 tools/compare.py >build/compare.log 2>&1 &
job[compare]=$!
timeout 60 python3 tools/searches.py >build/searches.log 2>&1 &
job[searches]=$!
bad=0
for part in own starts compare searches; do
  status=0
  wait "${job[$part]}" || status=$?
  log=build/${part/starts/start}.log
  echo "== $part"
  cat "$log"
  [ "$status" = 0 ] || { echo "FAILED: $part (exit $status)"; bad=1; }
done
echo "== times"
timeout 30 build/launch --time
echo "== all checks in $((SECONDS - start)) s: $([ "$bad" = 0 ] && echo ok || echo FAILED)"
exit "$bad"
