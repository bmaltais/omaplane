#!/usr/bin/env bash
# Radio (apps/radio) and an app's right to the net and to sound, in one hidden session against a sound server of its
# own (PipeWire with a null output, no sound device in sight, so the computer's sound cannot be reached) and made-up
# station lists and tones on this computer, which the desk reaches only by `--net-test`. Checked: the question;
# "Don't allow" asks nothing of the net and says why; a yes, BitDial's list, FLAC in Ogg heard at the null output,
# its titles, a favourite; the bars moving, off while minimised and with reduced motion; the search and an MP3 of it;
# the wheel, a narrow window; the yes taken back; the close of the window and the death of the desk leave no
# process. Pictures by day and night go to OUT. Under a minute.
#   tools/radio-app.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # the parts are run by name and by the traps
set -u
cd "$(dirname "$0")/.." || exit 1
here=$PWD
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh

# ---- outside: a place of its own, with /dev/snd hidden and its own process ids, so nothing outlives it
if [ -z "${RADIO_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out radio-app)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh || exit 1
  [ -x build/omaplane-runner ] || ../runner/build.sh build/omaplane-runner || exit 1
  tools/pack-app.sh ../apps/radio "$out" >"$out/pack.log" 2>&1 || { tail -20 "$out/pack.log"; exit 1; }
  timeout 30 ffmpeg -nostdin -loglevel error -y -f lavfi -i sine=frequency=440:duration=60 -b:a 64k "$out/tone.mp3" || exit 1
  # a chain of two Ogg FLAC streams of the tone, each with its title; and pink noise for the bars
  for part in "1 20 First" "2 40 Second"; do
    read -r n secs word <<<"$part"
    timeout 30 ffmpeg -nostdin -loglevel error -y -f lavfi -i "sine=frequency=440:duration=$secs:sample_rate=48000" \
      -metadata artist=Nobody -metadata "title=A $word Made-up Song" -c:a flac -f ogg "$out/chain$n.ogg" || exit 1
  done
  cat "$out/chain1.ogg" "$out/chain2.ogg" >"$out/tone.mp3.ogg"
  timeout 30 ffmpeg -nostdin -loglevel error -y -f lavfi -i "anoisesrc=color=pink:duration=60:sample_rate=48000:amplitude=0.4" \
    -af "tremolo=f=1.5:d=0.6" -metadata "title=Rain on a Made-up Roof" -c:a flac -f ogg "$out/tone.mp3.noise.ogg" || exit 1
  dir=$(mktemp -d /tmp/desk-radio.XXXXXX)
  trap 'rm -rf "${dir:?}"' EXIT
  mkdir -p "$dir/config/wireplumber/wireplumber.conf.d" "$dir/run" "$dir/state" "$dir/home"
  chmod 700 "$dir/run"
  printf 'wireplumber.profiles = { main = {\n  monitor.alsa = disabled\n  monitor.alsa-midi = disabled\n  monitor.bluez = disabled\n  monitor.bluez-midi = disabled\n  monitor.v4l2 = disabled\n  monitor.libcamera = disabled\n  support.reserve-device = disabled\n} }\n' \
    >"$dir/config/wireplumber/wireplumber.conf.d/no-devices.conf"
  start=$SECONDS
  status=0
  timeout 95 bwrap --dev-bind / / --tmpfs /dev/snd --unshare-pid --proc /proc --die-with-parent \
    env -u PULSE_RUNTIME_PATH -u PIPEWIRE_REMOTE -u PIPEWIRE_RUNTIME_DIR -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY \
    PULSE_SERVER="unix:$dir/run/pulse/native" RADIO_INSIDE="$dir" GIO_USE_VFS=local dbus-run-session -- "$here/tools/radio-app.sh" "$out" "${2:-glass}" || status=$?
  echo "radio-app: exit $status in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

dir=$RADIO_INSIDE
out=$1

# ---- inside, first: the sound server
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  private=(env "HOME=$dir/home" "XDG_RUNTIME_DIR=$dir/run" "PIPEWIRE_RUNTIME_DIR=$dir/run" "XDG_CONFIG_HOME=$dir/config" "XDG_STATE_HOME=$dir/state")
  "${private[@]}" pipewire >"$dir/pipewire.log" 2>&1 &
  "${private[@]}" wireplumber >"$dir/wireplumber.log" 2>&1 &
  "${private[@]}" pipewire-pulse >"$dir/pulse.log" 2>&1 &
  for _ in $(seq 100); do timeout 2 pactl info >/dev/null 2>&1 && break; sleep 0.1; done
  timeout 5 pactl load-module module-null-sink sink_name=test_out >/dev/null || { echo "radio-app: no sound server of its own"; exit 1; }
  status=0
  timeout 85 tools/headless.sh env PULSE_SERVER="unix:$dir/run/pulse/native" "$here/tools/radio-app.sh" "$out" "$2" || status=$?
  exit "$status"
fi

# ---- inside the hidden session
case $2 in sky) look=Skylight ;; plain) look=Moulded ;; *) look=Glass ;; esac
n=$2
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache XDG_CONFIG_HOME=$S/home/.config XDG_STATE_HOME=$S/home/.state
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "radio-app: not a scratch home"; exit 9; }
mkdir -p "$HOME/Applications" "$XDG_CONFIG_HOME/omaplane"
cp "$out/Radio.omaplane" "$HOME/Applications/"
printf 'chooser.asked = On\nlook = %s\n' "$look" >"$XDG_CONFIG_HOME/omaplane/settings.conf"
: >"$out/$n-asked.log"
: >"$out/$n-press.log"
timeout 80 python3 -I tools/radio-standin.py "$out/tone.mp3" "$out/$n-asked.log" "$S/port" >"$out/$n-server.log" 2>&1 &
for _ in $(seq 50); do [ -s "$S/port" ] && break; sleep 0.1; done
port=$(cat "$S/port")
build/desk --agents all --stats --net-test "all.api.radio-browser.info=127.0.0.1:$port" --net-test "bitdial.nl=127.0.0.1:$port" --net-test "radio.test=127.0.0.1:$port" >"$out/$n-desk.log" 2>&1 &
desk=$!
trap 'kill $desk 2>/dev/null || true' EXIT
for _ in $(seq 100); do [ -S "$XDG_RUNTIME_DIR/omaplane-agents/$desk.sock" ] && break; sleep 0.1; done

failed=0
fail() { echo "radio-app: FAILED: $*"; failed=1; }
d() { timeout 12 "$here/build/desk" "$@"; }
broke() { fail "$1"; d picture "$out/$n-failed.png" >/dev/null 2>&1; d see >"$out/$n-failed.see" 2>&1; }
see() { d wait "$@" >/dev/null 2>&1 || broke "not seen: $1"; }
# the app's words and state as the desk's last --stats line has them: words drawn are not things `see` tells
said() {
  for _ in $(seq 60); do
    grep '^bundles: ' "$out/$n-desk.log" | tail -1 | grep -q -- "$1" && return 0
    sleep 0.1
  done
  broke "not said: $1"
}
press() { d press "$@" >>"$out/$n-press.log" 2>&1 || broke "not pressed: $1"; }
# a part of Radio's window by its id
part() { press "ab:$(d see window Radio | sed -n 's/^window slab\.\([0-9]*\) .*/\1/p'):$1"; }
# processes of an app's connections and sound (this session has process ids of its own)
going() { pgrep -fc -- '--app-net|format_whitelist|omaplane-app/1' 2>/dev/null || true; }
gone() {
  for _ in $(seq 30); do [ "$(going)" = 0 ] && return 0; sleep 0.1; done
  fail "$1: processes left"
  pgrep -af -- '--app-net|format_whitelist|omaplane-app/1' | cut -c1-200
}
# what reaches the null output in the next 1.5 s: its loudness and its pitch
heard() {
  timeout 1.5 parec -d test_out.monitor --rate=48000 --channels=1 --format=s16le --latency-msec=50 >"$out/$n-rec.raw" 2>/dev/null
  python3 -I -c '
import array, sys
a = array.array("h", open(sys.argv[1], "rb").read())
a = a[len(a) // 3:]
loud = (sum(x * x for x in a) / max(len(a), 1)) ** 0.5
ups = sum(1 for i in range(1, len(a)) if a[i - 1] < 0 <= a[i])
print(int(loud), int(ups * 48000 / max(len(a), 1)))' "$out/$n-rec.raw"
}
tone() { # $1: when
  read -r loud pitch <<<"$(heard)"
  echo "radio-app: $1: loudness $loud, pitch $pitch Hz"
  { [ "$loud" -gt 200 ] && [ "$pitch" -gt 420 ] && [ "$pitch" -lt 460 ]; } || fail "$1: the tone is not heard"
}
quiet() {
  read -r loud pitch <<<"$(heard)"
  [ "$loud" -lt 20 ] || fail "$1: still heard (loudness $loud)"
}

d settled 8000 >/dev/null || { echo "radio-app: no desk: $(tail -3 "$out/$n-desk.log")"; exit 1; }
d do "omaplane.app file=$HOME/Applications/Radio.omaplane" >/dev/null
see "Don’t allow" 8000
d settled 4000 >/dev/null
d picture "$out/$n-1-question.png" >/dev/null
press "Don’t allow"
said "<note=Radio may not use"
d settled 4000 >/dev/null
d picture "$out/$n-2-refused.png" >/dev/null
[ ! -s "$out/$n-asked.log" ] || fail "asked of the server without a yes"
[ "$(going)" = 0 ] || fail "a process without a yes"

d do "app.menu_row app=Radio id=~right" >/dev/null
see "Allow" 5000
press "Allow"
see "Made-up Tone FLAC" 10000
d settled 4000 >/dev/null
d picture "$out/$n-3-list.png" >/dev/null
part s0
said "<big-status=Playing"
said "<big-title=Nobody - A First Made-up Song"
tone "playing FLAC in Ogg"
said "bars moving"
timeout 5 pactl list sink-inputs | grep -qE '(application|media)\.name = "Radio"' || fail "playing: the stream is not named after the app"
part star
said "<s0=Favourites"
part s4
said "<big-title=Rain on a Made-up Roof"
said "bars moving"
d picture "$out/$n-4-playing.png" >/dev/null
d do 'night on=true' >/dev/null
sleep 1
d picture "$out/$n-5-night.png" >/dev/null
d do 'night on=false' >/dev/null
d do "app.park app=Radio on=true" >/dev/null || fail "not minimised"
sleep 1; grep '^bundles: ' "$out/$n-desk.log" | tail -1 | grep -o 'rights.*' >"$out/$n-parked.log"
said "bars off"
d do "app.go app=Radio" >/dev/null
d settled 3000 >/dev/null
said "bars moving"
d do "app.park app=Radio on=true" >/dev/null
d do "app.go app=Radio" >/dev/null
d settled 3000 >/dev/null
d do 'setting.set id=app.reduced value=1' >"$out/$n-reduced.log" 2>&1
said "bars off"
d picture "$out/$n-6-still.png" >/dev/null
d do 'setting.set id=app.reduced value=0' >>"$out/$n-reduced.log" 2>&1
said "bars moving"
part play
said "<big-status=Stopped"
gone "stop"
quiet "stop"
part search
see "Made-up Jazz" 10000
d settled 4000 >/dev/null
d picture "$out/$n-7-search.png" >/dev/null
part s1
said "<big-title=A Made-up Song"
tone "a station of the search"
part bitdial
see "Made-up Tone FLAC" 10000
part s1
said "<big-status=Playing"
# the wheel moves the list; a narrow window has what plays along its foot
slab=$(d see window Radio | sed -n 's/^window slab\.\([0-9]*\) .*/\1/p')
d scroll "ab:$slab:s3" -12 >>"$out/$n-press.log" 2>&1 || fail "not scrolled"
d settled 3000 >/dev/null
d picture "$out/$n-8-scrolled.png" >/dev/null
d scroll "ab:$slab:s20" 12 >>"$out/$n-press.log" 2>&1
d settled 3000 >/dev/null
d do "app.resize app=Radio width=460 height=560" >/dev/null || fail "not resized"
said "<station-name=Made-up Tone FLAC"
said "bars moving"
d settled 3000 >/dev/null
d picture "$out/$n-9-narrow.png" >/dev/null
d do 'night on=true' >/dev/null
sleep 1
d picture "$out/$n-10-narrow-night.png" >/dev/null
d do 'night on=false' >/dev/null
d do "app.resize app=Radio width=820 height=560" >/dev/null
said "<big-name=Made-up Tone FLAC"
d do "app.park app=Radio on=true" >/dev/null
sleep 0.5
tone "minimised"
d do "app.go app=Radio" >/dev/null
d settled 3000 >/dev/null
d do "app.menu_row app=Radio id=~right" >/dev/null
gone "the yes taken back"
quiet "the yes taken back"
said "<note=Radio may not use"
d do "app.menu_row app=Radio id=~right" >/dev/null
see "Allow" 5000
press "Allow"
see "Made-up Tone FLAC" 10000
part s1
said "<big-status=Playing"
d do "app.close app=Radio" >/dev/null
gone "window closed"
quiet "window closed"
# a yes is kept: no question now; and the death of the desk ends the sound
d do "omaplane.app file=$HOME/Applications/Radio.omaplane" >/dev/null
see "Made-up Tone FLAC" 10000
part s1
said "<big-status=Playing"
kill -9 $desk
gone "desk killed"
quiet "desk killed"
grep -q "/json/url/" "$out/$n-asked.log" || fail "the play was not counted at the list"
grep -i "trap\|panic\|stopped:" "$out/$n-desk.log" && fail "the desk's log says wrong things"
exit "$failed"
