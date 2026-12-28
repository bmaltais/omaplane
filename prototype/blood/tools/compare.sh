#!/usr/bin/env bash
# The desk drawn by the Rust (RUST=path of a built values-proto) and by build/desk, over the four looks by day
# and night, a blue and a grey accent, and glass and velvet on and off. Each case is drawn twice: without
# lettering, where the pictures must be equal to 1 of 255, and with it. Printed for each: the largest
# difference per channel (0 to 255) and how many pixels are more than 1 and more than 2 apart; the line of
# keys at the top is left out, as the two programs answer to different keys. Into OUT go the pictures, a
# difference picture amplified 32 times each, and for Moulded three pieces of lettering enlarged six times
# (labels-*.png: the Rust above, Blood below). Three cases at a time use the card. Fails when a picture
# without lettering is more than 1 apart.
#   RUST=.../values-proto tools/compare.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
rust=${RUST:?set RUST to a built values-proto}
out=${1:-build/shots}
mkdir -p "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY

# name | options of both | options of the Rust alone | options of Blood alone
cases=(
  "moulded-day|--set 1||"
  "moulded-night|--set 1 --night||"
  "keycaps-day|--set 2||"
  "keycaps-night|--set 2 --night||"
  "low-day|--set 3||"
  "low-night|--set 3 --night||"
  "recessed-day|--set 4||"
  "recessed-night|--set 4 --night||"
  "indigo-day|--set 1 --accent indigo||"
  "grey-night|--set 3 --night --accent grey||"
  "indigo-recessed-night|--set 4 --night --accent indigo||"
  "noglass-day|--set 1 --no-glass||"
  "velvet-day|--set 1 --velvet||"
  "velvet-noglass-night|--set 2 --night --no-glass --velvet||"
  # G and V pressed: the materials are then changes to the look, and the title says so
  "keys-gv-recessed|--set 4|--num use.glass=1 --num use.velvet=1|--keys gv"
)

one() { # case, then "" or -notext
  local name both rustonly bloodonly id
  IFS='|' read -r name both rustonly bloodonly <<<"$1"
  id=$name$2
  local text=()
  [ -z "$2" ] || text=(--no-text)
  # shellcheck disable=SC2086  # the options are words
  timeout 60 "$rust" --presets "$tmp/none" --view desk --no-tuner $both $rustonly "${text[@]}" --shot "$out/rust-$id.png" >/dev/null
  # shellcheck disable=SC2086
  timeout 60 build/desk $both $bloodonly "${text[@]}" --shot "$out/blood-$id.png" >/dev/null
  local who
  for who in rust blood; do
    magick "$out/$who-$id.png" -alpha off -fill black -draw "rectangle 396,6 1900,30" "$tmp/$who-$id.png"
  done
  magick "$tmp/rust-$id.png" "$tmp/blood-$id.png" -compose difference -composite "$tmp/diff-$id.png"
  magick "$tmp/diff-$id.png" -evaluate multiply 32 -negate "$out/diff-$id.png"
  magick "$tmp/diff-$id.png" -separate -evaluate-sequence max "$tmp/max-$id.png"
  magick "$tmp/max-$id.png" -format '%[fx:round(maxima*255)]' info: >"$tmp/largest-$id"
  magick "$tmp/max-$id.png" -threshold 0.5% -format '%[fx:round(mean*w*h)]' info: >"$tmp/over1-$id"
  magick "$tmp/max-$id.png" -threshold 0.9% -format '%[fx:round(mean*w*h)]' info: >"$tmp/over2-$id"
}

start=$SECONDS
for c in "${cases[@]}"; do
  for kind in "" -notext; do
    while [ "$(jobs -rp | wc -l)" -ge 3 ]; do wait -n; done
    one "$c" "$kind" &
  done
done
while [ -n "$(jobs -rp)" ]; do wait -n; done

bad=0
printf '%-24s %28s %28s\n' case "without lettering" "with lettering"
for c in "${cases[@]}"; do
  name=${c%%|*}
  printf '%-24s' "$name"
  for id in "$name-notext" "$name"; do
    [ -s "$tmp/over2-$id" ] || { echo " no picture"; exit 1; }
    printf '  %3s apart, >1 %5s, >2 %4s' "$(cat "$tmp/largest-$id")" "$(cat "$tmp/over1-$id")" "$(cat "$tmp/over2-$id")"
  done
  echo
  [ "$(cat "$tmp/largest-$name-notext")" -le 1 ] || bad=1
done

# the title, a key's label (both pictures of glyphs) and a leaning panel's value (outlines)
for theme in day night; do
  for who in rust blood; do
    for piece in 216x24+22+8 72x28+1141+664 48x22+860+444; do
      magick "$out/$who-moulded-$theme.png" -crop "$piece" +repage -sample 600% "$tmp/$who-${piece%%x*}-${piece##*+}.png"
    done
    magick "$tmp/$who"-216-8.png "$tmp/$who"-72-664.png "$tmp/$who"-48-444.png -background magenta -splice 12x0 +append "$tmp/$who-row.png"
  done
  magick "$tmp/rust-row.png" "$tmp/blood-row.png" -background magenta -splice 0x12 -append "$out/labels-$theme.png"
done
echo "${#cases[@]} cases in $((SECONDS - start)) s, pictures in $out"
exit "$bad"
