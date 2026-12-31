#!/usr/bin/env bash
# The music thing in an ordinary window inside the desktop that runs now, cut off from the omaplane there: folders
# of its own for runtime, settings, state and data, all removed when the window is closed, the player included.
# OMAPLANE_MUSICD names the player to start (else `musicd` from the PATH). Sound goes to your sound server.
#   desk/tools/try-music.sh [more options of desk]
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
[ -n "${WAYLAND_DISPLAY:-}" ] && [ -n "${XDG_RUNTIME_DIR:-}" ] || { echo "try-music: run it inside a Wayland desktop"; exit 1; }
outer=$XDG_RUNTIME_DIR
case $WAYLAND_DISPLAY in /*) wayland=$WAYLAND_DISPLAY ;; *) wayland=$outer/$WAYLAND_DISPLAY ;; esac
pulse=${PULSE_SERVER:-unix:$outer/pulse/native}
settings=${XDG_CONFIG_HOME:-$HOME/.config}/omaplane/settings.conf
[ -x "$here/build/desk" ] || "$here/tools/build.sh"
dir=$(mktemp -d "${TMPDIR:-/tmp}/omaplane-music.XXXXXX")
chmod 700 "$dir"
mkdir -p "$dir/config/omaplane" "$dir/state" "$dir/data"
# your look, and nothing else of your settings
grep -E '^look *=' "$settings" >"$dir/config/omaplane/settings.conf" 2>/dev/null || true
# shellcheck source-path=SCRIPTDIR source=../../host/tools/sweep.sh
source "$here/../host/tools/sweep.sh"
tidy() {
  # the desk, its hosts, its feeds and the player: all that was given this folder
  sweep "$dir"
  rm -rf "$dir" 2>/dev/null || { sleep 0.3; sweep "$dir"; rm -rf "$dir"; }
}
trap tidy EXIT
trap 'exit 130' INT TERM HUP
cd "$here"
# the sound tab and the console are your real ones; the console is closed so that the music panel is what you see
env -u DISPLAY -u XAUTHORITY -u SWAYSOCK -u HYPRLAND_INSTANCE_SIGNATURE -u OMAPLANE_MUSIC_SOCKET \
  XDG_RUNTIME_DIR="$dir" XDG_CONFIG_HOME="$dir/config" XDG_STATE_HOME="$dir/state" XDG_DATA_HOME="$dir/data" \
  WAYLAND_DISPLAY="$wayland" PULSE_SERVER="$pulse" DBUS_SESSION_BUS_ADDRESS=disabled: \
  build/desk --do 'app.close console' --do 'thing.start music' "$@"
