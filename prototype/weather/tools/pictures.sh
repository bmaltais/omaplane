#!/usr/bin/env bash
# The land and its sky in made-up weather, rendered in Blender: build/pictures/NAME.png leaning, NAME-top.png from
# straight above, as the desk sees it. Names as arguments, else all.
# Nothing on the screen, no network.
set -euo pipefail
cd "$(dirname "$0")/.."
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
mkdir -p build/pictures
nice "$blood" build weather.check.main -o build/check --release
./build/check scenes build/scenes testdata
names=("$@")
[[ ${#names[@]} -gt 0 ]] || for f in build/scenes/*.json; do names+=("$(basename "$f" .json)"); done
for n in "${names[@]}"; do
    for view in "$n 40" "$n-top 89"; do
        read -r out degrees <<<"$view"
        env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY timeout 300 nice blender -b --factory-startup \
            -P tools/render.py -- "build/scenes/$n.json" "$PWD/build/pictures/$out.png" "$degrees" >"build/pictures/$out.log" 2>&1
        echo "build/pictures/$out.png"
    done
done
