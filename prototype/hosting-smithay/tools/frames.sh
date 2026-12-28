#!/usr/bin/env bash
# Inside headless.sh: the frame-number video (mpv gpu-next on Vulkan at its defaults) or counter.html on slab 0,
# captured for SECS seconds.  usage: frames.sh mpv|chromium SECS     (needs $S/counter.mkv from make-video.py)
. "$(dirname "$0")/env.sh"
log=$S/frames-$1.log
fresh_profile
case $1 in
  mpv) app="mpv --no-config --loop-file=inf --no-audio --vo=gpu-next --gpu-api=vulkan --msg-level=all=v $S/counter.mkv" ;;
  chromium) app="$CHROME 'file://$here/tools/counter.html'" ;;
esac
"$host" "$app" "foot -- bash --norc" >"$log" 2>&1 &
p=$!
sleep 6
timeout $(($2 + 30)) "$probe" record "$2" "$S/frames-$1" 2>/dev/null
"$probe" shot "$S/frames-$1.ppm" 2>/dev/null
echo "host alive: $(kill -0 $p 2>/dev/null && echo yes || echo NO)"
"$probe" key $F10 2>/dev/null
timeout 10 tail --pid=$p -f /dev/null || { echo "host did not exit"; kill $p; }
wait $p; echo "host exit $?"
grep -E "^HOST|panic" "$log"
grep -E "vo/gpu-next|Swapchain|swapchain|Picked surface|format" "$log" | grep -iE "surface|swapchain|colorspace" | head -8
