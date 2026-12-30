#!/usr/bin/env bash
# build/host. Extra arguments go to `blood build`. Blood comes from ../desk/tools/setup.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
mkdir -p build
exec nice "$blood" build programs.host.main -o build/host "$@"
