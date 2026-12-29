#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329
# What a thing's app may bring of its own, with the made-up app (src/sample.blood), in a hidden sway: its sun is
# dragged along its arc by the pointer, and by the wheel and the arrows; its body moves it and the wheel sizes it;
# at rest under reduced motion nothing is drawn. Its feed, in a second session: the word it says appears and
# changes, comes again after the feed's process dies, is not taken from bytes that are no block, costs no frame
# while nothing sees it, and no process is left after the thing is closed or the desk is killed. Pictures go to OUT.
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

# the number in the word the feed says, the process of the last feed started, and how many were
news() { last things | sed -n 's/.* word news:\([0-9]*\).*/\1/p'; }
feed_pid() { sed -n 's/^desk: feed sample: started, process \([0-9]*\)$/\1/p' "$dir/desk.log" | tail -1; }
feeds() { grep -c 'feed sample: started' "$dir/desk.log" || true; }
# until the word says a later number than $2; what was done
later() {
  local n
  for _ in $(seq 100); do
    n=$(news)
    [ -n "$n" ] && [ "$n" -gt "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: no news after $2: $(last things) $(tail -3 "$dir/desk.log")"
}
started() { # what, how many feeds by now
  for _ in $(seq 100); do
    [ "$(feeds)" -ge "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: $(tail -3 "$dir/desk.log")"
}
# whether process $1 runs (one that has ended and waits to be collected does not)
runs() { [ -e "/proc/$1" ] && ! grep -q '^State:.*Z' "/proc/$1/status" 2>/dev/null; }

part_feed() {
  local x y n pid
  export OMAPLANE_SAMPLE=1 OMAPLANE_SAMPLE_DIE=$dir/die OMAPLANE_SAMPLE_NONSENSE=$dir/nonsense
  run --do 'thing.start sample'
  await "the feed's word" things " word news:"
  later "the word changes" "$(news)"
  grim "$dir/feed.png"
  pid=$(feed_pid)
  runs "$pid" || fail "no feed process: $(tail -3 "$dir/desk.log")"
  [ "$(tr '\0' ' ' <"/proc/$pid/cmdline")" = "desk --feed sample " ] || fail "what runs is no feed"

  touch "$dir/die"
  logged "the feed died" "$(log)" "feed sample: ended; again in 1 s"
  started "started again after its death" 2
  later "news after its death" "$(news)"
  [ ! -e "/proc/$pid" ] || fail "the dead feed was not collected"

  pid=$(feed_pid)
  touch "$dir/nonsense"
  logged "nonsense refused" "$(log)" "feed sample: not a block .*; again in 2 s"
  started "started again after its nonsense" 3
  later "news after its nonsense" "$(news)"
  grep -q '^things:.*word this' "$dir/desk.log" && fail "nonsense was taken: $(last things)"
  [ ! -e "/proc/$pid" ] || fail "the feed that wrote nonsense is still there"

  # minimised, the news is taken in and nothing is drawn for it
  IFS=, read -r x y <<<"$(thing seen)"
  click "$x" $((y + 90))
  wtype -M alt -k p -m alt
  settle
  grim "$dir/minimised.png"
  n=$(news)
  # longer than the feed's half second, so a block is taken in meanwhile
  rests "a minimised thing with a feed"
  # a click on its tile brings it back
  IFS=' ' read -r x y <<<"$(at $(($(of thing.1 1) + 60)) $(($(of thing.1 2) + 48)))"
  click "$x" "$y"
  later "brought back with the news taken in" $((n + 1))
  # the view has gone to it; a press on its body focuses it
  IFS=, read -r x y <<<"$(thing seen)"
  click "$x" $((y + 90))

  pid=$(feed_pid)
  wtype -M ctrl -k w -m ctrl
  logged "stopped with its last thing" "$(log)" "feed sample: stopped"
  for _ in $(seq 50); do
    [ -e "/proc/$pid" ] || break
    sleep 0.1
  done
  [ ! -e "/proc/$pid" ] || fail "a feed process is left after the thing was closed"

  run --do 'thing.start sample'
  await "the feed again" things " word news:"
  pid=$(feed_pid)
  runs "$pid" || fail "no feed process: $(tail -3 "$dir/desk.log")"
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  desk=
  for _ in $(seq 50); do
    runs "$pid" || break
    sleep 0.1
  done
  ! runs "$pid" || fail "the feed outlived the desk that was killed"
}

part_sample() {
  local x y sx sy was edge at
  # one block and then quiet, so that the desk can be seen to rest
  export OMAPLANE_SAMPLE=1 OMAPLANE_SAMPLE_EVERY=3600000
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
  # the search finds the action
  wtype -s 300 -d 15 /
  wtype -s 600 -d 15 'reduced motion' -k Return
  sleep 2
  rests "reduced motion"
  alive
  # after a restart it stands where it was left, with its model and its sun
  at=$(thing at) was=$(sun)
  run
  await "kept over a restart" things " triangles "
  [ "$(thing at)" = "$at" ] || fail "not where it was left, $at: $(last things)"
  [ "$(sun)" = "$was" ] || fail "its sun not where it was set, $was: $(last things)"
}

checks sample "$@" -- sample feed
