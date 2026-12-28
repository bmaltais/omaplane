#!/usr/bin/env bash
# Builds and opens the desk drawn by Blood. The window is real: run it yourself, not from a script.
set -euo pipefail
cd "$(dirname "$0")"
[ -x "${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood" ] || tools/setup.sh
tools/build.sh
exec build/desk "$@"
