#!/usr/bin/env bash
# Inside headless.sh: what arrives for a hover, a drag and a wheel, hosted (3D, flat) and direct.
#   drag.sh qt|flat|tilted|direct
. "$(dirname "$0")/env.sh"
mode=$1; log=$S/drag-$mode.log; : >"$log"; fresh_profile
if [ "$mode" = direct ]; then
  eval "exec $CHROME file://$here/tools/input.html" >>"$log" 2>&1 &
  p=$!; sleep 5
  swaymsg -q "[pid=$p] floating enable, resize set 1100 800, move position 50 140, focus"; sleep 1
else
  [ "$mode" = flat ] && export HOST_FLAT=1
  APP_WAYLAND_DEBUG= "$here/build/host" "$CHROME file://$here/tools/input.html" >>"$log" 2>&1 &
  p=$!; sleep 6
fi
view=(0 0 1); [ "$mode" = tilted ] && { "$probe" key $F2 sleep 500 2>/dev/null; view=(30 0 1); }
at() { "$here/tools/aim.py" -360 1100 800 "$1" $(($2 + 87)) "${view[@]}"; }
echo "PHASE hover" >>"$log"
"$probe" move $(at 300 214) sleep 100 move $(at 320 220) sleep 300 2>/dev/null
echo "PHASE drag" >>"$log"
"$probe" move $(at 42 214) down sleep 200 move $(at 200 214) sleep 200 move $(at 400 214) sleep 200 move $(at 760 214) sleep 200 up sleep 300 shot "$S/drag-$mode.ppm" 2>/dev/null
echo "PHASE wheel" >>"$log"
"$probe" move $(at 290 420) sleep 200 scroll 3 sleep 600 2>/dev/null
stop $p
echo "== $mode"
awk '/^PHASE/ {print} match($0, /"EV .*", source/) {s=substr($0, RSTART+4, RLENGTH-13); if (s !~ /viewport/) print "  " s}' "$log"
