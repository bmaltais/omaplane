#!/usr/bin/env bash
# Several files at once in the Files window, on a made-up home in a hidden sway: Rename's list and Resize Pictures
# (a sheet in Glass, a window in Skylight), with their undo; pictures of both by day and night.
#   tools/files-many.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out files-many)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 150 "$PWD/tools/files-many.sh" "$out" "${2:-glass}"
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
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "files-many: not a scratch home"; exit 9; }
SWAYSOCK=$(find "$S" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK

D=$H/Pictures/Trip
mkdir -p "$S/desktop" "$H/Desktop" "$H/Documents" "$H/Downloads" "$D"
for n in 1 2 3 4 5; do magick -size "$((300 + n * 20))x200" "gradient:navy-orange" "$D/IMG_000$n.jpg"; done
echo keep >"$D/Trip_0003.jpg.txt"
printf '%s\n' >"$S/mounts"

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
fail() { echo "files-many: FAILED: $*"; failed=1; }
start() { # log, more arguments
  local log=$1
  shift
  OMAPLANE_FILES_MOUNTS=$S/mounts build/desk --demo-sound --stats --app-wait 2 --preset "$look" --do 'app.close console' "$@" --do "files.open $folder" >"$out/$log" 2>&1 &
  desk=$!
  now=$out/$log
  says "it opens" ' ready view '
  sleep 0.5
}
point() { echo "$*" >&3; sleep 0.1; }
click() { point "to $1 $2"; point down; point up; sleep 0.25; }
key() { wtype -k "$1"; sleep 0.15; }
ctrl() { wtype -M ctrl -k "$1" -m ctrl; sleep 0.2; }
files() { grep '^files:' "$now" | tail -1; }
says() { # name, pattern
  for _ in $(seq 60); do files | grep -qE "$2" && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: wanted /$2/, got $(files | cut -c1-300)"
}
at() { files | NAME="$1" python3 -I -c 'import os,re,sys; m=re.search(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); print(m.group(1), m.group(2)) if m else print("")'; }
press() { # part
  local x y
  for _ in $(seq 30); do read -r x y <<<"$(at "$1")"; [ -n "${x:-}" ] && break; sleep 0.1; done
  [ -n "${x:-}" ] || { fail "no part $1 in $(files | cut -c1-600)"; return; }
  click "$x" "$y"
}
menu_on() { # part: the right button on it
  local x y
  read -r x y <<<"$(at "$1")"
  point "to ${x:-0} ${y:-0}"; point rdown; point rup; sleep 0.4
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
# Resize Pictures, from the menu of the file `$1`
resize_on() {
  local x y
  menu_on "$1"
  read -r x y <<<"$(grep '^menu:' "$now" | tail -1 | python3 -I -c 'import re,sys; m=re.search(r"\[row Resize [Pp]ictures\S* (-?\d+),(-?\d+)\]", sys.stdin.read()); print(m.group(1), m.group(2)) if m else print("")')"
  [ -n "${x:-}" ] || { fail "no Resize in the menu"; return; }
  click "$((x + 20))" "$((y + 8))"
}
sized() { # name, file, size
  there "$1" "$2"
  local got
  got=$(magick identify -format '%wx%h' "$2" 2>/dev/null)
  [ "$got" = "$3" ] || fail "$1: $2 is $got, wanted $3"
}
all_but_text() {
  ctrl a
  local x y held
  read -r x y <<<"$(at "file:Trip_0003.jpg.txt")"
  wtype -M ctrl -s 900 -m ctrl & held=$!
  sleep 0.2; click "${x:-0}" "${y:-0}"; wait "$held"
}

folder=$D
start desk.log
says "the folder is listed" "items 6 picked 0 "
ctrl 2
ctrl a
says "all are chosen" 'picked 6 '
# not the text file: it is taken out of the choice
x=; read -r x y <<<"$(at "file:Trip_0003.jpg.txt")"
wtype -M ctrl -s 900 -m ctrl & held=$!
sleep 0.2; click "${x:-0}" "${y:-0}"; wait "$held"
says "five pictures are chosen" 'picked 5 '
menu_on "file:IMG_0002.jpg"; shot day-menu; key Escape
key F2
says "F2 with several lists the names" 'rename <5 change 0 bad 0>'
shot day-rename-empty
wtype "IMG"; key Tab; wtype "Trip"
says "every name is listed, all can" 'rename <5 change 5 bad 0>'
shot day-rename
if [ "$look" = Glass ]; then
  press "rn-mode:2"; press "rn-field:3"; wtype "Holiday"
  says "a format: name and number" 'rename <5 change 5 bad 0>'
  press "rn-format:1"; shot day-format
  press "rn-mode:1"; press "rn-field:2"; wtype " (beach)"; shot day-add
  press "rn-mode:0"; says "the find fields are kept" 'rename <5 change 5 bad 0>'
else
  press rn-all; press rn-number; press "rn-casing:1"
  says "numbered and large letters" 'rename <5 change 5 bad 0>'
  shot day-rename-number
  press "rn-casing:0"; press rn-number
fi
# one name that is taken stops all of them
press "rn-field:1"; ctrl a; wtype "Trip"
press "rn-field:0"; ctrl a; wtype "IMG"
echo keep >"$D/Trip_0003.jpg"
says "a name that is there stops all" 'rename <5 change 4 bad 1>'
shot day-rename-taken
press rn-ok
sleep 0.5
there "and nothing is renamed" "$D/IMG_0001.jpg"
rm "$D/Trip_0003.jpg"
says "the name free again" 'rename <5 change 5 bad 0>'
press rn-ok
there "renamed" "$D/Trip_0005.jpg"
gone "all of them" "$D/IMG_0001.jpg"
says "and they stay chosen" 'picked 5 renaming <>'
shot day-renamed
ctrl z
there "undone in one step" "$D/IMG_0001.jpg"
gone "all of them back" "$D/Trip_0005.jpg"
says "still chosen" 'picked 5 '
ctrl y
there "done again" "$D/Trip_0001.jpg"
ctrl z
there "and back" "$D/IMG_0005.jpg"
key F2; says "open again" 'rename <5 '
key Escape
says "Esc leaves" 'picked 5 renaming <>'
# pictures made smaller: large ones, one standing, and one that is no picture
magick -size 1708x960 gradient:navy-orange "$D/IMG_0001.jpg"
magick -size 960x1708 gradient:teal-white "$D/IMG_0002.jpg"
echo "only words" >"$D/IMG_0006.png"
key F5
says "seven are listed" 'items 7 '
all_but_text
says "six chosen" 'picked 6 '
resize_on "file:IMG_0003.jpg"
says "the sizes are asked" ' resize '
shot day-resize
press rs-ok
sized "a copy beside it" "$D/IMG_0001 (Small).jpg" 854x480
sized "a standing one stays standing" "$D/IMG_0002 (Small).jpg" 480x854
sized "the last one too" "$D/IMG_0005 (Small).jpg" 854x427
sized "the old one is as it was" "$D/IMG_0001.jpg" 1708x960
says "the copies are chosen" 'picked 5 '
shot day-resized
ctrl z
gone "undone in one step" "$D/IMG_0001 (Small).jpg"
gone "all of them" "$D/IMG_0005 (Small).jpg"
# replacing: the old ones go to the trash first
x=; read -r x y <<<"$(at "file:IMG_0001.jpg")"; click "${x:-0}" "${y:-0}"
resize_on "file:IMG_0001.jpg"
press "rs-size:3"; press rs-replace
shot day-resize-own
press rs-ok
there "the old one is in the trash" "$XDG_DATA_HOME/Trash/files/IMG_0001.jpg"
sized "and the new one has its name" "$D/IMG_0001.jpg" 1024x576
ctrl z
for _ in $(seq 40); do [ ! -e "$XDG_DATA_HOME/Trash/files/IMG_0001.jpg" ] && break; sleep 0.1; done
sized "undo brings the old one back" "$D/IMG_0001.jpg" 1708x960
kill "$desk"; wait "$desk" 2>/dev/null; desk=

# many large ones: how far it is is said, and a stop keeps those made
folder=$H/Pictures/Big
mkdir -p "$folder"
magick -size 4000x3000 gradient:navy-orange "$folder/big01.jpg"
for n in $(seq -w 2 24); do cp "$folder/big01.jpg" "$folder/big$n.jpg"; done
copies() { find "$folder" -name '*(Small).jpg' | wc -l; }
start big.log
ctrl 2; ctrl a
resize_on "file:big01.jpg"
press rs-ok
says "it says how far it is" 'stop-copy'
grim "$out/$name-day-resizing.png"
press stop-copy
says "stopped" 'picked [0-9]+ renaming'
sleep 2
made=$(copies)
sleep 1
[ "$made" -ge 1 ] && [ "$made" -lt 24 ] && [ "$(copies)" = "$made" ] && echo "  ok: the stop keeps $made and makes no more" || fail "after the stop: $made then $(copies)"
ctrl z
for _ in $(seq 40); do [ "$(copies)" = 0 ] && break; sleep 0.1; done
[ "$(copies)" = 0 ] && echo "  ok: undo takes back those made" || fail "$(copies) copies left"
kill "$desk"; wait "$desk" 2>/dev/null; desk=
folder=$D

start night.log --night
ctrl 2; ctrl a
key F2
wtype "0"; key Tab; wtype "x"
says "by night" 'rename <7 change 7 bad 0>'
shot night-rename
key Escape
all_but_text
resize_on "file:IMG_0003.jpg"
says "the sizes by night" ' resize '
shot night-resize
key Escape
kill "$desk"; wait "$desk" 2>/dev/null; desk=

grep -E 'panic|refused|error:' "$out/desk.log" "$out/big.log" "$out/night.log" | head -5
[ "$failed" = 0 ] && echo "files-many: ok ($name), pictures in $out"
exit "$failed"
