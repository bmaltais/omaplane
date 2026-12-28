#!/usr/bin/env bash
# Remakes evidence/ from the synthetic list. Offscreen: no window, no compositor, nothing on the screen.
set -euo pipefail
cd "$(dirname "$0")/.."
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY
export DBUS_SESSION_BUS_ADDRESS=disabled:
shells=(~/.cache/ms-playwright/chromium_headless_shell-*/*/chrome-headless-shell)
chrome=${CHROME_SHELL:-${shells[-1]}}
work=$(mktemp -d "${TMPDIR:-/tmp}/text-evidence.XXXXXX")
trap 'rm -rf "$work"' EXIT
out=evidence
mkdir -p $out
bin=target/release/text-proto
shot() { timeout 60 $bin --fake --shot "$@" >/dev/null; }
reference() { # name, options
  timeout 60 $bin "${@:2}" --reference "$work/$1.html"
  timeout 60 "$chrome" --user-data-dir="$work/chrome" --font-render-hinting=slight --force-device-scale-factor=1 --hide-scrollbars \
    --window-size=1920,1080 --screenshot="$work/$1.png" "file://$work/$1.html" >/dev/null 2>&1
}
label() { magick "$1" -gravity northwest -background '#ff00ff' -splice 0x18 -fill white -pointsize 13 -annotate +4+2 "$2" "$3"; }
# rows 1-3 and 5-9 (row 4 is the current one in our page); $1 background, $2 row height, $3 picture
ink() {
  local top=$((32 + 46 + 30 + 12 + $2 + 2)) a b
  a=$(magick "$3" -crop 760x$((3 * $2 - 2))+576+$((top + 1)) +repage \( -clone 0 -fill "$1" -colorize 100 \) -compose difference -composite -format '%[fx:mean*1000]' info:)
  b=$(magick "$3" -crop 760x$((5 * $2))+576+$((top + 4 * $2)) +repage \( -clone 0 -fill "$1" -colorize 100 \) -compose difference -composite -format '%[fx:mean*1000]' info:)
  awk "BEGIN{printf \"%.1f\", ($a * 3 + $b * 5) / 8}"
}

: >$out/ink-weight.txt
for size in 11:20 12:22 13:24; do
  px=${size%:*} rh=${size#*:} top=$((120 + ${size#*:} + 2))
  for theme in day night; do
    night=() bg='#eceff3'
    if [ $theme = night ]; then night=(--night); bg='#282c34'; fi
    reference r --size "$px" "${night[@]}"
    shot "$work/m1.png" --size "$px" "${night[@]}" --mode 1
    shot "$work/m2.png" --size "$px" "${night[@]}" --mode 2
    echo "$px px $theme: chromium $(ink $bg "$rh" "$work/r.png")  atlas $(ink $bg "$rh" "$work/m1.png")  curves $(ink $bg "$rh" "$work/m2.png")" >>$out/ink-weight.txt
    for who in m1:"1 atlas" m2:"2 curves" r:"Chromium (reference)"; do
      f=${who%%:*} name=${who#*:}
      magick "$work/$f.png" -crop 760x$((10 * rh))+576+$top +repage "$work/c.png"
      label "$work/c.png" "$name  $px px $theme" "$work/$f-1.png"
      # names and, beside them, the numbers of the same three rows
      magick \( "$work/$f.png" -crop 190x$((3 * rh))+576+$top +repage \) \( "$work/$f.png" -crop 180x$((3 * rh))+1148+$top +repage \) +append -scale 400% "$work/z.png"
      label "$work/z.png" "$name  $px px $theme  (4x)" "$work/$f-4.png"
    done
    magick "$work/m1-1.png" "$work/m2-1.png" "$work/r-1.png" -append "$out/rows-${px}px-$theme-1to1.png"
    magick "$work/m1-4.png" "$work/m2-4.png" "$work/r-4.png" -append "$out/rows-${px}px-$theme-4x.png"
  done
done

# the whole page at rest
shot $out/page-day.png --mode 1
shot $out/page-night.png --mode 1 --night

# leaned and zoomed: the lean view, 30 degrees at full size, and straight at 175 %
for theme in day night; do
  night=()
  [ $theme = night ] && night=(--night)
  for view in "lean:30:0.5" "tilt:30:1" "zoom:0:1.75"; do
    IFS=: read -r name tilt zoom <<<"$view"
    for m in 1 2; do
      shot "$work/$name-$m.png" "${night[@]}" --mode $m --tilt "$tilt" --zoom "$zoom"
    done
    case $name in
      lean) crop=420x220+700+300 ;;
      tilt) crop=420x220+420+300 ;;
      zoom) crop=420x220+40+300 ;;
    esac
    for m in 1:atlas 2:curves; do
      magick "$work/$name-${m%:*}.png" -crop "$crop" +repage -scale 300% "$work/c.png"
      label "$work/c.png" "${m#*:}  tilt $tilt zoom $zoom $theme (3x)" "$work/$name-${m%:*}-c.png"
    done
    magick "$work/$name-1-c.png" "$work/$name-2-c.png" -append "$out/$name-$theme-3x.png"
  done
  cp "$work/lean-1.png" "$out/lean-page-atlas-$theme.png"
  cp "$work/lean-2.png" "$out/lean-page-curves-$theme.png"
done

# how much of the curves' sharpness at rest is the x-height snap (at 11 px it does nothing: x is 6.0 px)
parts=()
for size in 12:22 13:24; do
  px=${size%:*} rh=${size#*:}
  for snap in "snapped:" "not snapped:--no-snap"; do
    read -ra o <<<"${snap#*:}"
    shot "$work/f.png" --mode 2 --size "$px" "${o[@]}"
    magick "$work/f.png" -crop 260x$((3 * rh))+576+$((122 + rh)) +repage -scale 400% "$work/c.png"
    label "$work/c.png" "curves, x-height ${snap%%:*}, $px px (4x)" "$work/n-$px-${#parts[@]}.png"
    parts+=("$work/n-$px-${#parts[@]}.png")
  done
done
magick "${parts[@]}" -append $out/curves-snap-4x.png

# the filter field with a long text and an input method's preedit
shot "$work/f.png" --filter "a very long filter text that runs past the right end of the field" --preedit "にほんご"
magick "$work/f.png" -crop 500x60+570+70 +repage -scale 200% $out/field-preedit-2x.png

# mode 3 either side of its switches. Leaving rest: atlas at 0 ms, curves from the first moving frame.
# Coming back: the camera arrives at 600 ms, then a cross-fade to the atlas over 180 ms.
frames() { # file name, label, frames as options
  local out_file=$1 i=0 parts=()
  shift
  for f in "$@"; do
    IFS='|' read -r name opts <<<"$f"
    read -ra o <<<"$opts"
    shot "$work/f.png" --mode 3 "${o[@]}"
    magick "$work/f.png" -crop 260x74+576+147 +repage -scale 400% "$work/c.png"
    # the panel moves while leaving or arriving, so the crop is of the same window pixels
    label "$work/c.png" "$name" "$work/p$i.png"
    parts+=("$work/p$i.png")
    i=$((i + 1))
  done
  magick "${parts[@]}" -append "$out_file"
}
frames $out/switch-arrive-4x.png \
  "580 ms, still moving: curves|--anim-ms 580 --back" \
  "600 ms, arrived: curves|--anim-ms 600 --back" \
  "690 ms, half way|--anim-ms 690 --back" \
  "790 ms, atlas|--anim-ms 790 --back"
frames $out/switch-leave-4x.png \
  "0 ms, rest: atlas|--anim-ms 0" \
  "17 ms, first moving frame: curves|--anim-ms 17" \
  "50 ms|--anim-ms 50" \
  "100 ms|--anim-ms 100"
echo "switch at rest, pixels that differ between atlas and curves by more than 10 %:" \
  "$(shot "$work/a.png" --mode 1; shot "$work/b.png" --mode 2; magick compare -metric AE -fuzz 10% "$work/a.png" "$work/b.png" null: 2>&1 || true)" >>$out/ink-weight.txt
cat $out/ink-weight.txt
ls $out
