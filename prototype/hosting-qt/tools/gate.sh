#!/usr/bin/env bash
# Several one-minute runs in one headless session: gate.sh NAME:MODE:CLIENT:SIZES:LOAD...
. "$(dirname "$0")/env.sh"
for r in "$@"; do
  IFS=: read -r name mode client sizes load <<<"$r"
  timeout 110 "$here/tools/frames.sh" "$mode" "$client" 60 "$sizes" "$load" "$name"
done
