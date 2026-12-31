#!/usr/bin/env bash
# Makes the Glass look's icons anew, beside this file: the signs (make.py), then the models (render.py: folders and
# pages; bin.py; gear.py: the settings' gear; plane.py: omaplane's own; faders.py: the console), which also write
# what rests on the dock as the
# meshes it draws (mesh.py). Needs Blender and rsvg-convert; about two minutes.
#   looks/icons/glass/render.sh
set -euo pipefail
cd "$(dirname "$0")"
signs=$(mktemp -d)
trap 'rm -r "$signs"' EXIT
python3 -I make.py "$signs"
for sign in "$signs"/*.svg; do rsvg-convert "$sign" -o "${sign%.svg}.png"; done
blender -b --factory-startup -P render.py -- "$signs"
blender -b --factory-startup -P bin.py
blender -b --factory-startup -P gear.py
blender -b --factory-startup -P plane.py
blender -b --factory-startup -P faders.py
