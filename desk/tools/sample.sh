#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329
# What a thing's app may bring of its own, with the made-up app (src/sample.blood), in a hidden sway: its sun is
# dragged along its arc by the pointer, and by the wheel and the arrows; its body moves it and the wheel sizes it;
# at rest under reduced motion nothing is drawn. Its feed, in a second session: the word it says appears and
# changes, comes again after the feed's process dies, is not taken from bytes that are no block, costs no frame
# while nothing sees it, and no process is left after the thing is closed or the desk is killed. In a third, the
# weather (apps/weather) in a made-up place without network: started from the search it plays; its rim, sun,
# blocks, the wheel and the keys set the hour; a click holds it; a double click steps into it; its body moves it; its settings change what it
# says; with an old forecast or none it says so. Pictures go to OUT.
#   tools/sample.sh [OUT]
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"

entries() {
  # it writes the made-up places the weather part reads
  [ -x ../apps/weather/build/check ] || (cd ../apps/weather && "${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood" build programs.weather.main -o build/check --release)
}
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

# turns reduced motion on, or off again, by the search
stand_still() {
  wtype -s 300 -d 15 /
  wtype -s 600 -d 15 'reduced motion' -k Return
  sleep 2
}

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
  stand_still
  rests "reduced motion"
  alive
  # after a restart it stands where it was left, with its model and its sun
  at=$(thing at) was=$(sun)
  run
  await "kept over a restart" things " triangles "
  [ "$(thing at)" = "$at" ] || fail "not where it was left, $at: $(last things)"
  [ "$(sun)" = "$was" ] || fail "its sun not where it was set, $was: $(last things)"
}

# the shown hour of the day, and the turn of the thing in degrees (clockwise from above)
hour() { last things | sed -n 's/.* word \(Now \)\{0,1\}\([0-9][0-9]\):.*/\2/p' | sed 's/^0//'; }
turn() { thing turned | awk -F, '{ a = 2 * atan2($3, $4) * 57.29578; printf "%.0f", a }'; }
# until the hour shown is $2, or $3 if given
shows() {
  for _ in $(seq 100); do
    [ "$(hour)" = "$2" ] || [ "$(hour)" = "${3:-$2}" ] && return 0
    sleep 0.1
  done
  fail "$1: not $2: $(last things)"
}
# the day plays: the sun goes on, over a land that stands
plays() { local was; was=$(sun); sleep 1; [ "$(sun)" != "$was" ] || fail "$1: it does not play: $(last things)"; }
stands() { local was; sleep 0.6; was=$(sun); sleep 1; [ "$(sun)" = "$was" ] || fail "$1: it plays: $(last things)"; }

part_weather() {
  local x y sx sy was h by edge at wx=$dir/wx now
  # the made-up flat country and no network: what is in the cache is all there is
  now=$(../apps/weather/build/check files "$wx" ../apps/weather/testdata flat-summer)
  mkdir -p "$HOME/.local/state/omarchy/settings" "$XDG_CACHE_HOME/omaplane/weather"
  cp "$wx/weather.json" "$HOME/.local/state/omarchy/settings/"
  cp "$wx"/forecast_* "$wx"/heights_* "$XDG_CACHE_HOME/omaplane/weather/"
  export OMAPLANE_WEATHER=1 OMAPLANE_WEATHER_NOW=$now https_proxy=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9 ALL_PROXY=http://127.0.0.1:9

  run --set 4 --times
  settle
  press /
  await "the search" front "shown true t 1.0 "
  press forecast
  has "found by its words" search "1 rows for [forecast]"
  wtype -k Return
  await "the weather" things "Made-up flat"
  sleep 1.5
  grim "$dir/weather.png"
  say "playing, us a frame, processor and card:" "$(grep '^thing frame' "$dir/desk.log" | tail -60 | awk '{ print $4 }' | sort -n | awk '{a[NR]=$1} END {print a[int(NR/2)], a[int(NR*0.95)]}')" "/" "$(grep '^thing frame' "$dir/desk.log" | tail -60 | awk '{ print $7 }' | sort -n | awk '{a[NR]=$1} END {print a[int(NR/2)], a[int(NR*0.95)]}')"
  plays "started"
  IFS=, read -r x y <<<"$(thing at)"
  IFS=' ' read -r x y <<<"$(at "$x" "$y")"

  click "$x" $((y - 40))
  stands "a click on the land"
  h=$(hour)
  wtype -k Right
  shows "Right" $(((h + 1) % 24))
  wtype -k Left
  shows "Left" "$h"
  edge=$(thing edge)
  point "to $x $((y - 40))"
  point "wheel 1"
  shows "the wheel over the land" $(((h + 1) % 24))
  [ "$(thing edge)" = "$edge" ] || fail "the wheel over the land sized it: $(last things)"

  # the sun under the pointer: to the right is later, as the land stands
  h=$(hour)
  IFS=, read -r sx sy <<<"$(sun)"
  sleep 0.5
  was=$(thing turned)
  point "to $sx $sy"
  point down
  point "to $((sx + 60)) $((sy + 10))"
  point "to $((sx + 120)) $((sy + 40))"
  sleep 0.3
  by=$((($(hour) - h + 24) % 24))
  [ "$by" -ge 1 ] && [ "$by" -le 9 ] || fail "the sun dragged to the right: from $h, not later: $(last things)"
  [ "$(thing turned)" = "$was" ] || fail "the sun dragged: the land turned: $was $(last things)"
  point up

  # the rim taken at the front and led a quarter round to the left: what was taken stays under the pointer, and
  # the hour at the front is six later (earlier ones end at now); the land stands
  sleep 0.8
  h=$(hour) was=$(turn)
  drag "$x" $((y + 185)) $((x - 185)) "$y"
  shows "the rim dragged a quarter" $(((h + 6) % 24))
  sleep 0.3
  awk -v a="$was" -v b="$(turn)" 'BEGIN { d = (b - a + 720) % 360; if (d > 180) d -= 360; exit !(d == 0) }' || fail "the rim dragged: the land turned: $was to $(turn)"
  # a click on a block a quarter to the right of the front, six hours later
  h=$(hour)
  click $((x + 185)) "$y"
  shows "a block clicked" $(((h + 6) % 24))
  grim "$dir/weather-set.png"

  # Space lets it play; a touch holds it for some seconds, then it plays on
  wtype -k space
  plays "Space"
  point "to $x $((y - 40))"
  point "wheel -1"
  stands "just touched"
  sleep 3
  plays "a while after the last touch"

  # a double click steps into it: its HUD is there, the timeline and D set the hour, Esc is back as it was
  was=$(view)
  double "$x" $((y - 40))
  await "stepped into" weather.day "shown true t 1.0 "
  IFS=, read -r sx sy by _ <<<"$(last weather.day | sed 's/.* panel \([0-9,]*\).*/\1/')"
  drag $((sx + 40)) $((sy + 70)) $((sx + by / 2)) $((sy + 70))
  await "its timeline dragged half along" weather.day "at 12.0"
  wtype -k d
  await "D is an hour on" weather.day "at 13.0"
  grim "$dir/weather-inside.png"
  inside=$(view)
  point "to 200 400"
  point "wheel 1"
  sleep 0.6
  [ "$(view)" != "$inside" ] || fail "the wheel off the land did not bring it nearer: $inside"
  wtype -s 100 -k Escape
  until_ "out again, the view as it was" "$was"
  sleep 0.6 # the flight back

  # a drag of the land from its front to its right spins it a quarter, the hour stays; its outline moves it
  h=$(hour) was=$(turn)
  drag "$x" $((y + 100)) $((x + 100)) "$y"
  sleep 0.3
  awk -v a="$was" -v b="$(turn)" 'BEGIN { d = (b - a + 720) % 360; if (d > 180) d -= 360; exit !(d > -96 && d < -84) }' || fail "the land did not follow the pointer: $was to $(turn)"
  shows "the land spun" "$h" $(((h + 1) % 24))
  at=$(thing at)
  drag $((x + 214)) "$y" $((x + 274)) $((y - 40))
  for _ in $(seq 50); do
    [ "$(thing at)" != "$at" ] && break
    sleep 0.1
  done
  [ "$(thing at)" != "$at" ] || fail "a drag of its outline did not move it: $(last things)"
  # at its edge the wheel sizes it, as any thing
  IFS=, read -r x y <<<"$(thing at)"
  IFS=' ' read -r x y <<<"$(at "$x" "$y")"
  edge=$(thing edge)
  point "to $((x + 214)) $y"
  point "wheel 1"
  for _ in $(seq 50); do
    [ "$(thing edge)" != "$edge" ] && break
    sleep 0.1
  done
  [ "$(thing edge)" != "$edge" ] || fail "the wheel at its edge did not size it: $(last things)"

  point "to 100 1000"
  stand_still
  rests "the weather under reduced motion"
  stand_still
  alive

  run --set 4 --do 'setting.set weather.temperature 2' --do 'setting.set weather.wind 3' --do 'setting.set weather.clock 2'
  await "Fahrenheit" things "°F"
  await "metres a second" things " m/s "
  await "a clock of twelve" things "m   "

  # what was kept is old and there is no network: it says both
  touch -d "@$((now - 4 * 3600))" "$XDG_CACHE_HOME"/omaplane/weather/*
  run --set 4
  await "an old forecast" things "4 h old · no network"

  # nothing kept and no network: it says so
  rm -r "$XDG_CACHE_HOME/omaplane/weather"
  run --set 4
  await "without anything" things "No network yet"
  grim "$dir/weather-nothing.png"
}

checks sample "$@" -- sample feed weather
