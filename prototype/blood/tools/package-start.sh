#!/usr/bin/env bash
# Opens omaplane in a window, from the unpacked release. Options go to it, such as --app foot.
cd "$(dirname "$(readlink -f "$0")")/blood" && exec ./omaplane "$@"
