#!/usr/bin/env bash
# A colour picked off the screen (src/colour_pick*.blood), in a hidden sway with a home of its own, in Glass and in
# Skylight: a picture of known colours; what the loupe says at a patch, at its last pixel and at the next one;
# against what is on the screen (grim); the clipboard, the three keys, the wheel, the screen's corners, the last
# colours in the search and their clearing; and an app of one file that asks for a colour (tools/pick-app). Pictures
# and logs go to OUT.
#   tools/colour-pick.sh [OUT [LOOK...]]
# shellcheck disable=SC2329  # `stop` is run by the trap
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${PICK_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out colour-pick)}")
  mkdir -p "$out"
  shift $(($# > 0 ? 1 : 0))
  [ -x build/desk ] || tools/build.sh
  [ -x build/omaplane-runner ] || ../runner/build.sh build/omaplane-runner || exit 1
  tools/pack-app.sh tools/pick-app "$out" >/dev/null || exit 1
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  status=0
  [ "$#" -gt 0 ] || set -- Glass Skylight
  for look in "$@"; do
    PICK_INSIDE=1 timeout 170 tools/headless.sh "$PWD/tools/colour-pick.sh" "$out" "$look" || status=1
  done
  echo "colour-pick: pictures and logs in $out"
  exit "$status"
fi

out=$1
look=$2
n=${look,,}
S=${OMAPLANE_HEADLESS:-}
[ -n "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "colour-pick: not a scratch home"; exit 9; }
export HOME=$S/home XDG_CACHE_HOME=$S/cache
mkdir -p "$HOME/Applications" "$S/made"
cp "$out/Picker.omaplane" "$HOME/Applications/"
kept=$XDG_STATE_HOME/omaplane/colours

magick -size 600x400 xc:'#1e90ff' -fill '#ff6347' -draw 'rectangle 150,0 299,399' -fill '#2e8b57' -draw 'rectangle 300,0 449,399' \
  -fill '#123456' -draw 'rectangle 450,0 599,399' "$S/made/colours.png"

mkfifo "$S/p.fifo"
"$out/pointer" <"$S/p.fifo" &
ptr=$!
exec 3>"$S/p.fifo"
desk=
stop() {
  [ -z "$desk" ] || { kill "$desk" 2>/dev/null; wait "$desk" 2>/dev/null; }
  kill "$ptr" 2>/dev/null
}
trap stop EXIT
failed=0
fail() { echo "colour-pick($look): FAILED: $*"; failed=1; }
log=$out/$n.log
until_() {
  for _ in $(seq 80); do
    "$@" >/dev/null 2>&1 && return 0
    sleep 0.1
  done
  return 1
}
ask() { timeout 30 build/desk "$@"; }
said() { grep '^shot:' "$log" | tail -1; }
is_said() { said | grep -q -- "$1"; }
wait_said() { until_ is_said "$1" || fail "waited for '$1', have '$(said)'"; }
gone() { is_said 'shot: \(off\|thumb\)'; }
point() { echo "$*" >&3; sleep 0.12; }
click() { point "to $1 $2"; point down; point up; sleep 0.2; }
key() { wtype -k "$1"; sleep 0.2; }
settle() { ask settled 8000 >/dev/null; sleep 0.3; }
seen() { sleep 0.3; grim "$out/$n-$1.png"; }
pixel() { magick "$1" -format "%[hex:u.p{$2,$3}]" info: | cut -c1-6 | tr a-f A-F; }
hex() { said | sed -n 's/.* \(#[0-9A-F]\{6\}\) as .*/\1/p'; }
has_paste() { [ "$(timeout 5 wl-paste -n 2>/dev/null)" = "$1" ]; }
app_says() { ask see window Picker | grep -q -- "$1"; }
pasted() { until_ has_paste "$1" || fail "the clipboard has '$(timeout 5 wl-paste -n)', not '$1'"; }
pick() { ask 'do' 'colour.pick' >/dev/null || fail "colour.pick refused"; wait_said 'pick up'; }
# the pointer at `x y`: the loupe says this colour, which is the screen's
reads() { # x y colour
  point "to $1 $2"
  wait_said "at $1,$2 $3 "
  local there
  there=$(pixel "$out/$n-before.png" "$1" "$2")
  [ "#$there" = "$3" ] || fail "the screen at $1,$2 is #$there, the picture was made with $3"
}
# the loupe is whole on the screen and not over the pointer
beside() { # x y
  point "to $1 $2"
  wait_said "at $1,$2 "
  local fx fy fw fh
  IFS=', x' read -r fx fy fw fh <<<"$(said | sed -n 's/.* face \(.*\)/\1/p')"
  [ "$fx" -ge 0 ] && [ "$fy" -ge 0 ] && [ $((fx + fw)) -le 1920 ] && [ $((fy + fh)) -le 1080 ] || fail "the loupe leaves the screen at $1,$2: $(said)"
  { [ "$1" -lt "$fx" ] || [ "$1" -ge $((fx + fw)) ] || [ "$2" -lt "$fy" ] || [ "$2" -ge $((fy + fh)) ]; } || fail "the loupe is under the pointer at $1,$2: $(said)"
}

build/desk --demo-sound --stats --agents all --app-wait 2 --preset "$look" --do 'app.close console' --do "viewer.open $S/made/colours.png" >"$log" 2>&1 &
desk=$!
until_ grep -q '^frame' "$log" || fail "no picture: $(tail -3 "$log")"
until_ grep -q '^viewer:.*colours' "$log" || fail "the viewer shows no picture"
settle
point "to 40 500"
settle
seen before

# where a patch is on the screen: "x y w h"
patch() { magick "$out/$n-before.png" -alpha off -fill black +opaque "$1" -fill white -opaque "$1" -format '%@' info: | sed 's/[x+]/ /g' | awk '{ print $3, $4, $1, $2 }'; }
read -r bx by bw bh <<<"$(patch '#1e90ff')"
read -r rx _ _ _ <<<"$(patch '#ff6347')"
read -r gx _ gw _ <<<"$(patch '#2e8b57')"
[ "${bw:-0}" -gt 40 ] && [ "$rx" = $((bx + bw)) ] || { fail "the patches are not shown sharp: blue $bx+$bw, red $rx"; exit 1; }
cy=$((by + bh / 2))

# asked for in the search, as the person does it
wtype -M logo -k space -m logo
sleep 0.4
wtype eyedropper
seen search
key Return
wait_said 'pick up'
[ "$failed" = 0 ] || exit 1
reads $((bx + bw / 2)) "$cy" '#1E90FF'
seen loupe
reads $((gx + gw / 2)) "$cy" '#2E8B57'
# to the pixel: the last of one patch, and the next one by an arrow
reads $((bx + bw - 1)) "$cy" '#1E90FF'
seen edge
key Right
wait_said "at $rx,$cy #FF6347 "
seen stepped
wtype -M shift -k Left -m shift
sleep 0.2
wait_said "at $((rx - 10)),$cy #1E90FF "
key Down
wait_said "at $((rx - 10)),$((cy + 1)) "
# a press takes it
point "to $((rx + 20)) $cy"
wait_said '#FF6347'
point down
point up
until_ gone || fail "a press does not end it: $(said)"
pasted '#FF6347'
seen note
grep -q '^#FF6347$' "$kept" || fail "the colour is not kept: $(cat "$kept" 2>&1)"

# the wheel, the corners, and Tab: the way of writing is kept with the settings
pick
point "wheel 2"
wait_said 'zoom 16 '
seen zoomed
point "wheel -4"
wait_said 'zoom 6 '
point "wheel 2"
wait_said 'zoom 10 '
beside 1915 1075
seen corner
beside 3 3
beside 1915 3
beside 3 1075
key Tab
wait_said ' as rgb '
point "to $((bx + bw / 2)) $cy"
wait_said '#1E90FF'
key Return
until_ gone || fail "Enter does not end it: $(said)"
pasted 'rgb(30, 144, 255)'
until_ grep -q '^colour.as = rgb' "$XDG_CONFIG_HOME/omaplane/settings.conf" || fail "the way of writing is not kept"

# Escape leaves, and takes nothing
pick
wait_said ' as rgb '
# asked again with the hand still: the loupe is where the pointer was left
wait_said "at $((bx + bw / 2)),$cy "
key Tab
wait_said ' as hsl '
key Tab
wait_said ' as oklch '
seen oklch
key Tab
wait_said ' as hex '
point "to $((gx + gw / 2)) $cy"
key Escape
until_ gone || fail "Escape does not leave: $(said)"
has_paste 'rgb(30, 144, 255)' || fail "Escape changed the clipboard"
[ "$(wc -l <"$kept")" = 2 ] || fail "not two colours kept: $(cat "$kept")"

# the last colours are offered in the search, under the picker: the first of them copies the latest again
wtype -M logo -k space -m logo
sleep 0.4
wtype 'colour picker'
sleep 0.6
seen recent
key Down
key Return
pasted '#1E90FF'

# night
ask 'do' 'night' >/dev/null || fail "night refused"
settle
pick
point "to $((bx + bw / 2)) $cy"
wait_said '#'
seen night
key Escape
until_ gone || fail "Escape does not leave at night: $(said)"
ask 'do' 'night' >/dev/null
settle

# an app of one file asks, by a key pressed in its window, and is told the colour or nothing
ask 'do' "omaplane.app file=$HOME/Applications/Picker.omaplane" >/dev/null || fail "the app does not start"
until_ app_says 'told nothing yet' || fail "the app shows nothing: $(ask see window Picker)"
settle
seen app
ask 'press' 'Pick a colour' >/dev/null || fail "no key to press in the app"
wait_said 'pick up'
reads_now=$(hex)
[ -n "$reads_now" ] || fail "no loupe for the app"
seen app-pick
key Return
until_ gone || fail "Enter does not end the app's pick: $(said)"
settle
until_ app_says "got $(head -1 "$kept")" || fail "the app was not told $(head -1 "$kept"): $(ask see window Picker)"
has_paste '#1E90FF' || fail "an app's pick changed the clipboard: $(timeout 5 wl-paste -n)"
seen app-got
ask 'press' 'Pick a colour' >/dev/null
wait_said 'pick up'
key Escape
until_ app_says 'you left it' || fail "the app was not told it was left: $(ask see window Picker)"
# asked by no hand of the person's (a timer): nothing comes up
ask 'press' 'Ask later' >/dev/null
sleep 1.5
is_said 'pick up' && fail "an app got the loupe without a press: $(said)"

# cleared
ask 'do' 'colour.forget' >/dev/null || fail "colour.forget refused"
until_ eval '[ ! -s "$kept" ]' || fail "the colours are not forgotten: $(cat "$kept")"
kill -0 "$desk" 2>/dev/null || fail "the desk ended: $(tail -5 "$log")"
grep -E '^desk: ' "$log" | head -5
[ "$failed" = 0 ] && echo "colour-pick($look): ok"
exit "$failed"
