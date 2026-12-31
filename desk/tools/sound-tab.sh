#!/usr/bin/env bash
# The HUD's sound tab by real pointer and keys, in one hidden session against a sound server of its own: PipeWire
# with three made-up outputs and two inputs in a private runtime folder, and no sound device in sight, so the
# computer's sound cannot be reached. Checked: the wheel and the right click on the closed speaker (its menu with
# Shift), open, a slider drag, another output while something plays, an input, the microphone listened to only
# while it is open, a device that goes, the keys, Esc, seven outputs, no microphone, the sound system gone and
# back, a `--do` at the start, the mixer's key, the two tabs and a maximised window.
#   tools/sound-tab.sh [OUT]
# the parts and what they use are run by name
# shellcheck disable=SC2329
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

# ---- outside: a place of its own, with /dev/snd hidden and its own process ids, so nothing outlives it
if [ -z "${SOUND_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out sound-tab)}")
  rm -rf "$out"
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  dir=$(mktemp -d /tmp/desk-loud.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  mkdir -p "$dir/config/wireplumber/wireplumber.conf.d" "$dir/run" "$dir/state" "$dir/home"
  chmod 700 "$dir/run"
  # no hardware: WirePlumber looks for none, and /dev/snd is hidden below besides
  printf 'wireplumber.profiles = { main = {\n  monitor.alsa = disabled\n  monitor.alsa-midi = disabled\n  monitor.bluez = disabled\n  monitor.bluez-midi = disabled\n  monitor.v4l2 = disabled\n  monitor.libcamera = disabled\n  support.reserve-device = disabled\n} }\n' \
    >"$dir/config/wireplumber/wireplumber.conf.d/no-devices.conf"
  start=$SECONDS
  status=0
  timeout 100 bwrap --dev-bind / / --tmpfs /dev/snd --unshare-pid --proc /proc --die-with-parent \
    env -u PULSE_RUNTIME_PATH -u PIPEWIRE_REMOTE -u PIPEWIRE_RUNTIME_DIR -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY \
    PULSE_SERVER="unix:$dir/run/pulse/native" SOUND_INSIDE="$dir" GIO_USE_VFS=local dbus-run-session -- "$here/tools/sound-tab.sh" "$out" || status=$?
  echo "sound tab: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

dir=$SOUND_INSIDE
out=$1
private=(env "HOME=$dir/home" "XDG_RUNTIME_DIR=$dir/run" "PIPEWIRE_RUNTIME_DIR=$dir/run" "XDG_CONFIG_HOME=$dir/config" "XDG_STATE_HOME=$dir/state")

# a device of the made-up server: kind, name, what it is called
device() {
  local class=()
  [ "$1" = input ] && class=(media.class=Audio/Source/Virtual)
  pactl load-module module-null-sink "${class[@]}" "sink_name=$2" "sink_properties=\"device.description='$3'\""
}

# ---- inside, first: the sound server
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  "${private[@]}" pipewire >"$dir/pipewire.log" 2>&1 &
  "${private[@]}" wireplumber >"$dir/wireplumber.log" 2>&1 &
  "${private[@]}" pipewire-pulse >"$dir/pulse.log" 2>&1 &
  echo $! >"$dir/pulse.pid"
  for _ in $(seq 100); do pactl info >/dev/null 2>&1 && break; sleep 0.1; done
  device output spk "Test speakers" >/dev/null
  device output head "Test headphones" >/dev/null
  device output room "Test conference speaker of the large meeting room on the third floor" >"$dir/room"
  device input mic "Test desk microphone" >"$dir/mic"
  device input cam "Test camera microphone" >"$dir/cam"
  pactl set-default-sink spk
  pactl set-default-source mic
  # the headless session cuts off every sound system; this one, our own, is given back to it
  status=0
  timeout 90 tools/headless.sh env PULSE_SERVER="unix:$dir/run/pulse/native" "$here/tools/sound-tab.sh" "$out" || status=$?
  [ "$status" = 0 ] || tail -20 "$dir/pulse.log"
  exit "$status"
fi

# ---- inside the hidden session
failed=0
say() { echo "sound tab: $*"; }
fail() { say "FAILED: $*"; failed=1; }
log=$out/desk.log
export HOME=$dir/home XDG_CONFIG_HOME=$dir/home/.config XDG_CACHE_HOME=$dir/cache XDG_DATA_HOME=$dir/data

mkfifo "$dir/pointer.fifo"
"$out/pointer" <"$dir/pointer.fifo" &
pointer=$!
exec 3>"$dir/pointer.fifo"
pacat --client-name=Tone --rate=48000 --channels=1 /dev/zero 2>/dev/null &
tone=$!
build/desk --stats --do 'app.close console' --do 'sound.mute speakers on' >"$log" 2>&1 &
desk=$!
trap 'kill "$desk" "$pointer" "$tone" 2>/dev/null || true; wait "$desk" 2>/dev/null || true' EXIT

point() { echo "$*" >&3; sleep 0.07; }
click() { point "to $1 $2"; point down; point up; }
key() { wtype -s 100 -d 20 "$@"; }
last() { grep "^$1:" "$log" | tail -1; }
tab() { last audio; }
# one value of the tab's line, and where one of its spots is
of() { tab | sed -n "s/.* $1 \([^ ]*\).*/\1/p"; }
spot() { tab | grep -o "\[$1 [^]]*\]" | head -1 | grep -o '[0-9]*,[0-9]*]' | tr ',]' '  '; }
has() { tab | grep -cF -- "$1" || true; }
press_spot() {
  local x y
  read -r x y <<<"$(spot "$1")"
  [ -n "${y:-}" ] || { fail "no spot $1: $(tab)"; return 0; }
  click "$x" "$y"
}
volume() { pactl get-sink-volume "${1:-spk}" | grep -o '[0-9]*%' | head -1 | tr -d '%'; }
# the colour of a point of picture $1
pixel() { magick "$out/$1.png" -format "%[fx:int(255*p{$2,$3}.r)] %[fx:int(255*p{$2,$3}.b)]" info:; }
muted() { pactl "get-${2:-sink}-mute" "${1:-spk}" | awk '{ print $2 }'; }
# the output the tone plays on
tone_on() {
  local at
  at=$(pactl list sink-inputs | awk '/^\tSink:/ { s = $2 } /application.name = "Tone"/ { print s }')
  pactl list short sinks | awk -v i="$at" '$1 == i { print $2 }'
}
# what records from an input (the console's meters hear outputs): the tab's level while it is open
listening() {
  pactl list short source-outputs | awk '{ print $2 }' |
    while read -r i; do pactl list short sources | awk -v i="$i" '$1 == i && $2 !~ /monitor$/'; done | wc -l
}
until_() { # what, wanted, command...
  local got=
  for _ in $(seq 50); do
    got=$("${@:3}")
    [ "$got" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: '$got', not '$2'"
}
opened() { until_ "${1:-open}" 1 has 'open true far 1.0 '; }
closed() { until_ "${1:-closed}" 0 has ' open true '; }
in_line() { grep "^$1:" "$log" | tail -1 | grep -c -- "$2" || true; }

until_ "the closed tab with its speaker" 1 has 'shown true t 1.0 '
read -r px pw <<<"$(tab | sed -n 's/.* panel \([0-9]*\),[0-9]*,\([0-9]*\),.*/\1 \2/p')"
x=$((px + pw / 2))
read -r cx cy cw <<<"$(last clock | sed -n 's/.* panel \([0-9]*\),\([0-9]*\),\([0-9]*\),.*/\1 \2 \3/p')"
[ $((2 * cx + cw)) = 1920 ] && [ "$cy" = 0 ] || fail "the clock is not in the middle: $(last clock)"
[ "$px" -ge $((cx + cw)) ] || fail "the two tabs lie on each other: $(last clock) / $(tab)"
[ "$(listening)" = 0 ] || fail "something records with the tab closed"

# asked in the same turn that closed the console: it is still sent
until_ "a --do at the start" yes muted
pactl set-sink-mute spk 0
until_ "and unmuted again" 5 of icon

# closed: the wheel over it, never past 100; a right click mutes and unmutes; with Shift it is the menu
v=$(volume)
point "to $x 12"
point "wheel -1"
point "wheel -1"
until_ "two notches down" $((v - 10)) volume
for _ in 1 2 3; do point "wheel 1"; done
until_ "up again, no louder than 100 %" 100 volume
point rdown
point rup
until_ "a right click mutes" yes muted
until_ "and the speaker says so" 1 of icon
point rdown
point rup
until_ "and unmutes" no muted
wtype -s 100 -M shift -s 700 -m shift &
held=$!
sleep 0.4
point rdown
point rup
wait "$held"
until_ "with Shift, its menu" 1 in_line menu 'open true'
[ "$(muted)" = no ] || fail "Shift and a right click mutes"
key -k Escape

# open: what is there, the microphone listened to, a drag on the slider as one step of undo
click "$x" 12
opened
for d in "out.0 used Test speakers" "Test headphones" "in.0 used Test desk microphone" "Test camera microphone"; do
  [ "$(has "$d")" = 1 ] || fail "not listed: $d: $(tab)"
done
[ "$(has Monitor)" = 0 ] || fail "a monitor among the inputs: $(tab)"
until_ "open, the microphone is listened to" 1 listening
# a tone into the made-up microphone moves its level
python3 -c 'import math,struct,sys,wave
w = wave.open(sys.argv[1], "wb")
w.setnchannels(1)
w.setsampwidth(2)
w.setframerate(48000)
w.writeframes(b"".join(struct.pack("<h", int(12000 * math.sin(i * 2 * math.pi / 100))) for i in range(48000 * 4)))' "$dir/tone.wav"
# (a virtual microphone is not a place to play to: its ports are joined by hand)
PIPEWIRE_RUNTIME_DIR=$dir/run PIPEWIRE_PROPS='{ node.autoconnect = false }' pw-play --target 0 "$dir/tone.wav" &
speak=$!
for _ in $(seq 30); do
  if PIPEWIRE_RUNTIME_DIR=$dir/run pw-link pw-play:output_MONO mic:input_FL 2>/dev/null; then break; fi
  sleep 0.1
done
until_ "a level from the microphone" 1 in_line audio ' level [1-9]'
kill "$speak" 2>/dev/null || true
read -r sx sy <<<"$(spot out.volume)"
point "to $sx $sy"
point down
point "to $((sx - 40)) $sy"
point "to $((sx - 80)) $sy"
point up
sleep 0.4
dragged=$(volume)
[ "$dragged" -lt 40 ] && [ "$dragged" -gt 5 ] || fail "the drag left the volume at $dragged"
until_ "and the tab says it" "$dragged" of volume
key -M ctrl z -m ctrl
until_ "the drag is one step of undo" 100 volume
press_spot out.mute
until_ "the output's switch" yes muted
press_spot out.mute
until_ "and back" no muted
press_spot in.mute
until_ "the microphone's switch" yes muted mic source
press_spot in.mute
until_ "and back" no muted mic source

until_ "the tone plays on the speakers" spk tone_on
press_spot out.1
until_ "another output is the default" head pactl get-default-sink
until_ "and what plays is there" head tone_on
until_ "and marked" 1 has 'out.1 used Test headphones'
press_spot in.1
until_ "another input is the default" cam pactl get-default-source
grim "$out/open.png"
# a change made elsewhere, and a device that goes, show at once
pactl set-sink-volume head 30%
until_ "a volume set at the server" 30 of volume
pactl unload-module "$(cat "$dir/room")"
until_ "a device that went" 0 has "conference"

# the keys, from the input just pressed: Up to the one before it, Enter takes it; Up to an output, Left, M
key -k Up -k Return
until_ "Enter takes the device the keys are on" mic pactl get-default-source
key -k Up -k Left -k m
until_ "Left and Right are the volume of the side the keys are on" 25 volume head
until_ "M mutes it" yes muted head
key -k m
until_ "and back" no muted head
key -k Escape
closed "Esc closes"
until_ "closed, nothing records" 0 listening
# the tone still follows a default chosen elsewhere: nothing tied it down
pactl set-default-sink spk
until_ "it follows the default" spk tone_on

# seven outputs: the one in use is scrolled to, the wheel over the list and its bar scrolls it, the keys reach
# the last, the row under the pointer is tinted, and the slider on the tab shows how full it is
click "$x" 12
opened "open for the long list"
for n in 3 4 5 6 7; do device output "o$n" "Test output $n" >/dev/null; done
until_ "seven outputs" 1 has 'out.4 '
# (the session manager gives a new device its volume of 100 a moment after it is there, over one set before)
kept=0
for _ in $(seq 40); do
  if [ "$(volume o7)" = 50 ]; then kept=$((kept + 1)); else kept=0 && pactl set-sink-volume o7 50%; fi
  [ "$kept" -ge 4 ] && break
  sleep 0.2
done
pactl set-default-sink o7
until_ "the one in use is scrolled to" 1 has 'out.6 used Test output 7'
until_ "at its volume" 50 of volume
read -r rx ry <<<"$(spot out.3)"
read -r sx sy <<<"$(spot out.volume)"
read -r mx _ <<<"$(spot out.mute)"
point "to 700 600"
sleep 0.4
grim "$out/seven.png"
point "to $rx $ry"
sleep 0.4
grim "$out/pointed.png"
[ "$(pixel seven $((rx + 60)) "$ry")" != "$(pixel pointed $((rx + 60)) "$ry")" ] || fail "no mark on the row under the pointer"
read -r red blue <<<"$(pixel seven $((sx - 80)) "$sy")"
[ "$red" -gt $((blue + 60)) ] || fail "the slider on the tab is not filled: red $red blue $blue"
point "to $((mx + 27)) $ry"
for _ in 1 2 3; do point "wheel 1"; done
until_ "the wheel over the list's bar scrolls it" 1 has 'out.0 Test speakers'
[ "$(volume o7)" = 50 ] || fail "the wheel over the bar changed the volume"
pactl set-default-sink spk
until_ "the speakers again" 1 has 'out.0 used Test speakers'
# the keys are where they were at opening, on the speakers
for _ in 1 2 3 4 5 6; do key -k Down; done
until_ "the keys scroll to the last" 1 has 'out.6 '
key -k Return
until_ "and take it" o7 pactl get-default-sink

# no microphone: the wheel where its side is leaves the output alone
pactl unload-module "$(cat "$dir/mic")"
pactl unload-module "$(cat "$dir/cam")"
until_ "no microphone" 0 has 'in.mute'
read -r kx ky <<<"$(spot mixer)"
point "to $kx $((ky - 45))"
point "wheel -1"
sleep 0.4
[ "$(volume o7)" = 50 ] || fail "the wheel over no microphone moved the output to $(volume o7)"

# the sound system gone, and back: said in the tab, nothing to act on, and found again by itself
kill "$(cat "$dir/pulse.pid")"
until_ "no sound system" 0 of icon
until_ "nothing to press but the mixer" 0 has 'out.'
# on its words, "No sound system"
point "to $kx 42"
point "wheel -1"
point rdown
point rup
key -k m -k Left
"${private[@]}" pipewire-pulse >>"$dir/pulse.log" 2>&1 &
for _ in $(seq 100); do pactl info >/dev/null 2>&1 && break; sleep 0.1; done
device output spk "Test speakers" >/dev/null
pactl set-default-sink spk
until_ "it is found again" 1 has 'out.0 used Test speakers'
key -k Escape
closed "Esc closes it again"

# the clock open, a press on the speaker's tab gives way to it; the mixer's key opens the console
click 960 12
until_ "the clock opens" 1 in_line clock 'open true far 1.0 '
point "to 700 600"
click "$x" 12
opened "one click on the other tab opens it"
until_ "and the clock closes" 0 in_line clock 'open true'
press_spot mixer
closed "the mixer's key closes it"
until_ "and opens the console" 1 in_line console 'open true'

# a maximised window's title stops before the clock; the speaker stays and takes its presses
kill "$desk" && wait "$desk" 2>/dev/null || true
build/desk --stats --do "app.start foot -o csd.preferred=none -T 'Made-up notes with a title long enough to reach the tabs at the top of the screen' sleep 100" >"$log" 2>&1 &
desk=$!
until_ "a terminal" 1 in_line plane 'slab\.1 running'
sleep 0.8
# its bar's maximise key; the view shows the plane's `middle` in the window's
read -r mx my <<<"$(last plane | sed -n 's/.* middle=\(-*[0-9]*\),\(-*[0-9]*\) .*/\1 \2/p')"
read -r wx wy ww <<<"$(last plane | sed -n 's/.*slab\.1 running at=\(-*[0-9]*\),\(-*[0-9]*\) size=\([0-9]*\)x.*/\1 \2 \3/p')"
click $((wx + ww - 37 - mx + 960)) $((wy - 20 - my + 540))
until_ "maximised" 1 in_line plane 'large=slab'
until_ "the speaker stays over it" 1 has 'shown true t 1.0 '
sleep 0.6
grim "$out/maximised.png"
click "$x" 12
opened "it opens over a maximised window"
kill -0 "$desk" 2>/dev/null || fail "the desk ended: $(tail -5 "$log")"
! grep 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$log" || fail "messages of the card"
[ "$failed" = 0 ] && say ok
exit "$failed"
