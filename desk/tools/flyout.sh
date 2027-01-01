#!/usr/bin/env bash
# Skylight's search flyout (looks/bars/skylight-find.toml) and the files found by name, by a real pointer and keys in
# one hidden session with a made-up home: the box opens it over itself; at rest suggested apps, quick searches and top
# apps; words typed show in the bar's box, the best match and its actions; Start's field hands over to it; files of
# the made-up folders are found (and no hidden one), a press on one opens it with the program that takes its kind,
# the name one argument; by night. About 30 s.
#   tools/flyout.sh [OUT]
# shellcheck disable=SC2329,SC2016
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
keeper=("${no_keeper[@]}")

names=(Alpha Amber Bravo Charlie Delta Echo Foxtrot Golf)

entries() {
  local n
  mkdir -p "$out/share" "$out/icons" "$out/bin"
  cp -R /usr/share/vulkan "$out/share/vulkan"
  mkdir -p "$out/share/mime"
  printf '50:text/plain:*.txt\n' >"$out/share/mime/globs2"
  local i=0 colours=(2f7fd8 d8682f 3aa65c 8a52c8 c83c5a 2aa3a3 b89a2a 5c6bc0)
  for n in "${names[@]}"; do
    printf '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect x="4" y="4" width="56" height="56" rx="12" fill="#%s"/></svg>\n' "${colours[$i]}" >"$out/icons/$n.svg"
    entry "test-${n,,}" "$n" "foot -o csd.preferred=none -a test-${n,,} -T $n sleep 600"
    printf 'Icon=%s\nCategories=Utility;\n' "$out/icons/$n.svg" >>"$out/data/applications/test-${n,,}.desktop"
    i=$((i + 1))
  done
  # the program that takes text: it writes down what it was given
  printf '#!/bin/sh\nprintf "[%%s]\\n" "$@" >>"%s/opened"\nexec sleep 600\n' "$out" >"$out/bin/reader"
  chmod +x "$out/bin/reader"
  entry test-reader Reader "$out/bin/reader %f"
  printf 'MimeType=text/plain;\n' >>"$out/data/applications/test-reader.desktop"
}

# the made-up home: a few files by name and 5000 more to search among
home_made() {
  local d
  mkdir -p "$HOME"/{Documents,Downloads,Pictures,Music,Videos,Desktop} "$HOME/Documents/Zebra plans" "$HOME/Documents/.hidden" "$HOME/Elsewhere"
  printf 'x\n' >"$HOME/Documents/zebra notes; touch oops.txt"
  printf 'x\n' >"$HOME/Pictures/zebra.png"
  printf 'x\n' >"$HOME/Documents/.hidden/zebra secret.txt"
  printf 'x\n' >"$HOME/Elsewhere/zebra elsewhere.txt"
  for d in $(seq 50); do
    mkdir -p "$HOME/Downloads/pile $d"
    (cd "$HOME/Downloads/pile $d" && touch made-up-{1..100}.dat)
  done
}

piece() { last dock | grep -o "{$1 [0-9]*,[0-9]*" | grep -o '[0-9]*,[0-9]*' | tr ',' ' '; }
cell() { last launcher | grep -o "\[$1 $2 [0-9]*,[0-9]*\]" | grep -o '[0-9]*,[0-9]*' | tr ',' ' '; }
# shellcheck disable=SC2046
press_on() { click $("$@"); settle; }
shot() { grim "$dir/$1.png"; }
aside() { point "to 1700 300"; settle; }
open_box() {
  press_on piece search
  await "the flyout" launcher "shown true home finder"
}

part_flyout() {
  export XDG_DATA_DIRS=$out/share OMAPLANE_FILES=1
  export XDG_CACHE_HOME=$OMAPLANE_HEADLESS/cache
  home_made
  local trial=(--do 'app.close console' --do 'look Skylight')
  run "${trial[@]}"
  await "the bar" dock "{search "
  settle
  open_box
  # before a letter is typed: every folder searched is of the made-up home
  await "the folders" search "files("
  local roots r
  roots=$(last search | sed -n 's/.* files(\([^)]*\)).*/\1/p')
  [ -n "$roots" ] || { fail "no folders said"; return 0; }
  case $HOME in "$dir"/*) ;; *) fail "HOME is not the made-up one: $HOME" && return 0 ;; esac
  IFS=: read -ra r <<<"$roots"
  for at in "${r[@]}"; do case $at in "$HOME"/*) ;; *) fail "a folder outside the made-up home: $at" && return 0 ;; esac; done
  say "searches ${#r[@]} made-up folders"
  has "where it stands, over the box" launcher ",832,864 drop 0"
  has "a suggested app" launcher "[item Alpha "
  has "a quick search" launcher "[item Sound settings "
  say "$(last launcher | grep -o 'pane [0-9,]*') box $(piece search)"
  aside
  shot day-rest
  # words typed: in the bar's box; best match and actions
  wtype -s 100 -d 20 br
  await "the best match" launcher "detail(Bravo: App)"
  has "pin to Start" launcher "[act Pin to Start "
  has "pin to the taskbar" launcher "[act Pin to taskbar "
  has "the file's location" launcher "[act Open file location "
  has "the six tabs" launcher "[tab Photos "
  settle
  aside
  shot day-typed
  # the arrow before the tabs goes back to the pane at rest
  # shellcheck disable=SC2046
  click $(last launcher | grep -o '\[back [0-9]*,[0-9]*' | grep -o '[0-9]*,[0-9]*' | tr ',' ' ')
  await "back to the rest" launcher "[item Alpha "
  # a setting is found by its name, never as a row of one bar or thing, nor one of the desk's inner ones
  wtype -s 100 -d 20 bright
  await "no inner setting (Glow brightness, Glowing cube brightness)" launcher " found 0 "
  wtype -s 100 -k BackSpace -k BackSpace -k BackSpace -k BackSpace -k BackSpace -k BackSpace
  wtype -s 100 -d 20 seconds
  await "a setting" launcher "detail("
  settle
  aside
  shot day-setting
  wtype -s 100 -k Escape
  await "Esc closes it" launcher "shown false"
  open_box
  # files: by name, under the apps; none hidden or from elsewhere
  wtype -s 100 -d 20 zebra
  await "a document" launcher "[row zebra notes; touch oops.txt "
  has "a folder" launcher "[row Zebra plans "
  has "a photo" launcher "[row zebra.png "
  has "their groups" launcher "Documents"
  [[ "$(last launcher)" != *secret* && "$(last launcher)" != *elsewhere* ]] || fail "a hidden file or one outside: $(last launcher)"
  say "$(last search | grep -o '[0-9]* in [0-9]* ms')"
  settle
  aside
  shot day-files
  press_on cell tab Photos
  await "the Photos tab" launcher " tab Photos "
  await "its picture" launcher "detail(zebra.png: File)"
  has "show in folder" launcher "[act Show in folder "
  press_on cell tab All
  wtype -s 100 -k Escape
  await "closed" launcher "shown false"
  open_box
  wtype -s 100 -d 20 made-up-7
  await "many" search " 60 in "
  say "among 5000 made-up files: $(last search | grep -o '[0-9]* in [0-9]* ms')"
  wtype -s 100 -k Escape
  await "closed" launcher "shown false"
  open_box
  wtype -s 100 -d 20 zebra
  await "the document again" launcher "[row zebra notes; touch oops.txt "
  press_on cell row "zebra notes; touch oops.txt"
  for _ in $(seq 50); do [ -s "$out/opened" ] && break; sleep 0.1; done
  [ "$(cat "$out/opened" 2>/dev/null)" = "[$HOME/Documents/zebra notes; touch oops.txt]" ] || fail "opened with: $(cat "$out/opened" 2>/dev/null)"
  [ -z "$(find "$HOME" -name oops.txt -newer "$out/opened")" ] && [ ! -e oops.txt ] || fail "the name was run as a line"
  settle
  # Start's own field hands over to it
  press_on piece start
  await "Start" launcher "shown true home pane"
  wtype -s 100 -d 20 brav
  await "the flyout takes over" launcher "finder pane"
  has "with the words" launcher "shown true found "
  settle
  wtype -s 100 -k Escape
  await "closed" launcher "shown false"
  alive
  run --change app.night=1 "${trial[@]}"
  await "the bar" dock "{search "
  settle
  open_box
  aside
  shot night-rest
  wtype -s 100 -d 20 br
  await "by night" launcher "detail(Bravo: App)"
  settle
  aside
  shot night-typed
  # Glass has no flyout: its search lists the files under what else the words find
  run --do 'app.close console' --do 'look Glass'
  await "Glass's dock" dock "[Trash"
  settle
  wtype -s 100 /
  settle
  wtype -s 100 -d 20 zebra
  await "the files in Glass" search "zebra.png"
  settle
  shot glass-files
  # a row taken, the search comes again: Up brings what was searched for
  wtype -s 100 -k Return
  await "it goes" front "shown false"
  settle
  wtype -s 100 /
  await "the field again" front "query []"
  settle
  wtype -s 100 -k Up
  await "the earlier search" front "query [zebra]"
  wtype -s 100 -k Escape -k Escape
  await "closed" front "shown false"
  glass_scopes "${trial[@]}"
  by_the_hour
  dock_keeps_its_blur
  # last, since the switch stays off
  # with recent items off nothing is kept or brought
  run --do 'app.close console' --do 'look Glass' --do 'setting.set app.recent 0'
  await "Glass's dock" dock "[Trash"
  settle
  wtype -s 100 /
  settle
  wtype -s 100 -d 20 zebra
  await "the files in Glass" search "zebra.png"
  wtype -s 100 -k Return
  await "it goes" front "shown false"
  settle
  wtype -s 100 /
  await "the field again" front "query []"
  settle
  wtype -s 100 -k Up
  settle
  has "nothing comes back" front "query []"
  alive
}
# The soft picture is made once, with the strongest pane's blur. The dock's is weaker than a menu's and stays its own
# while a menu is open: stripes behind it look the same with the menu and without.
dock_keeps_its_blur() {
  magick -size 1920x1080 xc:white -fill black -draw "$(for x in $(seq 0 24 1900); do printf 'rectangle %d,0 %d,1080 ' "$x" $((x + 11)); done)" "$dir/stripes.png"
  run --do 'app.close console' --do 'look Glass' --do 'night off' --do "wallpaper.set $dir/stripes.png"
  aside
  sleep 1
  shot dock-alone
  # View, in the bar
  click 234 15
  await "a menu" menu "row "
  settle
  sleep 1
  shot dock-menu
  local off
  off=$(magick compare -metric MAE <(magick "$dir/dock-alone.png" -crop 150x80+885+991 +repage png:-) <(magick "$dir/dock-menu.png" -crop 150x80+885+991 +repage png:-) null: 2>&1) || true
  off=${off##*(} off=${off%)*}
  say "the dock's glass with a menu open is $off off"
  awk -v off="$off" 'BEGIN { exit !(off + 0 < 0.02) }' || fail "the dock's blur changes with a menu open: $off"
}
# Appearance Auto: dark or light by the hours, whatever the hour of the run is; a press of Light or Dark ends it
by_the_hour() {
  local h next after look page
  h=$(date +%-H)
  next=$(((h + 1) % 24))
  after=$(((h + 2) % 24))
  for look in Glass Skylight; do
    page=appearance
    [ "$look" = Glass ] || page=themes
    local auto=(--do 'app.close console' --do "look $look" --do 'setting.set app.night 2')
    run "${auto[@]}" --do "setting.set app.day_from $next" --do "setting.set app.night_from $after" --do "settings $page"
    await "$look dark by the hour" state "night true"
    await "the page" system "size "
    settle
    shot "auto-$look-dark"
    run "${auto[@]}" --do "setting.set app.day_from $h" --do "setting.set app.night_from $next" --do "settings $page"
    await "$look light by the hour" state "night false"
    settle
    shot "auto-$look-light"
  done
  run --do 'app.close console' --do 'look Glass' --do 'setting.set app.night 2' --do "setting.set app.day_from $next" --do "setting.set app.night_from $after" --do 'night off'
  await "Light ends Auto, in a dark hour" state "night false"
}
# Glass's round keys beside the bare field: they come as the pointer moves, and a press or Ctrl+1 to 3 narrows
glass_scopes() {
  local f
  for f in "Budget.ods" "Holiday.jpg"; do : >"$HOME/Documents/$f"; done
  mkdir -p "$XDG_DATA_HOME"
  printf '<xbel version="1.0">\n <bookmark href="file://%s/Documents/Budget.ods" modified="2026-12-30T10:00:00Z"/>\n <bookmark href="file://%s/Documents/Holiday.jpg" modified="2026-12-29T10:00:00Z"/>\n</xbel>\n' "$HOME" "$HOME" >"$XDG_DATA_HOME/recently-used.xbel"
  local night
  for night in 0 1; do
    run --change app.night="$night" --do 'app.close console' --do 'look Glass'
    await "Glass's dock" dock "[Trash"
    settle
    wtype -s 100 /
    await "the field alone" search "0 rows"
    settle
    [[ "$(last search)" != *"{scope"* ]] || fail "keys before the pointer moved: $(last search)"
    point "to 1700 300"
    point "to 1690 310"
    await "the keys" search "{scope2 "
    settle
    shot "glass-$night-keys"
    # shellcheck disable=SC2046
    click $(last search | grep -o '{scope0 [0-9]*,[0-9]*' | grep -o '[0-9]*,[0-9]*' | tr ',' ' ')
    await "applications" search ", only 1"
    has "apps are listed" search "| Alpha ("
    settle
    shot "glass-$night-apps"
    wtype -s 100 -M ctrl -k 2 -m ctrl
    await "files" search ", only 2"
    has "the recently used ones" search "| Budget.ods ("
    settle
    shot "glass-$night-recent"
    wtype -s 100 -M ctrl -k 3 -m ctrl
    await "actions" search ", only 3"
    settle
    [[ "$(last search)" != *": 0 rows"* ]] || fail "no actions listed"
    [[ "$(last search)" != *"| Alpha ("* ]] || fail "an app among the actions: $(last search)"
    shot "glass-$night-actions"
    wtype -s 100 -k Escape
    await "back to the field alone" search "0 rows"
    [[ "$(last search)" != *", only "* ]] || fail "still narrowed: $(last search)"
    wtype -s 100 -k Escape
    settle
  done
}

checks flyout "$@" -- flyout
