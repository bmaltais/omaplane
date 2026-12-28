#!/usr/bin/env bash
# Builds and opens the console. The window is real: run it yourself, not from a script.
#   ./start.sh
#   ./start.sh --night --neon white --angle 20 --light true
set -euo pipefail
cd "$(dirname "$0")"
export CARGO_TARGET_DIR="$PWD/target"
nice cargo build --release
exec "$CARGO_TARGET_DIR/release/lean-proto" "$@"
