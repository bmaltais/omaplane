#!/usr/bin/env bash
# The Control Centre by real pointer and keys, in one hidden session against a made-up computer: commands of its
# own in a folder (`OMAPLANE_SYSTEM`, first on PATH), a sound server of its own and a session bus of its own. The
# computer's own commands, network, Bluetooth and sound are out of reach. Checked: without the folder no command
# runs and only what needs none is there; the tiles and what they say, by day and night; a press on each kind, read
# back; the lists; the keys; the right click to a settings page; a device that is not there; nothing run at rest.
# Then Skylight's quick settings, the same component by its own file: where it and its tiles lie over the bar, day
# and night, a press on a tile, the slider's row, the lists, the foot's key, and the ways it closes.
#   tools/control.sh [OUT]
# shellcheck disable=SC2329
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

# ---- outside: the real commands, buses and sound devices out of reach
if [ -z "${CONTROL_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out control)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  dir=$(mktemp -d /tmp/desk-control.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  mkdir -p "$dir/config/wireplumber/wireplumber.conf.d" "$dir/run" "$dir/state" "$dir/home"
  chmod 700 "$dir/run"
  printf 'wireplumber.profiles = { main = {\n  monitor.alsa = disabled\n  monitor.alsa-midi = disabled\n  monitor.bluez = disabled\n  monitor.bluez-midi = disabled\n  monitor.v4l2 = disabled\n  monitor.libcamera = disabled\n  support.reserve-device = disabled\n} }\n' \
    >"$dir/config/wireplumber/wireplumber.conf.d/no-devices.conf"
  hide=(--tmpfs /dev/snd --tmpfs /run/dbus)
  [ -d /usr/share/omarchy ] && hide+=(--tmpfs /usr/share/omarchy)
  for at in /usr/bin/omarchy* /usr/local/bin/omarchy* /usr/bin/nmcli /usr/bin/bluetoothctl /usr/bin/hyprctl /usr/bin/gsettings /usr/bin/powerprofilesctl; do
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
  timeout 200 bwrap --dev-bind / / "${hide[@]}" --unshare-net --unshare-pid --proc /proc --die-with-parent \
    env -u PULSE_RUNTIME_PATH -u PIPEWIRE_REMOTE -u PIPEWIRE_RUNTIME_DIR -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY \
    PULSE_SERVER="unix:$dir/run/pulse/native" CONTROL_INSIDE="$dir" GIO_USE_VFS=local dbus-run-session -- "$here/tools/control.sh" "$out" || status=$?
  echo "control: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

dir=$CONTROL_INSIDE
out=$1
private=(env "HOME=$dir/home" "XDG_RUNTIME_DIR=$dir/run" "PIPEWIRE_RUNTIME_DIR=$dir/run" "XDG_CONFIG_HOME=$dir/config" "XDG_STATE_HOME=$dir/state")

device() { # kind, name, what it is called
  local class=()
  [ "$1" = input ] && class=(media.class=Audio/Source/Virtual)
  pactl load-module module-null-sink "${class[@]}" "sink_name=$2" "sink_properties=\"device.description='$3'\""
}

# ---- inside, first: the sound server and the made-up commands
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  "${private[@]}" pipewire >"$dir/pipewire.log" 2>&1 &
  "${private[@]}" wireplumber >"$dir/wireplumber.log" 2>&1 &
  "${private[@]}" pipewire-pulse >"$dir/pulse.log" 2>&1 &
  for _ in $(seq 100); do pactl info >/dev/null 2>&1 && break; sleep 0.1; done
  device output spk "Test speakers" >/dev/null
  device output head "Test headphones" >/dev/null
  device input mic "Test desk microphone" >/dev/null
  pactl set-default-sink spk
  pactl set-default-source mic
  mkdir -p "$dir/bin"
  : >"$dir/state/calls"
  cat >"$dir/bin/stand-in" <<'STAND'
#!/usr/bin/env bash
# The commands of a made-up computer, by the name they are called; $SYSTEM_STATE holds what it is like.
state=$SYSTEM_STATE
me=$(basename "$0")
echo "$me $*" >>"$state/calls"
get() { cat "$state/$1" 2>/dev/null || echo "$2"; }
put() { echo "$2" >"$state/$1"; }
flip() { if [ "$(get "$1" false)" = true ]; then put "$1" false; else put "$1" true; fi; }
case "$me $*" in
  "omarchy-toggle-nightlight --status") printf '{"enabled":%s,"temperature":6000}\n' "$(get night false)" ;;
  "omarchy-toggle-nightlight ") flip night ;;
  "omarchy-shell notifications isDnd") if [ "$(get dnd false)" = true ]; then echo on; else echo off; fi ;;
  "omarchy-toggle-notification-silencing ") flip dnd ;;
  "omarchy-toggle-idle status") printf '{"enabled":%s}\n' "$(get awake false)" ;;
  "omarchy-toggle-idle stay-awake") put awake true ;;
  "omarchy-toggle-idle allow-idle") put awake false ;;
  "omarchy-powerprofiles-list --active-state")
    on=$(get power balanced)
    for p in power-saver balanced performance; do printf '%s\t%s\n' "$p" "$([ "$p" = "$on" ] && echo 1 || echo 0)"; done ;;
  "omarchy-powerprofiles-set autodetect "*) put power "$2" ;;
  "nmcli radio wifi") if [ "$(get wifi true)" = true ]; then echo enabled; else echo disabled; fi ;;
  "nmcli radio wifi on") put wifi true ;;
  "nmcli radio wifi off") put wifi false ;;
  # asked before the Wi-Fi goes off: with its wire this computer stays on the network (tools/wireless.sh has the rest)
  "nmcli -t -f DEVICE,TYPE,STATE,IP4-CONNECTIVITY device") printf 'eth0:ethernet:connected:full\nwlan0:wifi:connected:full\n' ;;
  "nmcli -t -f TYPE,STATE,CONNECTION device")
    echo "ethernet:connected:Made-up wire"
    case "$(get wifi-device yes) $(get wifi true)" in
      "yes true") echo "wifi:connected:Made-up net" ;;
      "yes false") echo "wifi:unavailable:" ;;
    esac ;;
  "bluetoothctl show")
    if [ "$(get bt-device yes)" != yes ]; then echo "No default controller available"; exit 1; fi
    printf 'Controller 00:00:00:00:00:00 (public)\n\tPowered: %s\n' "$([ "$(get bt true)" = true ] && echo yes || echo no)" ;;
  "bluetoothctl power on") put bt true ;;
  "bluetoothctl power off") put bt false ;;
  "bluetoothctl devices Connected") [ "$(get bt true)" = true ] && echo "Device 00:00:00:00:00:01 Made-up phones" || true ;;
  "omarchy-monitor-state ")
    printf '60\n\nHEADLESS-1\n\n\nHEADLESS-1\n1\n[{"name":"HEADLESS-1","focused":true,"enabled":true,"width":1920,"height":1080,"refreshRate":60,"scale":1,"x":0,"y":0,"transform":0,"mirrorOf":"none","availableModes":["1920x1080@60.00Hz"],"brightness":%s}]\n\n' "$(get light 60)" ;;
  "omarchy-brightness-display --no-osd --monitor HEADLESS-1 "*%) put light "${4%\%}" ;;
  *) echo "the stand-in knows no $me $*" >&2; exit 1 ;;
esac
STAND
  chmod +x "$dir/bin/stand-in"
  for name in omarchy-toggle-nightlight omarchy-shell omarchy-toggle-notification-silencing omarchy-toggle-idle \
    omarchy-powerprofiles-list omarchy-powerprofiles-set nmcli bluetoothctl omarchy-monitor-state \
    omarchy-hyprland-monitor-resolution omarchy-hyprland-monitor-scaling omarchy-hyprland-monitor-rotate omarchy-brightness-display; do
    ln -sf stand-in "$dir/bin/$name"
  done
  export PATH="$dir/bin:$PATH" SYSTEM_STATE=$dir/state
  # proof that only the stand-ins can be reached
  for name in nmcli bluetoothctl omarchy-toggle-nightlight omarchy-powerprofiles-set; do
    [ "$(command -v "$name")" = "$dir/bin/$name" ] || { echo "control: $name is not the stand-in"; exit 1; }
    for at in $(type -ap "$name" | tail -n +2); do
      if [ -s "$at" ] && [ -x "$at" ]; then echo "control: the real $at can be run"; exit 1; fi
    done
  done
  status=0
  timeout 180 tools/headless.sh env PULSE_SERVER="unix:$dir/run/pulse/native" CONTROL_BUS="$DBUS_SESSION_BUS_ADDRESS" "$here/tools/control.sh" "$out" || status=$?
  cp "$dir/state/calls" "$out/calls" 2>/dev/null || true
  [ "$status" = 0 ] || tail -5 "$dir/pulse.log"
  exit "$status"
fi

# ---- inside the hidden session
failed=0
say() { echo "control: $*"; }
fail() { say "FAILED: $*"; failed=1; }
export HOME=$dir/home XDG_CONFIG_HOME=$dir/home/.config XDG_CACHE_HOME=$dir/cache XDG_DATA_HOME=$dir/data
export DBUS_SESSION_BUS_ADDRESS=$CONTROL_BUS
state=$dir/state
log=$out/desk.log

mkfifo "$dir/pointer.fifo"
"$out/pointer" <"$dir/pointer.fifo" &
pointer=$!
exec 3>"$dir/pointer.fifo"
desk=
trap 'kill $desk "$pointer" 2>/dev/null || true; wait $desk 2>/dev/null || true' EXIT

start() { # log, OMAPLANE_SYSTEM, more arguments
  log=$out/$1.log
  local system=$2
  shift 2
  if [ -n "$desk" ]; then kill "$desk" 2>/dev/null && wait "$desk" 2>/dev/null || true; fi
  : >"$state/calls"
  OMAPLANE_SYSTEM=$system build/desk --stats --check-views --do 'app.close console' --do 'look Glass' "$@" >"$log" 2>&1 &
  desk=$!
}
point() { echo "$*" >&3; sleep 0.07; }
click() { point "to $1 $2"; point down; point up; }
quiet() { point "to 400 900"; }
key() { wtype -s 100 -d 30 "$@"; }
tiles() { grep "^control:" "$log" | tail -1; }
has() { tiles | grep -cF -- "$1" || true; }
at() { tiles | grep -o "\[$1 [0-9]*,[0-9]*\]" | head -1 | sed 's/.* \([0-9]*\),\([0-9]*\)\]/\1 \2/'; }
press() {
  local x y
  read -r x y <<<"$(at "$1")"
  [ -n "${y:-}" ] || { fail "nothing called $1: $(tiles)"; return 0; }
  click "$x" "$y"
}
rbutton() { # name
  local x y
  read -r x y <<<"$(at "$1")"
  point "to $x $y"
  point rdown
  point rup
}
until_() { # what, wanted, command...
  local got=
  for _ in $(seq 60); do
    got=$("${@:3}")
    [ "$got" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: '$got', not '$2': $(tiles)"
}
asked() { grep -c -- "^$1" "$state/calls" || true; }
value_of() { cat "$state/$1" 2>/dev/null || echo none; }
shot() { sleep 0.7; grim "$out/$1.png"; }
key_at() { grep "^top:" "$log" | tail -1 | sed -n 's/.*\[control \([0-9]*\)+\([0-9]*\).*/\1 \2/p'; }
open_it() {
  local x w
  until_ "its key in the bar" 1 bar_has_key
  read -r x w <<<"$(key_at)"
  click $((x + w / 2)) 15
  until_ "open" 1 has 'open true far 1.0 '
}
bar_has_key() { grep "^top:" "$log" | tail -1 | grep -c '\[control ' || true; }
closed() { until_ "${1:-closed}" 0 has 'open true '; }

# ---- without a folder of commands: nothing is run, and what needs none is there
start none 0
open_it
sleep 1
for t in wifi bluetooth power nightlight awake dnd; do
  [ "$(has "{$t ")" = 0 ] || fail "$t is there without the folder: $(tiles)"
done
for t in night mic volume media; do
  [ "$(has "{$t ")" = 1 ] || fail "$t is not there: $(tiles)"
done
[ ! -s "$state/calls" ] || fail "a command ran without the folder: $(cat "$state/calls")"
quiet
shot none

# ---- Wi-Fi and the battery in the bar, from files standing in for the kernel's; a press on Wi-Fi lists the networks
m=$dir/machine
mkdir -p "$m/sys/class/net/wlan0/wireless" "$m/sys/class/power_supply/BAT0" "$m/proc/net"
printf 'Inter-| sta-|\n face | tus |\n wlan0: 0000   35.  -56.  -256\n' >"$m/proc/net/wireless"
echo 80 >"$m/sys/class/power_supply/BAT0/capacity"
piece_at() { grep "^top:" "$log" | tail -1 | sed -n "s/.*\[$1 \([0-9]*\)+\([0-9]*\).*/\1 \2/p"; }
has_piece() { piece_at "$1" | grep -c . || true; }
OMAPLANE_MACHINE=$m start machine "$dir/bin"
until_ "Wi-Fi's key in the bar" 1 has_piece wifi
until_ "the battery's" 1 has_piece battery
quiet
shot machine
read -r x w <<<"$(piece_at wifi)"
click $((x + w / 2)) 15
until_ "the page of networks" 1 bash -c "grep '^system:' '$log' | tail -1 | grep -c '^system: wifi '"
shot machine-wifi

# ---- with it
start all "$dir/bin"
until_ "its key" 1 bar_has_key
sleep 0.5
[ ! -s "$state/calls" ] || fail "a command ran before it was opened: $(cat "$state/calls")"
open_it
until_ "Wi-Fi and its network" 1 has '{wifi on 0 <Made-up net>}'
until_ "Bluetooth and its device" 1 has '{bluetooth on 0 <Made-up phones>}'
until_ "power" 1 has '<Balanced>'
until_ "the media keys" 1 has '{media off dim 0 <Not Playing>}'
quiet
shot open-day
sleep 1
n=$(wc -l <"$state/calls")
frames=$(grep -c . "$log")
sleep 2
[ "$(wc -l <"$state/calls")" = "$n" ] || fail "commands go on while it lies open"
say "lines said in 2 s at rest, open: $(($(grep -c . "$log") - frames))"

# a press beside the disc of Wi-Fi switches nothing
read -r x y <<<"$(at press.wifi)"
click $((x + 30)) "$y"
sleep 0.5
[ "$(asked 'nmcli radio wifi off')" = 0 ] || fail "a press beside the disc switched Wi-Fi"
press disc.wifi
until_ "Wi-Fi off, read back" 1 has '{wifi off 0 <Off>}'
press disc.wifi
until_ "and on" 1 has '{wifi on 0 <Made-up net>}'
press disc.bluetooth
until_ "Bluetooth off" 1 has '{bluetooth off 0 <Off>}'
press disc.bluetooth
until_ "and on" 1 has '{bluetooth on 0 <Made-up phones>}'
press press.dnd
until_ "Focus on" 1 has '{dnd on'
press press.nightlight
until_ "night light on" 1 has '{nightlight on'
# undo takes back the night light, and does not switch Wi-Fi, though that was pressed after it
press disc.wifi
until_ "Wi-Fi off once more" 1 has '{wifi off 0 <Off>}'
n=$(asked 'nmcli radio wifi on')
key -M ctrl -k z -m ctrl
until_ "undo: the night light off" 1 has '{nightlight off'
sleep 0.5
[ "$(asked 'nmcli radio wifi on')" = "$n" ] || fail "undo switched Wi-Fi"
press disc.wifi
until_ "Wi-Fi on once more" 1 has '{wifi on 0 <Made-up net>}'
press press.nightlight
until_ "night light on again" 1 has '{nightlight on'
press press.awake
until_ "stay awake on" 1 has '{awake on'
press press.mic
until_ "the microphone muted" 1 has '{mic on'
quiet
shot on-day
press press.mic
until_ "and not" 1 has '{mic off'

# the screen's light
until_ "its light read" 1 has '{brightness off '
read -r x y <<<"$(at slide.brightness)"
click $((x - 40)) "$y"
for _ in $(seq 40); do [ "$(value_of light)" != 60 ] && break; sleep 0.1; done
[ "$(value_of light)" -lt 60 ] 2>/dev/null || fail "a press left of the light's knob left it at $(value_of light)"

# the slider, and the list of outputs
read -r x y <<<"$(at slide.volume)"
point "to $x $y"
point down
point "to $((x - 40)) $y"
point "to $((x - 70)) $y"
point up
volume() { pactl get-sink-volume spk | grep -o '[0-9]*%' | head -1 | tr -d '%'; }
sleep 0.4
[ "$(volume)" -lt 40 ] || fail "the drag left the volume at $(volume)"
press more.volume
until_ "the outputs" 1 has '(Test headphones)'
quiet
shot list-output
press choice.1
until_ "back to the tiles, on the headphones" 1 has '<Test headphones>'

# the power list, and out of it by Esc
press press.power
until_ "the profiles" 1 has '(Balanced used)'
key -k Escape
until_ "Esc goes back to the tiles" 1 has 'list <>'
[ "$(has 'open true')" = 1 ] || fail "Esc out of a list closed it"
press press.power
until_ "again" 1 has '(Balanced used)'
press choice.2
until_ "performance set and read back" 1 has '<Performance>'
[ "$(value_of power)" = performance ] || fail "power is $(value_of power)"

# night, and the look of it then
press press.night
until_ "night" 1 has '{night on'
quiet
shot on-night

# keys: the first arrow shows them, Space presses
key -k Right
until_ "the keys are shown" 1 has 'keys true 0'
key -k space
until_ "Space on the first" 1 has '{wifi off'
key -k space
until_ "and again" 1 has '{wifi on'
quiet
shot keys
key -k Escape
closed "Esc closes"

# closed, nothing is read; opened again, all is read anew; a right click goes to the page
n=$(wc -l <"$state/calls")
sleep 1.5
[ "$(wc -l <"$state/calls")" = "$n" ] || fail "commands run while it is closed"
open_it
until_ "read anew" 1 has '{dnd on'
rbutton press.dnd
closed "the right click closes it"
page() { grep "^system:" "$log" | tail -1 | awk '{ print $2 }'; }
until_ "the page of Focus" notifications page

# a device that is not there: its tile is gone and the others close up
echo no >"$state/bt-device"
echo no >"$state/wifi-device"
start gone "$dir/bin"
open_it
until_ "no Wi-Fi tile" 0 has '{wifi '
until_ "no Bluetooth tile" 0 has '{bluetooth '
until_ "power has read" 1 has '<Performance>'
quiet
shot gone

# ---- Skylight's quick settings: the same component by its own file, over the bar over the whole edge
echo yes >"$state/bt-device"
echo yes >"$state/wifi-device"
piece() { grep "^dock:" "$log" | tail -1 | grep -o "{$1 [0-9]*,[0-9]*" | grep -o '[0-9]*,[0-9]*' | tr ',' ' '; }
keyed() { [ -n "$(piece quick)" ] && echo 1 || echo 0; }
sky_open() {
  local x y
  until_ "the bar's key" 1 keyed
  read -r x y <<<"$(piece quick)"
  click "$x" "$y"
  until_ "open over the bar" 1 has 'open true far 1.0 '
}
for night in 0 1; do
  OMAPLANE_MACHINE=$m start "sky-$night" "$dir/bin" --do 'look Skylight' --change "app.night=$night"
  sky_open
  until_ "all has read" 1 has '{dnd '
  until_ "360 wide, 12 from the right and over the bar" 1 has 'panel 1548,612,360,408 '
  # three across, 96 by 48, the next row 96 down; the slider's row and the foot's key
  until_ "the first tile" 1 has '[tile.wifi 1572,636,96,48]'
  until_ "the fourth under it" 1 has '[tile.nightlight 1572,732,96,48]'
  until_ "the light's row" 1 has '[tile.brightness 1572,828,312,72]'
  until_ "the volume's row" 1 has '[tile.volume 1572,900,312,72]'
  until_ "the key in the foot" 1 has '[press.settings 1876,996]'
  until_ "the charge at its left, from the made-up battery" 1 has '[press.battery '
  # the bar says the sound, so it has no tab of its own at the top edge
  [[ "$(grep '^audio:' "$log" | tail -1)" != *'shown true'* ]] || fail "the sound has a tab beside the bar"
  quiet
  shot "sky-$night"
done
# two rows of tiles at once: the others are on a second page, by its dot
press dot.1
until_ "the second page" 1 has ' turned 1'
until_ "its first tile where the first page's was" 1 has '[tile.mic 1572,636,96,48]'
quiet
shot sky-page2
press dot.0
until_ "and the first again" 1 has '[tile.wifi 1572,636,96,48]'
was=$(value_of night)
press press.nightlight
until_ "a tile switches" "$([ "$was" = true ] && echo false || echo true)" value_of night
press press.wifi
until_ "the whole Wi-Fi tile switches it" false value_of wifi
press press.wifi
until_ "and back" true value_of wifi
loud() { pactl get-sink-volume @DEFAULT_SINK@ | grep -o '[0-9]*%' | head -1 | tr -d '%'; }
before=$(loud)
read -r x y <<<"$(at slide.volume)"
point "to $x $y"
point down
point "to $((x - 60)) $y"
point up
sleep 0.5
[ "$(loud)" -lt "$before" ] || fail "the drag left the volume at $(loud), was $before"
press more.volume
until_ "the outputs in the pane" 1 has '(Test headphones'
press back
press press.power
until_ "the power modes in the pane" 1 has '(Balanced'
press back
# the pencil: a press leaves a tile out without switching it, and it stays out once the pane is shut
press press.edit
until_ "the pencil's way" 1 has ' editing '
press press.wifi
until_ "Wi-Fi is left out" 1 has '{wifi left-out '
[ "$(value_of wifi)" = true ] || fail "leaving a tile out switched Wi-Fi off"
quiet
shot sky-edit
press press.edit
until_ "the others close up" 1 has '[tile.bluetooth 1572,'
[[ "$(grep "^dock:" "$log" | tail -1)" != *'[tile.wifi '* ]] || fail "the tile left out is still there"
click 400 600
closed "shut with a tile left out"
sky_open
[[ "$(grep "^dock:" "$log" | tail -1)" != *'[tile.wifi '* ]] || fail "the tile left out is back after opening"
press press.edit
until_ "it is there to be taken back" 1 has '{wifi left-out '
press press.wifi
until_ "taken back" 1 has '{wifi on'
key -k Escape
until_ "Esc leaves the pencil's way, the pane open" 1 has '[tile.wifi 1572,636,96,48]'
press press.settings
closed "the key in the foot closes it and opens the settings"
grep -q '^system:' "$log" || fail "no settings"
sky_open
click 400 600
closed "a press beside closes it"
sky_open
key -k Escape
closed "Esc closes it"
sky_open
read -r x y <<<"$(piece quick)"
click "$x" "$y"
closed "its key closes it"

[ "$failed" = 0 ] && say ok
exit "$failed"
