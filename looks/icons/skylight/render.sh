#!/usr/bin/env bash
# Makes the Skylight look's icons anew, beside this file (render.py). Needs Blender and rsvg-convert; about a minute.
#   looks/icons/skylight/render.sh
set -euo pipefail
exec nice blender -b --factory-startup -P "$(dirname "$(readlink -f "$0")")/render.py"
