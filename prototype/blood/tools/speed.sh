#!/usr/bin/env bash
# The same test of the Rust (../values) and the Blood desk, about six minutes: builds them, then
# tools/speed.py measures. Three programs: the Rust, the first port (the like-for-like one, rebuilt from its
# commit), and the Blood desk as it is now. Results in build/speed/<time>/.
# SPEED_QUICK=1: a few frames, to try the script. SPEED_ROUNDS=1: half the frames, half the time.
set -euo pipefail
cd "$(dirname "$0")/.."
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY
(cd ../values && nice cargo build --release --quiet)
tools/build.sh >/dev/null
# the first port, for the like-for-like column; kept outside the package, which may hold no other
share=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}
first=f6e8365
if [ ! -x "$share/first-$first/desk" ]; then
  rm -rf "${share:?}/first-$first"
  mkdir -p "$share/first-$first"
  (cd ../.. && git archive "$first" prototype/blood) | tar -x -C "$share/first-$first" --strip-components=2
  cp -R vendor "$share/first-$first/"
  (cd "$share/first-$first" && nice "$share/blood/blood" build desk.app.main -o desk >/dev/null)
  rm -rf "$share/first-$first/vendor"
fi
export SPEED_FIRST="$share/first-$first/desk"
exec timeout 900 python3 -I tools/speed.py "$@"
