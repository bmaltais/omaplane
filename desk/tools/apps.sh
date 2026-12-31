#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329,SC2086,SC2016
# The everyday: apps on the plane, in hidden sways. Pictures and logs go to OUT.
#   tools/apps.sh [OUT]
# start:    started from the search and late: no empty slab, one place, keys held; its icon; one with no window closed;
#           whose Delete it is, and the question it asks.
# term:     keys and clicks on the right cell straight, leaning and turned, the wheel; dragged by its bar leaning and
#           from far (and gone to by a click), filled from the leaning view by a double click and back, resized,
#           rest; whose Ctrl+Z it is; ended while it fills the view.
# film:     mpv beside a terminal fills the view to whole pixels and back; nothing is drawn out of sight, or
#           minimised, and a minimised terminal keeps its columns.
# pictures: each pixel of an app and its menu on the screen, memory over its frames, the window closed.
# border:   a Shift double click fills the view with a border round the window: its size, its text as sharp, nothing
#           drawn at rest, nothing done from the border; to the screen's edges and back, undone, left and returned to.
# second:   a window that comes from the one in use: beside it, with keys and view, and back when it closes; only
#           placed while another app is in use; resting on it where the desk is crowded.
# view:     the desk itself: the window is the offscreen picture; lean, turn, zoom, pan and back; hits while turned.
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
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
  # with a host the apps are its children
  holds "the closed app's process goes on" bash -c "! pgrep -P $(apps_parent) sleep >/dev/null"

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

  # Delete typed into a window is its own; after a press on its bar the desk asks: Esc keeps, Enter closes
  wtype -s 100 -d 15 -M ctrl u -m ctrl 'echo ab' -k Left -k Delete "c >$dir/del" -k Return
  holds "Delete did not reach the app it was typed into" grep -qx ac "$dir/del"
  ! grep -q '^front:.* asks ' "$dir/desk.log" || fail "Delete typed into a window asked to close it"
  read -r x y <<<"$(on1_of slab.2 100 -20)"
  click "$x" "$y"
  press -k Delete
  await "Delete after a press on the bar asks nothing" front "asks [Close "
  press -k Escape
  await "Esc does not keep the window" front "shown false"
  has "Esc closed the window" plane "slab.2 running"
  press -k Delete
  await "Delete does not ask a second time" front "asks [Close "
  press -k Return
  gone "Delete and Enter did not close the window" slab.2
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
ctrl_z() { press -M ctrl -k z -m ctrl; }
# the view zoomed by a wheel notch over bare ground
zoom_out() {
  point "to 80 1000"
  point "wheel -1"
  settle
}

part_term() {
  local x y w h
  run --do 'app.start test-term' --do 'app.move slab.1 40 80' --do 'view.set 400 540'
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

  # dragged by its bar while leaning and turned: the point taken stays under the pointer
  local tx ty gx gy before looked
  read -r x y <<<"$(seen 1 100 -20)"
  read -r tx ty <<<"$(seen 1 100 110)"
  drag "$x" "$y" "$tx" "$ty"
  settle
  read -r gx gy <<<"$(seen 1 100 -20)"
  ((gx - tx <= 2 && tx - gx <= 2 && gy - ty <= 2 && ty - gy <= 2)) || fail "taken at $x,$y, let go at $tx,$ty, it is at $gx,$gy"

  # a double click on its bar fills the screen exactly, the view unmoved; again, and it is back
  before=$(place slab.1) looked=$(view)
  sleep 0.5
  double "$gx" "$gy"
  until_ "large" " large=slab.1 "
  until_ "the app as large as the view" "size=1920x1042 "
  settle
  [ "$(view)" = "$looked" ] && [ "$(seen 1 0 0) $(seen 1 1920 1042)" = "0 38 1920 1080" ] ||
    fail "from a leaning view: $(seen 1 0 0) $(seen 1 1920 1042) $(view), was $looked"
  sleep 0.5
  double 200 18
  until_ "put back" "size=$(cut -d' ' -f2 <<<"$before") "
  settle
  [ "$(place slab.1)" = "$before" ] && [ "$(view)" = "$looked" ] || fail "back: $(place slab.1) $(view), was $before $looked"
  press -M ctrl -k Escape -m ctrl
  press -M ctrl 0 -m ctrl

  # seen from far all of it is the handle: dragged by its middle it moves by as much of the plane as that is
  # (twelve steps out: 0.319), and a click goes to it
  local ox oy
  press llllllllllll
  ox=$(of slab.1 1) oy=$(of slab.1 2)
  read -r x y <<<"$(seen 1 $((w / 2)) $((h / 2)))"
  drag "$x" "$y" $((x + 10)) $((y + 40))
  settle
  local dx=$(($(of slab.1 1) - ox)) dy=$(($(of slab.1 2) - oy))
  ((dx >= 28 && dx <= 35 && dy >= 122 && dy <= 129)) || fail "dragged from far: moved $dx,$dy of 31,125: $(view)"
  read -r x y <<<"$(seen 1 $((w / 2)) $((h / 2)))"
  click "$x" "$y"
  # it floats with a strip over the console's side, so it leans and the camera squares to it
  until_ "a click from far goes to it" " tilt=14.8"
  has "and gives it the keys" plane "keys=slab.1 "
  press -M ctrl -k Escape -m ctrl
  press -M ctrl 0 -m ctrl

  # resized by a corner
  read -r x y <<<"$(seen 1 $((w + 8)) $((h + 8)))"
  drag "$x" "$y" $((x + 40)) $((y + 30))
  settle
  # it has come to overlap the console and is raised: seen larger, its corner is where the pointer let go
  local nw nh
  nw=$(of slab.1 3) nh=$(of slab.1 4)
  ((nw > w && nh > h)) || fail "not resized: $(place slab.1), was ${w}x$h"
  read -r gx gy <<<"$(seen 1 $((nw + 8)) $((nh + 8)))"
  ((gx - x >= 38 && gx - x <= 42 && gy - y >= 28 && gy - y <= 32)) || fail "corner taken at $x,$y, let go 40,30 on, is at $gx,$gy"
  rests "a terminal"
  read -r x y <<<"$(seen 1 100 100)"
  click "$x" "$y"
  until_ "keys to the terminal" " keys=slab.1 "
  sleep 0.3
  forget

  # typed or clicked into last, Ctrl+Z is the app's, also over bare ground
  was=$(view)
  point "to 80 1000"
  ctrl_z
  expect '\x1a' "Ctrl+Z after a click in the app"
  [ "$(view)" = "$was" ] || fail "the view moved: $(view), was $was"
  # the plane touched last, it is the plane's over bare ground, there and forward; a plain z stays typing
  zoom_out
  [ "$(view)" != "$was" ] || fail "no zoom: $(view)"
  ctrl_z
  settle
  expect '' "Ctrl+Z over ground after a zoom"
  [ "$(view)" = "$was" ] || fail "the zoom was not undone: $(view), was $was"
  press -M ctrl -M shift -k z -m shift -m ctrl
  settle
  expect '' "forward over ground"
  [ "$(view)" != "$was" ] || fail "not done again: $(view)"
  press z
  expect z "a plain z"
  # and over the app it is the app's
  zoom_out
  was=$(view)
  read -r x y <<<"$(seen 1 100 100)"
  point "to $x $y"
  ctrl_z
  expect '\x1a' "Ctrl+Z over the app"
  [ "$(view)" = "$was" ] || fail "over the app, and the view moved: $(view)"

  # ended while it fills the view: the view stays
  read -r x y <<<"$(seen 1 100 -20)"
  sleep 0.5
  double "$x" "$y"
  until_ "large" " large=slab.1 "
  settle
  was=$(view)
  press -M ctrl d -m ctrl
  gone "an app that ends takes its slab" slab.1
  settle
  [[ "$(plane)" != *"large="* && "$(view)" == "$was" ]] || fail "after it ended: $(plane)"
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
  read -r x y <<<"$(seen "$(win_of slab.1)" 596 -20)"
  click "$x" "$y"
  # to the screen's edges under the bar, on whole pixels
  await "filling the view" apps "1920x1042 at $(of slab.1 1),$(of slab.1 2) menus 0 seen 0.0,38.0 1920.0,38.0 1920.0,1080.0 0.0,1080.0"
  n=$(rate)
  [ "$n" -ge 20 ] || fail "filling the view it shows $n pictures a second"
  grim "$dir/large.png"
  # where the covered terminal is, a click is the film's
  local tx ty
  read -r tx ty <<<"$(seen "$(win_of slab.2)" 100 100)"
  click "$tx" "$ty"
  await "a click over the covered app" plane "keys=slab.1 "
  sleep 0.3
  click 1860 18
  await "put back to its size and place" apps "$was"
  sleep 0.5
  # the film asks by itself, with its own key
  tap f
  until_ "full screen by the film's key" " large=slab.1 "
  sleep 0.8
  tap f
  await "back by the film's key" apps "$was"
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
  # minimised by the key on its bar: a tile where it stands that draws nothing, and a click on it brings it back
  read -r x y <<<"$(seen "$(win_of slab.1)" 564 -20)"
  click "$x" "$y"
  await "minimised by its key" apps " parked"
  sleep 0.5
  n=$(rate)
  [ "$n" -le 1 ] || fail "minimised it still draws $n pictures a second"
  grim "$dir/parked.png"
  read -r x y <<<"$(seen "$(win_of slab.1)" 48 10)"
  click "$x" "$y"
  await "back to its size and place" apps "$was"
  sleep 1
  n=$(rate)
  [ "$n" -ge 20 ] || fail "back from its tile: $n pictures a second"
  # a terminal by Alt+P: its keys go to the one used before, and back it has the columns it had
  home_() { tap -M ctrl -k Escape -m ctrl; tap -M ctrl 0 -m ctrl; sleep 0.8; }
  home_
  read -r x y <<<"$(seen "$(win_of slab.2)" 100 100)"
  click "$x" "$y"
  until_ "keys to the terminal" " keys=slab.2 "
  tap "stty size >>$dir/size" -k Return
  tap -M alt p -m alt
  until_ "its keys to the one used before" " keys=slab.1 "
  sleep 0.5
  read -r x y <<<"$(seen "$(win_of slab.2)" 48 10)"
  click "$x" "$y"
  until_ "a click on the tile brings it back" " keys=slab.2 "
  sleep 0.8
  tap "stty size >>$dir/size" -k Return
  sleep 0.3
  [ "$(wc -l <"$dir/size")" = 2 ] && [ "$(sort -u "$dir/size" | wc -l)" = 1 ] || fail "columns: $(tr '\n' ';' <"$dir/size")"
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
  pattern=$(pgrep -P "$(apps_parent)")
  kill -USR1 "$pattern"
  # past the first ones, which fill what is kept
  sleep 2
  m0=$(resident)
  holds "the app's frames" test -f "$dir/pattern.frames"
  m1=$(resident)
  # once, some seconds after the start, 25 MB are taken for good (flat over 2,400 frames); a picture lost with each
  # of these 300 frames would be 75 MB
  [ $((m1 - m0)) -lt 40000 ] || fail "memory grows with app frames: $m0 -> $m1 kB"
  swaymsg -q '[app_id=omaplane]' kill
  close_them
  holds "closing the window does not end the program" bash -c "! kill -0 $desk"
  sleep 0.2
  ! kill -0 "$pattern" 2>/dev/null || fail "the app outlived the window"
  [ ! -e "$XDG_RUNTIME_DIR/$socket" ] || fail "the socket stayed"
}

part_view() {
  local x y v seen_as before
  # no clock: the two pictures may be a minute apart
  build/desk --demo-sound --change clock.show=0 --shot "$dir/offscreen.png" >/dev/null
  # no lying pointer: the offscreen picture has none
  run --change pointer.lies=0 --change clock.show=0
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
  # the board's text field keeps Ctrl+Z to itself
  press -M ctrl 0 -m ctrl
  press n
  press b
  until_ "the board" "page=board"
  read -r x y <<<"$(build/desk --demo-sound --view board --where live.field)"
  click "$x" "$y"
  settle
  press -M ctrl -k z -m ctrl
  [[ "$(last state)" == *" night true "* && "$(last state)" == *"view board"* ]] || fail "Ctrl+Z in the text field undid: $(last state)"
  swaymsg -q '[app_id=omaplane]' kill
  holds "closed by the compositor" bash -c "! kill -0 $desk"
}

part_border() {
  local x y was normal n d
  run --do 'app.start test-term' --do 'thing.start cube' --do 'app.move slab.1 40 80' --do 'app.move thing.2 1300 440' --do 'view.set 960 540'
  until_ "a terminal" "slab.1 running"
  holds "the cube" eval '[[ "$(plane)" == *"thing.2 "* ]]'
  sleep 1
  # the point U V of the terminal's window, wherever it is seen
  spot() { seen 1 "$1" "$2"; }
  # a double click with Shift held
  shifted() {
    wtype -M shift -s 900 -m shift &
    sleep 0.3
    double "$1" "$2"
    wait $!
  }
  read -r x y <<<"$(spot 100 100)"
  click "$x" "$y"
  await "a click on the slab gives the keys" apps "keys 1 "
  wtype -s 100 -d 15 "clear; exec python3 -I $here/tools/termlog.py $dir/term.log" -k Return
  holds "the logger" test -f "$dir/term.log"
  sleep 0.5
  n=$(frames)
  sleep 1
  [ "$(frames)" -gt "$n" ] || fail "the cube does not turn: nothing to rest"

  read -r x y <<<"$(spot 200 -20)"
  normal="$(place slab.1) $(view)"
  sleep 0.5
  shifted "$x" "$y"
  until_ "filled" " large=slab.1 "
  until_ "the view less border, rim and bar" "size=1872x1010 "
  settle
  [ "$(spot 0 0) $(spot 1872 1010)" = "24 46 1896 1056" ] || fail "bordered at: $(spot 0 0) $(spot 1872 1010)"
  grim "$dir/bordered.png"
  rests "a bordered window over a turning cube"
  forget
  point "to 25 47"
  point down
  point up
  expect '\x1b[<0;1;1M\x1b[<0;1;1m' "a click in the app's first corner"

  # the border and the rim: no press, wheel or drag does anything, nor reaches the app
  was="$(place slab.1) $(view)"
  click 3 700
  double 1916 300
  drag 3 700 900 500
  point "to 3 700"
  point "wheel -1"
  double 14 500
  sleep 0.5
  [ "$(place slab.1) $(view)" = "$was" ] && [[ "$(plane)" == *"keys=slab.1 "*"large=slab.1 "* ]] || fail "the border did something: $(plane), was $was"
  expect '' "nothing from the border"

  # to the screen's edges and back, by plain and Shift
  sleep 0.5
  double 200 26
  until_ "to the screen's edges" "size=1920x1042 "
  settle
  [ "$(spot 0 0)" = "0 38" ] || fail "covering at $(spot 0 0)"
  grim "$dir/covering.png"
  # the same words, the same pixels
  d=$(differ <(magick "$dir/bordered.png" -crop 600x200+24+46 +repage png:-) <(magick "$dir/covering.png" -crop 600x200+0+38 +repage png:-))
  [ "$d" = 0 ] || fail "$d pixels of the bordered window's text are not the covering one's"
  sleep 0.5
  shifted 200 18
  until_ "with a border again" "size=1872x1010 "
  settle
  sleep 0.5
  shifted 200 26
  until_ "put back" "size=$(cut -d' ' -f2 <<<"$normal") "
  # the cube is seen again and turns: there is no rest to wait for
  sleep 0.8
  [[ "$(plane)" != *"large="* && "$(place slab.1) $(view)" == "$normal" ]] || fail "back: $(plane), was $normal"

  # undone step by step: the put back, then the change of shape
  wtype -s 100 -M ctrl -k Escape -m ctrl
  sleep 0.3
  wtype -s 100 -M ctrl -k z -m ctrl
  until_ "undone, filled with its border" "size=1872x1010 "
  settle
  wtype -s 100 -M ctrl -k z -m ctrl
  until_ "undone, covering" "size=1920x1042 "
  settle
  wtype -s 100 -M ctrl -k z -m ctrl
  until_ "undone, with its border" "size=1872x1010 "
  settle

  # left for a new app it lies small; gone to, it is filled with its border again
  wtype -s 300 -d 15 /
  wtype -s 600 -d 15 Silent -k Return
  until_ "it is left" "slab.3 silent"
  sleep 1
  [[ "$(plane)" != *"large="* ]] || fail "still filled beside a new app: $(plane)"
  wtype -s 300 -M ctrl -k Escape -m ctrl
  wtype -s 300 -d 15 /
  wtype -s 600 -d 15 Terminal -k Return
  until_ "gone to, filled again" " large=slab.1 "
  until_ "with its border" "size=1872x1010 "
}

part_second() {
  local two other x y before
  two="python3 -I $here/../host/tools/view.py two $dir/more"
  other="python3 -I $here/../host/tools/view.py crop"
  run --app "$two" --app "$other" --do 'app.move slab.1 1100 200' --do 'app.move slab.2 200 600' --do 'view.set 400 300'
  until_ "the first window" "slab.1 running at=1100,200 size=200x100"
  until_ "another app" "slab.2 running at=200,600 "
  settle
  read -r x y <<<"$(on1_of slab.1 100 50)"
  click "$x" "$y"
  await "the first has the keys" apps "keys 1 "
  settle
  before=$(view)
  touch "$dir/more"
  until_ "its second window beside it" "slab.3 running at=1380,200 "
  await "which has the keys" apps "keys 3 "
  settle
  [ "$(view)" != "$before" ] || fail "the view did not go to the new window: $(view)"
  grim "$dir/beside.png"
  rm "$dir/more"
  gone "the second window did not close" slab.3
  await "closed: the keys are back" apps "keys 1 "
  settle
  [ "$(view)" = "$before" ] || fail "closed: the view is $(view), was $before"

  # opened while the button is still down on the first: it waits for the release
  read -r x y <<<"$(on1_of slab.1 100 50)"
  point "to $x $y"
  point down
  touch "$dir/more"
  until_ "one opened by a press" "slab.4 running at=1380,200 "
  settle
  has "the keys were taken from a held press" apps "keys 1 "
  [ "$(view)" = "$before" ] || fail "the view moved under a held press: $(view)"
  point up
  await "let go of: the new one has the keys" apps "keys 4 "
  settle
  [ "$(view)" != "$before" ] || fail "let go of: the view did not go to the new window"
  rm "$dir/more"
  gone "the window of a press did not close" slab.4
  await "closed again: the keys are back" apps "keys 1 "
  settle

  read -r x y <<<"$(on1_of slab.2 100 50)"
  click "$x" "$y"
  await "another app has the keys" apps "keys 2 "
  settle
  before=$(view)
  touch "$dir/more"
  until_ "placed beside all the same" "slab.5 running at=1380,200 "
  settle
  has "the keys were taken from the app in use" apps "keys 2 "
  [ "$(view)" = "$before" ] || fail "the view left the app in use: $(view), was $before"
  rm "$dir/more"
  gone "the second window did not close" slab.5

  # one that fills the view: put back for the new window, and filling it again once that closes
  run --app "$two" --do 'app.move slab.1 1100 200' --do 'view.set 400 300'
  until_ "the window to be large" "slab.1 running at=1100,200 "
  settle
  read -r x y <<<"$(on1_of slab.1 50 -20)"
  double "$x" "$y"
  until_ "the window filling the view" "large=slab.1 "
  settle
  touch "$dir/more"
  await "from a large one: the new one has the keys" apps "keys 2 "
  settle
  [[ "$(plane)" != *"large=slab"* ]] || fail "the large one hides the new window: $(plane)"
  rm "$dir/more"
  gone "the window of a large one did not close" slab.2
  until_ "it fills the view again" "large=slab.1 "

  # a cube on each side of it: no free ground right next to it
  run --app "$two" --do 'app.move slab.1 1100 200' \
    --do 'thing.start cube' --do 'app.move thing.2 1400 160' --do 'thing.start cube' --do 'app.move thing.3 880 160' \
    --do 'thing.start cube' --do 'app.move thing.4 1120 380' --do 'thing.start cube' --do 'app.move thing.5 1120 -90' \
    --do 'view.set 1200 300'
  until_ "the window among cubes" "slab.1 running at=1100,200 "
  read -r x y <<<"$(on1_of slab.1 100 50)"
  click "$x" "$y"
  await "it has the keys" apps "keys 1 "
  touch "$dir/more"
  until_ "resting on the first, down and right" "slab.6 running at=1154,254 "
  await "with the keys" apps "keys 6 "
  [[ "$(plane)" =~ \|\ slab\.6\ [^|]*\ floating ]] || fail "it does not rest on the first: $(plane)"
  grim "$dir/crowded.png"
}

checks apps "$@" -- start term film pictures view border second
