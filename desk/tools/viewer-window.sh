#!/usr/bin/env bash
# The viewer on made-up pictures, in a hidden sway: opened from the files window by a double press, on to the next
# and back, zoom by keys and wheel, a drag, a turn, its own size, a broken, an empty and a vanished file, the menu's
# way to the person's own program, a desktop icon (a flat desk); no file changed; pictures by day and night.
#   tools/viewer-window.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out viewer-window)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 150 "$PWD/tools/viewer-window.sh" "$out" "${2:-glass}"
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
# the person's own program is found as on any desktop, by the session's own files
export XDG_CURRENT_DESKTOP=X-Generic
H=$HOME
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "viewer-window: not a scratch home"; exit 9; }
SWAYSOCK=$(find "$S" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK

P=$H/Pictures
mkdir -p "$P" "$S/desktop"
magick -size 1600x900 gradient:skyblue-navy -fill seagreen -draw 'polygon 0,900 500,380 900,900' -fill olivedrab -draw 'polygon 400,900 1100,450 1600,900' -fill gold -draw 'circle 1300,200 1300,290' "$P/1 hills.png"
magick -size 900x1400 gradient:plum-orange -fill white -draw 'rectangle 60,60 300,200' "$P/2 tall.jpg"
magick -size 6000x4000 gradient:teal-khaki "$P/3 large.png"
magick -size 600x400 xc:none -fill tomato -draw 'circle 300,200 300,380' "$P/4 clear.png"
printf 'not a picture' >"$P/5 broken.png"
: >"$P/6 empty.png"
magick -size 90x60 xc:seagreen "$P/10 small.png"
echo notes >"$P/notes.txt"
cp "$P/1 hills.png" "$S/desktop/icon.png"
sums() { find "$P" "$S/desktop" -type f -print0 | sort -z | xargs -0 sha256sum; }
sums >"$S/before"
# a made-up program of the person's for pictures: it writes down what it was given
mkdir -p "$XDG_DATA_HOME/applications"
# shellcheck disable=SC2016  # (`$1` is the made-up program's own)
printf '#!/bin/sh\nprintf %%s "$1" >"%s/opened"\n' "$S" >"$S/their-own"
chmod +x "$S/their-own"
printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=Their Own' 'MimeType=image/png;' "Exec=$S/their-own %f" >"$XDG_DATA_HOME/applications/test-view.desktop"
printf '[Default Applications]\nimage/png=test-view.desktop\n' >"$XDG_CONFIG_HOME/mimeapps.list"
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
fail() { echo "viewer-window: FAILED: $*"; failed=1; }
start() { # log, more arguments
  local log=$1
  shift
  OMAPLANE_FILES_MOUNTS=$S/mounts build/desk --demo-sound --stats --app-wait 2 --preset "$look" --do 'app.close console' "$@" >"$out/$log" 2>&1 &
  desk=$!
  now=$out/$log
}
point() { echo "$*" >&3; sleep 0.1; }
click() { point "to $1 $2"; point down; point up; sleep 0.2; }
key() { wtype -k "$1"; sleep 0.2; }
ctrl() { wtype -M ctrl -k "$1" -m ctrl; sleep 0.2; }
last() { grep "^$1:" "$now" | tail -1; }
says() { # name, pattern, [which line]
  for _ in $(seq 60); do last "${3:-viewer}" | grep -qE "$2" && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: wanted /$2/, got $(last "${3:-viewer}" | cut -c1-400)"
}
at() { last "$2" | NAME="$1" python3 -I -c 'import os,re,sys; m=re.search(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); print(m.group(1), m.group(2)) if m else print("")'; }
where() { # part, line: x y into $x $y
  for _ in $(seq 30); do read -r x y <<<"$(at "$1" "$2")"; [ -n "${x:-}" ] && return 0; sleep 0.1; done
  fail "no part $1 in $(last "$2" | cut -c1-400)"
  return 1
}
field() { last viewer | sed -nE "s/.* $1 ([^ }]+).*/\\1/p"; }
shot() { sleep 0.6; grim "$out/$name-$1.png"; }

start desk.log --do "files.open $P"
says "the folder is listed" ' ready view ' files
sleep 0.5
if where "file:1 hills.png" files; then
  point "to $x $y"; point down; point up; point down; point up; sleep 0.2
fi
says "a double press on a picture opens the viewer" ' ready file <1 hills.png> at <1 of 7> page 1600x900 '
says "fitted, and no larger than the room" ' fit true '
shot day-viewer
key Right
says "the right arrow goes to the next" 'file <2 tall.jpg> at <2 of 7> page 900x1400 '
shot day-tall
key Right
says "a picture larger than the card takes is made smaller" 'file <3 large.png> .*page 6000x4000 pixels 4096x273[01] '
key Right
says "a see-through one" ' ready file <4 clear.png> at <4 of 7>'
shot day-clear
key Right
says "a broken file says so calmly" ' failed file <5 broken.png> .*why <This picture is damaged, or of a kind that cannot be read>'
shot day-broken
key Right
says "an empty one too" ' failed file <6 empty.png> .*why <This file is empty>'
key Right
says "numbers go by their number" 'file <10 small.png> at <7 of 7> .*scale 1000 '
key Right
says "and it stops at the end" 'file <10 small.png> at <7 of 7>'
key Home
says "Home: the first" 'file <1 hills.png> '
says "read" ' ready '
fitted=$(field scale)
ctrl plus
says "Ctrl plus zooms in" ' fit false '
[ "$(field scale)" -gt "$fitted" ] || fail "no larger: $(field scale) after $fitted"
ctrl minus
ctrl 1
says "its own size" ' scale 1000 '
shot day-actual
where view viewer && {
  point "to $x $y"; point down; point "to $((x - 60)) $((y - 20))"; point "to $((x - 120)) $((y - 40))"; point up; sleep 0.3
}
says "a drag moves it" ' off -[1-9][0-9]*,-?[0-9]+ '
ctrl 9
says "Ctrl+9 fits it again" " scale $fitted off 0,0 fit true "
where view viewer && { point "to $x $y"; point "wheel 3"; sleep 0.3; }
says "the wheel zooms in" ' fit false '
[ "$(field scale)" -gt "$fitted" ] || fail "the wheel: no larger"
point "wheel -12"; sleep 0.3
[ "$(field scale)" -lt "$fitted" ] || fail "the wheel: no smaller, $(field scale)"
ctrl 9
ctrl r
says "turned, for the view" ' ready .*page 900x1600 .*turns 1 '
shot day-turned
ctrl l
says "and back" ' ready .*page 1600x900 .*turns 0 '
rm "$P/10 small.png"
key End
says "a file that has gone says so" ' failed file <10 small.png> .*why <This picture is not there any more>'
key Left
says "and the others go on" 'file <6 empty.png> at <6 of 6>'
magick -size 90x60 xc:seagreen "$P/10 small.png"
sums >"$S/before"
key Home
says "back to the first" ' ready file <1 hills.png> '
ctrl w
says "Ctrl+W closes" '^viewer: *$'

kill "$desk"; wait "$desk" 2>/dev/null; desk=

# (a desk afresh for each: on a plane the view has followed the viewer away from the files window)
start keys.log --do "files.open $P"
says "the folder again" ' ready view ' files
sleep 0.5
where "file:4 clear.png" files && click "$x" "$y"
ctrl o
says "Ctrl+O opens it in the viewer" ' ready file <4 clear.png> '
kill "$desk"; wait "$desk" 2>/dev/null; desk=

# the menu's way to the person's own program
start menu.log --do "files.open $P"
says "the folder once more" ' ready view ' files
sleep 0.5
where "file:1 hills.png" files && { point "to $x $y"; point rdown; point rup; }
shot day-menu
says "the menu has it" 'row Open in default program ' menu
read -r x y <<<"$(last menu | sed -nE 's/.*\[row Open in default program (-?[0-9]+),(-?[0-9]+)\].*/\1 \2/p')"
click "${x:-0}" "${y:-0}"
for _ in $(seq 50); do [ -s "$S/opened" ] && break; sleep 0.1; done
if [ "$(cat "$S/opened" 2>/dev/null)" = "$P/1 hills.png" ]; then echo "  ok: Open in default program"; else fail "their own program got: $(cat "$S/opened" 2>/dev/null)"; fi
if last viewer | grep -q 'ready\|loading'; then fail "a viewer opened too"; else echo "  ok: and no viewer"; fi
kill "$desk"; wait "$desk" 2>/dev/null; desk=

# by night, and asked for by the action; and a desktop icon's picture
start night.log --night --do "viewer.open $P/1 hills.png"
says "viewer.open shows a file" ' ready file <1 hills.png> at <1 of 7>'
shot night-viewer
# (the toolbar's key, or the one at the side)
read -r x y <<<"$(at forward viewer)"
[ -n "${x:-}" ] || read -r x y <<<"$(at next viewer)"
click "${x:-0}" "${y:-0}"
says "a key of the window goes on" 'file <2 tall.jpg> '
key Left
key Left
sleep 0.2
for _ in 1 2 3 4; do key Right; done
says "the broken one by night" 'file <5 broken.png> '
shot night-broken
ctrl w
says "closed" '^viewer: *$'
# (a desk that is not flat has no icons on it)
if [ "$name" != plain ]; then
  where icon.png desktop && { point "to $x $y"; point down; point up; point down; point up; sleep 0.2; }
  says "a double press on a desktop icon's picture opens it" ' ready file <icon.png> '
fi

sums >"$S/after"
cmp -s "$S/before" "$S/after" || fail "a file was changed"
grep -E 'panic|error:' "$out"/*.log | head -5
[ "$failed" = 0 ] && echo "viewer-window: ok ($name), pictures in $out"
exit "$failed"
