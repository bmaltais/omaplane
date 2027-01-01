#!/usr/bin/env bash
# The Displays page in Skylight and Glass by real pointer and keys, in one hidden session, against a made-up
# computer of three screens: commands of its own in a folder (`OMAPLANE_SYSTEM`, first on PATH). The computer's own
# commands and hyprctl are hidden from the session, and that is checked before anything is pressed; no screen of
# the computer's is read or changed. Checked: without the folder no command and no row; the drawing; brightness;
# scale, rotation and resolution asked about and put back (Esc, no answer, omaplane ending) or kept; arrange by
# drag and Apply; Identify; Glass's sizes and arrangement; the session's own screen changing under omaplane.
#   tools/displays.sh [OUT]
# shellcheck disable=SC2329
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

# ---- outside: the real commands out of reach
if [ -z "${DISPLAYS_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out displays)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  dir=$(mktemp -d /tmp/desk-displays.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  hide=(--tmpfs /run/dbus --tmpfs /dev/snd)
  [ -d /usr/share/omarchy ] && hide+=(--tmpfs /usr/share/omarchy)
  for at in /usr/bin/omarchy* /usr/local/bin/omarchy* /usr/bin/hyprctl /usr/bin/brightnessctl /usr/bin/ddcutil /usr/bin/hyprsunset /usr/bin/gsettings; do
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
  timeout 160 bwrap --dev-bind / / "${hide[@]}" --unshare-net --unshare-pid --proc /proc --die-with-parent \
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY DISPLAYS_INSIDE="$dir" "$here/tools/displays.sh" "$out" || status=$?
  echo "displays: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

dir=$DISPLAYS_INSIDE
out=$1

# ---- inside, first: the stand-ins, the proof, the hidden session
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  mkdir -p "$dir/bin" "$dir/home" "$dir/state"
  : >"$dir/state/calls"
  # name make model width height rate scale x y transform brightness(null: cannot)
  jq -n '[["HEADLESS-1","Acme","Vista 24",0,60],["DP-2","Acme","Vista 24",1920,80],["HDMI-A-1","Globex","Panel 27",3840,null]]
    | to_entries | map({name: .value[0], make: .value[1], model: .value[2], enabled: true, focused: (.key == 0),
      width: 1920, height: 1080, physicalWidth: 530, physicalHeight: 300, refreshRate: 60.0, scale: 1,
      x: .value[3], y: 0, transform: 0, mirrorOf: "none",
      availableModes: ["1920x1080@60.00Hz","1920x1080@74.97Hz","1680x1050@59.95Hz","1280x1024@60.02Hz","1280x720@60.00Hz"],
      brightness: .value[4]})' >"$dir/state/screens.json"
  cat >"$dir/bin/stand-in" <<'STAND'
#!/usr/bin/env bash
# Omarchy's commands of a made-up computer's screens. $SYSTEM_STATE/screens.json holds what they are like.
state=$SYSTEM_STATE
me=$(basename "$0")
echo "$me $*" >>"$state/calls"
[ ! -e "$state/fail.$me" ] || { echo "this screen says no" >&2; exit 1; }
change() { jq "$@" "$state/screens.json" >"$state/screens.new" && mv "$state/screens.new" "$state/screens.json"; }
one() { change --arg n "$1" "map(if .name == \$n then $2 else . end)"; }
case "$me" in
  omarchy-monitor-state)
    printf '60\n\n%s\n\n\n%s\n1\n' HEADLESS-1 HEADLESS-1
    jq -c . "$state/screens.json"
    echo ;;
  omarchy-hyprland-monitor-resolution)
    size=${3%@*}
    rate=60
    case "$3" in *@*) rate=${3#*@} ;; esac
    one "$2" ".width = ${size%x*} | .height = ${size#*x} | .refreshRate = $rate" ;;
  omarchy-hyprland-monitor-scaling) one "$2" ".scale = $3" ;;
  omarchy-hyprland-monitor-rotate) one "$2" ".transform = $(($3 / 90))" ;;
  omarchy-hyprland-monitor-layout)
    for a in "$@"; do
      at=${a#*=}
      one "${a%%=*}" ".x = ${at%x*} | .y = ${at#*x}"
    done ;;
  omarchy-hyprland-monitor-internal-mirror) : ;;
  omarchy-brightness-display) one "$3" ".brightness = ${4%\%}" ;;
  omarchy-toggle-nightlight) [ "${1:-}" = --status ] && echo '{"enabled":false,"temperature":6000}' ;;
  omarchy-display-text-size) [ $# != 0 ] || echo 'text size: 12 px' ;;
  *) echo "the stand-in knows no $me" >&2; exit 1 ;;
esac
STAND
  chmod +x "$dir/bin/stand-in"
  for name in omarchy-monitor-state omarchy-hyprland-monitor-resolution omarchy-hyprland-monitor-scaling omarchy-hyprland-monitor-rotate \
    omarchy-hyprland-monitor-layout omarchy-hyprland-monitor-internal-mirror omarchy-brightness-display omarchy-toggle-nightlight omarchy-display-text-size; do
    ln -s stand-in "$dir/bin/$name"
  done
  unset OMARCHY_PATH
  export HOME=$dir/home PATH="$dir/bin:$PATH" SYSTEM_STATE=$dir/state OMAPLANE_SYSTEM=$dir/bin
  # proof that only the stand-ins can be reached
  for name in "$dir"/bin/omarchy*; do
    name=$(basename "$name")
    [ "$(command -v "$name")" = "$dir/bin/$name" ] || { echo "displays: $name is not the stand-in"; exit 1; }
    for at in $(type -ap "$name" | tail -n +2); do
      if [ -s "$at" ] && [ -x "$at" ]; then echo "displays: the real $at can be run"; exit 1; fi
    done
  done
  if command -v hyprctl >/dev/null && [ -s "$(command -v hyprctl)" ]; then echo "displays: the real hyprctl can be run"; exit 1; fi
  status=0
  timeout 150 tools/headless.sh "$here/tools/displays.sh" "$out" || status=$?
  cp "$dir/state/calls" "$out/calls" 2>/dev/null || true
  exit "$status"
fi

# ---- inside the hidden session
failed=0
say() { echo "displays: $*"; }
fail() { say "FAILED: $*"; failed=1; }
export XDG_CACHE_HOME=$dir/cache
state=$dir/state
log=$out/desk.log
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK

mkfifo "$dir/pointer.fifo"
"$out/pointer" <"$dir/pointer.fifo" &
pointer=$!
exec 3>"$dir/pointer.fifo"
desk=
trap 'kill $desk "$pointer" 2>/dev/null || true; wait $desk 2>/dev/null || true' EXIT

stop() { if [ -n "$desk" ]; then kill "$desk" 2>/dev/null && wait "$desk" 2>/dev/null || true; desk=; fi; }
start() { # log, look, more --do ...
  log=$out/$1.log
  local look=$2
  shift 2
  stop
  build/desk --stats --check-views --do 'app.close console' --do "look $look" "$@" --do 'settings displays' >"$log" 2>&1 &
  desk=$!
}
point() { echo "$*" >&3; sleep 0.07; }
click() { point "to $1 $2"; point down; point up; }
key() { wtype -s 100 -d 20 "$@"; }
system() { grep "^system:" "$log" | tail -1; }
row() { system | grep -o "{display[^}]*}" | grep -F -- "{$1 " || true; }
shows() { row "$1" | grep -cF -- "$2" || true; }
at() { system | grep -o "\[$1 [0-9]*,[0-9]*\]" | head -1 | sed 's/.* \([0-9]*\),\([0-9]*\)\]/\1 \2/'; }
press() {
  local x="" y=""
  for _ in $(seq 20); do
    read -r x y <<<"$(at "$1")"
    [ -n "${y:-}" ] && break
    sleep 0.1
  done
  [ -n "${y:-}" ] || { fail "nothing called $1: $(system)"; return 0; }
  click "$x" "$y"
}
# the page scrolled until the control is in sight
reach() {
  for _ in $(seq 20); do
    [ -n "$(at "$1")" ] && return 0
    point "to 960 600"
    point "wheel ${2:--1}"
    sleep 0.25
  done
  fail "cannot reach $1: $(system)"
}
menu_row() { grep "^menu:" "$log" | tail -1 | grep -o "\[row $1 [0-9]*,[0-9]*\]" | sed 's/.* \([0-9]*\),\([0-9]*\)\]/\1 \2/'; }
pick() { # a list's row, then the menu's
  reach "set:$1"
  press "set:$1"
  local x="" y=""
  for _ in $(seq 30); do
    read -r x y <<<"$(menu_row "$2")"
    [ -n "${y:-}" ] && break
    sleep 0.1
  done
  [ -n "${y:-}" ] || { fail "no menu row $2: $(grep '^menu:' "$log" | tail -1)"; return 0; }
  sleep 0.3
  click "$x" "$y"
}
until_() { # what, wanted, command...
  local got=
  for _ in $(seq 60); do
    got=$("${@:3}")
    [ "$got" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: '$got', not '$2'"
}
asked() { grep -c -- "^$1" "$state/calls" || true; }
last() { grep -- "^$1 " "$state/calls" | tail -1 | cut -d' ' -f2- || true; }
asks() { grep "^front:" "$log" | tail -1 | grep -o "asks \[[^]]*\]" || true; }
the_question() { until_ "asked ($1)" "asks [Keep these changes?]" asks; }
screen() { jq -r ".[$1].$2" "$state/screens.json"; }
shot() { sleep 0.6; grim "$out/$1.png"; }
quiet() { point "to 1900 1000"; }

# ---- without a folder of commands: no row, no command
log=$out/none.log
env OMAPLANE_SYSTEM=0 build/desk --stats --do 'app.close console' --do 'look Skylight' --do 'settings displays' >"$log" 2>&1 &
desk=$!
sleep 2
[ ! -s "$state/calls" ] || fail "a command ran without the folder: $(cat "$state/calls")"
grep -q '{display' "$log" && fail "a row without the folder"
stop

# ---- a 3D look: the plain rows
start plain 1
until_ "the rows in a 3D look" 1 shows display.screen 'value 0 '
quiet
shot plain

# ---- Skylight
start skylight Skylight
until_ "the three screens" 1 shows display.map 'screens 1*:0,0,1920,1080 2:1920,0,1920,1080 3:3840,0,1920,1080'
[ "$(asked omarchy-monitor-state)" = 2 ] || fail "read $(asked omarchy-monitor-state) times, not once a page"
quiet
shot skylight
press set:screen:1
until_ "the second chosen" 1 shows display.map ' 2*:'
reach set:display.brightness
press set:display.brightness
until_ "its brightness set" 1 asked omarchy-brightness-display
case "$(last omarchy-brightness-display)" in "--no-osd --monitor DP-2 "*%) ;; *) fail "brightness: $(last omarchy-brightness-display)" ;; esac

pick display.scale 150%
the_question scale
shot question
[ "$(last omarchy-hyprland-monitor-scaling)" = "--monitor DP-2 1.5" ] || fail "scale: $(last omarchy-hyprland-monitor-scaling)"
key -k Escape
until_ "Esc puts the scale back" 1 screen 1 scale
until_ "and the question goes" "" asks
until_ "by the same commands" "--monitor DP-2 1" last omarchy-hyprland-monitor-scaling
until_ "the places too" "HEADLESS-1=0x0 DP-2=1920x0 HDMI-A-1=3840x0" last omarchy-hyprland-monitor-layout

pick display.orientation Portrait
the_question rotation
# (Keep stands on the left, as Windows has it)
key -k Left -k Return
until_ "kept" "" asks
sleep 0.5
[ "$(screen 1 transform)" = 1 ] || fail "not kept: $(screen 1 transform)"
[ "$(last omarchy-hyprland-monitor-rotate)" = "--monitor DP-2 90" ] || fail "rotate: $(last omarchy-hyprland-monitor-rotate)"

pick display.resolution "1280 × 1024"
the_question resolution
[ "$(last omarchy-hyprland-monitor-resolution)" = "--monitor DP-2 1280x1024" ] || fail "resolution: $(last omarchy-hyprland-monitor-resolution)"
start_of=$SECONDS
sleep 12
[ "$(screen 1 width)" = 1280 ] || fail "put back too soon"
until_ "no answer puts it back" 1920 screen 1 width
say "put back after about $((SECONDS - start_of)) s with no answer"
[ "$(last omarchy-hyprland-monitor-resolution)" = "--monitor DP-2 1920x1080@60" ] || fail "undo: $(last omarchy-hyprland-monitor-resolution)"

# a screen's most pictures a second is omaplane's own: kept under its name, and no command is run
calls=$(wc -l <"$state/calls")
pick display.pictures 24
until_ "its own most pictures a second" 1 shows display.pictures 'value 4 '
kept_line() { grep -hs '^app.pictures_on' "${XDG_CONFIG_HOME:-$HOME/.config}/omaplane/settings.conf" || true; }
until_ "kept under its name" "app.pictures_on = DP-2 24" kept_line
[ "$(tail -n "+$((calls + 1))" "$state/calls" | grep -cv monitor-state || true)" = 0 ] || fail "a command ran for it: $(tail -n "+$((calls + 1))" "$state/calls")"
shot pictures
for _ in $(seq 12); do point "to 960 600"; point "wheel 1"; done
reach set:screen:2 1
read -r x1 y1 <<<"$(at set:screen:0)"
read -r x3 y3 <<<"$(at set:screen:2)"
point "to $x3 $y3"
point down
point "to $(((x1 + x3) / 2)) $((y1 + 20))"
point "to $x1 $((y1 + 90))"
sleep 0.3
point up
until_ "dragged, to be applied" 1 shows display.map ' apply'
quiet
shot dragged
press set:key:display.apply
the_question arrange
case "$(last omarchy-hyprland-monitor-layout)" in *HDMI-A-1=0x*) ;; *) fail "layout: $(last omarchy-hyprland-monitor-layout)" ;; esac
key -k Right -k Return
until_ "kept" "" asks
# the keys under the drawing move once Apply is gone
sleep 0.6
press set:key:display.identify
until_ "a number on the screen" "asks [Vista 24]" asks
shot identify
until_ "gone again" "" asks

echo 1 >"$state/fail.omarchy-hyprland-monitor-scaling"
pick display.scale 125%
until_ "a failing command says why" 1 shows display.map 'under <this screen says no>'
until_ "and asks nothing" "" asks
rm "$state/fail.omarchy-hyprland-monitor-scaling"

# omaplane ending puts back
pick display.scale 150%
the_question ending
stop
[ "$(screen 1 scale)" = 1 ] || fail "ended with the change not put back: scale $(screen 1 scale)"

# night
start night Skylight --do 'night on=true'
until_ "by night" 1 shows display.map 'screens'
quiet
shot skylight-night

# ---- Glass
start glass Glass --do 'night on=false'
until_ "the screens in Glass" 1 shows display.map 'screens'
quiet
shot glass
press set:key:display.arrange
reach set:key:display.done
shot glass-arrange
press set:key:display.done
reach set:display.scale=1
press set:display.scale=1
the_question sizes
shot glass-question
key -k Escape
until_ "put back" "" asks
sleep 0.6
press set:display.all
until_ "all listed" 1 shows display.all 'value 1 '
reach set:display.resolution
shot glass-all

# the session's own screen changes under omaplane: it follows
swaymsg -q output HEADLESS-1 resolution 1280x720
sleep 1
swaymsg -q output HEADLESS-1 scale 2
sleep 1
shot scale-2
swaymsg -q output HEADLESS-1 scale 1 resolution 1920x1080
sleep 1
kill -0 "$desk" 2>/dev/null || fail "omaplane ended when its screen changed"
start night-glass Glass --do 'night on=true'
until_ "by night" 1 shows display.map 'screens'
quiet
shot glass-night
stop
[ "$failed" = 0 ] && say ok
exit "$failed"
