#!/usr/bin/env bash
# Who draws a window's title bar: a bare GTK window none (the drawer's is the only one), an app with a header
# bar of its own keeps it. Run by check.sh, or alone.
#   tools/bars.sh [HOST] [PICTURES-DIR]     (default build/host, build/shots)
set -euo pipefail
cd "$(dirname "$0")/.."
bin=$(realpath "${1:-build/host}")
shots=$(realpath -m "${2:-build/shots}")
mkdir -p "$shots"
# shellcheck source-path=SCRIPTDIR source=env.sh
source tools/env.sh

fail() { echo "FAIL: $*"; cat "${work:?}/host.err"; exit 1; }

start_host "$bin"
n=0
# toolkit, kind, "bare" when the window has to be all content, else "kept"
window() {
  local win got top
  n=$((n + 1))
  # no wrapper between us and the app: $app is the app, and ending it ends all of it
  start_app "$1-$2.log" env GDK_BACKEND=wayland GSK_RENDERER=cairo GTK_A11Y=none GDK_DEBUG=no-portals WAYLAND_DEBUG=client \
    python3 -I tools/bars.py "$1" "$2"
  cmd wait 1 || { tail -5 "$work/$1-$2.log"; fail "GTK $1 $2 did not draw"; }
  cmd list
  win=$(grep -o 'win=[0-9]*' <<<"$reply" | tail -1 | cut -d= -f2)
  cmd shot "$win" "$shots/bars-$1-$2.png"
  got=${reply#ok }
  # near the top, clear of rounded corners and of a header bar's buttons
  top=$(magick "$shots/bars-$1-$2.png" -crop 1x1+100+6 -depth 8 txt:- | sed -n 's/^0,0: ([^)]*)  *#\([0-9A-F]\{6\}\).*/\1/p')
  if [ "$3" = bare ]; then
    [ "$top" = 00C060 ] || fail "GTK $1 $2 draws a bar of its own: $top at the top (${got% *})"
  else
    [ "$top" != 00C060 ] || fail "GTK $1 $2 lost its header bar (${got% *})"
  fi
  echo "ok GTK $1 $2: $([ "$3" = bare ] && echo "no bar of its own" || echo "its header bar stays") (${got% *})"
  kill "$app" 2>/dev/null || true
  wait "$app" 2>/dev/null || true
  for _ in $(seq 50); do
    cmd list
    [[ $reply == *"win="* ]] || break
    sleep 0.1
  done
}

window 4 bare bare
grep -q 'org_kde_kwin_server_decoration#[0-9]*\.request_mode(2)' "$work/4-bare.log" || fail "GTK 4 did not ask for the server's bar"
grep -q 'org_kde_kwin_server_decoration#[0-9]*\.mode(2)' "$work/4-bare.log" || fail "GTK 4 was not answered"
window 4 header kept
window 3 bare bare
window 3 header kept
window adw header kept
[ "$n" = 5 ]
