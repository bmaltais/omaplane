#!/usr/bin/env bash
# The desk and the board drawn by the Rust (RUST=path of a built values-proto) and by build/desk, over the four
# looks by day and night, a blue and a grey accent, glass and velvet on and off, things pointed at, pressed and
# focused, two leans and three zooms. Each case is drawn twice: without lettering, where the pictures must be equal to 1 of
# 255, and with it (of the board, only the cases in `lettered`: its pictures are the slowest). Printed for each: the largest difference per channel (0 to 255) and how many pixels are
# more than 1 and more than 2 apart; the line of keys at the top is left out, as the two programs answer to
# different keys. Into OUT go the pictures, a difference picture amplified 32 times each, and for Moulded three
# pieces of lettering enlarged six times (labels-*.png: the Rust above, Blood below). JOBS (6) pictures at a
# time use the card. Fails when more than 4 pixels of a picture without lettering are more than 1 apart.
#   RUST=.../values-proto tools/compare.sh [OUT]
set -euo pipefail
cd "$(dirname "$0")/.."
rust=${RUST:?set RUST to a built values-proto}
out=${1:-build/shots}
mkdir -p "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY

# name | options of both | options of the Rust alone | options of Blood alone | what is left out
# (rectangles, x,y x,y, apart by ";"; "none": nothing). A name starting with board- is of the board.
keys="396,6 1900,30"
# The Rust's ring round the focused tab of the samples stays where an unlifted tab would be; here it goes round
# the tab.
tab="$keys;1232,420 1286,456"
cases=(
  "moulded-day|--set 1|||"
  "moulded-night|--set 1 --night|||"
  "keycaps-day|--set 2|||"
  "keycaps-night|--set 2 --night|||"
  "low-day|--set 3|||"
  "low-night|--set 3 --night|||"
  "recessed-day|--set 4|||"
  "recessed-night|--set 4 --night|||"
  "indigo-day|--set 1 --accent indigo|||"
  "grey-night|--set 3 --night --accent grey|||"
  "indigo-recessed-night|--set 4 --night --accent indigo|||"
  "noglass-day|--set 1 --no-glass|||"
  "velvet-day|--set 1 --velvet|||"
  "velvet-noglass-night|--set 2 --night --no-glass --velvet|||"
  # G and V pressed: the materials are then changes to the look, and the title says so
  "keys-gv-recessed|--set 4|--num use.glass=1 --num use.velvet=1|--keys gv|"
  "reduced|--set 1 --reduced|||"
  # states: pointed at, held down, focused
  "pointed-key|--set 1 --hover desk.mute.0|||"
  "pointed-dial-low|--set 3 --hover desk.dial.2|||"
  "pressed-key-low-night|--set 3 --night --press desk.mute.1|||"
  "pressed-dial|--set 1 --press desk.dial.2|||"
  "focused-key|--set 2 --focus desk.key.1|||"
  # leaning at two angles, zoomed at 50, 150 and 300 %
  "lean32|--set 1 --tilt 32|||480,160 1800,195"
  "lean-20-night|--set 3 --night --tilt -20|||390,40 1919,70"
  "zoom50|--set 1 --look 960,540,0.5|||670,268 1800,295"
  "zoom150-recessed|--set 4 --look 960,540,1.5|||none"
  "zoom300-night|--set 1 --night --look 960,700,3|||none"
  # every part and state of the board; then what the pointer and Tab find on its live copies and floating things
  "board-moulded-day|--set 1|||$tab"
  "board-moulded-night|--set 1 --night|||$tab"
  "board-keycaps-day|--set 2|||$tab"
  "board-keycaps-night|--set 2 --night|||$tab"
  "board-low-day|--set 3|||$tab"
  "board-low-night|--set 3 --night|||$tab"
  "board-recessed-day|--set 4|||$tab"
  "board-recessed-indigo-night|--set 4 --night --accent indigo|||$tab"
  "board-velvet-noglass|--set 2 --no-glass --velvet|||$tab"
  "board-pointed-switch|--set 1 --hover live.switch|||$tab"
  "board-pointed-menu-low|--set 3 --hover menu.0|||$tab"
  "board-pressed-primary|--set 1 --press live.primary|||$tab"
  "board-pressed-tab-night|--set 3 --night --press live.tab.1|||$tab"
  "board-focused-radio|--set 2 --focus live.radio.1|||$tab"
  "board-focused-segment|--set 1 --night --focus live.strip.2|||$tab"
  "board-focused-dialog|--set 4 --focus dialog.1|||$tab"
  "board-lean32|--set 1 --tilt 32|||450,140 1919,160;1185,440 1285,490"
  "board-zoom150|--set 1 --look 500,400,1.5|||none"
)

one() { # case, then "" or -notext
  local name both rustonly bloodonly mask id
  IFS='|' read -r name both rustonly bloodonly mask <<<"$1"
  id=$name$2
  local text=() hide=()
  [ -z "$2" ] || text=(--no-text)
  if [ "$mask" != none ]; then
    local rects r
    IFS=';' read -ra rects <<<"${mask:-$keys}"
    hide=(-fill black)
    for r in "${rects[@]}"; do hide+=(-draw "rectangle $r"); done
  fi
  local page=(--view desk)
  [[ "$name" != board-* ]] || page=(--view board)
  # shellcheck disable=SC2086  # the options are words
  timeout 60 "$rust" --presets "$tmp/none" "${page[@]}" --no-tuner $both $rustonly "${text[@]}" --shot "$out/rust-$id.png" >/dev/null
  # shellcheck disable=SC2086
  timeout 60 build/desk --demo-sound "${page[@]}" $both $bloodonly "${text[@]}" --shot "$out/blood-$id.png" >/dev/null
  # the largest difference of any channel, and the pixels more than 1 and more than 2 apart
  magick \( "$out/rust-$id.png" -alpha off "${hide[@]}" \) \( "$out/blood-$id.png" -alpha off "${hide[@]}" \) \
    -compose difference -composite -separate -evaluate-sequence max \
    -format '%[fx:round(maxima*255)] ' -write info:"$tmp/n-$id" \
    \( +clone -threshold 0.5% -format '%[fx:round(mean*w*h)] ' -write info:"$tmp/n1-$id" +delete \) \
    \( +clone -threshold 0.9% -format '%[fx:round(mean*w*h)]' -write info:"$tmp/n2-$id" +delete \) \
    -evaluate multiply 32 -negate -define png:compression-level=1 "$out/diff-$id.png"
}

lettered=" board-moulded-day board-moulded-night board-lean32 board-zoom150 "
# the kinds of picture of a case: with lettering ("") and without
kinds() { [[ "$1" != board-* || "$lettered" == *" $1 "* ]] && echo "- -notext" || echo "-notext"; }

start=$SECONDS
for c in "${cases[@]}"; do
  for kind in $(kinds "${c%%|*}"); do
    [ "$kind" != - ] || kind=
    while [ "$(jobs -rp | wc -l)" -ge "${JOBS:-6}" ]; do wait -n; done
    one "$c" "$kind" &
  done
done
while [ -n "$(jobs -rp)" ]; do wait -n; done

bad=0
printf '%-28s %28s %28s\n' case "without lettering" "with lettering"
for c in "${cases[@]}"; do
  name=${c%%|*}
  printf '%-28s' "$name"
  for id in "$name-notext" "$name"; do
    [[ "$(kinds "$name")" == "- "* || "$id" != "$name" ]] || continue
    [ -s "$tmp/n2-$id" ] || { echo " no picture"; exit 1; }
    printf '  %3s apart, >1 %5s, >2 %4s' "$(<"$tmp/n-$id")" "$(<"$tmp/n1-$id")" "$(<"$tmp/n2-$id")"
  done
  echo
  # equal to 1 of 255; at 300 % a pixel or two on a curve may be further
  [ "$(<"$tmp/n1-$name-notext")" -le 4 ] || { echo "FAILED: $name differs without lettering"; bad=1; }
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
