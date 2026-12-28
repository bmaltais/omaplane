#!/usr/bin/env bash
# Inside headless.sh: a popup per fresh start.  popup.sh context|select|tilted-context|tilted-select
# context: right-click near the slab's corner, then click "Reload", which lies outside the slab.
# select: open the drop-down at the slab's bottom edge, then click an entry below the slab.
. "$(dirname "$0")/env.sh"
case=$1; log=$S/popup-$case.log; : >"$log"; fresh_profile
"$here/build/host" "$CHROME file://$here/tools/input.html" "ghostty --gtk-single-instance=false -e bash --norc" >>"$log" 2>&1 &
p=$!
sleep 7
q() { "$probe" "$@" 2>/dev/null; }
view=(0 0 1); case $case in tilted*) q key $F2 sleep 600; view=(30 0 1) ;; esac
at() { "$here/tools/aim.py" -360 1100 800 "$1" "$2" "${view[@]}"; } # window coordinates
echo "PHASE $case" >>"$log"
case $case in
  context) q move 1100 800 click right sleep 900 shot "$S/menu-context.ppm" move ${RX:-1300} 905 sleep 300 click left sleep 1500 ;;
  select) q move 1032 916 click left sleep 900 shot "$S/menu-select.ppm" move 1032 ${PICK:-1000} sleep 300 click left sleep 600 shot "$S/menu-picked.ppm" ;;
  tilted-context) q move $(at 1000 600) click right sleep 900 shot "$S/menu-tilted.ppm" ;;
  tilted-select) q move $(at 982 776) click left sleep 900 shot "$S/menu-tilted-select.ppm" ;;
esac
stop $p
echo "== $case"
awk 'match($0, /"EV .*", source/) {print "  " substr($0, RSTART+4, RLENGTH-13)}' "$log" | grep -E 'changed|contextmenu|viewport|mousedown|click'
