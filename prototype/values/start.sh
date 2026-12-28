#!/usr/bin/env bash
# Builds and opens the board. The window is real: run it yourself, not from a script.
#   ./start.sh
#   ./start.sh --set 2 --night --accent indigo
set -euo pipefail
cd "$(dirname "$0")"
export CARGO_TARGET_DIR="$PWD/target"
nice cargo build --release
exec "$CARGO_TARGET_DIR/release/values-proto" "$@"
