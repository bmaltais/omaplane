#!/usr/bin/env bash
# The window in a hidden sway: looks, accent, materials and night switched by their keys, each picture equal
# to the one drawn offscreen with the same keys; the same switches repeated without the memory growing; a dial
# dragged, a key pointed at, night on N, no frame at rest, then another size and the window closed by the
# compositor. Pictures and the program's log go to OUT. With RUST=.../values-proto the night window is
# compared with its picture.
#   tools/alive.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD
out=$(realpath -m "${1:-build/alive}")
mkdir -p "$out"
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o build/pointer
  exec timeout 180 tools/headless.sh "$here/tools/alive.sh" "$out"
fi

build/desk >"$out/desk.log" 2>&1 &
desk=$!
trap 'kill "$desk" 2>/dev/null || true' EXIT
for _ in $(seq 100); do grep -q '^frame' "$out/desk.log" && break; sleep 0.1; done
frames() { grep -c '^frame' "$out/desk.log" || true; }
ticks() { awk '{ print $14 + $15 }' "/proc/$desk/stat"; }
say() { echo "$*" | tee -a "$out/result.txt"; }
: >"$out/result.txt"
rss() { awk '/^VmRSS/ { print $2 }' "/proc/$desk/status"; }
apart() { magick "$1" "$2" -alpha off -compose difference -composite -format '%[fx:round(maxima*255)]' info:; }
# presses the keys one at a time and waits for the last picture
press() { wtype -s 200 -d 30 "$1"; sleep 0.6; }
# every look, each with every accent by day and by night, and both materials off and on
cycle() {
  local set
  for set in 1 2 3 4; do press "${set}aaaaaaaanaaaaaaaangvgv"; done
  press 1
}

{
  sleep 1.5
  say "frames after start: $(frames)" >&2
  grim "$out/1-start.png"
  # switching in the window leaves nothing behind: each picture is the one a fresh start with those keys draws
  pressed=
  for k in 4 g v 2 3 a n; do
    press "$k"
    pressed+=$k
    grim "$out/keys.png"
    build/desk --keys "$pressed" --shot "$out/keys-offscreen.png" >/dev/null
    d=$(apart "$out/keys.png" "$out/keys-offscreen.png")
    say "keys $pressed: window against offscreen, largest difference $d" >&2
    cp "$out/keys.png" "$out/keys-$pressed.png"
    [ "$d" -le 1 ] || say "FAILED: keys $pressed" >&2
  done
  press 1aaaaaaan
  grim "$out/keys.png"
  d=$(apart "$out/keys.png" "$out/1-start.png")
  say "back to the start by keys: largest difference $d" >&2
  [ "$d" -le 1 ] || say "FAILED: back to the start" >&2
  cycle
  m0=$(rss) f0=$(frames)
  for _ in 1 2 3 4 5; do cycle; done
  m1=$(rss)
  say "looks, accents, materials and night switched $((5 * (4 * 22 + 1))) times more ($(($(frames) - f0)) frames): resident $m0 -> $m1 kB" >&2
  [ $((m1 - m0)) -lt 2048 ] || say "FAILED: memory grows with switching" >&2
  grim "$out/keys.png"
  d=$(apart "$out/keys.png" "$out/1-start.png")
  say "after the repeats: largest difference from the start $d" >&2
  [ "$d" -le 1 ] || say "FAILED: the repeats left something behind" >&2
  # the second dial (Music, 45 %): take it at the top, carry it a quarter turn clockwise
  printf 'to 884 384\ndown\nto 898 390\nto 904 404\nup\nto 1500 900\nsleep 500\n'
  sleep 2.0
  say "frames after the drag: $(frames)" >&2
  grim "$out/2-turned.png"
  a=$(frames) t=$(ticks)
  sleep 5
  say "at rest for 5 s: frames $a -> $(frames), CPU ticks $t -> $(ticks)" >&2
  # pointed: the first Mute key rises, once
  printf 'to 740 678\nsleep 300\nto 742 679\nto 744 678\n'
  sleep 1.5
  say "frames after pointing at a key and moving on it: $(frames)" >&2
  grim "$out/3-pointed.png"
  printf 'to 1500 900\n'
  sleep 1
  b=$(frames)
  wtype -s 700 n
  sleep 1.5
  say "night: frames $b -> $(frames)" >&2
  grim "$out/4-night.png"
  printf 'to 1500 900\nto 1520 900\nto 1540 900\n'
  sleep 1
  say "frames after moving over bare canvas: $(frames)" >&2
} | build/pointer

export SWAYSOCK
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
c=$(frames)
swaymsg -q output '*' resolution 1280x720
sleep 1.5
say "another size: frames $c -> $(frames)"
grim "$out/5-resized.png"
swaymsg -q '[app_id=desk-blood]' kill
status=0
timeout 10 tail --pid="$desk" -f /dev/null || status=timeout
[ "$status" = timeout ] || { wait "$desk" || status=$?; }
say "closed by the compositor: exit $status"
[ "$status" = 0 ]
! grep -q '^FAILED' "$out/result.txt"

if [ -n "${RUST:-}" ]; then
  timeout 60 "$RUST" --presets "$out/none" --view desk --set 1 --no-tuner --night --shot "$out/rust-night.png" >/dev/null
  say "see $out/rust-night.png beside $out/4-night.png (the dial and the focus ring differ)"
fi
