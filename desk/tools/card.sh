#!/usr/bin/env bash
# Apps that draw on the card, and a full card: a picture is shown only when the app has finished drawing it,
# cropped and flipped ones look as asked for, pictures leave nothing behind, and on a full card
# (OMAPLANE_CARD_FULL) the desk says so, goes on without what it has no room for, and takes it up again. The clients are ../host/tools/*.py.
#   tools/card.sh [OUT]
# shellcheck disable=SC2329  # the parts are run by name, by window.sh's checks
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
export PYTHONDONTWRITEBYTECODE=1
entries() { :; }
hostapp() { echo "python3 -I $here/../host/tools/$1"; }

start() { # arguments of the desk
  stop
  : >"$dir/desk.log"
  host_first
  build/desk --demo-sound --stats "${way[@]}" "$@" >"$dir/desk.log" 2>&1 &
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
part_waits() {
  start --app "$(hostapp late.py) late $dir/app.log"
  wait_for "the app did not get as far as waiting" said waiting
  sleep 0.3
  grim "$dir/waiting.png"
  [ "$(blue)" -gt 2000 ] || fail "the last finished picture is not shown"
  # also not by a frame of the desk's own while the app is waited for
  local before
  before=$(frames)
  wtype -s 120 n
  sleep 0.5
  [ "$(frames)" -gt "$before" ] || fail "no frame of the desk's own while an app is waited for"
  [ "$(red)" = 0 ] || fail "a half-drawn picture is shown"
  touch "$dir/app.log.go"
  wait_for "the app did not finish" said 'done'
  sleep 0.3
  [ "$(green)" -gt 2000 ] || fail "the finished picture is not shown"
  ! said FAILED || fail "$(grep FAILED "$dir/app.log")"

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
  local mode
  for mode in crop flip; do
    start --change app.shadows=0 --app "python3 $here/../host/tools/view.py $mode"
    for _ in $(seq 150); do
      [ "$(green) $(blue)" = "20000 0" ] && break
      sleep 0.1
    done
    [ "$(green) $(blue)" = "20000 0" ] || fail "$mode: $(green) green and $(blue) blue pixels, not 20000 and 0"
    grim "$dir/$mode.png"
    alive
  done
}

# ---- many pictures, then the app killed: nothing stays ----
rogue=
fds() { find "/proc/$desk/fd" -mindepth 1 | wc -l; }
fewest() { for _ in $(seq 10); do fds; sleep 0.03; done | sort -n | head -1; }
memory() { nvidia-smi -q -d PIDS | grep -A4 "Process ID *: $desk\$" | awk '/Used GPU Memory/ { print $5 }'; }
heard() { # line
  for _ in $(seq 300); do
    if grep -qx "$1" "$dir/churn.log" 2>/dev/null; then return 0; fi
    if grep -q FAILED "$dir/churn.log" 2>/dev/null || ! kill -0 "$rogue" 2>/dev/null; then break; fi
    sleep 0.1
  done
  fail "no '$1' from the client: $(tail -3 "$dir/churn.log" "$dir/app.log")"
  exit 1
}
part_churn() {
  trap 'kill $rogue 2>/dev/null || true; stop; kill $pointer 2>/dev/null || true' EXIT
  local socket start_fds warm_fds warm_mem
  start --app "env -u VK_INSTANCE_LAYERS vkcube --wsi wayland"
  wait_for "vkcube has no slab" bash -c "grep -q '^apps.* | ' '$dir/desk.log'"
  socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'omaplane-*' -printf '%f' -quit)
  [ -n "$socket" ] || { fail "no socket of ours"; exit 1; }
  sleep 0.5
  start_fds=$(fewest)
  env -u DISPLAY WAYLAND_DISPLAY="$socket" python3 -I "$here/../host/tools/rogue_card.py" churn "$dir/churn.log" >>"$dir/app.log" 2>&1 &
  rogue=$!
  heard warm
  warm_fds=$(fewest) warm_mem=$(memory)
  touch "$dir/churn.log.go"
  heard churned
  [ "$(fewest)" -le $((warm_fds + 2)) ] || fail "descriptors grow with pictures: $warm_fds, then $(fewest)"
  [ "$(memory)" -le $((warm_mem + 8)) ] || fail "card memory grows with pictures: $warm_mem, then $(memory) MiB"
  kill -9 "$rogue"
  wait "$rogue" 2>/dev/null || true
  rogue=
  sleep 0.7
  [ "$(fewest)" -le $((start_fds + 2)) ] || fail "descriptors stay after a kill: $start_fds, then $(fewest)"
  [ "$(slabs)" = 1 ] || fail "a slab of a dead app stays: $(last apps)"
  alive
}

# ---- a full card ----
full() { echo 0 >"$OMAPLANE_CARD_FULL"; }
room() { rm -f "$OMAPLANE_CARD_FULL"; }
told() { grep -q "desk: the graphics card is full: no room for $1" "$dir/desk.log" || fail "not said: no room for $1"; }
part_full() {
  export OMAPLANE_CARD_FULL=$dir/full
  full
  local status=0 a socket
  timeout 30 build/desk --demo-sound --stats >"$dir/start.log" 2>&1 || status=$?
  { [ "$status" = 3 ] && grep -q 'graphics card is full: the desk needs about [0-9]* MB' "$dir/start.log"; } ||
    fail "the start on a full card: exit $status, $(cat "$dir/start.log")"
  room
  start --change app.shadows=0 --app "env -u VK_INSTANCE_LAYERS vkcube --wsi wayland"
  states() { plane | grep -o 'slab\.[0-9]* [a-z]*' | awk '{ print $2 }' | xargs; }
  states_are() { [ "$(states)" = "$1" ]; }
  wait_for "vkcube" states_are "running"
  socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'omaplane-*' -printf '%f' -quit)
  full
  env -u DISPLAY -u VK_INSTANCE_LAYERS WAYLAND_DISPLAY="$socket" python3 "$here/../host/tools/view.py" card >"$dir/view.log" 2>&1 &
  local client=$!
  wait_for "a slab for an app that starts on a full card" states_are "running full"
  a=$(frames)
  sleep 1
  [ "$(frames)" -gt "$a" ] || fail "vkcube on the card stands still while the card is full"
  kill -0 "$client" 2>/dev/null || fail "the client was ended: $(cat "$dir/view.log")"
  # the view leans: drawn straight, without the kept picture it has no room for
  wtype -s 120 -k space
  await "a leaning view" state " tilt "
  sleep 0.5
  alive
  room
  wait_for "its picture once there is room" states_are "running running"
  told "an app's picture on the card"
  kill "$client" 2>/dev/null || true
  swaymsg -q kill
  close_them
  status=0
  wait "$desk" || status=$?
  [ "$status" = 0 ] || fail "the desk's exit: $status, $(tail -5 "$dir/desk.log")"
}

checks card "$@" -- waits view churn full
