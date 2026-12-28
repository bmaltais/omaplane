#!/usr/bin/env bash
# Builds and opens the settings view, its panel put away (P brings it). The window is real: run it yourself, not from a script.
#   ./start.sh
#   ./start.sh --set 2 --night --accent indigo
#   ./start.sh --view desk --velvet
set -euo pipefail
cd "$(dirname "$0")"
export CARGO_TARGET_DIR="$PWD/target"
nice cargo build --release
exec "$CARGO_TARGET_DIR/release/values-proto" --away "$@"
