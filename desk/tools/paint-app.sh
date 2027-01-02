#!/usr/bin/env bash
# The app Paint (apps/paint) in a hidden sway: a brush stroke drawn with the pointer, undone and done again, a box
# filled by the bucket with a colour of the palette, text typed, the second colour, the eraser, zoom, new pictures of
# other sizes up to the largest; the times from the pointer to the picture. The picture saved as PNG in the omaplane
# chooser, opened again with the same pixels, asked about before it is lost, and a PNG too large refused. Without a look it runs Glass and Skylight, and takes a picture in plain.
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
D=$HOME/Documents
mkdir -p "$HOME/Applications" "$D" "$XDG_CONFIG_HOME"
# a PNG wider than a picture may be
python3 -I -c 'import struct,sys,zlib
def chunk(k, d): return struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
def png(file, w, h, row): open(file, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress((b"\0" + row) * h)) + chunk(b"IEND", b""))
png(sys.argv[1], 3000, 10, b"\0" * 9000)
png(sys.argv[2], 300, 200, b"\0\0\xff" * 300)' "$D/wide.png" "$D/blue.png"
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
tap() { local x y; read -r x y <<<"$(part "$1")"; [ -n "${x:-}" ] || { fail "no part $1"; return; }; point "to $x $y"; point down; point up; settle; }
# in Glass the colours, widths and shapes lie behind a key of the title row each: it is pressed first
behind() { [ -n "$(part "$1")" ] && return; case $1 in k* | now?) tap ink ;; w?) tap width ;; line | rect | oval | arrow) tap shape ;; esac; }
# and a new picture and clearing are the menu's and the keys' alone
click() {
  case $name:$1 in
    glass:new) ctrl n ;;
    glass:clear) act 'app.menu_row id=clear' ;;
    *) behind "$1"; tap "$1" ;;
  esac
}
drag() { point "to $1 $2"; point down; for i in 1 2 3 4 5 6 7 8; do point "to $(($1 + ($3 - $1) * i / 8)) $(($2 + ($4 - $2) * i / 8))"; done; point up; settle; }
shot() { grim "$out/$name-$1.png" || fail "no picture $1"; }
# the colour of one pixel of the screen, as rrggbb
pixel() { grim -g "$1,$2 1x1" -t ppm - | tail -c 3 | od -An -tx1 | tr -d ' \n'; }
is() { local got; got=$(pixel "$1" "$2"); [ "$got" = "$3" ] || fail "$4: $got at $1,$2, not $3"; }
ctrl() { wtype -M ctrl -k "$1" -m ctrl; settle; }
# whether the app's window, or the chooser (`files`), shows what matches, within a few seconds
says() { local i; for i in $(seq 60); do last "${3:-bundles}" | grep -qE "$2" && return; sleep 0.1; done; fail "$1: no /$2/ in $(last "${3:-bundles}" | cut -c1-500)"; }
there() { local i; for i in $(seq 60); do [ -s "$1" ] && return; sleep 0.1; done; fail "no file $1"; }
# a press in the chooser; twice on a file opens it
chooser() { local x y; says "the chooser has $1" "\[$1 " files; read -r x y <<<"$(last files | NAME="$1" python3 -I -c 'import os,re,sys
m=re.findall(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); print(*m[-1]) if m else print("")')"
  [ -n "${x:-}" ] || return; point "to $x $y"; point down; point up; [ "${2:-}" != twice ] || { point down; point up; }; sleep 0.8; settle; }
# a question about what is not saved, if one is up, is answered with "Don't Save"
discard() { sleep 0.3; if last bundles | grep -q '\[p~~no '; then click '~no'; fi; }
# a new picture of one of the sizes offered
anew() { click new; click "$1"; discard; }
# typing the name in the chooser that asks where
save_as() { says "the chooser asks where" '\[ch-ok ' files; wtype "$1"; sleep 0.5; wtype -k Return; sleep 0.8; settle; }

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

# saved as PNG, a new picture, and opened again: the same pixels, and saved again the same file
ctrl s
save_as pic
there "$D/pic.png"
head -c 4 "$D/pic.png" | grep -q PNG || fail "not a PNG"
anew s1
read -r cx cy <<<"$(part canvas)"
is $((cx - 90)) $((cy + 150)) ffffff "a new picture is white"
ctrl o
shot open
chooser file:pic.png twice
says "opened at its size" 'canvas 800x560'
sleep 1
read -r cx cy <<<"$(part canvas)"
is $((cx - 90)) $((cy + 150)) ed1c24 "the fill is there again"
shot reopened
wtype -M ctrl -M shift -k s -m shift -m ctrl; settle
save_as again
there "$D/again.png"
cmp -s "$D/pic.png" "$D/again.png" && echo "  the pixels are the same: saved again, byte for byte" || fail "the picture opened is not the one saved"

# a well of paint has its colour exactly: white, black, and a pure blue picked from a picture
for w in k8:ffffff k0:000000; do behind "${w%:*}"; read -r wx wy <<<"$(part "${w%:*}")"; point "to 5 500"; is "$wx" "$wy" "${w#*:}" "the well ${w%:*}"; done
ctrl o
chooser file:blue.png twice
says "the blue picture" 'canvas 300x200'
sleep 1
click pick
read -r cx cy <<<"$(part canvas)"
point "to $cx $cy"; point down; point up; settle
behind now1; read -r wx wy <<<"$(part now1)"; point "to 5 500"; is "$wx" "$wy" 0000ff "pure blue"
click k0
ctrl o
chooser file:pic.png twice
says "the saved one again" 'canvas 800x560'
sleep 1
read -r cx cy <<<"$(part canvas)"

# what is not saved is asked about: New, opening another, and closing the window
click pencil
drag $((cx - 60)) $((cy - 30)) $((cx + 60)) $((cy - 30))
click new; click s0
says "New asks about what is not saved" '\[p~~no '
shot ask
wtype -k Escape; settle
says "Cancel keeps the picture" 'canvas 800x560'
ctrl w
says "closing asks" '\[p~~no '
wtype -k Escape; settle
ctrl o
says "opening asks" '\[p~~no '
click '~yes'
says "Save, then the chooser of Open" '\[file:wide.png ' files
cmp -s "$D/pic.png" "$D/again.png" && fail "Save on the way did not write" || echo "  saved on the way to opening"

# a PNG too large is refused in plain words, and the picture stays
chooser file:wide.png twice
sleep 1
says "the picture stays" 'canvas 800x560'
shot refused
cp "$D/again.png" "$D/kept.png"
ctrl s
sleep 1
cmp -s "$D/again.png" "$D/kept.png" || fail "a save after the refusal changed the file of before"
[ "$(stat -c %s "$D/wide.png")" -lt 1000 ] || fail "a save after the refusal wrote over the PNG that was refused"
anew s1
read -r cx cy <<<"$(part canvas)"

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
anew s1
read -r cx cy <<<"$(part canvas)"
behind k6; read -r wx wy <<<"$(part k6)"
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
discard
last bundles | grep -q 'canvas 1920x1200' || fail "no picture of 1920 by 1200: $(last bundles | grep -o 'canvas [0-9x]*')"
# large and small by turns: an app's memory never shrinks, so what is let go must be used again
for _ in 1 2 3 4; do
  anew s2
  anew s3
done
read -r cx cy <<<"$(part canvas)"
click k0
click brush
drag $((cx - 100)) $((cy - 50)) $((cx + 100)) $((cy + 50))
is "$cx" "$cy" 000000 "a stroke on a large picture after many new ones"

# the largest picture there is: filled, cleared and back, which asks the most of the app's memory and time
anew s3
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
# the largest of all, drawn on, saved and opened again: the app's memory holds it
anew s3
click new; click new-w
for _ in 1 2 3 4; do wtype -k BackSpace; done; wtype '1920'; sleep 0.3; settle
click new-h
for _ in 1 2 3 4; do wtype -k BackSpace; done; wtype '1200'; sleep 0.3; settle
click create; discard
says "the largest picture" 'canvas 1920x1200'
read -r cx cy <<<"$(part canvas)"
click k14; click bucket
point "to $cx $cy"; point down; point up; settle
click clear; click undo
ctrl s
save_as large
there "$D/large.png"
anew s1
ctrl o
chooser file:large.png twice
says "the largest opened" 'canvas 1920x1200'
sleep 1
read -r cx cy <<<"$(part canvas)"
is "$cx" "$cy" 3f48cc "the largest picture, opened again"

# a picture with no file, closed: Save asks where, offers Picture.png, then the window goes
anew s0
read -r cx cy <<<"$(part canvas)"
click k0; click brush
drag $((cx - 60)) "$cy" $((cx + 60)) "$cy"
ctrl w
says "closing asks" '\[p~~yes '
click '~yes'
says "where to" '\[ch-ok ' files
wtype -k Return; sleep 1; settle
there "$D/Picture.png"
says "closed" '^bundles: apps <Paint>$'
grep -m5 'stopped\|not kept' "$log" && fail "the app stopped"
grep -m3 -i 'panic\|assert' "$log" && fail "the desk failed"
[ "$failed" = 0 ] && echo "paint-app: ok ($name) -> $out"
exit "$failed"
