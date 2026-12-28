#!/usr/bin/env bash
# The desk drawn by the Rust (RUST=path of a built values-proto) and by build/desk: mean and largest
# difference per channel (0 to 255), a difference picture amplified 32 times, and three pieces of lettering of
# each, enlarged six times (labels-*.png: the Rust above, Blood below), into OUT.
#   RUST=.../values-proto tools/compare.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
rust=${RUST:?set RUST to a built values-proto}
out=${1:-build/shots}
mkdir -p "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY
for theme in day night; do
  night=()
  [ "$theme" = night ] && night=(--night)
  timeout 60 "$rust" --presets "$tmp/none" --view desk --set 1 --no-tuner "${night[@]}" --shot "$out/rust-$theme.png" >/dev/null
  timeout 60 build/desk "${night[@]}" --shot "$out/blood-$theme.png"
  magick "$out/rust-$theme.png" "$out/blood-$theme.png" -alpha off -compose difference -composite "$tmp/diff.png"
  for c in R G B; do
    magick "$tmp/diff.png" -channel $c -separate -format "$theme $c: mean %[fx:mean*255], largest %[fx:maxima*255]\n" info:
  done
  n=$(magick "$tmp/diff.png" -separate -evaluate-sequence max -threshold 0.9% -format '%[fx:round(mean*w*h)]' info:)
  echo "$theme: pixels with a channel more than 2 apart: $n"
  magick "$tmp/diff.png" -evaluate multiply 32 -negate "$out/diff-$theme.png"
  # the title, a key's label (both pictures of glyphs) and a leaning panel's value (outlines)
  for who in rust blood; do
    for piece in 200x24+22+8 72x28+1141+664 48x22+860+444; do
      magick "$out/$who-$theme.png" -crop "$piece" +repage -sample 600% "$tmp/$who-${piece%%x*}-${piece##*+}.png"
    done
    magick "$tmp/$who"-200-8.png "$tmp/$who"-72-664.png "$tmp/$who"-48-444.png -background magenta -splice 12x0 +append "$tmp/$who-row.png"
  done
  magick "$tmp/rust-row.png" "$tmp/blood-row.png" -background magenta -splice 0x12 -append "$out/labels-$theme.png"
done
