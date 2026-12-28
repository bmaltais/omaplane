#!/usr/bin/env bash
# Everything, in about two minutes: build, then side by side the tests, type check and lint, the pictures against
# the Rust (tools/compare.sh), the window in hidden sways (tools/alive.sh), apps on slabs in more of them
# (tools/slab.sh), the front layer (tools/front.sh), the actions (tools/actions.sh), the search (tools/search.sh)
# and then apps that draw on the card (tools/card.sh). Logs and pictures in build/.
#   [RUST=.../values-proto] tools/check.sh
set -euo pipefail
cd "$(dirname "$0")/.."
export RUST=${RUST:-$PWD/../values/target/release/values-proto}
[ -x "$RUST" ] || { echo "no Rust original at $RUST: build ../values or set RUST"; exit 2; }
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
start=$SECONDS
mkdir -p build
timeout 300 tools/build.sh >build/build.log 2>&1 || { cat build/build.log; exit 1; }
own() { nice timeout 120 "$blood" test && nice timeout 120 "$blood" check && nice timeout 120 "$blood" lint; }
declare -A job
own >build/own.log 2>&1 &
job[own]=$!
nice timeout 200 tools/compare.sh >build/compare.log 2>&1 &
job[compare]=$!
timeout 200 tools/alive.sh >build/alive.log 2>&1 &
job[alive]=$!
timeout 200 tools/slab.sh >build/slab.log 2>&1 &
job[slab]=$!
timeout 300 tools/front.sh >build/front.log 2>&1 &
job[front]=$!
timeout 300 tools/actions.sh >build/actions.log 2>&1 &
job[actions]=$!
timeout 300 tools/search.sh >build/search.log 2>&1 &
job[search]=$!
bad=0
for part in own compare alive slab front actions search card; do
  status=0
  if [ "$part" = card ]; then
    # after the others: beside all of them, injected keys get lost in the busy sessions
    wait
    timeout 200 tools/card.sh >build/card.log 2>&1 || status=$?
  else
    wait "${job[$part]}" || status=$?
  fi
  echo "== $part"
  cat "build/$part.log"
  [ "$status" = 0 ] || { echo "FAILED: $part (exit $status)"; bad=1; }
done
echo "== all checks in $((SECONDS - start)) s: $([ "$bad" = 0 ] && echo ok || echo FAILED)"
exit "$bad"
