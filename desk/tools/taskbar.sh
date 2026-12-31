#!/usr/bin/env bash
# A bar over the whole width of the bottom edge, as Skylight has it (looks/bars/skylight-dock.toml), by
# a real pointer in one hidden session: where it and its pieces lie, in the middle and at the left, kept over a
# restart; what a press on Start, on an app and on the clock does; the month and the quick settings over it, and the
# ways they close; an app's menu and the bar's own open over it; a
# filled window ends on it; it hides by itself; and nothing is drawn at rest. About 80 s.
#   tools/taskbar.sh [OUT]
# shellcheck disable=SC2329,SC2016
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
keeper=("${no_keeper[@]}")

entries() {
  entry test-alpha Alpha 'foot -o csd.preferred=none -a test-alpha -T Alpha sleep 600'
  entry test-bravo Bravo 'foot -o csd.preferred=none -a test-bravo -T Bravo sleep 600'
  # one has a picture, for the key held down
  magick -size 48x48 xc:'#20a060' "$out/bravo.png"
  printf 'Icon=%s\n' "$out/bravo.png" >>"$out/data/applications/test-bravo.desktop"
}

# x y of the piece $1, and of the app's key $1
piece() { last dock | grep -o "{$1 [0-9]*,[0-9]*" | grep -o '[0-9]*,[0-9]*' | tr ',' ' '; }
app() { last dock | grep -o "\[$1:[0-9]*\*\? [0-9]*,[0-9]*\]" | grep -o '[0-9]*,[0-9]*\]' | tr ',]' '  '; }
# shellcheck disable=SC2046
press_on() { click $($1 "$2"); settle; }
aside() { point "to 1200 400"; settle; }
shot() { aside; grim "$dir/$1.png"; }
# the month's spot $1, and its title
spot() { last clock | grep -o "\[$1 [0-9]*,[0-9]*\]" | grep -o '[0-9]*,[0-9]*' | tr ',' ' '; }
titled() { last clock | sed -n 's/.* month \[\([^]]*\)\].*/\1/p'; }

part_bar() {
  local x y build_at
  local trial=(--do 'app.close console' --do 'look Skylight' --do 'app.start test-alpha' --do 'app.start test-bravo')
  run "${trial[@]}"
  await "the bar and both apps" dock "[Bravo:1"
  await "its pieces" dock "{clock "
  settle
  has "the whole width, 48 high, on the bottom edge" dock "panel 0,1032,1920,48"
  # Start and the two apps as one group in the screen's middle: 44 each
  has "Start in the middle" dock "{start 916,1056 44}"
  has "the apps beside it" dock "[Alpha:1 960,1056] [Bravo:1 1004,1056]"
  shot middle
  # which app is in use has the wide mark: the picture changes with it
  press_on app Alpha
  shot alpha
  [ "$(differ "$dir/middle.png" "$dir/alpha.png" "132x48+894+1032")" -gt 0 ] || fail "the mark does not follow the app in use"
  rests "the bar"

  # a right click on the bar beside all opens its menu over it, and from there the settings, where the alignment is
  point "to 400 1056"
  point rdown
  point rup
  await "the bar's menu" menu "Taskbar settings"
  settle
  grim "$dir/own-menu.png"
  last menu >"$dir/own-menu.txt"
  wtype -s 100 -k Down -k Return
  await "the settings window, on the alignment" system "set:dock.align "
  settle
  grim "$dir/settings.png"
  # the choice takes effect at once and is kept
  wtype -s 100 -k Left
  await "at the left" dock "{start 22,1056 44}"
  has "the apps beside it" dock "[Alpha:1 66,1056] [Bravo:1 110,1056]"
  settle
  grim "$dir/settings-left.png"
  grep -qx 'dock.align = Left' "$XDG_CONFIG_HOME/omaplane/settings.conf" || fail "not kept: $(cat "$XDG_CONFIG_HOME/omaplane/settings.conf")"

  # again, at night: the alignment is still the person's
  run --change app.night=1 "${trial[@]}"
  await "both apps again" dock "[Bravo:1"
  await "still at the left" dock "{start 22,1056 44}"
  press_on app Alpha
  shot night-left

  # a filled window ends at the bar's top edge (the one in use: its title bar is not under the other)
  local used bx by bw
  used=$(plane | sed 's/.* focus=\([a-z]*\.[0-9]*\) .*/\1/')
  bx=$(of "$used" 1) by=$(of "$used" 2) bw=$(of "$used" 3)
  build_at=$(place "$used")
  read -r x y <<<"$(at "$bx" "$by")"
  double $((x + bw / 2)) $((y - 16))
  settle
  shot filled
  [ "$(place "$used")" != "$build_at" ] || fail "not filled: $(plane)"
  echo "taskbar: filled window $(place "$used"), was $build_at"
  # an app's menu stands over the bar, on the screen
  read -r x y <<<"$(app Alpha)"
  point "to $x $y"
  point rdown
  point rup
  await "the menu of a key" menu "open true"
  settle
  grim "$dir/menu.png"
  last menu >"$dir/menu.txt"
  grep -q "Pin to taskbar" "$dir/menu.txt" || fail "the menu's words: $(cat "$dir/menu.txt")"
  wtype -s 100 -k Escape
  settle
  # the clock opens the month over the bar: a pane 336 wide, 12 from the right edge and over the bar
  press_on piece clock
  await "the month" clock "open true far 1.0 "
  has "where the month lies" clock "pane 1572,610,336,410 "
  settle
  grim "$dir/month.png"
  last clock >"$dir/month.txt"
  rests "the open month"
  local was
  was=$(titled)
  press_on spot after
  [ "$(titled)" != "$was" ] || fail "the month does not turn: $(last clock)"
  press_on spot today
  [ "$(titled)" = "$was" ] || fail "its title does not go back to today's month: $(last clock)"
  click 400 400
  await "a press beside closes the month" clock "shown false"
  settle
  press_on piece clock
  await "the month again" clock "open true far 1.0 "
  wtype -s 100 -k Escape
  await "Esc closes the month" clock "shown false"
  settle
  press_on piece clock
  await "and again" clock "open true far 1.0 "
  press_on piece clock
  await "its key closes it" clock "shown false"
  settle
  # network and sound, one key: the quick settings, over the bar. No command of the computer runs here, so only
  # what needs none is in it (tools/control.sh has the rest)
  press_on piece quick
  await "the quick settings" control "open true far 1.0 "
  # 360 wide, 12 from the right edge and over the bar, as high as what is in it
  local py ph
  read -r py ph <<<"$(last control | sed -n 's/.* panel 1548,\([0-9]*\),360,\([0-9]*\) .*/\1 \2/p')"
  [ $((${py:-0} + ${ph:-0})) = 1020 ] || fail "where the quick settings lie: $(last control)"
  settle
  grim "$dir/quick.png"
  rests "the open quick settings"
  click 400 400
  await "a press beside closes them" control "shown false"
  settle
  press_on piece quick
  await "them again" control "open true far 1.0 "
  wtype -s 100 -k Escape
  await "Esc closes them" control "shown false"
  settle
  # Start opens the pane of apps (tools/start.sh tries what is in it)
  press_on piece start
  await "the pane of apps" launcher "shown true"
  grim "$dir/start.png"
  wtype -s 100 -k Escape
  settle

  # by day and by night: a second window of an app shows a second edge on its plate, a key held down a smaller
  # picture, and the gap between two keys (980 to 984) is the keys'
  for n in 0 1; do
    run --change "app.night=$n" "${trial[@]}" --do 'app.start test-alpha'
    await "two windows of Alpha" dock "[Alpha:2"
    await "its pieces" dock "{clock "
    settle
    press_on app Alpha
    shot "group-$n"
    read -r x y <<<"$(app Bravo)"
    point "to $x $y"
    settle
    grim "$dir/pointed-$n.png"
    point down
    settle
    grim "$dir/pressed-$n.png"
    point up
    [ "$(differ "$dir/pointed-$n.png" "$dir/pressed-$n.png" "26x26+$((x - 13))+1043")" -gt 0 ] || fail "the picture of a key held down does not shrink"
    aside
    press_on app Bravo
    shot "bravo-$n"
    read -r x y <<<"$(app Alpha)"
    click $((x + 21)) 1056
    settle
    shot "gap-$n"
    [ "$(differ "$dir/bravo-$n.png" "$dir/gap-$n.png" "220x48+$((x - 60))+1032")" -gt 0 ] || fail "a press in the gap reaches no key"
  done

  # it hides by itself and comes at the edge
  run "${trial[@]}" --do 'setting.set dock.show 2' --do 'setting.set dock.align 1'
  aside
  await "hidden" dock "shown false"
  point "to 960 1079"
  await "back at the edge" dock "shown true"
  alive
}

checks taskbar "$@" -- bar
