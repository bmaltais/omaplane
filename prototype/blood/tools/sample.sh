#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329
# What a thing's app may bring of its own, with the made-up app (src/sample.blood), in a hidden sway: its sun is
# dragged along its arc by the pointer, and by the wheel and the arrows; its body moves it and the wheel sizes it;
# at rest under reduced motion nothing is drawn. Pictures by day and night go to OUT.
#   tools/sample.sh [OUT]
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

entries() { :; }
# what follows the word $1 on the things line, and the place of the sun's spot
thing() { last things | sed "s/.* $1 \([^ ]*\).*/\1/; s/\.0\b//g"; }
sun() { last things | sed 's/.* spot sun \([-0-9.]*\),\([-0-9.]*\).*/\1,\2/; s/\.0\b//g'; }
# until the sun is seen elsewhere than at $2; what was done
sun_leaves() {
  for _ in $(seq 100); do
    [ "$(sun)" = "$2" ] || return 0
    sleep 0.1
  done
  fail "$1: $(last things)"
}

part_sample() {
  local x y sx sy was edge at
  export OMAPLANE_SAMPLE=1
  run --do 'thing.start sample'
  await "the land" things " triangles "
  IFS=, read -r x y <<<"$(thing seen)"
  IFS=, read -r sx sy <<<"$(sun)"
  grim "$dir/start.png"

  point "to $sx $sy"
  await "the sun pointed at" things " over sun"
  # to the far end of its arc, low on the left: the hills' shadows grow long
  drag "$sx" "$sy" $((x - 185)) $((y + 10))
  sun_leaves "the sun dragged" "$sx,$sy"
  IFS=, read -r sx sy <<<"$(sun)"
  [ "$sx" -lt $((x - 100)) ] || fail "the sun did not follow the pointer: $(last things)"
  [ "$(thing at)" = "$(thing at)" ] && at=$(thing at)
  point "to 100 1000"
  sleep 0.5
  grim "$dir/low-day.png"
  wtype n
  sleep 1.5
  grim "$dir/low-night.png"
  wtype n

  # the wheel over the sun moves it and does not size the thing
  edge=$(thing edge) was=$(sun)
  point "to $sx $sy"
  point "wheel 3"
  sun_leaves "the wheel over the sun" "$was"
  [ "$(thing edge)" = "$edge" ] || fail "the wheel over the sun sized it: $(last things)"
  # elsewhere on the body it sizes
  point "to $x $((y + 90))"
  point "wheel 1"
  for _ in $(seq 100); do
    [ "$(thing edge)" != "$edge" ] && break
    sleep 0.1
  done
  [ "$(thing edge)" != "$edge" ] || fail "the wheel did not size it: $(last things)"

  # a click focuses it; then the arrows are its app's
  click "$x" $((y + 90))
  was=$(sun)
  wtype -k Right
  sun_leaves "an arrow key" "$was"

  # a drag of its body moves it: it does not turn
  drag "$x" $((y + 90)) $((x + 160)) $((y + 130))
  await "moved" things " at "
  for _ in $(seq 100); do
    [ "$(thing at)" != "$at" ] && break
    sleep 0.1
  done
  [ "$(thing at)" != "$at" ] || fail "a drag of its body did not move it: $(last things)"
  [ "$(thing turned)" = "0,0,0,100" ] || fail "it turned: $(last things)"

  # it moves by itself while seen; under reduced motion it rests
  local n
  n=$(frames)
  sleep 0.5
  [ $(($(frames) - n)) -ge 15 ] || fail "the rain does not fall: $(($(frames) - n)) frames in half a second"
  point "to 100 1000"
  wtype m
  sleep 1
  rests "reduced motion"
  alive
  # after a restart it stands where it was left, with its model
  at=$(thing at)
  run
  await "kept over a restart" things " triangles "
  [ "$(thing at)" = "$at" ] || fail "not where it was left, $at: $(last things)"
}

checks sample "$@" -- sample
