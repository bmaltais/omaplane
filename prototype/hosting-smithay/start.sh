#!/usr/bin/env bash
# Builds if needed and starts the prototype on the current Wayland desktop: its own socket, chromium with a
# throwaway profile (removed on exit) and foot.  F1 straight, F2 tilt, F3/F4 farther/closer, F6 focus,
# F7 turn, F10 quit.
#   ./start.sh [URL]          SECOND_APP=... replaces foot
set -euo pipefail
here=$(dirname "$(realpath "$0")")
nice cargo build --release --quiet --manifest-path "$here/Cargo.toml"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/hosting-smithay.XXXXXX")
trap 'sleep 0.5; rm -rf "${tmp:?}"' EXIT
url=${1:-file://$here/tools/input.html}
"$here/target/release/hosting-smithay" \
  "/usr/lib/chromium/chromium --ozone-platform=wayland --user-data-dir=$tmp/profile --no-first-run --no-default-browser-check --password-store=basic --disable-sync --disable-extensions --disable-background-networking ${url@Q}" \
  "${SECOND_APP:-foot}"
