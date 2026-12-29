#!/usr/bin/env bash
# Apps on slabs, in hidden sways, driven by injected keys and pointer. Parts side by side:
#   term      a terminal (foot): typing, keys back and forth, clicks and drags on the right cell straight,
#             leaning, at two zooms and turned, right and Ctrl drags, the wheel, moving and resizing by the
#             rim, the app ending, rest
#   keys      a terminal beside the desk and the board: each letter goes to one place only (the terminal, the
#             board's text field, the desk, the terminal again), undo of a look while a terminal is open, the
#             board without the slab, coming back to desk and slab, a slab pointed at
#   pictures  an app of random pixels and a menu past its edge (tools/pattern.py): each of its pixels on the
#             screen, clients that break the rules, memory over 1000 of its frames, rest, the window closed
#   shade-N   "Shadows on apps" at N %: the shadow on a white picture against the shadow on the slab's own top
#             at the same pixels (tools/shade.py), and nothing changed outside it; at the default, 50, also
#             leaning 20 degrees, turned 30 and at night
# Pictures, logs and results go to OUT.
#   tools/slab.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD
parts=(term keys pictures shade-50 shade-100 shade-0)

if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-build/slab}")
  rm -rf "$out"
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  start=$SECONDS
  for p in "${parts[@]}"; do
    timeout 90 tools/headless.sh "$here/tools/slab.sh" --part "$p" "$out" >"$out/$p.out" 2>&1 &
    pids+=("$!")
  done
  bad=0
  for i in "${!parts[@]}"; do
    status=0
    wait "${pids[$i]}" || status=$?
    cat "$out/${parts[$i]}.out"
    [ "$status" = 0 ] || { echo "FAILED: part ${parts[$i]} exit $status"; bad=1; }
  done
  echo "slab: ${#parts[@]} parts in $((SECONDS - start)) s, pictures in $out"
  exit "$bad"
fi

part=$2 top=$3 out=$3/$2
mkdir -p "$out/home"
export HOME=$out/home XDG_CONFIG_HOME=$out/home/.config XDG_CACHE_HOME=$top/cache
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK
failed=0
say() { echo "$part: $*"; }
fail() { say "FAILED: $*"; failed=1; }

frames() { grep -c '^frame' "$out/desk.log" || true; }
state() { grep '^state' "$out/desk.log" | tail -1; }
apps() { grep '^apps' "$out/desk.log" | tail -1; }
# until no new frame for 0.3 s (30 s at most)
settle() {
  local a b
  sleep 0.1
  a=$(frames)
  for _ in $(seq 100); do
    sleep 0.3
    b=$(frames)
    [ "$a" != "$b" ] || return 0
    a=$b
  done
  fail "never settled"
}
# until this command holds (30 s at most: the machine is shared); the text is what was waited for
until_() {
  local what=$1
  shift
  for _ in $(seq 300); do
    if "$@"; then return 0; fi
    sleep 0.1
  done
  fail "$what; state: $(state) / $(apps)"
}
line_has() { [[ "$($1) " == *"$2"* ]]; }
# wtype's arguments, after the new keyboard has been taken in
press() { wtype -s 120 -d 15 "$@"; settle; }
point() { echo "$*" >&3; sleep 0.05; }
# the screen point of a point of window $win
seen() { python3 -I "$here/tools/seen.py" "$(apps)" "$win" "$1" "$2"; }
click_at() { point "to $1 $2"; point down; point up; settle; }
drag() { point "to $1 $2"; point down; point "to $((($1 + $3) / 2)) $((($2 + $4) / 2))"; point "to $3 $4"; point up; settle; }
apart() {
  magick "$1" "$2" -alpha off -compose difference -composite -separate -evaluate-sequence max -threshold 0 -format '%[fx:round(mean*w*h)]' info:
}
rss() { awk '/^VmRSS/ { print $2 }' "/proc/$desk/status"; }
rest() {
  local a t
  settle
  a=$(frames) t=$(awk '{ print $14 + $15 }' "/proc/$desk/stat")
  sleep "$1"
  [ "$a" = "$(frames)" ] || fail "frames at rest: $a -> $(frames)"
  [ $(($(awk '{ print $14 + $15 }' "/proc/$desk/stat") - t)) -le 2 ] || fail "processor time at rest"
}

# what the terminal has been sent since the last call of expect or forget (tools/termlog.py), as printable text
mark=0
got() {
  python3 -I -c 'import sys; print(repr(open(sys.argv[1], "rb").read()[int(sys.argv[2]):])[2:-1])' "$out/term.log" "$mark"
}
forget() { mark=$(stat -c %s "$out/term.log"); }
expect() {
  sleep 0.2
  [ "$(got)" = "$1" ] || fail "$2: the terminal got '$(got)', expected '$1'"
  forget
}

options=()
case $part in
keys) options=(--view board) ;;&
term | keys) app="foot -o csd.preferred=none -o pad=0x0 -o resize-by-cells=no -o font=monospace:size=12 -o scrollback.multiplier=1 -W 60x20 bash --norc" ;;
pictures)
  app="python3 -I $here/tools/pattern.py $out/pattern"
  options=(--change app.shadows=0)
  ;;
shade-*)
  app="python3 -I $here/tools/flat.py 700 480 $out/flat"
  [ "$part" = shade-50 ] || options=(--change "app.shadows=${part#shade-}")
  ;;
esac
build/desk --demo-sound --stats --times "${options[@]}" --app "$app" >"$out/desk.log" 2>&1 &
desk=$!
pointer=
trap 'kill "$desk" $pointer 2>/dev/null || true' EXIT
mkfifo "$out/pointer.fifo"
"$top/pointer" <"$out/pointer.fifo" &
pointer=$!
exec 3>"$out/pointer.fifo"
rm "$out/pointer.fifo"
until_ "no app window" line_has apps " | "
win=$(apps | sed 's/^apps: keys [0-9]* | \([0-9]*\) .*/\1/')
size=$(apps | sed "s/.*| $win \([0-9x]*\) at.*/\1/")
w=${size%x*} h=${size#*x}
point "to 100 1000"
settle

case $part in
shade-*)
  flat_app=$(pgrep -P "$desk")
  swap() {
    local a
    a=$(frames)
    kill -USR1 "$flat_app"
    until_ "the app's other picture" bash -c "[ \$(grep -c '^frame' '$out/desk.log') -gt $a ]"
    settle
  }
  # name of the view, tolerance of 255
  shade() {
    grim "$out/$1-slab.png"
    swap
    grim "$out/$1-white.png"
    say "$1: $(python3 -I "$here/tools/shade.py" "$(apps)" "$win" "$out/$1-slab.png" "$out/$1-white.png" "${part#shade-}" "$2" ||
      echo ' WRONG')" | tee "$out/$1.said"
    ! grep -q WRONG "$out/$1.said" || fail "$1: the app's shadow is not the slab's"
    swap
  }
  shade straight 3
  if [ "$part" = shade-50 ]; then
    press iiii
    line_has state " tilt 20.0 " || fail "not leaning: $(state)"
    shade leaning 3
    press -M ctrl 0 -m ctrl
    press rr
    line_has state " turn 30" || fail "not turned: $(state)"
    shade turned 3
    press -M ctrl 0 -m ctrl
    press n
    line_has state " night true " || fail "not night: $(state)"
    shade night 4
  fi
  ;;
term)
  grim "$out/appeared.png"
  read -r x y <<<"$(seen $((w / 2)) $((h / 2)))"
  click_at "$x" "$y"
  until_ "a click on the slab gives the keys" line_has apps "keys $win "
  press "echo hello >$out/hello.txt" -k Return
  until_ "echo hello" grep -qx hello "$out/hello.txt"
  grim "$out/hello.png"
  press "clear; exec python3 -I $here/tools/termlog.py $out/term.log" -k Return
  until_ "the logger" test -f "$out/term.log"
  settle
  press q -k Escape -k Tab -k space -M ctrl c -m ctrl
  expect 'q\x1b\t \x03' "every key, once each, to the app"

  cw=$((w / 60)) ch=$((h / 20))
  # the screen point of the middle of a cell, counted from 0
  cell() { seen $(($1 * cw + cw / 2)) $(($2 * ch + ch / 2)); }
  # a click on one cell and a drag to another: the terminal is told the cells (counted from 1)
  hits() {
    local x y u v
    read -r x y <<<"$(cell 41 13)"
    click_at "$x" "$y"
    until_ "$1: keys" line_has apps "keys $win "
    expect '\x1b[<0;42;14M\x1b[<0;42;14m' "$1: a click"
    read -r x y <<<"$(cell 5 3)"
    read -r u v <<<"$(cell 30 9)"
    point "to $x $y"
    point down
    point "to $u $v"
    point up
    settle
    [[ "$(got)" == '\x1b[<0;6;4M'*'\x1b[<32;31;10M\x1b[<0;31;10m' ]] || fail "$1: a drag: '$(got)'"
    forget
  }
  # with the keys back on the desk, these keys change the view
  look() {
    press -M ctrl -k Escape -m ctrl
    until_ "Ctrl+Esc takes the keys back" line_has apps "keys 0 "
    press -M ctrl 0 -m ctrl
    [ -z "$1" ] || press "$1"
    forget
  }
  hits straight
  look iiii
  line_has state " tilt 20.0 " || fail "not leaning: $(state)"
  grim "$out/leaning.png"
  hits "leaning 20"
  look llll
  hits "zoom 0.68"
  look oooo
  hits "zoom 1.46"
  look rr
  line_has state " turn 30" || fail "not turned: $(state)"
  grim "$out/turned.png"
  hits "turned 30"
  look ""

  # a right drag that starts on the app is the app's; with Ctrl it turns the view there
  # sway itself presses the right button (3) of the pointer
  right() { swaymsg -q seat seat0 cursor "$1" button3; sleep 0.07; }
  read -r x y <<<"$(cell 5 3)"
  read -r u v <<<"$(cell 30 9)"
  point "to $x $y"
  right press
  point "to $u $v"
  right release
  settle
  [[ "$(got)" == '\x1b[<2;6;4M'*'\x1b[<2;31;10m' ]] || fail "a right drag: '$(got)'"
  line_has state " turn 0.0" || fail "a right drag on the app turned the view: $(state)"
  forget
  wtype -s 100 -M ctrl -s 900 -m ctrl &
  held=$!
  sleep 0.4
  point "to $x $y"
  point down
  point "to $u $v"
  point up
  wait "$held"
  settle
  line_has state " turn 0.0" && fail "Ctrl and drag on the app did not turn the view"
  expect '' "Ctrl and drag"
  press -M ctrl -k Escape -m ctrl
  press -M ctrl 0 -m ctrl

  # the wheel scrolls the app; with Ctrl it zooms
  read -r x y <<<"$(cell 10 5)"
  click_at "$x" "$y"
  forget
  point "wheel -1"
  expect '\x1b[<65;11;6M' "the wheel down"
  point "wheel 1"
  expect '\x1b[<64;11;6M' "the wheel up"
  wtype -s 100 -M ctrl -s 900 -m ctrl &
  held=$!
  sleep 0.5
  point "wheel 1"
  wait "$held"
  settle
  line_has state " zoom 1.1 " || fail "Ctrl+wheel did not zoom: $(state)"
  expect '' "Ctrl+wheel"
  press -M ctrl -k Escape -m ctrl
  press -M ctrl 0 -m ctrl

  # a click on the ground takes the keys back; Tab reaches the slab and Enter goes in
  click_at "$x" "$y"
  until_ "keys" line_has apps "keys $win "
  forget
  click_at 100 1000
  until_ "a click on the ground takes the keys" line_has apps "keys 0 "
  press n
  line_has state " night true " || fail "the desk did not get its key: $(state)"
  press n -k Tab
  line_has state "focus slab.$win " && fail "Tab did not leave the slab"
  press -M shift -k Tab -m shift -k Return
  until_ "Enter goes into the slab" line_has apps "keys $win "
  expect '' "keys that were the desk's"

  # moved by its rim, resized by a corner
  place() { apps | sed "s/.*| $win [0-9x]* at \(-*[0-9]*,-*[0-9]*\) .*/\1/"; }
  before=$(place)
  read -r x y <<<"$(seen $((w / 2)) -8)"
  drag "$x" "$y" $((x + 60)) $((y + 40))
  [ "$(place)" = "$((${before%,*} + 60)),$((${before#*,} + 40))" ] || fail "move: $before -> $(place)"
  read -r x y <<<"$(seen $((w + 8)) $((h + 8)))"
  drag "$x" "$y" $((x + 100)) $((y + 40))
  until_ "resize to $((w + 100))x$((h + 40))" line_has apps "| $win $((w + 100))x$((h + 40)) "
  settle
  grim "$out/resized.png"
  rest 5
  say "$(grep '^app frame' "$out/desk.log" | tail -1)"
  press -M ctrl d -m ctrl
  until_ "an app that ends takes its slab" line_has apps "keys 0 "
  settle
  line_has apps " | " && fail "the slab stayed: $(apps)"
  ;;
keys)
  has() { line_has state " $1 " || fail "$2: $(state)"; }
  pan() { state | sed 's/.* pan \([^ ]*\) .*/\1/'; }
  has "view board" "not started on the board"
  # the app got its slab while the desk was not shown, and it lies beside it
  [ "$(apps | sed "s/.* at \(-*[0-9]*\),.*/\1/")" -gt 1200 ] || fail "the slab is on the desk: $(apps)"
  press b
  has "view desk" "B"
  home=$(pan)
  [ "$home" != "0.0,0.0" ] || fail "the desk's page does not look at the slab"
  grim "$out/desk.png"
  read -r x y <<<"$(seen $((w / 2)) $((h / 2)))"
  point "to $x $y"
  until_ "the slab is pointed at by its name" line_has state " hover slab.$win "
  click_at "$x" "$y"
  until_ "a click on the slab gives the keys" line_has apps "keys $win "
  has "focus slab.$win" "the slab is not focused"
  press "clear; exec python3 -I $here/tools/termlog.py $out/term.log" -k Return
  until_ "the logger" test -f "$out/term.log"
  settle
  # letters that are keys of the desk too
  press nbqg
  expect nbqg "the terminal has the keys"
  has "night false" "the desk heard the terminal's n"
  has "view desk" "the desk heard the terminal's b"
  press -M ctrl -k Escape -m ctrl
  until_ "Ctrl+Esc takes the keys back" line_has apps "keys 0 "
  point "to 100 1000"
  press b
  has "view board" "B with the keys back"
  grim "$out/board.png"
  "$here/build/desk" --demo-sound --view board --shot "$out/board-alone.png" >/dev/null
  [ "$(apart "$out/board.png" "$out/board-alone.png")" = 0 ] || fail "the board's page is not as without apps"
  read -r x y <<<"$("$here/build/desk" --demo-sound --view board --where live.field)"
  click_at "$x" "$y"
  has "focus live.field" "a click on the text field"
  press -M ctrl a -m ctrl
  press nbq
  has "field [nbq]" "the field did not get its letters"
  has "night false" "the board heard the field's n"
  has "view board" "the board heard the field's b"
  expect '' "letters of the field"
  press -k Tab
  press b
  has "view desk" "B after the field"
  has "focus desk.dial.1" "the desk's first focus"
  [ "$(pan)" = "$home" ] || fail "back on the desk the slab is not in view: pan $(pan), was $home"
  press n
  has "night true" "the desk did not get its key"
  has "field [nbq]" "the field heard the desk's n"
  press n
  look=$(state | sed 's/.* look \(.*\) night .*/\1/')
  press 2
  line_has state " look $look " && fail "no other look: $(state)"
  press z
  has "look $look" "Z with a terminal open"
  press 3
  press -M ctrl z -m ctrl
  has "look $look" "Ctrl+Z with a terminal open"
  expect '' "keys of the desk"
  read -r x y <<<"$(seen $((w / 2)) $((h / 2)))"
  click_at "$x" "$y"
  until_ "the keys again" line_has apps "keys $win "
  # the terminal was told of the click
  forget
  press nz -M ctrl z -m ctrl
  expect 'nz\x1a' "typing after a visit to the board, Ctrl+Z included"
  has "night false" "the desk heard the terminal's n again"
  has "look $look" "the terminal's Ctrl+Z undid a look"
  grim "$out/again.png"
  press -M ctrl -k Escape -m ctrl
  press -M ctrl -k Left -m ctrl
  [ "$(pan)" != "$home" ] || fail "Ctrl+Left did not pan"
  press -M ctrl 0 -m ctrl
  [ "$(pan)" = "$home" ] || fail "Ctrl+0: pan $(pan), was $home"
  point "to 100 1000"
  rest 3
  ;;
pictures)
  until_ "the menu" line_has apps " menus 1 "
  settle
  grim "$out/rest.png"
  read -r x y <<<"$(seen 0 0)"
  magick -size 320x200 -depth 8 "rgb:$out/pattern.window" "$out/window.png"
  magick -size 90x120 -depth 8 "rgb:$out/pattern.menu" "$out/menu.png"
  # the window where the menu does not cover it, and the menu, past the window and the slab
  d=$(apart <(magick "$out/window.png" -crop 290x200+0+0 +repage png:-) <(magick "$out/rest.png" -crop "290x200+$x+$y" +repage png:-))
  [ "$d" = 0 ] || fail "$d pixels of the window are not the app's"
  read -r mx my <<<"$(seen $((320 - 30)) 20)"
  d=$(apart "$out/menu.png" <(magick "$out/rest.png" -crop "90x120+$mx+$my" +repage png:-))
  [ "$d" = 0 ] || fail "$d pixels of the menu are not the app's"

  socket=$(sed -n 's/^socket //p' "$out/desk.log")
  for case in stride huge shrunk-pool loop wrong-object garbage destroyed-buffer; do
    OMAPLANE_SOCKET=$socket timeout 8 python3 -I "$here/../host/tools/rogue.py" "$case" >>"$out/rogue.log" 2>&1 ||
      fail "rogue $case: $(tail -1 "$out/rogue.log")"
  done
  settle
  grim "$out/after-rogue.png"
  [ "$(apart "$out/rest.png" "$out/after-rogue.png")" = 0 ] || fail "a rogue client changed the picture"

  pattern=$(pgrep -P "$desk")
  kill -USR1 "$pattern"
  sleep 2
  m0=$(rss)
  for _ in $(seq 400); do
    [ -f "$out/pattern.frames" ] && break
    sleep 0.1
  done
  [ -f "$out/pattern.frames" ] || fail "1000 app frames did not finish"
  m1=$(rss)
  say "1000 app frames: resident $m0 -> $m1 kB; $(grep '^app frame' "$out/desk.log" | tail -1)"
  [ $((m1 - m0)) -lt 2048 ] || fail "memory grows with app frames"
  rest 5

  swaymsg -q '[app_id=omaplane]' kill
  until_ "closing the window ends the program" bash -c "! kill -0 $desk 2>/dev/null"
  sleep 0.2
  kill -0 "$pattern" 2>/dev/null && fail "the app outlived the window"
  [ ! -e "$XDG_RUNTIME_DIR/$socket" ] || fail "the socket stayed"
  ;;
esac
grep 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out/desk.log" && fail "validation messages"
kill "$desk" 2>/dev/null || true
wait "$desk" 2>/dev/null || true
[ "$failed" = 0 ] && say ok
exit "$failed"
