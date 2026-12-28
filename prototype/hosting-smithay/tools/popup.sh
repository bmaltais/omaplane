#!/usr/bin/env bash
# shellcheck disable=SC2046,SC2086  # aim.py prints "x y": split into two arguments on purpose
# Inside headless.sh: context menu and dropdown that stick out of the app's window.
# Straight: right-click near the right edge, click "Reload" beyond the app's edge, pick "seven" in a dropdown.
# Tilted: the same "Reload" beyond the edge. Two "viewport" lines after the first show both reloads.
. "$(dirname "$0")/env.sh"
tp() { python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); from aim import screen; print(*(round(c) for c in screen(240, -13, 14, True, False, 1)))' "$here/tools"; }
STEPS="move 1088 434 click right sleep 800 shot $S/menu-straight.ppm move 1200 527 sleep 300 click left sleep 1500 move 1033 895 click left sleep 800 move 930 841 sleep 200 click left sleep 500 key $F2 sleep 700 move $("$here/tools/aim.py" 0 1040 357 1 0 1) click right sleep 800 move $(tp) sleep 300 shot $S/menu-tilted.ppm click left sleep 1500"
log=$S/popup.log; : >"$log"
fresh_profile
"$host" "$CHROME file://$here/tools/input.html" "foot -- bash --norc" >>"$log" 2>&1 &
p=$!
sleep 7
# shellcheck disable=SC2086
"$probe" $STEPS key $F10 2>/dev/null
timeout 10 tail --pid=$p -f /dev/null || { echo "host did not exit"; kill $p; }
awk 'match($0, /"EV .*", source/) {print "  " substr($0, RSTART+4, RLENGTH-13)}' "$log" | grep -v "^  move"
grep -E "^HOST|panic|protocol error|Error [0-9]+ \(" "$log"
