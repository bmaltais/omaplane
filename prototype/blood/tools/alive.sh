#!/usr/bin/env bash
# The window in hidden sways, driven by injected keys and pointer. Eleven parts, each in its own sway, side by
# side:
#   looks    switched by their keys, each picture equal to the one drawn offscreen with the same keys; the
#            same switches repeated without the memory growing
#   pointer  a key pointed at, held and let go, a dial dragged and wheeled, meters while it plays, another
#            size, closed by the compositor
#   keys     Tab, Shift+Tab, arrows with and without Shift, a key held, Enter, Esc, M
#   view     Space, I, K, O, L, Ctrl+wheel, Esc, Ctrl+0, F, each at rest equal to its offscreen picture
#   hits     clicks, drags and pans with the view leaning and zoomed
#   board    B, then every kind of part of the board by pointer: click, drag, wheel, the text field
#   typing   every kind of part by keys: Tab, Enter, arrows, typing and editing in the field, B back; and the
#            memory steady over switching pages
#   turn     the right button and Ctrl+drag, E and R, settling, pans
#   turnhits clicks and dials while turned, leaning and zoomed; turning with reduced motion
#   turned   the board turned 30 degrees and leaning: a switch and a slider by pointer; in the text field
#            letters change nothing but the field
#   undo     looks and G, V, N, A, M undone and done again by the Rust's keys; nothing of this from the field
# Each part also checks that no frame is drawn once things have settled. Pictures, logs and results go to OUT.
#   tools/alive.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD
parts=(looks pointer keys view hits board typing turn turnhits turned undo)

if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-build/alive}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o build/pointer
  start=$SECONDS
  for p in "${parts[@]}"; do
    timeout 100 tools/headless.sh "$here/tools/alive.sh" --part "$p" "$out" >"$out/$p.out" 2>&1 &
    pids+=("$!")
  done
  bad=0
  for i in "${!parts[@]}"; do
    status=0
    wait "${pids[$i]}" || status=$?
    cat "$out/${parts[$i]}.out"
    [ "$status" = 0 ] || { echo "FAILED: part ${parts[$i]} exit $status"; bad=1; }
  done
  echo "alive: ${#parts[@]} parts in $((SECONDS - start)) s, pictures in $out"
  exit "$bad"
fi

part=$2 out=$3/$2
mkdir -p "$out"
failed=0
say() { echo "$part: $*"; }
fail() { say "FAILED: $*"; failed=1; }

frames() { grep -c '^frame' "$out/desk.log" || true; }
state() { grep '^state' "$out/desk.log" | tail -1; }
# until no new frame for 0.3 s (10 s at most)
settle() {
  local a b
  sleep 0.15
  a=$(frames)
  for _ in $(seq 100); do
    sleep 0.3
    b=$(frames)
    [ "$a" != "$b" ] || return 0
    a=$b
  done
  fail "never settled"
}
# presses keys one at a time (wtype's arguments) and waits until settled
press() { wtype -s 150 -d 30 "$@"; settle; }
# a command of the pointer's
point() { echo "$*" >&3; sleep 0.07; }
click() { point "to $1 $2"; point down; point up; settle; }
# what differs by more than 1 of 255 (or by more than $3), in pixels
apart() {
  magick "$1" "$2" -alpha off -compose difference -composite -separate -evaluate-sequence max -threshold "${3:-0.5%}" -format '%[fx:round(mean*w*h)]' info:
}
# the window is the picture drawn offscreen with these options; a frame may still be on its way on a busy
# machine, so the window is read again for up to 5 s
same() {
  local name=$1 d
  shift
  build/desk --demo-sound "$@" --shot "$out/$name-offscreen.png" >/dev/null
  for _ in $(seq 25); do
    grim "$out/$name.png"
    d=$(apart "$out/$name.png" "$out/$name-offscreen.png")
    [ "$d" != 0 ] || return 0
    sleep 0.2
  done
  fail "$name: $d pixels differ from offscreen $*"
}
# the state line holds this (waited for, up to 5 s)
has() {
  for _ in $(seq 25); do
    [[ "$(state) " != *" $1 "* ]] || return 0
    sleep 0.2
  done
  fail "expected '$1' in: $(state)"
}
# nothing is drawn when nothing moves
rest() {
  local a t
  settle
  a=$(frames) t=$(ticks)
  sleep "${1:-1}"
  [ "$a" = "$(frames)" ] || fail "frames at rest: $a -> $(frames)"
  [ $(($(ticks) - t)) -le 2 ] || fail "CPU at rest: $(($(ticks) - t)) ticks"
}
ticks() { awk '{ print $14 + $15 }' "/proc/$desk/stat"; }
rss() { awk '/^VmRSS/ { print $2 }' "/proc/$desk/status"; }
# where a thing is, with these view options
at() { local id=$1; shift; build/desk --demo-sound "$@" --where "$id"; }
# the pointer goes to a part of the board; or clicks it
over() { read -r x y <<<"$(at "$1" --view board)"; point "to $x $y"; }
tap() { over "$1"; point down; point up; settle; }
# sway itself presses the right button (3) of the pointer: `right press` and `right release`
right() { swaymsg -q seat seat0 cursor "$1" button3; sleep 0.07; }
rdrag() { point "to $1 $2"; right press; point "to $3 $4"; right release; settle; }
# the number after this word in the state line
value() { state | sed "s/.* $1 \([^ ]*\).*/\1/"; }

# the pictures are held against offscreen ones, which have no pointer (tools/pointer.sh checks the lying one)
build/desk --demo-sound --stats --change pointer.lies=0 >"$out/desk.log" 2>&1 &
desk=$!
pointer=
trap 'kill "$desk" $pointer 2>/dev/null || true' EXIT
for _ in $(seq 300); do grep -q '^frame' "$out/desk.log" && break; sleep 0.1; done
# a frame handed over is not yet a window on the screen: until sway shows it, it has no keyboard either, and on a
# busy machine the first keys went to nobody (and the first screenshot was black)
for _ in $(seq 300); do [ "$(grim -t ppm - | magick - -format '%[fx:mean>0]' info:)" = 1 ] && break; sleep 0.1; done
mkfifo "$out/pointer.fifo"
build/pointer <"$out/pointer.fifo" &
pointer=$!
exec 3>"$out/pointer.fifo"
rm "$out/pointer.fifo"
point "to 1500 900"
settle

case $part in
looks)
  grim "$out/start.png"
  # switching in the window leaves nothing behind: each picture is the one a fresh start with those keys draws
  pressed=
  for k in 4 g v 2 3 a n; do
    press "$k"
    pressed+="$k"
    same "keys-$pressed" --keys "$pressed"
  done
  press 1aaaaaaan
  [ "$(apart "$out/start.png" <(grim -))" = 0 ] || fail "back to the start by keys"
  # every look, each with every accent by day and by night, and both materials off and on
  cycle() {
    local set
    for set in 1 2 3 4; do wtype -s 150 -d 8 "${set}aaaaaaaanaaaaaaaangvgv"; done
    press 1
  }
  cycle
  m0=$(rss) f0=$(frames)
  cycle
  cycle
  m1=$(rss)
  say "switched $((2 * (4 * 22 + 1))) times more ($(($(frames) - f0)) frames): resident $m0 -> $m1 kB"
  [ $((m1 - m0)) -lt 2048 ] || fail "memory grows with switching"
  [ "$(apart "$out/start.png" <(grim -))" = 0 ] || fail "the repeats left something behind"
  rest 3
  ;;
pointer)
  rest
  read -r x y <<<"$(at desk.mute.0)"
  a=$(frames)
  point "to $x $y"
  settle
  n=$(($(frames) - a))
  say "a key pointed at rises in $n frames"
  [ "$n" -ge 3 ] && [ "$n" -le 20 ] || fail "pointed: $n frames"
  has "hover desk.mute.0"
  same pointed --hover desk.mute.0
  point "to $((x + 3)) $y"
  rest
  point down
  settle
  has "pressed desk.mute.0"
  same pressed --press desk.mute.0 --focus desk.mute.0
  # off the key it comes up again, back on it goes down
  point "to 1500 900"
  settle
  has "pressed none"
  point "to $x $y"
  settle
  has "pressed desk.mute.0"
  a=$(frames)
  point up
  settle
  say "let go, it settles in $(($(frames) - a)) frames"
  has "mute true,false,false,true"
  # interrupted: pressed and let go before it is down, then pointed away, it ends where it belongs
  point down
  point up
  point "to 1500 900"
  settle
  has "mute false,false,false,true"
  same interrupted --focus desk.mute.0
  # the second dial (Music, 45 %): take it on its right, carry it a quarter turn clockwise
  read -r x y <<<"$(at desk.dial.1)"
  point "to $((x + 18)) $y"
  point down
  point "to $((x + 13)) $((y + 12))"
  point "to $x $((y + 17))"
  point up
  point "to 1500 900"
  settle
  v=$(state | sed 's/.* volume [0-9]*,\([0-9]*\),.*/\1/')
  say "dial dragged from 45 to $v"
  [ "$v" -gt 70 ] && [ "$v" -le 80 ] || fail "drag: $v"
  point "to $x $y"
  point "wheel 3"
  point "wheel -1"
  settle
  has "volume 72,$((v + 2)),60,30"
  point "to 1500 900"
  rest
  # the meters move while it plays, and only then
  read -r x y <<<"$(at desk.key.1)"
  point "to $x $y"
  point down
  point up
  sleep 1
  a=$(frames)
  sleep 1
  n=$(($(frames) - a))
  say "playing: $n frames a second"
  [ "$n" -ge 10 ] && [ "$n" -le 40 ] || fail "meters: $n frames a second"
  point down
  point up
  point "to 1500 900"
  rest
  has "playing false"
  export SWAYSOCK
  SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
  a=$(frames)
  swaymsg -q output '*' resolution 1280x720
  sleep 0.5
  settle
  [ "$(frames)" -gt "$a" ] || fail "no frame at another size"
  grim "$out/resized.png"
  swaymsg -q '[app_id=omaplane]' kill
  status=0
  timeout 10 tail --pid="$desk" -f /dev/null || status="timeout"
  [ "$status" = timeout ] || { wait "$desk" || status=$?; }
  say "closed by the compositor: exit $status"
  [ "$status" = 0 ] || fail "close"
  ;;
keys)
  press -k Tab
  has "focus desk.dial.2"
  same tab --focus desk.dial.2
  press -M shift -k Tab -k Tab -m shift
  has "focus desk.dial.0"
  press -k Right
  has "volume 73,45,60,30"
  press -M shift -k Left -m shift
  has "volume 68,45,60,30"
  a=$(frames)
  press -P Right -s 1100 -p Right
  v=$(state | sed 's/.* volume \([0-9]*\),.*/\1/')
  say "an arrow held 1.1 s: $((v - 68)) steps"
  [ "$v" -ge 72 ] && [ "$v" -le 90 ] || fail "key repeat: 68 -> $v"
  rest
  for _ in 1 2 3 4 5 6 7; do wtype -s 100 -M shift -k Tab -m shift; done
  settle
  has "focus desk.mute.0"
  a=$(frames)
  press -k Return
  say "Enter mutes, moving for $(($(frames) - a)) frames"
  has "mute true,false,false,true"
  press -k Return
  has "mute false,false,false,true"
  press -k Tab -k Tab -k Tab -k Tab -k Tab
  has "focus desk.key.1"
  wtype -s 150 -k Return
  sleep 1
  has "playing true"
  press -k Return
  has "playing false"
  # reduced motion: a change is one picture
  press m
  has "reduced true"
  read -r x y <<<"$(at desk.mute.0)"
  a=$(frames)
  point "to $x $y"
  settle
  [ $(($(frames) - a)) = 1 ] || fail "reduced motion: $(($(frames) - a)) frames for pointing"
  press m
  press q
  timeout 5 tail --pid="$desk" -f /dev/null || fail "Q does not close"
  ;;
view)
  # about 38 frames; a busy machine can swallow one whole lean, so it has three tries. One that jumps fails them all
  for try in 1 2 3; do
    a=$(frames)
    press -k space
    a=$(($(frames) - a))
    say "Space leans in $a frames"
    has "tilt 32.0 zoom 0.92"
    [ "$a" -lt 10 ] || break
    [ "$try" = 3 ] || press -k space
  done
  [ "$a" -ge 10 ] || fail "the lean does not move"
  same leaning --tilt 32
  rest
  press -k space
  same straight
  press i
  press i
  same tilted --look 960,540,1 --tilt 10
  press -k Escape
  same escaped
  press o
  same zoomed-in --look 960,540,1.1
  # (one argument: wtype puts a space, which leans, between two)
  press ooo
  press lllll
  has "zoom 0.9090909"
  press o
  has "zoom 1.0"
  same zoom-home
  # at the window's middle: what is under the pointer stays put
  point "to 961 540"
  point "to 960 540"
  wtype -s 100 -M ctrl -s 600 -m ctrl &
  held=$!
  sleep 0.3
  point "wheel 2"
  wait "$held"
  settle
  has "zoom 1.21"
  press -M ctrl -k Left -m ctrl
  has "pan 20.0,0.0"
  press -k space
  press -M ctrl -k 0 -m ctrl
  has "tilt 0.0 zoom 1.0 pan 0.0,0.0"
  point "to 1500 900"
  same home
  press 3
  press -M ctrl -k 0 -m ctrl
  same home-look
  press f
  has "fullscreen false"
  press f
  has "fullscreen true"
  rest 2
  ;;
hits)
  # leaning: the pointer finds what is drawn there
  press -k space
  read -r x y <<<"$(at desk.mute.1 --tilt 32)"
  click "$x" "$y"
  has "mute false,true,false,true"
  click "$x" "$y"
  has "mute false,false,false,true"
  read -r x y <<<"$(at desk.dial.0 --tilt 32)"
  point "to $((x + 16)) $y"
  point down
  point "to $((x + 11)) $((y + 9))"
  point "to $x $((y + 13))"
  point up
  settle
  v=$(state | sed 's/.* volume \([0-9]*\),.*/\1/')
  say "leaning, a dial dragged from 72 to $v"
  [ "$v" -gt 90 ] || fail "drag while leaning: $v"
  press -k space
  for zoom in 0.5 1.5; do
    # from 1: seven notches of 1.1 out are 0.51, four in 1.46; the numbers the window has are asked back
    if [ "$zoom" = 0.5 ]; then press lllllll; else press -M ctrl -k 0 -m ctrl; press oooo; fi
    z=$(state | sed 's/.* zoom \([0-9.]*\) .*/\1/')
    read -r x y <<<"$(at desk.mute.2 --look 960,540,"$z")"
    before=$(state | sed 's/.* mute \([a-z,]*\) .*/\1/')
    click "$x" "$y"
    after=$(state | sed 's/.* mute \([a-z,]*\) .*/\1/')
    say "at zoom $z a click: mute $before -> $after"
    [ "$before" != "$after" ] || fail "no hit at zoom $z"
    point "to 1500 900"
    rest
  done
  # pan by the bare canvas: the desk follows the pointer, text on whole pixels
  press -M ctrl -k 0 -m ctrl
  grim "$out/unpanned.png"
  point "to 300 500"
  point down
  point "to 260 470"
  point "to 220 440"
  point up
  point "to 1500 900"
  settle
  has "pan 80.0,60.0"
  grim "$out/panned.png"
  # the level panel only: a pan also turns the raised one a little, as the viewer now stands elsewhere
  magick "$out/unpanned.png" -crop 560x100+680+662 +repage "$out/a.png"
  magick "$out/panned.png" -crop 560x100+600+602 +repage "$out/b.png"
  # raised things move a fraction of a pixel more than the face, so edges are resampled; a wrong place would
  # put ink on ground
  d=$(apart "$out/a.png" "$out/b.png" 40%)
  say "panned by 80,60: the desk is where the pointer took it, $d pixels clearly differ"
  [ "$d" -le 20 ] || fail "pan: $d pixels differ"
  read -r x y <<<"$(at desk.mute.0)"
  before=$(state | sed 's/.* mute \([a-z,]*\) .*/\1/')
  click $((x - 80)) $((y - 60))
  after=$(state | sed 's/.* mute \([a-z,]*\) .*/\1/')
  [ "$before" != "$after" ] || fail "no hit after panning"
  point "to 1500 900"
  rest
  ;;
board)
  press b
  has "view board"
  has "focus live.slider"
  same board --view board
  rest
  press -k space
  has "tilt 32.0 zoom 0.92"
  same board-leaning --view board --tilt 32
  press -k Escape
  # a key pointed at rises, goes down and stays down when let go
  a=$(frames)
  over live.key
  settle
  [ $(($(frames) - a)) -ge 3 ] || fail "pointed key does not move"
  has "hover live.key"
  same board-pointed --view board --hover live.key
  point down
  settle
  has "pressed live.key"
  point up
  settle
  has "key 1"
  has "focus live.key"
  tap live.primary
  has "focus live.primary"
  tap live.icon
  has "icon 1"
  # the switch slides
  over live.switch
  settle
  a=$(frames)
  point down
  point up
  settle
  say "the switch is thrown in $(($(frames) - a)) frames"
  [ $(($(frames) - a)) -ge 5 ] || fail "the thumb does not slide"
  has "switch 0"
  tap live.check
  has "check 0"
  tap live.radio.1
  has "radio 1"
  tap live.strip.2
  has "strip 2"
  tap live.badge
  has "chip 1"
  tap live.tab.1
  has "tab 1"
  tap live.list.2
  has "list 2"
  tap live.table.2
  has "table 2"
  tap menu.3
  has "menu 3"
  tap dialog.0
  has "focus dialog.0"
  tap name.dial
  has "role 8"
  # the slider's knob comes to the pointer and follows it; the meter, progress and readout follow the slider
  over live.slider
  point down
  point "to $((x + 20)) $y"
  settle
  has "pressed live.slider"
  point "to $((x + 300)) $((y + 40))"
  settle
  has "slider 100"
  # pressed beside the knob's middle, it keeps that distance
  point "to $x $y"
  point up
  settle
  has "slider 40"
  point "wheel 3"
  settle
  has "slider 43"
  over live.scroll
  point down
  point "to $((x + 60)) $y"
  point up
  has "scroll 100"
  point "to $x $y"
  point "wheel -1"
  has "scroll 95"
  # the dial: a quarter turn from its right
  over live.dial
  point "to $((x + 16)) $y"
  point down
  point "to $((x + 11)) $((y + 11))"
  point "to $x $((y + 16))"
  point up
  settle
  v=$(state | sed 's/.* dial \([0-9]*\) .*/\1/')
  say "board dial dragged from 65 to $v"
  [ "$v" -gt 90 ] || fail "dial: $v"
  point "wheel -2"
  settle
  has "dial $((v - 2))"
  # the field: a click puts the caret, a drag selects what it passes, and what is typed replaces it
  tap live.field
  has "focus live.field"
  wtype -s 150 -d 30 "Grace H"
  settle
  has "field [Grace H] caret 7"
  read -r x y <<<"$(at live.field --view board)"
  point "to $((x - 34)) $y"
  point down
  point up
  settle
  has "caret 0 anchor 0"
  point down
  point "to $((x + 60)) $y"
  point up
  settle
  s=$(state | sed 's/.* caret \([0-9]*\) anchor \([0-9]*\).*/\1 \2/')
  say "dragged across the field: caret and anchor $s"
  read -r caret anchor <<<"$s"
  [ "$anchor" = 0 ] && [ "$caret" = 7 ] || fail "drag does not select: $s"
  press x
  has "field [x]"
  has "caret 1 anchor 1"
  point "to 1500 900"
  rest 2
  ;;
typing)
  press b
  has "focus live.slider"
  press -k Right
  has "slider 41"
  press -M shift -k Left -m shift
  has "slider 36"
  press -k Tab
  has "focus live.dial"
  press -k Right
  press -k Up
  press -k Down
  has "dial 66"
  press -k Tab
  has "focus live.field"
  # letters go to the field, the page's keys among them
  wtype -s 150 -d 30 "bn q1"
  settle
  has "field [bn q1] caret 5 anchor 5"
  has "view board"
  press -k Left -k Left -k BackSpace
  has "field [bnq1] caret 2 anchor 2"
  press -k Delete
  has "field [bn1] caret 2 anchor 2"
  press -k Home -M shift -k Right -k Right -m shift
  has "caret 2 anchor 0"
  press -M ctrl -k x -m ctrl
  has "field [1] caret 0 anchor 0"
  press -k End
  press -M ctrl -k v -m ctrl
  press -M ctrl -k v -m ctrl
  has "field [1bnbn] caret 5 anchor 5"
  press -M ctrl -k a -m ctrl
  press -M ctrl -k c -m ctrl
  press "Ada é"
  has "field [Ada é] caret 6 anchor 6"
  press -k BackSpace -k BackSpace
  has "field [Ada] caret 3 anchor 3"
  # longer than the field shows, and than it takes
  press "0123456789012345678901234567890123456789012345"
  has "caret 40 anchor 40"
  press -M ctrl -k a -m ctrl
  press "Ada"
  press -k Tab
  has "focus live.badge"
  press -k Return
  has "chip 1"
  press -k Tab -k Tab
  has "focus live.tab.1"
  press -k Return
  has "tab 1"
  press -k Tab
  press -k Return
  has "list 0"
  press -k Tab -k Tab -k Tab -k Tab -k Tab
  has "focus live.table.2"
  press -k Return
  has "table 2"
  press -k Tab
  has "focus live.scroll"
  press -k Right
  has "scroll 35"
  press -k Tab
  press -k Return
  has "menu 0"
  press -k Tab -k Tab -k Tab -k Tab -k Tab
  has "focus dialog.1"
  press -k Return
  press -k Tab
  has "focus live.key"
  press -k Return
  has "key 1"
  press -k Tab
  has "focus live.primary"
  press -k Return
  press -k Tab
  press -k Return
  has "icon 1"
  press -k Tab
  press -k Return
  has "switch 0"
  press -k Tab
  press -k Return
  has "check 0"
  press -k Tab -k Tab
  press -k Return
  has "radio 1"
  press -k Tab
  press -k Return
  has "strip 0"
  press -M shift -k Tab -m shift
  has "focus live.radio.1"
  # the chosen survive a visit to the desk, where the keys are the desk's again
  press b
  has "view desk"
  has "focus desk.dial.1"
  same back-to-desk
  press b
  has "key 1"
  has "field [Ada] caret 3 anchor 3"
  # switching pages and looks on the board leaves nothing behind
  cycle() {
    for _ in 1 2 3 4; do wtype -s 150 -d 8 "bb1234ngvgvn1"; done
  }
  cycle
  settle
  m0=$(rss)
  cycle
  cycle
  settle
  m1=$(rss)
  say "board switched: resident $m0 -> $m1 kB"
  [ $((m1 - m0)) -lt 4096 ] || fail "memory grows on the board"
  rest 2
  ;;
turn)
  export SWAYSOCK
  SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
  point "to 1500 900"
  settle
  # sideways turns, up leans, both at once: 75 px left and 80 up are 30 degrees and 20
  rdrag 300 500 225 420
  has "tilt 20.0 zoom 1.0 pan 0.0,0.0 turn 30.0"
  point "to 1500 900"
  settle
  same dragged --look 960,540,1 --tilt 20 --turn 30
  # let go near a quarter turn it settles on it, further off it stays
  rdrag 500 900 355 900
  has "turn 90.0"
  rdrag 500 900 485 900
  has "turn 96.0"
  rdrag 500 900 508 900
  has "turn 90.0"
  # and near straight down it looks straight down
  rdrag 500 500 500 576
  has "tilt 0.0"
  point "to 1500 900"
  rest
  same quarter --turn 90
  # Ctrl and the left button do the same, and press nothing
  wtype -s 100 -M ctrl -s 1500 -m ctrl &
  held=$!
  sleep 0.3
  read -r x y <<<"$(at desk.mute.0 --turn 90)"
  click "$x" "$y"
  point "to 300 500"
  point down
  point "to 375 500"
  point up
  wait "$held"
  settle
  has "turn 60.0"
  has "mute false,false,false,true"
  has "pan 0.0,0.0"
  # E and R, 15 degrees or with Shift 5; there and back is the picture at rest
  press -M ctrl -k 0 -m ctrl
  has "turn 0.0"
  press r
  has "turn 15.0"
  press -M shift -k r -m shift
  has "turn 20.0"
  press e
  has "turn 5.0"
  press -M shift -k e -m shift
  has "turn 0.0"
  point "to 1500 900"
  settle
  same there-and-back
  a=$(frames)
  press -P r -s 1100 -p r
  v=$(value turn)
  say "R held 1.1 s: turned to $v in $(($(frames) - a)) frames"
  [ $((${v%.*} % 15)) = 0 ] && [ "${v%.*}" -ge 45 ] && [ "${v%.*}" -le 105 ] || fail "held R: $v"
  rest
  press -M ctrl -k 0 -m ctrl
  press rrrrrr
  has "turn 90.0"
  # turned, Ctrl and the arrows still move as seen: Left takes the desk 20 px left
  read -r x y <<<"$(at desk.mute.0 --turn 90)"
  press -M ctrl -k Left -m ctrl
  has "pan 0.0,-20.0"
  read -r x2 y2 <<<"$(at desk.mute.0 --turn 90 --look 960,520,1)"
  [ $((x - x2)) -ge 19 ] && [ $((x - x2)) -le 21 ] && [ $((y - y2)) -ge -1 ] && [ $((y - y2)) -le 1 ] || fail "Ctrl+Left turned: $x,$y -> $x2,$y2"
  point "to 1500 900"
  settle
  same panned-turned --turn 90 --look 960,520,1
  # and so does the ground dragged: the key goes with the pointer
  point "to 300 500"
  point down
  point "to 220 440"
  point up
  settle
  before=$(value mute)
  click $((x2 - 80)) $((y2 - 60))
  [ "$before" != "$(value mute)" ] || fail "turned, the dragged desk is not where the pointer took it"
  # last, since a menu on a key leaves the focus there
  # a right click is no drag: a few pixels turn nothing, on the ground and on a key; the menu opens there
  press -M ctrl -k 0 -m ctrl
  read -r x y <<<"$(at desk.mute.0)"
  for spot in "300 500" "$x $y"; do
    point "to $spot"
    [ "$spot" = "300 500" ] || has "hover desk.mute.0"
    settle
    right press
    point "to $((${spot% *} + 2)) $((${spot#* } + 1))"
    right release
    settle
    has "tilt 0.0 zoom 1.0 pan 0.0,0.0 turn 0.0"
    grep '^menu:' "$out/desk.log" | tail -1 | grep -q 'open true' || fail "a right click at $spot opened no menu"
    press -k Escape
    grep '^menu:' "$out/desk.log" | tail -1 | grep -q 'open false' || fail "Esc left the menu of $spot"
  done
  ;;
turnhits)
  # clicks, a dial dragged and wheeled, turned and leaning, and zoomed too
  for view in "30 0" "135 0" "135 3"; do
    read -r turn zooms <<<"$view"
    press -M ctrl -k 0 -m ctrl
    for _ in $(seq $((turn / 15))); do wtype -s 100 -k r; done
    settle
    press -k space
    for _ in $(seq "$zooms"); do press o; done
    has "turn $turn.0"
    z=$(value zoom)
    seen=(--look "960,540,$z" --tilt 32 --turn "$turn")
    read -r x y <<<"$(at desk.mute.1 "${seen[@]}")"
    before=$(value mute)
    click "$x" "$y"
    [ "$before" != "$(value mute)" ] || fail "turn $turn zoom $z: no hit on a key"
    # not the dial the key above mutes: a muted one sits lower, and its middle is elsewhere
    read -r x y <<<"$(at desk.dial.2 "${seen[@]}")"
    before=$(value volume | cut -d, -f3)
    point "to $((x + 16)) $y"
    point down
    point "to $((x + 11)) $((y + 11))"
    point "to $x $((y + 16))"
    point up
    settle
    v=$(value volume | cut -d, -f3)
    point "wheel -4"
    settle
    w=$(value volume | cut -d, -f3)
    say "turn $turn zoom $z: a dial dragged a quarter round from $before to $v, wheeled to $w"
    [ $((v - before)) -ge 20 ] && [ $((v - before)) -le 45 ] || fail "turn $turn: drag $before -> $v"
    [ $((v - w)) = 4 ] || fail "turn $turn: wheel $v -> $w"
    # back down for the next turn
    point "wheel -40"
    point "to 1500 900"
    rest
  done
  # reduced motion: there at once
  press m
  a=$(frames)
  press r
  [ $(($(frames) - a)) = 1 ] || fail "reduced motion: $(($(frames) - a)) frames to turn"
  has "turn 150.0"
  # a key held keeps its pace: not a jump for every repeat
  press -P r -s 1100 -p r
  v=$(value turn)
  say "reduced motion, R held 1.1 s from 150: turned to $v"
  # 165 at once, then three or four steps of 15 in the half second of repeating; -150 is 210
  case $v in -165.0 | -150.0 | -135.0) ;; *) fail "reduced motion, held R: $v" ;; esac
  press q
  timeout 5 tail --pid="$desk" -f /dev/null || fail "Q does not close"
  ;;
turned)
  seen=(--view board --tilt 32 --turn 30)
  press b
  press r
  press r
  press -k space
  has "tilt 32.0 zoom 0.92 pan 0.0,0.0 turn 30.0 view board"
  point "to 1500 900"
  settle
  same turned "${seen[@]}"
  read -r x y <<<"$(at live.switch "${seen[@]}")"
  click "$x" "$y"
  has "focus live.switch"
  has "switch 0"
  # the slider now runs down to the right. 20 units past its middle is clear of the knob (at 40), which comes
  # there (80) and then follows along
  read -r x y <<<"$(at live.slider "${seen[@]}")"
  click $((x + 16)) $((y + 8))
  has "focus live.slider"
  v=$(value slider)
  say "board turned and leaning: a click beside the slider's middle sets $v"
  [ "$v" -ge 75 ] && [ "$v" -le 87 ] || fail "turned slider: $v"
  point down
  point "to $((x + 260)) $((y + 126))"
  point up
  settle
  has "slider 100"
  point "to $((x + 16)) $((y + 8))"
  point down
  point "to $((x - 260)) $((y - 126))"
  point up
  settle
  has "slider 0"
  read -r x y <<<"$(at live.field "${seen[@]}")"
  click "$x" "$y"
  has "focus live.field"
  before=$(state | sed 's/ field .*//')
  press nera
  has "field [nera] caret 4 anchor 4"
  [ "$before" = "$(state | sed 's/ field .*//')" ] || fail "typing changed more than the field: $(state)"
  rest
  ;;
undo)
  grim "$out/start.png"
  back() { [ "$(apart "$out/start.png" <(grim -))" = 0 ] || fail "$1 does not give the start back"; }
  press 2
  has "look Keycaps"
  press -M ctrl -k z -m ctrl
  has "look Moulded"
  back "undoing a look"
  press -M ctrl -M shift -k z -m shift -m ctrl
  has "look Keycaps"
  press -M ctrl -k z -m ctrl
  press -M ctrl -k y -m ctrl
  has "look Keycaps"
  press z
  has "look Moulded"
  back "Z"
  # one key, one step
  press g
  press v
  press n
  press a
  press m
  has "reduced true look Moulded night true accent 1 glass false velvet true changed true"
  press zzzzz
  has "reduced false look Moulded night false accent 0 glass true velvet false changed false"
  back "undoing G, V, N, A and M"
  # another look puts the changed materials away, and undo brings them back
  press g
  press 3
  has "look Low night false accent 0 glass true velvet false changed false"
  press z
  has "look Moulded night false accent 0 glass false velvet false changed true"
  press z
  back "G under another look"
  # a setting with no key of its own, changed by an option: undone in the window
  same key-undone --change key.rest=10 --keys z
  # in the text field letters are letters, and Ctrl+Z leaves the settings alone
  press 2
  press b
  tap live.field
  press -M ctrl -k z -m ctrl
  press -M ctrl -k y -m ctrl
  press z
  has "field [z] caret 1 anchor 1"
  has "look Keycaps"
  press -k Tab
  # the last thing done to the plane was going to the board: that goes back first, then the look
  press -M ctrl -k z -m ctrl
  has "view desk"
  has "look Keycaps"
  press -M ctrl -k z -m ctrl
  has "look Moulded"
  rest
  ;;
esac
[ "$failed" = 0 ]
