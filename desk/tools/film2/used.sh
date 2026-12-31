#!/usr/bin/env bash
# Makes the clip of the desk really used: a flat Glass desktop leans, a real browser is scrolled and clicked
# through (omarchy.org, then omaplane's page on blood.so), a terminal is typed in and dragged, a dial turned, and
# it lies flat again. 24 pictures a second, the blur of half a picture's shutter. Needs tools/build.sh --release,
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
browser="google-chrome-stable --window-size=1180,820 --user-data-dir=$work/chrome --no-first-run"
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
0.5 app.start foot --title=garden --override=locked-title=yes --font=monospace:size=15 --window-size-pixels=560x330 sh -c 'cd $work/home/garden && exec bash --noprofile --rcfile $work/home/rc -i'
1.0 wait google-chrome foot
1.4 app.move foot 1290 80
1.5 app.move console 1290 520
2.0 app.move google-chrome 50 70
# each page is loaded once more before the take: now and then a site's style sheet does not come the first time
4.0 pointer google-chrome 390 20 for 0
4.1 click
4.5 key Ctrl+r
5.5 pointer google-chrome 150 20 for 0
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
  run --slow 12 --rate 24 --samples "${SAMPLES:-32}" --from $pre --to "$(awk -v a=$pre -v b=$length 'BEGIN { print a + b }')" \
    --out "$out/used-24.part.mp4"
  mv "$out/used-24.part.mp4" "$out/used-24.mp4"
fi
