#!/usr/bin/env bash
# The desk drawn by the Rust (RUST=path of a built values-proto) and by build/desk, text areas masked: mean and
# largest difference per channel (0 to 255) and a difference picture, amplified 32 times, into OUT.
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
  timeout 60 build/desk "${night[@]}" --shot "$out/blood-$theme.png" --mask "$tmp/$theme.mask"
  for who in rust blood; do
    magick "$out/$who-$theme.png" -alpha off -fill magenta +antialias -draw "$(cat "$tmp/$theme.mask")" "$tmp/$who.png"
  done
  magick "$tmp/rust.png" "$tmp/blood.png" -compose difference -composite "$tmp/diff.png"
  for c in R G B; do
    magick "$tmp/diff.png" -channel $c -separate -format "$theme $c: mean %[fx:mean*255], largest %[fx:maxima*255]\n" info:
  done
  n=$(magick "$tmp/diff.png" -separate -evaluate-sequence max -threshold 0.9% -format '%[fx:round(mean*w*h)]' info:)
  echo "$theme: pixels with a channel more than 2 apart: $n"
  masked=$(magick "$tmp/blood.png" -format %c histogram:info:- | awk '/#FF00FF/ { sum += $1 } END { print sum + 0 }')
  echo "$theme: pixels under the mask: $masked of $((1920 * 1080))"
  magick "$tmp/diff.png" -evaluate multiply 32 -negate "$out/diff-$theme.png"
done
