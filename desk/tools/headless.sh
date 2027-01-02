#!/usr/bin/env bash
# Runs a command inside its own headless sway, so that nothing can reach the real screen, pointer or
# session bus. From the Rust version's, with a marker that tools which inject input insist on.
#   tools/headless.sh COMMAND...
set -euo pipefail
# Only so many of these at once on the whole machine, whichever worktree they come from: a desk takes about 290 MB of
# the card, and with some dozens of them it was full: desks quit, and the person's own programs share that card.
slots=${XDG_CACHE_HOME:-$HOME/.cache}/omaplane-headless
mkdir -p "$slots"
room() { # is there space on the card (or no way to tell)
  local free
  free=$(nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>/dev/null | head -1) || return 0
  [ "${free:-9999}" -ge 3000 ]
}
# While a published omaplane runs someone works on this card: fewer, or their desk stutters.
usual=6
if pgrep -x omaplane >/dev/null; then usual=2; fi
slot=
for _ in $(seq 1200); do
  for n in $(seq "${OMAPLANE_SESSIONS:-$usual}"); do
    exec {slot}>"$slots/$n"
    if flock -n "$slot"; then
      if room; then break 2; fi
    fi
    exec {slot}>&-
    slot=
  done
  sleep 0.2
done
[ -n "$slot" ] || { echo "headless: no free session for minutes, or the card is full"; exit 1; }
dir=$(mktemp -d "${TMPDIR:-/tmp}/desk-sway.XXXXXX")
chmod 700 "$dir"
printf 'xwayland disable\ndefault_border none\noutput * resolution %s scale %s\n' "${LOOK_OUTPUT:-1920x1080}" "${LOOK_SCALE:-1}" >"$dir/sway.config"
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY SWAYSOCK HYPRLAND_INSTANCE_SIGNATURE
# nor the person's sound: the desk controls what it finds there (a check with sound of its own sets these again)
unset PULSE_SERVER PULSE_RUNTIME_PATH PIPEWIRE_REMOTE PIPEWIRE_RUNTIME_DIR
export XDG_RUNTIME_DIR="$dir" DBUS_SESSION_BUS_ADDRESS=disabled:
# shellcheck source-path=SCRIPTDIR source=../../host/tools/sweep.sh
source "$(dirname "$0")/../../host/tools/sweep.sh"
# what is remembered of started apps stays in here, and the person's settings and presets are neither read nor written
export XDG_STATE_HOME="$dir/state" XDG_CONFIG_HOME="$dir/config" XDG_DATA_HOME="$dir/data"
# nor is their desktop folder read for its icons: HOME may still be theirs
mkdir -p "$XDG_CONFIG_HOME"
printf 'XDG_DESKTOP_DIR="%s/desktop"\n' "$dir" >"$XDG_CONFIG_HOME/user-dirs.dirs"
# no desk here opens the apps of the one before: the check of that asks for it
export OMAPLANE_REOPEN="${OMAPLANE_REOPEN:-0}"
# nor is a desk here started again after a fault, so that the process started is the desk: the check of that sets 1
export OMAPLANE_WATCH="${OMAPLANE_WATCH:-0}"
# nor does one search the person's files by name: the check of that brings a made-up home and sets 1
export OMAPLANE_FILES="${OMAPLANE_FILES:-0}"
# nor does a desk here show the person's name: a made-up one
export OMAPLANE_PERSON="${OMAPLANE_PERSON:-Robin Example}"
# nor does one read or set the computer's own settings: the check of those brings made-up commands and their folder
export OMAPLANE_SYSTEM="${OMAPLANE_SYSTEM:-0}"
# nor does the weather thing read where the person lives or ask the network: a check with made-up weather sets 1
export OMAPLANE_WEATHER="${OMAPLANE_WEATHER:-0}"
# nor does a desk here list or mount this computer's drives: the check of that brings a stand-in
export OMAPLANE_FILES_DRIVES="${OMAPLANE_FILES_DRIVES:-0}"
# nor does its column show the drives that are mounted here: an empty table, unless a check hands in a made-up one
: >"$dir/mounts"
export OMAPLANE_FILES_MOUNTS="${OMAPLANE_FILES_MOUNTS:-$dir/mounts}"
# no desk here asks the person's AI model tools: the check of that tab brings its own
export OMAPLANE_MODELS="${OMAPLANE_MODELS:-0}"
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 sway --unsupported-gpu -c "$dir/sway.config" >"$dir/sway.log" 2>&1 &
sway=$!
# whatever the command started ends with it, also the apps of a desk that was killed
# (sway itself by its number: it has a capability, so what it was given cannot be read)
keyboard=
tidy() {
  sweep "$dir"
  # shellcheck disable=SC2086 # no keyboard yet: no word
  kill $keyboard "$sway" 2>/dev/null || true
  wait "$sway" 2>/dev/null || true
  # one that was still ending may write once more while its folder goes
  for _ in 1 2 3 4 5; do
    rm -rf "$dir" 2>/dev/null && return 0
    sleep 0.2
    sweep "$dir"
  done
  echo "headless: $dir stays" >&2
}
trap tidy EXIT
for _ in $(seq 200); do
  sock=$(find "$dir" -maxdepth 1 -type s -name 'wayland-*' | head -1)
  [ -n "$sock" ] && break
  sleep 0.1
done
[ -n "${sock:-}" ] || { cat "$dir/sway.log"; exit 1; }
# A keyboard that stays: each wtype plugs in its own, and a first one that came while a program was busy starting
# lost its key (8 of 8 times). It only waits; its key is never pressed.
WAYLAND_DISPLAY=$(basename "$sock") wtype -s 3600000 -k Shift_L &
keyboard=$!
OMAPLANE_HEADLESS=$dir WAYLAND_DISPLAY=$(basename "$sock") "$@"
