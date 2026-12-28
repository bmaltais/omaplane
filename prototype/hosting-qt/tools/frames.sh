#!/usr/bin/env bash
# One run of the frame-order test, inside headless.sh.
#   frames.sh qt|direct chromium|mpv-gl|mpv-vk SECONDS static|resize LOAD NAME
. "$(dirname "$0")/env.sh"
mode=$1 client=$2 secs=$3 sizes=$4 load=$5 name=$6
# For mpv, LOAD is the loop count of a shader that keeps the GPU busy inside each of mpv's frames.
if [ "$client" != chromium ] && [ "$load" != 0 ]; then
  printf '//!HOOK OUTPUT\n//!BIND HOOKED\n//!DESC busy\nvec4 hook() { vec2 z = HOOKED_pos * 3.0;\n for (int i = 0; i < %s; i++) z = vec2(sin(z.y + float(frame) * 0.01), cos(z.x)) + z * 0.5;\n vec4 c = HOOKED_tex(HOOKED_pos); c.rgb += 0.001 * clamp(z.x, 0.0, 1.0); return c; }\n' "$load" >"$S/busy.hook"
  MPV="$MPV --glsl-shader=$S/busy.hook"
fi
case $client in
  chromium) fresh_profile; app="$CHROME 'file://$here/tools/counter.html?load=$load'" ;;
  mpv-gl) app="$MPV --vo=gpu --gpu-api=opengl --gpu-context=wayland --profile=high-quality $S/counter.mkv" ;;
  mpv-vk) app="$MPV --target-colorspace-hint=no --vo=gpu-next --gpu-api=vulkan --gpu-context=waylandvk --profile=high-quality $S/counter.mkv" ;;
esac
log=$S/$name.log
if [ "$mode" = qt ]; then
  HOST_STATS=1 "$here/build/host" "$app" >"$log" 2>&1 &
  pid=$!
  sleep 5
  [ "$sizes" = resize ] && "$probe" key $F8 2>/dev/null
else
  eval "exec $app" >"$log" 2>&1 &
  pid=$!
  sleep 5
  swaymsg -q "[pid=$pid] floating enable, resize set 1100 800, move position 50 50"
  if [ "$sizes" = resize ]; then
    ( step=0; while :; do step=$(((step + 1) % 40)); d=$((step < 20 ? step : 40 - step))
        swaymsg -q "[pid=$pid] resize set $((1100 - d * 20)) $((800 - d * 12))"; sleep 0.1; done ) &
    resizer=$!
  fi
  sleep 1
fi
(sleep $((secs / 2)); nvidia-smi pmon -c 1 -s u >"$S/$name.gpu"; nvidia-smi --query-gpu=utilization.gpu,memory.used,pstate --format=csv,noheader >"$S/$name.gputot"; ) &
mon=$!
echo "== $name: $mode $client ${secs}s $sizes load=$load"
timeout $((secs + 30)) "$probe" record "$secs" "$S/$name" 2>/dev/null
[ "$mode" = direct ] && [ "$sizes" = resize ] && stop $resizer
wait $mon
echo "  gpu total: $(cat "$S/$name.gputot")"
awk 'NR>2 && $4 ~ /[0-9]/ {printf "  gpu pid=%s sm=%s%% %s\n", $2, $4, $NF}' "$S/$name.gpu"
grep -oE 'PAGEFPS [0-9.]+ [0-9x]+' "$log" | awk '{n++; s+=$2; if(!m||$2<m)m=$2; sz[$3]=1} END{if(n){c=0; for(k in sz)c++; printf "  page fps mean=%.1f min=%.1f distinct sizes=%d\n", s/n, m, c}}'
grep -oE 'stats fps=[0-9]+' "$log" | tail -n +7 | awk -F= '{n++; s+=$2} END{if(n) printf "  host swaps/s mean=%.1f\n", s/n}'
stop $pid
