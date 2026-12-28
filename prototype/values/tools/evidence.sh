#!/usr/bin/env bash
# Remakes evidence/ and prints the contrast and size figures. Offscreen: no window, no compositor.
# Build first: cargo build --release
set -euo pipefail
cd "$(dirname "$0")/.."
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY
out=evidence
mkdir -p $out
work=$(mktemp -d "${TMPDIR:-/tmp}/lean-evidence.XXXXXX")
trap 'rm -rf "$work"' EXIT
bin=target/release/lean-proto
shot() { timeout 60 $bin --frozen --shot "$@" >/dev/null; }

# the angles
for a in 0 15 20 30 40; do shot "$out/angle-$a.png" --angle "$a"; done
# the three light treatments at 30 ("between day" is angle-30.png)
for l in true evened between; do
  [ $l = between ] || shot "$out/light-$l-day.png" --light $l
  shot "$out/light-$l-night.png" --light $l --night
done
# at the sides, at 30
shot $out/pos-left.png --pos left
shot $out/pos-right.png --pos right
# the light strip
for l in true between; do
  shot "$out/neon-white-$l-day.png" --light $l --neon white
  shot "$out/neon-white-$l-night.png" --light $l --neon white --night
done
shot $out/neon-accent-true-night.png --light true --neon accent --night
# cost picture and the trials as they look
shot $out/consoles-6.png --consoles 6
shot $out/trial-set.png --trial set
shot $out/trial-read.png --trial read

# labels on the lean against level text, 3x: 0 degrees, then 30 in each light
parts=()
label() { magick "$1" -gravity northwest -background '#ff00ff' -splice 0x18 -fill white -pointsize 13 -annotate +4+2 "$2" "$3"; }
for set in "0:between:0 degrees (level)" "30:true:30 true" "30:evened:30 evened" "30:between:30 between"; do
  IFS=: read -r a l name <<<"$set"
  shot "$work/s.png" --angle "$a" --light "$l"
  top=$([ "$a" = 0 ] && echo 318 || echo 352)
  val=$([ "$a" = 0 ] && echo 439 || echo 461)
  magick \( "$work/s.png" -crop 420x30+670+$top +repage \) \( "$work/s.png" -crop 420x30+670+$val +repage \) \( "$work/s.png" -crop 420x24+674+744 +repage -background '#808080' -extent 420x30 \) -append -scale 300% "$work/c.png"
  label "$work/c.png" "$name: label, value, level line (3x)" "$work/p${#parts[@]}.png"
  parts+=("$work/p${#parts[@]}.png")
done
magick "${parts[@]}" -append $out/labels-3x.png

# the crease and the shadows round it, 3x
parts=()
for set in "true:off" "between:off" "true:white"; do
  IFS=: read -r l n <<<"$set"
  shot "$work/s.png" --light "$l" --neon "$n"
  magick "$work/s.png" -crop 260x110+1100+600 +repage -scale 300% "$work/c.png"
  label "$work/c.png" "crease, $l, neon $n (3x)" "$work/q${#parts[@]}.png"
  parts+=("$work/q${#parts[@]}.png")
done
magick "${parts[@]}" +append $out/crease-3x.png

echo "== contrast"
for theme in day night; do
  night=()
  [ $theme = night ] && night=(--night)
  for set in "30 true" "30 evened" "30 between" "20 between" "15 between"; do
    read -r a l <<<"$set"
    for n in off white accent; do
      { [ "$a" != 30 ] && [ $n != off ]; } && continue
      timeout 60 $bin --shot "$work/m.png" --angle "$a" --light "$l" --neon $n --probe-bottom --measure "${night[@]}" | grep contrast
    done
  done
done
echo "== sizes"
timeout 60 $bin --sizes
ls $out
