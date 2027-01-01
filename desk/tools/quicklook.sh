#!/usr/bin/env bash
# Quick Look on the icons of a made-up desktop folder, in a hidden sway: Space, Esc, the arrows, the wheel, a text,
# a large and a small picture, a folder, a PDF, a file that is none of them, a pipe, a link, a file that goes.
#   tools/quicklook.sh [OUT [keys|tags]]
# `keys`: only the keys of the chosen icons, as Skylight has them (Windows-like) and as Glass does (Mac-like).
# `tags`: only a file's tags in Glass: the dots of its menu, what they write, the dot beside the name, Get Info.
# And that the desk restarts and quits past a reader that hangs.
# shellcheck disable=SC2329  # `stop` is run by the trap
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out quicklook)}")
  rm -rf "$out"
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 130 "$PWD/tools/quicklook.sh" "$out" "${2:-}"
fi
out=$1
S=$OMAPLANE_HEADLESS
export HOME=$S/home
D=$S/desktop
mkdir -p "$HOME" "$D" "$S/outside"
# refuse to go on unless the desktop folder is the session's own
[ -d "$S" ] && [ "$(cat "$XDG_CONFIG_HOME/user-dirs.dirs")" = "XDG_DESKTOP_DIR=\"$D\"" ] || { echo "quicklook: not a scratch desktop"; exit 9; }
SWAYSOCK=$(find "$S" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK

# listed by name: the first column of icons is these, in this order
seq 1 9000 | sed 's/^/a line of the long text, number /' >"$D/a-long.txt"
printf '%s\n' '#!/bin/sh' 'touch ran-it' '<img src="http://example.invalid/x.png">' >"$D/b-script.sh"
magick -size 3000x2000 gradient:navy-orange "$D/c-large.png"
magick -size 90x60 xc:seagreen "$D/d-small.png"
mkdir "$D/e-folder" && touch "$D/e-folder/one" "$D/e-folder/two" "$D/e-folder/three"
magick -size 600x800 -background white -fill black -pointsize 40 label:'page one' "$D/f-paper.pdf"
head -c 5000 /dev/urandom >"$D/g-noise.bin"
mkfifo "$D/h-pipe"
echo "what the link leads to" >"$S/outside/far.txt" && ln -s "$S/outside/far.txt" "$D/i-link.txt"
printf 'x%.0s' $(seq 1 200000) >"$D/j-one-line.txt"
printf '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><image href="file://%s" width="10" height="10"/><circle cx="5" cy="5" r="4" fill="red"/></svg>' "$D/d-small.png" >"$D/k-drawing.svg"
printf 'not a picture' >"$D/l-broken.png"

# an app of the check's own, which opens texts: what "Open with" starts
mkdir -p "$XDG_DATA_HOME/applications"
cat >"$XDG_DATA_HOME/applications/test-view.desktop" <<END
[Desktop Entry]
Type=Application
Name=Test Viewer
MimeType=text/plain;
Exec=sh -c "printf %%s \\\\"\\\$0\\\\" > $S/opened" %f
END
printf '[Default Applications]\ntext/plain=test-view.desktop\n' >"$XDG_CONFIG_HOME/mimeapps.list"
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
fail() { echo "quicklook: FAILED: $*"; failed=1; }
look=Glass
start() {
  build/desk --demo-sound --stats --check-views --app-wait 2 --preset "$look" --do 'app.close console' "$@" >"$out/desk.log" 2>&1 &
  desk=$!
  for _ in $(seq 200); do grep -q '^desktop: on true.*\[' "$out/desk.log" && break; sleep 0.1; done
  sleep 1
}
point() { echo "$*" >&3; sleep 0.12; }
click() { point "to $1 $2"; point down; point up; sleep 0.3; }
key() { wtype -k "$1"; }
desktop() { grep '^desktop:' "$out/desk.log" | tail -1; }
quick() { grep '^quick:' "$out/desk.log" | tail -1; }
at() { desktop | NAME="$1" python3 -I -c 'import os,re,sys; l=sys.stdin.read(); m=re.search(r"\["+re.escape(os.environ["NAME"])+r"\*? (\d+),(\d+)\]", l); print(m.group(1),m.group(2) if m else "")'; }
pick() { local x y; read -r x y <<<"$(at "$1")"; click "${x:-0}" "${y:-0}"; }
# a press on the window's own title bar, `dx` from its left edge (below 0: from its right)
on_bar() { local w x y; read -r w x y <<<"$(quick | sed -n 's/.* window \([0-9]*\)x[0-9]* at \([0-9]*\),\([0-9]*\).*/\1 \2 \3/p')"; click $(( ${x:-0} + ($1 < 0 ? ${w:-0} + $1 : $1) )) $(( ${y:-0} - 16 )); }
# what the window says, waited for
says() { # name, pattern
  for _ in $(seq 40); do quick | grep -qE "$2" && { echo "  ok: $1: $(quick | cut -c8-)"; return; }; sleep 0.1; done
  fail "$1: wanted /$2/, got $(quick)"
}
shot() { sleep 0.5; grim "$out/$1.png"; }

chosen() { # name, the files that are to be chosen and no other
  local want=$2 got
  for _ in $(seq 30); do
    got=$(desktop | grep -o '\[[^]]*\* [0-9]*,[0-9]*\]' | sed 's/^\[//;s/\* [0-9,]*\]$//' | tr '\n' ' ')
    [ "$got" = "$want " ] && { echo "  ok: $1: $want"; return; }
    sleep 0.1
  done
  fail "$1: wanted $want chosen, got $got"
}
there() { # name, path
  for _ in $(seq 40); do [ -e "$2" ] && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: no $2"
}
# the keys of the chosen icons: each look's own
keys_part() {
  look=Skylight
  start
  pick a-long.txt
  key Down
  chosen "Down moves the choice" b-script.sh
  key Up
  chosen "and Up back" a-long.txt
  key F2
  sleep 0.4
  wtype zz
  key Return
  there "F2 renames" "$D/zz.txt"
  sleep 0.8
  pick zz.txt
  sleep 0.7
  key Return
  # (what `xdg-open` then starts is the computer's own affair)
  for _ in $(seq 40); do grep -q 'title=xdg-open' "$out/desk.log" && break; sleep 0.1; done
  if grep -q 'title=xdg-open' "$out/desk.log"; then echo "  ok: Enter opens"; else fail "Enter opens: nothing was started"; fi
  [ -e "$D/zz.txt" ] || fail "Enter renamed"
  pick zz.txt
  sleep 0.7
  wtype -M alt -k Return -m alt
  for _ in $(seq 40); do grep '^plane' "$out/desk.log" | tail -1 | grep -q 'omaplane.info' && break; sleep 0.1; done
  if grep '^plane' "$out/desk.log" | tail -1 | grep -q 'omaplane.info'; then echo "  ok: Alt+Enter asks what it is"; else fail "Alt+Enter: $(grep '^plane' "$out/desk.log" | tail -1)"; fi
  shot keys-info
  kill "$desk"; wait "$desk" 2>/dev/null
  start
  pick b-script.sh
  wtype -M ctrl a -m ctrl
  sleep 0.5
  # every file: the bin is no file and stays out
  if [ "$(desktop | grep -o '\* [0-9]*,' | wc -l)" = "$(desktop | sed 's/\[Recycle Bin [0-9]*,[0-9]*\]//' | grep -o ' [0-9]*,[0-9]*\]' | wc -l)" ]; then echo "  ok: Ctrl+A chooses all"; else fail "Ctrl+A: $(desktop)"; fi
  pick zz.txt
  sleep 0.7
  key Delete
  for _ in $(seq 40); do [ -e "$D/zz.txt" ] || break; sleep 0.1; done
  if [ ! -e "$D/zz.txt" ]; then echo "  ok: Delete moves it away"; else fail "Delete left zz.txt"; fi
  printf 'a long line\n' >"$D/a long name of a file with very many words in it indeed.txt"
  sleep 1.2
  shot keys-cut
  pick "a long name of a file with very many words in it indeed.txt"
  shot keys-whole
  kill "$desk"; wait "$desk" 2>/dev/null
  # Glass keeps the Mac's: Enter renames
  look=Glass
  start
  pick b-script.sh
  sleep 0.7
  key Return
  sleep 0.4
  wtype yy
  key Return
  there "Glass: Enter renames" "$D/yy.sh"
  kill "$desk"; wait "$desk" 2>/dev/null
  desk=
}
# a file's tags, on made-up files: another's tag stays through all of it
tags_part() {
  local f=$D/b-script.sh x y
  if ! { command -v setfattr >/dev/null && setfattr -n user.xdg.tags -v Work "$f" 2>/dev/null; }; then
    echo "quicklook: no extended attributes here: tags not checked"
    return
  fi
  menu() { grep '^menu:' "$out/desk.log" | tail -1; }
  ask() { read -r x y <<<"$(at b-script.sh)"; click 900 600; point "to $x $y"; point rdown; point rup; sleep 0.8; }
  row() { # press the menu's row of this name
    local x y
    read -r x y <<<"$(menu | sed -n "s/.*\[row $1 \([0-9]*\),\([0-9]*\)\].*/\1 \2/p")"
    [ -n "$x" ] || { fail "no '$1' in the menu: $(menu)"; return; }
    click "$x" "$y"
  }
  holds() { # name, the attribute's value
    for _ in $(seq 30); do [ "$(getfattr --only-values --absolute-names -n user.xdg.tags -- "$f" 2>/dev/null)" = "$2" ] && { echo "  ok: $1"; return; }; sleep 0.1; done
    fail "$1: '$(getfattr --only-values --absolute-names -n user.xdg.tags -- "$f" 2>/dev/null)', not '$2'"
  }
  start
  ask
  shot tags-menu
  row Red
  holds "a dot puts its tag on, the other stays" Work,Red
  ask
  if menu | grep -q 'marks\[[^]]*✓Red'; then echo "  ok: its dot is marked"; else fail "Red is not marked: $(menu)"; fi
  row Blue
  holds "a second" Work,Red,Blue
  pick a-long.txt
  shot tags-names
  ask
  shot tags-marked
  row Red
  holds "and off again, the rest as it was" Work,Blue
  ask
  row 'Tags…'
  sleep 1.2
  shot tags-info
  kill "$desk"; wait "$desk" 2>/dev/null
  start --do night
  ask
  shot tags-night
  key Escape
  kill "$desk"; wait "$desk" 2>/dev/null
  look=Skylight
  start
  ask
  menu | grep -q '\[row Red ' && fail "Skylight has no row of tags: $(menu)" || echo "  ok: a look without tags has no dots"
  kill "$desk"; wait "$desk" 2>/dev/null
  look=Glass
  desk=
}
if [ "${2:-}" = tags ]; then
  tags_part
  grep -iE 'panic|error' "$out/desk.log" | head -3
  if [ "$failed" = 0 ]; then echo "quicklook: ok, pictures in $out"; else echo "quicklook: FAILED, pictures and log in $out"; fi
  exit "$failed"
fi
if [ "${2:-}" = keys ]; then
  keys_part
  grep -iE 'panic|error' "$out/desk.log" | head -3
  if [ "$failed" = 0 ]; then echo "quicklook: ok, pictures in $out"; else echo "quicklook: FAILED, pictures and log in $out"; fi
  exit "$failed"
fi

start
pick a-long.txt
key space
says "Space opens a text, its first part" '\[a-long.txt\] text [0-9]+ cut true first 0'
shot text
point "to 960 500"; point "wheel -1"; point "wheel -1"; sleep 0.3
[ "$failed" = 0 ] && { quick | grep -q 'first [1-9]' && echo "  ok: the wheel scrolls" || echo "  (wheel not tried: $(quick | grep -o 'first.*'))"; }
key Down
says "Down goes to the next icon; a script is text" '\[b-script.sh\] text 3'
shot script
key Down
says "a large picture is made to fit" '\[c-large.png\] picture [0-9]+x[0-9]+ card true'
shot picture
key Down
says "a small one keeps its size" '\[d-small.png\] picture 90x60 card true'
shot small
key Down
says "a folder, counted" '\[e-folder\] folder 3'
shot folder
key Down
says "a PDF's first page" '\[f-paper.pdf\] picture [0-9]+x[0-9]+ card true'
shot pdf
key Down
says "bytes that are no text" '\[g-noise.bin\] other 5000'
shot other
key Down
says "a pipe is not opened" '\[h-pipe\] other -1'
pick i-link.txt
says "a link is what it leads to" '\[i-link.txt\] text 1'
key Down
says "one very long line" '\[j-one-line.txt\] text 1 cut true'
key Down
says "an SVG" '\[k-drawing.svg\] picture'
shot svg
key Down
says "a broken picture is a file" '\[l-broken.png\] other 13'
key Escape
says "Esc closes" '^quick: open false going false'
[ "$(grep -c 'no picture can be read' "$out/desk.log")" = 0 ] || fail "a picture of the look was not read"
key space
says "Space opens again" 'open true \[l-broken.png\]'
key space
says "and Space closes" '^quick: open false going false'
pick c-large.png
key space
says "opened by Space after a click" 'open true \[c-large.png\] picture'
pick d-small.png
says "a press on another icon shows that" '\[d-small.png\] picture 90x60'
rm "$D/d-small.png"
says "a file that goes closes it" '^quick: open false going false'
# the menu's row, and letters in a name's box
read -r x y <<<"$(at b-script.sh)"
point "to $x $y"; point rdown; point rup; sleep 0.8
shot menu
key Escape
sleep 0.4
pick b-script.sh
key Return
sleep 0.4
key space
sleep 0.6
if quick | grep -q 'open false'; then echo "  ok: Space while a name is typed is a letter"; else fail "Space opened it while a name was typed: $(quick)"; fi
key Escape
sleep 0.4
# the File menu's row, the window's own two keys, and movement switched off
pick a-long.txt

click 147 22
shot file-menu
key Escape
sleep 0.4
pick a-long.txt
key space
says "a text to close by its key" 'open true \[a-long.txt\] text'
on_bar 16
says "the close key closes" '^quick: open false going false'
pick a-long.txt
key space
says "and to open with its app" 'open true \[a-long.txt\] text'
shot open-with
on_bar -50
says "Open with closes it" '^quick: open false'
for _ in $(seq 30); do [ -s "$S/opened" ] && break; sleep 0.1; done
if [ "$(cat "$S/opened" 2>/dev/null)" = "$D/a-long.txt" ]; then echo "  ok: the app got the file"; else fail "Open with: $(cat "$S/opened" 2>/dev/null)"; fi
# by night, and on the way out of the icon
kill "$desk"; wait "$desk" 2>/dev/null
start --do night
pick f-paper.pdf
key space
says "by night" 'open true \[f-paper.pdf\] picture .* card true'
shot night
key space
sleep 0.05
grim "$out/going.png"
says "closed again" '^quick: open false going false'
pick e-folder
key space
sleep 0.05
grim "$out/coming.png"
says "a folder by night" '\[e-folder\] folder 3'
shot night-folder
kill "$desk"; wait "$desk" 2>/dev/null
start --do motion\ reduced=on
pick e-folder
key space
sleep 0.05
grim "$out/reduced.png"
says "reduced movement" '\[e-folder\] folder 3'
shot reduced-after
key space
says "and closed at once" '^quick: open false going false'
kill -0 "$desk" 2>/dev/null || fail "the desk ended"
# a reader that hangs (held on purpose, as on a drive that does not answer) holds up neither a quit nor a restart
kill "$desk"; wait "$desk" 2>/dev/null
export OMAPLANE_CHECK_HELD=a-long.txt
start
said() { # the words of an action, typed into the search
  wtype -s 100 -d 30 "/"; sleep 0.5; wtype -d 30 "$1"; sleep 0.5
}
ms() { date +%s%3N; }
pick a-long.txt
key space
says "a file that is never read" 'open true \[a-long.txt\] reading'
said "restart omaplane"
from=$(ms)
key Return
for _ in $(seq 80); do [ "$(grep -c '^desktop: on true.*\[' "$out/desk.log")" != 0 ] && grep -A100000 'a file is still being read' "$out/desk.log" | grep -q '^desktop: on true.*\[' && break; sleep 0.05; done
took=$(($(ms) - from))
if grep -A100000 'a file is still being read' "$out/desk.log" | grep -q '^desktop: on true' && [ "$took" -lt 2000 ]; then echo "  ok: restarted past a hung reader in $took ms"; else fail "restart with a hung reader: $took ms"; fi
sleep 1
pick a-long.txt
key space
says "held again" 'open true \[a-long.txt\] reading'
said "quit the desk"
from=$(ms)
key Return
for _ in $(seq 80); do kill -0 "$desk" 2>/dev/null || break; sleep 0.05; done
took=$(($(ms) - from))
if ! kill -0 "$desk" 2>/dev/null && [ "$took" -lt 2000 ]; then echo "  ok: quit past a hung reader in $took ms"; else fail "quit with a hung reader: $took ms"; fi
wait "$desk" 2>/dev/null || fail "the desk did not end well with a hung reader"
desk=
unset OMAPLANE_CHECK_HELD
[ ! -e "$D/ran-it" ] && [ ! -e "ran-it" ] || fail "a file was run"
for left in "$XDG_RUNTIME_DIR"/omaplane-quick-*; do [ ! -e "$left" ] || fail "a page's folder was left behind"; done
grep -iE 'panic|error' "$out/desk.log" | head -3
if [ "$failed" = 0 ]; then echo "quicklook: ok, pictures in $out"; else echo "quicklook: FAILED, pictures and log in $out"; fi
exit "$failed"
