#!/usr/bin/env bash
# A film played live (--movie --live) minds the Settings window as the desk does: the wallpapers' page, come to by a
# press in its side column, has its pictures. One hidden session with a made-up home. Needs tools/build.sh.
#   tools/film-live.sh
set -euo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
mkdir -p "$dir/home"
printf '0 look Glass\n0.2 settings appearance\n1.5 pointer set:page:wallpaper for 0.4\n2.2 click\n3.5 night off\n' >"$dir/page.film"
timeout 60 tools/headless.sh env "HOME=$dir/home" "XDG_CONFIG_HOME=$dir/config" "XDG_STATE_HOME=$dir/state" "XDG_CACHE_HOME=$dir/cache" \
  GSETTINGS_BACKEND=memory build/desk --stats --movie "$dir/page.film" --live >"$dir/desk.log" 2>&1 || true
if ! grep -q '\[set:wall:0 ' "$dir/desk.log"; then
  echo "FAIL: the wallpapers' page has no pictures" >&2
  grep '^system:' "$dir/desk.log" | tail -3 | cut -c1-300 >&2
  exit 1
fi
echo "ok: the wallpapers' page has its pictures"
