#!/usr/bin/env bash
# Files dragged over a screen's edge, in a hidden sway with two screens side by side: onto the bare ground of the
# other screen and of the first, with a `user-dirs.dirs` that names the home itself, as Omarchy's does, and no
# ~/Desktop yet. The picture at the pointer is on the screen it is over. About 20 s.
#   tools/files-across.sh [OUT [glass|sky]]
# shellcheck disable=SC2329  # `stop` is run by the trap
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out files-across)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  tools/pack-app.sh ../apps/calculator "$out" >/dev/null || exit 1
  [ -x build/omaplane-runner ] || ../runner/build.sh build/omaplane-runner || exit 1
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 90 "$PWD/tools/files-across.sh" "$out" "${2:-glass}"
fi
out=$1
name=${2:-glass}
if [ "$name" = sky ]; then look=Skylight; else look=Glass; fi
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache XDG_CONFIG_HOME=$S/home/.config
H=$HOME
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "files-across: not a scratch home"; exit 9; }
SWAYSOCK=$(find "$S" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK
mkdir -p "$H/Documents" "$XDG_CONFIG_HOME"
# shellcheck disable=SC2016  # $HOME is that file's own word
printf 'XDG_DESKTOP_DIR="$HOME/"\n' >"$XDG_CONFIG_HOME/user-dirs.dirs"
for n in one two three; do echo "$n" >"$H/Documents/$n.txt"; done
: >"$S/mounts"
swaymsg -q create_output && swaymsg -q output "*" resolution 1920x1080 || { echo "files-across: FAILED: no second screen"; exit 1; }
sleep 1
mkfifo "$S/p.fifo"
"$out/pointer" <"$S/p.fifo" &
ptr=$!
exec 3>"$S/p.fifo"
now=$out/$name.log
OMAPLANE_FILES_MOUNTS=$S/mounts build/desk --demo-sound --stats --screens all --preset "$look" --do 'app.close console' --do "files.open $H/Documents" >"$now" 2>&1 &
desk=$!
stop() {
  kill "$desk" 2>/dev/null
  wait "$desk" 2>/dev/null
  kill "$ptr" 2>/dev/null
}
trap stop EXIT
failed=0
fail() { echo "files-across: FAILED: $*"; failed=1; }
# the pointer's range is both screens: a place of screen $1
point() { echo "$*" >&3; sleep 0.1; }
over() { point "to $(((1920 * ($1 - 1) + $2) / 2)) $3"; }
# (each screen says where the window lies for it: the one it is on says no place left of its edge)
files() { grep -aE '^([0-9]+\.)?files:' "$now" | grep -a "file:$1" | grep -av ' at -' | tail -1; }
waits() { for _ in $(seq 100); do [ -n "$(files "$1")" ] && return; sleep 0.1; done; fail "no window with $1"; }
at() { files "$1" | NAME="file:$1" python3 -I -c 'import os,re,sys; m=re.search(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); print(m.group(1), m.group(2)) if m else print("")'; }
drop() { # file, screen, x, y, picture
  local x y on
  for _ in $(seq 80); do read -r x y <<<"$(at "$1")"; [ -n "${x:-}" ] && break; sleep 0.1; done
  [ -n "${x:-}" ] || { fail "no $1 in sight: $(grep -a 'files:' "$now" | tail -1 | cut -c1-300)"; return; }
  on=${from:-1}
  over "$on" "$x" "$y"; point down; over "$on" $((x + 20)) $((y + 20)); over "$2" "$3" "$4"; over "$2" $(($3 + 6)) "$4"; sleep 0.5
  grim "$out/$name-$5.png"
  point up
  if [ "${goes:-}" = away ]; then
    sleep 1
    if [ -e "$H/Documents/$1" ]; then echo "  ok: $5"; else fail "$5: $1 was moved"; fi
    return
  fi
  for _ in $(seq 40); do [ -e "${goes:-$H/Desktop}/$1" ] && { echo "  ok: $5"; return; }; sleep 0.1; done
  fail "$5: no $1 in ${goes:-the desktop folder}"
}
sleep 3
# the window's screen is the one whose press chooses the file
waits one.txt
read -r x y <<<"$(at one.txt)"
for from in 1 2; do
  over "$from" "${x:-0}" "${y:-0}"; point down; point up; sleep 0.5
  files one.txt | grep -q 'picked 1 ' && break
done
echo "  the window is on screen $from"
other=$((3 - from))
drop one.txt "$other" 1400 900 "onto the other screen's ground"
drop two.txt "$from" 1700 960 "onto its own screen's ground"
if [ "$name" = glass ]; then
  # (the dock's middle key is no place for a file, its last one is the Trash)
  : >"$H/Documents/four.txt"; sleep 1
  goes=away drop three.txt "$from" 972 1032 "the dock refuses it"
  goes=$XDG_DATA_HOME/Trash/files drop four.txt "$from" 1044 1032 "the dock's Trash takes it"
fi
over "$other" 900 500; sleep 0.5; grim "$out/$name-after.png"
# an app dragged out of Applications stays there: a link to it is made, and Open in its menu opens the app
app=Calculator.omaplane
kill "$desk"; wait "$desk" 2>/dev/null
mkdir -p "$H/Applications" && cp "$out/$app" "$H/Applications/$app"
now=$out/$name-app.log
OMAPLANE_FILES_MOUNTS=$S/mounts build/desk --demo-sound --stats --screens all --preset "$look" --do 'app.close console' --do "files.open $H/Applications" >"$now" 2>&1 &
desk=$!
sleep 3
waits "$app"
read -r x y <<<"$(at "$app")"
for from in 1 2; do
  over "$from" "${x:-0}" "${y:-0}"; point down; point up; sleep 0.5
  files "$app" | grep -q 'picked 1 ' && break
done
drop "$app" 1 1400 900 "an app on the first screen's ground"
if [ -L "$H/Desktop/$app" ] && [ -f "$H/Applications/$app" ] && [ ! -L "$H/Applications/$app" ]; then echo "  ok: the app stays, a link is made"; else fail "no link, or the app is gone: $(ls -l "$H/Desktop" "$H/Applications" | xargs)"; fi
sleep 1; over 1 1900 700; grim "$out/$name-link.png"
read -r x y <<<"$(grep -aE '^([0-9]+\.)?desktop:' "$now" | tail -1 | sed -n 's/.*\[Calculator[^]]* \([0-9]*\),\([0-9]*\)\].*/\1 \2/p')"
over 1 "${x:-0}" "${y:-0}"; point rdown; point rup; sleep 0.8
grim "$out/$name-open.png"
read -r x y <<<"$(grep -aE '^([0-9]+\.)?menu:' "$now" | tail -1 | sed -n 's/.*\[row Open \([0-9]*\),\([0-9]*\)\].*/\1 \2/p')"
over 1 "${x:-0}" "${y:-0}"; point down; point up
for _ in $(seq 60); do grep -aE '^([0-9]+\.)?bundles:' "$now" | tail -1 | grep -q '{' && break; sleep 0.1; done
sleep 1; grim "$out/$name-opened.png"
if grep -aE '^([0-9]+\.)?bundles:' "$now" | tail -1 | grep -q '{'; then echo "  ok: Open in its menu opens the app"; else fail "Open in the menu: $(grep -aE 'bundles:|menu:' "$now" | tail -2 | cut -c1-400)"; fi
[ "$failed" = 0 ] && echo "files-across: ok"
exit "$failed"
