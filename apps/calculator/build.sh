#!/bin/sh
# Makes Calculator.omaplane (into $1, or ./build): the program as wasm, app.toml, the icon and the looks, zipped.
# It builds in a copy of this folder with a workspace of its own, so nothing else of omaplane has to build first.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out=$(mkdir -p "${1:-$here/build}" && cd "${1:-$here/build}" && pwd)
blood=${BLOOD:-$HOME/.local/share/omaplane-blood/blood/blood}
tmp=$(mktemp -d "$out/work.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/ws/apps/calculator" "$tmp/pack"
cp -r "$here/package.blood" "$here/src" "$here/reckon" "$tmp/ws/apps/calculator/"
printf 'Workspace {\n    members: ["apps/calculator", "apps/calculator/reckon"]\n    toolchain: "0.0.28"\n}\n' > "$tmp/ws/workspace.blood"
(cd "$tmp/ws" && nice timeout 600 "$blood" build calculator --emit cdylib --target wasm32-unknown-unknown -o "$tmp/pack/app.wasm")
cp -r "$here/app.toml" "$here/icon.svg" "$here/looks" "$tmp/pack/"
rm -f "$out/Calculator.omaplane"
(cd "$tmp/pack" && zip -qrX "$out/Calculator.omaplane" app.toml app.wasm icon.svg looks)
ls -l "$out/Calculator.omaplane" "$tmp/pack/app.wasm"
