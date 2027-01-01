#!/usr/bin/env bash
# One scene, played by its script in the desk's ordinary window (--movie --live) and recorded live by the desk's own
# recorder at 1080p, 60 pictures a second at most, with the sound of a server of its own: a null output in a private
# runtime folder, no sound device in sight, so nothing of the person's is heard or recorded. Every home is made up.
#   tools/film3/session.sh OUT_DIR SCENE      writes OUT_DIR/SCENE.mp4 and SCENE.log
# Needs tools/build.sh --release, musicd, pipewire, ffmpeg and apps/weather/build/check (built here if missing).
# The flat scenes use the apps of apps.sh, so that no list of what is installed here is in the picture.
# The session has no network (the radio is served inside it), unless the scene's script says `# network`.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
desk=$(cd "$here/../.." && pwd)
mkdir -p "$1"
out=$(cd "$1" && pwd)
scene=$2
script=$here/$scene.film
[ -f "$script" ] || { echo "no scene $scene" >&2; exit 1; }
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood

if [ -z "${FILM_INSIDE:-}" ]; then
  FILM_MUSICD=$(command -v musicd) || { echo "no musicd on PATH" >&2; exit 1; }
  export FILM_MUSICD
  [ -x "$desk/../apps/weather/build/check" ] || (cd "$desk/../apps/weather" && timeout 600 "$blood" build programs.weather.main -o build/check --release)
  dir=$(mktemp -d /tmp/film3.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  mkdir -p "$dir/config/wireplumber/wireplumber.conf.d" "$dir/run" "$dir/state" "$dir/home" "$dir/cache/vamplifier" "$dir/wx"
  chmod 700 "$dir/run"
  printf 'wireplumber.profiles = { main = {\n  monitor.alsa = disabled\n  monitor.alsa-midi = disabled\n  monitor.bluez = disabled\n  monitor.bluez-midi = disabled\n  monitor.v4l2 = disabled\n  monitor.libcamera = disabled\n  support.reserve-device = disabled\n} }\n' \
    >"$dir/config/wireplumber/wireplumber.conf.d/no-devices.conf"
  # the only station
  printf '#EXTM3U\n#EXTINF:-1 group-title="Ambient",Paper Plane Radio\nhttp://45.0.0.1:8765/air\n' >"$dir/cache/vamplifier/playlist.m3u"
  : >"$dir/no-events"
  # the same music for every take, made once: join.sh lays it under the whole film
  [ -f "$out/music.wav" ] || timeout 200 python3 "$here/../film2/music.py" "$out/music.wav" "${FILM_LONG:-150}" "$dir/no-events"
  # the station starts where the film's own music is when the app is pressed (MUSIC_AT, seconds), and goes round
  ffmpeg -v error -y -stream_loop -1 -i "$out/music.wav" -ss "${MUSIC_AT:-0}" -t 150 -sample_fmt s16 -c:a flac "$dir/music.flac"
  # the weather of a made-up country under a storm, under a made-up name
  now=$("$desk/../apps/weather/build/check" files "$dir/wx" "$desk/../apps/weather/testdata" flat-storm)
  mkdir -p "$dir/home/.local/state/omarchy/settings" "$dir/cache/omaplane/weather" "$dir/home/.local/state/musicd"
  echo 100 >"$dir/home/.local/state/musicd/volume"
  sed 's/Made-up flat/Paper Valley/' "$dir/wx/weather.json" >"$dir/home/.local/state/omarchy/settings/weather.json"
  cp "$dir"/wx/forecast_* "$dir"/wx/heights_* "$dir/cache/omaplane/weather/"
  # the player takes no station on a private network, so inside the box, which has no way out, the loopback also
  # has an address that looks public
  net=(--unshare-net --cap-add CAP_NET_ADMIN)
  if grep -q '^# network' "$script"; then net=(); fi
  status=0
  timeout 150 bwrap --dev-bind / / --tmpfs /dev/snd --unshare-pid --proc /proc "${net[@]}" --die-with-parent \
    env -u PULSE_RUNTIME_PATH -u PIPEWIRE_REMOTE -u PIPEWIRE_RUNTIME_DIR -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY \
    PULSE_SERVER="unix:$dir/run/pulse/native" FILM_INSIDE="$dir" FILM_NOW="$now" GIO_USE_VFS=local \
    dbus-run-session -- "$here/session.sh" "$out" "$scene" || status=$?
  exit "$status"
fi

dir=$FILM_INSIDE
# only in the box without a network (no interface but loopback): never the computer's own
if [ -z "${OMAPLANE_HEADLESS:-}" ] && [ -z "${NET_READY:-}" ] && ! grep -qv ' lo:' < <(ip -o link show); then
  ip addr add 45.0.0.1/32 dev lo
  exec setpriv --inh-caps=-all --ambient-caps=-all -- env NET_READY=1 "$here/session.sh" "$out" "$scene"
fi
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  private=(env "HOME=$dir/home" "XDG_RUNTIME_DIR=$dir/run" "PIPEWIRE_RUNTIME_DIR=$dir/run" "XDG_CONFIG_HOME=$dir/config" "XDG_STATE_HOME=$dir/state")
  "${private[@]}" pipewire >"$dir/pipewire.log" 2>&1 &
  "${private[@]}" wireplumber >"$dir/wireplumber.log" 2>&1 &
  "${private[@]}" pipewire-pulse >"$dir/pulse.log" 2>&1 &
  for _ in $(seq 100); do timeout 2 pactl info >/dev/null 2>&1 && break; sleep 0.1; done
  for _ in $(seq 50); do timeout 2 pactl load-module module-null-sink sink_name=film_out >/dev/null 2>&1 && break; sleep 0.1; done
  for _ in $(seq 50); do timeout 2 pactl set-default-sink film_out >/dev/null 2>&1 && break; sleep 0.1; done
  python3 "$here/serve.py" "$dir/music.flac" 8765 >"$dir/serve.log" 2>&1 &
  status=0
  timeout 130 "$desk/tools/headless.sh" env PULSE_SERVER="unix:$dir/run/pulse/native" "$here/session.sh" "$out" "$scene" || status=$?
  # pactl's and the servers' own end with the process ids of this box
  exit "$status"
fi

# inside the hidden session
sed "s|@LOOKS@|$desk/../looks|g" "$script" >"$dir/$scene.film"
# shellcheck source-path=SCRIPTDIR source=apps.sh
source "$here/apps.sh"
film_apps "$dir" "$desk"
printf 'XDG_VIDEOS_DIR="%s/videos"\n' "$dir" >>"$XDG_CONFIG_HOME/user-dirs.dirs"
mkdir -p "$dir/videos"
cd "$desk"
status=0
env HOME="$dir/home" XDG_CACHE_HOME="$dir/cache" XDG_STATE_HOME="$dir/home/.local/state" XDG_DATA_HOME="$dir/home/.local/share" XDG_DATA_DIRS="$dir/share" \
  OMAPLANE_MUSICD="$(command -v musicd || echo "$FILM_MUSICD")" OMAPLANE_WEATHER=1 OMAPLANE_WEATHER_NOW="$FILM_NOW" \
  GSETTINGS_BACKEND=keyfile timeout 110 build/desk --stats --movie "$dir/$scene.film" --live >"$out/$scene.log" 2>&1 || status=$?
echo "desk ended with $status"
film=$(find "$dir/videos" -name '*.mp4' | head -1)
[ -n "$film" ] || { echo "no film: see $out/$scene.log" >&2; exit 1; }
cp "$film" "$out/$scene.mp4"
grep -iE "record|there is no|was not met|no room|left out" "$out/$scene.log" | tail -6
ffprobe -v error -show_entries stream=codec_type,width,height,avg_frame_rate,nb_frames -show_entries format=duration -of compact=p=0 "$out/$scene.mp4"
exit 0
