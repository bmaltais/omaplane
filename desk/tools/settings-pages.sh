#!/usr/bin/env bash
# The settings pages of the computer itself (keyboard, mouse, touchpad, network, lock screen, users, printers, about,
# storage, accessibility, fonts) in Glass and Skylight by real pointer and keys, in one hidden session, against a
# made-up computer: commands of its own in a folder (`OMAPLANE_SYSTEM`, first on PATH). The computer's own commands
# are hidden from the session, and that is checked before anything is pressed. Checked: each page's rows say what
# the made-up computer is like; a key runs its command; a choice is set and read back; the touchpad and Ethernet
# are asked about before they are turned off; the search finds a row; a computer without the thing has no row.
#   tools/settings-pages.sh OUT glass|sky
# shellcheck disable=SC2329
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

# ---- outside: the real commands out of reach
if [ -z "${PAGES_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out settings-pages)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  dir=$(mktemp -d /tmp/desk-pages.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  hide=(--tmpfs /run/dbus)
  [ -d /usr/share/omarchy ] && hide+=(--tmpfs /usr/share/omarchy)
  for at in /usr/bin/omarchy* /usr/local/bin/omarchy* /usr/bin/hyprctl /usr/bin/gsettings /usr/bin/nmcli /usr/bin/fastfetch /usr/bin/df /usr/bin/system-config-printer; do
    if [ -e "$at" ] && [ ! -L "$at" ]; then hide+=(--ro-bind /dev/null "$at"); fi
  done
  IFS=: read -ra folders <<<"$PATH"
  for at in "${folders[@]}"; do
    case "$at" in /usr/bin | /usr/sbin | /usr/local/bin | /bin | /sbin) continue ;; esac
    if compgen -G "$at/omarchy*" >/dev/null; then hide+=(--tmpfs "$(realpath "$at")"); fi
  done
  for at in "$HOME/omarchy" "$HOME/.config/omarchy" "$HOME/.config/hypr" "$HOME/.local/state/omarchy"; do
    [ -d "$at" ] && hide+=(--tmpfs "$at")
  done
  start=$SECONDS
  status=0
  timeout 150 bwrap --dev-bind / / "${hide[@]}" --unshare-net --unshare-pid --proc /proc --die-with-parent \
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY PAGES_INSIDE="$dir" PAGES_PART="${2:-glass}" "$here/tools/settings-pages.sh" "$out" || status=$?
  echo "settings pages: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

dir=$PAGES_INSIDE
out=$1

# ---- inside, first: the stand-ins, then the hidden session
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  mkdir -p "$dir/bin" "$dir/home" "$dir/state"
  : >"$dir/state/calls"
  cat >"$dir/bin/stand-in" <<'STAND'
#!/usr/bin/env bash
# The commands of a made-up computer, by the name it is called. $SYSTEM_STATE holds what it is like.
state=$SYSTEM_STATE
me=$(basename "$0")
echo "$me $*" >>"$state/calls"
get() { cat "$state/$1" 2>/dev/null || echo "$2"; }
put() { echo "$2" >"$state/$1"; }
case "$me" in
  omarchy-toggle-enabled) [ -e "$state/flag.$(basename "$1")" ] ;;
  omarchy-shell) [ "$*" = "notifications isDnd" ] && get dnd off ;;
  omarchy-toggle-notification-silencing) if [ "$(get dnd off)" = off ]; then put dnd on; else put dnd off; fi ;;
  omarchy-device-touchpad) if [ "$1" = off ]; then touch "$state/flag.touchpad-disabled-name"; else rm -f "$state/flag.touchpad-disabled-name"; fi ;;
  omarchy-toggle-screensaver) if [ -e "$state/flag.screensaver-off" ]; then rm "$state/flag.screensaver-off"; else touch "$state/flag.screensaver-off"; fi ;;
  omarchy-toggle-suspend) : ;;
  omarchy-hw-touchpad) [ ! -e "$state/no-touchpad" ] && echo made-up-touchpad ;;
  omarchy-hw-fingerprint | omarchy-battery-present) : ;;
  omarchy-battery-status) echo "Battery 82% · 3 hours left" ;;
  omarchy-battery-limit) if [ "$1" = status ]; then get limit off; else put limit "$1"; fi ;;
  omarchy-screensaver-list) printf 'terminal-effects\nmedusa\nstars\n' ;;
  omarchy-screensaver-current) get saver terminal-effects ;;
  omarchy-screensaver-set) put saver "$1" ;;
  omarchy-cursors) case "$1" in list) printf 'Kite\nAdwaita\n' ;; current) get cursor Kite ;; set) put cursor "$2" ;; esac ;;
  omarchy-font-list) printf 'JetBrainsMono Nerd Font\nCaskaydiaMono Nerd Font\n' ;;
  omarchy-font-current) get font "JetBrainsMono Nerd Font" ;;
  omarchy-font-set) put font "$1" ;;
  omarchy-default-terminal) if [ $# = 0 ]; then get terminal foot; else put terminal "$1"; fi ;;
  omarchy-default-editor) if [ $# = 0 ]; then get editor nvim; else put editor "$1"; fi ;;
  omarchy-default-browser) get browser firefox ;;
  omarchy-network-ethernet)
    case "$1" in
      status) if [ "$(get wired true)" = true ]; then c=true; else c=false; fi
        printf '{"interfaces": [{"device": "x", "carrier": true, "connected": %s, "speed_mbps": 2500}]}\n' "$c" ;;
      connect) put wired true ;;
      disconnect) put wired false ;;
    esac ;;
  omarchy-dns) if [ $# = 0 ]; then get dns DHCP; else put dns "$1"; fi ;;
  nmcli) case "$*" in *"connection show"*) printf 'Work:vpn:\nCable:802-3-ethernet:x\n' ;; "radio wifi") echo enabled ;; esac ;;
  fastfetch) echo '[{"type":"Title","result":{"hostName":"studio"}},{"type":"CPU","result":{"cpu":"Made-up 16-core"}},{"type":"GPU","result":[{"name":"Made-up GPU 24 GB"}]},{"type":"Memory","result":{"total":68719476736}}]' ;;
  df) printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\n/dev/made1 976000000 400000000 520000000 44%% /\n/dev/made2 1953000000 100000000 1750000000 6%% /mnt/data\n' ;;
  omarchy-version) echo "4.1.0-1" ;;
  omarchy-update-available) echo "omarchy 4.1.0-1 -> 4.2.0-1" ;;
  omarchy-channel-current) echo stable ;;
  omarchy-launch-floating-terminal-with-presentation) exec "$@" ;;
  omarchy-setup-keyboard | omarchy-setup-input | omarchy-menu-keybindings | omarchy-launch-editor | omarchy-setup-hostname) : ;;
  omarchy-system-lock | omarchy-launch-screensaver | omarchy-security-password | omarchy-security-fingerprint) : ;;
  omarchy-security-passwordless-login | system-config-printer | omarchy-menu-timezone | omarchy-menu-region-formats) : ;;
  *) echo "the stand-in knows no $me $*" >&2; exit 1 ;;
esac
STAND
  chmod +x "$dir/bin/stand-in"
  for name in omarchy-toggle-enabled omarchy-shell omarchy-toggle-notification-silencing omarchy-device-touchpad omarchy-toggle-screensaver omarchy-toggle-suspend omarchy-hw-touchpad \
    omarchy-hw-fingerprint omarchy-battery-present omarchy-battery-status omarchy-battery-limit omarchy-screensaver-list \
    omarchy-screensaver-current omarchy-screensaver-set omarchy-cursors omarchy-font-list omarchy-font-current omarchy-font-set \
    omarchy-default-terminal omarchy-default-editor omarchy-default-browser omarchy-network-ethernet omarchy-dns nmcli fastfetch df \
    omarchy-version omarchy-update-available omarchy-channel-current omarchy-launch-floating-terminal-with-presentation \
    omarchy-setup-keyboard omarchy-setup-input omarchy-menu-keybindings omarchy-launch-editor omarchy-setup-hostname omarchy-system-lock \
    omarchy-launch-screensaver omarchy-security-password omarchy-security-fingerprint omarchy-security-passwordless-login \
    system-config-printer omarchy-menu-timezone omarchy-menu-region-formats foot nvim firefox kitty; do
    ln -s stand-in "$dir/bin/$name"
  done
  export HOME=$dir/home PATH="$dir/bin:$PATH" SYSTEM_STATE=$dir/state OMAPLANE_SYSTEM=$dir/bin OMAPLANE_PERSON="Sam Rivera"
  unset OMARCHY_PATH
  # proof that only the stand-ins can be reached
  for name in "$dir"/bin/*; do
    name=$(basename "$name")
    case "$name" in stand-in | foot | nvim | firefox | kitty) continue ;; esac
    [ "$(command -v "$name")" = "$dir/bin/$name" ] || { echo "settings pages: $name is not the stand-in"; exit 1; }
    for at in $(type -ap "$name" | tail -n +2); do
      if [ -s "$at" ] && [ -x "$at" ]; then echo "settings pages: the real $at can be run"; exit 1; fi
    done
  done
  status=0
  timeout 140 tools/headless.sh "$here/tools/settings-pages.sh" "$out" || status=$?
  cp "$dir/state/calls" "$out/calls" 2>/dev/null || true
  exit "$status"
fi

# ---- inside the hidden session
failed=0
say() { echo "settings pages: $*"; }
fail() { say "FAILED: $*"; failed=1; }
export XDG_CACHE_HOME=$dir/cache
state=$dir/state
log=$out/desk.log

mkfifo "$dir/pointer.fifo"
"$out/pointer" <"$dir/pointer.fifo" &
pointer=$!
exec 3>"$dir/pointer.fifo"
desk=
trap 'kill $desk "$pointer" 2>/dev/null || true; wait $desk 2>/dev/null || true' EXIT

start() { # log, look, page, more --do ...
  log=$out/$1.log
  local look=$2 page=$3
  shift 3
  if [ -n "$desk" ]; then kill "$desk" 2>/dev/null && wait "$desk" 2>/dev/null || true; fi
  build/desk --stats --check-views --do 'app.close console' --do "look $look" "$@" --do "settings $page" >"$log" 2>&1 &
  desk=$!
}
point() { echo "$*" >&3; sleep 0.05; }
click() { point "to $1 $2"; point down; point up; }
key() { wtype -s 100 -d 10 "$@"; }
system() { grep "^system:" "$log" | tail -1; }
row() { system | grep -o "{$1 [^}]*}" || true; }
shows() { row "$1" | grep -cF -- "$2" || true; }
at() { system | grep -o "\[$1 [0-9]*,[0-9]*\]" | head -1 | sed 's/.* \([0-9]*\),\([0-9]*\)\]/\1 \2/'; }
press() {
  local x y
  read -r x y <<<"$(at "$1")"
  [ -n "${y:-}" ] || { fail "nothing called $1: $(system)"; return 0; }
  click "$x" "$y"
}
until_() { # what, wanted, command...
  local got=
  # (a desk that starts on a busy machine has taken more than four seconds)
  for _ in $(seq 120); do
    got=$("${@:3}")
    [ "$got" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: '$got', not '$2': $(system)"
}
# whether a row of the desk's own is changed from how it starts: its turning-back key is there
changed() { system | grep -cF "[set:undo:$1 " || true; }
offered() { system | grep -c "set:offer:[a-z_-]*:0 " || true; }
asked() { grep -c -- "^$1" "$state/calls" || true; }
value_of() { cat "$state/$1" 2>/dev/null || echo none; }
shot() { point "to 1900 1060"; sleep 0.4; grim "$out/$1.png"; }
# whether the corner of the desk's preview is light or dark, in a picture taken now as $1
preview_light() {
  local x y
  read -r x y <<<"$(at set:preview)"
  shot "$1"
  if [ "$(magick "$out/$1.png" -format "%[fx:round(255*p{$((x - 80)),$((y - 45))}.intensity)]" info:)" -lt 60 ]; then echo dark; else echo light; fi
}
# whether anything of the pictures of the row $1 is bright, in a picture taken now as $2
brightest() {
  local x y
  shot "$2"
  while read -r x y; do
    if [ "$(magick "$out/$2.png" -crop "80x50+$((x - 40))+$((y - 25))" +repage -colorspace gray -format '%[fx:round(255*maxima)]' info:)" -gt 200 ]; then echo bright; return; fi
  done <<<"$(system | grep -o "\[$1:[0-9]* [0-9]*,[0-9]*\]" | sed 's/.* \([0-9]*\),\([0-9]*\)\]/\1 \2/')"
  echo dim
}
under_it() { grep '^plane:' "$log" | tail -1 | grep -c 'title=Made-up under' || true; }
in_use_settings() { grep '^plane:' "$log" | tail -1 | grep -c "focus=$(grep '^plane:' "$log" | tail -1 | tr '|' '\n' | grep 'title=Settings' | grep -o 'slab\.[0-9]*') " || true; }
asks() { grep "^front:" "$log" | tail -1 | grep -o "asks \[[^]]*\]" || true; }
page_of() { system | awk '{ print $2 }' || true; }
# a page of the column, scrolled to where need be
go() {
  local x="" y="" cx cy
  for turn in 0 -1 -1 -1 -1 -1 1 1 1 1 1 1 1 1 1; do
    if [ "$turn" != 0 ]; then
      read -r cx cy <<<"$(system | grep -o '\[set:page:[a-z]* [0-9]*,[0-9]*\]' | head -3 | tail -1 | sed 's/.* \([0-9]*\),\([0-9]*\)\]/\1 \2/')"
      point "to $cx $cy"
      point "wheel $turn"
      point "wheel $turn"
      point "wheel $turn"
      sleep 0.4
    fi
    read -r x y <<<"$(at "set:page:$1")"
    [ -n "${y:-}" ] && break
  done
  [ -n "${y:-}" ] || { fail "no page $1 in the column: $(system)"; return 0; }
  click "$x" "$y"
  until_ "the page $1" "$1" page_of
}
link() { press "set:link:page.$1"; until_ "the part $1" "$1" page_of; }
pick() { # a list's row, then the menu's
  press "set:$1"
  local x="" y=""
  for _ in $(seq 30); do
    read -r x y <<<"$(grep "^menu:" "$log" | tail -1 | grep -o "\[row $2 [0-9]*,[0-9]*\]" | sed 's/.* \([0-9]*\),\([0-9]*\)\]/\1 \2/')"
    [ -n "${y:-}" ] && break
    sleep 0.1
  done
  [ -n "${y:-}" ] || { fail "no menu row $2: $(grep '^menu:' "$log" | tail -1)"; return 0; }
  sleep 0.3
  click "$x" "$y"
}
refused() { # a switch whose turning off is asked about: declined, then agreed, then on again with no question
  press "set:$1"
  until_ "asked before $1 is off" "asks [$2]" asks
  key -k Escape
  until_ "Esc keeps $1" "" asks
  until_ "$1 still on" 1 shows "$1" 'switch value 1 '
  press "set:$1"
  until_ "asked again of $1" "asks [$2]" asks
  [ -z "${3:-}" ] || shot "$3"
  key -k Right -k Return
  until_ "$1 off" 1 shows "$1" 'switch value 0 '
  press "set:$1"
  until_ "$1 on again, with no question" 1 shows "$1" 'switch value 1 '
}

case "${PAGES_PART:-}" in
  glass)
    start glass Glass keyboard
    until_ "the keyboard's keys" 1 shows omarchy.input_file 'says <Edit file>'
    press set:key:omarchy.shortcuts
    until_ "the shortcuts are asked for" 1 asked omarchy-menu-keybindings
    press set:key:omarchy.input_file
    until_ "the file is opened as the menu opens it" 1 asked "omarchy-launch-editor $dir/home/.config/hypr/input.lua"
    shot glass-keyboard
    go mouse
    until_ "the pointer in use" 1 shows omarchy.cursor 'says <Kite>'
    pick omarchy.cursor Adwaita
    until_ "the pointer set" Adwaita value_of cursor
    until_ "and read back" 1 shows omarchy.cursor 'list value 1 says <Adwaita> under <>'
    shot glass-mouse
    go touchpad
    until_ "the touchpad is on" 1 shows omarchy.touchpad 'switch value 1 '
    refused omarchy.touchpad 'Turn the touchpad off?' glass-trackpad-question
    shot glass-trackpad
    go network
    until_ "the wired connection" 1 shows omarchy.ethernet 'switch value 1 says <Connected at 2.5 Gb/s>'
    until_ "the VPN" 1 shows omarchy.vpn 'says <Not connected>'
    refused omarchy.ethernet 'Disconnect Ethernet?'
    pick omarchy.dns Cloudflare
    until_ "DNS set" Cloudflare value_of dns
    shot glass-network
    go general
    shot glass-general
    link about
    until_ "what the computer is" 1 shows omarchy.computer 'says <Made-up 16-core>'
    shot glass-about
    go general
    link storage
    until_ "the disks" 1 shows omarchy.disks 'says <532 GB free of 999 GB>'
    shot glass-storage
    go lock
    until_ "the screen saver in use" 1 shows omarchy.screensaver_kind 'says <terminal-effects>'
    pick omarchy.screensaver_kind stars
    until_ "another chosen" stars value_of saver
    press set:omarchy.screensaver
    until_ "the screen saver off" 1 shows omarchy.screensaver 'switch value 0 '
    shot glass-lock
    go users
    until_ "who" 1 shows omarchy.account 'says <Sam Rivera>'
    shot glass-users
    go printers
    press set:key:omarchy.printers
    until_ "the printers' tool" 1 asked system-config-printer
    go access
    shot glass-access
    # the Control Centre's tiles are chosen on the menu bar's page, and the search has a page of its own
    go menubar
    until_ "the night's tile as it comes" 0 changed quick.night
    press set:quick.night
    until_ "the night's tile left out" 1 changed quick.night
    shot glass-menubar
    press set:quick.night
    until_ "and taken back" 0 changed quick.night
    go search
    press set:app.recent
    until_ "recent items switched off" 1 changed app.recent
    shot glass-find
    press set:app.recent
    until_ "and on again" 0 changed app.recent
    go appearance
    pick app.tinted Tinted
    until_ "the glass is tinted" 1 changed app.tinted
    shot glass-tinted
    go energy
    until_ "the charge" 1 shows omarchy.battery 'says <Battery 82%'
    press set:omarchy.charge_limit
    until_ "the limit" on value_of limit
    shot glass-energy
    press set:search
    key 'scrolling'
    until_ "the search finds it" 1 shows omarchy.input_file 'says <Edit file>'
    shot glass-search
    ;;
  sky)
    # an app of its own, first by name, which says that it was started
    mkdir -p "$XDG_DATA_HOME/applications"
    printf '[Desktop Entry]\nType=Application\nName=Aaa made-up app\nExec=sh -c "echo opened >%s/opened"\n' "$state" >"$XDG_DATA_HOME/applications/aaa-made-up.desktop"
    start sky Skylight home
    until_ "Home" home page_of
    sleep 1
    shot sky-home
    go bluetooth
    link mouse
    until_ "the pointer" 1 shows omarchy.cursor 'says <Kite>'
    shot sky-mouse
    go bluetooth
    shot sky-bluetooth
    link touchpad
    until_ "the touchpad" 1 shows omarchy.touchpad 'switch value 1 '
    shot sky-touchpad
    go wifi
    link network
    until_ "the wired connection" 1 shows omarchy.ethernet 'switch value 1 '
    shot sky-network
    go personalisation
    shot sky-personalisation
    until_ "the preview by day" light preview_light sky-personalisation
    link start
    until_ "recent items as the look has them" 0 changed app.recent
    press set:app.recent
    until_ "and switched off" 1 changed app.recent
    shot sky-start
    press set:app.recent
    until_ "on again" 0 changed app.recent
    go personalisation
    link fonts
    until_ "the font" 1 shows omarchy.font 'says <JetBrainsMono Nerd Font>'
    pick omarchy.font 'CaskaydiaMono Nerd Font'
    until_ "another font" "CaskaydiaMono Nerd Font" value_of font
    shot sky-fonts
    go personalisation
    link lock
    until_ "the lock screen's" 1 shows omarchy.screensaver_kind 'says <terminal-effects>'
    shot sky-lock
    go system
    shot sky-system
    link focus
    until_ "do not disturb is off" 1 shows omarchy.dnd 'switch value 0 '
    shot sky-focus
    # snapping is one switch, and its parts say nothing while it is off
    go system
    link multitasking
    sleep 0.6
    shot sky-multitasking
    press set:app.tile
    until_ "snapping switched off" 1 changed app.tile
    shot sky-multitasking-off
    press set:app.tile
    press set:app.snap_offer
    until_ "a part of it off" 1 changed app.snap_offer
    press set:app.snap_offer
    until_ "and on again" 0 changed app.snap_offer
    go time
    shot sky-time
    # what is typed is suggested under the box, the page staying; one is pressed and gone to
    press set:search
    key 'snap'
    until_ "suggestions under the box" 1 offered
    shot sky-search
    press "$(system | grep -o 'set:offer:[a-z_-]*:0' | head -1)"
    until_ "the suggestion is gone to" 0 offered
    shot sky-offered
    go wifi
    until_ "the VPN among the network's rows" 1 shows omarchy.vpn 'says <Not connected>'
    go update
    until_ "a newer version waits" 1 shows omarchy.updates 'waits'
    shot sky-update
    go desktop
    until_ "the editor" 1 shows omarchy.editor 'says <Neovim>'
    shot sky-apps
    link installed
    until_ "the installed apps" installed page_of
    sleep 0.6
    shot sky-installed
    press "set:key:apps.installed=aaa-made-up.desktop"
    until_ "its key opens the app" opened value_of opened
    go users
    shot sky-accounts
    go access
    shot sky-access
    touch "$state/no-touchpad"
    start night Skylight home --do 'night on'
    until_ "Home by night" home page_of
    go bluetooth
    sleep 0.6
    [[ $(system) != *link:page.touchpad* ]] || fail "a touchpad's page without a touchpad"
    shot sky-night-bluetooth
    # the preview of the desk is the wallpaper in use: by night the night's, near black at its corner
    go personalisation
    until_ "the preview by night" dark preview_light sky-night-personalisation
    go system
    link about
    until_ "by night, the computer" 1 shows omarchy.computer 'says <Made-up 16-core>'
    shot sky-night-about
    start gnight Glass lock --do 'night on'
    until_ "by night, the lock screen" 1 shows omarchy.screensaver_kind 'says <terminal-effects>'
    shot glass-night-lock
    # over another window its pictures are as bright as on the ground: its own shadow is not on them
    printf '[Desktop Entry]\nType=Application\nName=Made-up under\nExec=foot -o csd.preferred=none sleep 60\n' >"$XDG_DATA_HOME/applications/made-up-under.desktop"
    start under Skylight personalisation --do 'night on' --do 'app.start made-up-under'
    until_ "the window under it" 1 under_it
    sleep 1
    # the app fills the screen, then Settings' key on the taskbar brings Settings over it
    key -M logo -k Up -m logo
    sleep 1
    read -r x y <<<"$(grep '^dock:' "$log" | tail -1 | sed -n 's/.*\[Settings:[0-9]* \([0-9]*\),\([0-9]*\)\].*/\1 \2/p')"
    click "$x" "$y"
    until_ "Settings over it" 1 in_use_settings
    until_ "its pictures over a window" bright brightest set:theme sky-night-over
    ;;
esac

! grep -h 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out"/*.log || fail "messages of the card"
! grep -m 3 -h 'views differ' "$out"/*.log || fail "a view shows a stale picture"
[ "$failed" = 0 ] && say ok
exit "$failed"
