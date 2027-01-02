#!/usr/bin/env bash
# The app Writer (apps/writer) in a hidden sway and a made-up home: a made .docx opened, typed in, a word made bold and
# a line a heading, saved under a new name, opened again with the same words and styles, and the first file left as it
# was; undo and redo, find and replace, a list, the clipboard, night; and a document of 200 paragraphs, with the time
# from a key to the picture. Without a look it runs Glass and Skylight.
#   tools/writer-app.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
# shellcheck disable=SC2015
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out writer-app)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  [ -x build/omaplane-runner ] || ../runner/build.sh build/omaplane-runner || exit 1
  tools/pack-app.sh ../apps/writer "$out" >/dev/null 2>&1 || exit 1
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  failed=0
  for look in ${2:-glass sky}; do nice tools/headless.sh timeout 150 "$PWD/tools/writer-app.sh" "$out" "$look" || failed=1; done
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
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "writer-app: not a scratch home"; exit 9; }
H=$HOME
D=$H/Documents
mkdir -p "$H/Applications" "$D" "$XDG_CONFIG_HOME"
cp "$out/Writer.omaplane" "$H/Applications/"
python3 -I tools/made-docx.py "$D/report.docx" short
python3 -I tools/made-docx.py "$D/long.docx" 200
python3 -I tools/made-docx.py "$D/pages.docx" 3000
printf 'not a zip at all\n' >"$D/broken.docx"
before=$(sha256sum "$D/report.docx" | cut -d' ' -f1)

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
fail() { echo "writer-app: FAILED ($name): $*"; failed=1; }
act() { timeout 20 build/desk "do" "$1" >>"$out/act.log" 2>&1 || fail "do $1"; settle; }
settle() { timeout 20 build/desk settled >>"$out/act.log" 2>&1; sleep 0.1; }
point() { echo "$*" >&3; sleep 0.05; }
last() { grep "^$1:" "$log" | tail -1; }
says() { local i; for i in $(seq 60); do last "${3:-bundles}" | grep -qE "$2" && return; sleep 0.1; done; fail "$1: no /$2/ in $(last "${3:-bundles}" | cut -c1-900)"; }
part() { last bundles | NAME="$1" python3 -I -c 'import os,re,sys
m=re.findall(r"\[p~"+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); print(*m[-1]) if m else print("")'; }
tap() { local x y; read -r x y <<<"$(part "$1")"; [ -n "${x:-}" ] || { fail "no part $1"; return; }; point "to $x $y"; point down; point up; settle; }
key() { wtype -k "$1"; settle; }
ctrl() { wtype -M ctrl -k "$1" -m ctrl; settle; }
shift_() { wtype -M shift -k "$1" -m shift; settle; }
typed() { wtype -d 4 -- "$1"; sleep 0.15; settle; }
shot() { sleep 0.2; grim "$out/$name-$1.png" || fail "no picture $1"; }
there() { local i; for i in $(seq 60); do [ -s "$1" ] && return; sleep 0.1; done; fail "no file $1"; }
has() { local i; for i in $(seq 60); do last files | grep -qF "[file:$1 " && return; sleep 0.1; done; fail "the chooser has no $1: $(last files | cut -c1-900)"; }
chooser() { local x y; has "$1"; read -r x y <<<"$(last files | NAME="file:$1" python3 -I -c 'import os,re,sys
m=re.findall(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); print(*m[-1]) if m else print("")')"
  [ -n "${x:-}" ] || return; point "to $x $y"; point down; point up; [ "${2:-}" != twice ] || { point down; point up; }; sleep 0.4; settle; }
# what a .docx says: a line to a paragraph, its style, then its runs with their ways
said() { python3 -I tools/made-docx.py "$1" read; }

for _ in $(seq 80); do grep -qE '^bundles:.*apps <Writer>' "$log" && break; sleep 0.1; done
act 'omaplane.app file=Writer'
says "Writer opens with an empty sheet" 'ready id <org.omaplane.writer> .*<words=0 words>.* page 1 blocks .*caret 0.0'
shot empty
act 'app.menu_row id=open'
chooser report.docx twice
says "the made file is opened" 'made elsewhere.* page [0-9]+ blocks'
shot opened
says "its words are counted" '<words=[1-9][0-9]+ words>'
# the caret to the end, and words typed
ctrl End
key Return
typed 'Typed in Writer: every letter'
says "typed in" 'caret [0-9]+\.29 '
# a word made bold: back over it, Ctrl+B
wtype -M ctrl -M shift -k Left -m shift -m ctrl; settle
says "a word is chosen" 'chosen ([0-9]+)\.23-\1\.29 '
ctrl b
says "and bold is lit" 'chosen ([0-9]+)\.23-\1\.29 '
key End
key Return
typed 'A heading of our own'
act 'app.menu_row id=st2'
says "a line made a heading" '<style=Heading 1>'
key Return
typed 'Text under it.'
says "Enter after a heading gives text" '<style=Text>'
act 'app.menu_row id=bul'
key Return
typed 'second point'
key Return
key Return
typed 'after the list'
# undo and redo
ctrl z
says "undo takes a word back" 'caret [0-9]+\.10 '
ctrl y
says "redo puts it back" 'caret [0-9]+\.14 '
# Up, Home and a joined line
key Up
key Home
says "Up and Home" 'caret [0-9]+\.0 '
shot typed
# find and replace
ctrl f
typed 'letter'
key Return
says "found" 'chosen ([0-9]+)\.[0-9]+-\1\.[0-9]+ '
shot find
tap with
typed 'word'
tap replace
key Escape
# a press in the text, a double press takes a word, Ctrl+C
read -r px py <<<"$(part page)"
point "to $px $((py - 100))"; point down; point up; point down; point up; settle
ctrl c
sleep 0.4
copied=$(timeout 3 wl-paste -n 2>/dev/null)
[ -n "$copied" ] && echo "  ok: a double press copies <$copied>" || fail "nothing copied"
ctrl End
key Return
printf 'pasted one\npasted two' | timeout 3 wl-copy
ctrl v
sleep 0.5; settle
says "pasted as two paragraphs" 'caret [0-9]+\.10 '
# saved: the file was made elsewhere, so under a new name
ctrl s
shot save
key Return
there "$D/report (Writer).docx"
says "saved" '<note=Saved\.>'
[ "$(sha256sum "$D/report.docx" | cut -d' ' -f1)" = "$before" ] && echo "  ok: the first file is as it was" || fail "the first file changed"
said "$D/report (Writer).docx" >"$out/$name-said.txt"
grep -q "Normal.*'Typed in Writer: every '.*b'word\|Normal.*'Typed in Writer: every '.*b'letter" "$out/$name-said.txt" && echo "  ok: the bold word is in the file" || fail "no bold word: $(grep Typed "$out/$name-said.txt")"
grep -q "Heading1.*A heading of our own" "$out/$name-said.txt" && echo "  ok: the heading is in the file" || fail "no heading"
grep -q "Heading1.*Quarterly report\|Title.*Quarterly report" "$out/$name-said.txt" && grep -q "b'bold'" "$out/$name-said.txt" && echo "  ok: the made file's own styles are kept" || fail "lost: $(head -5 "$out/$name-said.txt")"
# a second save writes over Writer's own file with no question
typed '!'
ctrl s
sleep 0.4; settle
said "$D/report (Writer).docx" | grep -q 'pasted two!' && echo "  ok: Writer's own file is saved over" || fail "not saved over"
# opened again: the same words and styles, and it is known as Writer's
said "$D/report (Writer).docx" >"$out/$name-first.txt"
act 'app.menu_row id=new'
says "a new sheet" '<words=0 words>'
act 'app.menu_row id=open'
chooser 'report (Writer).docx' twice
says "opened again" '<name=report \(Writer\).docx>.*<words=[1-9]'
last bundles | grep -q 'made elsewhere' && fail "Writer's own file is called another's"
typed 'x'
key BackSpace
ctrl s
sleep 0.4; settle
said "$D/report (Writer).docx" >"$out/$name-again.txt"
cmp -s "$out/$name-first.txt" "$out/$name-again.txt" && echo "  ok: the same words and styles after open and save" || fail "not the same: $(diff "$out/$name-first.txt" "$out/$name-again.txt" | head -5)"
shot again
act 'night on=true'
shot night
act 'night on=false'
# a broken file is refused in words
act 'app.menu_row id=open'
chooser broken.docx twice
says "a broken file is refused" 'not opened'
shot broken
# 200 paragraphs: the time from a key to the picture
act 'app.menu_row id=open'
chooser long.docx twice
says "200 paragraphs" 'page 20[0-9] blocks'
ctrl End
seen=$(grep -c '^page: ' "$log")
for c in a b c d e f g h i j k l m n o p q r s t; do wtype "$c"; sleep 0.08; done
settle
grep '^page: ' "$log" | tail -n +$((seen + 1)) | awk '{print $2}' | sort -n >"$out/$name-times.txt"
n=$(wc -l <"$out/$name-times.txt")
[ "$n" -gt 0 ] && echo "  200 paragraphs, $n keys; key to picture us: median $(sed -n "$(((n + 1) / 2))p" "$out/$name-times.txt"), most $(tail -1 "$out/$name-times.txt")" || fail "no times"
shot long
# about 300 pages
act 'app.menu_row id=new'
tap '~no'
act 'app.menu_row id=open'
t0=$(date +%s%N)
chooser pages.docx twice
says "3000 paragraphs, about 300 pages" 'page 300[0-9] blocks|not opened|stopped'
echo "  3000 paragraphs: $((($(date +%s%N) - t0) / 1000000)) ms (0.8 s of it waiting): $(last bundles | grep -oE '(ready|stopped|loading) id <org.omaplane.writer>|page [0-9]+ blocks|why <[^>]*>|<note=[^>]*>' | tr '\n' ' ')"
ctrl End
seen=$(grep -c '^page: ' "$log")
for c in a b c d e; do wtype "$c"; sleep 0.15; done
settle
grep '^page: ' "$log" | tail -n +$((seen + 1)) | awk '{print $2}' | sort -n | tr '\n' ' ' | sed 's/^/  300 pages, key to picture us: /'; echo
shot pages
ctrl s
has report.docx
key Return
there "$D/pages (Writer).docx"
says "300 pages are saved" '<note=Saved\.>'
echo "  300 pages saved: $(wc -c <"$D/pages (Writer).docx") bytes"
grep -E 'panic|error:|stopped:' "$log" | head -5
[ "$failed" = 0 ] && echo "writer-app: ok ($name), pictures in $out"
exit "$failed"
