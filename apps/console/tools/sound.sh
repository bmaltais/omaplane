#!/usr/bin/env bash
# The sound module against a sound server of its own: PipeWire, WirePlumber and pipewire-pulse in a private
# runtime folder with a null output and input, and no sound device in sight. The computer's own sound is not
# reachable from here.
#   tools/sound.sh
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD

if [ -z "${SOUND_INSIDE:-}" ]; then
  mkdir -p build
  nice "${BLOOD:-$HOME/.local/share/omaplane-blood/blood/blood}" build programs.console.main -o build/probe >/dev/null
  dir=$(mktemp -d /tmp/desk-sound.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  mkdir -p "$dir/config/wireplumber/wireplumber.conf.d" "$dir/run" "$dir/state" "$dir/home"
  chmod 700 "$dir/run"
  # no hardware: WirePlumber looks for none, and /dev/snd is hidden below besides
  printf 'wireplumber.profiles = { main = {\n  monitor.alsa = disabled\n  monitor.alsa-midi = disabled\n  monitor.bluez = disabled\n  monitor.bluez-midi = disabled\n  monitor.v4l2 = disabled\n  monitor.libcamera = disabled\n  support.reserve-device = disabled\n} }\n' \
    >"$dir/config/wireplumber/wireplumber.conf.d/no-devices.conf"
  start=$SECONDS
  status=0
  # in its own process ids, so that nothing it started outlives it
  timeout 50 bwrap --dev-bind / / --tmpfs /dev/snd --unshare-pid --proc /proc --die-with-parent \
    env -u PULSE_RUNTIME_PATH -u PIPEWIRE_REMOTE -u PIPEWIRE_RUNTIME_DIR -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY \
    HOME="$dir/home" XDG_RUNTIME_DIR="$dir/run" PIPEWIRE_RUNTIME_DIR="$dir/run" XDG_CONFIG_HOME="$dir/config" XDG_STATE_HOME="$dir/state" \
    PULSE_SERVER="unix:$dir/run/pulse/native" SOUND_INSIDE="$dir" GIO_USE_VFS=local dbus-run-session -- "$here/tools/sound.sh" 2>"$dir/err" || status=$?
  [ "$status" = 0 ] || tail -20 "$dir/err"
  echo "sound: in $((SECONDS - start)) s"
  exit "$status"
fi

dir=$SOUND_INSIDE
failed=0
say() { echo "sound: $*"; }
fail() { say "FAILED: $*"; failed=1; }
pipewire >"$dir/pipewire.log" 2>&1 &
wireplumber >"$dir/wireplumber.log" 2>&1 &
pipewire-pulse >"$dir/pulse.log" 2>&1 &
for _ in $(seq 100); do pactl info >/dev/null 2>&1 && break; sleep 0.1; done
pactl load-module module-null-sink sink_name=test_out >/dev/null
pactl load-module module-null-sink media.class=Audio/Source/Virtual sink_name=test_mic >/dev/null
pactl set-default-sink test_out
pactl set-default-source test_mic
sleep 0.3

probe() { timeout 10 "$here/build/probe" "$@"; }
# the probe's line of the source named $1 / of the kind $1
named() { probe list | grep " name $1\$" || true; }
kind() { probe list | grep "^$1 " || true; }
of() { sed -n "s/.* $1 \([^ ]*\).*/\1/p"; }
id() { awk '{ print $2 }'; }
until_() { # what, text the line has, command that prints the line
  local line=
  for _ in $(seq 40); do
    line=$("${@:3}")
    [[ "$line " == *"$2 "* ]] && return 0
    sleep 0.1
  done
  fail "$1: ${line:-nothing}"
}
input_of() { pactl list sink-inputs | awk -v n="$1" '/^Sink Input #/ { id = substr($3, 2); v = ""; m = "" } /^\tMute:/ { m = $2 } /^\tVolume:/ { match($0, /[0-9]+%/); v = substr($0, RSTART, RLENGTH) } /application.name = / && index($0, "\"" n "\"") { print "server " id " mute " m " volume " v }'; }
tone() { python3 -c 'import math,struct,sys
block = b"".join(struct.pack("<h", int(12000 * math.sin(i * 2 * math.pi / 100))) for i in range(4800))
while True: sys.stdout.buffer.write(block)' 2>/dev/null | exec pacat --client-name=Tone --rate=48000 --channels=1; }

until_ "the computer's output" "muted false" kind output
until_ "the computer's input" "sounding false" kind input

tone &
for _ in $(seq 40); do [ -n "$(named Tone)" ] && break; sleep 0.1; done
until_ "a program that plays" "sounding true" named Tone
pid=$(named Tone | of pid)
[ "$(cat "/proc/$pid/comm" 2>/dev/null)" = pacat ] || fail "the stream's process: $pid"
t=$(named Tone | id)

probe volume stream "$t" 40 >/dev/null
until_ "a stream's volume set" "volume 40%" input_of Tone
probe mute stream "$t" on >/dev/null
until_ "a stream muted" "mute yes" input_of Tone
probe mute stream "$t" off >/dev/null
until_ "a stream unmuted" "mute no" input_of Tone
out=$(kind output | id)
probe volume output "$out" 55 >/dev/null
until_ "the output's volume set" "55%" bash -c 'pactl get-sink-volume test_out | head -1 | grep -o "[0-9]*%" | head -1'
probe mute output "$out" on >/dev/null
until_ "the output muted" "yes" bash -c 'pactl get-sink-mute test_out'
pactl set-sink-mute test_out 0
# changed at the server
pactl set-sink-input-volume "$(input_of Tone | awk '{ print $2 }')" 70%
until_ "a change made at the server" "volume 70" named Tone

probe watch 1500 >"$dir/watch"
for who in "name Tone" "name Speakers"; do
  level=$(grep "$who\$" "$dir/watch" | of level | sort -n | tail -1)
  [ "${level:-0}" -gt 20 ] || fail "the level of ${who#name }: ${level:-none}"
done
grep -q "name Microphone\$" "$dir/watch" && [ "$(grep "name Microphone\$" "$dir/watch" | of level | sort -u)" = 0 ] || fail "the microphone's level while nothing records"
# muted, it puts out nothing
probe mute stream "$t" on >/dev/null
probe watch 800 >"$dir/muted"
level=$(grep 'name Tone$' "$dir/muted" | tail -1 | of level)
[ "$level" = 0 ] || fail "the level of a muted stream: $level"
probe mute stream "$t" off >/dev/null

# recording from the input: its level is read then
pacat --record --client-name=Listener >/dev/null 2>&1 &
listener=$!
until_ "the input while something records" "sounding true" kind input
kill $listener

kill "$pid"
until_ "a stream gone when its program ends" "" named Tone
[ -z "$(named Tone)" ] || fail "the stream stays: $(named Tone)"

# silence: it plays, and its level rests
pacat --client-name=Quiet --channels=1 </dev/zero &
until_ "a silent program" "sounding true" named Quiet
probe watch 1000 >"$dir/quiet"
[ "$(grep -c '^--' "$dir/quiet")" -le 12 ] || fail "$(grep -c '^--' "$dir/quiet") changes in a second of silence"
[ "$(grep 'name Quiet$' "$dir/quiet" | of level | sort -u)" = 0 ] || fail "a level in silence"

[ "$(PULSE_SERVER=unix:$dir/nothing probe list)" = "no sound system" ] || fail "without a sound system"
[ "$failed" = 0 ] && say ok
exit "$failed"
