#!/usr/bin/env bash
# What daily use asks of the desk, with real programs, in hidden sways side by side (tools/daily.py), under a
# minute: a video player and a browser drawing on the card, and apps out of sight. Needs mpv, chromium, ffmpeg
# and foot; nothing reaches the screen or the network.
#   OUT=DIR tools/daily.sh [PART...]     parts: sight video web (all); OUT defaults to build/daily
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD
out=$(realpath -m "${OUT:-build/daily}")
parts=("$@")
[ $# -gt 0 ] || parts=(sight video web)
# no left over browser profile or log
rm -rf "$out"
mkdir -p "$out"
[ -x build/desk ] || tools/build.sh
clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
cp tools/page.html "$out/page.html"
case " ${parts[*]} " in *" video "* | *" web "*)
  timeout 100 nice ffmpeg -nostdin -loglevel error -f lavfi -i testsrc2=size=1920x1080:rate=60 -t 20 \
    -c:v libx264 -preset veryfast -pix_fmt yuv420p -y "$out/v.mp4"
  ;;
esac
start=$SECONDS
pids=()
# stopped from outside, the parts end too (each timeout passes the signal on, and headless.sh sweeps up)
trap 'kill "${pids[@]}" 2>/dev/null || true' EXIT
for p in "${parts[@]}"; do
  timeout 90 tools/headless.sh python3 -I "$here/tools/daily.py" "$p" "$out" >"$out/$p.out" 2>&1 &
  pids+=("$!")
done
bad=0
for i in "${!parts[@]}"; do
  status=0
  wait "${pids[$i]}" || status=$?
  cat "$out/${parts[$i]}.out"
  [ "$status" = 0 ] || { echo "FAILED: part ${parts[$i]} exit $status"; bad=1; }
done
echo "daily: ${#parts[@]} parts in $((SECONDS - start)) s, pictures in $out"
exit "$bad"
