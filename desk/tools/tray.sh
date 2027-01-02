#!/usr/bin/env bash
# The signs of other programs (desk/src/signs.blood): behind the chevron of Skylight's taskbar and as keys of Glass's
# top bar, against a bus of its own (a dbus-daemon with its own config, no service folders) and a made-up watcher
# with made-up items (tools/tray_standin.py). The person's session bus is never touched. Signs appear and go, a press
# reaches its own item, a menu's row sends its Event, an item that does not answer holds nothing, and with no watcher
# there is no sign. About 60 s.
#   tools/tray.sh [OUT] [PART...]
# shellcheck disable=SC2329,SC2016
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
keeper=("${no_keeper[@]}")
daemon=
stand=

entries() {
  entry test-alpha Alpha 'foot -o csd.preferred=none -a test-alpha -T Alpha sleep 600'
  mkdir -p "$out/icons"
  icon() { printf '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32">%s</svg>\n' "$2" >"$out/icons/$1.svg"; }
  icon stand-chat '<path fill="#2f7de1" d="M4 6h24v17H14l-7 6v-6H4z"/><path stroke="#fff" stroke-width="2.4" d="M9 12h14M9 17h9"/>'
  icon stand-vpn '<path fill="#8a5bd6" d="M16 3l11 4v8c0 7-5 12-11 14C10 27 5 22 5 15V7z"/><path fill="none" stroke="#fff" stroke-width="2.6" d="M11 16l4 4 7-8"/>'
  icon stand-mute '<rect x="5" y="5" width="22" height="22" rx="5" fill="#d9822b"/>'
  # a "picture" that is a pipe nobody writes: reading it would never end
  mkfifo "$out/icons/pipe.png"
}

# a command for the stand-in, and until it has been done
tell_stand() {
  local n
  n=$(grep -c "^did $*\$" "$dir/stand.log" || true)
  echo "$*" >&4
  for _ in $(seq 100); do
    [ "$(grep -c "^did $*\$" "$dir/stand.log" || true)" -gt "$n" ] && return 0
    sleep 0.05
  done
  fail "the stand-in did not: $*"
}
# the check's own bus and the stand-in on it; nothing else is ever spoken to
bus_up() { # items there from the start
  local bus=$OMAPLANE_HEADLESS/bus
  cat >"$dir/bus.conf" <<CONF
<busconfig>
  <listen>unix:path=$bus</listen>
  <auth>EXTERNAL</auth>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
CONF
  dbus-daemon --config-file="$dir/bus.conf" --nofork 2>"$dir/bus.log" &
  daemon=$!
  trap 'stop; kill $pointer $stand $daemon 2>/dev/null || true' EXIT
  for _ in $(seq 100); do [ -S "$bus" ] && break; sleep 0.05; done
  : >"$dir/stand.log"
  mkfifo "$dir/stand.fifo"
  python3 tools/tray_standin.py "$bus" "$dir/stand.fifo" "$dir/stand.log" "$out/icons" "$@" 2>"$dir/stand.err" &
  stand=$!
  exec 4<>"$dir/stand.fifo"
  logged "the stand-in did not start" "$dir/stand.log" '^up'
  export DBUS_SESSION_BUS_ADDRESS="unix:path=$bus"
}
heard() { logged "$1" "$dir/stand.log" "$2"; }
# x y of the piece $1 of the taskbar, of the cell of sign $1, of the key $1 of the top bar and of the menu's row $1
piece() { last dock | grep -o "{$1 [0-9]*,[0-9]*" | grep -o '[0-9]*,[0-9]*' | tr ',' ' '; }
cell() { last signs | grep -o "\[$1 [0-9]*,[0-9]*" | grep -o '[0-9]*,[0-9]*' | tr ',' ' '; }
top_key() { last top | grep -o "\[signs-$1 [0-9]*+[0-9]*" | sed 's/.* \([0-9]*\)+\([0-9]*\)/\1 \2/' | { read -r x w; echo "$((x + w / 2)) 15"; }; }
entry_of() { last menu | grep -o "\[\(row\|sub\) $1 [0-9]*,[0-9]*\]" | grep -o '[0-9]*,[0-9]*\]' | tr ',]' '  '; }
press() { # x y, button: "" left, r right, m middle
  point "to $1 $2"
  point "${3:-}down"
  point "${3:-}up"
}
aside() { point "to 1200 400"; settle; }
shot() { sleep 0.3; settle; grim "$dir/$1.png"; }
no_menu() { await "the menu did not close" menu "open false"; }

# the chevron, and the pane it opens
open_pane() {
  local x y
  read -r x y <<<"$(piece signs)"
  click "$x" "$y"
  await "the pane of signs" signs "shown true t 1.0"
  settle
}
# a press on sign $1 of the pane, button $2
in_pane() {
  local x y
  open_pane
  read -r x y <<<"$(cell "$1")"
  press "$x" "$y" "${2:-}"
}

part_skylight() {
  local x y
  # the keys of the items in the order they come: 1 chat, 2 sync, 3 vpn, 4 quiet, 5 mute, (stuck never shows), 7 junk
  bus_up chat sync vpn quiet mute stuck junk
  local trial=(--do 'app.close console' --do 'look Skylight' --do 'app.start test-alpha')
  run "${trial[@]}"
  await "the bar" dock "{clock "
  settle
  ! grep -q '{signs ' <<<"$(last dock)" || fail "a sign with no watcher: $(last dock)"
  ! grep -q '^host registered' "$dir/stand.log" || fail "registered with no watcher"
  shot no-watcher
  tell_stand watch
  heard "not registered as a host" '^host registered'
  await "the chevron" dock "{signs "
  settle
  shot bar
  open_pane
  await "six signs: the one that never answers has none" signs "signs 6 "
  has "the passive one is in the overflow" signs "passive]"
  shot pane
  # the quiet one's icon is a pipe, and the mute one's, asked for after it, is a file said whole: it is there
  read -r x y <<<"$(cell 5)"
  [ "$(magick "$dir/pane.png" -format "%[hex:p{$x,$y}]" info: | cut -c1-6)" = D9822B ] || fail "a pipe for a picture holds the others up"
  read -r x y <<<"$(cell 2)"
  press "$x" "$y"
  heard "a click reaches Activate" '^Activate sync [0-9]* [0-9]*$'
  await "a press closes the pane" signs "shown false"
  settle
  in_pane 2 m
  heard "the middle button" '^SecondaryActivate sync '
  aside
  in_pane 2 r
  heard "the right button without a menu" '^ContextMenu sync '
  aside

  in_pane 1 r
  await "the chat's menu" menu "[row Open chat "
  settle
  has "a row that cannot be chosen and a tick" menu "✓Do not disturb"
  has "a dim row" menu "dim:Offline"
  ! grep -q 'Hidden' <<<"$(last menu)" || fail "a hidden row is shown"
  grim "$dir/menu.png"
  read -r x y <<<"$(entry_of 'Open chat')"
  click "$x" "$y"
  heard "a row sends its own Event" '^Event chat 1 clicked$'
  no_menu
  settle
  in_pane 1 r
  await "the menu again" menu "[row Status "
  settle
  read -r x y <<<"$(entry_of Status)"
  point "to $x $y"
  await "the submenu" menu "[sub Busy "
  settle
  grim "$dir/submenu.png"
  read -r x y <<<"$(entry_of Busy)"
  click "$x" "$y"
  heard "a row of a submenu" '^Event chat 7 clicked$'
  no_menu
  settle

  in_pane 3
  await "one that is only a menu opens it" menu "[row Connect "
  ! grep -q '^Activate vpn' "$dir/stand.log" || fail "an item that is a menu was activated"
  wtype -s 100 -k Escape
  no_menu
  settle

  # an item that answers no press and gives no menu, and one whose menu is nonsense: the desk goes on
  in_pane 5
  heard "the mute one hears it" '^Activate mute '
  aside
  in_pane 5 r
  heard "its menu is asked for" '^GetLayout mute'
  aside
  in_pane 7 r
  heard "the junk one's menu is asked for" '^GetLayout junk'
  sleep 0.3
  has "no menu of nonsense" menu "open false"
  press_on_clock
  await "nothing is held up" clock "open true"
  wtype -s 100 -k Escape
  settle

  # they come and go
  open_pane
  tell_stand status sync NeedsAttention
  await "it asks for attention" signs " asks]"
  tell_stand remove chat
  await "one gone" signs "signs 5 "
  tell_stand add chat
  await "and back" signs "signs 6 "
  settle
  shot pane-changed
  wtype -s 100 -k Escape
  await "Escape closes it" signs "shown false"
  settle
  rests "with signs in the bar"
  tell_stand unwatch
  for _ in $(seq 100); do ! grep -q '{signs ' <<<"$(last dock)" && break; sleep 0.1; done
  ! grep -q '{signs ' <<<"$(last dock)" || fail "the watcher gone, the chevron stays: $(last dock)"

  # by night
  tell_stand watch
  run --change app.night=1 "${trial[@]}"
  await "the chevron by night" dock "{signs "
  settle
  open_pane
  shot night-pane
  wtype -s 100 -k Escape
  await "closed" signs "shown false"
  settle
  # the chat was taken away and put back: the others come before it now
  in_pane 7 r
  await "the menu by night" menu "[row Open chat "
  settle
  grim "$dir/night-menu.png"
}
press_on_clock() {
  local x y
  read -r x y <<<"$(piece clock)"
  click "$x" "$y"
}

part_glass() {
  local x y
  bus_up chat sync vpn quiet mute
  tell_stand watch
  local trial=(--do 'app.close console' --do 'look Glass' --do 'app.start test-alpha')
  run "${trial[@]}"
  await "the signs in the top bar" top "[signs-5 "
  settle
  ! grep -q '\[signs-4 ' <<<"$(last top)" || fail "a passive one is shown: $(last top)"
  shot bar
  read -r x y <<<"$(top_key 2)"
  press "$x" "$y"
  heard "a click reaches Activate" '^Activate sync '
  press "$x" "$y" m
  heard "the middle button" '^SecondaryActivate sync '
  press "$x" "$y" r
  heard "the right button without a menu" '^ContextMenu sync '
  read -r x y <<<"$(top_key 1)"
  press "$x" "$y" r
  await "the chat's menu under the bar" menu "[row Open chat "
  settle
  grim "$dir/menu.png"
  read -r x y <<<"$(entry_of 'Open chat')"
  click "$x" "$y"
  heard "a row sends its own Event" '^Event chat 1 clicked$'
  no_menu
  settle
  read -r x y <<<"$(top_key 1)"
  press "$x" "$y"
  await "a left press opens the menu of one that has one" menu "[row Open chat "
  ! grep -q '^Activate chat' "$dir/stand.log" || fail "the chat was activated too"
  wtype -s 100 -k Escape
  no_menu
  settle
  read -r x y <<<"$(top_key 3)"
  press "$x" "$y"
  await "one that is only a menu opens it" menu "[row Connect "
  wtype -s 100 -k Escape
  no_menu
  settle
  tell_stand remove chat
  for _ in $(seq 100); do ! grep -q '\[signs-1 ' <<<"$(last top)" && break; sleep 0.1; done
  ! grep -q '\[signs-1 ' <<<"$(last top)" || fail "a sign that is gone stays: $(last top)"
  run --change app.night=1 "${trial[@]}"
  await "by night" top "[signs-2 "
  settle
  shot night-bar
  # the chat is gone: the VPN comes second
  read -r x y <<<"$(top_key 2)"
  press "$x" "$y"
  await "the menu by night" menu "[row Connect "
  settle
  grim "$dir/night-menu.png"
}

checks tray "$@" -- skylight glass
