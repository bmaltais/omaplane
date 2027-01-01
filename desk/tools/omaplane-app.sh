#!/usr/bin/env bash
# Apps in one file on the sample counter, in a hidden sway: listed, opened by name and from Files, pressed, typed at,
# copied from, kept, stopped and started again, two at once, themed by a file, and a desk without the runner.
#   tools/omaplane-app.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
# (an echo does not fail: `a && echo ok || fail` is an if here)
# shellcheck disable=SC2015
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out omaplane-app)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  [ -x build/omaplane-runner ] || ../runner/build.sh build/omaplane-runner || exit 1
  tools/pack-app.sh ../apps/counter "$out" >/dev/null || exit 1
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 150 "$PWD/tools/omaplane-app.sh" "$out" "${2:-glass}"
fi
out=$1
case ${2:-glass} in
  sky) look=Skylight file=skylight ;;
  plain) look=Moulded file=plain ;;
  *) look=Glass file=glass ;;
esac
name=${2:-glass}
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache XDG_CONFIG_HOME=$S/home/.config XDG_STATE_HOME=$S/home/.state
H=$HOME
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "omaplane-app: not a scratch home"; exit 9; }

A=$H/Applications
mkdir -p "$A" "$S/second" "$XDG_CONFIG_HOME"
cp "$out/Counter.omaplane" "$A/"
# a second app: the same program under another name, with a look of its own
(cd "$S/second" && unzip -q "$out/Counter.omaplane" && sed -i 's/^id = .*/id = "org.omaplane.sample.tally"/; s/^name = .*/name = "Tally"/; s/^resizable = .*/resizable = false/' app.toml \
  && mkdir -p looks && printf '[day.role.equals]\nfill = "#e8710a"\n[role.equals]\nshape = round\n[day.role.display]\nfill = "#101820"\nwords = "#ffffff"\n[box.keys]\ngap = 14\n' >"looks/$file.toml" && zip -qrX "$A/Tally.omaplane" .)
printf 'not a zip' >"$A/Broken.omaplane"
echo notes >"$A/notes.txt"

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
fail() { echo "omaplane-app: FAILED: $*"; failed=1; }
start() { # log, program, more arguments
  local log=$1 program=$2
  shift 2
  "$program" --demo-sound --stats --app-wait 2 --preset "$look" --agents all --do 'app.close console' "$@" >"$out/$log" 2>&1 &
  desk=$!
  now=$out/$log
}
halt() { kill "$desk"; wait "$desk" 2>/dev/null; desk=; }
act() { timeout 20 build/desk "do" "$1" >>"$out/act.log" 2>&1 || fail "do $1"; timeout 20 build/desk settled >>"$out/act.log" 2>&1; }
point() { echo "$*" >&3; sleep 0.1; }
click() { point "to $1 $2"; point down; point up; sleep 0.3; }
key() { wtype -k "$1"; sleep 0.25; }
last() { grep "^${1:-bundles}:" "$now" | tail -1; }
says() { # name, pattern, [which line]
  for _ in $(seq 60); do last "${3:-bundles}" | grep -qE "$2" && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: wanted /$2/, got $(last "${3:-bundles}" | cut -c1-600)"
}
# the nth window's parts only
at() { last "${3:-bundles}" | NAME="$1" N="${2:-1}" python3 -I -c 'import os,re,sys
s=sys.stdin.read(); m=re.findall(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", s); n=int(os.environ["N"])
print(*m[n-1]) if len(m)>=abs(n) else print("")'; }
press() { # part, [which window], [line]
  local x y
  for _ in $(seq 30); do read -r x y <<<"$(at "$1" "${2:-1}" "${3:-bundles}")"; [ -n "${x:-}" ] && break; sleep 0.1; done
  if [ -n "${x:-}" ]; then click "$x" "$y"; else fail "no part $1 in $(last "${3:-bundles}" | cut -c1-600)"; fi
}
shot() { sleep 0.7; grim "$out/$name-$1.png"; }

start desk.log build/desk
says "the apps of the folder, and no other file" 'apps <Broken> <Counter> <Tally>'
act 'omaplane.app file=Counter'
says "opened by name" ' ready id <org.omaplane.sample.counter> .*<display=0>'
shot day
press p~plus
says "a press" '<display=1>'
wtype '+'; sleep 0.3
says "a key" '<display=2>'
wtype -M ctrl -k c -m ctrl; sleep 0.4
[ "$(timeout 5 wl-paste -n)" = 2 ] && echo "  ok: Ctrl+C copies" || fail "the clipboard holds '$(timeout 5 wl-paste -n)'"
press p~tens
says "a switch" '<tens=Count in tens on>'
press p~plus
says "counting in tens" '<display=12>'
press p~clear
says "cleared, and remembered" '<display=0>.*<past0=12>'
shot history
press p~past0
says "a row chosen" '<display=12>'
act 'night on=true'
shot night
act 'night on=false'
# its own menu: in Glass a title of the top bar, elsewhere a sign in its title bar that opens the list
if [ "$look" = Glass ]; then
  for _ in $(seq 60); do grep -q "\[more [^]]*'Count'\]" "$now" && break; sleep 0.1; done
  grep -q "\[more [^]]*'Count'\]" "$now" && echo "  ok: its menu has a title" || fail "no title Count in the top bar"
else
  press p~~menus
  says "a sign in its title bar opens its menu" '\[row Count in tens ' menu
  shot menu
  key Escape
fi
act 'app.menu_row id=plus'
act 'app.menu_row id=minus'
act 'app.menu_row id=plus'
says "a row of its menu is chosen" '<display=22>'
act 'app.menu_row id=minus'
says "and another" '<display=12>'
wtype -M ctrl -k w -m ctrl; sleep 0.5
says "Ctrl+W closes" '^bundles: apps <Broken> <Counter> <Tally>$'
[ "$(cat "$XDG_STATE_HOME/omaplane/apps/org.omaplane.sample.counter.state")" = 12 ] && echo "  ok: state kept" || fail "no state kept"
act "omaplane.app file=$A/Counter.omaplane"
says "and given back" '<display=12>'
wtype '!'; sleep 0.5
says "a trap ends calmly" ' stopped .*why <the app.s own trap'
shot stopped
press '~again'
says "and it starts again" ' ready .*<display=12>'
act 'omaplane.app file=Tally'
says "two at once, the second with its look" 'id <org.omaplane.sample.counter> .*id <org.omaplane.sample.tally> '
shot two
# the second app's size is fixed: its edge gives no other, and it does not fill the screen
box() { timeout 20 build/desk see --json 2>/dev/null | python3 -I -c 'import json,sys
for p in json.load(sys.stdin)["parts"]:
    if p["kind"] == "window" and "Tally" in p["name"] + p["words"]: print(p["x"], p["y"], p["w"], p["h"]); break'; }
was=$(box)
read -r wx wy ww wh <<<"$was"
# (16: the rim round what is seen of a window)
edge=$((${wx:-0} + ${ww:-0} - 17)) half=$((${wy:-0} + ${wh:-0} / 2))
point "to $edge $half"; point down; point "to $((edge + 40)) $half"; point "to $((edge + 90)) $half"
held=$(box)
point up
read -r _ _ hw hh <<<"$held"
[ -n "$was" ] && [ "${hw:-}x${hh:-}" = "${ww}x${wh}" ] && echo "  ok: a fixed size is not dragged" || fail "a fixed window went from '$was' to '$held' in the hand"
timeout 20 build/desk "do" 'app.maximize app=Tally' >"$out/fixed.log" 2>&1
grep -q 'its size is fixed' "$out/fixed.log" && echo "  ok: nor does it fill the screen" || fail "maximised: $(cut -c1-200 "$out/fixed.log")"
[ "$(pgrep -fc '/app/runner /app/file.omaplane')" -ge 2 ] && echo "  ok: one process each" || fail "runners: $(pgrep -af /app/runner)"
act 'omaplane.app file=Broken'
says "a broken file says so" ' stopped .*why <not a zip>'
shot broken
halt
sleep 0.5

# a look's file of the person's, with a wrong value in it
mine=$XDG_CONFIG_HOME/omaplane/looks/apps/org.omaplane.sample.counter
mkdir -p "$mine"
printf '[day.role.operator]\nfill = "#2f6fd6"\n[place.keys]\nminus = [2, 0, 1, 1]\nplus = [0, 0, 1, 1]\n[role.display]\nsize = 60\n[box.keys]\ngap = 9000\n' >"$mine/$file.toml"
start themed.log build/desk
says "listed" 'apps <'
act 'omaplane.app file=Counter'
says "themed" ' ready '
grep -q "a wrong value: \[box.keys\] gap" "$now" && echo "  ok: the wrong value is said" || fail "nothing said of the wrong value"
read -r px _ <<<"$(at p~plus)"; read -r mx _ <<<"$(at p~minus)"
[ "${px:-9}" -lt "${mx:-0}" ] && echo "  ok: keys placed as the file says" || fail "plus at ${px:-?}, minus at ${mx:-?}"
shot themed
halt
sleep 0.5

# from Files
rm "$mine/$file.toml"
start files.log build/desk --do "files.open $A"
says "the folder in Files" ' ready view ' files
sleep 0.5
read -r x y <<<"$(at file:Counter.omaplane 1 files)"
if [ -n "${x:-}" ]; then point "to $x $y"; point down; point up; point down; point up; sleep 0.3; else fail "no file in $(last files | cut -c1-400)"; fi
says "a double press in Files opens it" ' ready id <org.omaplane.sample.counter> '
halt
sleep 0.5

# a desk with no runner beside it
mkdir -p "$S/bare/build"
cp build/desk "$S/bare/build/desk"
start bare.log "$S/bare/build/desk"
says "without the runner the desk starts and lists" 'apps <'
act 'omaplane.app file=Counter'
says "and the app says it cannot be run here" ' stopped .*why <An app in one file cannot be run here'
shot bare
halt

grep -E 'panic|error:' "$out"/*.log | head -5
[ "$failed" = 0 ] && echo "omaplane-app: ok ($name), pictures in $out"
exit "$failed"
