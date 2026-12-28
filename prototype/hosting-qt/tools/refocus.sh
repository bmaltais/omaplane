#!/usr/bin/env bash
# Inside headless.sh: does the hosted app still get the keyboard after the host window loses and regains it?
. "$(dirname "$0")/env.sh"
fresh_profile; log=$S/refocus.log; : >"$log"
"$here/build/host" "$CHROME file://$here/tools/input.html" >>"$log" 2>&1 &
p=$!
sleep 7
# one probe throughout, so that the virtual keyboard stays; sway moves the focus away and back meanwhile
"$probe" move 440 287 click left type "before" sleep 2500 type "after" sleep 500 shot "$S/refocus.ppm" 2>/dev/null &
q=$!
sleep 1.2
foot >/dev/null 2>&1 & f=$!
sleep 0.8
stop $f
wait $q
stop $p
echo "input: $(grep -oE '"EV input .*", source' "$log" | tail -1)"
