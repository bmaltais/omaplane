#!/usr/bin/env bash
# A screenshot in the desk (src/shot*.blood), in a hidden sway with a home of its own, in Glass and in Skylight:
# asked for in the search; all of the screen, an area drawn, moved and pulled by a corner, and a window that
# another lies over; each saved picture against what was on the screen (grim), the clipboard's bytes against the
# file's, the small picture pressed, Escape. Pictures and logs go to OUT.
#   tools/shot.sh [OUT [LOOK...]]
# shellcheck disable=SC2329  # `stop` is run by the trap
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${SHOT_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out shot)}")
  mkdir -p "$out"
  shift $(($# > 0 ? 1 : 0))
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  status=0
  [ "$#" -gt 0 ] || set -- Glass Skylight
  for look in "$@"; do
    SHOT_INSIDE=1 timeout 150 tools/headless.sh "$PWD/tools/shot.sh" "$out" "$look" || status=1
  done
  echo "shot: pictures and logs in $out"
  exit "$status"
fi

out=$1
look=$2
n=${look,,}
S=${OMAPLANE_HEADLESS:-}
[ -n "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "shot: not a scratch home"; exit 9; }
export HOME=$S/home XDG_CACHE_HOME=$S/cache
mkdir -p "$HOME" "$S/made"
shots=$HOME/Pictures/Screenshots

magick -size 800x500 gradient:tomato-navy -fill gold -draw 'circle 200,200 200,300' -fill seagreen -draw 'rectangle 450,250 700,420' "$S/made/colours.png"

mkfifo "$S/p.fifo"
"$out/pointer" <"$S/p.fifo" &
ptr=$!
exec 3>"$S/p.fifo"
desk=
stop() {
  [ -z "$desk" ] || { kill "$desk" 2>/dev/null; wait "$desk" 2>/dev/null; }
  kill "$ptr" 2>/dev/null
}
trap stop EXIT
failed=0
fail() { echo "shot($look): FAILED: $*"; failed=1; }
log=$out/$n.log
until_() { # words to wait for, in the command's output
  for _ in $(seq 100); do
    "$@" >/dev/null 2>&1 && return 0
    sleep 0.1
  done
  return 1
}
ask() { timeout 30 build/desk "$@"; }
said() { grep '^shot:' "$log" | tail -1; }
is_said() { said | grep -q -- "$1"; }
wait_said() { until_ is_said "$1" || fail "waited for '$1', have '$(said)'"; }
point() { echo "$*" >&3; sleep 0.15; }
click() { point "to $1 $2"; point down; point up; sleep 0.2; }
drag() { point "to $1 $2"; point down; point "to $((($1 + $3) / 2)) $((($2 + $4) / 2))"; point "to $3 $4"; point up; }
key() { wtype -k "$1"; sleep 0.2; }
settle() { ask settled 8000 >/dev/null; sleep 0.3; }
# where the shot line has the key `$1`, as "X Y"
at() { said | sed -n "s/.* $1 \([0-9]*\),\([0-9]*\).*/\1 \2/p"; }
seen() { grim "$out/$n-$1.png"; }
# the chosen kind's key is drawn, in the accent: more blue than red beside its sign
chosen() { # picture, kind
  local x y c
  read -r x y <<<"$(at "$2")"
  c=$(magick "$1" -format "%[fx:int(255*p{$((x - 14)),$y}.b)-int(255*p{$((x - 14)),$y}.r)]" info:)
  [ "$c" -gt 60 ] || fail "the bar: the key '$2' does not show as chosen in $(basename "$1") ($c)"
}
newest() { find "$shots" -maxdepth 1 -name '*.png' -printf '%T@ %p\n' 2>/dev/null | sort -n | tail -1 | cut -d' ' -f2-; }
count() { find "$shots" -maxdepth 1 -type f 2>/dev/null | wc -l; }
has_count() { [ "$(count)" = "$1" ]; }
size() { magick identify -format '%wx%h' "$1"; }
# pixels that differ by more than a little
differ() { magick compare -metric AE -fuzz 3% "$1" "$2" null: 2>&1 | awk '{ printf "%d", $1 }'; }
same() { # what, picture, picture, how many pixels may differ (a clock that ticks)
  local d
  d=$(differ "$2" "$3")
  [ "$(size "$2")" = "$(size "$3")" ] || { fail "$1: $(size "$2") and $(size "$3")"; return; }
  [ "$d" -le "$4" ] || fail "$1: $d pixels differ"
}

build/desk --demo-sound --stats --agents all --app-wait 2 --preset "$look" --do 'app.close console' --do "viewer.open $S/made/colours.png" >"$log" 2>&1 &
desk=$!
until_ grep -q '^frame' "$log" || fail "no picture: $(tail -3 "$log")"
until_ grep -q '^viewer:.*colours' "$log" || fail "the viewer shows no picture"
settle
point "to 40 500"
settle

# asked for in the search, as the person does it; all of the screen
seen before
wtype -M logo -k space -m logo
sleep 0.4
wtype snip    # (a word of ours: an installed app may be called Screenshot)
sleep 0.5
seen search
key Return
wait_said '^shot: up'
[ "$failed" = 0 ] || exit 1
seen bar
read -r x y <<<"$(at screen)"
click "$x" "$y"
wait_said 'up screen'
seen screen-mode
chosen "$out/$n-screen-mode.png" screen
click 300 400
until_ has_count 1 || fail "no file for the screen: $(said)"
wait_said '^shot: thumb'
whole=$(newest)
settle
seen thumb
cp "$whole" "$out/$n-saved-screen.png"
same "the screen" "$out/$n-before.png" "$whole" 1500
[[ $(basename "$whole") =~ ^Screenshot\ [0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}\.[0-9]{2}\.[0-9]{2}(-[0-9]+)?\.png$ ]] || fail "the name: $(basename "$whole")"

# the clipboard: another program gets the file's very bytes, outside the desk and from an app on it
timeout 10 wl-paste -t image/png >"$out/$n-pasted.png" || fail "nothing to paste"
cmp -s "$whole" "$out/$n-pasted.png" || fail "what is pasted is not the file"
ask 'do' "app.start sh -c 'wl-paste -t image/png >$S/made/inside.png'" >/dev/null || fail "no program started on the plane"
until_ cmp -s "$whole" "$S/made/inside.png" || fail "a program on the plane does not paste the picture"
ask 'do' 'app.close slab.2' >/dev/null 2>&1
settle

# the small picture opens it in the viewer: a new one, the other has gone by now
ask 'do' 'shot screen' >/dev/null || fail "shot screen refused"
wait_said 'up screen'
key Return
wait_said '^shot: thumb'
last=$(newest)
read -r x y <<<"$(said | sed -n 's/^shot: thumb \([0-9]*\),\([0-9]*\)/\1 \2/p')"
click "$x" "$y"
until_ grep -qF "$(basename "$last")" "$log" || fail "the viewer does not show the one pressed"
ask 'do' "viewer.open $S/made/colours.png" >/dev/null
settle

# an area: drawn, moved by its middle, pulled by a corner, taken with Enter
point "to 40 500"
settle
seen before-area
ask 'do' 'shot area' >/dev/null || fail "shot area refused"
wait_said 'up area area 0,0 0x0'
drag 300 200 700 500
wait_said 'area 300,200 400x300'
drag 500 350 560 390
wait_said 'area 360,240 400x300'
drag 760 540 860 600
wait_said 'area 360,240 500x360'
drag 360 240 400 280
wait_said 'area 400,280 460x320'
seen area-mode
chosen "$out/$n-area-mode.png" area
had=$(count)
key Return
until_ has_count $((had + 1)) || fail "no file for the area: $(said)"
area=$(newest)
cp "$area" "$out/$n-saved-area.png"
magick "$out/$n-before-area.png" -crop 460x320+400+280 +repage "$out/$n-before-area-cut.png"
same "the area" "$out/$n-before-area-cut.png" "$area" 200

# a window that another lies over: brought to the front, then alone, its corners round
ask 'do' 'settings' >/dev/null
settle
settle
point "to 40 500"
settle
seen overlap
ask 'do' 'shot window' >/dev/null || fail "shot window refused"
wait_said 'up window'
# over what is seen of the viewer, right of the other
vx=1330 vy=500
point "to $vx $vy"
wait_said ' lit '
seen window-mode
chosen "$out/$n-window-mode.png" window
had=$(count)
lit=$(said | sed -n 's/.* lit \([0-9,]* [0-9]*x[0-9]*\).*/\1/p')
click $vx $vy
until_ has_count $((had + 1)) || fail "no file for the window: $(said)"
win=$(newest)
cp "$win" "$out/$n-saved-window.png"
settle
point "to 40 500"
settle
seen after-window
IFS=', x' read -r lx ly lw lh <<<"$lit"
[ "$(size "$win")" = "${lw}x$lh" ] || fail "the window: $(size "$win"), not ${lw}x$lh"
magick "$out/$n-after-window.png" -crop "${lw}x$lh+$lx+$ly" +repage "$out/$n-after-window-cut.png"
magick "$win" -alpha off "$out/$n-window-flat.png"
# (a toolbar's key pointed at, and the bars over a window's foot, which the picture is without)
same "the window" "$out/$n-after-window-cut.png" "$out/$n-window-flat.png" $((lw * lh / 50))
corner=$(magick "$win" -format '%[fx:p{0,0}.a]' info:)
[ "$corner" = 0 ] || fail "the window's corner is not see-through: $corner"

# Escape leaves, and nothing is taken
had=$(count)
ask 'do' 'shot' >/dev/null || fail "shot refused"
wait_said 'up window'
key Escape
until_ is_said 'shot: \(off\|thumb\)' || fail "Escape does not leave: $(said)"
[ "$(count)" = "$had" ] || fail "Escape took a picture"
# Omarchy's app for it, started with no picture, is the same
ask 'do' 'app.start omasnap.desktop' >/dev/null || fail "Omarchy's app refused"
wait_said 'up window'
key Escape
until_ is_said 'shot: \(off\|thumb\)' || fail "Escape does not leave: $(said)"
[ -z "$(find "$shots" -name '*.part' -print)" ] || fail "a part file stays"
grep -qi 'screenshot 20' "$XDG_STATE_HOME/omaplane/desk.log" 2>/dev/null && fail "a picture's name is in desk.log"
kill -0 "$desk" 2>/dev/null || fail "the desk ended: $(tail -5 "$log")"
grep -E '^desk: ' "$log" | head -5
[ "$failed" = 0 ] && echo "shot($look): ok"
exit "$failed"
