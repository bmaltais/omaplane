#!/usr/bin/env bash
# The whole film, on a quiet machine: the opening and end (tools/film2/play.sh, the desk's own drawing at 60), the
# scenes recorded live, one hidden session after the other, and the join.   tools/film3/film.sh OUT_DIR
# Needs what play.sh, session.sh and join.sh name. A scene alone is taken again with session.sh, then join.sh.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1"
out=$(cd "$1" && pwd)
"$here/../build.sh" --release
rm -f "$out/music.wav"
# the music is as long as the film, and the radio starts where the film's music is when the app is pressed: both
# follow from the scenes' lengths, and mix.py says how far off they were
export FILM_LONG=100 MUSIC_AT=63.7
RATE=60 SAMPLES=12 timeout 500 "$here/../film2/play.sh" "$out/paper"
for scene in skylight glass wallpaper arc; do
  timeout 200 "$here/session.sh" "$out" "$scene"
done
paper=$out/paper/paper-60.mp4
timeout 800 "$here/join.sh" "$out/omaplane-v2.mp4" "$out/music.wav" "$paper,long=6" "$out/skylight.mp4" "$out/glass.mp4" \
  "$out/wallpaper.mp4" "$out/arc.mp4,live" "$paper,from=5.6,long=4.7,hold=9.6+1.8"
# the README's banner: the same film without its sound (docs/hero.avif)
timeout 500 ffmpeg -v error -y -i "$out/omaplane-v2.mp4" -an -vf "fps=30,scale=1280:720:flags=lanczos,format=yuv420p" \
  -c:v libsvtav1 -preset 4 -crf 32 -loop 0 -f avif "$out/hero.avif"
