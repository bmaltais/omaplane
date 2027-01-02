#!/usr/bin/env bash
# An app with an interface of its own (apps/own-ui, drawn by Blood's `ui`) in a hidden sway: it is shown, its field
# is typed in and Enter adds the item, an item is pressed, Ctrl+V pastes, the window is resized and the desk goes
# to night. Times from the key to the picture and the desk's processor time at rest are said. Without a
# look it runs Glass and Skylight.
#   tools/own-ui-app.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
# shellcheck disable=SC2015
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out own-ui-app)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  tools/pack-app.sh ../apps/own-ui "$out" >/dev/null || exit 1
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  failed=0
  for look in ${2:-glass sky}; do nice tools/headless.sh timeout 90 "$PWD/tools/own-ui-app.sh" "$out" "$look" || failed=1; done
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
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "own-ui-app: not a scratch home"; exit 9; }
mkdir -p "$HOME/Applications" "$XDG_CONFIG_HOME"
cp "$out/Checklist.omaplane" "$HOME/Applications/"

mkfifo "$S/p.fifo"
"$out/pointer" <"$S/p.fifo" &
ptr=$!
exec 3>"$S/p.fifo"
log=$out/$name.log
build/desk --demo-sound --stats --times --app-wait 2 --preset "$look" --agents all --do 'app.close console' >"$log" 2>&1 &
desk=$!
stop() {
  kill "$desk" 2>/dev/null; wait "$desk" 2>/dev/null
  tools/end-shells.sh >/dev/null 2>&1
  kill "$ptr" 2>/dev/null
}
trap stop EXIT
failed=0
fail() { echo "own-ui-app: FAILED ($name): $*"; failed=1; }
act() { timeout 20 build/desk "do" "$1" >>"$out/act.log" 2>&1 || fail "do $1"; timeout 20 build/desk settled >>"$out/act.log" 2>&1; }
point() { echo "$*" >&3; sleep 0.05; }
last() { grep "^$1:" "$log" | tail -1; }
settle() { timeout 20 build/desk settled >>"$out/act.log" 2>&1; sleep 0.4; }
says() { local i; for i in $(seq 40); do last bundles | grep -qE "$2" && return; sleep 0.1; done; fail "$1: no /$2/ in $(last bundles | cut -c1-600)"; }
# where a word of the app lies on the screen, as `x y`: the part's middle, less half the view, plus the word's place
word() { last bundles | WORD="$1" python3 -I -c 'import os,re,sys
t=sys.stdin.read()
view=re.findall(r"view (\d+)x(\d+)", t); mid=re.findall(r"\[p~~ui (-?\d+),(-?\d+)\]", t)
at=re.findall(r"<"+re.escape(os.environ["WORD"])+r"@(-?\d+),(-?\d+)>", t)
if view and mid and at: print(int(mid[-1][0])-int(view[-1][0])//2+int(at[0][0]), int(mid[-1][1])-int(view[-1][1])//2+int(at[0][1]))'; }
tap() { local x y; read -r x y <<<"$(word "$1")"; [ -n "${x:-}" ] || { fail "no word $1"; return; }; point "to $x $y"; point down; point up; settle; }
# the field says no word of its own: it lies left of the Add key
field() { local x y; read -r x y <<<"$(word Add)"; [ -n "${x:-}" ] || { fail "no Add key"; return; }; point "to $((x - 200)) $y"; point down; point up; settle; }
shot() { grim "$out/$name-$1.png" || fail "no picture $1"; }
ticks() { awk '{print $14 + $15}' "/proc/$desk/stat"; }

for _ in $(seq 100); do last bundles | grep -q 'bundles:' && break; sleep 0.1; done
sleep 2
act 'omaplane.app file=Checklist'
says "the app shows" '<Remove@'
settle
shot opened

# the field is pressed and typed in; Enter adds what it holds
field
wtype 'buy bread'; settle
says "what is typed shows" '<bread@'
shot typed
wtype -k Return; settle
says "Enter adds it" '3 left|<3@'
# an item is pressed: done
tap bread
says "pressed, it is marked" '<✓@'
# the clipboard, by Ctrl+V only
echo -n 'milk' | timeout 5 wl-copy >/dev/null 2>&1
field
wtype -M ctrl -k v -m ctrl; settle
says "pasted" '<milk@'
shot pressed

# resized: the app hears its new size
before=$(last bundles | grep -o 'view [0-9x]*' | tail -1)
act 'app.maximize'
says "resized" 'view ([5-9][0-9]{2}|1[0-9]{3})x'
[ "$before" != "$(last bundles | grep -o 'view [0-9x]*' | tail -1)" ] || fail "the size did not change: $before"
shot large

# the desk goes to night, and the app with it
act 'night'
settle; sleep 1
shot night

# at rest the desk does no work for it
settle; sleep 1
a=$(ticks); sleep 4; b=$(ticks)
echo "own-ui-app ($name): the desk's processor time in 4 s at rest: $((b - a)) hundredths of a second"
grep '^ownui:' "$log" | tail -8
grep -m3 ' stopped \|desk: app [^ ]*.s ' "$log" && fail "the desk complains"
[ "$failed" = 0 ] && echo "own-ui-app ($name): ok"
exit "$failed"
