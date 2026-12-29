#!/usr/bin/env bash
# the parts are run by name (window.sh); BAR_AT and its like are two words, x and y
# shellcheck disable=SC2329,SC2086
# The title bar and the app that fills the view, in hidden sways. Pictures and logs go to OUT.
#   tools/bar.sh [OUT]
# drag: by the bar (straight and leaning, turned), double click and the key there and back, the neighbour.
# life: an app that never came, reduced motion, the window resized while an app fills it.
# ends: an app that fills the view exits, is closed by its key, or is killed.
# asks: an app that asks by itself (tools/asker.py), and where Backspace goes.
# shellcheck disable=SC2329  # parts and their helpers are called through checks (window.sh)
# shellcheck disable=SC2086  # a point is kept as two words, x y
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

entries() {
  entry test-term Terminal 'foot -o csd.preferred=none -o pad=0x0 -W 60x20 bash --norc'
  entry test-silent Silent 'sleep 60'
  entry test-asker Asker "python3 -I $here/tools/asker.py $out/asks/asker.log"
  entry test-turner Turner "python3 -I $here/tools/asker.py $out/flight/asker.log"
  entry test-asker-max Asker "python3 -I $here/tools/asker.py $out/asks/max.log maximized"
}

# screen places in a view that fills 1920x1080 with an app: its bar, the key to fill, the key to close
BAR_AT="200 18" FILL_AT="1882 18" CLOSE_AT="1908 18"

one_terminal() { # more options of the program
  run "$@" --do 'app.start test-term' --do 'app.go slab.1'
  until_ "a terminal" "slab.1 running"
  settle
}
# a double click on the bar of slab.1, straight at zoom 1: it fills the view
fill() {
  local sx sy
  read -r sx sy <<<"$(on1 100 -20)"
  sleep 0.5
  double "$sx" "$sy"
  until_ "large" " large=slab.1 "
  until_ "the app as large as the view" "size=1920x1042 "
  settle
}
not_large() { [[ "$(plane)" != *"large="* ]] || fail "$1: still large: $(plane)"; }
is_as() { # what, place, view
  [ "$(place slab.1)" = "$2" ] && [ "$(view)" = "$3" ] || fail "$1: $(place slab.1) $(view), was $2 $3"
}

part_drag() {
  local x y sx sy gx gy before looked neighbour
  # the neighbour near enough to be covered by the large one
  run --do 'app.start test-term' --do 'app.start test-term' --do 'app.move slab.2 1324 790' --do 'app.go slab.1'
  until_ "two terminals" "slab.2 running"
  settle
  grim "$dir/straight.png"
  x=$(of slab.1 1) y=$(of slab.1 2)

  # a drag by the bar moves the app by as much
  read -r sx sy <<<"$(on1 100 -20)"
  point "to $sx $sy"
  point down
  point "to $((sx + 20)) $((sy - 40))"
  point "to $((sx + 40)) $((sy - 80))"
  point up
  settle
  [ "$(of slab.1 1),$(of slab.1 2)" = "$((x + 40)),$((y - 80))" ] || fail "dragged to $(place slab.1), from $x,$y by +40,-80"

  # double click: it fills the view; again: all as before
  before=$(place slab.1) looked=$(view) neighbour=$(place slab.2)
  fill
  [ "$(view)" = "$looked" ] || fail "maximize moved the view: $(view), was $looked"
  [ "$(seen 1 0 0) $(seen 1 1920 1042)" = "0 38 1920 1080" ] || fail "not the screen: $(seen 1 0 0) $(seen 1 1920 1042)"
  grim "$dir/large.png"
  sleep 0.5
  double $BAR_AT
  settle
  not_large "double click"
  is_as "double click back" "$before" "$looked"

  # the same by the key; the neighbour is covered and stays where it is
  read -r sx sy <<<"$(on1 $(($(of slab.1 3) - 38)) -20)"
  click "$sx" "$sy"
  until_ "large by the key" " large=slab.1 "
  until_ "the app as large as the view" "size=1920x1042 "
  settle
  [ "$(place slab.2)" = "$neighbour" ] || fail "the neighbour moved: $(place slab.2), was $neighbour"
  read -r gx gy <<<"$(seen 2 10 10)"
  if ((gx > 0 && gx < 1920 && gy > 0 && gy < 1080)); then
    click "$gx" "$gy"
    settle
    [[ "$(plane)" == *" keys=slab.1 "*"large=slab.1 "* ]] || fail "a click where the neighbour was: $(plane)"
  else
    fail "the neighbour was not under the large one to try: $gx,$gy"
  fi
  click $FILL_AT
  settle
  not_large "the key"
  [ "$(place slab.2)" = "$neighbour" ] || fail "the neighbour after: $(place slab.2), was $neighbour"
  is_as "key back" "$before" "$looked"

  # leaning and turned: the point taken stays under the pointer
  wtype -s 100 -M ctrl -k Escape -m ctrl
  wtype -s 200 -k space -s 800 -k e -s 300 -k e
  settle
  [[ "$(view)" != *"tilt=0.0 "* && "$(view)" != *"turn=0.0 "* ]] || fail "not leaning and turned: $(view)"
  # to where the point 130 above the one taken is seen: away from the desk and the neighbour
  local tx ty
  x=$(of slab.1 1) y=$(of slab.1 2)
  read -r sx sy <<<"$(seen 1 100 -20)"
  read -r tx ty <<<"$(seen 1 100 -150)"
  point "to $sx $sy"
  point down
  point "to $(((sx + tx) / 2)) $(((sy + ty) / 2))"
  point "to $tx $ty"
  settle
  grim "$dir/dragging.png"
  point up
  settle
  read -r gx gy <<<"$(seen 1 100 -20)"
  ((gx - tx <= 2 && gx - tx >= -2 && gy - ty <= 2 && gy - ty >= -2)) ||
    fail "leaning, the point taken at $sx,$sy and let go at $tx,$ty is at $gx,$gy"
  ((y - $(of slab.1 2) >= 127 && y - $(of slab.1 2) <= 133 && $(of slab.1 1) - x <= 3 && x - $(of slab.1 1) <= 3)) ||
    fail "leaning, it went from $x,$y to $(place slab.1)"

  # from a leaning, turned view: the view comes back as it was
  before=$(place slab.1) looked=$(view)
  read -r sx sy <<<"$(seen 1 100 -20)"
  sleep 0.5
  double "$sx" "$sy"
  until_ "large from a leaning view" " large=slab.1 "
  settle
  # the window is straight before the viewer and the view has not moved
  [ "$(view)" = "$looked" ] && [ "$(seen 1 0 0) $(seen 1 1920 1042)" = "0 38 1920 1080" ] ||
    fail "from a leaning view: $(seen 1 0 0) $(seen 1 1920 1042) $(view), was $looked"
  sleep 0.5
  double $BAR_AT
  settle
  is_as "back to the leaning view" "$before" "$looked"
}

part_life() {
  local x y sx sy before looked f n slow
  run --do 'app.start test-silent' --do 'app.go slab.1'
  until_ "a silent app" "slab.1 silent"
  settle
  grim "$dir/never.png"
  # no window: no key to fill the view, and its place is bar, whose double click says nothing
  read -r sx sy <<<"$(on1 $((720 - 38)) -20)"
  double "$sx" "$sy"
  settle
  not_large "a slab without a window"
  # bar and rim move it, the close key closes it
  x=$(of slab.1 1) y=$(of slab.1 2)
  read -r sx sy <<<"$(on1 100 -20)"
  sleep 0.5
  point "to $sx $sy"
  point down
  point "to $((sx + 40)) $((sy - 30))"
  point up
  settle
  [ "$(of slab.1 1),$(of slab.1 2)" = "$((x + 40)),$((y - 30))" ] || fail "its bar: $(place slab.1), from $x,$y by +40,-30"
  x=$(of slab.1 1) y=$(of slab.1 2)
  read -r sx sy <<<"$(on1 300 488)"
  point "to $sx $sy"
  point down
  point "to $((sx + 20)) $((sy + 25))"
  point up
  settle
  [ "$(of slab.1 1),$(of slab.1 2)" = "$((x + 20)),$((y + 25))" ] || fail "its rim: $(place slab.1), from $x,$y by +20,+25"
  read -r sx sy <<<"$(on1 $((720 - 12)) -20)"
  click "$sx" "$sy"
  settle
  [[ "$(plane)" != *"slab.1 "* ]] || fail "its close key: $(plane)"

  # the frames a double click there costs, moving and not
  one_terminal
  f=$(frames)
  fill
  slow=$(($(frames) - f))
  one_terminal --reduced
  before=$(place slab.1) looked=$(view)
  f=$(frames)
  fill
  n=$(($(frames) - f))
  ((n <= 8 && slow >= n + 10)) || fail "reduced motion: $n frames to fill the view, $slow with motion"
  sleep 0.5
  f=$(frames)
  double $BAR_AT
  settle
  n=$(($(frames) - f))
  ((n <= 8)) || fail "reduced motion: $n frames to put it back"
  is_as "reduced motion" "$before" "$looked"
  say "frames to fill the view: $slow moving, reduced motion at most 8"

  # a place asked for before the window is there is where it lands, though the empty slab has no room there
  run --do 'app.start test-term' --do 'app.move slab.1 60 80'
  until_ "a terminal" "slab.1 running"
  settle
  [ "$(place slab.1)" = "60,80 360x300" ] || fail "asked to 60,80 before its window: $(place slab.1)"

  # the window resized while an app fills it
  one_terminal
  before=$(place slab.1) looked=$(view)
  fill
  swaymsg -q '[app_id=omaplane]' fullscreen disable, floating enable, resize set 1280 720
  until_ "follows a smaller window" "size=1280x682 "
  settle
  grim "$dir/large-small.png"
  [[ "$(plane)" == *" large=slab.1 "* && "$(seen 1 0 0)" == "0 38" ]] || fail "in 1280x720 its corner is at $(seen 1 0 0): $(plane)"
  swaymsg -q '[app_id=omaplane]' fullscreen enable
  until_ "follows the window back" "size=1920x1042 "
  settle
  sleep 0.5
  double $BAR_AT
  settle
  not_large "after resizing"
  until_ "its size again" "size=$(cut -d' ' -f2 <<<"$before") "
  settle
  is_as "put back after resizing" "$before" "$looked"
}

part_ends() {
  local how looked kid sx sy
  for how in exit key kill; do
    one_terminal
    looked=$(view)
    fill
    case $how in
      exit) wtype -s 200 -d 15 exit -k Return ;;
      key)
        point "to $CLOSE_AT"
        settle
        grim "$dir/close-hover.png"
        point down
        point up
        ;;
      kill) for kid in $(pgrep -P "$desk"); do kill -9 -- "-$kid"; done ;;
    esac
    for _ in $(seq 60); do
      [[ "$(plane)" != *"| slab.1 "* ]] && break
      sleep 0.1
    done
    settle
    [[ "$(plane)" != *"| slab.1 "* ]] || fail "$how: the app is still there: $(plane)"
    not_large "$how"
    [ "$(view)" = "$looked" ] || fail "$how: the view is $(view), was $looked"
  done
  # and the close key straight on a slab that does not fill the view
  one_terminal
  read -r sx sy <<<"$(on1 $(($(of slab.1 3) - 12)) -20)"
  click "$sx" "$sy"
  settle
  [[ "$(plane)" != *"| slab.1 "* ]] || fail "the close key did not close it: $(plane)"
}

part_asks() {
  local x y sx sy looked mid log=$dir/asker.log
  drag() { # from U V of its window, by DX DY
    local sx sy
    : >"$log"
    read -r sx sy <<<"$(on1 "$1" "$2")"
    point "to $sx $sy"
    point down
    logged "it asks" "$log" '^asked'
    point "to $((sx + $3 / 2)) $((sy + $4 / 2))"
    point "to $((sx + $3)) $((sy + $4))"
    point up
    settle
  }
  run --do 'app.start test-asker' --do 'app.go slab.1'
  until_ "the asker" "slab.1 running"
  logged "its first configure" "$log" '^configure'
  settle
  looked=$(view) x=$(place slab.1)

  # maximize and full screen, asked by itself, and put back
  wtype -s 200 -k m
  until_ "asked to fill: large" " large=slab.1 "
  logged "told it is maximized" "$log" '^configure 1920x1042 states=1(,|$)'
  settle
  wtype -s 100 -k u
  settle
  not_large "unset_maximized"
  is_as "unset_maximized" "$x" "$looked"
  wtype -s 100 -k f
  until_ "asked for full screen: large" " large=slab.1 "
  logged "told it is full screen" "$log" '^configure 1920x1080 states=2(,|$)'
  settle
  wtype -s 100 -k g
  settle
  not_large "unset_fullscreen"
  is_as "unset_fullscreen" "$x" "$looked"

  # moved and resized by dragging its own bar and border
  x=$(of slab.1 1) y=$(of slab.1 2)
  drag 200 10 40 -60
  [ "$(place slab.1)" = "$((x + 40)),$((y - 60)) 480x320" ] || fail "its move: $(place slab.1), from $x,$y by +40,-60"
  x=$(of slab.1 1) y=$(of slab.1 2)
  drag 470 310 60 40
  [ "$(place slab.1)" = "$x,$y 540x360" ] || fail "its resize by the corner: $(place slab.1), was $x,$y 480x320"
  drag 10 100 -50 30
  [ "$(place slab.1)" = "$((x - 50)),$y 590x360" ] || fail "its resize by the left edge: $(place slab.1), was $x,$y 540x360"
  grim "$dir/asked.png"

  # Backspace: the app's while it has the keys, view.back otherwise
  looked=$(view)
  : >"$log"
  wtype -s 100 -k BackSpace
  logged "Backspace reaches the app" "$log" '^key BackSpace$'
  settle
  [ "$(view)" = "$looked" ] && [[ "$(plane)" == *" keys=slab.1 "* ]] || fail "Backspace with the app's keys moved the view: $(plane)"
  wtype -s 100 -M ctrl -k Escape -m ctrl
  settle
  mid=$(middle)
  wtype -s 100 -k BackSpace
  settle
  [ "$(middle)" != "$mid" ] || fail "Backspace without an app did not go back: $(plane)"

  # and a text field's while it has the focus
  run --view board
  settle
  click 1454 188
  wtype -s 200 -d 20 ab -k BackSpace
  settle
  [[ "$(state)" == *"field [a] "* && "$(state)" == *"view board"* ]] || fail "the board's field: $(state)"

  # it asks to fill the view before its first picture
  run --do 'app.start test-asker-max'
  until_ "large on arrival" " large=slab.1 "
  logged "told so" "$dir/max.log" '^configure 1920x1042 states=1(,|$)'
}

# the flight to the front and back, pictured every 0.05 s or as fast as pictures are taken, and turned round
# half way
shots() { # name
  local n
  for n in $(seq -w 1 14); do
    grim -t ppm -s 0.25 "$dir/$1-$n.ppm"
    sleep 0.04
  done
}
part_flight() {
  local sx sy before looked x
  run --change app.flight=1 --do 'app.start test-term' --do 'app.go slab.1'
  until_ "a terminal" "slab.1 running"
  settle
  wtype -s 100 -d 15 'ls --color=always / /usr' -k Return
  settle
  before=$(place slab.1) looked=$(view)
  read -r sx sy <<<"$(on1 100 -20)"
  sleep 0.5
  double "$sx" "$sy"
  shots up
  settle
  grim "$dir/front.png"
  sleep 0.5
  double $BAR_AT
  shots down
  settle
  is_as "flown there and back" "$before" "$looked"

  # asked to go back on the way up, it turns round from where it is (the asker asks by its keys m and u)
  run --change app.flight=1 --do 'app.start test-turner' --do 'app.go slab.1'
  until_ "the asker" "slab.1 running"
  logged "its first configure" "$dir/asker.log" '^configure'
  settle
  before=$(place slab.1) looked=$(view)
  wtype -s 100 -k m
  until_ "large again" " large=slab.1 "
  sleep 0.4
  x=$(seen 1 0 0)
  wtype -s 10 -k u
  sleep 0.1
  not_large "turned round"
  say "turned round with its corner at $x"
  [ "$x" != "0 38" ] && [ "${x% *}" -gt 20 ] || fail "it was not on its way up when turned: $x"
  settle
  is_as "turned round half way" "$before" "$looked"
  # it never arrived: its corner was never at the screen's
  ! grep -qE '^apps: .* 1920x1042 .* seen 0,38 ' "$dir/desk.log" || fail "it arrived before it turned"
}

checks bar "$@" -- drag life ends asks flight
