#!/usr/bin/env bash
# Inside headless.sh: the same two apps hosted (straight on) and directly under sway, then compared.
. "$(dirname "$0")/env.sh"
TERM_APP="ghostty --gtk-single-instance=false --cursor-style-blink=false --window-decoration=none -e sh $here/tools/term.sh"
fresh_profile
"$here/build/host" "$CHROME file://$here/tools/sharp.html" "$TERM_APP" >"$S/sharp-qt.log" 2>&1 &
p=$!
sleep 7
"$probe" move 1900 1060 shot "$S/sharp-qt.ppm"
for v in "tilt:$F2" "tiltyaw:$F7" ; do "$probe" key "${v#*:}" sleep 600 shot "$S/sharp-${v%:*}.ppm"; done
"$probe" key $F1 sleep 200 key $F7 sleep 200 key $F4 key $F4 sleep 600 shot "$S/sharp-closer.ppm"
"$probe" key $F1 sleep 200 key $F3 key $F3 sleep 600 shot "$S/sharp-farther.ppm"
"$probe" key $F10 sleep 1000
if kill -0 $p 2>/dev/null; then echo "F10 did not quit"; stop $p; else echo "F10 quit the host"; fi
fresh_profile
eval "exec $CHROME file://$here/tools/sharp.html" >"$S/sharp-direct.log" 2>&1 &
c=$!
sleep 4
swaymsg -q "[pid=$c] floating enable, resize set 1100 800, move position 50 140"
eval "exec $TERM_APP" >>"$S/sharp-direct.log" 2>&1 &
g=$!
sleep 4
swaymsg -q "[pid=$g] floating enable, resize set 640 480, move position 1220 300"
sleep 1
# the hosted chromium holds keyboard focus, so give it to the direct one too
swaymsg -q "[pid=$c] focus"
"$probe" move 1900 1060 sleep 500 shot "$S/sharp-direct.ppm"
stop $c $g
for r in "chromium-window 50 140 1100 800" "chromium-page 50 227 1100 713" "terminal 1220 300 640 480"; do
  set -- $r
  echo -n "$1: "; python3 "$here/tools/compare.py" "$S/sharp-qt.ppm" "$S/sharp-direct.ppm" $2 $3 $4 $5
done
