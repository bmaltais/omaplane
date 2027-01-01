#!/usr/bin/env bash
# An app of one file opened on one screen while a program is maximised on another, in a hidden sway with three: the
# desk once ended there, as the other screen's view had a window more than it had parts for. About 15 s.
#   tools/open-beside.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  [ -x build/desk ] || tools/build.sh
  BESIDE_OUT=${1:-$(fresh_out open-beside)}
  export BESIDE_OUT
  mkdir -p "$BESIDE_OUT/home/.config/omaplane"
  printf 'chooser.asked = On\nlook = Glass\n' >"$BESIDE_OUT/home/.config/omaplane/settings.conf"
  tools/pack-app.sh ../apps/counter "$BESIDE_OUT" >/dev/null
  LOOK_OUTPUT=1440x900 exec timeout 60 tools/headless.sh tools/open-beside.sh
fi
export HOME=$BESIDE_OUT/home XDG_CACHE_HOME=$BESIDE_OUT/home/cache
unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK
app=$(find "$BESIDE_OUT" -maxdepth 1 -name '*.omaplane' | head -1)
swaymsg -q create_output
swaymsg -q create_output
build/desk --agents all --screens all --app foot >"$BESIDE_OUT/desk.log" 2>&1 &
desk=$!
trap 'kill "$desk" 2>/dev/null || true' EXIT
for _ in $(seq 100); do
  [ -S "$XDG_RUNTIME_DIR/omaplane-agents/$desk.sock" ] && break
  sleep 0.1
done
build/desk settled 8000 >/dev/null
swaymsg -q focus output HEADLESS-1
build/desk wait slab.1 8000 >/dev/null 2>&1 || sleep 2
build/desk 'do' app.maximize app=slab.1 >/dev/null
sleep 1.5
swaymsg -q focus output HEADLESS-2
sleep 0.7
build/desk 'do' omaplane.app "file=$app" >/dev/null
sleep 2
seen=$(build/desk see 2>/dev/null || true)
if kill -0 "$desk" 2>/dev/null && grep -q '^window slab.2' <<<"$seen"; then
  echo "open-beside: ok"
else
  echo "open-beside: the desk ended or the app did not open: $(grep -a 'trap' "$BESIDE_OUT/desk.log" || true)"
  exit 1
fi
