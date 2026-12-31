#!/usr/bin/env bash
# Several targets on one card draw what a card with one target draws, byte for byte (targets_check.blood): three
# views with their own cameras and sizes over one plane with things (cube, weather, the sample with its model and
# copies) and an app's picture, drawn in turns over changes, day and night, in the everyday and the movie drawing.
# A graphics card, no window. About 40 s.
#   tools/targets.sh [DIR]
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
[ -x build/desk ] || tools/build.sh
dir=${1:-$(fresh_out targets)}
rm -rf "$dir"
failed=0
for drawing in "" m; do
  # one view alone, two, three
  for views in 0 1 2 01 012; do
    out=$dir/$views$drawing
    mkdir -p "$out"
    OMAPLANE_SAMPLE=1 XDG_STATE_HOME=$PWD/$dir/state XDG_CONFIG_HOME=$PWD/$dir/config XDG_DATA_HOME=$PWD/$dir/data \
      timeout 120 build/desk --targets-check "$views$drawing:$out" --do 'thing.start cube' --do 'thing.start weather' --do 'thing.start sample' >"$out/log" 2>&1 ||
      { echo "targets: $views$drawing failed:"; tail -5 "$out/log"; failed=1; }
  done
  for views in 01 012; do
    for n in 0 1 2; do
      case $views in *"$n"*) ;; *) continue ;; esac
      # frame 7 follows a target dropped and made again: the view drawn alone has none dropped, so it is its own
      for f in 0 1 2 3 4 5 6 7; do
        cmp -s "$dir/$n$drawing/v$n-f$f.png" "$dir/$views$drawing/v$n-f$f.png" || { echo "targets: $views$drawing: view $n frame $f differs"; failed=1; }
      done
    done
  done
done
[ "$failed" = 0 ] && echo "targets: ok ($(find "$dir" -name '*.png' | wc -l) pictures)"
exit "$failed"
