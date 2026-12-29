#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329,SC2086,SC2016
# The everyday: apps on the plane, in hidden sways. Pictures and logs go to OUT.
#   tools/apps.sh [OUT]
# start:    started from the search and late: no empty slab, one place, keys held; its icon; one with no window closed.
# term:     keys and clicks on the right cell straight, leaning and turned, the wheel, moved, resized, ended, rest.
# film:     mpv beside a terminal fills the view to whole pixels and back; nothing is drawn out of sight.
# pictures: each pixel of an app and its menu on the screen, memory over its frames, the window closed.
# view:     the desk itself: the window is the offscreen picture; lean, turn, zoom, pan and back; hits while turned.
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

term='foot -o csd.preferred=none -o pad=0x0 -o resize-by-cells=no -o font=monospace:size=12 -W 60x20 bash --norc'
entries() {
  magick -size 32x32 xc:'#e0107f' "$out/data/icon.png"
  entry test-term Terminal "$term"
  entry test-late Late "sh -c 'sleep 1.5; exec $term'"
  echo "Icon=$out/data/icon.png" >>"$out/data/applications/test-late.desktop"
  entry test-silent Silent 'sleep 60'
  film "$out/data/film.mp4"
  entry test-film Film "$here/tools/ours.sh mpv --no-config --vo=gpu-next --gpu-context=waylandvk --ao=null --hwdec=auto-safe --cursor-autohide=no --loop-file=inf --autofit=640x360 $out/data/film.mp4"
}

# the number of the window of slab $1: the one at the slab's place in the line of the windows
win_of() { last apps | grep -oE "[0-9]+ [0-9]+x[0-9]+ at $(of "$1" 1),$(of "$1" 2) " | cut -d' ' -f1; }
# wtype's arguments, without waiting for rest: a film never rests
tap() { wtype -s 150 -d 15 "$@"; sleep 0.2; }

part_start() {
  local x y
  run --do 'app.start test-silent'
  until_ "an app that shows no window says so" "slab.1 silent"
  settle
  read -r x y <<<"$(on1 $(($(of slab.1 3) / 2)) $(($(of slab.1 4) / 2)))"
  click "$x" "$y"
  press -M ctrl w -m ctrl
  gone "Ctrl+W did not close it" slab.1
  holds "the closed app's process goes on" bash -c "! pgrep -P $desk sleep >/dev/null"

  # late: nothing on the plane until the window comes, the pointer says it, and the keys are the app's already
  point "to 300 900"
  wtype -s 300 -d 15 /
  wtype -s 600 -d 15 Late -k Return
  until_ "a start" "slab.2 starting app_id="
  wtype -s 100 -d 15 q
  until_ "it comes" "slab.2 running"
  settle
  alive
  logged "the pointer did not say that an app is starting" "$(log)" '^pointer: progress'
  ! grep -q '| slab.2 starting at=' "$dir/desk.log" || fail "an empty slab showed for an app that was quick"
  [ "$(grep -o '| slab.2 [a-z]* at=[^ ]*' "$dir/desk.log" | sed 's/.*at=//' | sort -u | wc -l)" = 1 ] || fail "more than one place for one window"
  has "the app started from the search has no keys" plane "keys=slab.2 "
  grim "$dir/started.png"
  read -r x y <<<"$(on1_of slab.2 9 -20)"
  [ "$(magick "$dir/started.png" -crop "1x1+$x+$y" -fuzz 10% -fill white -opaque '#e0107f' -format '%[fx:mean>0.9]' info:)" = 1 ] ||
    fail "no icon on its title bar at $x,$y"
}

# what the terminal has been sent since the last call (tools/termlog.py)
mark=0
got() { python3 -I -c 'import sys; print(repr(open(sys.argv[1], "rb").read()[int(sys.argv[2]):])[2:-1])' "$dir/term.log" "$mark"; }
forget() { mark=$(stat -c %s "$dir/term.log"); }
expect() { # wanted, what
  sleep 0.2
  [ "$(got)" = "$1" ] || fail "$2: the terminal got '$(got)', expected '$1'"
  forget
}

part_term() {
  local x y w h
  run --do 'app.start test-term' --do 'app.move slab.1 40 80' --do 'view.set 960 540'
  until_ "a terminal" "slab.1 running"
  settle
  w=$(of slab.1 3) h=$(of slab.1 4)
  # the screen point of the middle of a cell, and of a point of the window, in any view
  cell() { seen 1 $(($1 * (w / 60) + w / 120)) $(($2 * (h / 20) + h / 40)); }
  read -r x y <<<"$(cell 41 13)"
  click "$x" "$y"
  await "a click on the slab gives the keys" apps "keys 1 "
  press "clear; exec python3 -I $here/tools/termlog.py $dir/term.log" -k Return
  holds "the logger" test -f "$dir/term.log"
  settle
  press nbq -k Escape -M ctrl c -m ctrl
  expect 'nbq\x1b\x03' "every key, once each, to the app"
  has "the desk heard the terminal's n" state " night false "
  click "$x" "$y"
  expect '\x1b[<0;42;14M\x1b[<0;42;14m' "a click straight"
  point "wheel -1"
  expect '\x1b[<65;42;14M' "the wheel"

  press -M ctrl -k Escape -m ctrl
  await "Ctrl+Esc takes the keys back" apps "keys 0 "
  press iiiirr
  has "not leaning and turned" state " tilt 20.0 zoom 1.0 "
  forget
  read -r x y <<<"$(cell 41 13)"
  click "$x" "$y"
  expect '\x1b[<0;42;14M\x1b[<0;42;14m' "a click leaning and turned"
  grim "$dir/turned.png"
  press -M ctrl -k Escape -m ctrl
  press -M ctrl 0 -m ctrl

  # moved by its bar, resized by a corner
  read -r x y <<<"$(seen 1 100 -20)"
  point "to $x $y"
  point down
  point "to $((x + 30)) $((y + 120))"
  point up
  settle
  [ "$(of slab.1 1),$(of slab.1 2)" = 70,200 ] || fail "moved: $(place slab.1)"
  read -r x y <<<"$(seen 1 $((w + 8)) $((h + 8)))"
  point "to $x $y"
  point down
  point "to $((x + 40)) $((y + 30))"
  point up
  until_ "resized" "size=$((w + 40))x$((h + 30))"
  settle
  rests "a terminal"
  read -r x y <<<"$(seen 1 100 100)"
  click "$x" "$y"
  press -M ctrl d -m ctrl
  gone "an app that ends takes its slab" slab.1
}

part_film() {
  local x y was n
  run --times --do 'app.start test-film' --do 'app.start test-term' \
    --do 'app.move slab.1 40 80' --do 'app.move slab.2 1280 560' --do 'view.set 960 540'
  until_ "the film" "slab.1 running"
  until_ "a terminal" "slab.2 running"
  drawn() { grep -c '^app frame:' "$dir/desk.log" || true; }
  # new pictures in a second
  rate() { local a; a=$(drawn); sleep 1; echo $(($(drawn) - a)); }
  holds "the film's pictures" eval '[ "$(drawn)" -gt 30 ]'
  n=$(rate)
  [ "$n" -ge 20 ] || fail "a 30 pictures a second film shows $n"
  # its place as the program has it: the player sizes its window after it is there
  settled() { [[ "$(last apps)" == *"640x360 at $(of slab.1 1),$(of slab.1 2) "* ]]; }
  holds "the player's size" settled
  was="640x360 at $(of slab.1 1),$(of slab.1 2) "
  read -r x y <<<"$(seen "$(win_of slab.1)" 602 -20)"
  click "$x" "$y"
  # to the screen's edges under the bar, on whole pixels
  await "filling the view" apps "1920x1042 at $(of slab.1 1),$(of slab.1 2) menus 0 seen 0.0,38.0 1920.0,38.0 1920.0,1080.0 0.0,1080.0"
  n=$(rate)
  [ "$n" -ge 20 ] || fail "filling the view it shows $n pictures a second"
  grim "$dir/large.png"
  sleep 0.3
  click 1882 18
  await "put back to its size and place" apps "$was"
  sleep 0.5
  tap -M ctrl -k Escape -m ctrl
  local lefts=()
  for _ in $(seq 40); do lefts+=(-k Left); done
  tap -M ctrl -M shift "${lefts[@]}" -m shift -m ctrl
  sleep 1
  n=$(rate)
  [ "$n" -le 1 ] || fail "out of sight it still draws $n pictures a second"
  tap -M ctrl 0 -m ctrl
  sleep 0.5
  n=$(rate)
  [ "$n" -ge 20 ] || fail "back in sight: $n pictures a second"
  grim "$dir/back.png"
}

part_pictures() {
  local x y d socket pattern m0 m1
  run --change app.shadows=0 --app "python3 -I $here/tools/pattern.py $dir/pattern"
  await "the menu" apps " menus 1 "
  settle
  grim "$dir/rest.png"
  read -r x y <<<"$(seen 1 0 0)"
  # the window where the menu does not cover it, and the menu, past the window and the slab
  magick -size 320x200 -depth 8 "rgb:$dir/pattern.window" -crop 290x200+0+0 +repage "$dir/window.png"
  d=$(differ "$dir/window.png" <(magick "$dir/rest.png" -crop "290x200+$x+$y" +repage png:-))
  [ "$d" = 0 ] || fail "$d pixels of the window are not the app's"
  read -r x y <<<"$(seen 1 290 20)"
  magick -size 90x120 -depth 8 "rgb:$dir/pattern.menu" "$dir/menu.png"
  d=$(differ "$dir/menu.png" <(magick "$dir/rest.png" -crop "90x120+$x+$y" +repage png:-))
  [ "$d" = 0 ] || fail "$d pixels of the menu are not the app's"

  socket=$(sed -n 's/^socket //p' "$dir/desk.log")
  pattern=$(pgrep -P "$desk")
  kill -USR1 "$pattern"
  # past the first ones, which fill what is kept
  sleep 2
  m0=$(resident)
  holds "the app's frames" test -f "$dir/pattern.frames"
  m1=$(resident)
  [ $((m1 - m0)) -lt 2048 ] || fail "memory grows with app frames: $m0 -> $m1 kB"
  swaymsg -q '[app_id=omaplane]' kill
  holds "closing the window does not end the program" bash -c "! kill -0 $desk"
  sleep 0.2
  ! kill -0 "$pattern" 2>/dev/null || fail "the app outlived the window"
  [ ! -e "$XDG_RUNTIME_DIR/$socket" ] || fail "the socket stayed"
}

part_view() {
  local x y v seen_as before
  build/desk --demo-sound --shot "$dir/offscreen.png" >/dev/null
  # no lying pointer: the offscreen picture has none
  run --change pointer.lies=0
  # a frame handed over is not yet a window on the screen: until sway shows it, it has no keyboard either
  holds "no window" eval '[ "$(grim -t ppm - | magick - -format "%[fx:mean>0]" info:)" = 1 ]'
  point "to 1500 900"
  settle
  grim "$dir/start.png"
  [ "$(differ "$dir/start.png" "$dir/offscreen.png")" = 0 ] || fail "the window differs from the offscreen picture"
  press -k space
  press rr
  has "Space and R" state " tilt 32.0 zoom 0.92 pan 0.0,0.0 turn 30.0 "
  grim "$dir/turned.png"
  seen_as=(--look "960,540,0.92" --tilt 32 --turn 30)
  read -r x y <<<"$(build/desk --demo-sound "${seen_as[@]}" --where desk.mute.1)"
  before=$(last state | sed 's/.* mute \([a-z,]*\) .*/\1/')
  click "$x" "$y"
  settle
  [ "$before" != "$(last state | sed 's/.* mute \([a-z,]*\) .*/\1/')" ] || fail "turned and leaning, no hit on a key"
  read -r x y <<<"$(build/desk --demo-sound "${seen_as[@]}" --where desk.dial.2)"
  point "to $((x + 16)) $y"
  point down
  point "to $((x + 11)) $((y + 11))"
  point "to $x $((y + 16))"
  point up
  settle
  v=$(last state | sed 's/.* volume [0-9]*,[0-9]*,\([0-9]*\),.*/\1/')
  [ "$v" -ge 80 ] || fail "a dial dragged a quarter round from 60: $v"
  press -M ctrl -k Left -m ctrl
  has "Ctrl+arrow" state " pan "
  press o
  press -M ctrl 0 -m ctrl
  has "Ctrl+0" state " tilt 0.0 zoom 1.0 pan 0.0,0.0 turn 0.0 "
  point "to 300 500"
  point rdown
  point "to 225 420"
  point rup
  settle
  has "a right drag leans and turns" state " tilt 20.0 zoom 1.0 pan 0.0,0.0 turn 30.0 "
  press -k Tab -k Tab -k Return
  has "keys reach the desk's controls" state " mute true"
  rests "the desk"
  swaymsg -q '[app_id=omaplane]' kill
  holds "closed by the compositor" bash -c "! kill -0 $desk"
}

checks apps "$@" -- start term film pictures view
