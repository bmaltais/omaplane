#!/usr/bin/env bash
# Inside headless.sh: copy and paste between the two hosted apps, and the wheel in the terminal.
. "$(dirname "$0")/env.sh"
log=$S/clip.log; : >"$log"; rm -f "${S:?}/paste.txt"; fresh_profile
"$here/build/host" "$CHROME file://$here/tools/input.html" "ghostty --gtk-single-instance=false -e bash --norc" >>"$log" 2>&1 &
p=$!
sleep 7
q() { "$probe" "$@" 2>/dev/null; }
# chromium -> terminal
q move 440 287 click left sleep 200 type "from-chromium" sleep 200 ckey 30 ckey 46 sleep 300 \
  key $F6 sleep 300 type "cat > $S/paste.txt" key 28 sleep 300 cskey 47 sleep 500 key 28 sleep 200 ckey 32 sleep 500
echo "terminal received: '$(cat "$S/paste.txt" 2>/dev/null)'"
# terminal -> chromium
q type "clear; echo fromterminal" key 28 sleep 500 move 1260 371 click left click left sleep 300 shot "$S/clip-term.ppm" cskey 46 sleep 300 \
  key $F6 sleep 300 move 440 287 click left sleep 200 ckey 30 ckey 47 sleep 500
echo "page received: $(grep -oE '"EV input .*", source' "$log" | tail -1 | cut -c1-200)"
# wheel over the terminal
q type "" key $F6 sleep 300 type "clear; seq 300" key 28 sleep 800 shot "$S/wheel-before.ppm" move 1540 540 sleep 200 scroll -5 sleep 800 shot "$S/wheel-after.ppm"
echo -n "terminal wheel: "; python3 "$here/tools/compare.py" "$S/wheel-before.ppm" "$S/wheel-after.ppm" 1220 340 620 440
stop $p
