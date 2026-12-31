#!/usr/bin/env bash
# Makes the Glass look's folders, pages and bin anew, beside this file: the signs (make.py), then the models
# (render.py, bin.py), which also write the folders and the bin as the meshes the dock draws (mesh.py). Needs Blender
# and rsvg-convert; about a minute.
#   looks/icons/glass/render.sh
set -euo pipefail
cd "$(dirname "$0")"
signs=$(mktemp -d)
trap 'rm -r "$signs"' EXIT
python3 -I make.py "$signs"
for sign in "$signs"/*.svg; do rsvg-convert "$sign" -o "${sign%.svg}.png"; done
blender -b --factory-startup -P render.py -- "$signs"
blender -b --factory-startup -P bin.py
