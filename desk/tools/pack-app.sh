#!/usr/bin/env bash
# One app folder into one file: pack-app.sh apps/NAME [OUT_DIR] makes OUT_DIR/<its name>.omaplane (default
# desk/build/apps). The folder holds a Blood package that is a member of workspace.blood, app.toml, and may hold
# icon.svg and looks/LOOK.toml.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
app=$(realpath "$1")
out=$(realpath -m "${2:-$root/desk/build/apps}")
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
name=$(sed -n 's/^name *= *"\(.*\)"/\1/p' "$app/app.toml" | head -1)
[ -n "$name" ] && [[ $name != */* ]] || { echo "app.toml names no app" >&2; exit 1; }
mkdir -p "$out"
new=$(mktemp -d "$out/pack.XXXXXX")
trap 'rm -r "${new:?}"' EXIT
mkdir "$new/in"
cd "$root"
nice "$blood" build "$(basename "$app")" --emit cdylib --target wasm32-unknown-unknown -o "$new/in/app.wasm"
rm -f "${new:?}"/in/*.h
cp "$app/app.toml" "$new/in/"
[ ! -f "$app/icon.svg" ] || cp "$app/icon.svg" "$new/in/"
[ ! -d "$app/looks" ] || cp -r "$app/looks" "$new/in/"
(cd "$new/in" && zip -qrX "$new/app.zip" .)
mv -f "$new/app.zip" "$out/$name.omaplane"
echo "$out/$name.omaplane"
