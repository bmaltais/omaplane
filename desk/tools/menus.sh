#!/usr/bin/env bash
# The menus a look says as a whole (`desktop_menu`, `icon_menu`, `title_menu` and the top bar's File), by a right
# click on a flat desktop, day and night in the pictures.
#   tools/menus.sh [OUT [glass] [skylight] [glass-night] [skylight-night] [acts]]     (no part: all of them)
# WALL: a picture to stand behind, in place of a made one.
# shellcheck disable=SC2329,SC2154
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
export LOOK_OUTPUT=1920x1080
keeper=("${no_keeper[@]}")

entries() { :; }
folder=desktop

# desk_of LOOK NIGHT
desk_of() {
  mkdir -p "$HOME/.config/omaplane" "$dir/$folder/Delta" "$dir/state/omaplane" "$XDG_CONFIG_HOME/omaplane"
  echo 'beans, then basil' >"$dir/$folder/beta.txt"
  printf 'XDG_DESKTOP_DIR="%s"\n' "$dir/$folder" >"$HOME/.config/user-dirs.dirs"
  if [ -n "${WALL:-}" ]; then magick "$WALL" -resize '1920x1080!' "$dir/wall.png"; else magick -size 1920x1080 gradient:'#b8c4d0-#5a6a80' "$dir/wall.png"; fi
  printf 'look = %s\nwallpaper.show = Picture\nwallpaper.file = %s\napp.night = %s\n' "$1" "$dir/wall.png" "$2" >"$XDG_CONFIG_HOME/omaplane/settings.conf"
  printf "printf '\\\\033[?25l'; sleep 600\n" >"$dir/idle.sh"
  run --values ../looks --demo-sound --app-wait 2 --do 'app.close console' \
    --do "app.start foot -a notes -T Notes -W 60x18 sh $dir/idle.sh" --do 'app.move slab.1 300 240'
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
  is "Glass's desktop menu" "New Folder|Get Info|Change Wallpaper…|Sort By|Clean Up|Clean Up By|Show View Options"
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
  has "Glass: Move to, the one it is on greyed" menu "dim:Desktop 1"
  has "Glass: Move to, a new one" menu "[sub New desktop "
  esc; esc
}
skylight() { # night
  desk_of Skylight "$1"
  both Skylight "$1"
  is "Skylight's desktop menu" "Sort by|Refresh|New|Display settings|Personalize|Open in Terminal|Show more options"
  # the last row opens to the side
  # shellcheck disable=SC2046
  point "to $(spot 'Show more options')"; sleep 0.8; grim "$dir/skylight-more.png"; say "Skylight more: $(last menu | grep -oE '\[sub [^]]*\]' | paste -sd' ')"
  esc; esc
  # shellcheck disable=SC2046
  rpress $(dock_key); grim "$dir/skylight-dock.png"; say "Skylight taskbar: $(rows)"; esc
  rpress 40 40; grim "$dir/skylight-icon.png"; say "Skylight icon: $(rows)"; esc; esc
  # shellcheck disable=SC2046
  rpress $(title_spot); grim "$dir/skylight-title.png"
  is "Skylight's window menu" "Restore|Minimize|Maximize|Move to|Close"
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
part_glass() { glass Day; }
part_glass-night() { glass Night; }
part_skylight() { skylight Day; }
part_skylight-night() { skylight Night; }

checks menus "$@" -- glass skylight glass-night skylight-night acts
