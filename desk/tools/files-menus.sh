#!/usr/bin/env bash
# Every row of the Files window's menus that is safe with made-up files, pressed as a person presses it, in a hidden
# sway on a made-up home, and what it did read on disk, on the clipboard or from the window. Share and "open in the
# default program" go to stand-ins.
#   tools/files-menus.sh [OUT [glass|sky|plain [1|2|3|4]]]   (1: the file's and the ground's menus; 2: the rest;
#   3: folders that open under a dragged file, Group by; 4: the column's bookmarks, dragged tabs, the preview pane)
# shellcheck disable=SC2329  # `stop` is run by the trap
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out files-menus)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  for part in ${3:-1 2 3 4}; do nice tools/headless.sh timeout 95 "$PWD/tools/files-menus.sh" "$out" "${2:-glass}" "$part" || exit 1; done
  exit 0
fi
out=$1
case ${2:-glass} in
  sky) look=Skylight ;;
  plain) look=Moulded ;;
  *) look=Glass ;;
esac
name=${2:-glass}
part=${3:-1}
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache XDG_STATE_HOME=$S/home/.state
H=$HOME
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "files-menus: not a scratch home"; exit 9; }

D=$H/Documents
mkdir -p "$S/bin" "$S/desktop" "$H/Desktop" "$D/Projects" "$H/Downloads"
printf '#!/bin/sh\necho "$@" >>%s/shared\n' "$S" >"$S/bin/omarchy-menu-share"
printf '#!/bin/sh\necho "$@" >>%s/opened\n' "$S" >"$S/bin/xdg-open"
chmod +x "$S/bin/"*
export PATH=$S/bin:$PATH OMAPLANE_SYSTEM=$S/bin
echo inner >"$D/Projects/inner.txt"
for n in alpha bravo charlie delta echo; do echo "$n" >"$D/$n.txt"; done
magick -size 320x200 gradient:navy-orange "$D/sunset.png"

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
fail() { echo "files-menus: FAILED: $*"; failed=1; }
now=$out/$name-$part.log
files() { grep '^files:' "$now" | tail -1; }
says() { # name, pattern
  for _ in $(seq 30); do files | grep -qE "$2" && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: wanted /$2/, got $(files | cut -c1-300)"
}
until_() { # name, shell words
  local n=$1
  shift
  for _ in $(seq 30); do "$@" >/dev/null 2>&1 && { echo "  ok: $n"; return; }; sleep 0.1; done
  fail "$n"
}
point() { echo "$*" >&3; sleep 0.08; }
click() { point "to $1 $2"; point down; point up; sleep 0.15; }
key() { wtype -k "$1"; sleep 0.2; }
ctrl() { wtype -M ctrl -k "$1" -m ctrl; sleep 0.2; }
at() { files | NAME="$1" python3 -I -c 'import os,re,sys; m=re.search(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); print(m.group(1), m.group(2)) if m else print("")'; }
spot() { # part: its place, waited for
  for _ in $(seq 30); do read -r X Y <<<"$(at "$1")"; [ -n "${X:-}" ] && return 0; sleep 0.1; done
  fail "no part $1 in $(files | cut -c1-500)"
  return 1
}
press() { spot "$1" && click "$X" "$Y"; }
rowat() { grep '^menu:' "$now" | tail -1 | R="$1" python3 -I -c 'import os,re,sys; s=sys.stdin.read(); m=re.search(r"\[row "+re.escape(os.environ["R"])+r"(?:…)? (-?\d+),(-?\d+)\]", s); print(m.group(1), m.group(2)) if m and "open true" in s else print("")'; }
menu_open() { grep '^menu:' "$now" | tail -1 | grep -q 'open true'; }
on() { # part: the menu of that file
  sleep 0.35
  spot "$1" || return 1
  point "to $X $Y"; point rdown; point rup
  for _ in $(seq 30); do menu_open && { sleep 0.35; return; }; sleep 0.1; done
  fail "no menu on $1"
}
ground() { # the menu of the bare ground, under the last row
  sleep 0.35
  spot "$1" || return 1
  Y=$(files | python3 -I -c 'import re,sys; m=re.search(r"size \d+x(\d+) at -?\d+,(-?\d+)", sys.stdin.read()); print(int(m[2]) + int(m[1]) - 70)')
  point "to $X $Y"; point rdown; point rup
  for _ in $(seq 30); do menu_open && { sleep 0.35; return; }; sleep 0.1; done
  fail "no menu on the ground"
}
row() { # the menu's row of that name
  local x y
  for _ in $(seq 20); do read -r x y <<<"$(rowat "$1")"; [ -n "${x:-}" ] && break; sleep 0.1; done
  [ -n "${x:-}" ] || { fail "no row $1: $(grep '^menu:' "$now" | tail -1 | cut -c1-600)"; key Escape; return 1; }
  click "$((x + 20))" "$((y + 8))"
  sleep 0.2
}
subrow() { # row, row of its submenu
  row "$1" || return 1
  local x y
  read -r x y <<<"$(grep '^menu:' "$now" | tail -1 | R="$2" python3 -I -c 'import os,re,sys; m=re.search(r"\[sub "+re.escape(os.environ["R"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); print(m.group(1), m.group(2)) if m else print("")')"
  [ -n "${x:-}" ] || { fail "no row $2 under $1"; key Escape; return 1; }
  click "$((x + 20))" "$((y + 8))"
  sleep 0.2
}
shot() { sleep 0.5; grim "$out/$name-$1.png"; }
clip() { timeout 2 wl-paste "$@" 2>/dev/null; }
holds() { [ "$(clip -n)" = "$1" ]; }
clip_has() { clip -t text/uri-list | grep -qF "$1"; }
in_file() { grep -qF -- "$1" "$2"; }
trash=$XDG_DATA_HOME/Trash/files
mac=; [ "$look" = Skylight ] || mac=1
w() { [ -n "$mac" ] && echo "$1" || echo "$2"; } # the look's word

OMAPLANE_FILES_MOUNTS=$S/mounts build/desk --demo-sound --stats --app-wait 2 --preset "$look" ${NIGHT:+--night} --do 'app.close console' --do "files.open $D" >"$now" 2>&1 &
desk=$!
says "it opens" ' ready view '
sleep 0.5
ctrl 2; says "list" ' view list '

if [ "$part" = 1 ]; then
echo "the file's menu"
zip=$D/$(w alpha.txt alpha).zip
on file:alpha.txt; row "$(w 'Compress' 'Compress to ZIP file')"; until_ "Compress" test -f "$zip"
until_ "the zip holds it" sh -c "bsdtar -tf '$zip' | grep -qx alpha.txt"
on "file:${zip##*/}"; row "$(w 'Uncompress' 'Extract All')"; until_ "Extract" in_file alpha "$D/$(w 'alpha 2.txt' alpha/alpha.txt)"
ctrl z; until_ "and undone" test ! -e "$D/$(w 'alpha 2.txt' alpha)"
until_ "the zip stays" test -f "$zip"
if [ -n "$mac" ]; then
  sleep 0.6; spot "file:${zip##*/}" && { point "to $X $Y"; point down; point up; point down; point up; }
  until_ "a double click unpacks" test -f "$D/alpha 2.txt"; ctrl z
fi
on file:alpha.txt; row "$(w 'Make Alias' 'Create shortcut')"; until_ "an alias" sh -c "find '$D' -maxdepth 1 -type l | grep -q ."
echo "    the alias: $(find "$D" -maxdepth 1 -type l -printf '%f -> %l')"
on file:alpha.txt; row "$(w 'Copy as Pathname' 'Copy as path')"; until_ "Copy as path" holds "$D/alpha.txt"
on file:bravo.txt; row Copy; until_ "Copy" clip_has "bravo.txt"
on file:bravo.txt; row Cut; until_ "Cut" sh -c "timeout 2 wl-paste -t x-special/gnome-copied-files | head -1 | grep -qx cut"
on file:bravo.txt; row Share; until_ "Share" in_file "file $D/bravo.txt" "$S/shared"
press file:alpha.txt
spot file:bravo.txt && { wtype -M ctrl -s 100; click "$X" "$Y"; wtype -m ctrl; }
on file:bravo.txt; row Share; until_ "Share of two" in_file "$D/alpha.txt $D/bravo.txt" "$S/shared"
on file:charlie.txt; row Duplicate; until_ "Duplicate" test -f "$D/charlie copy.txt"
on file:charlie.txt; row Rename; says "Rename opens the name" 'renaming <charlie.txt>'
ctrl a; wtype 'a/b'; key Return; says "a name with a slash stays in its box" 'renaming <charlie.txt>'
ctrl a; wtype 'alpha.txt'; key Return; says "and one that is taken" 'renaming <charlie.txt>'
key Escape
on file:delta.txt; row "$(w 'Move to Trash' 'Delete')"; until_ "to the trash" test -f "$trash/delta.txt"
ctrl z; until_ "and undone" test -f "$D/delta.txt"
on file:delta.txt; row "$(w 'Get Info' 'Properties')"; shot info; ctrl w
sleep 0.3
on file:delta.txt; row "Quick Look"; until_ "Quick Look" sh -c "grep '^quick:' '$now' | tail -1 | grep -q delta"; key Escape
on file:delta.txt; row Open; until_ "Open" in_file delta.txt "$S/opened"
on file:sunset.png; row "Open in default program"; until_ "Open in default program" in_file sunset.png "$S/opened"
on file:sunset.png; row "$(w 'Resize Pictures' 'Resize pictures')"; shot resize; key Escape
on file:echo.txt; row "Open With" && { shot openwith; key Escape; key Escape; }
on file:Projects; row "Open in New Tab"; says "Open in New Tab" "folder <$D/Projects> size.*tab 2/2|folder <$D/Projects>.*tab 2/2"; ctrl w
says "the tab closed" "folder <$D> size"
on file:Projects; row Open; says "Open goes into a folder" "folder <$D/Projects>"; press back; says "back" "folder <$D>"

echo "the ground's menu"
ground file:sunset.png; row "New Folder"; until_ "New Folder" test -d "$D/untitled folder"; key Escape
if [ -z "$mac" ]; then ground file:sunset.png; row "New Text Document"; until_ "New Text Document" sh -c "ls '$D' | grep -qi 'text document'"; key Escape; fi
ground file:sunset.png; row Paste; until_ "Paste of what was cut moves nothing onto itself" test -f "$D/bravo.txt"
on file:echo.txt; row Copy
press side:downloads; says "downloads" "folder <$H/Downloads>"
ctrl v; until_ "copied there" test -f "$H/Downloads/echo.txt"
on file:echo.txt; row Cut; press side:documents; says "documents" "folder <$D>"
on file:Projects; key Escape
press file:Projects; key Return
[ -n "$mac" ] && { key Escape; ctrl o; }
says "into Projects" "folder <$D/Projects>"
ground file:inner.txt; row Paste; until_ "Paste" test -f "$D/Projects/echo.txt"
until_ "and moved, being cut" test ! -e "$H/Downloads/echo.txt"
press side:documents; says "documents" "folder <$D>"
ground file:sunset.png; row "As Icons"; says "As Icons" ' view icons '
ground file:sunset.png; row "As List"; says "As List" ' view list '
if [ -n "$mac" ]; then ground file:sunset.png; row "As Columns"; says "As Columns" ' view columns '; ctrl 2; fi
if [ -n "$mac" ]; then ground file:sunset.png; subrow "Icon Size" Large; says "Icon Size" ' view icons '; ground file:sunset.png; subrow "Icon Size" Medium; ctrl 2; fi
ground file:sunset.png; row "Show Hidden Files"; ground file:sunset.png; row "Hide Hidden Files"
ground file:sunset.png; row "$(w 'Get Info' 'Properties')"; shot info-folder; ctrl w
sleep 0.3
ground file:sunset.png; row "New Window"; says "New Window" '\{[0-9]+ ready .*;\{[0-9]+ ready'; ctrl w
sleep 0.4

elif [ "$part" = 2 ]; then
echo "the bar's menus"
if [ -n "$(at view-menu)" ]; then
  press view-menu; row "$(w Icons 'Medium icons')"; says "View: Icons" ' view icons '
  [ -n "$mac" ] || { press view-menu; row "Large icons"; says "View: Large icons" ' view icons '; press view-menu; row "Medium icons"; }
  press view-menu; row Details; says "View: Details" ' view list '
  press view-menu; row "Show hidden items"; press view-menu; row "Hide hidden items"
fi
if [ -n "$(at sort)" ]; then
  for r in "Date Modified" Size Kind Name; do press sort; row "$r"; sleep 0.3; done
  press sort; row Size; sleep 0.5; press view-icons; says "the first press after a menu is taken" ' view icons '; press view-list
fi

if [ -n "$(at group)" ]; then
  shot toolbar
  press group; row Kind; says "Group key: by kind" 'groups <Folder\|'
  press group; row None; sleep 0.5
  files | grep -q 'groups <' && fail "Group key: None leaves headings" || echo "  ok: Group key: None"
  press group; subrow "Sort by" Size; sleep 0.5; press view-icons; says "Group key: a sort under it" ' view icons '; shot toolbar-icons
  press group; subrow "Sort by" Name; press view-list
fi

press more; row "New Folder"; until_ "More: New Folder" sh -c "ls -d '$D'/untitled* >/dev/null"; says "its name is typed" 'renaming <untitled'; key Escape
press more; row "$(w 'New Tab' 'Open new tab')"; says "More: new tab" 'tab 2/2'; ctrl w
press more; row "Select All"; says "More: Select All" 'picked ([0-9]{2}|[5-9]) '
key Escape
press file:alpha.txt; press more; row "$(w 'Copy as Pathname' 'Copy as path')"; until_ "More: copy path" holds "$D/alpha.txt"
press more; row "$(w 'Move to Trash' 'Delete')"; until_ "More: to the trash" test -f "$trash/alpha.txt"; ctrl z
until_ "and undone" test -f "$D/alpha.txt"
press file:alpha.txt; press more; row "$(w 'Get Info' 'Properties')"; shot info-more; ctrl w
sleep 0.3
if [ -n "$(at new-folder)" ] && [ -z "$mac" ]; then
  press new-folder; row "Folder"; until_ "New: Folder" sh -c "ls -d '$D'/*older* | wc -l | grep -qx 2"; key Escape
  press new-folder; row "Text Document"; until_ "New: Text Document" sh -c "ls '$D' | grep -qi 'text document'"; key Escape
fi

if [ "$look" = Glass ]; then
  echo "inside an open folder"
  press tri:Projects
  on file:Projects/inner.txt; row Compress; until_ "Compress inside" test -f "$D/Projects/inner.txt.zip"
  on file:Projects/inner.txt; row "Make Alias"; until_ "alias inside" sh -c "find '$D/Projects' -type l | grep -q ."
  on file:Projects/inner.txt; row "Copy as Pathname"; until_ "path inside" holds "$D/Projects/inner.txt"
  echo "recents"
  on file:delta.txt; row Open
  press side:recents; says "Recents" 'folder <recents:>'
  on "file:$D/delta.txt"; row "Show in Enclosing Folder"; says "its folder" "picked 1 .*folder <$D>"
  press side:recents; says "Recents" 'folder <recents:>'
  on "file:$D/delta.txt"; row "Move to Trash"; until_ "trash from Recents" test -f "$trash/delta.txt"
  ctrl z; until_ "and undone" test -f "$D/delta.txt"
  press side:documents; says "documents" "folder <$D>"
  echo "dragged from an open folder to another window"
  in_() { files | F="$1" N="$2" python3 -I -c 'import os,re,sys
for s in sys.stdin.read().split(";"):
    if "folder <"+os.environ["F"]+">" not in s: continue
    if os.environ["N"]=="bar":
        m=re.findall(r"size (\d+)x(\d+) at (-?\d+),(-?\d+)", s)
        print(int(m[-1][2])+330, int(m[-1][3])-14) if m else print("")
    else:
        m=re.search(r"\["+re.escape(os.environ["N"])+r" (-?\d+),(-?\d+)\]", s)
        print(m.group(1), m.group(2)) if m else print("")
    break'; }
  sleep 0.6
  read -r x y <<<"$(in_ "$D" bar)"
  point "to $x $y"; point down; point "to 900 500"; point "to 1 500"; sleep 0.5; point up; sleep 0.8
  ctrl n; says "a second window" '\{[0-9]+ ready .*;\{[0-9]+ ready'
  sleep 0.6
  read -r x y <<<"$(files | python3 -I -c 'import re,sys; m=re.findall(r"size (\d+)x(\d+) at (-?\d+),(-?\d+)", sys.stdin.read())[-1]; print(int(m[2])+330, int(m[3])-14)')"
  point "to $x $y"; point down; point "to 1500 500"; point "to 1919 500"; sleep 0.5; point up; sleep 0.8
  read -r x y <<<"$(files | python3 -I -c 'import re,sys; print(*re.findall(r"\[side:downloads (-?\d+),(-?\d+)\]", sys.stdin.read())[-1])')"
  click "$x" "$y"; says "on Downloads" "folder <$H/Downloads>"
  sleep 0.6
  read -r x y <<<"$(in_ "$D" file:Projects/inner.txt)"
  [ -n "${x:-}" ] || { press tri:Projects; sleep 0.6; read -r x y <<<"$(in_ "$D" file:Projects/inner.txt)"; }
  read -r u v <<<"$(in_ "$H/Downloads" ground-hit)"
  point "to $x $y"; point down; point "to $((x + 8)) $((y + 8))"; point "to $u $v"; sleep 0.4; shot drag; point up
  until_ "dragged from an open folder to another window" test -f "$H/Downloads/inner.txt"
  until_ "and gone from there" test ! -e "$D/Projects/inner.txt"
  ctrl z; until_ "and undone" test -f "$D/Projects/inner.txt"
  ctrl w; sleep 0.5
fi

if [ "$look" = Skylight ]; then
  echo "the Details key"
  press details; says "Details turns the pane on" 'pane <[^>]'; shot details-key
  press details; sleep 0.5
  files | grep -q 'pane <' && fail "Details leaves the pane" || echo "  ok: and off"
  on file:alpha.txt && { grep '^menu:' "$now" | tail -1 | grep -q '\[row Cut ' && grep '^menu:' "$now" | tail -1 | grep -q '\[row Share ' && echo "  ok: the keys over the file's menu" || fail "no keys over the file's menu"; shot menu-keys; key Escape; }
  echo "the Home page"
  press file:bravo.txt; ctrl o
  press side:start; says "Home page" 'folder <start:>'
  spot quick:documents && spot "file:$D/bravo.txt"; shot home-page
  on "file:$D/bravo.txt"; row "Copy as path"; until_ "Home: copy path" holds "$D/bravo.txt"
  ctrl f; wtype zzz; says "a search there finds nothing by a wrong name" 'items 0 '; key Escape
  ctrl f; wtype brav; says "and the recent file by its name" 'items 1 '; shot home-search; key Escape
  press quick:documents; says "a pinned tile goes there" "folder <$D>"
  press side:start; says "Home page again" 'folder <start:>'
  press side:home; says "the home folder is a press away" "folder <$H>"
  wtype -M ctrl -k n -m ctrl; sleep 0.6; ctrl w
fi

echo "the bin's own window"
press side:trash; says "the bin" 'Trash/files>'
mkdir -p "$trash" "$XDG_DATA_HOME/Trash/info"
echo binned >"$trash/made.txt"; printf '[Trash Info]\nPath=%s\nDeletionDate=2027-01-01T00:00:00\n' "$D/made.txt" >"$XDG_DATA_HOME/Trash/info/made.txt.trashinfo"
on file:made.txt; row "$(w 'Put Back' 'Restore')"; until_ "Put Back" test -f "$D/made.txt"
echo more >"$trash/more.txt"; sleep 0.8; ground file:more.txt; row "$(w 'Empty' 'Empty Recycle Bin')"; shot empty; key Escape

elif [ "$part" = 3 ]; then
echo "a folder held over by a dragged file opens"
take() { sleep 0.6; spot "$1" || return 1; point "to $X $Y"; point down; point "to $((X + 8)) $((Y + 8))"; }
over() { spot "$1" && point "to $X $Y"; }
take file:delta.txt; over file:Projects; says "held over in the list, it opens" "folder <$D/Projects>"; shot sprung; point up
until_ "let go, it is in what opened" test -f "$D/Projects/delta.txt"
until_ "and gone from where it was" test ! -e "$D/delta.txt"
ctrl z; until_ "and undone" test -f "$D/delta.txt"
press side:documents; says "documents" "folder <$D>"
take file:delta.txt; over side:downloads; says "held over in the column, it opens" "folder <$H/Downloads>"; key Escape; point up; sleep 0.8
until_ "Escape puts nothing anywhere" sh -c "test -f '$D/delta.txt' && test ! -e '$H/Downloads/delta.txt'"
press side:documents; says "documents" "folder <$D>"
ctrl 1; says "icons" ' view icons '
take file:echo.txt; over file:Projects; says "held over in the icons, it opens" "folder <$D/Projects>"; key Escape; point up
press side:documents; says "documents" "folder <$D>"
ctrl 2; says "list" ' view list '

echo "Group by"
touch -d '3 days ago' "$D/alpha.txt" "$D/bravo.txt"
touch -d '400 days ago' "$D/charlie.txt"
ground file:sunset.png; subrow "Group by" Kind; says "by kind" 'groups <Folder\|'; shot group-kind
ground file:sunset.png; subrow "Group by" "Date Modified"; says "by date" 'groups <Today\|Previous 7 Days\|[0-9]{4}>'; shot group-date
press file:sunset.png; key Down; if [ -n "$mac" ]; then key Return; else key F2; fi; says "Down crosses a heading" 'renaming <alpha\.txt>'; key Escape
ctrl 1; says "icons, still grouped" ' view icons .*groups <Today'; shot group-icons
ground file:sunset.png; subrow "Group by" Size; says "by size" 'groups <Under 1 MB'
ground file:sunset.png; subrow "Group by" None; ctrl 2; sleep 0.5
files | grep -q 'groups <' && fail "None leaves headings" || echo "  ok: None"

if [ "$look" = Glass ]; then
  echo "tags from the window"
  tagged() { [ "$(python3 -I -c 'import os,sys; print(os.getxattr(sys.argv[1], "user.xdg.tags").decode())' "$1" 2>/dev/null)" = "$2" ]; }
  dot() { # a dot of the menu, by its tag
    local x y
    for _ in $(seq 20); do read -r x y <<<"$(rowat "$1")"; [ -n "${x:-}" ] && break; sleep 0.1; done
    [ -n "${x:-}" ] || { fail "no dot $1: $(grep '^menu:' "$now" | tail -1 | cut -c1-600)"; key Escape; return 1; }
    click "$x" "$y"; sleep 0.3
  }
  was=$(stat -c '%y %s' "$D/bravo.txt")
  on file:bravo.txt; shot tag-menu; dot Red; until_ "a dot of the file's menu puts the tag on" tagged "$D/bravo.txt" Red
  on file:bravo.txt; dot Blue; until_ "and another beside it" tagged "$D/bravo.txt" Red,Blue
  shot tag-dots
  press file:bravo.txt; says "the chosen row's two dots each have a ring" 'rings 2'; shot tag-rings
  press file:alpha.txt; sleep 0.3; files | grep -q ' rings ' && fail "a ring stays off the chosen row" || echo "  ok: and no other row's"
  ctrl z; until_ "Undo takes it back" tagged "$D/bravo.txt" Red
  press file:bravo.txt; press tag; shot tag-key; dot Red; until_ "the tag key takes it off" tagged "$D/bravo.txt" ""
  ctrl z; until_ "and undone" tagged "$D/bravo.txt" Red
  until_ "nothing else of the file changes" sh -c "[ \"\$(stat -c '%y %s' '$D/bravo.txt')\" = '$was' ] && grep -qx bravo '$D/bravo.txt'"
fi

else
echo "the preview pane"
turn() { wtype -M "$(w ctrl alt)" -M shift -k p -m shift -m "$(w ctrl alt)"; sleep 0.3; }
if [ -n "$mac" ]; then turn; else press view-menu; row "Details pane"; fi
says "the pane says the folder" 'pane <Documents\|[0-9]+ items\|'
press file:alpha.txt; says "and the chosen file" "pane <alpha\.txt\|Plain Text Document . 6 bytes|pane <alpha\.txt\|Plain Text Document . 1 KB"
says "its rows" "pane <alpha.*\|$(w Information Details)\|Modified\|.*\|Where\|Documents"
spot file:bravo.txt && { wtype -M ctrl -s 100; click "$X" "$Y"; wtype -m ctrl; }
says "two, and their size together" 'pane <2 items\|(12 bytes|1 KB)>'
ctrl 1; says "in the icons too" ' view icons .* pane <2 items'; shot pane-icons
ctrl 2; press file:sunset.png; says "a picture" 'pane <sunset\.png\|Image . '; shot pane
turn; says "taken away again" ' view list '
files | grep -q 'pane <' && fail "the pane stays" || echo "  ok: gone"
press side:documents; says "documents" "folder <$D>"

echo "the column's bookmarks"
marks=$XDG_CONFIG_HOME/gtk-3.0/bookmarks
mkdir -p "${marks%/*}"
printf 'sftp://elsewhere/x Elsewhere' >"$marks"
on file:Projects; row "$(w 'Add to Sidebar' 'Pin to Quick access')"; until_ "added to the column" in_file "file://$D/Projects" "$marks"
until_ "the other line stays" sh -c "head -1 '$marks' | grep -qx 'sftp://elsewhere/x Elsewhere'"
press side:bookmark; says "its place goes there" "folder <$D/Projects>"; shot bookmark
press side:documents; says "documents" "folder <$D>"
on side:bookmark; shot bookmark-menu; row "$(w 'Remove from Sidebar' 'Unpin from Quick access')"; until_ "taken out" sh -c "! grep -q Projects '$marks'"
until_ "and only that line" sh -c "printf 'sftp://elsewhere/x Elsewhere\n' | cmp -s - '$marks'"

echo "tabs dragged"
windows() { files | grep -oE '\{[0-9]+ ready' | wc -l; }
one() { [ "$(windows)" = 1 ]; }
drag() { sleep 0.4; spot "$1" || return 1; point "to $X $Y"; point down; point "to $((X + 12)) $Y"; }
on file:Projects; row "Open in New Tab"; says "a second tab" "folder <$D/Projects>.*tab 2/2"
drag tab:1 && { spot tab:0; point "to $X $Y"; point up; }
says "dragged along the bar to the first place" "folder <$D/Projects>.*tab 1/2"
drag tab:0 && { spot tab:1; point "to $X $Y"; says "on its way" 'tab 2/2'; key Escape; point up; }
says "Escape puts it back" "folder <$D/Projects>.*tab 1/2"
drag tab:0 && { point "to 300 600"; point "to 150 300"; key Escape; point up; }
sleep 0.5; until_ "Escape outside makes no window" one
drag tab:0 && { point "to 300 600"; point "to 150 300"; point up; }
says "let go outside, a window of its own" '\{[0-9]+ ready .*;\{[0-9]+ ready'
sleep 0.8; shot torn
says "the tab left its window" "folder <$D> size.*folder <$D/Projects>|folder <$D/Projects>.*folder <$D> size"
files | grep -q 'tab [0-9]/' && fail "one tab each leaves no strip" || echo "  ok: one tab each"

fi
[ "$failed" = 0 ] && echo "files-menus: $name $part ok" || echo "files-menus: $name $part FAILED"
exit "$failed"
