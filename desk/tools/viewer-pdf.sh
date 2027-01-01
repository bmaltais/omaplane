#!/usr/bin/env bash
# The viewer on made-up PDFs, in a hidden sway: opened, scrolled, a page gone to, zoomed and fitted, words found, text
# selected and copied, a long one, damaged ones, one with a password (with qpdf), no file changed; pictures by day.
#   tools/viewer-pdf.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out viewer-pdf)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 180 "$PWD/tools/viewer-pdf.sh" "$out" "${2:-glass}"
fi
out=$1
case ${2:-glass} in
  sky) look=Skylight ;;
  plain) look=Moulded ;;
  *) look=Glass ;;
esac
name=${2:-glass}
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache
H=$HOME
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "viewer-pdf: not a scratch home"; exit 9; }

P=$H/Documents
mkdir -p "$P"
python3 -I tools/made-pdf.py "$P" || exit 1
command -v qpdf >/dev/null && qpdf --encrypt --user-password=sesame --owner-password=owner --bits=256 -- "$P/report.pdf" "$P/locked.pdf"
magick -size 900x600 gradient:skyblue-navy "$P/picture.png"
sums() { find "$P" -type f -print0 | sort -z | xargs -0 sha256sum; }
sums >"$S/before"
printf '%s\n' '' >"$S/mounts"

mkfifo "$S/p.fifo"
"$out/pointer" <"$S/p.fifo" &
ptr=$!
exec 3>"$S/p.fifo"
desk=
stop() {
  [ -z "$desk" ] || { kill "$desk" 2>/dev/null; wait "$desk" 2>/dev/null; }
  tools/end-shells.sh >/dev/null 2>&1
  kill "$ptr" 2>/dev/null
}
trap stop EXIT
failed=0
fail() { echo "viewer-pdf: FAILED: $*"; failed=1; }
start() { # log, more arguments
  local log=$1
  shift
  OMAPLANE_FILES_MOUNTS=$S/mounts build/desk --demo-sound --stats --app-wait 2 --preset "$look" --do 'app.close console' "$@" >"$out/$log" 2>&1 &
  desk=$!
  now=$out/$log
}
ended() { kill "$desk"; wait "$desk" 2>/dev/null; desk=; }
point() { echo "$*" >&3; sleep 0.1; }
click() { point "to $1 $2"; point down; point up; sleep 0.2; }
key() { wtype -k "$1"; sleep 0.2; }
ctrl() { wtype -M ctrl -k "$1" -m ctrl; sleep 0.2; }
words() { wtype "$1"; sleep 0.3; }
last() { grep "^$1:" "$now" | tail -1; }
says() { # name, pattern, [which line]
  for _ in $(seq 80); do last "${3:-viewer}" | grep -qE "$2" && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: wanted /$2/, got $(last "${3:-viewer}" | cut -c1-500)"
}
at() { last "$2" | NAME="$1" python3 -I -c 'import os,re,sys; m=re.search(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); print(m.group(1), m.group(2)) if m else print("")'; }
where() { # part, line: x y into $x $y
  for _ in $(seq 30); do read -r x y <<<"$(at "$1" "$2")"; [ -n "${x:-}" ] && return 0; sleep 0.1; done
  fail "no part $1 in $(last "$2" | cut -c1-500)"
  return 1
}
field() { last viewer | sed -nE "s/.* $1 ([^ }]+).*/\\1/p"; }
shot() { sleep 0.6; grim "$out/$name-$1.png"; }

start desk.log --do "viewer.open $P/report.pdf"
says "a PDF opens, its first page drawn" ' ready pdf <report.pdf> page 1/12 .* fit 1 top 0 '
echo "  measured: $(last viewer | grep -oE 'first [0-9]+ draw [0-9]+')"
shot open
where view viewer || exit 1
vx=$x vy=$y
point "to $vx $vy"
point "wheel -3"
says "the wheel scrolls" ' ready pdf .* top [1-9][0-9]+ '
shot scrolled
key Next
says "Page Down goes further" ' ready pdf .* page [2-9]/12 '
key End
says "End: the last page" ' page 12/12 '
key Home
says "Home: the first" ' page 1/12 .* top 0 '
where page-box viewer && click "$x" "$y"
words 7
key Return
says "a page gone to by its number" ' ready pdf .* page 7/12 '
echo "  measured: $(last viewer | grep -oE 'draw [0-9]+') ms a page"
shot page7
was=$(field zoom)
ctrl plus
ctrl plus
says "Ctrl plus zooms in" ' ready pdf .* fit 0 '
[ "$(field zoom)" -gt "$was" ] || fail "no larger: $(field zoom) after $was"
shot zoomed
ctrl minus
ctrl 9
says "Ctrl+9 fits the width" " zoom $was .* fit 1 "
ctrl 1
says "Ctrl+1: 100 %" ' ready pdf .* zoom 133 .* fit 0 '
where view viewer && { point "to $vx $vy"; point "wheel -1"; }
ctrl 9
key Home
ctrl f
words aardvark
key Return
says "words found on every page" ' found 12 at 0 more 0 '
shot found
key Return
says "Enter: the next place" ' found 12 at 1 '
says "and its page comes" ' ready pdf .* page [12]/12 '
where find-previous viewer && click "$x" "$y"
says "the one before" ' found 12 at 0 '
key Escape
key Escape
says "Escape closes the box, then the finding" ' found 0 '
key Home
says "to the top" ' ready pdf .* top 0 '
# the page's corner, from the middle of the room, its size and the zoom (a page is 595 points across)
room=$(field room) z=$(field zoom)
px=$((vx - 595 * z / 200)) py=$((vy - ${room#*x} / 2 + 12))
sleep 0.5
# from the start of the first line of text, 118 points down, to the middle of the fourth
point "to $((px + 74 * z / 100)) $((py + 118 * z / 100))"; point down
point "to $((px + 140 * z / 100)) $((py + 135 * z / 100))"; point "to $((px + 200 * z / 100)) $((py + 166 * z / 100))"; point up
says "a drag selects lines" ' lines [1-9]'
shot selected
ctrl c
sleep 0.8
copied=$(timeout 3 wl-paste -n 2>/dev/null)
if [ "$(printf '%s\n' "$copied" | wc -l)" -ge 3 ] && printf %s "$copied" | grep -qE 'quick|fox|river|dog|lazy'; then echo "  ok: copied: $(printf %s "$copied" | head -c 60 | tr '\n' '|')…"; else fail "copied: <$(printf %s "$copied" | head -c 80)>"; fi
# two presses on the title's first word: the word
sleep 0.5
point "to $((px + 90 * z / 100)) $((py + 74 * z / 100))"; point down; point up; point down; point up
says "a double press selects a word" ' lines 1 '
ctrl c
sleep 0.8
copied=$(timeout 3 wl-paste -n 2>/dev/null)
if [ "$copied" = Made ]; then echo "  ok: the word copied"; else fail "the word: <$copied>"; fi
cpu() { awk '{print $14+$15}' "/proc/$1/stat"; }
sleep 2
reader=$(pgrep -f '^/app/omaplane-pdf /in.pdf' | head -1)
before=$(cpu "$desk") rbefore=$(cpu "$reader")
sleep 5
echo "  measured at rest, 5 s with a document open: desk $(($(cpu "$desk") - before)) ticks, reader $(($(cpu "$reader") - rbefore)) ticks (1 tick = 10 ms)"
# zoomed far in, a page's picture is large: the pages next to it must not be asked for over and over
for _ in 1 2 3 4 5 6 7 8; do wtype -M ctrl -k plus -m ctrl; done
sleep 3
says "zoomed far in" ' ready pdf .* fit 0 '
before=$(cpu "$desk") rbefore=$(cpu "$reader")
sleep 3
asked=$(($(cpu "$reader") - rbefore))
echo "  measured at rest, zoomed in, 3 s: desk $(($(cpu "$desk") - before)) ticks, reader $asked ticks"
[ "$asked" -le 2 ] || fail "the reader is busy at rest"
ctrl 9
ctrl w
says "Ctrl+W closes" '^viewer: *$'
sleep 0.5
if pgrep -f '^/app/omaplane-pdf /in.pdf' >/dev/null; then fail "its reader lives on"; else echo "  ok: and its reader ends"; fi
ended

start big.log --do "viewer.open $P/big.pdf"
says "600 pages" ' ready pdf <big.pdf> page 1/600 '
echo "  measured: $(last viewer | grep -oE 'first [0-9]+ draw [0-9]+')"
ctrl g
words 598
key Return
says "the far end" ' ready pdf .* page 598/600 '
echo "  measured: $(last viewer | grep -oE 'draw [0-9]+') ms a page"
ctrl f
words "number 5."
key Return
ctrl f
ended

for bad in head noise notpdf; do
  start "$bad.log" --do "viewer.open $P/$bad.pdf"
  says "$bad.pdf ends in a message" " failed pdf <$bad.pdf> .*why <This document is damaged"
  [ "$bad" != noise ] || shot damaged
  ended
done
start cut.log --do "viewer.open $P/cut.pdf"
says "one cut short shows what is left, or says so" " (ready|failed) pdf <cut.pdf> "
shot cut
ended

if [ -e "$P/locked.pdf" ]; then
  start locked.log --do "viewer.open $P/locked.pdf"
  says "a password is asked" ' locked pdf <locked.pdf> .*why <This document has a password>'
  shot locked
  words wrong
  key Return
  says "a wrong one" ' locked pdf .*why <That is not the password>'
  words sesame
  shot typed
  key Return
  says "the right one opens it" ' ready pdf <locked.pdf> page 1/12 '
  if grep -q sesame "$out"/*.log; then fail "the password is in a log"; else echo "  ok: the password is in no log"; fi
  ended
fi

# from the Files window: the menu's own row, and the person's default program for PDFs is left as it was
start files.log --do "files.open $P"
says "the folder is listed" ' ready view ' files
sleep 0.5
where "file:report.pdf" files && { point "to $x $y"; point rdown; point rup; }
shot menu
says "the menu has it" 'row Open in viewer ' menu
read -r x y <<<"$(last menu | sed -nE 's/.*\[row Open in viewer (-?[0-9]+),(-?[0-9]+)\].*/\1 \2/p')"
click "${x:-0}" "${y:-0}"
says "Open in viewer shows it" ' ready pdf <report.pdf> page 1/12 '
[ ! -e "$XDG_CONFIG_HOME/mimeapps.list" ] || fail "the default programs were written"
ended

# a reader that has been taken over: one that talks nonsense, one that never answers; the desk says so and goes on
T=$S/tree
mkdir -p "$T/desk/build"
cp build/desk "$T/desk/build/"
ln -s "$PWD/../looks" "$T/looks"
fake() { # what it does, what the window says
  printf '#!/usr/bin/sh\n%s\n' "$1" >"$T/desk/build/omaplane-pdf"
  chmod +x "$T/desk/build/omaplane-pdf"
  OMAPLANE_FILES_MOUNTS=$S/mounts "$T/desk/build/desk" --demo-sound --stats --app-wait 2 --preset "$look" --do 'app.close console' --do "viewer.open $P/report.pdf" >"$out/fake.log" 2>&1 &
  desk=$! now=$out/fake.log
}
fake 'echo "D 99999999"; exec sleep 60'
says "a reader that says too much is ended" ' failed pdf .*why <This document is damaged'
ended
fake 'printf "D 1\n\350\003\000\000\350\003\000\000"; read -r a; read -r b; echo "P 0 5000 5000"; exec sleep 60'
says "one that answers with a page too large" ' failed pdf .*why <This document is damaged: its reader gave up>'
ended
fake 'exec sleep 60'
sleep 12
says "one that never answers is waited for, the window saying so" ' loading pdf '
shot loading
sleep 10
says "and it is ended in time" ' failed pdf .*why <This document takes too long to read>'
shot hung
ended
fake 'exec sleep 60'
says "a window waiting on its reader" ' loading pdf '
sleep 1
key Escape
says "is closed at once: the desk is not held" '^viewer: *$'
ended

start picture.log --do "viewer.open $P/picture.png"
says "a picture as before" ' ready file <picture.png> .*page 900x600 '
shot picture
ended

sums >"$S/after"
cmp -s "$S/before" "$S/after" || fail "a file was changed"
grep -E 'panic|error:' "$out"/*.log | head -5
[ "$failed" = 0 ] && echo "viewer-pdf: ok ($name), pictures in $out"
exit "$failed"
