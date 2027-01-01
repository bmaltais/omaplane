#!/usr/bin/env bash
# Makes the loop's short clip: the icon, the plane's flight and the words, at RATE pictures a second (24 unless said)
# with the blur of half a picture's shutter. Needs tools/build.sh --release, foot, mpv and ffmpeg; one hidden session
# at a time.
#   tools/film2/play.sh OUT_DIR                the film, OUT_DIR/paper-RATE.mp4
#   tools/film2/play.sh OUT_DIR stills S...    pictures at those seconds of it
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
desk=$(cd "$here/../.." && pwd)
mkdir -p "$1"
out=$(cd "$1" && pwd)
shift
python3 "$here/paper.py" "$out/work"
mkdir -p "$out/work/home"
run() {
  (cd "$desk" && HOME="$out/work/home" OMAPLANE_PROP="$out/work/paper.prop" tools/headless.sh build/desk \
    --movie "$out/work/paper.film" --slow 2 --change light.surround=0 "$@") 2>&1 | tee "$out/work/run.log"
  # a window that was not there to be moved lies in the middle of the picture
  if grep -qE "there is no app|was not met" "$out/work/run.log"; then echo "a window was late: run it again" >&2; exit 1; fi
}
if [ "${1:-}" = stills ]; then
  shift
  args=()
  for s in "$@"; do args+=(--still "$(python3 -c "print($s + 6.0)")" "$out/at-$s.png"); done
  run --samples 48 "${args[@]}"
else
  # written under another name, so that nobody opens half a film
  rate=${RATE:-24}
  run --rate "$rate" --samples "${SAMPLES:-48}" --from 6 --to 17 --out "$out/paper-$rate.part.mp4"
  mv "$out/paper-$rate.part.mp4" "$out/paper-$rate.mp4"
fi
