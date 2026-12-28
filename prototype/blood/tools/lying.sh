#!/usr/bin/env bash
# The pointer lying on the surface while the view leans or turns (src/pointing.blood), in hidden sways.
# Pictures and logs go to OUT.
#   tools/lying.sh [OUT]
# lies: straight it is the compositor's, leaning or turned ours, its tip on the point; over the search the
# compositor's again; the setting off. No frame at rest.
# app: the app's own picture lying, hidden when it hides it.
# night: the same at night, for the pictures. lag: what a moving pointer costs and how late it is shown.
# shellcheck disable=SC2329  # the parts and what they use are run by name, by window.sh's checks
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

entries() {
  entry test-term Terminal 'foot -o csd.preferred=none -o pad=0x0 -W 60x20 bash --norc'
  entry test-asker Asker "python3 -I $here/tools/asker.py $out/app/asker.log"
}

pointed() { grep '^pointer: ' "$dir/desk.log" | tail -1; }
shape() { # what, words after "pointer: "
  for _ in $(seq 60); do
    [ "$(pointed)" = "pointer: $2" ] && return 0
    sleep 0.05
  done
  fail "$1: $(pointed), wanted $2"
}
over() { point "to $1 $2"; shape "$3" "$4"; }
terminal() { # more options of the program
  run --do 'app.start test-term' --do 'app.go slab.1' "$@"
  until_ "a terminal" "slab.1 running"
  settle
}
# how many of the pixels round x y differ between two pictures
differ() { # a, b, x, y
  magick "$1" -crop "64x64+$(($3 - 24))+$(($4 - 24))" +repage "$dir/a.png"
  magick "$2" -crop "64x64+$(($3 - 24))+$(($4 - 24))" +repage "$dir/b.png"
  magick compare -metric AE -fuzz 6% "$dir/a.png" "$dir/b.png" null: 2>&1 | sed 's/ .*//' || true
}

part_lies() {
  local x y n
  terminal
  read -r x y <<<"$(seen 1 200 -20)"
  over "$x" "$y" "straight down" grab
  grim "$dir/straight.png"
  terminal --do 'view.set tilt=40 turn=30'
  read -r x y <<<"$(seen 1 200 -20)"
  point "to 5 5"
  settle
  grim "$dir/away.png"
  over "$x" "$y" "leaning and turned" "lying grab"
  settle
  grim "$dir/leaning.png"
  # drawn by us, at the point: not the compositor's (grim without -c leaves that out)
  n=$(differ "$dir/away.png" "$dir/leaning.png" "$x" "$y")
  [ "${n%%.*}" -gt 100 ] || fail "nothing drawn at the pointer: $n pixels"
  grim -c "$dir/with.png"
  n=$(differ "$dir/leaning.png" "$dir/with.png" "$x" "$y")
  [ "${n%%.*}" -lt 20 ] || fail "the compositor's pointer is shown too: $n pixels"
  n=$(frames)
  sleep 1
  [ "$(frames)" = "$n" ] || fail "frames at rest: $n then $(frames)"
  # a move draws the pointer anew, and builds nothing
  point "to $((x + 40)) $((y + 2))"
  settle
  (($(frames) - n >= 1 && $(frames) - n <= 2)) || fail "one move, $(($(frames) - n)) frames"
  # the ground turned alone, and the search: level, so the compositor's
  wtype -s 100 -M logo -k space -m logo
  logged "the search" "$dir/desk.log" '^front: shown true'
  sleep 0.6
  local px py pw
  IFS=', ' read -r px py pw <<<"$(grep '^front:' "$dir/desk.log" | tail -1 | sed 's/.* panel \([0-9,-]*\) .*/\1/' | cut -d, -f1-3)"
  over $((px + pw / 2)) $((py + 30)) "over the search" text
  grim "$dir/search.png"
  wtype -s 100 -k Escape
  sleep 0.6
  over "$x" "$y" "the search gone" "lying grab"
  terminal --change pointer.lies=0 --do 'view.set tilt=40 turn=30'
  read -r x y <<<"$(seen 1 200 -20)"
  over "$x" "$y" "the setting off" grab
}

part_app() {
  local x y n
  run --do 'app.start test-asker' --do 'app.go slab.1' --do 'view.set tilt=35 turn=-20'
  until_ "the asker" "slab.1 running"
  settle
  read -r x y <<<"$(seen 1 200 150)"
  over "$x" "$y" "over the app" "lying default"
  click "$x" "$y"
  logged "the keys" "$dir/asker.log" '^press'
  sleep 0.3
  wtype -s 100 -k c
  shape "its own picture" "lying app picture 24x24 hot 4,6"
  settle
  grim "$dir/own.png"
  n=$(magick "$dir/own.png" -crop "48x48+$((x - 20))+$((y - 20))" +repage -fuzz 8% -fill black +opaque '#ff00ff' -fill white -opaque '#ff00ff' -format '%[fx:int(mean*w*h)]' info:)
  [ "$n" -gt 150 ] || fail "the app's picture does not lie at the pointer: $n pixels"
  wtype -s 100 -k h
  shape "hidden" "lying app hidden"
  settle
  grim "$dir/hidden.png"
  n=$(magick "$dir/hidden.png" -crop "48x48+$((x - 20))+$((y - 20))" +repage -fuzz 8% -fill black +opaque '#ff00ff' -fill white -opaque '#ff00ff' -format '%[fx:int(mean*w*h)]' info:)
  [ "$n" -lt 5 ] || fail "a hidden pointer is shown: $n pixels"
  wtype -s 100 -k n
  shape "by name" "lying app text"
  settle
  grim "$dir/text.png"
}

part_night() {
  local x y
  terminal --night --do 'view.set tilt=40 turn=30'
  read -r x y <<<"$(seen 1 300 100)"
  over "$x" "$y" "over the terminal" "lying app text"
  settle
  grim "$dir/text.png"
  read -r x y <<<"$(seen 1 $(($(of slab.1 3) + 8)) 200)"
  over "$x" "$y" "the right side" "lying ew-resize"
  settle
  grim "$dir/resize.png"
}

part_lag() {
  local x y i shown first processor card
  terminal --times --do 'view.set tilt=40 turn=30'
  read -r x y <<<"$(seen 1 200 -20)"
  # single moves from rest, then a run of them
  for i in $(seq 10); do
    point "to $((x + i * 7)) $y"
    sleep 0.15
  done
  point "sweep $x $y 300"
  sleep 2
  settle
  shown=$(grep -o 'shown [0-9]* us' "$dir/desk.log" | awk '{print $2}' | sort -n)
  first=$(grep -o '[0-9]* us after the first' "$dir/desk.log" | awk '{print $1}' | sort -n)
  processor=$(grep -o 'processor [0-9]* us, card' "$dir/desk.log" | awk '{print $2}' | sort -n)
  card=$(grep '^pointer frame' "$dir/desk.log" | sed 's/.*card \([0-9]*\) us/\1/' | sort -n)
  mid() { awk '{a[NR] = $1} END {print a[int((NR + 1) / 2)] + 0}' <<<"$1"; }
  last() { tail -1 <<<"$1"; }
  [ "$(wc -l <<<"$shown")" -ge 20 ] || fail "too few pointer frames: $(wc -l <<<"$shown")"
  say "pointer frames: $(wc -l <<<"$shown"), shown after the newest move middle $(mid "$shown") us, most $(last "$shown") us (after the first: $(mid "$first") us; a frame is 16667); processor middle $(mid "$processor") us; card middle $(mid "$card") us"
  # a shared machine: only far out fails
  [ "$(mid "$shown")" -lt 100000 ] || fail "the pointer is shown $(mid "$shown") us late"
}

checks lying "$@" -- lies app night lag
