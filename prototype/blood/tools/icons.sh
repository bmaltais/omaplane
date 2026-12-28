#!/usr/bin/env bash
# The apps' icons on the title bars, in hidden sways, read off the pictures. Pictures and logs go to OUT.
#   tools/icons.sh [OUT]
# see: straight (the picture's 2 px stripes are sharp 1 px ones), the letter where there is no icon or a broken
#      file, leaning, turned and zoomed, under the large app, under the open search, no frame at rest.
# night: the same straight and leaning, by night.
# menu: an app's menu that lies over its own bar lies over the icon (tools/menu.py, GTK 4).
# shellcheck disable=SC2329  # the parts and what they use are run by name, by window.sh's checks
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

entries() {
  # left half one colour, right half stripes of 2 px: at half size each stripe is one screen pixel
  local i pattern="$out/pattern.ppm"
  python3 -c '
import sys
row = b"".join(bytes((224, 16, 127)) if x < 16 else (bytes((0, 0, 0)) if x % 4 < 2 else bytes((0, 208, 64))) for x in range(32))
sys.stdout.buffer.write(b"P6 32 32 255\n" + row * 32)' >"$pattern"
  magick "$pattern" "$out/pattern.png"
  magick -size 32x32 'xc:#10c8e0' "$out/plain.png"
  printf 'not a picture' >"$out/broken.png"
  local term='foot -o csd.preferred=none -o pad=0x0 -W 44x12 bash --norc'
  entry test-pattern Pattern "$term"
  entry test-colour Colour "$term"
  entry test-none Nameless "$term"
  entry test-broken Broken "$term"
  entry test-menu Menu "python3 -I $here/tools/menu.py $out/menu/menu.log"
  for i in pattern:pattern colour:plain broken:broken menu:pattern; do
    echo "Icon=$out/${i#*:}.png" >>"$out/data/applications/test-${i%:*}.desktop"
  done
}

MAGENTA='224 16 127' CYAN='16 200 224' YELLOW='255 208 0'

shot() { grim "$dir/$1.png"; last_shot=$dir/$1.png; }
px() { magick "$last_shot" -crop "1x1+$1+$2" -depth 8 txt:- | sed -n 's/^0,0: (\([0-9]*\),\([0-9]*\),\([0-9]*\).*/\1 \2 \3/p'; }
like() { # "r g b" seen, "r g b" wanted
  local -a a b
  read -ra a <<<"$1"
  read -ra b <<<"$2"
  local i d
  for i in 0 1 2; do
    d=$((a[i] - b[i]))
    ((d >= -24 && d <= 24)) || return 1
  done
}
is() { # what, x, y, "r g b"
  local got
  got=$(px "$2" "$3")
  like "$got" "$4" || fail "$1: at $2,$3 is $got, not $4"
}
is_not() {
  local got
  got=$(px "$2" "$3")
  ! like "$got" "$4" || fail "$1: at $2,$3 is $4"
}
# the number of the window of slab $1: the one at the slab's place in the line of the windows
win_of() { grep '^apps' "$dir/desk.log" | tail -1 | grep -oE "[0-9]+ [0-9]+x[0-9]+ at $(of "$1" 1),$(of "$1" 2) " | cut -d' ' -f1; }
# the screen point of U V of slab $1's window, in any view
sees() { seen "$(win_of "$1")" "$2" "$3"; }
# the screen point of U V of slab $1's window, straight at zoom 1
on() { at $(($(of "$1" 1) + $2)) $(($(of "$1" 2) + $3)); }
# how uneven the 12x12 px in the middle of the tile are: a letter or none
uneven() { # slab
  local x y
  read -r x y <<<"$(on "$1" 7 -26)"
  magick "$last_shot" -crop "12x12+$x+$y" -colorspace gray -format '%[fx:int(1000*standard_deviation)]' info:
}

# the icon of slab.2 pixel for pixel: the colour, then stripes a pixel wide
sharp() {
  local x y i
  read -r x y <<<"$(on slab.2 5 -28)"
  for i in 0 3 7; do is "$1: solid half" $((x + i)) $((y + 8)) "$MAGENTA"; done
  for i in 8 10 12 14; do
    is "$1: dark stripe $i" $((x + i)) $((y + 8)) '0 0 0'
    is "$1: light stripe $((i + 1))" $((x + i + 1)) $((y + 8)) '0 208 64'
  done
  # all 16 rows, and nothing of it outside them
  is "$1: first row" "$x" "$y" "$MAGENTA"
  is "$1: last row" "$x" $((y + 15)) "$MAGENTA"
  is_not "$1: above" "$x" $((y - 1)) "$MAGENTA"
  is_not "$1: below" "$x" $((y + 16)) "$MAGENTA"
  is_not "$1: left" $((x - 1)) $((y + 8)) "$MAGENTA"
}
# the icon of slab $2 where this view sees it
there() { # what, slab, colour
  local x y
  read -r x y <<<"$(sees "$2" 9 -20)"
  ((x > 0 && x < 1920 && y > 0 && y < 1080)) || fail "$1: the icon of $2 is off the screen at $x,$y"
  is "$1: $2" "$x" "$y" "$3"
}
# drags slab $1 by its bar to the place $2,$3 of the plane
move() {
  local x y sx sy dx dy
  x=$(of "$1" 1) y=$(of "$1" 2)
  read -r sx sy <<<"$(on "$1" 100 -20)"
  dx=$(($2 - x)) dy=$(($3 - y))
  sleep 0.5
  point "to $sx $sy"
  point down
  point "to $((sx + dx / 2)) $((sy + dy / 2))"
  point "to $((sx + dx)) $((sy + dy))"
  point up
  settle
  [ "$(of "$1" 1),$(of "$1" 2)" = "$2,$3" ] || fail "$1 was not moved: $(place "$1")"
}
home_view() {
  wtype -s 100 -M ctrl -k Escape -m ctrl
  wtype -s 200 -M ctrl -k 0 -m ctrl
  settle
}
# slab.1 and slab.2 (a colour and the pattern) to places clear of the desk's shadow, the two with letters in
# the column beside the desk, and all four in view
four() {
  run --do 'app.start test-colour' --do 'app.start test-pattern' --do 'app.start test-none' --do 'app.start test-broken' "$@"
  local i
  for i in 1 2 3 4; do until_ "four apps" "slab.$i running"; done
  settle
  home_view
  move slab.1 1800 179
  move slab.2 1800 743
}
# leaning and turned, the keys with the desk
lean() {
  wtype -s 100 -M ctrl -k Escape -m ctrl
  wtype -s 200 -k space -s 800 -k e
  settle
  [[ "$(view)" != *"tilt=0.0 "* && "$(view)" != *"turn=0.0 "* ]] || fail "not leaning and turned: $(view)"
}

part_see() {
  local s f x y n
  four
  shot straight
  sharp straight
  there straight slab.1 "$CYAN"
  # no icon and a broken file: the letter on its tile; with an icon there is no tile
  for s in slab.3 slab.4; do
    n=$(uneven "$s")
    ((n >= 40)) || fail "$s: no letter on the tile (unevenness $n)"
    read -r x y <<<"$(on "$s" 9 -20)"
    is_not "$s" "$x" "$y" "$MAGENTA"
  done
  read -r x y <<<"$(on slab.1 4 -20)"
  [ "$(px "$x" "$y")" = "$(px $((x - 3)) "$y")" ] || fail "a tile round the icon: $(px "$x" "$y") beside $(px $((x - 3)) "$y")"

  f=$(frames)
  sleep 1.5
  [ "$(frames)" = "$f" ] || fail "frames at rest: $f, then $(frames)"

  lean
  shot leaning
  there "leaning and turned" slab.2 "$MAGENTA"
  there "leaning and turned" slab.1 "$CYAN"
  # twice as large: still where the bar is
  wtype -s 200 -k o -s 500 -k o -s 500 -k o
  settle
  [[ "$(view)" != *"zoom=1.0"* ]] || fail "not zoomed: $(view)"
  shot near
  there "zoomed in" slab.2 "$MAGENTA"
  wtype -s 200 -k l -s 500 -k l -s 500 -k l -s 500 -k l -s 500 -k l -s 500 -k l
  settle
  shot far
  there "zoomed out" slab.2 "$MAGENTA"

  # under the open search: the icons it does not cover are seen, and it covers the others
  home_view
  wtype -s 200 -k slash
  settle
  shot search
  local panel px0 py0 pw ph under=0 open=0 colour
  panel=$(grep '^front' "$dir/desk.log" | tail -1 | sed 's/.* panel \([0-9,]*\) .*/\1/')
  IFS=, read -r px0 py0 pw ph <<<"$panel"
  [[ "$(grep '^front' "$dir/desk.log" | tail -1)" == *"shown true"* ]] || fail "the search is not open"
  for s in 2:"$MAGENTA" 1:"$CYAN"; do
    colour=${s#*:}
    read -r x y <<<"$(sees "slab.${s%%:*}" 9 -20)"
    ((x > 0 && x < 1920 && y > 0 && y < 1080)) || continue
    if ((x >= px0 && x < px0 + pw && y >= py0 && y < py0 + ph)); then
      under=$((under + 1))
      is_not "under the search" "$x" "$y" "$colour"
    else
      open=$((open + 1))
      is "beside the search" "$x" "$y" "$colour"
    fi
  done
  ((open > 0)) || fail "no icon beside the search to look at ($under under it)"
  wtype -s 100 -k Escape
  settle

  # the large app covers its neighbours' bars, and has its own icon
  home_view
  read -r x y <<<"$(on slab.1 100 -20)"
  sleep 0.5
  double "$x" "$y"
  until_ large " large=slab.1 "
  until_ "as large as the view" "size=1888x1026 "
  settle
  shot large
  # its own, at the screen's top left
  is "large: its own icon" $((16 + 9)) $((38 - 20)) "$CYAN"
  read -r x y <<<"$(sees slab.2 9 -20)"
  if ((x > 0 && x < 1920 && y > 0 && y < 1080)); then
    is_not "under the large app" "$x" "$y" "$MAGENTA"
  else
    # off the screen proves nothing: the other neighbour's
    fail "the icon under the large app is off the screen: $x,$y"
  fi
}

part_night() {
  four --night
  shot straight
  sharp night
  there night slab.1 "$CYAN"
  lean
  shot leaning
  there "night, leaning" slab.2 "$MAGENTA"
  there "night, leaning" slab.1 "$CYAN"
}

part_menu() {
  local x y log=$dir/menu.log
  run --do 'app.start test-colour' --do 'app.start test-menu' --do 'app.go slab.2'
  until_ "the app with a menu" "slab.2 running"
  logged "its window" "$log" '^window'
  settle
  shot before
  read -r x y <<<"$(on slab.2 9 -20)"
  is "before the menu" "$x" "$y" "$MAGENTA"
  wtype -s 200 -k m
  logged "its menu" "$log" '^menu'
  for _ in $(seq 50); do
    [[ "$(grep '^apps' "$dir/desk.log" | tail -1)" == *"menus 1"* ]] && break
    sleep 0.1
  done
  settle
  shot menu
  is "under the menu" "$x" "$y" "$YELLOW"
}

checks icons "$@" -- see night menu
