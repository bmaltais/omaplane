#!/usr/bin/env bash
# The app Characters (apps/characters) in a hidden sway: a search finds a sign, which is chosen and copied (read back
# from the hidden session's clipboard), made a favourite, and after the app is closed and opened again, and after the
# desk is started again, it is among the recently used. By day and by night. Without a look it runs Glass and Skylight.
#   tools/characters-app.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out characters-app)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  tools/pack-app.sh ../apps/characters "$out" >/dev/null || exit 1
  failed=0
  for look in ${2:-glass sky}; do nice tools/headless.sh timeout 90 "$PWD/tools/characters-app.sh" "$out" "$look" || failed=1; done
  exit "$failed"
fi
out=$1
name=${2:-glass}
case $name in
  sky) look=Skylight ;;
  plain) look=Moulded ;;
  *) look=Glass ;;
esac
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache XDG_CONFIG_HOME=$S/home/.config XDG_STATE_HOME=$S/home/.state
[ -d "$S" ] && [ "${XDG_RUNTIME_DIR:-}" = "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "characters-app: not a scratch home"; exit 9; }
mkdir -p "$HOME/Applications" "$XDG_CONFIG_HOME"
cp "$out/Characters.omaplane" "$HOME/Applications/"
log=$out/$name.log
desk=
start() {
  build/desk --stats --app-wait 2 --preset "$look" --agents all --do 'app.close console' >>"$log" 2>&1 &
  desk=$!
  for _ in $(seq 100); do [ -S "$S/omaplane-agents/$desk.sock" ] && break; sleep 0.1; done
  hand settled 8000
  sleep 2
}
stop() {
  [ -z "$desk" ] || { kill "$desk" 2>/dev/null; wait "$desk" 2>/dev/null; }
  desk=
  tools/end-shells.sh >/dev/null 2>&1
}
trap stop EXIT
failed=0
fail() { echo "characters-app: FAILED ($name): $*"; failed=1; }
hand() { timeout 20 build/desk "$@" >>"$out/$name-act.log" 2>&1 || fail "$*"; }
settle() { hand settled; sleep 0.5; }
act() { hand "do" "$1"; settle; }
# what `see` tells of the app's window
seen() { timeout 20 build/desk see window Characters 2>&1; }
says() { local i; for i in $(seq 50); do seen | grep -qF -- "$1" && return; sleep 0.1; done; fail "no \"$1\" in the window"; seen | head -40; }
shot() { grim "$out/$name-$1.png" || fail "no picture $1"; }
clipboard() { timeout 5 wl-paste -n 2>/dev/null; }

: >"$log"
start
act 'omaplane.app file=Characters'
says '"←"'
shot opened
seen >"$out/$name-see.txt"
# the search field has the keys: a search, the next sign and back, and Enter copies
hand type 'euro'
settle
says '"€"'
shot search
hand key Enter
settle
got=$(clipboard)
[ "$got" = "€" ] || fail "the clipboard holds \"$got\", not €"
# a sign pressed twice is copied; one chosen by a press is copied by Ctrl+C
hand press '₠'
hand press '₠'
settle
got=$(clipboard)
[ "$got" = "₠" ] || fail "after two presses the clipboard holds \"$got\", not ₠"
hand press '€'
hand key Ctrl+C
settle
got=$(clipboard)
[ "$got" = "€" ] || fail "after Ctrl+C the clipboard holds \"$got\", not €"
hand key Ctrl+D
settle
says '★ Favourite'
act 'night on=true'
sleep 1
shot night-search
act 'night on=false'

# closed and opened again, and then after the desk starts anew: the sign copied is among the recently used
recent() {
  hand press 'Recently used'
  settle
  says '"€"'
}
act 'app.close Characters'
act 'omaplane.app file=Characters'
recent
stop
start
seen | grep -q 'Recently used' || act 'omaplane.app file=Characters'
recent
shot recent
act 'night on=true'
sleep 1
shot night-recent
hand press 'Symbols'
settle
sleep 1
shot night-symbols
act 'night on=false'
shot symbols
grep -h 'stopped:\|panicked' "$log" && fail "see $log"
echo "characters-app: $name $([ "$failed" = 0 ] && echo ok || echo FAILED)"
exit "$failed"
