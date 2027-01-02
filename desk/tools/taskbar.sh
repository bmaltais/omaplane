#!/usr/bin/env bash
# A bar over the whole width of the bottom edge, as Skylight has it (looks/bars/skylight-dock.toml), by
# a real pointer in one hidden session: where it and its pieces lie, in the middle and at the left, kept over a
# restart; what a press on Start, on an app and on the clock does; the month and the quick settings over it, and the
# ways they close; an app's menu and the bar's own open over it; a
# filled window ends on it; it hides by itself; the cards and names over a resting pointer; and nothing is drawn at
# rest. About 110 s.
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
  # Start, the search field, all windows and the two apps as one group in the screen's middle: 760 to 1160
  has "Start in the middle, the field, then the key of all windows" dock "{start 782,1056 44} {search 916,1056 224} {task_view 1050,1056 44}"
  has "the apps beside them" dock "[Alpha:1 1094,1056] [Bravo:1 1138,1056]"
  shot middle
  # which app is in use has the wide mark: the picture changes with it
  press_on app Alpha
  shot alpha
  [ "$(differ "$dir/middle.png" "$dir/alpha.png" "100x48+1072+1032")" -gt 0 ] || fail "the mark does not follow the app in use"
  rests "the bar"

  # a right click on the bar beside all opens its menu over it, and from there the settings, where the alignment is
  point "to 400 1056"
  point rdown
  point rup
  await "the bar's menu" menu "Taskbar settings"
  settle
  grim "$dir/own-menu.png"
  last menu >"$dir/own-menu.txt"
  # the activity monitor's row is over it, where that is installed
  ! command -v btop >/dev/null || has "the activity monitor's row" menu "Task Manager"
  wtype -s 100 -k Up -k Return
  await "the settings window, on the alignment" system "set:dock.align "
  settle
  grim "$dir/settings.png"
  # the choice takes effect at once and is kept
  wtype -s 100 -k Left
  await "at the left" dock "{start 22,1056 44}"
  has "the apps beside it" dock "{search 156,1056 224} {task_view 290,1056 44}"
  has "the apps after it" dock "[Alpha:1 334,1056] [Bravo:1 378,1056]"
  settle
  grim "$dir/settings-left.png"
  grep -qx 'look.Skylight.dock.align = Left' "$XDG_CONFIG_HOME/omaplane/settings.conf" || fail "not kept: $(cat "$XDG_CONFIG_HOME/omaplane/settings.conf")"

  # smaller buttons: a key every 36 in place of 44, the bar as high
  run --change dock.small=1 "${trial[@]}"
  await "both apps, smaller" dock "[Bravo:1"
  settle
  has "the apps closer together (still at the left)" dock "[Alpha:1 330,1056] [Bravo:1 366,1056]"
  has "the bar as high" dock "panel 0,1032,1920,48"
  shot small

  # again, at night: the alignment is still the person's
  run --change app.night=1 "${trial[@]}"
  await "both apps again" dock "[Bravo:1"
  await "still at the left" dock "{start 22,1056 44}"
  press_on app Alpha
  shot night-left

  # the search: a field, a sign alone, or nothing, as its setting says
  run "${trial[@]}" --do 'setting.set dock.align 1'
  await "the field" dock "{search 916,1056 224}"
  press_on piece search
  await "the field opens the pane of apps" launcher "shown true"
  settle
  wtype -s 100 zq
  settle
  grim "$dir/searched.png"
  last launcher >"$dir/searched.txt"
  grep -q " found " "$dir/searched.txt" || fail "the keys are not in the pane's field: $(cat "$dir/searched.txt")"
  wtype -s 100 -k Escape
  settle
  # the choice is on the Taskbar's page of Settings, for the hand
  run "${trial[@]}" --do 'settings dock.align'
  settle
  shot settings-taskbar
  run "${trial[@]}" --do 'setting.set dock.search 1'
  await "a sign alone" dock "{search 916,1056 44} {task_view 960,1056 44}"
  shot search-icon
  run "${trial[@]}" --do 'setting.set dock.search 2'
  await "no search" dock "{start 894,1056 44} {task_view 938,1056 44}"
  no_search=$(last dock | grep -c '{search ' || true)
  [ "$no_search" = 0 ] || fail "a hidden search has a key: $(last dock)"
  run --change app.night=1 "${trial[@]}"
  await "by night" dock "[Bravo:1"
  settle
  shot night-middle
  run "${trial[@]}" --do 'setting.set dock.search 0' --do 'setting.set dock.align 0'
  await "at the left again" dock "{search 156,1056 224}"
  press_on app Alpha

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
  # the clock opens the month over the bar: a pane 336 wide, 12 from the right edge and over the bar, its Focus session under the dates
  press_on piece clock
  await "the month" clock "open true far 1.0 "
  has "where the month lies" clock "pane 1572,562,336,458 "
  settle
  grim "$dir/month.png"
  # the Focus foot is drawn on the ground under the head, not under it: its keys and words are in the picture
  [ "$(magick "$dir/month.png" -crop 300x30+1590+980 +repage -format '%k' info:)" -gt 1 ] || fail "the month's foot is not drawn"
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
    # (the list is shut first: the press that shuts one reaches no key, and its shadow would pass for a difference)
    press -k Escape; settle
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

# the object with the keys
# Alt and the key above Tab with the pane of cards, and the key of all windows
held() { wtype -s 100 -M alt -k grave "$@" -m alt & }
# the title of the window in use, and the other app's
title() { plane | grep -o "| $(focused) running[^|]*" | sed 's/.*title=\([A-Za-z]*\).*/\1/'; }
other() { if [ "$1" = Alpha ]; then echo Bravo; else echo Alpha; fi; }
part_switch() {
  local x y was cur wide
  run --do 'app.close console' --do 'look Skylight' --do 'app.start test-alpha' --do 'app.start test-bravo'
  await "the bar and both apps" dock "[Bravo:1"
  await "its pieces" dock "{task_view "
  settle
  was=$(focused)
  wtype -s 100 -M alt -k grave -m alt
  settle
  [ "$(focused)" != "$was" ] || fail "a tap does not go to the one used before: $(plane)"
  ! grep -q '^menu:.*kind switch' "$dir/desk.log" || fail "a tap flashed the pane up"
  cur=$(title)
  held -s 2500 -k grave -s 1200 -k Left -s 1200
  await "held: the pane" menu "kind switch"
  has "the one used before is chosen" menu "lit $(other "$cur")"
  settle
  x=$(frames)
  sleep 0.6
  [ "$(frames)" = "$x" ] || fail "the pane draws while all is still: $x frames, then $(frames)"
  grim "$dir/pane.png"
  await "again: the next" menu "lit $cur"
  await "an arrow back" menu "lit $(other "$cur")"
  await "let go: gone" menu "open false"
  settle
  was=$(focused)
  held -s 1200 -k Escape -s 300
  wait $!
  settle
  [ "$(focused)" = "$was" ] || fail "Esc changed the window in use: $was, is $(focused)"
  has "Esc: gone" menu "open false"
  cur=$(title)
  held -s 4000
  await "held again" menu "open true kind switch"
  settle
  read -r x y <<<"$(last menu | grep -o "\[row $(other "$cur") [0-9]*,[0-9]*" | grep -o '[0-9]*,[0-9]*' | tr , ' ')"
  was=$(focused)
  click "${x:-0}" "${y:-0}"
  await "a press on a card" menu "open false"
  settle
  [ "$(focused)" != "$was" ] || fail "a press on a card does not go there: $(plane)"
  wait $!
  # a minimised one is in the walk and comes back (minimised by the key in its title bar)
  was=$(focused)
  read -r x y wide <<<"$(plane | grep -o "| $was running[^|]*" | sed 's/.* at=\([0-9]*\),\([0-9]*\) size=\([0-9]*\)x.*/\1 \2 \3/')"
  click $((x + wide - 115)) $((y - 16))
  settle
  [ "$(focused)" != "$was" ] || fail "not minimised: $(plane)"
  wtype -s 100 -M alt -k grave -m alt
  await "a minimised one comes back" plane "keys=$was "
  settle

  press_on piece task_view
  await "the key opens all windows" windows "up true rest true"
  settle
  has "the taskbar stays" dock "panel 0,1032,1920,48"
  grim "$dir/windows.png"
  read -r x y <<<"$(last windows | grep -o '\[[^]]* [0-9]*,[0-9]*,[0-9]*,[0-9]*\]' | head -1 | grep -o '[0-9]*,[0-9]*,[0-9]*,[0-9]*' | awk -F, '{print int($1+$3/2), int($2+$4/2)}')"
  point "to $x $y"
  settle
  grim "$dir/ringed.png"
  press_on piece task_view
  await "the key leaves it" windows "up false"
  settle
  has "and does not open it again" windows "up false"
}

focused() { plane | sed 's/.* focus=\([a-z]*\.[0-9]*\) .*/\1/'; }

# What shows over a key the pointer rests on: a card a window, live, and else the key's name.
part_tips() {
  local x y
  local trial=(--do 'app.close console' --do 'look Skylight' --do 'app.start test-alpha' --do 'app.start test-bravo' --do 'app.start test-alpha')
  # with agents let in, the desk says so for a moment: the tip of a piece comes after it as ever
  run --agents all "${trial[@]}"
  await "its pieces" dock "{clock "
  # the word is there 5 s
  sleep 6
  aside
  settle
  grim "$dir/no-tip.png"
  point "to $(piece clock)"
  await "the clock's name" tips "name at "
  settle
  grim "$dir/tip.png"
  local tx ty tw th
  read -r tx ty tw th <<<"$(last tips | sed -n 's/.*name at \([0-9]*\),\([0-9]*\) \([0-9]*\)x\([0-9]*\) .*/\1 \2 \3 \4/p')"
  [ "$(differ "$dir/no-tip.png" "$dir/tip.png" "${tw}x$th+$tx+$ty")" -gt $((tw * th / 2)) ] || fail "the tip is not drawn after the desk has said something: $(last tips)"
  run "${trial[@]}"
  await "two windows of Alpha" dock "[Alpha:2"
  await "its pieces" dock "{clock "
  aside
  point "to 1094 1056"
  await "the cards of two windows" tips "cards at 877,862 434x158 windows 2 "
  settle
  grim "$dir/cards-two.png"
  rests "the cards at rest"
  # another key with a window: at once, and the key under them
  point "to 1138 1056"
  sleep 0.15
  has "the other key's card at once" tips "cards at 1030,862 217x158 windows 1 "
  # up to the card: it stays, is lit and has its close key
  point "to 1138 940"
  sleep 0.6
  has "the card stays under the pointer" tips "cards at 1030,862 217x158"
  grim "$dir/card-pointed.png"
  point "to 1230 882"
  sleep 0.2
  grim "$dir/card-close.png"
  # off them: gone after the grace
  point "to 400 400"
  await "gone" tips "nothing"
  # a press on a card goes to its window
  press_on app Bravo
  local bravo
  bravo=$(focused)
  aside
  point "to 1094 1056"
  await "both cards" tips "windows 2 "
  point "to 984 940"
  point down
  point up
  await "gone with the press" tips "nothing"
  settle
  [ "$(focused)" != "$bravo" ] || fail "a press on a card does not go to its window: $(plane)"
  # a minimised one too
  press_on app Bravo
  wtype -s 100 -M logo -k m -m logo
  settle
  [ "$(focused)" != "$bravo" ] || fail "Bravo is not minimised: $(plane)"
  aside
  point "to 1138 1056"
  await "the card of a minimised window" tips "cards at 1030,862 217x158 windows 1 "
  settle
  grim "$dir/card-minimised.png"
  point "to 1138 940"
  point down
  point up
  settle
  [ "$(focused)" = "$bravo" ] || fail "a press on its card does not bring it back: $(plane)"
  # the close key closes that window, and the other card stays
  aside
  point "to 1094 1056"
  await "two cards once more" tips "windows 2 "
  point "to 1074 882"
  sleep 0.2
  point down
  point up
  await "one window of Alpha closed" dock "[Alpha:1"
  alive

  # more windows than cards fit: a list of titles, here by a bar file of one's own that asks for huge cards
  mkdir -p "$XDG_CONFIG_HOME/omaplane/bars"
  printf '[bar]\npreview_wide = 2000\npreview_picture_wide = 1983\npreview_least = 1000\n' >"$XDG_CONFIG_HOME/omaplane/bars/skylight-dock.toml"
  run "${trial[@]}"
  await "two windows of Alpha" dock "[Alpha:2"
  await "its pieces" dock "{clock "
  aside
  point "to 1094 1056"
  await "a list" tips "list at 12,956 1896x64 windows 2 "
  point "to 1094 970"
  sleep 0.3
  grim "$dir/list.png"
  rm "$XDG_CONFIG_HOME/omaplane/bars/skylight-dock.toml"
  # names: of the keys without windows, after a wait
  for n in 0 1; do
    run --change "app.night=$n" "${trial[@]}"
    await "two windows of Alpha" dock "[Alpha:2"
    await "its pieces" dock "{clock "
    aside
    read -r x y <<<"$(piece start)"
    point "to $x $y"
    sleep 0.5
    has "not at once" tips "nothing"
    await "Start's name" tips "name at"
    last tips >"$dir/tip-$n.txt"
    settle
    grim "$dir/tip-$n.png"
    point "to 1094 1056"
    await "cards" tips "windows 2 "
    settle
    grim "$dir/cards-$n.png"
    point "to 400 400"
    await "gone" tips "nothing"
  done
  alive
}

# x y of the middle of card $1 in the tips
card() { last tips | awk -F' \\| ' -v n="$1" '{split($(n + 1), c, /[, x]/); printf "%d %d", c[1] + c[3] / 2, c[2] + c[4] / 2}'; }

# a snap group is a further card of each of its apps, and its press brings all of it forward
part_group() {
  local x y
  run --do 'app.close console' --do 'look Skylight' --do 'app.start test-alpha' --do 'app.start test-bravo' --do 'app.start test-alpha' \
    --do 'app.move slab.1 100 200' --do 'app.move slab.2 650 300' --do 'app.move slab.3 1200 400'
  await "two windows of Alpha" dock "[Alpha:2"
  await "its pieces" dock "{clock "
  sleep 1.5
  settle
  click 250 350
  await "the first has the keys" plane "keys=slab.1 "
  # two halves by the keys and the offer
  press -M logo -k Left -m logo
  await "a half, and the offer" menu "kind assist"
  settle
  read -r x y <<<"$(last menu | grep -oE 'row Bravo [0-9]+,[0-9]+' | grep -oE '[0-9]+,[0-9]+$' | tr , ' ')"
  click "$x" "$y"
  await "the other half is taken" menu "open false"
  settle
  shot group-tiled
  # the third over both, by its card
  # shellcheck disable=SC2046
  point "to $(app Alpha)"
  await "Alpha's two windows and the group" tips "windows 3 "
  settle
  grim "$dir/group-cards.png"
  # shellcheck disable=SC2046
  point "to $(card 3)"
  sleep 0.5
  grim "$dir/group-pointed.png"
  # shellcheck disable=SC2046
  click $(card 2)
  await "the third has the keys" plane "keys=slab.3 "
  shot group-under
  [ "$(differ "$dir/group-tiled.png" "$dir/group-under.png" "1920x1000+0+0")" -gt 0 ] || fail "the third does not lie over the halves"
  # shellcheck disable=SC2046
  point "to $(app Bravo)"
  await "Bravo's window and the group" tips "windows 2 "
  settle
  # shellcheck disable=SC2046
  click $(card 2)
  await "the app's window of the group has the keys" plane "keys=slab.2 "
  shot group-forward
  [ "$(differ "$dir/group-tiled.png" "$dir/group-forward.png" "1920x1000+0+0")" = 0 ] || fail "not both came forward as they were"
  alive
}

# What is near Windows' in details: the jump list, the new window's place, the names of a title bar's keys, its menu,
# a card that clears the other windows, the bell, and the pointer.
part_near() {
  local x y w h ax ay bx by
  local trial=(--do 'app.close console' --do 'look Skylight' --do 'app.start test-alpha' --do 'app.start test-bravo' --do 'app.start test-bravo')
  run "${trial[@]}"
  await "the bar and both apps" dock "[Bravo:2"
  await "its pieces" dock "{clock "
  settle
  # the second window of an app opens 26 right and down of the first
  read -r ax ay <<<"$(plane | grep -o '| [a-z]*\.[0-9]* running[^|]*' | sed -n '2s/.* at=\([0-9]*\),\([0-9]*\) .*/\1 \2/p')"
  read -r bx by <<<"$(plane | grep -o '| [a-z]*\.[0-9]* running[^|]*' | sed -n '3s/.* at=\([0-9]*\),\([0-9]*\) .*/\1 \2/p')"
  [ "$((bx - ax)),$((by - ay))" = "26,26" ] || fail "where a second window opens: $ax,$ay then $bx,$by: $(plane)"
  # the jump list: the app's picture and name, pin, close
  read -r x y <<<"$(app Bravo)"
  point "to $x $y"
  point rdown
  point rup
  await "the jump list" menu "row Close all windows"
  has "its first row is the app's name" menu "row Bravo "
  settle
  grim "$dir/jump.png"
  last menu >"$dir/jump.txt"
  press -k Escape
  # Start's name is 46 wide
  aside
  read -r x y <<<"$(piece start)"
  point "to $x $y"
  await "Start's name" tips "46x32"
  settle
  grim "$dir/start-name.png"
  # a title bar's key says its name under the pointer
  aside
  read -r x y <<<"$(at "$bx" "$by")"
  w=696
  point "to $((x + w - 23)) $((y - 16))"
  await "the name of the close key" tips "name at"
  settle
  grim -c "$dir/caption.png"
  # the pointer itself, white edged black
  point "to $((x + 200)) $((y - 16))"
  settle
  grim -c "$dir/pointer.png"
  point rdown
  point rup
  await "the title bar's menu" menu "row Close "
  settle
  grim "$dir/title-menu.png"
  press -k Escape
  # a card under the pointer shows its window alone
  aside
  read -r x y <<<"$(app Bravo)"
  point "to $x $y"
  await "the cards" tips "windows 2 "
  settle
  grim "$dir/cards.png"
  read -r x y <<<"$(last tips | sed -n 's/[^|]*| \([0-9]*\),\([0-9]*\) \([0-9]*\)x\([0-9]*\).*/\1 \2/p')"
  point "to $((x + 60)) $((y + 80))"
  settle
  grim "$dir/peek.png"
  [ "$(differ "$dir/cards.png" "$dir/peek.png" "1920x820+0+0")" -gt 1000 ] || fail "the other windows stay as they were under a pointed card"
  aside
  await "gone" tips "nothing"
  # a bell by the clock while there are notices, in the made-up home only
  case $HOME in "$out"/* | /tmp/*) ;; *) fail "not a made-up home: no notices written"; return ;; esac
  ! grep -q '{notices ' <<<"$(last dock)" || fail "a bell with nothing to say: $(last dock)"
  mkdir -p "$HOME/.local/state/omarchy/notifications"
  printf '[{"key":"n1","app":"Mail","summary":"Made-up","body":"Made-up","ts":%s,"closed_ts":%s}]\n' "$(date +%s)" "$(date +%s)" >"$HOME/.local/state/omarchy/notifications/history.json"
  await "the bell" dock "{notices "
  settle
  grim "$dir/bell.png"
  echo '[]' >"$HOME/.local/state/omarchy/notifications/history.json"
  for _ in $(seq 80); do grep -q '{notices ' <<<"$(last dock)" || break; sleep 0.1; done
  ! grep -q '{notices ' <<<"$(last dock)" || fail "the bell stays with no notices: $(last dock)"
  # Glass: a window's sign before its name in a key's menu
  run --do 'app.close console' --do 'look Glass' --do 'app.start test-alpha' --do 'app.start test-alpha'
  await "two windows of Alpha on the dock" dock "[Alpha:2"
  settle
  click 960 540
  settle
  read -r x y <<<"$(app Alpha)"
  point "to $x $y"
  point rdown
  point rup
  await "Glass's menu of a key" menu "open true"
  settle
  grim "$dir/glass-key-menu.png"
  grep -q 'marks\[ ✓Alpha\]' <<<"$(last menu)" || fail "the window in use is not ticked: $(last menu)"
  alive
}

checks taskbar "$@" -- bar tips switch near group
