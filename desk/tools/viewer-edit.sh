#!/usr/bin/env bash
# Editing a picture in the viewer, on made-up pictures, in a hidden sway: a turn, a flip, a cut by its frame and by a
# shape, straighten and the sliders by the pointer, "before" held, the edit's own undo, save a copy, undo it, replace,
# undo it, and the question before edits are dropped; the files are as they were at the end; pictures by day and
# night.
#   tools/viewer-edit.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out viewer-edit)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 150 "$PWD/tools/viewer-edit.sh" "$out" "${2:-glass}"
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
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "viewer-edit: not a scratch home"; exit 9; }
SWAYSOCK=$(find "$S" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK

P=$H/Pictures
mkdir -p "$P"
magick -size 2400x1600 gradient:skyblue-navy -fill seagreen -draw 'polygon 0,1600 800,700 1600,1600' -fill olivedrab -draw 'polygon 700,1600 1800,800 2400,1600' -fill gold -draw 'circle 2000,350 2000,500' -fill white -draw 'rectangle 100,100 500,260' -fill tomato -draw 'rectangle 2150,1350 2350,1550' -quality 92 "$P/1 hills.jpg"
magick -size 900x1400 gradient:plum-orange -fill white -draw 'rectangle 60,60 300,200' "$P/2 tall.png"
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
fail() { echo "viewer-edit: FAILED: $*"; failed=1; }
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
  for _ in $(seq 80); do last "${3:-viewer}" | grep -qE "$2" && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: wanted /$2/, got $(last "${3:-viewer}" | cut -c1-600)"
}
at() { last "$2" | NAME="$1" python3 -I -c 'import os,re,sys; m=re.search(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); print(m.group(1), m.group(2)) if m else print("")'; }
where() { # part, line: x y into $x $y
  for _ in $(seq 30); do read -r x y <<<"$(at "$1" "${2:-viewer}")"; [ -n "${x:-}" ] && return 0; sleep 0.1; done
  fail "no part $1 in $(last "${2:-viewer}" | cut -c1-600)"
  return 1
}
press() { where "$1" && click "$x" "$y"; }
drag() { point "to $1 $2"; point down; point "to $((($1 + $3) / 2)) $((($2 + $4) / 2))"; point "to $3 $4"; point up; sleep 0.3; }
shot() { sleep 0.8; grim "$out/$name-$1.png"; }
ready='edit ready '
copies() { find "$P" -name '*(Edited)*' | wc -l; }

start desk.log --do "viewer.open $P/1 hills.jpg"
says "the picture is shown" ' ready file <1 hills.jpg> '
shot day-view
press edit
says "Edit: the copy is read" "$ready"
shot day-adjust

press turn-right
says "a turn" "turns 1 .*undo 1"
says "shown turned" "$ready" 
press turn-left
says "and back" "turns 0 .*undo 2"
press flip
says "a flip" "flip true"
press undo-edit
says "the edit's own undo" "flip false .*undo 2 redo 1"
press redo-edit
says "and redo" "flip true .*undo 3 redo 0"
ctrl z
says "Ctrl+Z is the edit's" "flip false .*undo 2"

where sl-light && drag "$x" "$y" "$((x + 60))" "$y"
says "the light slider follows the pointer" "light [1-9][0-9]* .*undo 3"
where sl-saturation && drag "$x" "$y" "$((x - 50))" "$y"
says "and saturation" "saturation -[1-9]"
where sl-contrast && drag "$x" "$y" "$((x + 20))" "$y"
where sl-warmth && drag "$x" "$y" "$((x + 40))" "$y"
says "contrast and warmth" "contrast [1-9][0-9]* .*warmth [1-9]"
shot day-adjusted

# "before" is shown while M is held, and the edit again when it is let go
wtype -P m -s 2500 -p m &
held=$!
says "M held: before" "comparing true"
shot day-before
wait "$held"
says "let go: after" "comparing false"
where compare && { point "to $x $y"; point down; }
says "the key held: before" "comparing true"
point up
says "and after" "comparing false"

press crop
says "the cut is chosen" "framing true"
shot day-crop
press shape-2
says "a square" "crop [0-9]+,0,[0-9]+,100"
press shape-4
says "16 to 9" "crop 0,[0-9]+,100,[0-9]+"
press shape-0
press shape-2
where view && drag "$x" "$y" "$((x + 80))" "$y"
says "the frame is dragged" "crop 2[0-9],0,"
shot day-crop-square
where sl-straighten && drag "$x" "$y" "$((x + 20))" "$y"
says "straightened" "angle [1-9]"
shot day-straighten
press adjust
says "back to Adjust" "framing false"
says "shown cut" "$ready"
shot day-cut

# Escape asks, and the answer keeps or drops
key Escape
says "Escape asks before dropping edits" 'Discard the changes' front
shot day-ask
key Escape
says "Keep editing" "$ready"

press save
says "a copy is saved and shown" ' ready file <1 hills \(Edited\).jpg> '
[ "$(copies)" = 1 ] || fail "no copy"
[ -f "$P/1 hills.jpg" ] || fail "the original is gone"
identify -verbose "$P/1 hills (Edited).jpg" >"$out/copy-identify.txt"
shot day-saved
ctrl z
says "Ctrl+Z takes the copy back: the original again" ' ready file <1 hills.jpg> '
for _ in $(seq 30); do [ "$(copies)" = 0 ] && break; sleep 0.1; done
[ "$(copies)" = 0 ] && echo "  ok: the copy is gone" || fail "the copy is still there"

press edit
says "Edit again" "$ready"
press turn-right
says "turned" "turns 1"
press replace
says "replaced" ' ready file <1 hills.jpg> .*page 1600x2400 '
[ "$(find "$S/data/Trash/files" -type f 2>/dev/null | wc -l)" -ge 1 ] && echo "  ok: the old one is in the trash" || fail "nothing in the trash"
shot day-replaced
ctrl z
says "undone: the old one back" ' ready file <1 hills.jpg> .*page 2400x1600 '

# the next picture asks too
press edit
says "edit" "$ready"
press flip
key Right
says "the next picture asks first" 'Discard the changes' front
key Return
says "Enter keeps editing" "$ready"
key Right
says "asked again" 'Discard the changes' front
# (Tab changes the chosen key in either order of the two)
key Tab
key Return
says "Discard: the next one" ' ready file <2 tall.png> '
press edit
says "edit the tall one" "$ready"
press turn-right
ctrl w
says "closing asks too" 'Discard the changes' front
key Tab
key Return
says "closed" '^viewer: *$'

sums >"$S/after"
cmp -s "$S/before" "$S/after" || { fail "a file was changed"; diff "$S/before" "$S/after"; }
kill "$desk"; wait "$desk" 2>/dev/null; desk=

start night.log --night --do "viewer.open $P/1 hills.jpg"
says "by night" ' ready file <1 hills.jpg> '
press edit
says "edit by night" "$ready"
shot night-adjust
press crop
says "the cut by night" "framing true"
shot night-crop

grep -E 'panic|error:' "$out"/*.log | head -5
[ "$failed" = 0 ] && echo "viewer-edit: ok ($name), pictures in $out"
exit "$failed"
