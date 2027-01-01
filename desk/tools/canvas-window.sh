#!/usr/bin/env bash
# The part `canvas` on the sample app Scribble, in a hidden sway: a line drawn with the pointer, both buttons, the
# switch to twice as large, Escape, a close in the middle of a stroke, and the times from the pointer to the picture.
#   tools/canvas-window.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
# shellcheck disable=SC2015
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out canvas-window)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  tools/pack-app.sh ../apps/scribble "$out" >/dev/null || exit 1
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 150 "$PWD/tools/canvas-window.sh" "$out" "${2:-glass}"
fi
out=$1
case ${2:-glass} in
  sky) look=Skylight ;;
  plain) look=Moulded ;;
  *) look=Glass ;;
esac
name=${2:-glass}
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache XDG_CONFIG_HOME=$S/home/.config XDG_STATE_HOME=$S/home/.state
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "canvas-window: not a scratch home"; exit 9; }
mkdir -p "$HOME/Applications" "$XDG_CONFIG_HOME"
cp "$out/Scribble.omaplane" "$HOME/Applications/"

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
fail() { echo "canvas-window: FAILED: $*"; failed=1; }
act() { timeout 20 build/desk "do" "$1" >>"$out/act.log" 2>&1 || fail "do $1"; timeout 20 build/desk settled >>"$out/act.log" 2>&1; }
point() { echo "$*" >&3; sleep 0.05; }
last() { grep "^$1:" "$log" | tail -1; }
settle() { timeout 20 build/desk settled >>"$out/act.log" 2>&1; sleep 0.4; }
# the middle of a part of the app's window, as `x y` on the screen
part() { last bundles | NAME="$1" python3 -I -c 'import os,re,sys
m=re.findall(r"\[p~"+os.environ["NAME"]+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); print(*m[-1]) if m else print("")'; }
shot() { grim "$out/$name-$1.png" || fail "no picture $1"; }
cpu() { awk '{print $14 + $15}' "/proc/$1/stat" 2>/dev/null || echo 0; }

for _ in $(seq 200); do last bundles | grep -q '<Scribble>' && break; sleep 0.1; done
sleep 3
b0=$(awk '{print $14 + $15}' /proc/$desk/stat); g0=$(grep -c '^frame ' "$log"); sleep 5
echo "before the app, 5 s at rest: desk $(( $(awk '{print $14 + $15}' /proc/$desk/stat) - b0 )) ticks, pictures drawn $(( $(grep -c '^frame ' "$log") - g0 ))"
act 'omaplane.app file=Scribble'
sleep 1
for _ in $(seq 40); do read -r cx cy <<<"$(part canvas)"; [ -n "${cx:-}" ] && break; sleep 0.1; done
[ -n "${cx:-}" ] || { fail "no canvas part: $(last bundles | cut -c1-400)"; grep -m5 'desk:' "$log"; head -c 600 "$out/act.log"; exit 1; }
echo "canvas part's middle at $cx,$cy"
# a wave with the left button, a straight line with the right
point "to $((cx - 180)) $cy"; point down
for i in $(seq 0 36); do point "to $((cx - 180 + i * 10)) $((cy + ( (i % 12 < 6 ? i % 12 : 12 - i % 12) - 3) * 18))"; done
point up
point "to $((cx - 150)) $((cy + 100))"; echo rdown >&3; sleep 0.05; point "to $((cx + 150)) $((cy + 100))"; echo rup >&3; sleep 0.3
settle; shot drawn
[ -s "$XDG_STATE_HOME/omaplane/apps/org.omaplane.sample.scribble.state" ] && echo "  (state kept)"

# the processor time of the app's runner: the one that descends from this desk, not another's
runner_of_desk() {
  local q up
  for q in $(pgrep -f '^/app/runner /app/file.omaplane'); do
    up=$q
    while [ "${up:-1}" -gt 1 ]; do
      [ "$up" = "$desk" ] && { echo "$q"; return; }
      up=$(awk '/^PPid:/{print $2}' "/proc/$up/status" 2>/dev/null)
    done
  done
}
# ten seconds of drawing, a motion every 4 ms or so as a mouse sends them: processor time of desk and runner
runner=$(runner_of_desk)
[ -n "$runner" ] || fail "no runner of this desk"
tick=$(getconf CLK_TCK)
# the runner has the standard three and the canvas from the desk (what else it holds it opened itself)
fds=$(for f in /proc/"$runner"/fd/*; do echo "${f##*/}:$(readlink "$f")"; done | tr '\n' ' ')
echo "  the runner's descriptors: $fds"
[[ $fds == *3:/memfd:omaplane-canvas* ]] || fail "no canvas on descriptor 3"
before=$(grep -c '^canvas: ' "$log")
# for comparison: the same motions over the canvas with no button held
for i in $(seq 0 3); do echo "sweep $((cx - 150)) $((cy - 60 + i * 8)) 300" >&3; done
sleep 0.3; d0=$(cpu "$desk"); sleep 4; d1=$(cpu "$desk")
awk -v d=$((d1 - d0)) -v hz="$tick" 'BEGIN{printf "moving with no button 4 s: desk %.1f%% of a core\n", 100*d/hz/4}'
sleep 2
before=$(grep -c '^canvas: ' "$log")
point "to $((cx - 150)) $((cy - 60))"; point down
for i in $(seq 0 7); do echo "sweep $((cx - 150)) $((cy - 60 + i * 8)) 300" >&3; done
sleep 0.3
d0=$(cpu "$desk"); r0=$(cpu "$runner"); t0=$(date +%s.%N); n0=$(grep -c '^canvas: ' "$log")
sleep 9
d1=$(cpu "$desk"); r1=$(cpu "$runner"); t1=$(date +%s.%N); n1=$(grep -c '^canvas: ' "$log")
sleep 2.5
point up; settle
awk -v d=$((d1 - d0)) -v r=$((r1 - r0)) -v n=$((n1 - n0)) -v t="$t0 $t1" -v hz="$tick" 'BEGIN{split(t,a," "); s=a[2]-a[1]; printf "drawing %.1f s: desk %.1f%% of a core, runner %.1f%%, %.0f pictures a second\n", s, 100*d/hz/s, 100*r/hz/s, n/s}'
grep '^canvas: ' "$log" | tail -n +$((before + 1)) | awk '{print $2}' | sort -n >"$out/$name-times.txt"
n=$(wc -l <"$out/$name-times.txt")
[ "$n" -gt 0 ] && echo "$n pictures; pointer to picture us: median $(sed -n "$(((n + 1) / 2))p" "$out/$name-times.txt"), 95% $(sed -n "$(((n * 95 + 99) / 100))p" "$out/$name-times.txt"), most $(tail -1 "$out/$name-times.txt")" || fail "no times"
grep '^picture: ' "$log" | tail -200 | awk '{sub("us,","",$3); p+=$3; c+=$6; n++} END {if (n) printf "a picture: processor %d us, card %d us\n", p/n, c/n}'
shot dense

# at rest
sleep 2
d0=$(cpu "$desk"); r0=$(cpu "$runner"); f0=$(grep -c '^frame ' "$log")
sleep 5
d1=$(cpu "$desk"); r1=$(cpu "$runner"); f1=$(grep -c '^frame ' "$log")
echo "at rest 5 s: desk $((d1 - d0)) ticks of $tick a second, runner $((r1 - r0)), pictures drawn $((f1 - f0))"

# Escape takes a stroke back
point "to $((cx - 100)) $((cy - 120))"; point down; point "to $((cx + 100)) $((cy - 100))"; shot before-escape
wtype -k Escape; point up; settle; shot after-escape

# twice as large
read -r tx ty <<<"$(part twice)"
[ -n "${tx:-}" ] && { point "to $tx $ty"; point down; point up; settle; shot twice; } || fail "no switch"

# closed in the middle of a stroke: the app hears its end and keeps
point "to $cx $cy"; point down; point "to $((cx + 40)) $((cy + 10))"
wtype -M ctrl -k w -m ctrl; sleep 0.8; point up
[ -e "/proc/$runner" ] && fail "the runner stayed after the window closed" || echo "  ok: the runner ended with its window"
grep -m5 'stopped\|not kept' "$log" && fail "the app stopped"
grep -m3 -i 'panic\|assert' "$log" && fail "the desk failed"
[ "$failed" = 0 ] && echo "canvas-window: ok ($name) -> $out"
exit "$failed"
