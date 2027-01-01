#!/usr/bin/env bash
# Makes the film's tour: a Glass desktop used, the look changed to Skylight with the same windows in place, then a
# 3D look by night; made-up apps and files only. 24 pictures a second, the blur of half a picture's shutter. Needs
# tools/build.sh --release, foot and ffmpeg.
#   tools/film2/tour.sh OUT_DIR                the tour, OUT_DIR/tour-24.mp4
#   tools/film2/tour.sh OUT_DIR stills S...    pictures at those seconds of it
# SAMPLES, SLOW and SIZE (of the pictures a picture is blended from, the slowing, the length) may be said.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
desk=$(cd "$here/../.." && pwd)
mkdir -p "$1"
out=$(cd "$1" && pwd)
shift
work=$out/work-tour
pre=6
length=${SIZE:-33.5}
rm -rf "$work"
mkdir -p "$work/home" "$work/cache"
# shellcheck source=apps.sh
# shellcheck source-path=SCRIPTDIR source=apps.sh
source "$here/apps.sh"
made_up "$work" "$here/window.sh"
{
  cat <<SETUP
0 look Glass
0 night off
0 shutter 0.5
0.1 app.close console
0.2 hide map
0.4 app.start film-notes
0.6 app.start film-tides
0.8 app.start film-garden
1.0 app.start film-letters
1.1 wait film-notes film-tides film-garden film-letters
3.0 app.move film-notes 90 100
3.1 app.move film-tides 1230 120
3.2 app.move film-garden 420 190
3.3 app.move film-letters 760 420
3.5 app.go film-letters
3.7 pointer 960 700 for 0
SETUP
  awk -v pre=$pre '/^#/ || !NF { next } { t = $1; sub(/^[^ ]+/, ""); printf "%.2f%s\n", t + pre, $0 }' "$here/tour.film"
} >"$work/tour.script"
run() {
  (cd "$desk" && env -i PATH=/usr/local/bin:/usr/bin HOME="$work/home" LANG=en_US.UTF-8 XDG_DATA_DIRS="$work/share" \
    XDG_CACHE_HOME="$work/cache" tools/headless.sh build/desk \
    --movie "$work/tour.script" "$@") >"$work/run.log" 2>&1 || { tail -20 "$work/run.log"; exit 1; }
  tail -4 "$work/run.log"
  if grep -E "there is no app|was not met|there is no room" "$work/run.log"; then echo "see $work/run.log" >&2; exit 1; fi
}
if [ "${1:-}" = stills ]; then
  shift
  args=()
  for s in "$@"; do args+=(--still "$(awk -v s="$s" -v pre=$pre 'BEGIN { print s + pre }')" "$out/tour-at-$s.png"); done
  run --slow 2 --rate 24 --samples 4 "${args[@]}"
else
  run --slow "${SLOW:-4}" --rate 24 --samples "${SAMPLES:-32}" --from $pre --to "$(awk -v a=$pre -v b="$length" 'BEGIN { print a + b }')" \
    --out "$out/tour-24.part.mp4"
  mv "$out/tour-24.part.mp4" "$out/tour-24.mp4"
fi
