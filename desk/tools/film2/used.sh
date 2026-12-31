#!/usr/bin/env bash
# Makes the clip of the desk really used: a Glass desk, seen straight from above, leans, a real browser is scrolled and clicked
# through (omarchy.org, then omaplane's page on blood.so), a terminal is typed in and dragged, a dial turned, and
# it is straight again. 24 pictures a second, the blur of half a picture's shutter. Needs tools/build.sh --release,
# google-chrome-stable, foot, ffmpeg and the network; the browser has a new, empty profile under OUT_DIR.
# Look at what it made: a site that did not come whole shows, and then it is run again.
#   tools/film2/used.sh OUT_DIR                the film, OUT_DIR/used-24.mp4
#   tools/film2/used.sh OUT_DIR stills S...    pictures at those seconds of it
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
desk=$(cd "$here/../.." && pwd)
mkdir -p "$1"
out=$(cd "$1" && pwd)
shift
work=$out/work-used
pre=8
rm -rf "$work"
mkdir -p "$work/chrome" "$work/home/garden"
printf 'Harvest, week 40\n\n  plums      14 kg\n  pears       9 kg\n  walnuts     3 kg\n' >"$work/home/garden/harvest.txt"
# (no title of the system's: it would say the user and the computer)
printf "PROMPT_COMMAND=\nPS1='\\[\\e[38;5;208m\\]garden \$\\[\\e[0m\\] '\n" >"$work/home/rc"
# The camera stands at about half the zoom (no less than 0.525: further off, the desk puts names and signs over
# what is small), so that the console, whose size is its own, is half as large in the picture as it was in the
# take before; the browser is drawn at twice the scale, the terminal is larger.
browser="google-chrome-stable --force-device-scale-factor=2 --window-size=1040,780 --user-data-dir=$work/chrome --no-first-run"
browser="$browser --no-default-browser-check --password-store=basic --ozone-platform=wayland"
browser="$browser --disable-search-engine-choice-screen --disable-extensions --disable-default-apps"
browser="$browser --hide-crash-restore-bubble --force-prefers-reduced-motion --disable-quic"
{
  cat <<SETUP
0 look Glass
0 night off
0 shutter 0.5
0.1 hide map
0.2 app.start console
0.3 app.start $browser https://omarchy.org https://blood.so/project/bmaltais--omaplane
0.5 app.start foot --title=garden --override=locked-title=yes -o resize-by-cells=no --font=monospace:size=32 --window-size-pixels=1260x940 sh -c 'cd $work/home/garden && exec bash --noprofile --rcfile $work/home/rc -i'
1.0 wait google-chrome foot
# a 3D desk in Glass: a flat one keeps every window within the screen at zoom 1
0.05 look.switch flat off
1.2 cut camera 960 540 0.525 0 0
1.4 app.resize google-chrome 2080 1560
1.45 app.resize foot 1260 940
1.6 app.move foot 1440 -320
1.7 app.move console 1780 760
2.0 app.move google-chrome -750 -340
# each page is loaded once more before the take: now and then a site's style sheet does not come the first time
4.0 pointer google-chrome 780 40 for 0
4.1 click
4.5 key Ctrl+r
5.5 pointer google-chrome 300 40 for 0
5.6 click
6.0 key Ctrl+r
6.5 pointer 1010 900 for 0
SETUP
  awk -v pre=$pre '/^#/ || !NF { next } { t = $1; sub(/^[^ ]+/, ""); printf "%.2f%s\n", t + pre, $0 }' "$here/used.film"
} >"$work/used.script"
# a clean environment: nothing of the person's, not their stand-ins on PATH
run() {
  (cd "$desk" && env -i PATH=/usr/local/bin:/usr/bin HOME="$work/home" LANG=en_US.UTF-8 \
    XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}" tools/headless.sh build/desk \
    --demo-sound --movie "$work/used.script" "$@") 2>&1 | tee "$work/run.log"
  if grep -qE "there is no app|was not met|there is no room" "$work/run.log"; then
    echo "a window was late: run it again" >&2
    exit 1
  fi
}
length=15.6
if [ "${1:-}" = stills ]; then
  shift
  args=()
  for s in "$@"; do args+=(--still "$(awk -v s="$s" -v pre=$pre 'BEGIN { print s + pre }')" "$out/used-at-$s.png"); done
  run --slow 2 --rate 24 --samples 4 "${args[@]}"
else
  # written under another name, so that nobody opens half a film
  run --slow "${SLOW:-12}" --rate 24 --samples "${SAMPLES:-32}" --from $pre --to "$(awk -v a=$pre -v b=$length 'BEGIN { print a + b }')" \
    --out "$out/used-24.part.mp4"
  mv "$out/used-24.part.mp4" "$out/used-24.mp4"
fi
