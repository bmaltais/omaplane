#!/usr/bin/env bash
# Inside headless.sh: time from a key press to the changed pixels, hosted and directly under sway,
# at the same place on screen.  delay.sh qt|tilted|flat|direct chromium|ghostty
. "$(dirname "$0")/env.sh"
mode=$1 client=$2; fresh_profile
case $client in
  chromium) app="$CHROME file://$here/tools/delay.html"; place="1100 800"; pos="50 140"; region="500 500 8 8" ;;
  ghostty) app="ghostty --gtk-single-instance=false --cursor-style-blink=false -e bash --norc"; place="640 480"; pos="1220 300"; region="1230 350 620 40" ;;
esac
if [ "$mode" = direct ]; then
  eval "exec $app" >"$S/delay.log" 2>&1 &
  p=$!; sleep 6
  swaymsg -q "[pid=$p] floating enable, resize set $place, move position $pos, focus"; sleep 1
else
  [ "$mode" = flat ] && export HOST_FLAT=1
  "$here/build/host" "$app" >"$S/delay.log" 2>&1 &
  p=$!; sleep 7
  # host keys go through the same probe as the trials: a new virtual keyboard loses the app's focus
  [ "$client" = ghostty ] && pre="key $F6 sleep 500"
  [ "$mode" = tilted ] && pre="key $F2 sleep 700"
fi
# shellcheck disable=SC2086
echo "$mode $client: $("$probe" ${pre:-} delay ${TRIALS:-60} 30 $region 2>/dev/null)"
stop $p
