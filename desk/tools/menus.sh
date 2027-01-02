#!/usr/bin/env bash
# The menus a look says as a whole (`desktop_menu`, `icon_menu`, `title_menu` and the top bar's File), by a right
# click on a flat desktop, day and night in the pictures.
#   tools/menus.sh [OUT [windows] [glass] [skylight] [glass-night] [skylight-night] [acts] [icons] [icons-glass] [edit] [dockacts] [grab] [send] [shortcut]]     (no part: all of them)
# WALL: a picture to stand behind, in place of a made one.
# shellcheck disable=SC2329,SC2154
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
export LOOK_OUTPUT=1920x1080
keeper=("${no_keeper[@]}")

# two apps that keep what is typed at them: one the desk takes for no terminal, and one that says it is
entries() {
  # shellcheck disable=SC2016
  printf '#!/bin/sh\nstty raw -echo\nexec cat >"$TYPED/$1"\n' >"$out/typed.sh"; chmod +x "$out/typed.sh"
  entry pad Pad "foot -a pad $out/typed.sh pad"
  entry term Term "foot -a term $out/typed.sh term"
  echo 'Categories=System;TerminalEmulator;' >>"$out/data/applications/term.desktop"
}
folder=desktop
extra=()

# desk_of LOOK NIGHT
desk_of() {
  mkdir -p "$HOME/.config/omaplane" "$dir/$folder/Delta" "$dir/state/omaplane" "$XDG_CONFIG_HOME/omaplane"
  echo 'beans, then basil' >"$dir/$folder/beta.txt"
  printf 'XDG_DESKTOP_DIR="%s"\n' "$dir/$folder" >"$HOME/.config/user-dirs.dirs"
  if [ -n "${WALL:-}" ]; then magick "$WALL" -resize '1920x1080!' "$dir/wall.png"; else magick -size 1920x1080 gradient:'#b8c4d0-#5a6a80' "$dir/wall.png"; fi
  printf 'look = %s\nwallpaper.show = Picture\nwallpaper.file = %s\napp.night = %s\n' "$1" "$dir/wall.png" "$2" >"$XDG_CONFIG_HOME/omaplane/settings.conf"
  printf "printf '\\\\033[?25l'; sleep 600\n" >"$dir/idle.sh"
  run --values ../looks --demo-sound --app-wait 2 --do 'app.close console' \
    --do "app.start foot -a notes -T Notes -W 60x18 sh $dir/idle.sh" --do 'app.move slab.1 300 240' "${extra[@]}"
  await "the look is there" state "look $1 "
  await "the app is there" plane "slab.1 running"
  sleep 2
}
rpress() { point "to $1 $2"; point rdown; point rup; sleep 0.9; }
esc() { press -k Escape; sleep 0.3; }
# the rows of the menu open now, in their order, as |a|b|
# where the dock's key of the app lies
dock_key() { last dock | sed -n 's/.*\[notes:1 \([0-9]*\),\([0-9]*\)\].*/\1 \2/p'; }
rows() { last menu | grep -oE '\[row [^]]*\]' | sed -E 's/^\[row (.*) -?[0-9]+,-?[0-9]+\]$/\1/' | paste -sd'|'; }
# where the row or sub-row of the menu open now lies
spot() { last menu | sed -n "s/.*\[\(row\|sub\) $1 \(-*[0-9]*\),\(-*[0-9]*\)\].*/\2 \3/p"; }
is() { [ "$(rows)" = "$2" ] || fail "$1: '$(rows)' for '$2'"; }

# the middle of the top bar's word $1
bar_word() { grep "\[[a-z]* [0-9+ a-z]*'$1'\]" "$dir/desk.log" | tail -1 | sed -n "s/.*\[[a-z]* \([0-9]*\)+\([0-9]*\)[a-z ]*'$1'\].*/\1 \2/p" | awk '{ print $1 + int($2 / 2) }'; }

# both looks: where the ground, an icon and the window's title bar are
both() { # look night icon-x icon-y
  local name=${1,,}
  rpress 900 700; grim "$dir/$name-desk.png"; cp "$dir/desk.log" "$dir/$name-desk.log"; say "$1 desktop: $(rows)"
}
title_spot() { local at; at=$(place slab.1); echo "$(( $(of slab.1 1) + 150 )) $(( $(of slab.1 2) - 14 ))"; say "window at $at" >&2; }

glass() { # night
  desk_of Glass "$1"
  both Glass "$1"
  is "Glass's desktop menu" "New Folder|Get Info|Change Wallpaper…|Edit Widgets…|Use Stacks|Sort By|Clean Up|Clean Up By|Show View Options"
  esc
  # shellcheck disable=SC2046
  rpress $(dock_key); grim "$dir/glass-dock.png"; say "Glass dock: $(rows)"; esc
  rpress 1854 70; grim "$dir/glass-icon.png"; say "Glass icon: $(rows)"; esc
  # shellcheck disable=SC2046
  rpress $(title_spot); grim "$dir/glass-title.png"
  [[ "$(last menu)" != *"open true"* ]] || fail "Glass: a menu on a title bar: $(rows)"
  click 900 700; sleep 0.4
  click "$(bar_word File)" 15; sleep 0.8; grim "$dir/glass-file.png"; say "Glass File: $(rows)"
  has "Glass File greys" menu "dim:Open"
  esc
  # the Window menu moves the window to another desktop; with one there is that one, greyed, and a new one
  click "$(of slab.1 1)" "$(($(of slab.1 2) + 60))"; sleep 0.4
  click "$(bar_word Window)" 15; sleep 0.8
  # shellcheck disable=SC2046
  point "to $(spot 'Move to')"; sleep 0.8; grim "$dir/glass-move.png"
  say "Glass Move to: $(last menu | grep -oE '\[sub [^]]*\]' | paste -sd' ')"
  has "Glass: Move to, the one it is on greyed" menu "dim:Desktop"
  has "Glass: Move to, a new one" menu "[sub New desktop "
  esc; esc
}
skylight() { # night
  desk_of Skylight "$1"
  both Skylight "$1"
  is "Skylight's desktop menu" "View|Sort by|Refresh|New|Display settings|Personalize|Open in Terminal|Show more options"
  # the last row opens to the side
  # shellcheck disable=SC2046
  point "to $(spot 'Show more options')"; sleep 0.8; grim "$dir/skylight-more.png"; say "Skylight more: $(last menu | grep -oE '\[sub [^]]*\]' | paste -sd' ')"
  esc; esc
  # shellcheck disable=SC2046
  rpress $(dock_key); grim "$dir/skylight-dock.png"; say "Skylight taskbar: $(rows)"; esc
  rpress 40 140; grim "$dir/skylight-icon.png"; say "Skylight icon: $(rows)"; esc; esc
  # shellcheck disable=SC2046
  rpress $(title_spot); grim "$dir/skylight-title.png"
  is "Skylight's window menu" "Restore|Move|Size|Minimize|Maximize|Move to|Close"
  has "Restore with nothing to restore" menu "dim:Restore"
  # with one desktop: that one, greyed, and a new one, which takes the window and leaves the view where it is
  # shellcheck disable=SC2046
  point "to $(spot 'Move to')"; sleep 0.8; grim "$dir/skylight-move.png"
  say "Skylight Move to: $(last menu | grep -oE '\[sub [^]]*\]' | paste -sd' ')"
  has "the one it is on greyed" menu "dim:Desktop 1"
  # shellcheck disable=SC2046
  click $(spot 'New desktop')
  await "a second desktop, the view on the first" desktops "at 1 of 2"
  settle
  [ "$(of slab.1 1)" -gt 3000 ] || fail "Move to did not move the window: $(place slab.1)"
}
# the rows that make, open and copy, pressed: in a folder whose name needs quoting, on programs made up for it
part_acts() {
  local p at
  folder="a desk's own"
  mkdir -p "$dir/bin"
  for p in xdg-terminal-exec xdg-open; do
    printf '#!/bin/sh\nprintf "%%s|" %s "$@" >>"%s/started"\n' "$p" "$dir" >"$dir/bin/$p"; chmod +x "$dir/bin/$p"
  done
  export PATH="$dir/bin:$PATH"
  desk_of Skylight Day
  rpress 900 700
  # shellcheck disable=SC2046
  point "to $(spot New)"; sleep 0.8
  # shellcheck disable=SC2046
  click $(spot 'Text Document'); sleep 1
  [ -f "$dir/$folder/New Text Document.txt" ] || fail "no new text file: $(ls "$dir/$folder")"
  rpress 900 700
  # shellcheck disable=SC2046
  click $(spot 'Open in Terminal'); sleep 1.5
  grep -qF "xdg-terminal-exec|--dir=$dir/$folder|" "$dir/started" || fail "the terminal: $(cat "$dir/started" 2>&1)"
  touch "$dir/$folder/later.txt"
  rpress 900 700
  # shellcheck disable=SC2046
  click $(spot Refresh); sleep 0.6
  has "a refresh shows what came" desktop "[later.txt "
  at=$(last desktop | sed -n 's/.*\[beta.txt \([0-9]*\),\([0-9]*\)\].*/\1 \2/p')
  # shellcheck disable=SC2086
  rpress $at
  # shellcheck disable=SC2046
  click $(spot 'Copy as path'); sleep 0.6
  [[ "$(timeout 5 wl-paste -n)" = *"$dir/$folder/beta.txt"* ]] || fail "the path copied: $(timeout 5 wl-paste -n)"
}
# Glass's Edit beside File, sent to the app as keys: an app that is no terminal takes every row, one that says it is
# a terminal Copy and Paste alone
part_edit() {
  export TYPED=$dir
  mkdir -p "$HOME/.config/omaplane" "$dir/state/omaplane" "$XDG_CONFIG_HOME/omaplane" "$dir/$folder"
  printf 'XDG_DESKTOP_DIR="%s"\n' "$dir/$folder" >"$HOME/.config/user-dirs.dirs"
  printf 'look = Glass\n' >"$XDG_CONFIG_HOME/omaplane/settings.conf"
  run --values ../looks --demo-sound --app-wait 2 --do 'app.close console' --do 'app.start term' --do 'app.start pad'
  await "both apps are there" plane "slab.2 running"
  sleep 2
  # the apps' window in use is the last one; typing gives the desk a layout that has a and z
  click "$(($(of slab.2 1) + 12))" "$(($(of slab.2 2) + 100))"; sleep 0.5
  wtype -s 100 -d 30 az; settle
  click "$(bar_word Edit)" 15; sleep 0.8; grim "$dir/edit.png"
  is "Edit for an app" "Undo|Redo|Cut|Copy|Paste|Select All"
  # shellcheck disable=SC2046
  click $(spot 'Select All'); sleep 0.8
  click "$(bar_word Edit)" 15; sleep 0.8
  # shellcheck disable=SC2046
  click $(spot Undo); sleep 0.8
  # what arrived: a, z, Ctrl+A, Ctrl+Z
  [ "$(od -An -tx1 "$dir/pad" | tr -d ' \n')" = "617a011a" ] || fail "the app was sent: $(od -An -tx1 "$dir/pad")"
  # by the edge that is free: the other window lies over it, a step to the right, or to the left if it came first
  free=12
  [ "$(of slab.1 1)" -gt "$(of slab.2 1)" ] && free=684
  click "$(($(of slab.1 1) + free))" "$(($(of slab.1 2) + 100))"; sleep 0.8
  click "$(bar_word Edit)" 15; sleep 0.8; grim "$dir/edit-term.png"
  is "Edit for a terminal" "Copy|Paste"
}

# The desktop's icons: pictures as themselves, View's sizes and auto arrange, stacks, a cut and its paste, a drag
# onto a folder, and each move taken back. ICONS_NIGHT=Night: by night.
icons_desk() { # look
  folder="a desk's own"
  mkdir -p "$dir/$folder/Delta" "$dir/system"
  printf '#!/bin/sh\nprintf "%%s|" "$@" >>"%s/shared"\n' "$dir" >"$dir/system/omarchy-menu-share"; chmod +x "$dir/system/omarchy-menu-share"
  export OMAPLANE_SYSTEM="$dir/system"
  mkdir -p "$dir/bin"
  printf '#!/bin/sh\nprintf "xdg-open|%%s|" "$@" >>"%s/opened"\n' "$dir" >"$dir/bin/xdg-open"; chmod +x "$dir/bin/xdg-open"
  export PATH="$dir/bin:$PATH"
  magick -size 640x420 gradient:'#f0b060-#304880' "$dir/$folder/shore.png"
  magick -size 300x520 gradient:'#80c080-#203020' "$dir/$folder/tower.jpg"
  echo 'not a picture' >"$dir/$folder/broken.png"
  printf '%%PDF-1.4\n' >"$dir/$folder/paper.pdf"
  desk_of "$1" "${ICONS_NIGHT:-Day}"
  sleep 1.5
}
# where the icon named $1 is
icon() { last desktop | sed -n "s/.*\[$1\*\? \([0-9]*\),\([0-9]*\)\].*/\1 \2/p"; }
# a row of the ground's menu: the row $1, or $2 under it
ground() {
  rpress 900 700
  # shellcheck disable=SC2046
  if [ -n "${2:-}" ]; then point "to $(spot "$1")"; sleep 0.6; click $(spot "$2"); else click $(spot "$1"); fi
  sleep 1
}

part_icons() {
  local was before
  icons_desk Skylight
  grim "$dir/skylight-thumbs.png"
  [ -n "$(find "$XDG_CACHE_HOME/omaplane/thumbnails" -name '*.png' 2>/dev/null)" ] || fail "no thumbnail was kept"
  [ -d "$XDG_CACHE_HOME/thumbnails" ] && fail "the shared cache was written to"
  [ "$(stat -c %a "$XDG_CACHE_HOME/omaplane/thumbnails")" = 700 ] || fail "the kept thumbnails are open to others"
  was=$(icon shore.png)
  rpress 900 700
  # shellcheck disable=SC2046
  point "to $(spot View)"; sleep 0.7; grim "$dir/skylight-view.png"; esc; esc
  ground View 'Large icons'
  grim "$dir/skylight-large.png"
  [ "$(icon shore.png)" != "$was" ] || fail "Large icons: nothing moved ($was)"
  ground View 'Medium icons'
  [ "$(icon shore.png)" = "$was" ] || fail "Medium icons: $(icon shore.png) for $was"
  # shellcheck disable=SC2046
  drag $(icon shore.png) 900 500; sleep 0.8
  before=$(icon shore.png)
  ground View 'Auto arrange icons'
  [ "$(icon shore.png)" != "$before" ] || fail "auto arrange left it at $before"
  ground View 'Auto arrange icons'
  [ "$(icon shore.png)" = "$before" ] || fail "by hand again: $(icon shore.png) for $before"
  # a cut fades, and a paste on a folder moves
  # shellcheck disable=SC2046
  click $(icon beta.txt); sleep 0.6
  press -M ctrl -k x -m ctrl; sleep 0.8; grim "$dir/skylight-cut.png"
  [[ "$(timeout 5 wl-paste -t x-special/gnome-copied-files -n)" = cut* ]] || fail "not offered as a cut"
  # shellcheck disable=SC2046
  rpress $(icon Delta); grim "$dir/skylight-folder-menu.png"; say "folder: $(rows)"
  # shellcheck disable=SC2046
  click $(spot Paste); sleep 1.5
  [ -f "$dir/$folder/Delta/beta.txt" ] && [ ! -e "$dir/$folder/beta.txt" ] || fail "cut and paste did not move it"
  click 900 700; sleep 0.4
  press -M ctrl -k z -m ctrl; sleep 1.5
  [ -f "$dir/$folder/beta.txt" ] || fail "undo did not bring the pasted file back"
  # a drag onto a folder moves, over nothing
  echo 'kept' >"$dir/$folder/Delta/paper.pdf"
  # shellcheck disable=SC2046
  drag $(icon paper.pdf) $(icon Delta); sleep 1.5
  [ "$(cat "$dir/$folder/Delta/paper.pdf")" = kept ] && [ -f "$dir/$folder/Delta/paper copy.pdf" ] || fail "the drop: $(ls "$dir/$folder/Delta")"
  click 900 700; sleep 0.4
  press -M ctrl -k z -m ctrl; sleep 1.5
  [ -f "$dir/$folder/paper.pdf" ] || fail "undo did not bring the dropped file back"
  # shellcheck disable=SC2046
  rpress $(icon shore.png); grim "$dir/skylight-picture-menu.png"
  # shellcheck disable=SC2046
  click $(spot Share); sleep 1.2
  grep -qF "file|$dir/$folder/shore.png|" "$dir/shared" || fail "share: $(cat "$dir/shared" 2>&1)"
  # the arrows move the choice and F2 opens the name
  # shellcheck disable=SC2046
  click $(icon beta.txt); sleep 0.8
  press -k Down; sleep 0.6
  has "Down moves the choice" desktop "[broken.png* "
  press -k F2; sleep 0.8; grim "$dir/skylight-rename.png"; press -k Escape; sleep 0.5
  click 900 700; sleep 0.4
  # shellcheck disable=SC2046
  click $(icon beta.txt); sleep 0.8
  press -k Return; sleep 0.8
  grep -qF "xdg-open|$dir/$folder/beta.txt|" "$dir/opened" || fail "Enter: $(cat "$dir/opened" 2>&1)"
  press -M ctrl -k a -m ctrl; sleep 0.8
  has "Ctrl+A chooses all" desktop "[tower.jpg* "
  click 900 700; sleep 0.4
  # a long name: cut at its end, whole while chosen
  echo x >"$dir/$folder/zz a rather long name for a file that goes on and on.txt"; sleep 1.5
  grim "$dir/skylight-long.png"
  # shellcheck disable=SC2046
  click $(icon 'zz a rather long name for a file that goes on and on.txt'); sleep 0.9; grim "$dir/skylight-long-chosen.png"
  click 900 700; sleep 0.4
  # the bin: first, and a drag onto it trashes, to be taken back
  has "the bin is there" desktop "[Recycle Bin "
  # shellcheck disable=SC2046
  drag $(icon tower.jpg) $(icon 'Recycle Bin'); sleep 1.5
  [ ! -e "$dir/$folder/tower.jpg" ] && [ -f "$XDG_DATA_HOME/Trash/files/tower.jpg" ] || fail "the drop on the bin: $(ls "$dir/$folder")"
  click 900 700; sleep 0.4
  press -M ctrl -k z -m ctrl; sleep 1.5
  [ -f "$dir/$folder/tower.jpg" ] || fail "undo did not bring it out of the bin"
  emptied
  grim "$dir/skylight-end.png"
  ground View 'Show desktop icons'
  [[ "$(last desktop)" == *"on false"* ]] || fail "icons still shown: $(last desktop)"
}

# The bin's Empty: asked first, Cancel chosen, and then what is in the trash goes and nothing a link in it names.
# Only ever the trash of the run's own output folder, which is checked before anything is pressed.
emptied() {
  local bin=$XDG_DATA_HOME/Trash
  [ -n "$out" ] && [ "$bin" = "$out/data/Trash" ] && [ "$HOME" = "$dir/home" ] && [ ! -L "$bin" ] || fail "the trash is not the run's own: $bin"
  mkdir -p "$bin/files/old folder" "$bin/info" "$dir/canary"
  echo kept >"$dir/canary/file"; echo gone >"$bin/files/old folder/a"
  ln -s "$dir/canary" "$bin/files/old folder/link"; ln -s "$dir/canary/file" "$bin/files/alone"
  click 900 700; sleep 0.4
  # shellcheck disable=SC2046
  rpress $(icon 'Recycle Bin'); grim "$dir/skylight-bin-menu.png"; say "bin: $(rows)"
  is "the bin's menu" "Open|Empty Recycle Bin"
  # shellcheck disable=SC2046
  click $(spot 'Empty Recycle Bin'); sleep 1; grim "$dir/skylight-bin-asks.png"
  # Tab goes to the other key and shows the ring there; and back
  press -k Tab; sleep 0.4; grim "$dir/skylight-bin-asks-tab.png"
  press -k Tab; press -k Return; sleep 1
  [ -f "$bin/files/old folder/a" ] || fail "Enter on the question emptied the bin"
  # shellcheck disable=SC2046
  rpress $(icon 'Recycle Bin')
  # shellcheck disable=SC2046
  click $(spot 'Empty Recycle Bin'); sleep 1
  # Skylight has Empty at the left
  press -k Left; press -k Return; sleep 1.5
  [ -z "$(ls -A "$bin/files")" ] && [ -z "$(ls -A "$bin/info")" ] || fail "not emptied: $(ls -AR "$bin")"
  [ "$(cat "$dir/canary/file")" = kept ] || fail "emptying followed a link"
  grim "$dir/skylight-bin-emptied.png"
}

part_icons-glass() {
  local before
  icons_desk Glass
  grim "$dir/glass-thumbs.png"
  before=$(icon shore.png)
  # shellcheck disable=SC2046
  rpress $(icon shore.png); grim "$dir/glass-picture-menu.png"; say "Glass picture: $(rows)"
  # (Open With is there where an app of this computer takes a picture)
  [[ "$(rows)" == *"|Quick Look|Copy|Share|Red|Orange|Yellow|Green|Blue|Purple|Grey|Tags…|Quick Actions" ]] || fail "Glass's menu of a picture: $(rows)"
  # shellcheck disable=SC2046
  point "to $(spot 'Quick Actions')"; sleep 0.8; grim "$dir/glass-quick-actions.png"
  # shellcheck disable=SC2046
  click $(spot 'Set Desktop Picture'); sleep 1
  grep -qF "wallpaper.file = $dir/$folder/shore.png" "$XDG_CONFIG_HOME/omaplane/settings.conf" || fail "the desktop picture: $(grep wallpaper "$XDG_CONFIG_HOME/omaplane/settings.conf")"
  click 900 700; sleep 0.4
  ground 'Use Stacks'
  grim "$dir/glass-stacks.png"
  has "the pictures are piled" desktop "[Images "
  has "the folder stays" desktop "[Delta "
  [ -z "$(icon shore.png)" ] || fail "shore.png is not in its pile"
  # shellcheck disable=SC2046
  click $(icon Images); sleep 1.2; grim "$dir/glass-stacks-open.png"
  [ -n "$(icon shore.png)" ] || fail "the pile did not open"
  # shellcheck disable=SC2046
  click $(icon Images); sleep 1.2
  [ -z "$(icon shore.png)" ] || fail "the pile did not close"
  ground 'Use Stacks'
  [ "$(icon shore.png)" = "$before" ] || fail "after stacks: $(icon shore.png) for $before"
  # by hand: a drag puts one elsewhere, Clean Up closes the gap, Ctrl adds to the choice, a click on the chosen
  # one's name opens it for typing, a double click opens
  # shellcheck disable=SC2046
  drag $(icon shore.png) 900 500; sleep 0.8
  [ "$(icon shore.png)" != "$before" ] || fail "a drag left it"
  ground 'Clean Up'
  [[ "$(icon shore.png)" == "${before% *} "* ]] || fail "clean up: $(icon shore.png)"
  # shellcheck disable=SC2046
  drag $(icon beta.txt) 900 500; sleep 0.8
  ground 'Sort By' 'Name'; grim "$dir/glass-sorted.png"
  [[ "$(icon beta.txt)" == "${before% *} "* ]] || fail "sort by name: $(icon beta.txt)"
  # shellcheck disable=SC2046
  click $(icon beta.txt); sleep 0.6
  wtype -M ctrl -s 900 -m ctrl & sleep 0.3
  # shellcheck disable=SC2046
  click $(icon Delta); wait $!; sleep 0.5
  has "Ctrl adds" desktop "[beta.txt* "
  has "Ctrl adds the second" desktop "[Delta* "
  click 900 700; sleep 0.4
  local x y
  read -r x y <<<"$(icon beta.txt)"
  click "$x" "$y"; sleep 0.8; click "$x" $((y + 46)); sleep 1.4; grim "$dir/glass-rename.png"
  press -k Escape; click 900 700; sleep 0.8
  # shellcheck disable=SC2046
  double $(icon beta.txt); sleep 1.5
  grep -qF "xdg-open|$dir/$folder/beta.txt|" "$dir/opened" || fail "a double click: $(cat "$dir/opened" 2>&1)"
  # what a double click starts has the keys when its window comes
  # (marked as a program, or the desk takes it for a plain file)
  printf '[Desktop Entry]\nType=Application\nName=Paper\nExec=foot -a paper sleep 600\n' >"$dir/$folder/paper.desktop"
  chmod +x "$dir/$folder/paper.desktop"
  sleep 1.5
  # shellcheck disable=SC2046
  double $(icon Paper)
  await "what an icon started has the keys" plane "keys=slab."
}
# Glass's dock and menus as the Mac's: Recent Items and Quit an App under the sign, the green key's list beside Full
# Screen, a file let go on an app's key, and a kept app dragged far off the dock, taken back by Undo.
part_dockacts() {
  local x y kx ky
  printf '#!/bin/sh\nprintf "%%s\\n" "$@" >>"%s/dropped"\n[ $# -gt 0 ] || exec foot -a reader sleep 600\n' "$out/dockacts" >"$out/reader.sh"; chmod +x "$out/reader.sh"
  entry reader Reader "$out/reader.sh %f"
  echo 'MimeType=text/plain;' >>"$out/data/applications/reader.desktop"
  echo 'beans' >"$out/dockacts/old plan.txt"
  printf '<?xml version="1.0"?>\n<xbel version="1.0">\n<bookmark href="file://%s/old%%20plan.txt" added="2026-12-30T10:00:00Z" modified="2026-12-30T10:00:00Z" visited="2026-12-30T10:00:00Z">\n</bookmark>\n</xbel>\n' "$out/dockacts" >"$out/data/recently-used.xbel"
  extra=(--do 'app.start reader' --do 'apps.keep reader on=true')
  desk_of Glass Day
  await "Reader is there" plane "slab.2 running"
  sleep 1
  click 900 700; sleep 0.4
  # the sign's menu
  click 27 15; sleep 0.9
  # shellcheck disable=SC2046
  point "to $(spot 'Recent Items')"; sleep 0.9; grim "$dir/recent.png"
  say "Recent: $(last menu | grep -oE '\[sub [^]]*\]' | paste -sd' ')"
  has "a recent file" menu "[sub old plan.txt "
  # shellcheck disable=SC2046
  point "to $(spot 'Quit an App…')"; sleep 0.9; grim "$dir/force.png"
  say "Quit an App: $(last menu | grep -oE '\[sub [^]]*\]' | paste -sd' ')"
  has "the open app is listed" menu "[sub notes "
  # shellcheck disable=SC2046
  click $(spot notes); sleep 1; grim "$dir/force-asks.png"
  press -k Escape; sleep 0.8
  has "kept open by Escape" plane "slab.1 running"
  # the green key's list
  x=$(($(of slab.1 1) + 62)) y=$(($(of slab.1 2) - 16))
  point "to $x $y"; sleep 1.4; grim "$dir/green.png"
  point "to $((x + 60)) $((y + 195))"; sleep 0.9; grim "$dir/green-sides.png"
  say "Full Screen: $(last menu | grep -oE '\[sub [^]]*\]' | paste -sd' ')"
  has "the sides" menu "[sub Left of Screen "
  point "to 1500 800"; sleep 2.5; grim "$dir/green-stays.png"
  has "the places stay" menu "open true"
  # shellcheck disable=SC2046
  point "to $((x + 60)) $((y + 195))"; sleep 0.9
  # shellcheck disable=SC2046
  click $(spot 'Left of Screen'); sleep 1.5; grim "$dir/green-left.png"
  say "Left of Screen: $(place slab.1)"
  # an app kept in the dock, and a file let go on it
  click 900 700; sleep 0.4
  # shellcheck disable=SC2046
  read -r kx ky <<<"$(key_of Reader)"
  [ -n "$kx" ] || fail "no key of Reader: $(last dock)"
  point "to 1854 70"; point down; point "to 1400 500"; point "to $kx $ky"; sleep 0.5; point up; sleep 1.5
  grim "$dir/dropped.png"
  grep -qF "$dir/$folder/beta.txt" "$dir/dropped" || fail "the drop: $(cat "$dir/dropped" 2>&1)"
  [ -f "$dir/$folder/beta.txt" ] || fail "the drop moved the file"
  click 900 700; sleep 0.6
  # far off the dock
  read -r kx ky <<<"$(key_of Reader)"
  grim "$dir/ends.png"
  point "to $kx $ky"; point down; point "to $kx $((ky - 100))"; point "to $kx $((ky - 300))"; sleep 0.8; grim "$dir/remove.png"
  point up; sleep 1.2
  [[ "$(last dock)" != *"[Reader:"*"* "* ]] || fail "still kept: $(last dock)"
  grim "$dir/removed.png"
  say "removed: $(last dock)"
  click 900 700; sleep 0.4
  press -M ctrl -k z -m ctrl; sleep 1.2
  has "Undo brings it back" dock "* "
  [[ "$(last dock)" == *"[Reader:"*"*"* ]] || fail "not back: $(last dock)"
  say "undone: $(last dock)"
}
key_of() { last dock | sed -n "s/.*\[$1:[0-9]*\*\? \([0-9]*\),\([0-9]*\)\].*/\1 \2/p"; }
# the title bar menu's Move and Size: the window is held by the keys, with no button down
held_by() { # Move or Size; `at_row` is where the pointer is left
  # shellcheck disable=SC2046
  rpress $(title_spot)
  at_row=$(spot "$1")
  # shellcheck disable=SC2086
  click $at_row
  sleep 0.5
}
# the icon menu's Send to: a copy in Documents, never over what is there, and a link on the desktop
sent() { # the row of Send to, pressed on beta.txt
  rpress 40 140
  # shellcheck disable=SC2046
  point "to $(spot 'Send to')"; sleep 0.8; grim "$dir/skylight-send.png"
  # shellcheck disable=SC2046
  click $(spot "$1"); sleep 1.5
}
part_send() {
  mkdir -p "$HOME/Documents"
  desk_of Skylight Night
  sent Documents
  [ "$(cat "$HOME/Documents/beta.txt" 2>&1)" = 'beans, then basil' ] || fail "sent to Documents: $(ls "$HOME/Documents")"
  echo 'rice' >"$HOME/Documents/beta.txt"
  click 900 700; sleep 0.4
  sent Documents
  [ "$(cat "$HOME/Documents/beta.txt")" = rice ] || fail "a file that was there is written over"
  [ "$(find "$HOME/Documents" -type f | wc -l)" = 2 ] || fail "no second copy: $(ls "$HOME/Documents")"
  click 900 700; sleep 0.4
  sent 'Desktop (create shortcut)'
  [ "$(find "$dir/$folder" -type l | wc -l)" = 1 ] || fail "no link on the desktop: $(ls "$dir/$folder")"
}
part_grab() {
  local was x y
  desk_of Skylight Day
  held_by Move
  was=$(place slab.1)
  press -k Right -k Right -k Down
  [ "$(place slab.1)" = "$(($(echo "$was" | cut -d, -f1) + 20)),$(($(echo "$was" | cut -d, -f2 | cut -d' ' -f1) + 10)) ${was#* }" ] || fail "the arrows: $(place slab.1) from $was"
  # the pointer drags it, with no button down, and Enter keeps it
  x=$(of slab.1 1) y=$(of slab.1 2)
  # shellcheck disable=SC2086
  set -- $at_row
  # the first move says where the pointer is, the ones after it drag
  point "to $1 $(($2 + 1))"
  point "to $(($1 + 100)) $(($2 + 61))"
  settle
  [ "$(of slab.1 1) $(of slab.1 2)" = "$((x + 100)) $((y + 60))" ] || fail "the pointer: $(place slab.1) from $x,$y"
  press -k Return
  was=$(place slab.1)
  point "to 900 800"
  settle
  [ "$(place slab.1)" = "$was" ] || fail "kept by Enter, and it moves: $(place slab.1)"
  # Esc puts it back
  held_by Move
  press -k Left -k Up
  point "to 1200 700"
  press -k Escape
  [ "$(place slab.1)" = "$was" ] || fail "Esc: $(place slab.1) for $was"
  # a click keeps
  held_by Move
  press -k Right
  point down
  point up
  settle
  was=$(place slab.1)
  point "to 600 800"
  settle
  [ "$(place slab.1)" = "$was" ] || fail "kept by a click, and it moves: $(place slab.1)"
  # the size, by the right and bottom edges
  x=$(of slab.1 3) y=$(of slab.1 4)
  held_by Size
  press -k Right -k Right -k Right -k Down -k Down
  sleep 0.8
  press -k Return
  [ "$(of slab.1 3) $(of slab.1 4)" = "$((x + 30)) $((y + 20))" ] || fail "sized by the arrows: $(place slab.1) from $x $y"
  was=$(place slab.1)
  held_by Size
  press -k Left -k Up
  sleep 0.8
  press -k Escape
  sleep 0.8
  [ "$(place slab.1)" = "$was" ] || fail "Esc on a size: $(place slab.1) for $was"
}
# New > Shortcut: the card asks where, then the name; a link comes to the desktop, and nothing is written over
new_shortcut() {
  rpress 900 700
  # shellcheck disable=SC2046
  point "to $(spot New)"; sleep 0.8; grim "$dir/shortcut-menu.png"
  # shellcheck disable=SC2046
  click $(spot Shortcut); sleep 1
  await "the card" front "asks [Type the location of the item]"
}
part_shortcut() {
  local to x y tall name="a file with a rather long name, longer than the field of the card.txt"
  desk_of Skylight Day
  to="$dir/a place/deeper/still deeper/$name"
  mkdir -p "${to%/*}"
  echo rice >"$to"
  new_shortcut
  grim "$dir/shortcut.png"
  wtype -s 100 -d 5 'https://example.org'; press -k Return
  has "a web address is refused" front "says [A web address cannot"
  sleep 0.5; grim "$dir/shortcut-web.png"
  press -M ctrl -k a -m ctrl
  wtype -s 100 -d 5 "$dir/nothing"; press -k Return
  has "a path that is not there" front "says [There is no file or folder there.]"
  printf %s "$to" | wl-copy
  press -M ctrl -k a -m ctrl
  press -M ctrl -k v -m ctrl; sleep 0.8
  has "pasted" front "query [$to]"
  has "an edit takes back what was said" front "says [A file or a folder"
  grim "$dir/shortcut-pasted.png"
  press -k Return; sleep 0.5
  has "then the name" front "asks [Type a name for this shortcut]"
  has "the file's own name is offered" front "query [$name]"
  grim "$dir/shortcut-name.png"
  press -k Return; sleep 1
  [ "$(readlink "$dir/$folder/$name")" = "$to" ] || fail "no link: $(ls -l "$dir/$folder")"
  await "the card is gone" front "shown false"
  grim "$dir/shortcut-made.png"
  # a name that is there is not written over, and Esc leaves all as it was
  new_shortcut
  wtype -s 100 -d 5 "$to"; sleep 0.5
  # the card's right key by the pointer: it stands at the left, from the card's foot
  IFS=, read -r x y _ tall <<<"$(last front | grep -oE 'panel [0-9,]+' | cut -d' ' -f2)"
  click $((x + 93)) $((y + tall - 40)); sleep 0.8
  has "Next by the pointer" front "asks [Type a name for this shortcut]"
  wtype -s 100 -d 5 beta.txt; press -k Return
  has "a name that is there" front "says [Something on the desktop has that name already.]"
  sleep 0.5; grim "$dir/shortcut-taken.png"
  press -k Escape
  await "Esc" front "shown false"
  [ "$(cat "$dir/$folder/beta.txt")" = "beans, then basil" ] && [ ! -L "$dir/$folder/beta.txt" ] || fail "a file is written over"
  [ "$(find "$dir/$folder" -type l | wc -l)" = 1 ] || fail "links: $(ls -l "$dir/$folder")"
}
# a PDF of one made-up page: a red sheet with a white band, upright
made_pdf() {
  python3 -I - "$1" <<'PDF'
import sys
page = b"1 0 0 rg 0 0 300 420 re f 1 1 1 rg 30 330 240 40 re f"
parts = [b"<< /Type /Catalog /Pages 2 0 R >>", b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
         b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 420] /Contents 4 0 R >>",
         b"<< /Length %d >>\nstream\n%s\nendstream" % (len(page), page)]
out, at = bytearray(b"%PDF-1.4\n"), []
for n, body in enumerate(parts, 1):
    at.append(len(out))
    out += b"%d 0 obj\n%s\nendobj\n" % (n, body)
xref = len(out)
out += b"xref\n0 5\n0000000000 65535 f \n" + b"".join(b"%010d 00000 n \n" % a for a in at)
out += b"trailer\n<< /Size 5 /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % xref
open(sys.argv[1], "wb").write(out)
PDF
}
# the colour in the middle of the icon named $1, of the picture $2
middle() { local x y; read -r x y <<<"$(icon "$1")"; magick "$2[1x1+$x+$y]" -format '%[fx:int(255*r)] %[fx:int(255*g)] %[fx:int(255*b)]' info:; }
kept_pages() { find "$XDG_CACHE_HOME/omaplane/thumbnails" -name '*.png' 2>/dev/null | wc -l; }
# In Glass a PDF on the desktop is its first page; one that cannot be drawn keeps its badge, and nothing is left behind
part_pages() {
  local r g b
  mkdir -p "$dir/$folder"
  made_pdf "$dir/$folder/made.pdf"
  printf '%%PDF-1.4\n' >"$dir/$folder/broken.pdf"
  desk_of Glass Day
  # shellcheck disable=SC2016
  holds "the page is kept" eval '[ "$(kept_pages)" = 1 ]'
  sleep 2
  grim "$dir/pages-glass.png"
  read -r r g b <<<"$(middle made.pdf "$dir/pages-glass.png")"
  { [ "$r" -gt 200 ] && [ "$g" -lt 80 ] && [ "$b" -lt 80 ]; } || fail "the page is not its picture: $r $g $b"
  read -r r g b <<<"$(middle broken.pdf "$dir/pages-glass.png")"
  { [ "$g" -ge 80 ] || [ "$r" -le 200 ]; } || fail "a broken one shows a page: $r $g $b"
  [ "$(kept_pages)" = 1 ] || fail "kept: $(kept_pages)"
  [ -d "$XDG_CACHE_HOME/thumbnails" ] && fail "the shared cache was written to"
  [ -z "$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -name 'omaplane-page-*')" ] || fail "a page's folder is left"
}
# a window's own menus are the top bar's titles' while it is in use
part_windows() {
  extra=(--do files.open)
  desk_of Glass Day
  extra=()
  sleep 1
  click "$(bar_word File)" 15; sleep 0.8; grim "$dir/windows-files.png"
  is "Files' File menu" "New Window|New Tab|New Folder|Open|Close Window|Get Info|Rename|Duplicate|Quick Look|Move to Trash|Find"
  has "Files: nothing chosen, Open greys" menu "dim:Open"
  esc
  click "$(bar_word View)" 15; sleep 0.8
  is "Files' View menu" "as Icons|as List|as Columns|as Gallery|Sort By|Group By|Show Hidden Files|Show Preview"
  esc
}
part_glass() { glass Day; }
part_glass-night() { glass Night; }
part_skylight() { skylight Day; }
part_skylight-night() { skylight Night; }

checks menus "$@" -- windows glass skylight glass-night skylight-night acts icons icons-glass pages edit dockacts grab send shortcut
