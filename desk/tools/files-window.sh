#!/usr/bin/env bash
# The files window on a made-up home, in a hidden sway: open, walk, both views, a new folder, a rename, the trash and
# undo, copy and paste, Quick Look, a menu, a change from outside, and a folder whose reading hangs while the desk
# goes on; pictures by day and night.
#   tools/files-window.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out files-window)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  # a made-up app of one file, built once
  [ -f "$out/apps/Counter.omaplane" ] || tools/pack-app.sh ../apps/counter "$out/apps" >/dev/null || exit 1
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 200 "$PWD/tools/files-window.sh" "$out" "${2:-glass}"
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
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "files-window: not a scratch home"; exit 9; }
SWAYSOCK=$(find "$S" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK

mkdir -p "$S/desktop" "$H/Desktop" "$H/Documents/Projects" "$H/Documents/Invoices" "$H/Downloads" "$H/Pictures" "$H/Music" "$H/Videos" "$H/hung-drive"
for n in "Report 2" "Report 10" "Meeting notes" "A very long name of a file that goes over two lines and more"; do echo "$n" >"$H/Documents/$n.txt"; done
magick -size 320x200 gradient:navy-orange "$H/Documents/sunset.png"
magick -size 200x320 radial-gradient:yellow-darkgreen "$H/Documents/meadow.jpg"
printf 'not a picture' >"$H/Documents/broken.png"
printf 'x' >"$H/Documents/budget.xlsx"
printf 'x' >"$H/Documents/.secret"
head -c 2000000 /dev/zero >"$H/Documents/archive.zip"
echo two >"$H/Documents/Projects/$(printf 'two\nlines').txt"
# a made-up drive, so that no name of this machine's is in a picture
printf '%s\n' '/dev/x /run/media/robin/Backup\040Drive vfat rw 0 0' >"$S/mounts"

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
fail() { echo "files-window: FAILED: $*"; failed=1; }
start() { # log, more arguments
  local log=$1
  shift
  OMAPLANE_FILES_SLOW=hung-drive OMAPLANE_FILES_MOUNTS=$S/mounts build/desk --demo-sound --stats --app-wait 2 --preset "$look" --do 'app.close console' "$@" --do "files.open ${folder:-}" >"$out/$log" 2>&1 &
  desk=$!
  now=$out/$log
  says "it opens" ' ready view '
  sleep 0.5
}
point() { echo "$*" >&3; sleep 0.1; }
click() { point "to $1 $2"; point down; point up; sleep 0.15; }
key() { wtype -k "$1"; sleep 0.15; }
ctrl() { wtype -M ctrl -k "$1" -m ctrl; sleep 0.15; }
files() { grep '^files:' "$now" | tail -1; }
says() { # name, pattern
  for _ in $(seq 60); do files | grep -qE "$2" && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: wanted /$2/, got $(files | cut -c1-300)"
}
at() { files | NAME="$1" python3 -I -c 'import os,re,sys; m=re.search(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); print(m.group(1), m.group(2)) if m else print("")'; }
press() { # part
  local x y
  for _ in $(seq 30); do read -r x y <<<"$(at "$1")"; [ -n "${x:-}" ] && break; sleep 0.1; done
  [ -n "${x:-}" ] || { fail "no part $1 in $(files | cut -c1-400)"; return; }
  click "$x" "$y"
}
twice() { # part: two presses where it is now
  local x y
  for _ in $(seq 30); do read -r x y <<<"$(at "$1")"; [ -n "${x:-}" ] && break; sleep 0.1; done
  [ -n "${x:-}" ] || { fail "no part $1 in $(files | cut -c1-400)"; return; }
  point "to $x $y"; point down; point up; point down; point up; sleep 0.2
}
there() { # name, path
  for _ in $(seq 40); do [ -e "$2" ] && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: no $2"
}
gone() {
  for _ in $(seq 40); do [ ! -e "$2" ] && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: $2 is still there"
}
shot() { sleep 0.6; grim "$out/$name-$1.png"; }

folder=$H/Documents
start desk.log
says "the folder is listed, the hidden file left out" "items 11 picked 0 .*folder <$H/Documents>"
press "file:Meeting notes.txt"
says "a press chooses" 'picked 1 '
shot day-files
ctrl 1; says "icons" ' view icons '
shot day-icons
ctrl 2; says "list" ' view list '
shot day-list
ctrl 2
press head:size
press head:name
twice file:Projects
says "a double press goes into a folder, with the odd name in it" "items 1 .*folder <$H/Documents/Projects>"
press back
says "back" "folder <$H/Documents>"
press forward
says "forward" "folder <$H/Documents/Projects>"
key BackSpace
says "up" "folder <$H/Documents>"

# a box over bare ground chooses the rows it touches
sleep 0.5
read -r x y <<<"$(at "file:sunset.png")"; read -r u v <<<"$(at "file:Report 2.txt")"
point "to $x $((y + 90))"; point down; point "to $((x + 60)) $v"; sleep 0.4; shot day-band; point up
says "a box on bare ground chooses" 'picked 3 '
key Escape

# tabs: another on the folder chosen, back to the first, and closed
ctrl t; says "a new tab, on the home" "folder <$H> tab 2/2"
shot day-tabs
press tab:0; says "the first tab as it was" "folder <$H/Documents> tab 1/2"
wtype -M ctrl -k Tab -m ctrl; sleep 0.2
says "Ctrl+Tab goes on" "tab 2/2"
ctrl w; says "Ctrl+W closes the tab, not the window" "folder <$H/Documents> size"
if [ "$look" = Glass ]; then
  # at its least width the side column is away, and the toolbar starts after the window's three lights
  read -r ww wh wx wy <<<"$(files | sed -E 's/.* size ([0-9]+)x([0-9]+) at (-?[0-9]+),(-?[0-9]+).*/\1 \2 \3 \4/')"
  corner() { point "to $1 $2"; point down; point "to $3 $2"; point "to $4 $2"; point up; sleep 0.8; }
  corner $((wx + ww + 2)) $((wy + wh + 2)) $((wx + ww - 40)) $((wx + 200))
  says "dragged to its least width" ' size 460x'
  read -r x y <<<"$(at back)"
  # (the third light is 70 from the window's left, and Back's press is 30 across)
  if [ "${x:-0}" -ge $((wx + 95)) ]; then echo "  ok: Back stands clear of the lights ($((x - wx)) in)"; else fail "Back lies under the lights: $x in a window at $wx"; fi
  shot day-narrow
  press back; says "and Back goes back there" "folder <[^>]*> size 460x"
  press forward
  corner $((wx + 462)) $((wy + wh + 2)) $((wx + 500)) $((wx + ww + 2))
  says "and wide again" " size ${ww}x"
  for n in $(seq 40); do : >"$H/zz $n.txt"; done
  press "file:Projects"; ctrl 3; says "a folder chosen before the columns has its own beside it" '\[col:2:0 .*'
  key Escape; ctrl 2
  ctrl 3; says "columns" ' view columns '
  read -r x y <<<"$(at "col:0:2")"
  point "to ${x:-0} ${y:-0}"; point "wheel -2"
  says "the wheel moves the column it is over" "\\[col:0:8 $x,$y\\]"
  point "wheel 9"; says "and back" "\\[col:0:2 $x,$y\\]"
  rm -f "$H"/zz\ *.txt
  press "file:Projects"; says "a press on a folder there shows it in the next column" "view columns items 1 picked 0 .*folder <$H/Documents/Projects>"
  shot day-columns
  key Left; says "Left goes back a column" "folder <$H/Documents>"
  key Down; key Up
  press "file:sunset.png"; shot day-columns-preview
  key Right
  # a column's right edge dragged wider, and its width written down for the windows to come
  press "file:Projects"; sleep 0.6
  colwide() { files | python3 -I -c 'import re,sys; m=dict(re.findall(r"\[coledge:(\d+) (-?\d+),", sys.stdin.read())); print(int(m["1"]) - int(m["0"]) if "0" in m and "1" in m else 0)'; }
  was_wide=$(colwide)
  read -r x y <<<"$(at "coledge:1")"
  point "to ${x:-0} ${y:-0}"; point down; point "to $((${x:-0} + 20)) ${y:-0}"; point "to $((${x:-0} + 70)) ${y:-0}"; point up; sleep 0.5
  now_wide=$(colwide)
  if [ "$now_wide" -ge $((was_wide + 40)) ]; then echo "  ok: a column is dragged wider ($was_wide to $now_wide)"; else fail "the column stayed $was_wide, $now_wide"; fi
  if grep -q "Documents$" "$XDG_STATE_HOME/omaplane/files-column-view-finder"; then echo "  ok: and written down"; else fail "the column's width is not kept"; fi
  key Left
  ctrl 2; says "list again" ' view list '
  press "file:sunset.png"; ctrl 4
  says "the gallery: the chosen one large, the pane beside it" ' view gallery .*picked 1 .*pane <sunset\.png\|Image'
  sleep 0.5; shot day-gallery
  key Left; says "an arrow goes along the strip" 'picked 1 .*pane <Report 10\.txt'
  key Right; says "and back" 'pane <sunset\.png'
  says "the last one is brought into sight in the strip" '\[file:sunset\.png '
  key space
  for _ in $(seq 40); do grep '^quick:' "$now" | tail -1 | grep -q 'sunset' && break; sleep 0.1; done
  if grep "^quick:" "$now" | tail -1 | grep -q sunset; then echo "  ok: Quick Look in the gallery"; else fail "no Quick Look in the gallery"; fi
  key Escape; sleep 0.5
  read -r x y <<<"$(at big)"; point "to ${x:-0} ${y:-0}"; point rdown; point rup; sleep 0.6
  if grep '^menu:' "$now" | tail -1 | grep -q 'open true.*\[row Quick Look'; then echo "  ok: the large picture has the file's menu"; else fail "no menu on the large picture"; fi
  shot day-gallery-menu; key Escape
  key F2; says "and is renamed under it" 'renaming <sunset\.png>'; key Escape
  twice file:Projects; says "a double press in the strip goes in, the first chosen" ' view gallery items 1 picked 1 .*folder <[^>]*/Projects>'
  press back; says "and back" "folder <$H/Documents>"
  ctrl 2; says "list once more" ' view list '
else
  ctrl l; says "Ctrl+L takes a typed path" "path <$H/Documents>"
  wtype "$H/Documents/Projects"; shot day-path; key Return
  says "and goes there" "folder <$H/Documents/Projects> size"
  press back; says "and back" "folder <$H/Documents> size"
fi

wtype -M ctrl -M shift -k n -m shift -m ctrl
there "a new folder" "$H/Documents/untitled folder"
says "its name is typed" 'renaming <untitled folder>'
wtype "a/b"; key Return; says "a name with a slash stays in its box" 'renaming <untitled folder>'
ctrl a; wtype "Projects"; key Return; says "and one that is taken" 'renaming <untitled folder>'
ctrl a; key BackSpace; key Return; says "and none at all" 'renaming <untitled folder>'
ctrl a; wtype "made here"; key Return
there "and named" "$H/Documents/made here"
# with nothing chosen End is the last and Home the first
: >"$H/Documents/zzz.txt"; says "one more, last by name" '\[file:zzz\.txt '
key Escape; key End; key F2; says "End with nothing chosen picks the last" 'renaming <zzz\.txt>'; key Escape
key Escape; key Home; key F2; says "and Home the first" 'picked 1 renaming <'
files | grep -q 'renaming <zzz' && fail "Home picked the last" || echo "  ok: not the last"
key Escape; rm -f "$H/Documents/zzz.txt"
# for good, after a question: each look's chord; the plain look has none
if [ "$name" != plain ]; then
  forgood() {
    if [ "$look" = Glass ]; then wtype -M ctrl -M alt -k BackSpace -m alt -m ctrl; else wtype -M shift -k Delete -m shift; fi
    sleep 0.6
  }
  asked() { grep -c "asks \[Delete “$1”?\] keep true" "$now"; }
  mkdir -p "$H/Documents/Doomed" "$H/Kept"; echo keep >"$H/Kept/keep.txt"; echo x >"$H/Documents/Doomed/in.txt"
  ln -s "$H/Kept" "$H/Documents/Doomed/out"
  says "a folder to delete" '\[file:Doomed '
  press "file:Doomed"; forgood
  [ "$(asked Doomed)" -gt 0 ] && echo "  ok: it is asked first, Cancel chosen" || fail "no question before a delete for good"
  shot day-for-good
  key Return; sleep 0.4; there "Enter keeps it" "$H/Documents/Doomed/in.txt"
  forgood; key Tab; key Return
  gone "Delete deletes it" "$H/Documents/Doomed"
  there "and follows no link out" "$H/Kept/keep.txt"
  [ ! -e "$XDG_DATA_HOME/Trash/files/Doomed" ] && echo "  ok: not by way of the Trash" || fail "it went to the Trash"
  cp "$S/mounts" "$S/mounts.kept"
  printf '/dev/y %s vfat rw 0 0\n' "$H/Documents/Projects/usb" >>"$S/mounts"
  press "file:Projects"; forgood
  [ "$(asked Projects)" = 0 ] && echo "  ok: a folder with another drive in it is refused" || fail "it asked to delete a folder that holds a drive"
  there "and stays" "$H/Documents/Projects"
  cp "$S/mounts.kept" "$S/mounts"; rm -rf "$H/Kept"
fi

press "file:budget.xlsx"
key F2
says "F2 renames" 'renaming <budget.xlsx>'
wtype "money"; key Return
there "renamed, its ending kept" "$H/Documents/money.xlsx"
echo taken >"$H/Downloads/kept.txt"
press "file:money.xlsx"
key Delete
gone "trashed" "$H/Documents/money.xlsx"
there "into the trash" "$XDG_DATA_HOME/Trash/files/money.xlsx"
ctrl z
there "and undone" "$H/Documents/money.xlsx"

press "file:money.xlsx"
ctrl c
press side:downloads
says "a press on the column goes there" "items 1 .*folder <$H/Downloads>"
ctrl v
there "copied here" "$H/Downloads/money.xlsx"
says "and listed" 'items 2 '
press "file:money.xlsx"
ctrl i; sleep 0.8; ctrl w; sleep 0.8
ctrl 1; says "Info closed by key gives the keys back" ' view icons '
ctrl 2; says "and they are the list's" ' view list '
press "file:money.xlsx"
ctrl d
there "duplicated" "$H/Downloads/money copy.xlsx"
echo outside >"$H/Downloads/from-outside.txt"
says "a change from outside is seen" 'items 4 '
press side:documents
says "documents again" "folder <$H/Documents>"

press "file:sunset.png"
key space
for _ in $(seq 40); do grep '^quick:' "$now" | tail -1 | grep -q 'sunset' && break; sleep 0.1; done
if grep "^quick:" "$now" | tail -1 | grep -q sunset; then echo "  ok: Quick Look"; else fail "no Quick Look"; fi
shot day-quick
key Escape
sleep 0.5
read -r x y <<<"$(at "file:Meeting notes.txt")"
point "to ${x:-0} ${y:-0}"; point rdown; point rup
shot day-menu
key Escape
wtype inv
says "typing goes to a name" 'picked 1 '

press side:home
says "home" "folder <$H>"
ctrl 1; shot day-home; ctrl 2
twice file:hung-drive
says "a folder that does not answer says so" "slow .*folder <$H/hung-drive>"
shot day-slow
press back
says "and can be left, the desk going on" "ready .*folder <$H>"
press side:trash
says "the trash" 'folder <.*Trash/files>'
press side:home
size() { files | grep -oE 'size [0-9]+x[0-9]+ at -?[0-9]+,-?[0-9]+( filled)?'; }
was=$(size)
echo "  window: $was"
wm() { wtype -M logo -k "$1" -m logo; sleep 0.6; }
wm f
says "Super+F fills the room" ' filled'
echo "  window: $(size)"
shot day-filled
wm f
says "and back" "$was}"
bar() { files | python3 -I -c 'import re,sys; m=re.search(r"size (\d+)x(\d+) at (-?\d+),(-?\d+)", sys.stdin.read()); print(int(m.group(3)) + 330, int(m.group(4)) - 14)'; }
read -r bx by <<<"$(bar)"
sleep 0.6
point "to $bx $by"; point down; point up; point down; point up; sleep 0.6
says "a double press on its bar fills" ' filled'
read -r bx by <<<"$(bar)"
sleep 0.6
point "to $bx $by"; point down; point up; point down; point up; sleep 0.6
says "and another puts it back" "$was}"
sleep 0.6
# snapping to a side, and dragging between two windows it puts side by side: the plain look has no such snapping
if [ "$name" != plain ]; then
read -r bx by <<<"$(bar)"
point "to $bx $by"; point down; point "to 600 500"; point "to 1 500"; sleep 0.5; point up; sleep 0.8
says "dragged to the side it takes that half" 'size 9[0-9][0-9]x[0-9]+ at [0-9],'
echo "  window: $(size)"
shot day-snapped
# files dragged: onto a folder, a place of the column, with Alt or Ctrl a copy, Esc, another window, the desktop
atw() { grep '^files:' "$now" | tail -1 | W="$1" NAME="$2" python3 -I -c 'import os,re,sys; w=sys.stdin.read().split("};") if False else sys.stdin.read().split(";"); m=re.search(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", w[int(os.environ["W"])]); print(m.group(1), m.group(2)) if m else print("")'; }
grab() { point "to $1 $2"; point down; point "to $(($1 + 8)) $(($2 + 8))"; point "to $3 $4"; sleep 0.4; }
drag() { # from window part, to window part
  local x y u v
  sleep 0.6
  read -r x y <<<"$(atw "$1" "$2")"; read -r u v <<<"$(atw "$3" "$4")"
  [ -n "${x:-}" ] && [ -n "${u:-}" ] || { fail "no parts $2 $4 in $(files | cut -c1-600)"; return; }
  grab "$x" "$y" "$u" "$v"
}
copying=alt; [ "$look" = Glass ] || copying=ctrl
press side:documents
says "documents, snapped" "folder <$H/Documents>"
# files held at the foot of a long list scroll it, and the wheel does too; nothing is dropped
mkdir -p "$H/Documents/Many" && for n in $(seq -w 1 80); do : >"$H/Documents/Many/m$n"; done
twice file:Many; says "a long folder" 'items 80 '
ctrl 2
# (the number of the first row in sight)
first() { files | grep -oE 'file:m[0-9]+' | head -1 | sed 's/.*m0*//'; }
read -r x y <<<"$(at "file:m02")"; # (the path stands at the foot in Glass, at the top in the others: there the foot is the window's)
if [ "$look" = Glass ]; then read -r _ fy <<<"$(at crumb:0)"; else fy=$(files | sed -nE 's/.* size [0-9]+x([0-9]+) at -?[0-9]+,(-?[0-9]+).*/\1 \2/p' | { read -r h t; echo $((h + t - 26)); }); fi
grab "$x" "$y" "$x" $((fy - 24)); sleep 0.8
after=$(first)
if [ "${after:-0}" -ge 5 ]; then echo "  ok: held at the foot it scrolls (to row $after)"; else fail "held at the foot the list stayed at row $after"; fi
point "to $x $((y + 120))"; sleep 0.4; before=$(first); sleep 0.4
if [ "$(first)" = "$before" ]; then echo "  ok: and rests away from the ends"; else fail "it went on scrolling away from the ends"; fi
point "wheel 3"; sleep 0.6; after=$(first)
if [ "${after:-0}" != "${before:-0}" ]; then echo "  ok: the wheel scrolls during a drag ($before to $after)"; else fail "the wheel did nothing during a drag: row $before"; fi
before=$after; point "to $x $((y - 30))"; sleep 0.5; after=$(first)
if [ "${after:-99}" -lt "${before:-0}" ]; then echo "  ok: held at the head it scrolls back ($before to $after)"; else fail "held at the head the list stayed: row $before, $after"; fi
key Escape; point up; sleep 0.5
if [ "$(find "$H/Documents/Many" -type f | wc -l)" = 80 ]; then echo "  ok: and nothing was moved"; else fail "a file was moved by the drag"; fi
press back; says "documents again" "folder <$H/Documents>"
rm -rf "$H/Documents/Many"
drag 0 "file:Report 2.txt" 0 "file:Projects"; shot day-drag; point up
there "dragged onto a folder" "$H/Documents/Projects/Report 2.txt"
gone "and moved" "$H/Documents/Report 2.txt"
ctrl z; there "and undone" "$H/Documents/Report 2.txt"
# (held for the picture, the folder sprang open: back to where the files are)
press side:documents
says "documents again" "folder <$H/Documents>"
drag 0 "file:Report 2.txt" 0 "side:downloads"; point up
there "onto a place of the column" "$H/Downloads/Report 2.txt"
ctrl z; there "undone too" "$H/Documents/Report 2.txt"
# into the folder above: its name in the path, Explorer's Up, a column beside the window's own
drag 0 "file:Report 2.txt" 0 "crumb:0"; shot day-drag-crumb; point up
there "onto a name of the path" "$H/Report 2.txt"
ctrl z; there "undone as well" "$H/Documents/Report 2.txt"
press side:documents
if [ -n "$(at up)" ]; then
  drag 0 "file:Report 2.txt" 0 up; shot day-drag-up; point up
  there "onto Up" "$H/Report 2.txt"
  ctrl z; there "and that undone" "$H/Documents/Report 2.txt"
fi
if [ "$look" = Glass ]; then
  : >"$H/Documents/Projects/inner.txt"
  twice "file:Projects"; ctrl 3; says "columns for a drag" "view columns .*folder <$H/Documents/Projects>"
  # (chosen, its preview moves the columns along: where they lie is read after that)
  press "file:inner.txt"; sleep 0.8
  low=$(files | grep -oE '\[col:1:[0-9]{1,3} ' | tail -1 | tr -d '[ ')
  drag 0 "file:inner.txt" 0 "$low"; shot day-drag-column; point up
  there "onto the column of the folder above" "$H/Documents/inner.txt"
  rm -f "$H/Documents/inner.txt"
  press side:documents; ctrl 2
fi
drag 0 "file:Report 2.txt" 0 "file:Projects"; key Escape; point up; sleep 0.6
if [ -e "$H/Documents/Report 2.txt" ] && [ ! -e "$H/Documents/Projects/Report 2.txt" ]; then echo "  ok: Esc ends a drag"; else fail "Esc did not end the drag"; fi
# a picture of the file follows the pointer: over the bare desktop, what lies under the pointer is other once it has
# left, and nothing of it is left after
spot() { sleep 0.5; grim -g "1400,350 200x140" "$S/spot.png"; sha1sum <"$S/spot.png"; }
point "to 1700 800"; bare=$(spot)
drag 0 "file:Report 2.txt" 0 "ground-hit"; point "to 1500 450"; with=$(spot)
cp "$S/spot.png" "$out/$name-carried.png"
point "to 1700 800"; left=$(spot); key Escape; point up
if [ "$with" != "$left" ]; then echo "  ok: the dragged file follows the pointer"; else fail "nothing follows the pointer of a drag"; fi
if [ "$(spot)" = "$bare" ]; then echo "  ok: and is gone with the drag"; else fail "something is left on the desktop after a drag"; fi
wtype -M "$copying" -s 5000 -m "$copying" & held=$!
sleep 0.2
drag 0 "file:Report 2.txt" 0 "side:downloads"; shot day-drag-copy; point up
wait "$held"
there "with the key held it is copied" "$H/Downloads/Report 2.txt"
there "and stays" "$H/Documents/Report 2.txt"
# (so did the place)
press side:documents
says "documents once more" "folder <$H/Documents>"
ctrl n
says "a second window" '\{[0-9]+ ready .*;\{[0-9]+ ready'
read -r bx by <<<"$(grep '^files:' "$now" | tail -1 | python3 -I -c 'import re,sys; m=re.findall(r"size (\d+)x(\d+) at (-?\d+),(-?\d+)", sys.stdin.read())[-1]; print(int(m[2]) + 330, int(m[3]) - 14)')"
point "to $bx $by"; point down; point "to 1500 500"; point "to 1919 500"; sleep 0.5; point up; sleep 0.8
press side:downloads
sleep 1
drag 1 "file:Meeting notes.txt" 0 "ground-hit"; shot day-drag-windows; point up
there "dragged to another window" "$H/Downloads/Meeting notes.txt"
read -r x y <<<"$(atw 1 side:documents)"; click "$x" "$y"; ctrl w; sleep 0.6
press side:documents
drag 0 "file:archive.zip" 0 "ground-hit"; point "to 1500 500"; sleep 0.4; shot day-drag-desktop; point up
there "dragged to the desktop" "$S/desktop/archive.zip"
gone "and gone from the folder" "$H/Documents/archive.zip"
# and back: the desktop's icon onto the window (where it lies is said by the desk)
sleep 1.5
icon=$(grep '^desktop:' "$now" | tail -1 | grep -oE '\[archive.zip\*? [0-9]+,[0-9]+\]' | grep -oE '[0-9]+,[0-9]+')
[ -n "$icon" ] || fail "no icon on the desktop: $(grep '^desktop:' "$now" | tail -1 | cut -c1-300)"
# where the window covers the desktop's icons, it goes to the other half first
if [ "${icon%,*}" -lt 960 ]; then
  read -r bx by <<<"$(bar)"
  point "to $bx $by"; point down; point "to 1500 500"; point "to 1919 500"; sleep 0.5; point up; sleep 0.8
fi
read -r u v <<<"$(atw 0 ground-hit)"
grab "${icon%,*}" "${icon#*,}" "$u" "$v"; shot day-drag-from-desktop; point up
there "the desktop's icon into the window" "$H/Documents/archive.zip"
fi
kill "$desk"; wait "$desk" 2>/dev/null; desk=

folder=$H/Documents
start night.log --night
press "file:Report 10.txt"
says "by night" 'picked 1 '
shot night-files
if [ "$look" = Glass ]; then
  ctrl 3; says "columns by night" ' view columns '
  press "file:Projects"; sleep 0.6
  after=$(colwide)
  if [ "$after" = "$now_wide" ]; then echo "  ok: a new start has the column as wide ($after)"; else fail "the column came back $after, not $now_wide"; fi
  shot night-columns
  key Left
  press "file:sunset.png"; ctrl 4; says "the gallery by night" ' view gallery '
  sleep 0.5; shot night-gallery
fi
ctrl 2; says "list by night" ' view list '
shot night-list
ctrl 1

# search: names under the folder, typed into the field Ctrl+F opens; Esc gives the folder back
echo found >"$H/Documents/Projects/sought-thing.txt"
kill "$desk"; wait "$desk" 2>/dev/null; desk=
folder=$H/Documents
start search.log
ctrl f; says "Ctrl+F opens the search field" 'search <>'
wtype "sought"; says "a name in a folder under it is found" 'items 1 .*search <sought>'
sleep 0.4; shot search
key Return; key Escape
says "Esc gives the folder back" 'renaming <> folder <[^>]*/Documents> size'
kill "$desk"; wait "$desk" 2>/dev/null; desk=

# apps of one file, lying outside ~/Applications: their own icons and names, and one that is no app
mkdir -p "$H/Apps"
cp "$out/apps/Counter.omaplane" "$H/Apps/"
cp "$out/apps/Counter.omaplane" "$S/desktop/"
printf 'not an app' >"$H/Apps/broken.omaplane"
folder=$H/Apps
start apps.log
# (the plain look has no icons on its desktop: only the one in the window)
apps=2
[ "$name" != plain ] || apps=1
says "the icons of apps lying elsewhere are read" "app-icons ${apps}[^0-9]"
sleep 0.5; shot apps
ctrl 2; says "and in the list" ' view list '
shot apps-list
press "file:Counter.omaplane"
key F2
says "F2 renames an app" 'renaming <Counter.omaplane>'
wtype "Tally"; key Return
there "its ending is kept" "$H/Apps/Tally.omaplane"
[ "$name" = plain ] || grep -q "^desktop:.*\\[Counter " "$now" || fail "the desktop says no Counter: $(grep '^desktop:' "$now" | tail -1 | cut -c1-300)"
ctrl 1

grep -E 'panic|refused|error:' "$out/desk.log" "$out/night.log" "$out/search.log" "$out/apps.log" | head -5
[ "$failed" = 0 ] && echo "files-window: ok ($name), pictures in $out"
exit "$failed"
