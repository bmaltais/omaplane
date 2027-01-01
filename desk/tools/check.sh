#!/usr/bin/env bash
# Everything: build, then the parts below side by side, but only so many at once (AT_ONCE, 3; 1 while a published omaplane runs): with all of them
# together keys, clicks and apps' starts come too late in the hidden sessions. Logs and pictures in build/.
# own: the blocks' borders (tools/blocks.sh), tests, type check, lint. The rest is tools/PART.sh: the everyday apps, the view and undo (apps), kept shells
# and what is started inside (shells), the search and the right-click menu (front), apps that draw on the card and a
# full card (card), the pointer, copy and paste (clip), scrolling (scroll), the console, what stands and floats (objects), what a
# thing's app brings (sample), windows on several screens (screens), the desk with a view on each (views), what
# reaches into a view from outside it (reach), Omarchy's window and app keys (superkeys), the start after a fault
# (comeback).
# For a wide change before a release. While working, run only the tools/PART.sh a change touches.
#   [AT_ONCE=n] tools/check.sh
set -euo pipefail
cd "$(dirname "$0")/.."
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
start=$SECONDS
mkdir -p build
timeout 300 tools/build.sh >build/build.log 2>&1 || { cat build/build.log; exit 1; }
# the plane's rules are for every object alike: they name no kind
alike() { ! grep -n -i -E 'console|cube|slab|window|(^|[^oe])thing\b' ../space/src/{object,history}.blood src/{pick,keeping,menu_rows}.blood | grep -v -E ':\s*//'; }
# the apps that come with the desk are named where they are listed (src/bundled.blood) and nowhere else
unnamed() {
  local f files=()
  for f in src/*.blood ../space/src/*.blood ../kit/src/*.blood ../engine/src/*.blood ../outside/src/*.blood; do [[ $f == *_tests* || $f == src/bundled.blood ]] || files+=("$f"); done
  ! grep -n -i cube "${files[@]}" | grep -v -E ':\s*//'
}
own() { alike && unnamed && nice timeout 60 tools/blocks.sh && nice timeout 120 "$blood" test && nice timeout 120 "$blood" check && nice timeout 120 "$blood" lint; }
# the long ones first, so that none is left alone at the end
parts=(apps own front card objects console shells pointer clip scroll sample screens views record reach superkeys looks first-look wallpaper comeback)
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
# while someone works on this card with a published omaplane, one after another
usual=3
if pgrep -x omaplane >/dev/null; then usual=1; fi
for part in "${parts[@]}"; do
  [ "${#part_of[@]}" -lt "${AT_ONCE:-$usual}" ] || one_done
  run "$part" &
  part_of[$!]=$part
done
while [ "${#part_of[@]}" -gt 0 ]; do one_done; done
echo "== all checks in $((SECONDS - start)) s: $([ "$bad" = 0 ] && echo ok || echo FAILED)"
exit "$bad"
