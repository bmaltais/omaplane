#!/usr/bin/env bash
# Builds and opens the page. The window is real: run it yourself, not from a script.
#   ./start.sh              live processes (names only)
#   ./start.sh --fake       the synthetic list, with accents, CJK, Arabic, Hebrew and emoji
#   ./start.sh --night --mode 2 --size 12
set -euo pipefail
cd "$(dirname "$0")"
export CARGO_TARGET_DIR="$PWD/target"
nice cargo build --release
exec "$CARGO_TARGET_DIR/release/text-proto" "$@"
