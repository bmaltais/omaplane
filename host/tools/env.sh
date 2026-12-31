# shellcheck shell=bash
# Sourced by the tools: a private runtime folder, a scratch home, no screen and no session bus, the host as a
# coprocess and `cmd` to talk to it. Nothing here can reach the real session.
unset WAYLAND_DISPLAY DISPLAY XAUTHORITY SWAYSOCK HYPRLAND_INSTANCE_SIGNATURE
work=$(mktemp -d "${TMPDIR:-/tmp}/omaplane-host.XXXXXX")
mkdir -m 700 "$work/run" "$work/home"
export XDG_RUNTIME_DIR="$work/run" HOME="$work/home" DBUS_SESSION_BUS_ADDRESS=disabled:
export XDG_CONFIG_HOME="$work/home/.config" XDG_CACHE_HOME="$work/home/.cache" XDG_DATA_HOME="$work/home/.local/share"
apps=()

# shellcheck source-path=SCRIPTDIR source=sweep.sh
# shellcheck source-path=SCRIPTDIR source=sweep.sh
source "$(dirname "${BASH_SOURCE[0]}")/sweep.sh"

cleanup() {
  for pid in "${apps[@]}" ${host_pid:-}; do kill "$pid" 2>/dev/null || true; done
  sweep "$XDG_RUNTIME_DIR"
  wait 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

start_host() { # binary
  coproc HOST { exec "$1" 2>"$work/host.err"; }
  # shellcheck disable=SC2153  # the coprocess HOST's number, set by bash
  host_pid=$HOST_PID
  exec {to_host}>&"${HOST[1]}" {from_host}<&"${HOST[0]}"
  read -r -t 10 reply <&"$from_host" && [[ $reply == ready* ]] || { echo "host did not start: ${reply:-}"; cat "$work/host.err"; exit 1; }
}

# One command to the host, its one-line answer in $reply.
cmd() {
  echo "$*" >&"$to_host"
  read -r -t 15 reply <&"$from_host" || { echo "host did not answer '$*'"; cat "$work/host.err"; exit 1; }
  [[ $reply == ok* ]] || { echo "host: '$*' -> $reply"; return 1; }
}

# An app of the host, in the background; its pid in $app.
start_app() { # log command...
  local log=$1
  shift
  WAYLAND_DISPLAY=omaplane-host SHELL=/bin/bash PS1='$ ' "$@" >"$work/$log" 2>&1 &
  app=$!
  apps+=("$app")
}
