#!/usr/bin/env bash
# Starts the prototype on the current Wayland desktop, with its own socket and a throwaway chromium profile.
#   ./start.sh [URL]
set -euo pipefail
here=$(dirname "$(realpath "$0")")
[ -x "$here/build/host" ] || { cmake -S "$here" -B "$here/build" -G Ninja -DCMAKE_BUILD_TYPE=Release && cmake --build "$here/build"; }
tmp=$(mktemp -d "${TMPDIR:-/tmp}/hosting-qt.XXXXXX")
trap 'sleep 0.5; rm -rf "$tmp"' EXIT
export QT_QPA_PLATFORM=wayland
"$here/build/host" \
  "/usr/lib/chromium/chromium --ozone-platform=wayland --user-data-dir=$tmp/profile --no-first-run --no-default-browser-check --password-store=basic --disable-sync --disable-extensions --disable-background-networking '${1:-file://$here/tools/input.html}'" \
  "${SECOND_APP:-ghostty --gtk-single-instance=false}"
