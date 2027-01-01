#!/usr/bin/env bash
# The files of an app of one file, on the text editor, in a hidden sway and a made-up home: saved by name in the
# chooser, saved again, unsaved changes asked about, opened, a change of another's and a file in the way asked about.
#   tools/files-app.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
# (an echo does not fail: `a && echo ok || fail` is an if here)
# shellcheck disable=SC2015
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out files-app)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  [ -x build/omaplane-runner ] || ../runner/build.sh build/omaplane-runner || exit 1
  tools/pack-app.sh ../apps/text-editor "$out" >/dev/null || exit 1
  tools/pack-app.sh tools/bytes-app "$out" >/dev/null || exit 1
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 150 "$PWD/tools/files-app.sh" "$out" "${2:-glass}"
fi
out=$1
# `drop`: a spot of the editor's window that shows beside the Files window
case ${2:-glass} in
  sky) look=Skylight drop='900 194' ;;
  plain) look=Moulded drop='110 538' ;;
  *) look=Glass drop='900 217' ;;
esac
name=${2:-glass}
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache XDG_CONFIG_HOME=$S/home/.config XDG_STATE_HOME=$S/home/.state
H=$HOME
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "files-app: not a scratch home"; exit 9; }

D=$H/Documents
mkdir -p "$H/Applications" "$D/sub" "$XDG_CONFIG_HOME"
cp "$out/Bytes.omaplane" "$H/Applications/"
cp "$out/Text Editor.omaplane" "$H/Applications/TextEditor.omaplane"
printf 'abc\000\377\r\nxyz' >"$D/b.bin"
printf 'dropped text' >"$D/drop.txt"
printf 'first line\r\nsecond\r\n' >"$D/dos.txt"
echo 'not for the editor' >"$D/picture.png"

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
fail() { echo "files-app: FAILED: $*"; failed=1; }
act() { timeout 20 build/desk "do" "$1" >>"$out/act.log" 2>&1 || fail "do $1"; timeout 20 build/desk settled >>"$out/act.log" 2>&1; }
point() { echo "$*" >&3; sleep 0.1; }
click() { point "to $1 $2"; point down; point up; sleep 0.4; }
key() { wtype -k "$1"; sleep 0.3; }
ctrl() { wtype -M ctrl -k "$1" -m ctrl; sleep 0.6; }
write() { wtype -d 15 "$1"; sleep 0.5; }
last() { grep "^${1:-bundles}:" "$now" | tail -1; }
says() { # name, pattern, [which line]
  for _ in $(seq 60); do last "${3:-bundles}" | grep -qE "$2" && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: wanted /$2/, got $(last "${3:-bundles}" | cut -c1-900)"
}
holds() { # name, file, content
  for _ in $(seq 40); do [ "$(cat "$2" 2>/dev/null)" = "$3" ] && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: $2 holds '$(head -c 200 "$2" 2>/dev/null)'"
}
at() { last "${2:-bundles}" | NAME="$1" python3 -I -c 'import os,re,sys
s=sys.stdin.read(); m=re.findall(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", s)
print(*m[-1]) if m else print("")'; }
press() { # part, [line]
  local x y
  for _ in $(seq 30); do read -r x y <<<"$(at "$1" "${2:-bundles}")"; [ -n "${x:-}" ] && break; sleep 0.1; done
  if [ -n "${x:-}" ]; then click "$x" "$y"; else fail "no part $1 in $(last "${2:-bundles}" | cut -c1-900)"; fi
}
shot() { sleep 0.8; grim "$out/$name-$1.png"; }
start() {
  now=$out/$1
  build/desk --demo-sound --stats --app-wait 2 --preset "$look" --agents all --do 'app.close console' >"$now" 2>&1 &
  desk=$!
}

start desk.log
says "listed" 'apps <.*Text Editor.*>'
act 'omaplane.app file=Text Editor'
says "the editor is there" ' ready id <org.omaplane.text-editor> '
sleep 0.5
write 'hello'
says "written" 'text 5 bytes'
ctrl s
says "Ctrl+S opens the chooser" '\[ch-ok ' files
shot save
says "in Documents" "folder <$D>" files
write 'note'
key Return
holds "saved under the typed name, with the app's ending" "$D/note.txt" 'hello'
for _ in $(seq 40); do last files | grep -q ch-ok || break; sleep 0.1; done
last files | grep -q ch-ok && fail "the chooser stays" || echo "  ok: the chooser is gone"
shot editor
write ' world'
ctrl s
holds "saved again with no question" "$D/note.txt" 'hello world'
write '!'
ctrl w
says "closing with changes asks" '\[p~~no '
shot ask
key Escape
says "Escape keeps it open" ' ready id <org.omaplane.text-editor> '
ctrl w
press 'p~~no'
says "Don't Save closes" '^bundles: apps <Bytes> <Text Editor>$'
holds "and the file is as it was" "$D/note.txt" 'hello world'

act 'omaplane.app file=Text Editor'
says "opened again, empty" 'text 0 bytes'
sleep 0.5
ctrl o
says "Ctrl+O opens the chooser" '\[file:dos.txt ' files
last files | grep -q 'file:picture.png' && fail "another kind is offered" || echo "  ok: only its endings"
shot open
read -r x y <<<"$(at file:dos.txt files)"
[ -n "${x:-}" ] && { point "to $x $y"; point down; point up; point down; point up; sleep 0.8; }
says "a double press opens" 'text 20 bytes'
ctrl s
printf 'first line\r\nsecond\r\n' | cmp -s - "$D/dos.txt" && echo "  ok: line ends stay" || fail "dos.txt changed"
echo 'changed by another' >"$D/dos.txt"
write 'x'
ctrl s
says "a file changed by another is asked about" '\[p~~yes '
shot changed
key Return
holds "Enter writes nothing over it" "$D/dos.txt" 'changed by another'
ctrl n
says "New asks about what is not saved" '\[p~~no '
press 'p~~no'
says "a new text" 'text 0 bytes'
write 'other'
ctrl s
says "the chooser" '\[ch-ok ' files
write 'note'
key Return
says "a file in the way is asked about" '\[ch-yes ' files
shot replace
key Return
holds "Enter keeps it" "$D/note.txt" 'hello world'
press ch-ok files
press ch-yes files
holds "Replace writes it" "$D/note.txt" 'other'
printf 'locked' >"$D/locked.txt"
chmod 444 "$D/locked.txt"
write '+'
wtype -M ctrl -M shift -k s -m shift -m ctrl
sleep 0.6
says "Save As asks where" '\[ch-ok ' files
write 'locked'
key Return
says "the locked one is in the way" '\[ch-yes ' files
press ch-yes files
sleep 0.8
ctrl s
holds "after a save that failed, Save goes to the file of before" "$D/note.txt" 'other+'
holds "and the locked one is whole" "$D/locked.txt" 'locked'
write '?'
ctrl w
says "asked again" '\[p~~yes '
press 'p~~yes'
holds "Save, then closed" "$D/note.txt" 'other+?'
says "closed" '^bundles: apps <Bytes> <Text Editor>$'
[ -e "$XDG_STATE_HOME/omaplane/apps/org.omaplane.text-editor.text" ] && fail "a saved file's text is kept as a loose one" || echo "  ok: nothing loose is kept"

# an app with files and no box of text: the bytes go to it and come back
act 'omaplane.app file=Bytes'
says "the app of bytes" '\[p~open '
press 'p~open'
says "its chooser" '\[file:b.bin ' files
read -r x y <<<"$(at file:b.bin files)"
[ -n "${x:-}" ] && { point "to $x $y"; point down; point up; point down; point up; sleep 1; }
ctrl s
says "it asks where" '\[ch-ok ' files
write 'back'
key Return
for _ in $(seq 40); do [ -e "$D/back.bin" ] && break; sleep 0.1; done
python3 -I -c 'import sys; a=open(sys.argv[1],"rb").read(); b=open(sys.argv[2],"rb").read(); sys.exit(a != b[::-1])' "$D/b.bin" "$D/back.bin" && echo "  ok: the bytes are there and back" || fail "the bytes: $(od -c "$D/back.bin" 2>&1 | head -3)"
ctrl w

# Open With from the Files window, and a file dropped on the editor
act 'omaplane.app file=Text Editor'
says "the editor again" 'text 0 bytes'
act "files.open folder=$D"
says "the folder" '\[file:drop.txt ' files
read -r x y <<<"$(at file:drop.txt files)"
point "to $x $y"; point rdown; point rup; sleep 0.8
shot menu
key Escape
click "$x" "$y"
act "files.do what=open-with app=$H/Applications/TextEditor.omaplane"
says "Open With gives it to the editor" 'text 12 bytes'
act 'omaplane.app file=Text Editor'
ctrl n
says "empty again" 'text 0 bytes'
act "files.open folder=$D"
says "the folder again" '\[file:dos.txt ' files
read -r x y <<<"$(at file:dos.txt files)"
point "to $x $y"; point down; point "to $((x + 30)) $((y - 30))"; point "to $drop"; sleep 0.3; point up; sleep 0.8
says "a file dropped on the editor opens" 'text 19 bytes'
shot dropped

# a font of differing widths, found by a word of its name, and its size
act "app.menu_row app=$(last plane | grep -oE 'slab\.[0-9]+ [^|]*text-editor' | tail -1 | cut -d' ' -f1) id=fonts"
says "the fonts are shown" '\[p~fontfind '
write 'sans'
says "some are found" '\[p~font-0 '
shot fonts
press 'p~font-0'
press 'p~size-up'
press 'p~size-up'
press 'p~font-done'
act 'omaplane.app file=Text Editor'
ctrl End
key Return
write 'iiiii MMMMM Will it line up, jig? ffi'
shot font-text

# a typed path opens, and Escape leaves the chooser
ctrl n
says "what is not saved is asked about" '\[p~~no '
press 'p~~no'
says "a new text again" 'text 0 bytes'
ctrl o
says "the chooser" '\[ch-ok ' files
# the chooser, not this shell, reads the sign for the home folder
home_sign='~'
write "$home_sign/Documents/drop.txt"
key Return
says "a typed path opens" 'text 12 bytes'
ctrl o
says "the chooser once more" '\[ch-ok ' files
editor=$(last plane | grep -oE 'slab\.[0-9]+ [^|]*text-editor' | tail -1 | cut -d' ' -f1)
for what in select-all cut; do timeout 20 build/desk "do" "app.edit app=$editor what=$what" >>"$out/act.log" 2>&1; done
sleep 1
says "its text is left alone while a file is chosen" 'text 12 bytes'
key Escape
for _ in $(seq 40); do last files | grep -q ch-ok || break; sleep 0.1; done
last files | grep -q ch-ok && fail "Escape leaves the chooser there" || echo "  ok: Escape cancels"

# another app that claims the editor's id: not beside it, and not given its kept text
act 'omaplane.app file=Text Editor'
ctrl n
write 'mine'
cp "$out/Text Editor.omaplane" "$H/Other.omaplane"
act "omaplane.app file=$H/Other.omaplane"
says "a second app with its id is refused" 'why <another app with its id is open'
ctrl w
act 'omaplane.app file=Text Editor'
ctrl w
says "both closed" '^bundles: apps <Bytes> <Text Editor>$'
act "omaplane.app file=$H/Other.omaplane"
says "alone it is not given the kept text" 'text 0 bytes'
sleep 0.5
ctrl w
act 'omaplane.app file=Text Editor'
says "which its owner still has" 'text 4 bytes'

grep -E 'panic|error:' "$out"/*.log | head -5
[ "$failed" = 0 ] && echo "files-app: ok ($name), pictures in $out"
exit "$failed"
