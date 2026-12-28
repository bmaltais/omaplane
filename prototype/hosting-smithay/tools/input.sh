#!/usr/bin/env bash
# shellcheck disable=SC2046,SC2086  # aim.py prints "x y": split into two arguments on purpose
# Inside headless.sh: click, type, scroll and drag-select, straight, tilted, then turned and farther.
# The page logs what it received. Page point (u,v) is window point (u, v + 87) under chromium's toolbar.
. "$(dirname "$0")/env.sh"
log=$S/input.log; : >"$log"; rm -f "${S:?}/typed.txt"
fresh_profile
"$host" "$CHROME file://$here/tools/input.html" "foot -- bash --norc" >>"$log" 2>&1 &
p=$!
sleep 7
at() { "$here/tools/aim.py" 0 "$1" $(($2 + 87)) "${view[@]}"; }
go() { local phase=$1; shift
  echo "PHASE $phase" >>"$log"
  local u v
  for pt in "10 10" "1040 10" "10 740" "700 740" "550 356" "800 150"; do
    read -r u v <<<"$pt"; echo "WANT $u,$v screen=$(at $u $v)" >>"$log"
    "$probe" move $(at $u $v) click left sleep 150 2>/dev/null
  done
  echo "PHASE $phase widgets" >>"$log"
  "$probe" move $(at 120 60) click left sleep 100 move $(at 390 60) click left sleep 100 ckey 30 key 14 type "$phase: Hello, World! (123)" sleep 200 \
    move $(at 290 420) sleep 100 scroll 3 sleep 400 \
    move $(at 42 214) down move $(at 250 214) move $(at 500 214) up sleep 300 shot "$S/input-$phase.ppm" 2>/dev/null
}
view=(0 0 1); go straight
"$probe" key $F2 sleep 500 2>/dev/null; view=(1 0 1); go tilted
"$probe" key $F7 key $F3 sleep 600 2>/dev/null; view=(1 1 1.25); go turned-far
"$probe" key $F1 sleep 600 2>/dev/null
echo "PHASE terminal" >>"$log"
"$probe" key $F6 sleep 300 type "echo typed by F6 > $S/typed.txt" key 28 sleep 500 shot "$S/input-terminal.ppm" key $F10 2>/dev/null
timeout 10 tail --pid=$p -f /dev/null || { echo "host did not exit"; kill $p; }
awk '/^PHASE|^WANT/ {print} match($0, /"EV .*", source/) {print "  " substr($0, RSTART+4, RLENGTH-13)}' "$log"
grep -E "^HOST|panic" "$log"
echo "terminal file: $(cat "$S/typed.txt" 2>/dev/null || echo MISSING)"
