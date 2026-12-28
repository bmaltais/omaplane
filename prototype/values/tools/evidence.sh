#!/usr/bin/env bash
# Remakes evidence/. Offscreen: no window, no compositor. Build first: cargo build --release
set -euo pipefail
cd "$(dirname "$0")/.."
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY
out=evidence
mkdir -p $out
work=$(mktemp -d "${TMPDIR:-/tmp}/values-evidence.XXXXXX")
trap 'rm -rf "$work"' EXIT
bin=target/release/values-proto
# never the saved set: the pictures are of the shipped ones
shot() { timeout 60 $bin --mine "$work/none.toml" --shot "$@" >/dev/null; }
label() { magick "$1" -gravity northwest -background '#c2185b' -splice 0x34 -fill white -pointsize 24 -annotate +12+4 "$2" "$3"; }
sets=(moulded keycaps low)

# the board and the desk of each set, by day and at night
for i in 1 2 3; do
  name=${sets[i - 1]}
  shot "$out/board-$name-day.png" --set $i
  shot "$out/board-$name-night.png" --set $i --night
  shot "$out/desk-$name-day.png" --set $i --view desk --no-tuner
  shot "$out/desk-$name-night.png" --set $i --view desk --no-tuner --night
done

# key and dial states of the three sets under one another, 3x
for night in day night; do
  opt=()
  [ $night = night ] && opt=(--night)
  parts=()
  for i in 1 2 3; do
    name=${sets[i - 1]}
    shot "$work/k.png" --set $i --look 404,188,3 "${opt[@]}"
    shot "$work/d.png" --set $i --look 404,734,3 "${opt[@]}"
    magick \( "$work/k.png" -crop 1650x780+40+150 +repage \) \( "$work/d.png" -crop 1650x590+40+220 +repage \) -append "$work/s.png"
    label "$work/s.png" "$name (3x): rest, pointed, pressed, on, focused, disabled" "$work/p$i.png"
    parts+=("$work/p$i.png")
  done
  magick "${parts[@]}" -background '#808080' -splice 8x0 +append -define png:compression-level=9 "$out/states-3x-$night.png"
done

# every accent: primary key, icon key, switch, checkbox, radio, strip and slider
parts=()
for night in day night; do
  for a in orange indigo emerald amber yellow navy pink grey; do
    opt=()
    [ $night = night ] && opt=(--night)
    shot "$work/a.png" --accent $a "${opt[@]}"
    magick "$work/a.png" -crop 752x592+16+146 +repage "$work/c.png"
    label "$work/c.png" "$a, $night" "$work/a-$a-$night.png"
    parts+=("$work/a-$a-$night.png")
  done
done
magick montage "${parts[@]}" -tile 4x -geometry +4+4 -background '#808080' "$out/accents.png"

# the ends of the overall sliders
shot $out/depth-0.png --over depth=0
shot $out/depth-200.png --over depth=200
shot $out/light-top-right.png --over light_direction=51
shot $out/light-lowest.png --over light_height=20

du -sh $out
ls $out
