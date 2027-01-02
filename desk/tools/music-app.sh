#!/usr/bin/env bash
# Music (apps/songs) and an app's right to a folder and to sound, in one hidden session against a sound server of its
# own (PipeWire with a null output, no sound device in sight, so the computer's sound cannot be reached) and made-up
# songs (tones, tags and covers made with ffmpeg) in a scratch home. Checked: the question; the folder picked in the
# desk's chooser; the songs by their tags; a song heard at the null output; next; the search; albums and folders; a
# song that ends gives way to the next; on through a minimised window; a file another adds is seen when the window gets
# the keys; pause, seek; what played last is there again; the folder
# taken back and the window closed leave no process; 5000 songs listed, scrolled and searched. Pictures by day and
# night go to OUT. Under 100 s.
#   tools/music-app.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # the parts are run by name and by the traps
set -u
cd "$(dirname "$0")/.." || exit 1
here=$PWD
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh

# the made-up songs: the pitch tells which one plays
tone_file() { # $1: pitch, $2: seconds, $3: file, then ffmpeg's options
  local f=$1 s=$2 to=$3
  shift 3
  mkdir -p "$(dirname "$to")"
  timeout 30 ffmpeg -nostdin -loglevel error -y -f lavfi -i "sine=frequency=$f:duration=$s" "$@" "$to"
}
songs() {
  local a="$1/The Sines/First Light" b="$1/The Squares/Second Wind" pic="$1.cover.jpg"
  rm -rf "${1:?}"
  mkdir -p "$a" "$b"
  timeout 30 ffmpeg -nostdin -loglevel error -y -f lavfi -i "testsrc2=size=300x300:rate=1" -frames:v 1 "$pic" || return 1
  tone_file 440 40 "$a/01 a.mp3" -i "$pic" -map 0:a -map 1:v -c:v copy -disposition:v attached_pic -id3v2_version 3 \
    -metadata title="Amber Tone" -metadata artist="The Sines" -metadata album="First Light" -metadata track=1 || return 1
  tone_file 660 40 "$a/02 b.mp3" -metadata title="Blue Tone" -metadata artist="The Sines" -metadata album="First Light" -metadata track=2 || return 1
  tone_file 880 40 "$b/01 c.flac" -metadata title="Copper Tone" -metadata artist="The Squares" -metadata album="Second Wind" -metadata track=1 || return 1
  tone_file 550 3 "$b/02 d.ogg" -c:a libvorbis -metadata title="Dusk Tone" -metadata artist="The Squares" -metadata album="Second Wind" -metadata track=2 || return 1
  tone_file 770 40 "$b/03 e.opus" -metadata title="Écho Tone" -metadata artist="The Squares" -metadata album="Second Wind" -metadata track=3 || return 1
  tone_file 990 40 "$b/04 Frost Tone.m4a" -c:a aac || return 1
  cp "$pic" "$b/cover.jpg"
}

# ---- outside: a place of its own, with /dev/snd hidden and its own process ids, so nothing outlives it
if [ -z "${MUSIC_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out music-app)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh || exit 1
  [ -x build/omaplane-runner ] || ../runner/build.sh build/omaplane-runner || exit 1
  tools/pack-app.sh ../apps/songs "$out" >"$out/pack.log" 2>&1 || { tail -20 "$out/pack.log"; exit 1; }
  songs "$out/songs" || { echo "music-app: no test songs"; exit 1; }
  dir=$(mktemp -d /tmp/desk-music.XXXXXX)
  trap 'rm -rf "${dir:?}"' EXIT
  mkdir -p "$dir/config/wireplumber/wireplumber.conf.d" "$dir/run" "$dir/state" "$dir/home"
  chmod 700 "$dir/run"
  printf 'wireplumber.profiles = { main = {\n  monitor.alsa = disabled\n  monitor.alsa-midi = disabled\n  monitor.bluez = disabled\n  monitor.bluez-midi = disabled\n  monitor.v4l2 = disabled\n  monitor.libcamera = disabled\n  support.reserve-device = disabled\n} }\n' \
    >"$dir/config/wireplumber/wireplumber.conf.d/no-devices.conf"
  start=$SECONDS
  status=0
  timeout 95 bwrap --dev-bind / / --tmpfs /dev/snd --unshare-pid --proc /proc --die-with-parent \
    env -u PULSE_RUNTIME_PATH -u PIPEWIRE_REMOTE -u PIPEWIRE_RUNTIME_DIR -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY \
    PULSE_SERVER="unix:$dir/run/pulse/native" MUSIC_INSIDE="$dir" GIO_USE_VFS=local dbus-run-session -- "$here/tools/music-app.sh" "$out" "${2:-glass}" || status=$?
  echo "music-app: exit $status in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

dir=$MUSIC_INSIDE
out=$1

# ---- inside, first: the sound server
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  private=(env "HOME=$dir/home" "XDG_RUNTIME_DIR=$dir/run" "PIPEWIRE_RUNTIME_DIR=$dir/run" "XDG_CONFIG_HOME=$dir/config" "XDG_STATE_HOME=$dir/state")
  "${private[@]}" pipewire >"$dir/pipewire.log" 2>&1 &
  "${private[@]}" wireplumber >"$dir/wireplumber.log" 2>&1 &
  "${private[@]}" pipewire-pulse >"$dir/pulse.log" 2>&1 &
  for _ in $(seq 100); do timeout 2 pactl info >/dev/null 2>&1 && break; sleep 0.1; done
  timeout 5 pactl load-module module-null-sink sink_name=test_out >/dev/null || { echo "music-app: no sound server of its own"; exit 1; }
  status=0
  timeout 85 tools/headless.sh env PULSE_SERVER="unix:$dir/run/pulse/native" "$here/tools/music-app.sh" "$out" "$2" || status=$?
  exit "$status"
fi

# ---- inside the hidden session
case $2 in sky) look=Skylight ;; plain) look=Moulded ;; *) look=Glass ;; esac
n=$2
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache XDG_CONFIG_HOME=$S/home/.config XDG_STATE_HOME=$S/home/.state
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "music-app: not a scratch home"; exit 9; }
mkdir -p "$HOME/Applications" "$XDG_CONFIG_HOME/omaplane" "$HOME/Tunes"
cp "$out/Music.omaplane" "$HOME/Applications/"
cp -r "$out/songs/." "$HOME/Tunes/"
printf 'chooser.asked = On\nlook = %s\n' "$look" >"$XDG_CONFIG_HOME/omaplane/settings.conf"
: >"$out/$n-press.log"
build/desk --agents all --stats >"$out/$n-desk.log" 2>&1 &
desk=$!
trap 'kill $desk 2>/dev/null || true' EXIT
for _ in $(seq 100); do [ -S "$XDG_RUNTIME_DIR/omaplane-agents/$desk.sock" ] && break; sleep 0.1; done

failed=0
fail() { echo "music-app: FAILED: $*"; failed=1; }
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
part() { press "ab:$(d see window Music | sed -n 's/^window slab\.\([0-9]*\) .*/\1/p'):$1"; }
# processes of an app's folder, sound and decoder (this session has process ids of its own)
going() { pgrep -fc -- '--app-folder|--app-net|format_whitelist|omaplane-app/1' 2>/dev/null || true; }
gone() {
  for _ in $(seq 30); do [ "$(going)" = 0 ] && return 0; sleep 0.1; done
  fail "$1: processes left"
  pgrep -af -- '--app-folder|--app-net|format_whitelist|omaplane-app/1' | cut -c1-200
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
tone() { # $1: when, $2: the pitch
  read -r loud pitch <<<"$(heard)"
  echo "music-app: $1: loudness $loud, pitch $pitch Hz"
  { [ "$loud" -gt 200 ] && [ "$pitch" -gt $(($2 - 25)) ] && [ "$pitch" -lt $(($2 + 25)) ]; } || fail "$1: $2 Hz is not heard"
}
quiet() {
  read -r loud pitch <<<"$(heard)"
  [ "$loud" -lt 20 ] || fail "$1: still heard (loudness $loud)"
}
# the chooser's folders by the keys: the second of home's, after Applications
second() { local key=Right; [ "$n" = sky ] && key=Down; wtype -k $key; wtype -k $key; sleep 0.3; }
shot() { d settled 4000 >/dev/null; d picture "$out/$n-$1.png" >/dev/null; }

d settled 8000 >/dev/null || { echo "music-app: no desk: $(tail -3 "$out/$n-desk.log")"; exit 1; }
d do "omaplane.app file=$HOME/Applications/Music.omaplane" >/dev/null
see "Don’t allow" 8000
press "Allow"
said "<note=Choose the folder"
shot 1-empty
part choose
see "Use Folder" 8000
second
shot 2-chooser
press "Use Folder"
said "<heading=Songs · 6"
said "<r0=Amber Tone"
shot 3-songs
part r0
said "<title=Amber Tone"
tone "playing" 440
part next
said "<title=Blue Tone"
tone "next" 660
part v1
said "<heading=Albums · 2"
shot 4-albums
part r1
said "<heading=Second Wind"
part r1
said "<title=Dusk Tone"
# three seconds long: it gives way to the next
said "<title=Écho Tone"
tone "after the end of a song" 770
shot 5-playing
d do 'night on=true' >/dev/null
sleep 0.5
shot 6-night
d do 'night on=false' >/dev/null
d do "app.park app=Music on=true" >/dev/null || fail "not minimised"
sleep 0.5
tone "minimised" 770
d do "app.go app=Music" >/dev/null
d settled 3000 >/dev/null
part v0
said "<heading=Songs · 6"
part q
wtype copper
said "<heading=Songs · 1"
said "<r0=Copper Tone"
shot 7-search
part v3
said "<heading=Folders · 2"
part play
sleep 0.5
quiet "paused"
# a file put there by another is seen when the window gets the keys again
cp "$HOME/Tunes/The Sines/First Light/02 b.mp3" "$HOME/Tunes/The Sines/First Light/03 g.mp3"
d do "app.park app=Music on=true" >/dev/null || fail "not minimised"
d do "app.go app=Music" >/dev/null
d settled 3000 >/dev/null
part v0
said "<heading=Songs · 7"
part v3
d do "app.close app=Music" >/dev/null
gone "window closed"
# the folder and what played last are there again, with no question
d do "omaplane.app file=$HOME/Applications/Music.omaplane" >/dev/null
see "Folders" 8000
said "<title=Écho Tone"
said "<heading=Folders · 2"
shot 8-again
part play
tone "played again" 770
part play
quiet "paused again"
part play
tone "resumed" 770
# a press in the middle of the song's slider: the sound starts there
part seek
said "<gone=0:2"
tone "sought" 770
d do "app.menu_row app=Music id=~folder" >/dev/null
said "<note=Choose the folder"
quiet "the folder taken back"
gone "the folder taken back"
shot 9-taken-back

# 5000 songs: one tiny file under many names
mkdir -p "$HOME/Many"
python3 -I - "$HOME/Many" <<'PY'
import os, sys
for i in range(5000):
    at = "%s/Singer %02d/Disc %d" % (sys.argv[1], i // 100, i % 100 // 20)
    os.makedirs(at, exist_ok=True)
    open("%s/%02d Piece %04d.mp3" % (at, i % 20 + 1, i), "w").close()
PY
part v0
part choose
see "Use Folder" 8000
second
t0=$(date +%s%N)
press "Use Folder"
said "<heading=Songs · 5000"
echo "music-app: 5000 songs listed in $((($(date +%s%N) - t0) / 1000000)) ms"
# the tags of all of them are read behind the list
for _ in $(seq 150); do grep '^bundles: ' "$out/$n-desk.log" | tail -1 | grep -q '<note=Reading' || break; sleep 0.1; done
echo "music-app: their names read in $((($(date +%s%N) - t0) / 1000000)) ms"
shot 10-many
# far down: the rows there come from the app
win=$(d see window Music | sed -n 's/^window slab\.\([0-9]*\) .*/\1/p')
d scroll "ab:$win:r5" -100 >>"$out/$n-press.log" 2>&1 || broke "not scrolled"
said "<r225=Piece 0225"
shot 11-far
part q
t0=$(date +%s%N)
wtype "piece 4321"
said "<heading=Songs · 1"
said "<r0=Piece 4321"
echo "music-app: searched in $((($(date +%s%N) - t0) / 1000000)) ms"
d do "app.close app=Music" >/dev/null
gone "the last close"
grep -i "trap\|panic\|stopped:" "$out/$n-desk.log" && fail "the desk's log says wrong things"
exit "$failed"
