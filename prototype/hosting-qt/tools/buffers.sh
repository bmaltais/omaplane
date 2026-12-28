#!/usr/bin/env bash
# Inside headless.sh: what buffers each client hands over, from the host's side and from the protocol.
. "$(dirname "$0")/env.sh"
tree() { local x; for x in $(pgrep -P "$1"); do echo "$x"; tree "$x"; done; }
cpu() { local t=0 x; for x in "$@"; do t=$((t + $(awk '{print $14 + $15}' "/proc/$x/stat" 2>/dev/null || echo 0))); done; echo $t; }
run() { # name app
  local name=$1; shift
  HOST_STATS=1 APP_WAYLAND_DEBUG=1 "$here/build/host" "$@" >"$S/buf-$name.log" 2>&1 &
  local p=$!
  sleep 8
  local kids; kids=$(tree $p)
  local h0 c0 h1 c1
  h0=$(cpu $p); c0=$(cpu $kids); sleep 5; h1=$(cpu $p); c1=$(cpu $kids)
  stop $p
  echo "== $name: CPU over 5 s: host $(((h1 - h0) / 5))% of a core, client $(((c1 - c0) / 5))%"
  grep '^buffer ' "$S/buf-$name.log" | sort | uniq -c
  grep -oE 'zwp_linux_buffer_params_v1#[0-9]+\.create(_immed)?\(.*|wl_shm_pool#[0-9]+\.create_buffer\(.*' "$S/buf-$name.log" |
    sed -E 's/#[0-9]+//g; s/new id [^,]+, //; s/create_buffer\([0-9]+, /create_buffer(/' | sort | uniq -c | sort -rn | head -5
}
fresh_profile
run chromium "$CHROME file://$here/tools/counter.html?load=0"
run mpv-gl "$MPV --vo=gpu --gpu-api=opengl --gpu-context=wayland $S/counter.mkv"
run mpv-vk "$MPV --target-colorspace-hint=no --vo=gpu-next --gpu-api=vulkan --gpu-context=waylandvk $S/counter.mkv"
run ghostty "ghostty --gtk-single-instance=false -e sh -c 'while :; do date +%N; sleep 0.02; done'"
