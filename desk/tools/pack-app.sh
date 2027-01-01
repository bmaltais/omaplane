#!/usr/bin/env bash
# One app folder into one file: pack-app.sh apps/NAME [OUT_DIR] makes OUT_DIR/<its name>.omaplane (default
# desk/build/apps). The folder holds a Blood package called NAME (packages of its own may lie in it), app.toml, and
# may hold icon.svg and looks/LOOK.toml. The app is built by itself, in a workspace of its own, so that nothing else
# of omaplane has to build first.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
app=$(realpath "$1")
out=$(realpath -m "${2:-$root/desk/build/apps}")
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
name=$(sed -n 's/^name *= *"\(.*\)"/\1/p' "$app/app.toml" | head -1)
[ -n "$name" ] && [[ $name != */* ]] || { echo "app.toml names no app" >&2; exit 1; }
base=$(basename "$app")
mkdir -p "$out"
new=$(mktemp -d "$out/pack.XXXXXX")
trap 'rm -r "${new:?}"' EXIT
mkdir -p "$new/in" "$new/ws/apps"
cp -r "$app" "$new/ws/apps/$base"
members=$(cd "$new/ws" && find apps -name package.blood -printf '"%h", ' | sed 's/, $//')
printf 'Workspace {\n    members: [%s]\n    toolchain: "0.0.28"\n}\n' "$members" >"$new/ws/workspace.blood"
# an app that uses one of Blood's own packages has them locked for its workspace, at the toolchain's tag
! grep -q 'source: .Blood' "$app/package.blood" || (cd "$new/ws" && timeout 300 "$blood" pkg lock >&2)
# the folder may be called as the file of an app is, the package as Blood names one
pkg=$(sed -n 's/^ *name: *"\(.*\)"/\1/p' "$app/package.blood" | head -1)
(cd "$new/ws" && nice timeout 600 "$blood" build "$pkg" --emit cdylib --target wasm32-unknown-unknown -o "$new/in/app.wasm" >&2)
rm -f "${new:?}"/in/*.h
cp "$app/app.toml" "$new/in/"
[ ! -f "$app/icon.svg" ] || cp "$app/icon.svg" "$new/in/"
[ ! -d "$app/looks" ] || cp -r "$app/looks" "$new/in/"
(cd "$new/in" && zip -qrX "$new/app.zip" .)
mv -f "$new/app.zip" "$out/$name.omaplane"
echo "$out/$name.omaplane"
