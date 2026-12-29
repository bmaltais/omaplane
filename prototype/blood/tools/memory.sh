#!/usr/bin/env bash
# A full graphics card: the desk lives, says so and recovers. The card is never filled: OMAPLANE_CARD_FULL names
# a file, and while it is there the desk's asks for memory are refused (after as many as the number in it). Two
# hidden sways side by side:
#   apps  the start (ends with a plain sentence); then with vkcube drawing on the card all along: apps that start
#         while it is full (a picture from memory, one from the card) and one asked for a larger picture
#   desk  the search, the first lean, a window resize, its swapchain, a glowing cube; at rest only the slow retry
# Pictures and logs go to OUT (build/memory). Under tools/validate.sh the layer's messages are shown at the end.
#   tools/memory.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD
parts=(apps desk)

if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-build/memory}")
  rm -rf "$out"
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  start=$SECONDS
  pids=()
  trap 'kill "${pids[@]}" 2>/dev/null || true' EXIT
  for p in "${parts[@]}"; do
    timeout 120 tools/headless.sh "$here/tools/memory.sh" --part "$p" "$out" >"$out/$p.out" 2>&1 &
    pids+=("$!")
  done
  bad=0
  for i in "${!parts[@]}"; do
    status=0
    wait "${pids[$i]}" || status=$?
    cat "$out/${parts[$i]}.out"
    [ "$status" = 0 ] || { echo "FAILED: part ${parts[$i]} exit $status"; bad=1; }
  done
  grep -h 'Validation \(Error\|Warning\)\|VUID-\|SYNC-' "$out"/*/*.log || true
  echo "memory: ${#parts[@]} parts in $((SECONDS - start)) s, pictures in $out"
  exit "$bad"
fi

part=$2 top=$3 out=$3/$2
mkdir -p "$out/home"
export HOME=$out/home XDG_CONFIG_HOME=$out/home/.config XDG_CACHE_HOME=$top/cache PYTHONDONTWRITEBYTECODE=1
export OMAPLANE_CARD_FULL=$out/full
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK
failed=0
say() { echo "$part: $*"; }
fail() { say "FAILED: $*"; failed=1; }
full() { echo "${1:-0}" >"$OMAPLANE_CARD_FULL"; }
room() { rm -f "$OMAPLANE_CARD_FULL"; }
frames() { grep -c '^frame' "$out/desk.log" || true; }
apps() { grep '^apps' "$out/desk.log" | tail -1; }
plane() { grep '^plane' "$out/desk.log" | tail -1; }
state() { grep '^state' "$out/desk.log" | tail -1; }
line_has() { [[ "$($1) " == *"$2"* ]]; }
until_() {
  local what=$1
  shift
  for _ in $(seq 150); do
    if "$@"; then return 0; fi
    alive "waiting for $what"
    sleep 0.1
  done
  fail "$what; $(plane); $(tail -3 "$out/desk.log")"
  exit 1
}
alive() { kill -0 "$desk" 2>/dev/null || { fail "the desk ended ($1): $(tail -5 "$out/desk.log")"; exit 1; }; }
# wtype's arguments, after the new keyboard has been taken in; then time to draw
press() { wtype -s 120 -d 15 "$@"; sleep 0.6; }
point() { echo "$*" >&3; sleep 0.05; }
# pixels of the screen in one pure colour
count() { grim -t ppm - | magick -precision 9 - -fill black +opaque "$1" -fill white -opaque "$1" -format '%[fx:round(mean*w*h)]' info:; }
more() { [ "$(count "$1")" -gt "$2" ]; }
pixel() { grim -g "$1,$2 1x1" -t ppm - | magick - -format '%[hex:p{0,0}]' info:; }
# pixels that differ by more than a few levels between two pictures
apart() {
  magick -precision 9 "$1" "$2" -alpha off -compose difference -composite -separate -evaluate-sequence max -threshold 3% -format '%[fx:round(mean*w*h)]' info:
}
# at rest a full card costs a picture every 2 s at most, and with room again none
resting() { # frames allowed in 4.5 s
  local a
  a=$(frames)
  sleep 4.5
  [ $(($(frames) - a)) -le "$1" ] || fail "$(($(frames) - a)) frames in 4.5 s at rest, $2"
  alive "$2"
}
said() { grep -q "desk: the graphics card is full: no room for $1" "$out/desk.log" || fail "not said: no room for $1"; }
desk=
pointer=
clients=()
trap 'kill $desk $pointer "${clients[@]}" 2>/dev/null || true' EXIT
pointer_up() {
  mkfifo "$out/pointer.fifo"
  "$top/pointer" <"$out/pointer.fifo" &
  pointer=$!
  exec 3>"$out/pointer.fifo"
  rm "$out/pointer.fifo"
}

if [ "$part" = apps ]; then
  # at the start there is nothing to do without it: a plain sentence
  full
  status=0
  timeout 30 build/desk --demo-sound --stats >"$out/start.log" 2>&1 || status=$?
  [ "$status" = 3 ] && grep -q 'graphics card is full: the desk needs about [0-9]* MB' "$out/start.log" ||
    fail "the start on a full card: exit $status, $(cat "$out/start.log")"
  say "at the start: $(grep -o 'the desk needs about [0-9]* MB' "$out/start.log" || true)"
  room

  build/desk --demo-sound --stats --change app.shadows=0 --app "foot -o csd.preferred=none -o pad=0x0 -o colors-dark.background=0000ff -W 40x10 bash --norc" \
    --app "env -u VK_INSTANCE_LAYERS vkcube --wsi wayland" >"$out/desk.log" 2>&1 &
  desk=$!
  pointer_up
  until_ "a terminal and vkcube" bash -c "[ \$(grep '^plane' '$out/desk.log' | tail -1 | grep -o 'running' | wc -l) = 2 ]"
  until_ "the terminal seen" more '#0000ff' 10000
  socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'omaplane-*' -printf '%f' -quit)
  client() { # view.py's mode
    env -u DISPLAY -u VK_INSTANCE_LAYERS WAYLAND_DISPLAY="$socket" python3 "$here/../host/tools/view.py" "$1" >"$out/$1.log" 2>&1 &
    clients+=("$!")
  }
  states() { plane | grep -o 'slab\.[0-9]* [a-z]*' | awk '{ print $2 }' | xargs; }
  states_are() { [ "$(states)" = "$1" ]; }

  full
  client crop
  until_ "a slab for an app that starts on a full card" states_are "running running full"
  client card
  until_ "one for an app with its picture on the card" states_are "running running full full"
  a=$(frames)
  sleep 1
  [ "$(frames)" -gt "$a" ] || fail "vkcube on the card stands still while the card is full"
  for i in "${!clients[@]}"; do kill -0 "${clients[$i]}" 2>/dev/null || fail "a client was ended: $(cat "$out"/c*.log)"; done
  grim "$out/starting-full.png"
  room
  until_ "their pictures once there is room" states_are "running running running running"
  grim "$out/starting-room.png"
  said "an app's picture of "
  said "an app's picture on the card"

  # an app asked for a larger picture keeps the one it has
  small=$(count '#0000ff')
  full
  read -r x y <<<"$(python3 -I "$here/tools/seen.py" "$(apps)" 1 \
    $(($(apps | sed 's/.*| 1 \([0-9]*\)x.*/\1/') - 38)) -20)"
  point "to $x $y"
  point down
  point up
  until_ "the terminal filling the view, without room for its picture" line_has plane "slab.1 full"
  sleep 1
  kept=$(count '#0000ff')
  grim "$out/large-full.png"
  [ "$kept" -gt $((small * 9 / 10)) ] || fail "the last picture is gone: $small blue pixels before, $kept now"
  room
  until_ "the large picture once there is room" more '#0000ff' $((small * 4))
  until_ "the slab said to run again" line_has plane "slab.1 running"
  grim "$out/large-room.png"
  say "refused at two starts and a resize, said, kept $kept of $small blue pixels, recovered"
  alive "the end"
  swaymsg -q kill
else
  build/desk --demo-sound --stats >"$out/desk.log" 2>&1 &
  desk=$!
  pointer_up
  until_ "the desk" test -s "$out/desk.log"
  point "to 1500 800"
  sleep 1

  # the search: without the kept picture the plane is drawn under it
  full
  press /
  until_ "the search on a full card" grep -q '^front: shown true' "$out/desk.log"
  sleep 0.5
  grim "$out/search-full.png"
  press desk
  grep -q '^front: .*query \[desk\]' "$out/desk.log" || fail "no typing in the search on a full card"
  press -k BackSpace -k BackSpace -k BackSpace -k BackSpace
  resting 3 "the search on a full card"
  said "the picture kept under the search"
  room
  sleep 2.5
  resting 0 "the search with room again"
  grim "$out/search-room.png"
  n=$(apart "$out/search-full.png" "$out/search-room.png")
  [ "$n" -lt 3000 ] || fail "drawn straight the search differs in $n pixels"
  say "search: drawn straight ($n pixels apart), then kept"
  press -k Escape

  # the first lean: the pointer lies on the plane, drawn by the front layer over the kept picture
  full
  press -k space
  until_ "a leaning view" line_has state " tilt "
  sleep 1
  alive "the first lean"
  grim "$out/lean-full.png"
  resting 3 "leaning on a full card"
  room
  sleep 2.5
  resting 0 "leaning with room again"
  grim "$out/lean-room.png"
  n=$(apart "$out/lean-full.png" "$out/lean-room.png")
  [ "$n" -lt 3000 ] || fail "leaning drawn straight differs in $n pixels"
  say "lean: drawn straight ($n pixels apart), then kept"
  press -k Escape
  sleep 1

  # a window of another size: the old one stays until there is room
  full
  swaymsg -q output HEADLESS-1 resolution 2240x1260
  sleep 1.5
  alive "a resize"
  before=$(pixel 20 20)
  grim "$out/resize-full.png"
  resting 3 "after a resize on a full card"
  said "a window of 2240 x 1260"
  room
  until_ "the new size once there is room" bash -c "[ \$(grim -g '20,20 1x1' -t ppm - | magick - -format '%[hex:p{0,0}]' info:) != $before ]"
  grim "$out/resize-room.png"
  say "resize: corner $before with the old size, $(pixel 20 20) with the new"

  # the three targets pass and the window's swapchain is refused, which takes the old one with it
  full 3
  swaymsg -q output HEADLESS-1 resolution 1920x1080
  sleep 1
  alive "a refused swapchain"
  resting 3 "without a swapchain"
  said "the window's pictures"
  a=$(frames)
  room
  until_ "a picture once there is room for the swapchain" bash -c "[ \$(grep -c '^frame' '$out/desk.log') -gt $a ]"
  sleep 0.5
  [ "$(pixel 20 20)" != 000000 ] || fail "the screen is black after the swapchain came back"
  say "swapchain: refused, then made"

  # a glowing cube, its pipelines refused from the third on: nothing half made stays, the desk draws as before
  press /
  press "glowing cube"
  grim "$out/cube-asked.png"
  full 2
  press -k Return
  sleep 1
  alive "a cube on a full card"
  grep -q '^things: .*thing' "$out/desk.log" || fail "no cube was made: $(plane)"
  grim "$out/cube-full.png"
  said "the lamps and the things"
  room
  sleep 3.5
  grim "$out/cube-room.png"
  n=$(apart "$out/cube-full.png" "$out/cube-room.png")
  [ "$n" -gt 2000 ] || fail "no cube once there is room ($n pixels changed)"
  say "cube: left out, then there ($n pixels)"
  alive "the end"
  swaymsg -q kill
fi

# it ends as asked, with all it made
status=0
wait "$desk" || status=$?
desk=
[ "$status" = 0 ] || fail "the desk's exit: $status, $(tail -5 "$out/desk.log")"
exit "$failed"
