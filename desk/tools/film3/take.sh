#!/usr/bin/env bash
# Takes the scenes of the third cut, one hidden session after the other, on a quiet machine; a take with many
# pictures left out is said, to be taken again.
#   tools/film3/take.sh OUT_DIR [SCENE...]     without names, every *.film here
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1
shift
if [ $# -eq 0 ]; then
  for f in "$here"/*.film; do set -- "$@" "$(basename "$f" .film)"; done
fi
"$here/../build.sh" --release
for scene in "$@"; do
  timeout 200 "$here/session.sh" "$out" "$scene"
done
