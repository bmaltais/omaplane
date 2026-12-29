#!/usr/bin/env bash
# Holds the desk's scenes against Cycles (README, "Against Blender"). Run by hand when the engine changes; never
# part of check.sh. Arguments: --random N, --seed N, --only REGEX, --out DIR.
set -euo pipefail
cd "$(dirname "$0")/../.."
tools/build.sh
env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY timeout 900 blender -b --factory-startup \
  --python-exit-code 1 --python tools/blender/compare.py -- "$@" | grep --line-buffered -E '^SCENE|Error|Traceback|^ |rror:' || exit 1
