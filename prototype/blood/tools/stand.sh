#!/usr/bin/env bash
# The glowing cube on and beside apps' windows and on the console, in two hidden sways one after the other:
#   day    beside a window its shadow falls across the picture; dragged onto it, it rises smoothly and stays with
#          the grabbed point under the pointer; a moved window carries it, one Ctrl+Z each; a click beside it is
#          the app's and one on it is not; it is moved by its ring; leaning and turned the same; closing the
#          window lets it down. Then dragged onto the console: up onto the level panel and on up the leaning
#          one, its shadow on it, the dial and the key beside it working, and off again by its ring
#   night  the shadow on a picture kept on the card; its light on the window under it, no more than x1.3; a film
#          under it
# Pictures and logs go to OUT.
#   tools/stand.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD

if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-build/stand}")
  rm -rf "$out"
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  start=$SECONDS
  bad=0
  for part in day night; do
    timeout 300 tools/headless.sh "$here/tools/stand.sh" --part "$part" "$out" || { bad=1; echo "FAILED: part $part"; }
  done
  echo "stand: in $((SECONDS - start)) s, pictures in $out"
  exit "$bad"
fi

part=$2 out=$3 log=$3/$2.log
mkdir -p "$out/$part.home"
export HOME=$out/$part.home XDG_CONFIG_HOME=$out/$part.home/.config XDG_CACHE_HOME=$out/cache PYTHONDONTWRITEBYTECODE=1
failed=0
say() { echo "$part: $*"; }
fail() { say "FAILED: $*"; failed=1; }
desk=
mkfifo "$out/$part.fifo"
"$out/pointer" <"$out/$part.fifo" &
pointer=$!
exec 3>"$out/$part.fifo"
rm "$out/$part.fifo"
trap 'kill "$pointer" $desk 2>/dev/null || true' EXIT

point() { echo "$*" >&3; sleep 0.07; }
to() { point "to $1 $2"; }
click() { to "$1" "$2"; point down; point up; sleep 0.2; }
key() { wtype -s 150 -d 20 "$@"; sleep 0.2; }
undo() { key -M ctrl z -m ctrl; }
redo() { key -M ctrl -M shift z -m shift -m ctrl; }
last() { grep "^$1:" "$log" | tail -1; }
until_() { # what, command
  local what=$1
  shift
  for _ in $(seq 200); do
    if "$@"; then return 0; fi
    sleep 0.1
  done
  fail "$what; $(last things); $(last apps)"
  return 1
}
# what follows the word $2 for thing $1: at, edge, lift or seen
of() { last things | grep -o "thing\.$1 at [^|]*" | sed "s/.* $2 \([^ ]*\).*/\1/; s/\.0\b//g"; }
is_() { [ "$(of "$1" "$2")" = "$3" ]; }
# the window of slab $1: its left, top, width and height as seen straight
window() {
  last apps | grep -o "| $1 [0-9]*x[0-9]* at [^|]*" |
    awk '{ split($3, s, "x"); split($9, c, ","); printf "%d %d %d %d\n", c[1], c[2], s[1], s[2] }'
}
# shellcheck disable=SC2329 # this and the next are run through until_
shows() { grep -q "| $1 ${2}x${3} at " <(last apps); }
# shellcheck disable=SC2329
slab_at() { grep -q "| 1 480x320 at $1 " <(last apps); }
# pixels of the rectangle x y w h that are not the colour $5
not_of() {
  grim -t ppm - | magick - -crop "$3x$4+$1+$2" +repage -fill black +opaque "$5" -fill white -opaque "$5" \
    -format '%[fx:w*h-round(mean*w*h)]' info:
}
frames() { grep -c '^frame' "$log" || true; }
rests() {
  local a
  sleep 0.6
  a=$(frames)
  sleep 0.5
  [ "$(frames)" = "$a" ] || fail "$1: $(($(frames) - a)) frames in half a second while it should rest"
}
run() {
  # nothing of the run before: the cubes are kept now
  rm -f "${XDG_STATE_HOME:?}/omaplane/plane"
  build/desk --demo-sound --stats "$@" >"$log" 2>&1 &
  desk=$!
}
asker="python3 -I $here/tools/asker.py $out/$part.asker"
presses() { grep -c '^press' "$out/$part.asker" || true; }

# drags from x y by dx dy in n steps; after each, the lift of thing $6 and how far the pointer is from where it
# is seen are noted in $lifts and $offsets
drag() { # x y dx dy n thing
  local x y sx sy ox oy
  to "$1" "$2"
  point down
  IFS=, read -r ox oy <<<"$(of "$6" seen)"
  ox=$((ox - $1)) oy=$((oy - $2))
  lifts='' offsets=0
  for i in $(seq "$5"); do
    x=$(($1 + $3 * i / $5)) y=$(($2 + $4 * i / $5))
    to "$x" "$y"
    sleep 0.1
    lifts+=" $(of "$6" lift)"
    IFS=, read -r sx sy <<<"$(of "$6" seen)"
    for d in $((sx - x - ox)) $((sy - y - oy)); do
      [ "${d#-}" -le "$offsets" ] || offsets=${d#-}
    done
  done
  point up
  sleep 0.3
}

if [ "$part" = day ]; then
  run --change cube.brightness=0 --change cube.paused=1 --app "$asker" --do 'app.move slab.1 1520 400' \
    --do 'thing.start cube' --do 'app.move thing.2 1300 440'
  until_ "the window" shows 1 480 320 || exit 1
  until_ "beside it" is_ 2 at 1382,522
  sleep 0.5
  read -r wx wy ww wh <<<"$(window 1)"
  is_ 2 lift 0 || fail "beside the window it is not on the ground: $(last things)"
  n=$(not_of "$wx" "$wy" "$ww" "$wh" '#305070')
  [ "$n" -gt 1500 ] || fail "no shadow on the picture beside the cube: $n pixels"
  say "its shadow lies on $n pixels of the picture from memory"
  rests "paused beside a window"
  grim "$out/day-beside.png"

  # dragged onto the window by the ground beside it
  IFS=, read -r x y <<<"$(of 2 seen)"
  drag "$x" $((y + 68)) 220 0 20 2
  is_ 2 lift 10 || fail "not up on the window: $(last things)"
  between=$(tr ' ' '\n' <<<"$lifts" | grep -c '^[1-9]$' || true)
  [ "$between" -ge 1 ] || fail "it rose in one jump: $lifts"
  [ "$(tr ' ' '\n' <<<"$lifts" | sed '/^$/d' | sort -n -C && echo up)" = up ] || fail "not rising all the way: $lifts"
  # held by the ground: the middle, well over the held point, shifts a little by perspective
  [ "$offsets" -le 12 ] || fail "the grabbed point left the pointer by $offsets px"
  say "dragged on: lifts$lifts, the grabbed point within $offsets px"
  rests "resting on the window"
  grim "$out/day-on.png"
  on=$(of 2 at)

  # the window moved by its bar carries it: both one step
  drag $((wx + 200)) $((wy - 19)) 40 60 6 2
  until_ "the window moved" slab_at 1560,460
  moved="$((${on%,*} + 40)),$((${on#*,} + 60))"
  is_ 2 at "$moved" || fail "not carried: $(last things), was $on"
  to 960 900
  undo
  until_ "one Ctrl+Z puts the cube back" is_ 2 at "$on"
  until_ "and not the window" slab_at 1520,400
  undo
  until_ "another takes it off the window" is_ 2 at 1382,522
  is_ 2 lift 0 || fail "off, not on the ground: $(last things)"
  redo
  until_ "redo puts it on again" is_ 2 at "$on"
  is_ 2 lift 10 || fail "on again, not up: $(last things)"
  say "a moved window carries it; off, on and back with one key each"

  # beside it the app has the pointer, on it the cube has: between body and ring is beside
  IFS=, read -r x y <<<"$(of 2 seen)"
  n=$(presses)
  click $((x + 62)) "$y"
  [ "$(presses)" = $((n + 1)) ] || fail "a click beside the cube did not reach the app: $(cat "$out/$part.asker")"
  click "$x" "$y"
  [ "$(presses)" = $((n + 1)) ] || fail "a click on the cube reached the app"
  grep -q 'thing\.2 .* shape 1>1' <(last things) || fail "nor did the cube take it: $(last things)"
  say "a click beside it is the app's, one on it the cube's"

  # its ring shows while it is pointed at and moves it, and is still shown when the pointer has crossed to it
  click 960 900
  IFS=, read -r x y <<<"$(of 2 seen)"
  to "$x" "$y"
  to $((x + 62)) "$y"
  to $((x + 78)) $((y + 2))
  until_ "the hand on its ring" grep -q 'grab$' <(last pointer)
  grim "$out/day-ring.png"
  drag $((x + 78)) $((y + 2)) -260 0 13 2
  is_ 2 lift 0 || fail "dragged off by its ring, not down: $(last things)"
  [ "$offsets" -le 12 ] || fail "off by the ring: the grabbed point left the pointer by $offsets px"
  to 960 900
  undo
  until_ "Ctrl+Z puts it back on" is_ 2 at "$on"

  # leaning and turned: hit and dragged at its height there
  click 960 900
  key e
  key " "
  sleep 0.8
  IFS=, read -r x y <<<"$(of 2 seen)"
  to "$x" "$y"
  until_ "the lying hand on it" grep -q 'lying grab$' <(last pointer)
  grim "$out/day-lean.png"
  wtype -M shift -s 2500 -m shift &
  shift_=$!
  sleep 0.2
  drag "$x" "$y" -240 0 12 2
  wait "$shift_"
  is_ 2 lift 0 || fail "leaning, Shift-dragged off: $(last things)"
  [ "$offsets" -le 4 ] || fail "leaning: the grabbed point left the pointer by $offsets px (lifts$lifts)"
  say "leaning and turned: came down with the grabbed point within $offsets px, lifts$lifts"
  to 960 900
  undo
  until_ "back on" is_ 2 at "$on"
  key r
  key -k Escape
  sleep 0.8

  # closing the window lets it down where it is
  read -r wx wy ww wh <<<"$(window 1)"
  click $((wx + ww - 12)) $((wy - 19))
  until_ "the window closed" grep -q '^close' "$out/$part.asker"
  until_ "it comes down" is_ 2 lift 0
  is_ 2 at "$on" || fail "it moved when the window closed: $(last things)"
  say "the window closed, it stands on the ground where it was"

  # the console: it rises onto the level panel and higher up the leaning one, and the desk stays usable
  kill "$desk" && wait "$desk" 2>/dev/null || true
  grep -h 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$log" && fail "validation messages"
  log=$out/console.log
  run --change cube.brightness=0 --change cube.paused=1 --do 'thing.start cube' --do 'app.move thing.1 1368 638'
  until_ "a cube beside the console" is_ 1 at 1450,720 || exit 1
  to 100 100
  sleep 0.6
  grim "$out/console-before.png"
  IFS=, read -r x y <<<"$(of 1 seen)"
  drag "$x" $((y + 68)) -490 0 20 1
  is_ 1 lift 10 || fail "not up on the console's level panel: $(last things)"
  [ "$(tr ' ' '\n' <<<"$lifts" | grep -c '^[1-9]$')" -ge 1 ] || fail "it rose onto the console in one jump: $lifts"
  # a long drag: the middle, high over the held point, is seen farther out or in by perspective
  [ "$offsets" -le 22 ] || fail "onto the console: the grabbed point left the pointer by $offsets px"
  IFS=, read -r x y <<<"$(of 1 seen)"
  # by its ring at the side: in front it goes past the console's edge, where it is cut and takes no pointer
  drag $((x + 78)) "$y" 0 -170 17 1
  high=$(of 1 lift)
  [ "${high%.*}" -ge 40 ] || fail "not up on the leaning panel: $(last things)"
  [ "$(tr ' ' '\n' <<<"$lifts" | sed '/^$/d' | sort -n -C && echo up)" = up ] || fail "up the leaning panel not rising all the way: $lifts"
  say "onto the console: lift 10 on the level panel, $high up the leaning one"
  IFS=, read -r x y <<<"$(of 1 seen)"
  to 100 100
  sleep 0.6
  grim "$out/console-on.png"
  # what on the console is darker than it was, outside the cube's own place
  hide="rectangle $((x - 90)),$((y - 90)) $((x + 90)),$((y + 90))"
  n=$(magick \( "$out/console-before.png" -draw "$hide" -crop 600x440+660+330 +repage \) \
    \( "$out/console-on.png" -draw "$hide" -crop 600x440+660+330 +repage \) \
    -fx 'u.intensity - v.intensity > 0.04 ? 1 : 0' -format '%[fx:round(mean*w*h)]' info:)
  [ "$n" -gt 800 ] || fail "no shadow on the console: $n pixels"
  say "its shadow lies on $n pixels of the console"

  # the controls beside it are still the desk's
  click 741 678
  until_ "the mute key beside it" grep -q 'mute true,' <(last state)
  to 734 409
  point wheel -3
  sleep 0.4
  v=$(last state | sed 's/.* volume \([0-9]*\),.*/\1/')
  to 734 409
  point wheel -3
  sleep 0.4
  [ "$(last state | sed 's/.* volume \([0-9]*\),.*/\1/')" != "$v" ] || fail "the dial beside it does not turn: $(last state)"
  is_ 1 lift "$high" || fail "the controls moved the cube: $(last things)"

  # its ring shows there and moves it off again
  IFS=, read -r x y <<<"$(of 1 seen)"
  to "$x" "$y"
  to $((x + 62)) "$y"
  to $((x + 80)) $((y + 4))
  until_ "the hand on its ring on the console" grep -q 'grab$' <(last pointer)
  grim "$out/console-ring.png"
  drag $((x + 80)) $((y + 4)) 460 230 20 1
  is_ 1 lift 0 || fail "dragged off the console by its ring, not down: $(last things)"
  say "moved off the console by its ring, down again"
else
  # three windows: a picture on the card with a cube beside it, one under a cube, a film under a cube
  run --night --change cube.paused=1 --app "python3 -I $here/../host/tools/view.py card" --app "$asker" \
    --app "python3 -I $here/tools/flat.py 200 200 $out/flat" \
    --do 'app.move slab.2 4000 0' --do 'app.move slab.3 -4000 0' --do 'app.move slab.1 1300 -230' \
    --do 'app.move slab.2 1300 330' --do 'app.move slab.3 20 -260' \
    --do 'thing.start cube' --do 'app.move thing.4 1098 -372' --do 'thing.start cube' --do 'app.move thing.5 1338 358' \
    --do 'thing.start cube' --do 'app.move thing.6 38 -242' --do 'view.set 960 240'
  for w in '1 200 100' '2 480 320' '3 200 200'; do
    # shellcheck disable=SC2086 # three words
    until_ "window $w" shows $w || exit 1
  done
  sleep 0.8
  read -r wx wy ww wh <<<"$(window 1)"
  is_ 4 lift 0 || fail "the first cube is not beside the card's window: $(last things)"
  n=$(not_of "$wx" "$wy" "$ww" "$wh" '#00ff00')
  [ "$n" -gt 500 ] || fail "no shadow on the picture on the card: $n pixels"
  say "a shadow lies on $n pixels of the picture on the card"

  is_ 5 lift 10 || fail "the second cube is not on the window: $(last things)"
  read -r wx wy ww wh <<<"$(window 2)"
  IFS=, read -r x y <<<"$(of 5 seen)"
  # the pointer off all of them
  to 960 900
  grim "$out/night.png"
  # how many times as bright as the app drew it, in linear light: the most lit part, outside the cube's own glow
  most=$(magick "$out/night.png" -fill '#305070' -draw "rectangle $((x - 115)),$((y - 115)) $((x + 115)),$((y + 115))" \
    -crop "${ww}x$wh+$wx+$wy" +repage -colorspace RGB -format '%[fx:maxima.b/pow((112/255+0.055)/1.055,2.4)]' info:)
  awk -v m="$most" 'BEGIN { exit !(m > 1.05 && m < 1.33) }' || fail "the light on the picture: x$most"
  say "its light on the picture under it: at most x$most"
  key " "
  sleep 0.8
  grim "$out/night-lean.png"
  key -k Escape
  sleep 0.8

  # a film under a running cube
  IFS=, read -r x y <<<"$(of 6 seen)"
  to "$x" "$y"
  is_ 6 lift 10 || fail "the third cube is not on the film: $(last things)"
  key p
  until_ "it runs" grep -q 'thing\.6 running' <(last plane)
  film=$(pgrep -P "$desk" -f flat.py)
  start=$(date +%s%N)
  kill -USR2 "$film"
  until_ "the film ended" test -s "$out/flat.frames"
  ms=$((($(date +%s%N) - start) / 1000000))
  # 300 frames: 5 s at 60 a second; the machine is shared, so only far off fails
  [ "$ms" -lt 10000 ] || fail "the film under the cube: 300 frames in $ms ms"
  say "a film under the cube: $((300000 / ms)) pictures a second"
fi

kill -0 "$desk" 2>/dev/null || fail "the desk ended: $(tail -3 "$log")"
grep -h 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$log" && fail "validation messages"
[ "$failed" = 0 ] && say "all passed"
exit "$failed"
