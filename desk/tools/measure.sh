#!/usr/bin/env bash
# The numbers to hold the desk against itself across a change of its insides (NOTES.md, "Numbers before the
# blocks"): the time of a picture on the processor and on the card, memory, the start, the binary and a clean
# build. Everyday and Movie, one view and three, at 1920x1080 in hidden sessions (tools/measure.py says the scene
# and the movement), each twice; and of a window dragged and of typing into one, 1 view and 3. About two and a
# half minutes. A table to the screen and to table.md in a fresh folder outside desk (fresh.sh), its path said.
# The card is the machine's own: whatever else uses it is in the numbers.
#   tools/measure.sh
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
tools/build.sh >/dev/null
out=$(fresh_out measure)
rm -rf "$out"
mkdir -p "$out/home/.local/state/omarchy/settings" "$out/cache/omaplane/weather" "$out/wx"
# a clean build: the shaders, and Blood with nothing kept
start=$(date +%s%N)
rm ../engine/src/spv.blood
../engine/tools/shaders.sh
"$blood" build desk.app.main -o "$out/desk-clean" --db "$out/db" >/dev/null
echo "$((($(date +%s%N) - start) / 1000000))" >"$out/clean-build-ms"
rm -rf "$out/db" "$out/desk-clean"
# the weather of a made-up place, without network
(cd ../apps/weather && "$blood" build programs.weather.main -o build/check --release >/dev/null)
../apps/weather/build/check files "$out/wx" ../apps/weather/testdata flat-summer >"$out/now"
cp "$out/wx/weather.json" "$out/home/.local/state/omarchy/settings/"
cp "$out"/wx/forecast_* "$out"/wx/heights_* "$out/cache/omaplane/weather/"
clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
for run in 1 2; do
  for drawing in Everyday Movie; do
    for views in 1 3; do
      timeout 45 tools/headless.sh python3 -I "$PWD/tools/measure.py" one "$out" "$run" "$drawing" "$views"
    done
  done
  for views in 1 3; do
    timeout 45 tools/headless.sh python3 -I "$PWD/tools/measure.py" hands "$out" "$run" "$views"
  done
done
python3 -I tools/measure.py table "$out" | tee "$out/table.md"
