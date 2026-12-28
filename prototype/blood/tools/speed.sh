#!/usr/bin/env bash
# The same test of the Rust (../values) and the Blood desk, about two minutes: builds both, then
# tools/speed.py measures. Results in build/speed/<time>/. SPEED_QUICK=1: a few frames, to try the script.
set -euo pipefail
cd "$(dirname "$0")/.."
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY
(cd ../values && nice cargo build --release --quiet)
tools/build.sh >/dev/null
exec timeout 900 python3 -I tools/speed.py "$@"
