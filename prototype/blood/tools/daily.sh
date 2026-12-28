#!/usr/bin/env bash
# What daily use asks of the desk, with real programs, in hidden sways side by side (tools/daily.py), about a
# minute: a video player and a browser drawing on the card, what lies over them, apps out of sight, and the
# README's way of starting them. Needs mpv, chromium, ffmpeg, vkcube and foot; nothing reaches the screen or the
# network.
#   OUT=DIR tools/daily.sh [PART...]     parts: sight video web cover close covered readme (all); OUT defaults to build/daily
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD
out=$(realpath -m "${OUT:-build/daily}")
parts=("$@")
[ $# -gt 0 ] || parts=(sight video web cover close covered readme)
# no left over browser profile or log
rm -rf "$out"
mkdir -p "$out"
[ -x build/desk ] || tools/build.sh
clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
cp tools/page.html "$out/page.html"
case " ${parts[*]} " in *" video "* | *" web "* | *" cover "* | *" close "* | *" readme "*)
  timeout 100 nice ffmpeg -nostdin -loglevel error -f lavfi -i testsrc2=size=1920x1080:rate=60 -t 20 \
    -c:v libx264 -preset veryfast -pix_fmt yuv420p -y "$out/v.mp4"
  ;;
esac
start=$SECONDS
pids=()
# stopped from outside, the parts end too (each timeout passes the signal on, and headless.sh sweeps up)
trap 'kill "${pids[@]}" 2>/dev/null || true' EXIT
run() { timeout 90 tools/headless.sh python3 -I "$here/tools/daily.py" "$1" "$out" >"$out/$1.out" 2>&1; }
done_() { # part, its exit status
  cat "$out/$1.out"
  [ "$2" = 0 ] || { echo "FAILED: part $1 exit $2"; bad=1; }
}
# `readme` runs ./start.sh, which builds: after the others, which run what is built
later=()
beside=()
for p in "${parts[@]}"; do
  if [ "$p" = readme ]; then later+=("$p"); else beside+=("$p"); fi
done
for p in "${beside[@]}"; do
  run "$p" &
  pids+=("$!")
done
bad=0
for i in "${!beside[@]}"; do
  status=0
  wait "${pids[$i]}" || status=$?
  done_ "${beside[$i]}" "$status"
done
for p in "${later[@]}"; do
  status=0
  run "$p" || status=$?
  done_ "$p" "$status"
done
echo "daily: ${#parts[@]} parts in $((SECONDS - start)) s, pictures in $out"
exit "$bad"
