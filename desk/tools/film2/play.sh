#!/usr/bin/env bash
# Makes the loop's short clip: the icon, the plane's flight and the words, at 60 pictures a second and at 24 with
# the blur of half a picture's shutter. Needs tools/build.sh --release, foot and ffmpeg; one hidden session at a time.
#   tools/film2/play.sh OUT_DIR [60|24]          or stills: tools/film2/play.sh OUT_DIR stills S...
set -eu
here=$(cd "$(dirname "$0")" && pwd)
desk=$(cd "$here/../.." && pwd)
mkdir -p "$1"
out=$(cd "$1" && pwd)
shift
run() {
  SHUTTER=$1 python3 "$here/paper.py" "$out/work"
  shift
  mkdir -p "$out/work/home"
  (cd "$desk" && HOME="$out/work/home" OMAPLANE_PROP="$out/work/paper.prop" tools/headless.sh build/desk --movie "$out/work/paper.film" \
    --slow 1 --change light.surround=0 "$@")
}
case ${1:-all} in
stills)
  shift
  args=()
  for s in "$@"; do args+=(--still "$(python3 -c "print($s + 6.0)")" "$out/at-$s.png"); done
  run 0.001 --samples 8 "${args[@]}"
  ;;
*)
  # a shutter of next to nothing: the drawings are only for smooth edges
  [ "${1:-60}" != 60 ] && [ "${1:-all}" != all ] || run 0.001 --rate 60 --samples 12 --from 6 --to 17 --out "$out/paper-60.mp4"
  [ "${1:-24}" != 24 ] && [ "${1:-all}" != all ] || run 0.5 --rate 24 --samples 32 --from 6 --to 17 --out "$out/paper-24.mp4"
  ;;
esac
