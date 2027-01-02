#!/usr/bin/env bash
# An app's wallpaper, on Ebb in a hidden sway: chosen by the person's press, going on with the window closed, still
# while a maximised window covers it, back after a restart, gone when another wallpaper is chosen, and the former
# one left where the app cannot run. With `measure`, what it costs: pictures, card and processor time at rest.
#   tools/ebb-app.sh [OUT [glass|sky|plain [screens [measure]]]]
# shellcheck disable=SC2329  # `stop` is run by the trap
# shellcheck disable=SC2015
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out ebb-app)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  tools/pack-app.sh ../apps/ebb "$out" >/dev/null || exit 1
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 180 "$PWD/tools/ebb-app.sh" "$out" "${2:-glass}" "${3:-1}" "${4:-}"
fi
out=$1
case ${2:-glass} in
  sky) look=Skylight ;;
  plain) look=Moulded ;;
  *) look=Glass ;;
esac
screens=${3:-1}
name=${2:-glass}-$screens
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache XDG_CONFIG_HOME=$S/home/.config XDG_STATE_HOME=$S/home/.state
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "ebb-app: not a scratch home"; exit 9; }
mkdir -p "$HOME/Applications" "$XDG_CONFIG_HOME"
cp "$out/Ebb.omaplane" "$HOME/Applications/"
if [ "${3:-1}" = 2 ]; then
  SWAYSOCK=$(ls "$XDG_RUNTIME_DIR"/sway-ipc.*.sock)
  export SWAYSOCK
  swaymsg -q create_output && swaymsg -q output "*" resolution 1920x1080 || echo "ebb-app: FAILED: no second screen"
  sleep 1
fi

mkfifo "$S/p.fifo"
"$out/pointer" <"$S/p.fifo" &
ptr=$!
exec 3>"$S/p.fifo"
log=$out/$name.log
# (a run into the same folder does not read the last one's lines)
rm -f "$log" "$out/act.log"
desk=0
start() {
  build/desk ${EBB_FLAGS:-} --demo-sound --stats --times --preset "$look" --agents all --do 'app.close console' "$@" >>"$log" 2>&1 &
  desk=$!
}
stop() {
  kill "$desk" 2>/dev/null; wait "$desk" 2>/dev/null
  tools/end-shells.sh >/dev/null 2>&1
  kill "$ptr" 2>/dev/null
}
trap stop EXIT
failed=0
fail() { echo "ebb-app: FAILED: $*"; failed=1; }
act() { timeout 20 build/desk "do" "$1" >>"$out/act.log" 2>&1 || fail "do $1"; sleep 0.5; }
point() { echo "$*" >&3; sleep 0.05; }
last() { grep "bundles:" "$log" | tail -1; }
wall() { last | grep -o 'wallpaper-app [^{]*' | tail -1; }
pictures() { wall | sed -n 's/.* pictures \([0-9]*\).*/\1/p'; }
# the middle of the part of that name, as x y
place() { grep "bundles:" "$log" | grep "p~$1 " | tail -1 | grep -o "\[p~$1 [-0-9]*,[-0-9]*" | tail -1 | sed 's/.* //; s/,/ /'; }
# presses the part of that name in the app's window
press() {
  local at
  # the part's place on the screen: a second screen lies to the right, and the pointer's 1920 are both's width
  at=$(grep "bundles:" "$log" | grep "p~$1 " | tail -1 | NAME="$1" N="$screens" python3 -I -c 'import os,re,sys
l=sys.stdin.read(); m=re.findall(r"\[p~"+os.environ["NAME"]+r" (-?\d+),(-?\d+)\]", l)
if m:
    x,y=map(int,m[-1]); x+=1920 if l.startswith("2.") else 0; print(x//int(os.environ["N"]),y)')
  [ -n "$at" ] || { fail "no part $1"; return; }
  point "to $at"; point down; point up; sleep 1
}
shot() { grim "$out/$name-$1.png" || fail "no picture $1"; }
# more pictures in two seconds, or none
goes() { local a; a=$(pictures); sleep 2; [ "$(pictures)" -gt "${a:-0}" ] 2>/dev/null; }
ticks() { local n=0 p; for p in "$@"; do n=$((n + $(awk '{print $14 + $15}' "/proc/$p/stat" 2>/dev/null || echo 0))); done; echo "$n"; }
under() { local p; for p in $(pgrep -P "$1"); do echo "$p"; under "$p"; done; }
runner() { local p; p=$(wall | sed -n 's/.* pid \([0-9]*\).*/\1/p'); [ "${p:-0}" -gt 0 ] && { echo "$p"; under "$p"; }; }
# ten seconds of a still desktop: pictures drawn, the card's ms a second, processor % of the desk and of the runner
measure() {
  local r d0 r0 from
  r=$(runner | tr '\n' ' ')
  from=$(wc -l <"$log"); d0=$(ticks "$desk")
  # shellcheck disable=SC2086
  r0=$(ticks $r)
  sleep 10
  # shellcheck disable=SC2086
  tail -n +"$from" "$log" | awk -v what="$name $1" -v d=$(($(ticks "$desk") - d0)) -v r=$(($(ticks $r) - r0)) -v hz="$(getconf CLK_TCK)" '
    /^wallpaper frame:/ { n++; card += $(NF - 1) }
    /^frame [0-9]/ { f++ }
    END { printf "%-28s frames/s %5.1f  card ms/s %6.2f (%4.2f a picture)  desk %5.1f%%  runner %5.1f%%\n", what, f / 10, card / 10000, n ? card / n / 1000 : 0, d * 10 / hz, r * 10 / hz }'
}

# with two screens the pointer reaches neither reliably: the choice is laid down as the desk keeps it
if [ "$screens" = 2 ]; then
  mkdir -p "$XDG_STATE_HOME/omaplane/apps"
  printf '%s\n0 \n' "$HOME/Applications/Ebb.omaplane" >"$XDG_STATE_HOME/omaplane/apps/wallpaper"
fi
start
for _ in $(seq 200); do last | grep -q '<Ebb>' && break; sleep 0.1; done
sleep 3
[ "${4:-}" = measure ] && { measure wash; measure wash; }
if [ "$screens" = 1 ]; then
  act "omaplane.app file=$HOME/Applications/Ebb.omaplane"
  sleep 2.5
  last | grep -q 'id <org.omaplane.ebb>' || fail "the window did not open"
  shot window
  [ -z "$(wall)" ] || fail "an app is the wallpaper unasked"
  # by its picture (Glass, no title bar): the window goes along
  if [ "$look" = Glass ]; then
    read -r x y <<<"$(place head)"
    point "to $x $y"; point down
    for n in 1 2 3 4 5; do point "to $((x - 40 * n)) $((y + 8 * n))"; done
    point up; sleep 1
    read -r x2 y2 <<<"$(place head)"
    [ $((x - x2)) -gt 150 ] && [ $((y2 - y)) -gt 20 ] || fail "the window is not moved by its picture: $x $y, $x2 $y2"
    shot moved
    # it is no window to fill a screen with
    id=$(last | grep -o '{[0-9]* ready id <org.omaplane.ebb>' | sed 's/{\([0-9]*\).*/\1/' | tail -1)
    timeout 20 build/desk "do" "app.maximize slab.$id on" 2>&1 | grep -q 'not maximised' || fail "it can be maximised"
  fi
  timeout 20 build/desk "do" "app.resize app=Ebb width=420 height=560" >>"$out/act.log" 2>&1; sleep 1
  # what does not fit is scrolled to, by the wheel over any row and by the bar at the right
  read -r x y <<<"$(place follow)"
  # (over the words beside the switch, which take no press)
  point "to $((x - 190)) $y"; sleep 0.3; point "wheel -3"; sleep 0.6
  read -r _ y2 <<<"$(place follow)"
  [ $((y - y2)) -gt 20 ] || fail "the wheel does not scroll: $y, $y2"
  shot scrolled
  # (the bar is 42 right of the middle of the switch)
  point "to $((x + 42)) $((y2 + 60))"; point down; point "to $((x + 42)) $((y2 > 345 ? y2 - 340 : 5))"; sleep 0.3; point up; sleep 0.6
  read -r _ y3 <<<"$(place follow)"
  [ $((y3 - y2)) -gt 20 ] || fail "the bar does not scroll back: $y2, $y3"
  timeout 20 build/desk "do" "app.resize app=Ebb width=420 height=756" >>"$out/act.log" 2>&1; sleep 1
  # the rows of the window, scrolled down (-) or back up
  read -r wx wy <<<"$(place follow)"
  scroll() { point "to $((wx - 190)) $wy"; point "wheel $1"; sleep 0.8; }
  press use
  [ -n "$(pictures)" ] || fail "no picture after the press"
  goes || fail "it does not move"
  shot chosen
  # what is chosen in the window reaches the wallpaper
  press pause
  sleep 1
  goes && fail "a pause in the window does not stop the wallpaper"
  press pause
  goes || fail "it does not go on after the pause"
  [ "${4:-}" = measure ] && measure "no grain"
  # the grain chosen in the window is laid over the wallpaper by the desk
  scroll -20
  press grain
  case "$(wall)" in *" grain 0 "*) fail "the grain does not reach the wallpaper" ;; esac
  shot grain
  # its grain is another in every picture of the film, and stands with the pause
  press pause
  sleep 0.5
  shot grain-stands; sleep 0.3; shot grain-stands2
  cmp -s <(magick "$out/$name-grain-stands.png" -crop 200x200+1500+600 rgb:-) <(magick "$out/$name-grain-stands2.png" -crop 200x200+1500+600 rgb:-) || fail "the grain moves in a pause"
  press pause
  sleep 0.5
  shot grain-moves; sleep 0.3; shot grain-moves2
  cmp -s <(magick "$out/$name-grain-moves.png" -crop 200x200+1500+600 rgb:-) <(magick "$out/$name-grain-moves2.png" -crop 200x200+1500+600 rgb:-) && fail "the grain does not move"
  [ "${4:-}" = measure ] && measure "with grain"
  # the weather chosen in the window falls over the wallpaper, and stops when none is chosen again
  scroll 20
  press weather-list; shot menu
  press weather-2
  case "$(wall)" in *"sky 2 "*) ;; *) fail "the snow chosen in the window does not fall" ;; esac
  sleep 2
  shot snow
  # a pause holds the snow where it is, and it goes on afterwards (a piece of the ground clear of the window)
  same() { cmp -s <(magick "$out/$name-$1.png" -crop 500x900+1380+60 rgb:-) <(magick "$out/$name-$2.png" -crop 500x900+1380+60 rgb:-); }
  press pause
  sleep 0.5
  shot snow-held; sleep 0.3; shot snow-held2
  same snow-held snow-held2 || fail "the snow goes on in a pause"
  press pause
  sleep 0.5
  shot snow-on; sleep 0.3; shot snow-on2
  same snow-on snow-on2 && fail "the snow does not go on after the pause"
  press weather-list; shot menu
  press weather-0
  case "$(wall)" in *"sky 2 "*) fail "the snow does not stop" ;; esac
  # follow the day asks for a place, and the clock is on the wallpaper while its switch is on
  press follow
  [ -n "$(place place-list)" ] || fail "no place to choose while it follows the day"
  shot follow
  press follow
  last | grep -q '<n-place=\|<n-amount=' && fail "a row stays after its choice is gone"
  scroll -30
  press clock
  wall | grep -q "clock '[0-9]" || fail "no clock on the wallpaper"
  shot clock
  press clock
  wall | grep -q "clock ''" || fail "the clock stays"
  scroll 30
  ebb=$(last | grep -o '{[0-9]* ready id <org.omaplane.ebb>' | sed 's/{\([0-9]*\).*/\1/' | tail -1)
  act "app.close slab.$ebb"
  goes || fail "it stops with the window closed"
  shot closed
  # a restart in place leaves no box behind: the boxes of the desk before end, and the new one collects them
  from=$(wc -l <"$log")
  timeout 20 build/desk "do" restart >>"$out/act.log" 2>&1 || fail "do restart"
  sleep 4
  tail -n +"$from" "$log" | grep -q "wallpaper-app running" || fail "no wallpaper after a restart in place"
  z=$(ps --ppid "$desk" -o stat= | grep -c '^Z')
  [ "$z" = 0 ] || fail "$z ended programs left uncollected after a restart in place"
else
  sleep 2
  goes || fail "it does not move"
  shot chosen
fi
if [ "${4:-}" = measure ]; then measure moving; measure moving; fi
# a window over the whole screen
kill "$desk"; wait "$desk" 2>/dev/null
start --app foot --app-wait 3
sleep 5
goes || fail "it does not come back after a restart"
shot back
act 'app.maximize slab.1 on'
sleep 2
if [ "${3:-1}" = 1 ]; then goes && fail "pictures are asked while a maximised window covers it"; fi
shot covered
if [ "${3:-1}" = 1 ]; then
  # and with a second window over the maximised one
  act "omaplane.app file=$HOME/Applications/Ebb.omaplane"
  sleep 2
  goes && fail "pictures are asked with a window over a maximised one"
  shot covered-over
  over=$(last | grep -o '{[0-9]* ready id <org.omaplane.ebb>' | sed 's/{\([0-9]*\).*/\1/' | tail -1)
  act "app.close slab.$over"
fi
if [ "${4:-}" = measure ]; then measure covered; measure covered; fi
act 'app.maximize slab.1 off'
sleep 1
goes || fail "it does not go on when uncovered"
if [ "${4:-}" = measure ]; then
  # rest and drift, as kept: measured in its first half minute, which is still
  kill "$desk"; wait "$desk" 2>/dev/null
  echo "1 6 1 0 1 0" >"$XDG_STATE_HOME/omaplane/apps/org.omaplane.ebb.state"
  start
  sleep 5
  measure resting; measure resting
fi
# another wallpaper chosen by the person ends it
act 'setting.set id=wallpaper.show value=1'
sleep 1
[ -z "$(wall)" ] || fail "it stays though another wallpaper was chosen"
shot other
grep -m3 "wallpaper's app stopped\|desk: wallpaper:" "$log"
[ $failed = 0 ] && echo "ebb-app: ok ($name), pictures in $out"
exit $failed
