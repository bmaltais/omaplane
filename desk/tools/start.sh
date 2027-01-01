#!/usr/bin/env bash
# The pane of apps the Start key opens, as Skylight has it (looks/bars/skylight-start.toml), by a real pointer and
# keys in one hidden session, with made-up apps and no other: where it stands, in the middle and at the left; pinning,
# unpinning and dragging, kept over a restart; a press and the arrows open an app; typing searches in the pane; it
# closes by Esc, by a press beside it and by its own key; its foot; and nothing is drawn at rest. About 45 s.
#   tools/start.sh [OUT]
# shellcheck disable=SC2329,SC2016
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"
keeper=("${no_keeper[@]}")

names=(Alpha Amber Bravo Charlie Delta Echo Foxtrot Golf Hotel India Juliett Kilo Lima Mike November Oscar)
# their desktop entries' categories: three of them have enough apps for a tile, the rest go to "Other"
kinds=(Utility Utility System Utility Utility Utility Office Office Office Office Graphics Graphics Graphics Game Audio Network)

entries() {
  local i=0 n colour
  local colours=(2f7fd8 d8682f 3aa65c 8a52c8 c83c5a 2aa3a3 b89a2a 5c6bc0)
  mkdir -p "$out/share" "$out/icons"
  # no installed app is listed: of the system's shared data only what the card's driver is found by
  cp -r /usr/share/vulkan "$out/share/vulkan"
  for n in "${names[@]}"; do
    colour=${colours[$((i % ${#colours[@]}))]}
    printf '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect x="4" y="4" width="56" height="56" rx="%s" fill="#%s"/><circle cx="32" cy="32" r="%s" fill="#fff"/></svg>\n' \
      $((6 + (i % 3) * 11)) "$colour" $((8 + i % 4 * 3)) >"$out/icons/$n.svg"
    entry "test-${n,,}" "$n" "foot -o csd.preferred=none -a test-${n,,} -T $n sleep 600"
    printf 'Icon=%s\nCategories=%s;\n' "$out/icons/$n.svg" "${kinds[$i]}" >>"$out/data/applications/test-${n,,}.desktop"
    # one has an action of its own
    [ "$n" != Bravo ] || printf 'Actions=new;\n[Desktop Action new]\nName=Fresh window\nExec=sleep 600\n' >>"$out/data/applications/test-bravo.desktop"
    i=$((i + 1))
  done
}

# one pin dropped in the middle of another makes a folder; it is opened, named, and an app dragged out ends it
folders_part() {
  local ax ay bx by
  read -r ax ay <<<"$(cell pin Alpha)"
  read -r bx by <<<"$(cell pin Charlie)"
  drag "$ax" "$ay" "$bx" "$by"
  await "a folder" launcher "folder(Folder: Charlie|Alpha)"
  grep -q "$(printf '\tfolder\t')" "$XDG_STATE_HOME/omaplane/launcher" || fail "the folder is not written"
  right_on cell folder Folder
  await "the folder's rows" launcher "<Rename "
  has "it can be moved" launcher "<Move to front "
  wtype -s 100 -k Escape
  settle
  press_on cell folder Folder
  await "opened" launcher " in Folder"
  press_on cell name key
  await "its name is typed" launcher "naming "
  wtype -s 100 -d 20 Work
  wtype -s 100 -k Return
  await "named" launcher " in Work"
  aside
  shot folder-open
  wtype -s 100 -k Escape
  settle
  has "back, the folder in its cell" launcher "[folder Work "
  aside
  shot folder
  right_on cell pin Echo
  await "a pin's rows" launcher "<Open file location "
  has "moved to the right only, the first one" launcher "<Move right "
  [[ "$(last launcher)" != *"<Move left "* ]] || fail "the first pin can be moved left"
  shot pin-menu
  press_on line "Move right"
  await "moved" launcher "pins(Charlie|Alpha|Echo)"
  right_on cell pin Echo
  press_on line "Move to front"
  await "and back" launcher "pins(Echo|Charlie|Alpha)"
  press_on cell folder Work
  read -r ax ay <<<"$(cell pin Alpha)"
  drag "$ax" "$ay" "$ax" "$((ay + 200))"
  await "taken out: the folder ends" launcher "pins(Echo|Charlie|Alpha)"
  settle
  [[ "$(last launcher)" != *" folder("* ]] || fail "a folder of one is left: $(last launcher)"
  [[ "$(last launcher)" != *" in Work"* ]] || fail "the ended folder is still open"
}
# the recent things: files of the desktop's list, two in a row, and all of them behind the More key
recent_part() {
  await "recent files" launcher "[recent Budget 2027.ods "
  has "more of them" launcher "[more key "
  press_on cell more key
  await "all of them" launcher "[recent Draft.md "
  aside
  shot recent-all
  wtype -s 100 -k Escape
  await "back" launcher "[more key "
}

# x y of the piece $1 of the bar; of the cell of kind $1 (pin or app) of app $2; of the menu's row $1; of the foot's key $1
piece() { last dock | grep -o "{$1 [0-9]*,[0-9]*" | grep -o '[0-9]*,[0-9]*' | tr ',' ' '; }
cell() { last launcher | grep -o "\[$1 $2 [0-9]*,[0-9]*\]" | grep -o '[0-9]*,[0-9]*' | tr ',' ' '; }
line() { last launcher | grep -o "<$1 [0-9]*,[0-9]*>" | grep -o '[0-9]*,[0-9]*' | tr ',' ' '; }
key() { last launcher | grep -o "{key$1 [0-9]*,[0-9]*}" | grep -o '[0-9]*,[0-9]*' | tr ',' ' '; }
# shellcheck disable=SC2046
press_on() { click $("$@"); settle; }
right_on() {
  local x y
  read -r x y <<<"$("$@")"
  point "to $x $y"
  point rdown
  point rup
  settle
}
aside() { point "to 1700 300"; settle; }
shot() { grim "$dir/$1.png"; }
# the View key, then the row of its menu $1
view_as() {
  press_on cell view key
  await "the View menu" launcher "<$1 "
  press_on line "$1"
  await "shown as $1" launcher "view $1"
}
open_it() {
  press_on piece start
  await "the pane" launcher "shown true home"
}
shut() { await "the pane goes ($1)" launcher "shown false"; }

# made-up recently used files, as programs list them: one hour, two hours... old
recent_files() {
  local n=0 f
  mkdir -p "$out/files" "$XDG_DATA_HOME"
  {
    echo '<xbel version="1.0">'
    for f in "Budget 2027.ods" "Holiday.jpg" "Notes.txt" "Plan.pdf" "Letter.odt" "Song.flac" "Draft.md"; do
      n=$((n + 1))
      : >"$out/files/$f"
      printf ' <bookmark href="file://%s/%s" modified="%s"/>\n' "$out/files" "${f// /%20}" "$(date -u -d "-$((n * 3600 + 60)) seconds" +%Y-%m-%dT%H:%M:%SZ)"
    done
    echo '</xbel>'
  } >"$XDG_DATA_HOME/recently-used.xbel"
}
part_start() {
  export XDG_DATA_DIRS=$out/share
  # the font cache makes links, which may not lie under the package's folder (a build refuses them)
  export XDG_CACHE_HOME=$OMAPLANE_HEADLESS/cache
  local trial=(--do 'app.close console' --do 'look Skylight')
  rm -f "$XDG_STATE_HOME/omaplane/launcher" "$XDG_STATE_HOME/omaplane/launcher.view"
  recent_files
  run "${trial[@]}"
  await "the bar" dock "{start "
  settle
  # Start's key on the bar stays held while the pane is up
  local sx sy
  read -r sx sy <<<"$(piece start)"
  aside
  shot bar-shut
  # over the bar by 12, in the screen's middle
  open_it
  has "where it stands" launcher "pane 544,156,832,864 drop 0"
  has "nothing is pinned, and all apps in categories" launcher "pins() view Category recent("
  has "the fuller category first, three apps and fewer in Other" launcher "[tile Utilities & Tools "
  has "what Other holds" launcher "holds(Other: Mike|November|Oscar)"
  settle
  rests "the pane open"
  aside
  [ "$(differ "$dir/bar-shut.png" <(grim -) "30x30+$((sx - 15))+$((sy - 15))")" -gt 0 ] || fail "Start's key is not held while the pane is open"
  shot day-tiles
  # a press on a tile opens its category, and there is a way back: the key, and Esc
  press_on cell tile "Utilities & Tools"
  await "the category opened" launcher "opened Utilities & Tools"
  has "its apps" launcher "[square Alpha "
  aside
  shot category
  press_on cell back key
  await "back to the tiles" launcher "[tile Utilities & Tools "
  press_on cell tile Productivity
  await "another opened" launcher "opened Productivity"
  wtype -s 100 -k Escape
  await "back by Esc" launcher "[tile Productivity "
  has "the pane stays, the arrows on the tile left" launcher "on Productivity"
  has "and shown" launcher "shown true home"
  # the View key: a grid, then the list by letter
  press_on cell view key
  await "the View menu" launcher "<List "
  shot view-menu
  press_on line Grid
  await "a grid" launcher "[square Alpha "
  aside
  shot grid
  view_as List
  has "all apps by letter" launcher "[app Alpha "
  # a right press pins
  right_on cell app Charlie
  await "its menu" launcher "<Pin to Start "
  shot menu
  press_on line "Pin to Start"
  await "pinned" launcher "pins(Charlie)"
  right_on cell app Alpha
  press_on line "Pin to Start"
  # Echo is lower than the pane shows, under the recent things
  point "to 960 600"
  point "wheel -3"
  await "down" launcher "scroll 180"
  right_on cell app Echo
  press_on line "Pin to Start"
  point "to 960 600"
  point "wheel 3"
  await "up again" launcher "scroll 0"
  await "three pinned" launcher "pins(Charlie|Alpha|Echo)"
  # dragging one onto another puts it there
  local ax ay bx by
  read -r ax ay <<<"$(cell pin Echo)"
  read -r bx by <<<"$(cell pin Charlie)"
  drag "$ax" "$ay" "$((bx - 40))" "$by"
  await "dragged to the front" launcher "pins(Echo|Charlie|Alpha)"
  folders_part
  right_on cell pin Charlie
  press_on line "Unpin from Start"
  await "unpinned" launcher "pins(Echo|Alpha)"
  grep -q 'test-echo' "$XDG_STATE_HOME/omaplane/launcher" || fail "the list is not written"
  aside
  shot day-centre
  recent_part
  # the wheel scrolls the body
  point "to 960 600"
  point "wheel -3"
  await "scrolled" launcher "scroll 180"
  point "wheel 3"
  await "and back" launcher "scroll 0"
  # a press beside it closes it
  click 1700 300
  shut beside
  settle
  rests "the pane closed"
  # its key opens it and closes it
  open_it
  press_on piece start
  shut "its key"
  open_it
  wtype -s 100 -k Escape
  shut Esc
  # a press on a pinned app opens it and closes the pane
  open_it
  press_on cell pin Echo
  shut "an app"
  await "Echo started" dock "[Echo:1"
  # the arrows and Enter
  open_it
  press -k Down -k Right
  has "the second pinned one" launcher "chosen Alpha"
  shot keys
  wtype -s 100 -k Return
  shut Enter
  await "Alpha started" dock "[Alpha:1"
  settle
  # typing searches, in the pane
  open_it
  wtype -s 100 -d 20 brav
  await "rows in the pane" launcher "shown true found"
  await "of the search" search "[Bravo]"
  settle
  has "the flyout takes it over, over the box" launcher "finder pane "
  has "the best match over its group" launcher "heads(Best match"
  has "its details beside" launcher "detail(Bravo: App)"
  has "and what can be done with it" launcher "[act Open "
  has "the app's own action" launcher "[act Fresh window "
  has "pin" launcher "[act Pin to Start "
  has "keep" launcher "[act Pin to taskbar "
  aside
  shot found
  # Right goes into the actions, Enter does one, Esc goes back. (never Enter on Open or an app's own action)
  press -k Right -k Down -k Down
  has "on the pin" launcher "on-act Pin to Start"
  press -k Return
  await "pinned from the search" launcher "[act Unpin from Start "
  press -k Return
  await "and unpinned" launcher "[act Pin to Start "
  press -k Escape
  has "back to the rows, the pane stays" launcher "shown true found"
  [[ "$(last launcher)" != *" on-act "* ]] || fail "Esc did not leave the actions"
  # settings: their own sign, what can be done, a tab; the inner ones are left out
  wtype -s 100 -k Escape
  settle
  open_it
  wtype -s 100 -d 20 night
  await "a setting found" launcher "[row Choose your mode "
  settle
  aside
  shot found-setting
  press_on cell tab Settings
  await "the Settings tab" launcher "tab Settings"
  has "no apps there" launcher "heads(Best match"
  shot found-tab
  wtype -s 100 -k Escape
  settle
  open_it
  wtype -s 100 -d 20 corner
  await "corners found" launcher "shown true found"
  settle
  [[ "$(last launcher)" != *"Alerts: Corner"* ]] || fail "an inner setting is listed: $(last launcher)"
  aside
  shot found-corner
  wtype -s 100 -k Escape
  settle
  open_it
  wtype -s 100 -d 20 brav
  await "Bravo again" launcher "[row Bravo "
  settle
  # a press on the first row does it
  press_on cell row Bravo
  shut "a row"
  await "Bravo started" dock "[Bravo:1"
  settle
  # the foot: the power key's rows are the desk's own, and quitting asks first
  open_it
  press_on key 0
  await "the power menu" launcher "<Restart omaplane "
  # in Windows' order, where Omarchy's rows are there
  if [[ "$(last launcher)" == *"<Shut down "* ]]; then
    [[ "$(last launcher)" == *"<Lock "*"<Sleep "*"<Shut down "*"<Restart "* ]] || fail "the power menu's order: $(last launcher)"
  fi
  has "and quit" launcher "<Quit omaplane "
  shot power
  press_on line "Quit omaplane"
  await "it asks first" front "asks [Quit omaplane?]"
  wtype -s 100 -k Escape
  settle
  alive
  # the other key: the settings
  open_it
  press_on key 1
  await "the settings" system "set:"
  shut settings

  # the view is kept over a restart, with the pinned list
  open_it
  view_as Grid
  # again: the list is kept; at the left and by night
  run --change app.night=1 "${trial[@]}" --do 'setting.set dock.align 0'
  await "the bar at the left" dock "{start 22,1056 44}"
  settle
  open_it
  has "at the left" launcher "pane 12,156,832,864"
  has "the list is kept" launcher "pins(Echo|Alpha)"
  has "and the view" launcher "view Grid"
  view_as Category
  aside
  shot night-left
  run --change app.night=1 "${trial[@]}" --do 'setting.set dock.align 1'
  await "the bar" dock "{start "
  settle
  open_it
  aside
  shot night-centre
  press_on cell tile "Utilities & Tools"
  aside
  shot night-category
  press_on cell back key
  wtype -s 100 -d 20 brav
  await "rows by night" launcher "[row Bravo "
  settle
  aside
  shot night-found
  run "${trial[@]}" --do 'setting.set dock.align 0'
  await "the bar at the left" dock "{start 22,1056 44}"
  settle
  open_it
  aside
  shot day-left
  # recently opened items switched off: neither apps nor files, whatever the look says
  run "${trial[@]}" --change app.recent=0
  await "the bar" dock "{start "
  settle
  open_it
  has "the pane" launcher "pins("
  [[ "$(last launcher)" != *"recent("* && "$(last launcher)" != *"[recent "* ]] || fail "recent things though switched off: $(last launcher)"
  aside
  shot no-recent
  alive
}

checks start "$@" -- start
