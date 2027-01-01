#!/usr/bin/env bash
# The app Paint (apps/paint) in a hidden sway: a brush stroke drawn with the pointer, undone and done again, a box
# filled by the bucket with a colour of the palette, text typed, the second colour, the eraser, zoom, new pictures of
# other sizes up to the largest; the times from the pointer to the picture. Without a look it runs Glass and Skylight, and takes a picture in plain.
#   tools/paint-app.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
# shellcheck disable=SC2015
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out paint-app)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  tools/pack-app.sh ../apps/paint "$out" >/dev/null || exit 1
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  failed=0
  for look in ${2:-glass sky plain}; do nice tools/headless.sh timeout 200 "$PWD/tools/paint-app.sh" "$out" "$look" || failed=1; done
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
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "paint-app: not a scratch home"; exit 9; }
mkdir -p "$HOME/Applications" "$XDG_CONFIG_HOME"
cp "$out/Paint.omaplane" "$HOME/Applications/"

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
fail() { echo "paint-app: FAILED ($name): $*"; failed=1; }
act() { timeout 20 build/desk "do" "$1" >>"$out/act.log" 2>&1 || fail "do $1"; timeout 20 build/desk settled >>"$out/act.log" 2>&1; }
point() { echo "$*" >&3; sleep 0.05; }
last() { grep "^$1:" "$log" | tail -1; }
settle() { timeout 20 build/desk settled >>"$out/act.log" 2>&1; sleep 0.6; }
# the middle of a part of the app's window, as `x y` on the screen
part() { last bundles | NAME="$1" python3 -I -c 'import os,re,sys
m=re.findall(r"\[p~"+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); print(*m[-1]) if m else print("")'; }
click() { local x y; read -r x y <<<"$(part "$1")"; [ -n "${x:-}" ] || { fail "no part $1"; return; }; point "to $x $y"; point down; point up; settle; }
drag() { point "to $1 $2"; point down; for i in 1 2 3 4 5 6 7 8; do point "to $(($1 + ($3 - $1) * i / 8)) $(($2 + ($4 - $2) * i / 8))"; done; point up; settle; }
shot() { grim "$out/$name-$1.png" || fail "no picture $1"; }
# the colour of one pixel of the screen, as rrggbb
pixel() { grim -g "$1,$2 1x1" -t ppm - | tail -c 3 | od -An -tx1 | tr -d ' \n'; }
is() { local got; got=$(pixel "$1" "$2"); [ "$got" = "$3" ] || fail "$4: $got at $1,$2, not $3"; }

for _ in $(seq 200); do last bundles | grep -q '<Paint>\|bundles:' && break; sleep 0.1; done
sleep 3
act 'omaplane.app file=Paint'
sleep 1
for _ in $(seq 60); do read -r cx cy <<<"$(part canvas)"; [ -n "${cx:-}" ] && break; sleep 0.1; done
[ -n "${cx:-}" ] || { fail "no canvas part: $(last bundles | cut -c1-600)"; grep -m5 'desk:\|stopped' "$log"; exit 1; }
settle
echo "canvas part's middle at $cx,$cy; $(last bundles | grep -o 'canvas [0-9x]* zoom [0-9.]*')"
shot opened

# the brush, drawn with the pointer; Ctrl+Z and Ctrl+Shift+Z
is "$cx" "$cy" ffffff "the paper"
drag $((cx - 120)) "$cy" $((cx + 120)) "$cy"
is "$cx" "$cy" 000000 "a brush stroke"
wtype -M ctrl -k z -m ctrl; settle
is "$cx" "$cy" ffffff "undone"
wtype -M ctrl -M shift -k z -m shift -m ctrl; settle
is "$cx" "$cy" 000000 "done again"

# a box, and the bucket fills it with the palette's red
click rect
drag $((cx - 150)) $((cy + 40)) $((cx - 30)) $((cy + 130))
click k3
click bucket
point "to $((cx - 90)) $((cy + 85))"; point down; point up; settle
is $((cx - 90)) $((cy + 85)) ed1c24 "a filled box"

# an oval, an arrow, the pencil, text, then what is chosen moves
click oval
drag $((cx + 30)) $((cy + 40)) $((cx + 170)) $((cy + 130))
click arrow
drag $((cx - 170)) $((cy - 40)) $((cx - 40)) $((cy - 120))
click pencil
drag $((cx + 20)) $((cy - 40)) $((cx + 170)) $((cy - 70))
click k14
click w4
click text
point "to $((cx - 10)) $((cy - 110))"; point down; point up; settle
wtype 'Hello, paint'; sleep 0.5; shot typing
wtype -k Return; settle
click select
drag $((cx - 90)) $((cy + 85)) $((cx - 90)) $((cy + 115))
is $((cx - 90)) $((cy + 150)) ed1c24 "the fill moved"
shot drawn

# a long brush stroke, timed: from the pointer to the picture
click brush
click w1
before=$(grep -c '^canvas: ' "$log")
point "to $((cx - 150)) $((cy - 20))"; point down
for i in 0 1 2 3; do echo "sweep $((cx - 150)) $((cy - 20 + i * 6)) 300" >&3; done
sleep 5
point up; settle
grep '^canvas: ' "$log" | tail -n +$((before + 1)) | awk '{print $2}' | sort -n >"$out/$name-times.txt"
n=$(wc -l <"$out/$name-times.txt")
[ "$n" -gt 0 ] && echo "$n pictures while drawing; pointer to picture us: median $(sed -n "$(((n + 1) / 2))p" "$out/$name-times.txt"), 95% $(sed -n "$(((n * 95 + 99) / 100))p" "$out/$name-times.txt"), most $(tail -1 "$out/$name-times.txt")" || fail "no times"

# the second colour: the right button on a well takes it, and a right drag draws with it; the eraser takes it off
click new
click s1
read -r cx cy <<<"$(part canvas)"
read -r wx wy <<<"$(part k6)"
point "to $wx $wy"; echo rdown >&3; sleep 0.05; echo rup >&3; settle
click brush
point "to $((cx - 100)) $cy"; echo rdown >&3; sleep 0.05; point "to $((cx + 100)) $cy"; echo rup >&3; settle
is "$cx" "$cy" 22b14c "the second colour"
click eraser
drag "$cx" $((cy - 40)) "$cx" $((cy + 40))
is "$cx" "$cy" ffffff "erased"

# zoom: twice as large, and back
click zoom-in
last bundles | grep -q 'zoom 2' || fail "no zoom"
shot zoomed
click zoom
last bundles | grep -q 'zoom 1' || fail "no return from the zoom"

# the card for a new picture, with a size typed: the largest the limits allow
click new
shot card
click new-w
for _ in 1 2 3 4; do wtype -k BackSpace; done; wtype '1920'; sleep 0.3; settle
click new-h
for _ in 1 2 3 4; do wtype -k BackSpace; done; wtype '1200'; sleep 0.3; settle
click create
last bundles | grep -q 'canvas 1920x1200' || fail "no picture of 1920 by 1200: $(last bundles | grep -o 'canvas [0-9x]*')"
# large and small by turns: an app's memory never shrinks, so what is let go must be used again
for _ in 1 2 3 4; do
  click new; click s2
  click new; click s3
done
read -r cx cy <<<"$(part canvas)"
click k0
click brush
drag $((cx - 100)) $((cy - 50)) $((cx + 100)) $((cy + 50))
is "$cx" "$cy" 000000 "a stroke on a large picture after many new ones"

# the largest picture there is: filled, cleared and back, which asks the most of the app's memory and time
click new
click s3
last bundles | grep -q 'canvas 1920x1080' || fail "no picture of 1920 by 1080: $(last bundles | grep -o 'canvas [0-9x]*')"
read -r cx cy <<<"$(part canvas)"
click k14
click bucket
point "to $cx $((cy + 100))"; point down; point up; settle
is "$cx" $((cy + 100)) 3f48cc "the large picture filled"
click clear
is "$cx" $((cy + 100)) ffffff "cleared"
click undo
is "$cx" $((cy + 100)) 3f48cc "the clear undone"
shot large
grep -m5 'stopped\|not kept' "$log" && fail "the app stopped"
grep -m3 -i 'panic\|assert' "$log" && fail "the desk failed"
[ "$failed" = 0 ] && echo "paint-app: ok ($name) -> $out"
exit "$failed"
