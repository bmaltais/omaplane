#!/usr/bin/env bash
# Everything: build, then the parts below side by side, but only so many at once (AT_ONCE, 5): with all of them
# together keys, clicks and apps' starts come too late in the hidden sessions. Logs and pictures in build/.
# own: tests, type check, lint. compare: the pictures against the Rust. The rest is tools/PART.sh: the window
# (alive), apps on slabs, the front layer, the actions, the search, things, things on windows (stand), the
# right-click menu (menus), undo, the pointer's shape, the lying pointer, the icons on the title bars, apps that draw
# on the card, the kept shells (keeper), a full card (memory).
# For a wide change before a release. While working, run only the tools/PART.sh a change touches.
#   [RUST=.../values-proto] [AT_ONCE=n] tools/check.sh
set -euo pipefail
cd "$(dirname "$0")/.."
export RUST=${RUST:-$PWD/../values/target/release/values-proto}
[ -x "$RUST" ] || { echo "no Rust original at $RUST: build ../values or set RUST"; exit 2; }
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
start=$SECONDS
mkdir -p build
timeout 300 tools/build.sh >build/build.log 2>&1 || { cat build/build.log; exit 1; }
own() { nice timeout 120 "$blood" test && nice timeout 120 "$blood" check && nice timeout 120 "$blood" lint; }
# the long ones first, so that none is left alone at the end
parts=(alive undo actions search slab front compare keeper icons things stand menus own lift console lying card pointing memory)
run() { # part
  if [ "$1" = own ]; then own; else timeout 300 nice "tools/$1.sh"; fi >"build/$1.log" 2>&1
}
bad=0
declare -A part_of=()
one_done() {
  local pid status=0
  wait -n -p pid || status=$?
  echo "== ${part_of[$pid]}"
  cat "build/${part_of[$pid]}.log"
  [ "$status" = 0 ] || { echo "FAILED: ${part_of[$pid]} (exit $status)"; bad=1; }
  unset "part_of[$pid]"
}
for part in "${parts[@]}"; do
  [ "${#part_of[@]}" -lt "${AT_ONCE:-5}" ] || one_done
  run "$part" &
  part_of[$!]=$part
done
while [ "${#part_of[@]}" -gt 0 ]; do one_done; done
echo "== all checks in $((SECONDS - start)) s: $([ "$bad" = 0 ] && echo ok || echo FAILED)"
exit "$bad"
