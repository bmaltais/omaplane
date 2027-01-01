#!/usr/bin/env bash
# Several desktops of a flat desk, in hidden sessions: one desktop is the desk as it was, with no line in the
# plane's file; a new one by its key, empty, its windows' places kept; back and on by the keys; an app's icon goes
# to its desktop; the one in use is kept over a restart; closing one brings its window back. About 40 s a part.
# With OMAPLANE_BEFORE=/path/to/an/older/desk the part `one` also compares the two pictures.
#   tools/desktops.sh [OUT] [PART...]
# shellcheck disable=SC2329,SC2016
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
keeper=("${no_keeper[@]}")

entries() {
  entry test-alpha Alpha 'foot -o csd.preferred=none -o cursor.blink=no -a test-alpha -T Window sleep 600'
  entry test-bravo Bravo 'foot -o csd.preferred=none -o cursor.blink=no -a test-bravo -T Window sleep 600'
}

trial=(--do 'app.close console' --do 'look Glass' --do 'app.start test-alpha' --do 'app.start test-bravo')
apps_up() { await "both apps" plane "| slab.2 "; settle; }
shot() { point "to 1200 300"; settle; sleep 0.5; grim "$dir/$1.png"; }
super() { wtype -s 100 -M logo -M ctrl -k "$1" -m ctrl -m logo; settle; }
dock_app() { last dock | grep -o "\[$1:[0-9]*\*\? [0-9]*,[0-9]*\]" | grep -o '[0-9]*,[0-9]*\]' | tr ',]' '  '; }
saved() { cat "$XDG_STATE_HOME/omaplane/plane" 2>/dev/null; }

part_one() {
  run "${trial[@]}"
  apps_up
  shot now
  super Left
  has "the keys between desktops are nobody's with one" plane "keys="
  ! grep -q '^desktops:' "$dir/desk.log" || fail "a line about desktops with one"
  saved >"$dir/saved.txt"
  ! grep -q '@desktops' "$dir/saved.txt" || fail "the plane's file says desktops with one"
  [ -n "${OMAPLANE_BEFORE:-}" ] || return 0
  stop
  rm -rf "$XDG_STATE_HOME" "$XDG_CONFIG_HOME/omaplane"
  : >"$dir/desk.log"
  # (from its own folder: it reads its own looks there)
  pushd "$(dirname "$OMAPLANE_BEFORE")/.." >/dev/null
  "$OMAPLANE_BEFORE" --demo-sound --stats --app-wait 2 "${keeper[@]}" "${trial[@]}" >"$dir/desk.log" 2>&1 &
  desk=$!
  popd >/dev/null
  apps_up
  shot before
  # (the clock and the date in the top bar may have turned between the two)
  local n
  n=$(differ "$dir/now.png" "$dir/before.png" "1920x1040+0+40")
  say "one desktop against the one before: $n pixels differ under the top bar"
  [ "$n" = 0 ] || fail "one desktop is not as it was"
}

part_two() {
  run "${trial[@]}"
  apps_up
  local a b
  a=$(place slab.1) b=$(place slab.2)
  shot one
  super d
  await "a second desktop, in use" desktops "at 2 of 2"
  settle
  shot two
  [ "$(differ "$dir/one.png" "$dir/two.png" "1920x900+0+40")" -gt 10000 ] || fail "the windows are still seen on the new desktop"
  [ "$(place slab.1) $(place slab.2)" = "$a $b" ] || fail "switching moved a window"
  holds "the file says two" grep -q '@desktops count 2 at 1 stride 4040' "$XDG_STATE_HOME/omaplane/plane"
  super Left
  await "back" desktops "at 1 of 2"
  shot back
  say "back on the first: $(differ "$dir/one.png" "$dir/back.png" "1920x1040+0+40") pixels differ"
  # on an empty desktop no app has the keys, and Ctrl and an arrow go across as on the Mac
  super Right
  await "on again" desktops "at 2 of 2"
  press -M ctrl -k Left -m ctrl
  await "by Ctrl and an arrow, from an empty desktop" desktops "at 1 of 2"
  super Right
  await "and on once more" desktops "at 2 of 2"
  # an app's icon goes to its window's desktop
  # shellcheck disable=SC2046
  click $(dock_app Alpha)
  settle
  await "to Alpha's desktop" desktops "at 1 of 2"
  super Right
  await "on again" desktops "at 2 of 2"
  # over a restart the one in use is the one in use
  run --do 'app.close console' --do 'look Glass'
  await "still the second" desktops "at 2 of 2"
  settle
  super Left
  await "and the first is there" desktops "at 1 of 2"
  super F4
  await "closed" desktops "at 1 of 1"
  holds "no line left" sh -c '! grep -q @desktops "$XDG_STATE_HOME/omaplane/plane"'
}

checks desktops "$@" -- one two
