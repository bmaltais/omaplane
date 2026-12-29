#!/usr/bin/env bash
# Apps that draw on the card, and a full card: a picture is shown only when the app has finished drawing it, the
# pictures from the card (cropped, flipped, a part) look as asked for, a client that breaks the rules or floods
# the desk loses only itself and leaves nothing behind, and on a full card (OMAPLANE_CARD_FULL) the desk says
# so, goes on without what it has no room for, and takes it up again. The clients are ../host/tools/*.py.
#   tools/card.sh [OUT]
# shellcheck disable=SC2329  # the parts are run by name, by window.sh's checks
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"
export PYTHONDONTWRITEBYTECODE=1
entries() { :; }
hostapp() { echo "python3 -I $here/../host/tools/$1"; }

start() { # arguments of the desk
  stop
  : >"$dir/desk.log"
  build/desk --demo-sound --stats "$@" >"$dir/desk.log" 2>&1 &
  desk=$!
}
wait_for() { # what, command; a desk that has ended ends the part
  local what=$1
  shift
  for _ in $(seq 250); do
    if "$@" 2>/dev/null; then return 0; fi
    kill -0 "$desk" 2>/dev/null || break
    sleep 0.1
  done
  fail "$what; $(plane); $(tail -3 "$dir/desk.log" "$dir/app.log" 2>/dev/null | tr '\n' ';')"
  exit 1
}
said() { grep -q "$1" "$dir/app.log" 2>/dev/null; }
# how many pixels of the screen have exactly this colour
count() { grim -t ppm - | magick -precision 9 - -fill black +opaque "$1" -fill white -opaque "$1" -format '%[fx:round(mean*w*h)]' info:; }
blue() { count '#0000ff'; }
red() { count '#ff0000'; }
green() { count '#00ff00'; }
slabs() { last apps | grep -o ' | ' | wc -l; }

# ---- a picture the app has not finished ----
waits() { # the client's mode
  : >"$dir/app.log"
  rm -f "$dir/app.log.go"
  start --app "$(hostapp late.py) $1 $dir/app.log"
  wait_for "the app did not get as far as waiting" said waiting
  sleep 0.3
  grim "$dir/waiting-$1.png"
  [ "$(blue)" -gt 2000 ] || fail "$1: the last finished picture is not shown"
  [ "$(red)" = 0 ] || fail "$1: a half-drawn picture is shown"
  local before
  before=$(frames)
  wtype -s 120 n
  sleep 0.5
  [ "$(frames)" -gt "$before" ] || fail "$1: no frame of the desk's own while an app is waited for"
  [ "$(red)" = 0 ] || fail "$1: a half-drawn picture is shown after a frame"
}
part_waits() {
  waits late
  touch "$dir/app.log.go"
  wait_for "the app did not finish" said 'done'
  sleep 0.3
  [ "$(green)" -gt 2000 ] || fail "the finished picture is not shown"
  [ "$(blue)" = 0 ] || fail "the old picture is still shown"
  ! said FAILED || fail "$(grep FAILED "$dir/app.log")"

  waits never
  kill -9 "$(pgrep -P "$desk" | head -1)"
  wait_for "the slab of a killed app stayed" bash -c "! grep '^apps' '$dir/desk.log' | tail -1 | grep -q ' | '"
  alive

  # a commit set aside is not the answer to the desk's asking for another size
  : >"$dir/app.log"
  rm -f "$dir/app.log.go"
  start --app "$(hostapp putback.py) $dir/app.log" --app "$(hostapp view.py) card"
  place_of() { last apps | grep -o '| 1 [0-9]*x[0-9]* at [-0-9]*,[-0-9]*' | cut -d' ' -f3,5; }
  is_at() { [ "$(place_of)" = "$1" ]; }
  wait_for "it did not get as far as being put back" said applied
  # where it was before it asked: the first line that had it, whichever of the two apps came first
  local was
  was=$(grep -o '| 1 320x200 at [-0-9]*,[-0-9]*' "$dir/desk.log" | head -1 | cut -d' ' -f3,5)
  [ -n "$was" ] || fail "the app never had its own size"
  sleep 0.3
  [ "$(place_of)" = "1920x1042 ${was#* }" ] || fail "moved by a commit made before the answer: $(place_of), was $was"
  touch "$dir/app.log.go"
  wait_for "the app did not finish" said 'done'
  wait_for "back at its place, was $was" is_at "$was"
  ! said FAILED || fail "$(grep FAILED "$dir/app.log")"
}

# ---- the kinds of picture from the card: only the part asked for, at its size ----
part_view() {
  local mode g b
  for mode in crop card flip part; do
    g=20000 b=0
    [ "$mode" != part ] || g=0 b=1024
    start --change app.shadows=0 --app "python3 $here/../host/tools/view.py $mode"
    for _ in $(seq 150); do
      [ "$(green) $(blue)" = "$g $b" ] && break
      sleep 0.1
    done
    [ "$(green) $(blue)" = "$g $b" ] || fail "$mode: $(green) green and $(blue) blue pixels, not $g and $b"
    grim "$dir/$mode.png"
    alive
  done
}

# ---- clients that break the rules, hoard, or die ----
rogue=
greedy=()
fds() { find "/proc/$desk/fd" -mindepth 1 | wc -l; }
fewest() { for _ in $(seq 10); do fds; sleep 0.03; done | sort -n | head -1; }
memory() { nvidia-smi -q -d PIDS | grep -A4 "Process ID *: $desk\$" | awk '/Used GPU Memory/ { print $5 }'; }
start_rogue() { # mode, log
  env -u DISPLAY WAYLAND_DISPLAY="$socket" python3 -I "$here/../host/tools/rogue_card.py" "$1" "$dir/$2" >>"$dir/app.log" 2>&1 &
  rogue=$!
}
heard() { # line, log, seconds
  for _ in $(seq $(($3 * 10))); do
    if grep -qx "$1" "$dir/$2" 2>/dev/null; then return 0; fi
    if grep -q FAILED "$dir/$2" 2>/dev/null || ! kill -0 "$rogue" 2>/dev/null; then break; fi
    sleep 0.1
  done
  fail "no '$1' from the client: $(tail -3 "$dir/$2" "$dir/app.log")"
  exit 1
}
stop_rogue() {
  kill -9 "$rogue"
  wait "$rogue" 2>/dev/null || true
  rogue=
}
draws() { # after what
  local before
  before=$(frames)
  sleep 0.5
  [ "$(frames)" -gt "$before" ] || fail "no frames after $1: the other app stands still"
  [ "$(slabs)" -ge 1 ] || fail "the other app's slab is gone after $1"
  alive
}
beside_vkcube() { # sets socket and start_fds
  trap 'kill $rogue "${greedy[@]}" 2>/dev/null || true; stop; kill $pointer 2>/dev/null || true' EXIT
  ulimit -S -n 1024
  start --app "env -u VK_INSTANCE_LAYERS vkcube --wsi wayland"
  wait_for "vkcube has no slab" bash -c "grep -q '^apps.* | ' '$dir/desk.log'"
  socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'omaplane-*' -printf '%f' -quit)
  [ -n "$socket" ] || { fail "no socket of ours"; exit 1; }
  sleep 0.5
  start_fds=$(fewest)
}

part_hoard() {
  beside_vkcube
  start_rogue rules rules.log
  heard 'done' rules.log 30
  cat "$dir/rules.log"
  stop_rogue
  sleep 0.5
  draws "the rogue client"
  [ "$(fewest)" -le $((start_fds + 2)) ] || fail "descriptors stay after the rogue one: $start_fds before, $(fewest) after"
  local n held cube
  for n in $(seq 8); do
    start_rogue greedy "greedy$n.log"
    greedy+=("$rogue")
    heard holding "greedy$n.log" 30
  done
  held=$(fds)
  [ "$held" -ge 2000 ] || fail "only $held descriptors held"
  start_rogue good good.log
  heard 'done' good.log 30
  stop_rogue
  draws "the greedy ones"
  cube=$(pgrep -P "$desk" -x vkcube | head -1)
  [ "$(awk '/^Max open files/ { print $4 }' "/proc/$cube/limits")" = 1024 ] || fail "our apps do not get the limit of open files we had"
  for n in "${greedy[@]}"; do kill -9 "$n"; wait "$n" 2>/dev/null || true; done
  greedy=()
  sleep 0.7
  [ "$(fewest)" -le $((start_fds + 2)) ] || fail "descriptors stay: $start_fds before, $(fewest) after"
  say "8 greedy apps held $held descriptors, a ninth still handed over its picture"
  ! grep -h FAILED "$dir"/*.log || fail "a client says it failed"
}

part_churn() {
  beside_vkcube
  start_rogue churn first.log
  heard warm first.log 20
  local warm_fds warm_mem gone_fds gone_mem
  warm_fds=$(fewest) warm_mem=$(memory)
  touch "$dir/first.log.go"
  heard churned first.log 80
  [ "$(fewest)" -le $((warm_fds + 2)) ] || fail "descriptors grow with pictures: $warm_fds, then $(fewest)"
  [ "$(memory)" -le $((warm_mem + 8)) ] || fail "card memory grows with pictures: $warm_mem, then $(memory) MiB"
  stop_rogue
  sleep 0.7
  gone_fds=$(fewest) gone_mem=$(memory)
  start_rogue churn second.log
  heard warm second.log 20
  touch "$dir/second.log.go"
  sleep 1
  stop_rogue
  sleep 0.7
  draws "a kill in the middle"
  [ "$(fewest)" -le $((start_fds + 2)) ] || fail "descriptors stay after a kill: $start_fds, $gone_fds, $(fewest)"
  [ "$(memory)" -le $((gone_mem + 8)) ] || fail "card memory stays after a kill: $gone_mem, then $(memory) MiB"
  [ "$(slabs)" = 1 ] || fail "a slab of a dead app stays: $(last apps)"
}

# ---- a full card ----
full() { echo "${1:-0}" >"$OMAPLANE_CARD_FULL"; }
room() { rm -f "$OMAPLANE_CARD_FULL"; }
pixel() { grim -g '20,20 1x1' -t ppm - | magick - -format '%[hex:p{0,0}]' info:; }
apart() { magick -precision 9 "$1" "$2" -alpha off -compose difference -composite -separate -evaluate-sequence max -threshold 3% -format '%[fx:round(mean*w*h)]' info:; }
resting() { # frames allowed, seconds, what
  local a
  a=$(frames)
  sleep "$2"
  [ $(($(frames) - a)) -le "$1" ] || fail "$(($(frames) - a)) frames in $2 s at rest, $3"
  alive
}
told() { grep -q "desk: the graphics card is full: no room for $1" "$dir/desk.log" || fail "not said: no room for $1"; }
tap() { wtype -s 120 -d 15 "$@"; sleep 0.6; }
quit() {
  local status=0
  swaymsg -q kill
  wait "$desk" || status=$?
  [ "$status" = 0 ] || fail "the desk's exit: $status, $(tail -5 "$dir/desk.log")"
}
# drawn straight while full, kept again with room: the same picture
again() { # name, what
  grim "$dir/$1-full.png"
  resting 3 4.5 "$2 on a full card"
  room
  sleep 2.5
  resting 0 2 "$2 with room again"
  grim "$dir/$1-room.png"
  [ "$(apart "$dir/$1-full.png" "$dir/$1-room.png")" -lt 3000 ] || fail "drawn straight, $2 differs"
}

part_full_apps() {
  export OMAPLANE_CARD_FULL=$dir/full
  full
  local status=0 x y a small kept
  timeout 30 build/desk --demo-sound --stats >"$dir/start.log" 2>&1 || status=$?
  { [ "$status" = 3 ] && grep -q 'graphics card is full: the desk needs about [0-9]* MB' "$dir/start.log"; } ||
    fail "the start on a full card: exit $status, $(cat "$dir/start.log")"
  room
  start --change app.shadows=0 --app "foot -o csd.preferred=none -o pad=0x0 -o colors-dark.background=0000ff -W 40x10 bash --norc" \
    --app "env -u VK_INSTANCE_LAYERS vkcube --wsi wayland"
  states() { plane | grep -o 'slab\.[0-9]* [a-z]*' | awk '{ print $2 }' | xargs; }
  states_are() { [ "$(states)" = "$1" ]; }
  more() { [ "$(blue)" -gt "$1" ]; }
  wait_for "a terminal and vkcube" states_are "running running"
  wait_for "the terminal seen" more 10000
  local socket clients=()
  socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'omaplane-*' -printf '%f' -quit)
  client() {
    env -u DISPLAY -u VK_INSTANCE_LAYERS WAYLAND_DISPLAY="$socket" python3 "$here/../host/tools/view.py" "$1" >"$dir/$1.log" 2>&1 &
    clients+=("$!")
  }
  full
  client crop
  wait_for "a slab for an app that starts on a full card" states_are "running running full"
  client card
  wait_for "one for an app with its picture on the card" states_are "running running full full"
  a=$(frames)
  sleep 1
  [ "$(frames)" -gt "$a" ] || fail "vkcube on the card stands still while the card is full"
  for a in "${clients[@]}"; do kill -0 "$a" 2>/dev/null || fail "a client was ended: $(cat "$dir"/c*.log)"; done
  room
  wait_for "their pictures once there is room" states_are "running running running running"
  told "an app's picture of "
  told "an app's picture on the card"

  small=$(blue)
  full
  read -r x y <<<"$(seen 1 $(($(last apps | sed 's/.*| 1 \([0-9]*\)x.*/\1/') - 38)) -20)"
  click "$x" "$y"
  await "the terminal filling the view, without room for its picture" plane "slab.1 full"
  sleep 1
  kept=$(blue)
  grim "$dir/large-full.png"
  [ "$kept" -gt $((small * 9 / 10)) ] || fail "the last picture is gone: $small blue pixels before, $kept now"
  room
  wait_for "the large picture once there is room" more $((small * 4))
  await "the slab said to run again" plane "slab.1 running"
  kill "${clients[@]}" 2>/dev/null || true
  quit
}

part_full_desk() {
  export OMAPLANE_CARD_FULL=$dir/full
  start
  wait_for "the desk" test -s "$dir/desk.log"
  point "to 1500 800"
  sleep 1
  full
  tap /
  await "the search on a full card" front "shown true"
  tap desk
  has "no typing in the search on a full card" front "query [desk]"
  tap -k BackSpace -k BackSpace -k BackSpace -k BackSpace
  again search "the search"
  told "the picture kept under the search"
  tap -k Escape

  full
  tap -k space
  await "a leaning view" state " tilt "
  sleep 1
  again lean "the lean"
  tap -k Escape
  sleep 0.6

  full
  swaymsg -q output HEADLESS-1 resolution 2240x1260
  sleep 1.5
  alive
  local before a
  before=$(pixel)
  resting 3 3 "after a resize on a full card"
  told "a window of 2240 x 1260"
  room
  resized() { [ "$(pixel)" != "$before" ]; }
  wait_for "the new size once there is room" resized

  full 3
  swaymsg -q output HEADLESS-1 resolution 1920x1080
  sleep 1
  resting 3 3 "without a swapchain"
  told "the window's pictures"
  a=$(frames)
  room
  drawn() { [ "$(frames)" -gt "$a" ]; }
  wait_for "a picture once there is room for the swapchain" drawn
  sleep 0.5
  [ "$(pixel)" != 000000 ] || fail "the screen is black after the swapchain came back"

  tap /
  tap "glowing cube"
  grim "$dir/cube-asked.png"
  full 2
  tap -k Return
  sleep 0.6
  grep -q '^things: .*thing' "$dir/desk.log" || fail "no cube was made: $(plane)"
  grim "$dir/cube-full.png"
  told "the lamps and the things"
  room
  sleep 3.5
  grim "$dir/cube-room.png"
  [ "$(apart "$dir/cube-full.png" "$dir/cube-room.png")" -gt 2000 ] || fail "no cube once there is room"
  quit
}

checks card "$@" -- waits view hoard churn full_apps full_desk
