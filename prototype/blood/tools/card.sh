#!/usr/bin/env bash
# Apps that draw on the card, on slabs, in hidden sways side by side:
#   late    an app that finishes its drawing late: the last finished picture stays and the desk goes on drawing,
#           then the new one shows and the old buffer is given back
#   never   a point that never comes: only that app stands still
#   rules   an app that breaks every rule of the protocol: refused, or only it ends; another goes on drawing
#   churn   1000 pictures, then an app killed in the middle: no descriptor and no card memory stays
#   greedy  eight apps that each hold nearly all one may: another still hands over its picture
#   view    a cropped and stretched picture (viewporter), from shared memory, from the card and from a card
#           buffer upside down: nothing of what was cut off shows, also leaning, in shadow and under a lamp
#   putback an app put back from filling the view: a commit it made before, still being drawn then, is not its
#           answer, so it keeps its place until the answer comes
#   OUT defaults to build/card.
#   tools/card.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD
parts=(late never rules churn greedy view putback)

if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-build/card}")
  rm -rf "$out"
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  start=$SECONDS
  pids=()
  # stopped from outside, the parts end too (each timeout passes the signal on, and headless.sh sweeps up)
  trap 'kill "${pids[@]}" 2>/dev/null || true' EXIT
  for p in "${parts[@]}"; do
    timeout 130 tools/headless.sh "$here/tools/card.sh" --part "$p" "$out" >"$out/$p.out" 2>&1 &
    pids+=("$!")
  done
  bad=0
  for i in "${!parts[@]}"; do
    status=0
    wait "${pids[$i]}" || status=$?
    cat "$out/${parts[$i]}.out"
    [ "$status" = 0 ] || { echo "FAILED: part ${parts[$i]} exit $status"; bad=1; }
  done
  echo "card: ${#parts[@]} parts in $((SECONDS - start)) s, pictures in $out"
  exit "$bad"
fi

part=$2 out=$3/$2
mkdir -p "$out/home"
export HOME=$out/home XDG_CONFIG_HOME=$out/home/.config XDG_CACHE_HOME=$3/cache
failed=0
say() { echo "$part: $*"; }
fail() { say "FAILED: $*"; failed=1; }
frames() { grep -c '^frame' "$out/desk.log" || true; }
apps() { grep '^apps' "$out/desk.log" | tail -1; }
until_() {
  local what=$1
  shift
  # a start beside all the other checks takes a while
  for _ in $(seq 200); do
    if "$@"; then return 0; fi
    sleep 0.1
  done
  fail "$what; $(apps); $(cat "$out/app.log" 2>/dev/null)"
  exit 1
}
# shellcheck disable=SC2329 # run by until_
said() { grep -q "$1" "$out/app.log" 2>/dev/null; }
# the share of the screen in one pure colour, in thousandths
colour() { grim -t ppm - | magick - -fill black +opaque "$1" -fill white -opaque "$1" -format '%[fx:round(mean*1000)]' info:; }
blue() { colour '#0000ff'; }
red() { colour '#ff0000'; }
green() { colour '#00ff00'; }

# the rogue client and the churn have their own start
case $part in rules | churn | greedy)
  # shellcheck source=card_rogue.sh
  source tools/card_rogue.sh
  # shellcheck disable=SC2317  # reached: card_rogue.sh returns
  exit "$failed"
  ;;
esac

if [ "$part" = view ]; then
  export PYTHONDONTWRITEBYTECODE=1
  # shellcheck disable=SC2329 # these are called through soon and gone
  {
  # pixels of the screen in one pure colour
  count() { grim -t ppm - | magick - -fill black +opaque "$1" -fill white -opaque "$1" -format '%[fx:round(mean*w*h)]' info:; }
  is() { [ "$(count '#00ff00')" = "$1" ] && [ "$(count '#0000ff')" = "$2" ]; }
  is_tinted() { [ "$(tint | cut -d' ' -f1)" = "$1" ]; }
  still() { is_tinted 20000 && sleep 0.4 && is_tinted 20000; }
  leans() { ! is_tinted 20000; }
  }
  # one run: the desk with the app's picture; prints nothing, leaves the desk running
  show() {
    local mode=$1 shadows=$2 log=$out/$1-$2.log
    shift 2
    build/desk --demo-sound --stats --change "app.shadows=$shadows" "$@" --app "python3 $here/../host/tools/view.py $mode" >"$log" 2>&1 &
    desk=$!
    trap 'kill "$desk" 2>/dev/null || true' EXIT
  }
  gone() {
    grep 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out/$1-$2.log" && fail "validation messages"
    kill "$desk"
    wait "$desk" 2>/dev/null || true
  }
  soon() {
    local last=$((SECONDS + 30))
    until "$@"; do
      ((SECONDS < last)) || return 1
      sleep 0.1
    done
  }
  tint() { grim -t ppm - | python3 -I "$here/tools/tint.py"; }
  # nothing casts a shadow on it: pure colours, counted
  for mode in crop card flip part; do
    green=20000 blue=0
    [ "$mode" != part ] || green=0 blue=1024
    show "$mode" 0
    soon is "$green" "$blue" || fail "$mode: $(count '#00ff00') green and $(count '#0000ff') blue pixels, not $green and $blue"
    grim "$out/$mode.png"
    gone "$mode" 0
    [ "$failed" = 0 ] && say "$mode: only the part asked for, at its size"
  done
  # under a lamp (the cube below the slab, standing still): the same pixels from shared memory, from the card
  # and from a card buffer that is upside down, lit and with nothing cut off in them
  slab() { grim -g '1184,501 200x100' "$1"; }
  apart() { magick compare -metric AE "$1" "$2" null: 2>&1 | cut -d' ' -f1; }
  for light in 0 100; do
    for mode in crop card flip; do
      show "$mode" 50 --reduced --do 'thing.start cube' --do 'app.move thing.1 1424 730' --change "cube.brightness=$light"
      soon still || fail "$mode, lamp $light %: never showed: $(tint)"
      sleep 0.3
      slab "$out/lamp-$light-$mode.png"
      [ "$mode" != flip ] || grim "$out/lamp-$light.png"
      read -r g _ b <<<"$(tint)"
      [ "$g" = 20000 ] && [ "$b" = 0 ] || fail "$mode, lamp $light %: $g green and $b blue pixels"
      gone "$mode" 50
      [ "$mode" = crop ] || [ "$(apart "$out/lamp-$light-crop.png" "$out/lamp-$light-$mode.png")" = 0 ] ||
        fail "$mode, lamp $light %: not the pixels the picture from shared memory has"
    done
  done
  [ "$(apart "$out/lamp-0-card.png" "$out/lamp-100-card.png")" != 0 ] || fail "the lamp does not light a picture from the card"
  [ "$failed" = 0 ] && say "lamp: from memory, the card and upside down the same pixels, lit"
  # in the desk's shadow (its slab lies beside the desk), straight and leaning: the same pixels are the picture's,
  # some of them darker, and still nothing of what was cut off
  for mode in crop card flip; do
    for shadows in 0 50; do
      show "$mode" "$shadows"
      # and stays: the view may still be on its way to the new slab
      soon still || fail "$mode, shadows $shadows %: never showed: $(tint)"
      straight=$(tint)
      # after the new keyboard has been taken in; then the movement to its end
      wtype -s 120 -k space
      soon leans || fail "$mode, shadows $shadows %: does not lean: $(tint)"
      sleep 0.8
      lean=$(tint)
      grim "$out/$mode-leaning-$shadows.png"
      gone "$mode" "$shadows"
      read -r sg ss sb <<<"$straight"
      read -r lg ls lb <<<"$lean"
      [ "$sg" = 20000 ] && [ "$sb" = 0 ] && [ "$lb" = 0 ] || fail "$mode, shadows $shadows %: straight $straight, leaning $lean"
      if [ "$shadows" = 0 ]; then
        flat=$lg
        [ "$ss" = 0 ] || fail "$mode: shaded with no shadows: $straight"
      else
        [ "$ss" -gt 500 ] && [ "$ls" -gt 500 ] || fail "$mode: no shadow on it: straight $straight, leaning $lean"
        # its edges are filtered when it leans: a pixel of them may fall either way
        ((lg > flat - 40 && lg < flat + 40)) || fail "$mode: leaning $lg pixels in shadow, $flat without"
      fi
    done
    [ "$failed" = 0 ] && say "$mode: cropped and scaled in the desk's shadow, straight ($straight) and leaning ($lean)"
  done
  exit "$failed"
fi

if [ "$part" = putback ]; then
  # its neighbour is in the way of the large size at its old place
  build/desk --demo-sound --stats --app "python3 -I $here/../host/tools/putback.py $out/app.log" \
    --app "python3 -I $here/../host/tools/view.py card" >"$out/desk.log" 2>&1 &
  desk=$!
  trap 'kill "$desk" 2>/dev/null || true' EXIT
  # size and place of the first slab
  slab() { apps | grep -o '| 1 [0-9]*x[0-9]* at [-0-9]*,[-0-9]*' | cut -d' ' -f3,5; }
  # shellcheck disable=SC2329 # run by until_
  is_slab() { [ "$(slab)" = "$1" ]; }
  until_ "both apps" bash -c "grep '^apps' '$out/desk.log' | tail -1 | grep -q '| 1 320x200.*| 2 '"
  was=$(slab)
  until_ "it did not get as far as being put back" said applied
  sleep 0.3
  grim "$out/waiting.png"
  [ "$(slab)" = "1888x1026 ${was#* }" ] || fail "moved by a commit made before the answer: $(slab), was $was"
  touch "$out/app.log.go"
  until_ "the app did not finish" said 'done'
  until_ "back at its place: $(slab), was $was" is_slab "$was"
  grep -q FAILED "$out/app.log" && fail "$(grep FAILED "$out/app.log")"
  grep 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out/desk.log" && fail "validation messages"
  [ "$failed" = 0 ] && say "a commit set aside is not the answer: it stays at $was until the answer"
  exit "$failed"
fi

build/desk --demo-sound --stats --app "python3 -I $here/../host/tools/late.py $part $out/app.log" >"$out/desk.log" 2>&1 &
desk=$!
trap 'kill "$desk" 2>/dev/null || true' EXIT
until_ "the app did not get as far as waiting" said waiting
sleep 0.3
grim "$out/waiting.png"
[ "$(blue)" -gt 10 ] || fail "the last finished picture is not shown"
[ "$(red)" = 0 ] || fail "a half-drawn picture is shown"
# the desk goes on drawing its own frames
before=$(frames)
wtype -s 120 n
sleep 0.7
[ "$(frames)" -gt "$before" ] || fail "no frame of the desk's own while an app is waited for"
[ "$(red)" = 0 ] || fail "a half-drawn picture is shown after a frame"
say "waiting: last picture stays, $(($(frames) - before)) frames of the desk's own"
case $part in
late)
  touch "$out/app.log.go"
  until_ "the app did not finish" said 'done'
  sleep 0.3
  grim "$out/done.png"
  [ "$(green)" -gt 10 ] || fail "the finished picture is not shown"
  [ "$(blue)" = 0 ] || fail "the old picture is still shown"
  say "the finished picture shows and the old buffer is given back"
  ;;
never)
  # killed in the middle of its wait
  app=$(pgrep -P "$desk" | head -1)
  kill -9 "$app"
  until_ "its slab stayed" bash -c "! grep '^apps' '$out/desk.log' | tail -1 | grep -q ' | '"
  say "a point that never comes held only its app; killed, its slab is gone"
  ;;
esac
grep -q 'FAILED' "$out/app.log" && fail "$(grep FAILED "$out/app.log")"
kill -0 "$desk" 2>/dev/null || fail "the desk ended: $(tail -3 "$out/desk.log")"
grep 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out/desk.log" && fail "validation messages"
[ "$failed" = 0 ] && say ok
exit "$failed"
