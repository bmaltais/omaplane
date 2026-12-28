#!/usr/bin/env bash
# build/desk. Extra arguments go to `blood build`.
set -euo pipefail
cd "$(dirname "$0")/.."
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
mkdir -p build
exec nice "$blood" build desk.app.main -o build/desk "$@"
