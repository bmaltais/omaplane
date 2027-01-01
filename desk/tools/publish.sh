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
rsync -a --delete ../looks/sets ../looks/materials ../looks/colours ../looks/bars ../looks/settings ../looks/wallpapers ../looks/icons ../looks/fonts ../looks/wash*.toml "$to/looks/"
rsync -a --delete hypr/ "$to/hypr/"
rsync -a build/desk "$to/blood/omaplane"
rsync -a build/omarchy-menu.js "$to/blood/"
rsync -a --delete build/omarchy-ask/ "$to/blood/omarchy-ask/"
echo "$(hostname):$to" >"$to/from"
# last: it is what the others compare
git log -1 --format='%h of %cd' --date=format:'%Y-%m-%d %H:%M' >"$to/version"
echo "published $(cat "$to/version") in $to"
