#!/usr/bin/env bash
# omaplane, copied from the main computer: fetches the newest version if there is one, then opens in a window.
#   start.sh [--no-update] [options of the desk, such as --app foot]
here=$(dirname "$(readlink -f "$0")")
if [ "${1:-}" = --no-update ]; then shift; else "$here/update.sh" || true; fi
cd "$here/blood" && exec ./omaplane "$@"
