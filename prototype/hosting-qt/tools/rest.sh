#!/usr/bin/env bash
# Inside headless.sh: frames drawn, host CPU and host GPU share when still, with the pointer on empty plane,
# with only the terminal's cursor blinking, and with chromium animating.
. "$(dirname "$0")/env.sh"
ticks() { awk '{print $14 + $15}' "/proc/$1/stat"; }
measure() { # label probe-command...
  local label=$1; shift
  local t0 t1 n0
  nvidia-smi pmon -c 10 -d 1 -s u >"$S/rest.gpu" & local mon=$!
  n0=$(grep -c '^stats' "$log"); t0=$(ticks $p)
  local out; out=$("$probe" "$@" 2>/dev/null)
  t1=$(ticks $p)
  wait $mon
  local swaps; swaps=$(grep '^stats' "$log" | tail -n +$((n0 + 2)) | awk -F= '{s += $2; n++} END {printf "%.1f", n ? s / n : 0}')
  local gpu; gpu=$(awk -v h=$p '$2 == h {n++; s += ($4 == "-" ? 0 : $4)} END {printf "%.1f", n ? s / n : 0}' "$S/rest.gpu")
  echo "$label: $(echo "$out" | sed -E 's/^(COUNT|WIGGLE) seconds=[0-9]+ //') | host swaps/s=$swaps host CPU=$(((t1 - t0) / 10))% of a core, host GPU sm=${gpu}%"
}
start() { # url terminal-args...
  log=$S/rest.log; : >"$log"; fresh_profile
  local url=$1; shift
  HOST_STATS=1 "$here/build/host" "$CHROME $url" "ghostty --gtk-single-instance=false $* -e bash --norc" >>"$log" 2>&1 &
  p=$!
  sleep 9
}
start "file://$here/tools/sharp.html" --cursor-style-blink=false
"$probe" move 1500 100 sleep 2000 2>/dev/null
measure "still" count 10
measure "pointer over empty plane" wiggle 10 1500 100
measure "pointer over the page" wiggle 10 300 700
stop $p
start "file://$here/tools/sharp.html" --cursor-style-blink=true
"$probe" move 1500 100 key $F6 sleep 2000 2>/dev/null
measure "only the cursor blinking" count 10
stop $p
start "file://$here/tools/counter.html?load=0" --cursor-style-blink=false
measure "chromium animating" count 10
"$probe" key $F2 sleep 600 2>/dev/null
measure "chromium animating, tilted" count 10
stop $p
