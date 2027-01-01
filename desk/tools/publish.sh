#!/usr/bin/env bash
# Offers this folder's built desk to other computers: they fetch it with tools/laptop/update.sh. Run it after
# the checks have passed.
#   tools/publish.sh
set -euo pipefail
cd "$(dirname "$0")/.."
to=${OMAPLANE_LATEST:-$HOME/.local/share/omaplane-latest}
[ -z "$(git status --porcelain -- .. )" ] || { echo "publish: there are uncommitted changes"; exit 1; }
tools/build.sh
mkdir -p "$to/blood" "$to/looks" "$to/hypr"
rsync -a tools/laptop/ "$to/"
# every folder of the looks, so that a new one is not forgotten
looks=(../looks/*/)
rsync -a --delete "${looks[@]%/}" ../looks/wash*.toml "$to/looks/"
rsync -a --delete hypr/ "$to/hypr/"
rsync -a build/desk "$to/blood/omaplane"
rsync -a build/omaplane-terminal "$to/blood/"
rsync -a build/omarchy-menu.js build/a11y.py "$to/blood/"
[ ! -f build/omaplane-runner ] || rsync -a build/omaplane-runner ../runner/LICENSE-wasmtime "$to/blood/"
# the reader of PDFs, with the notices of its engine
rsync -a build/omaplane-pdf "$to/blood/"
mkdir -p "$to/blood/sanguina"
rsync -a ../pdf/LICENSE ../pdf/THIRD-PARTY-NOTICES.md "$to/blood/sanguina/"
rsync -a --delete build/omarchy-ask/ "$to/blood/omarchy-ask/"
echo "$(hostname):$to" >"$to/from"
# last: it is what the others compare
git log -1 --format='%h of %cd' --date=format:'%Y-%m-%d %H:%M' >"$to/version"
echo "published $(cat "$to/version") in $to"
