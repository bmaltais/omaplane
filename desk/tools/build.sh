#!/usr/bin/env bash
# build/desk. Extra arguments go to `blood build`.
set -euo pipefail
cd "$(dirname "$0")/.."
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
../engine/tools/shaders.sh
mkdir -p build
# the Blood packages package.lock names, into ~/.cache/blood; nothing to do once they are there
"$blood" pkg fetch >/dev/null
exec nice "$blood" build desk.app.main -o build/desk "$@"
