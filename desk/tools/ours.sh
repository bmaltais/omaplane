#!/usr/bin/env bash
# Runs an app only on our own socket inside a hidden session (tools/headless.sh): a player or a browser that
# cannot reach it must not look for another screen (mpv would take the real one).
#   tools/ours.sh COMMAND...
set -euo pipefail
case ${XDG_RUNTIME_DIR:-} in '' | /run/user/*) echo "ours.sh: not a hidden session" >&2; exit 1 ;; esac
case ${WAYLAND_DISPLAY:-} in omaplane-*) ;; *) echo "ours.sh: not our socket: ${WAYLAND_DISPLAY:-none}" >&2; exit 1 ;; esac
[ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ] || { echo "ours.sh: no socket" >&2; exit 1; }
unset DISPLAY VK_INSTANCE_LAYERS CHROMIUM_USER_FLAGS
exec "$@"
