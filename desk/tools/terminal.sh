#!/usr/bin/env bash
# The terminal of one file in a hidden sway, on a made-up home with a plain `sh`: asked for and given, typed into,
# copied and pasted, found, made larger, a link followed, cleared, its menu, a close that asks, a restart of the desk
# that finds it again, a flood, quick resizing, pictures by day and night.
#   tools/terminal.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
# (an echo does not fail: `a && echo ok || fail` is an if here)
# shellcheck disable=SC2015
# shellcheck disable=SC2016  # what is typed is for the shell in the terminal
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out terminal)}")
  mkdir -p "$out"
  [ -x build/desk ] && [ -x build/omaplane-terminal ] && [ -x build/omaplane-runner ] || tools/build.sh || exit 1
  tools/pack-app.sh ../apps/terminal "$out" >/dev/null || exit 1
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 200 "$PWD/tools/terminal.sh" "$out" "${2:-glass}"
fi
out=$1
name=${2:-glass}
yes=Right
case $name in
  sky) look=Skylight; yes=Left ;;
  plain) look=Moulded ;;
  *) look=Glass ;;
esac
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache XDG_CONFIG_HOME=$S/home/.config XDG_STATE_HOME=$S/home/.state
H=$HOME
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "terminal: not a scratch home"; exit 9; }
export SHELL=/bin/sh USER=robin
mkdir -p "$H/Applications" "$XDG_CONFIG_HOME"
cp "$out/Terminal.omaplane" "$H/Applications/"
printf 'unset PROMPT_COMMAND\nPS1="$ "\nHISTFILE=/dev/null\n' >"$H/.profile"
# what a link is opened with here: a stand-in that writes down what it was given
mkdir -p "$S/bin"
printf '#!/bin/sh\nprintf "%%s\\n" "$@" >>"%s"\n' "$H/opened" >"$S/bin/xdg-open"
chmod +x "$S/bin/xdg-open"
export PATH="$S/bin:$PATH"
# the size a new window opens with, in cells
case $name in sky) cells=120x30 ;; glass) cells=80x24 ;; *) cells='[0-9]+x[0-9]+' ;; esac

mkfifo "$S/p.fifo"
"$out/pointer" <"$S/p.fifo" &
ptr=$!
exec 3>"$S/p.fifo"
desk=
stop() {
  [ -z "$desk" ] || { kill "$desk" 2>/dev/null; wait "$desk" 2>/dev/null; }
  for p in $(ours); do kill "$p" 2>/dev/null; done
  tools/end-shells.sh >/dev/null 2>&1
  kill "$ptr" 2>/dev/null
}
# the terminals' programs of this session alone, by their socket's folder
ours() { pgrep -x omaplane-termin | while read -r p; do grep -qz "^$XDG_RUNTIME_DIR/omaplane-terminals/" "/proc/$p/cmdline" 2>/dev/null && echo "$p"; done; }
trap stop EXIT
failed=0
fail() { echo "terminal: FAILED: $*"; failed=1; }
APP=omaplane.app.org.omaplane.terminal
start() { # log, mode of the agents' connection
  "build/desk" --demo-sound --stats --app-wait 2 --preset "$look" --agents "$2" --do 'app.close console' >"$out/$1" 2>&1 &
  desk=$!
  now=$out/$1
  # until it takes connections
  for _ in $(seq 100); do timeout 5 build/desk settled >/dev/null 2>&1 && break; sleep 0.2; done
  sleep 0.5
}
act() { timeout 20 build/desk "do" "$1" >>"$out/act.log" 2>&1 || fail "do $1"; timeout 20 build/desk settled >>"$out/act.log" 2>&1; }
point() { echo "$*" >&3; sleep 0.1; }
last() { grep "^${1:-bundles}:" "$now" | tail -1; }
says() { # name, pattern
  for _ in $(seq 60); do last | grep -qE "$2" && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: wanted /$2/, got $(last | cut -c1-600)"
}
has() { # name, file of the made-up home, text
  for _ in $(seq 50); do grep -qF "$3" "$H/$2" 2>/dev/null && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: $2 holds '$(head -c 200 "$H/$2" 2>/dev/null)'"
}
typed() { wtype -d 5 "$1"; wtype -k Return; sleep 0.4; }
shot() { sleep 0.8; grim "$out/$name-$1.png"; }
cpu() { awk '{print $14 + $15}' "/proc/$1/stat"; }

start desk.log all
act 'omaplane.app file=Terminal'
says "opened, not given yet" 'terminal [0-9]+x[0-9]+ not-given'
shot asks
[ -z "$(ours)" ] && echo "  ok: no shell before the yes" || fail "a program runs before the yes"
wtype -k "$yes"; sleep 0.3; wtype -k Return; sleep 1
says "given" 'terminal [0-9]+x[0-9]+ on'
says "opens at its size in cells" "terminal $cells on"
mode=$(stat -c '%a' "$XDG_RUNTIME_DIR/omaplane-terminals" "$XDG_RUNTIME_DIR"/omaplane-terminals/*.sock | tr '\n' ' ')
[ "$mode" = "700 600 " ] && echo "  ok: the socket is the person's alone" || fail "modes $mode"
typed 'echo typed-here > out1'
has "a command typed into the shell" out1 typed-here
typed 'clear; printf "\033[1mbold\033[0m \033[4munder\033[0m wide: 漢字 é\n"; for i in 0 1 2 3 4 5 6 7; do printf "\033[3${i}m col$i\033[0m"; done; echo; printf "\033[7m reversed \033[0m \033[42m green ground \033[0m\n"'
typed 'printf "\033]2;a title\007"; sleep 1'
says "the title follows the program's" 'title <a title>'
sleep 0.5
shot day
act 'night on=true'
shot night
act 'night on=false'
# Ctrl+C goes to the shell
typed 'sleep 100; echo after > out2'
wtype -M ctrl -k c -m ctrl; sleep 0.5
typed 'echo alive > out3'
has "Ctrl+C ends what runs" out3 alive
[ ! -e "$H/out2" ] || grep -q after "$H/out2" && echo "  (out2: $(cat "$H/out2" 2>/dev/null))"
# several lines pasted into a program that does not take pastes whole are asked about
printf 'echo one >> out4\necho two >> out4\n' | timeout 5 wl-copy
typed 'bind "set enable-bracketed-paste off"; clear'
wtype -M ctrl -M shift -k v -m shift -m ctrl; sleep 1
[ ! -e "$H/out4" ] && echo "  ok: a paste of several lines waits for the yes" || fail "pasted without asking"
shot paste-asks
wtype -k "$yes"; sleep 0.3; wtype -k Return; sleep 0.8
has "and goes in on the yes" out4 two
# back through what went by, by key and by the wheel; any key comes down again
typed 'clear; seq 200'
wtype -M shift -k Prior -m shift; sleep 0.4
says "Shift+PageUp goes back" ' back [1-9][0-9]* at [1-9]'
wtype x; wtype -k BackSpace; sleep 0.4
says "typing comes down again" ' at 0 title'
middle=$(last | grep -o '\[p~screen [0-9]*,[0-9]*\]' | tr -c '0-9\n' ' ')
read -r mx my <<<"$middle"
point "to $mx $my"; point "wheel 3"; sleep 0.5
says "the wheel goes back" ' at [1-9]'
point "wheel -30"; sleep 0.5
says "and forth" ' at 0 title'
# a word chosen with a double press, copied
typed 'clear; echo chosenword'
# the first row, a few letters in
read -r cols rows high cell <<<"$(last | sed -nE 's/.* terminal ([0-9]+)x([0-9]+) .* high ([0-9]+)[.0-9]* cell ([0-9]+).*/\1 \2 \3 \4/p')"
x=$((mx - cols * cell / 2 + 3 * cell)) y=$((my - rows * high / 2 + high / 2))
point "to $x $y"; point down; point up; point down; point up; sleep 0.5
wtype -M ctrl -M shift -k c -m shift -m ctrl; sleep 0.6
[ "$(timeout 5 wl-paste -n)" = chosenword ] && echo "  ok: a word is chosen and copied" || fail "the clipboard holds '$(timeout 5 wl-paste -n | head -c 80)'"
# what a program prints cannot write the clipboard
typed 'printf "\033]52;c;ZXZpbA==\007"'
[ "$(timeout 5 wl-paste -n)" = chosenword ] && echo "  ok: a program cannot write the clipboard" || fail "a program wrote the clipboard: $(timeout 5 wl-paste -n | head -c 80)"
chosen() { timeout 5 wl-paste -n 2>/dev/null; }
ctrls() { wtype -M ctrl -M shift -k "$1" -m shift -m ctrl; sleep 0.6; }
# copied as it is chosen, once the person asks for that
printf 'nothing' | timeout 5 wl-copy
point "to $((x + 2 * cell)) $y"; sleep 0.5; point down; point up; point down; point up; sleep 0.6
[ "$(chosen)" = nothing ] && echo "  ok: choosing alone copies nothing" || fail "choosing copied '$(chosen)'"
act 'setting.set id=terminal.copy_chosen value=1'
sleep 0.5
point down; point up; point down; point up; sleep 0.8
[ "$(chosen)" = chosenword ] && echo "  ok: copy on select, when asked for" || fail "copy on select: '$(chosen)'"
act 'setting.set id=terminal.copy_chosen value=0'
# words found in what went by: counted, gone through, and never typed into the shell
printf 'seq 300; echo Needle one; seq 300; echo needle two; seq 30\n' >"$H/needles.sh"
typed 'clear; sh needles.sh'
ctrls f
wtype -d 5 NEEDLE; sleep 0.6
says "find counts, capitals or not" ' at [1-9][0-9]* .* find 2/2'
near=$(last | grep -oE ' at [0-9]+' | awk '{print $2}')
wtype -k Return; sleep 0.8
says "and goes to the one further back" ' find 1/2'
[ "$(last | grep -oE ' at [0-9]+' | awk '{print $2}')" -gt "${near:-999999}" ] && echo "  ok: which the view goes to" || fail "the view stays at $near"
shot find
wtype -k Escape; sleep 0.4
says "Escape puts the box away" 'named <[^>]*>\)? *$|named <[^>]*>[^f]*$'
ctrls a
ctrls c
echo "  needle lines of all that is kept:"; timeout 5 wl-paste -n | grep -in needle | sed 's/^/    /'
[ "$(timeout 5 wl-paste -n | grep -c .)" -gt 600 ] && echo "  ok: Select All takes all that is kept" || fail "select all: $(timeout 5 wl-paste -n | wc -l) lines"
typed 'echo unfound > out11'
has "and what was looked for never reached the shell" out11 unfound
# larger, smaller, normal: the app's rows, by the desk's keys
before=$(last | grep -oE ' cell [0-9]+(\.[0-9]+)?')
wtype -M ctrl -k plus -m ctrl; sleep 0.4; wtype -M ctrl -k plus -m ctrl; sleep 0.8
[ "$(last | grep -oE ' cell [0-9]+(\.[0-9]+)?')" != "$before" ] && echo "  ok: Ctrl+plus makes the letters larger" || fail "Ctrl+plus: still $before"
wtype -M ctrl -k 0 -m ctrl; sleep 0.8
[ "$(last | grep -oE ' cell [0-9]+(\.[0-9]+)?')" = "$before" ] && echo "  ok: Ctrl+0 is the usual size again" || fail "Ctrl+0: $(last | grep -oE ' cell [0-9.]+') not $before"
# a link opens on Ctrl+press alone, after the question that shows it
typed 'clear; echo https://example.org/page'
point "to $((x + 6 * cell)) $y"; point down; point up; sleep 0.6
[ ! -e "$H/opened" ] && echo "  ok: a press alone opens nothing" || fail "a press opened $(cat "$H/opened")"
wtype -M ctrl -s 900 -m ctrl & held=$!
sleep 0.3; point down; point up; wait "$held"; sleep 0.8
[ ! -e "$H/opened" ] && echo "  ok: Ctrl+press asks first" || fail "opened without asking"
shot link-asks
wtype -k "$yes"; sleep 0.3; wtype -k Return; sleep 1.2
has "and the yes opens it" opened https://example.org/page
grep -q 'title=xdg-open' "$S/desk.log" && fail "the link is kept as an app the desk started" || echo "  ok: and no record of it is kept"
# cleared: nothing to go back to
typed 'seq 200'
ctrls k
says "Ctrl+Shift+K drops what went by" ' back 0 at 0'
# a choice too long to hand over is said, not dropped in silence
typed 'clear; head -c 1500000 /dev/zero | tr "\0" a; echo'
sleep 1.5; ctrls a; ctrls c; sleep 1
last front | grep -q 'Too much to copy' && echo "  ok: a copy of over 1 MB says it is too much" || fail "nothing said of a copy too long"
shot too-much
wtype -k Escape; sleep 0.5; ctrls k
typed 'clear'
# the right button's menu, with the key of each row
point "to $mx $my"; sleep 0.3; point rdown; point rup; sleep 0.6
last front | grep -q 'shown true' && echo "  ok: the right button offers its menu, after a link too" || fail "no menu on the right button"
shot menu
wtype -k Escape; sleep 0.5
# a bigger window: more letters, and the shell is told
act "app.resize app=$APP width=1300 height=720"
sleep 0.8
says "a bigger window has more letters" 'terminal 1[0-9][0-9]x[3-9][0-9]'
told=$(last | grep -o 'terminal [0-9]*x[0-9]*' | head -1 | awk '{ split($2, a, "x"); print a[2] " " a[1] }')
typed 'stty size > out8; clear'
has "and the shell is told" out8 "$told"
# a ground and a colour for every letter, as busy monitors have: thousands at once, drawn anew and anew
cat >"$H/confetti.py" <<'P'
import os, random, sys, time
w, h = os.get_terminal_size()
for _ in range(30):
    w, h = os.get_terminal_size()
    sys.stdout.write("\033[H" + "".join("\033[48;2;%d;%d;%dm\033[38;5;%dm#" % (random.randrange(256), random.randrange(256), random.randrange(256), random.randrange(256)) for _ in range(w * h - 1)) + "\033[0m")
    sys.stdout.flush()
    time.sleep(0.1)
open(sys.argv[1], "w").write("%d cells" % (w * h))
P
typed "python3 ~/confetti.py ~/out9"
sleep 1.2; shot confetti
# and while the window changes its size
for size in "500 300" "1300 760" "700 700" "1380 400" "900 560"; do act "app.resize app=$APP width=${size% *} height=${size#* }"; sleep 0.3; done
# and faster than it can follow
for i in $(seq 24); do timeout 5 build/desk "do" "app.resize app=$APP width=$((420 + i * 97 % 900)) height=$((260 + i * 61 % 420))" >/dev/null 2>&1; sleep 0.05; done
timeout 20 build/desk settled >/dev/null 2>&1
has "a colour for every letter" out9 cells
typed 'clear; echo after > out10'
has "and the desk goes on" out10 after
# closing with something running asks
typed 'sleep 60'
act "app.close $APP"
sleep 0.8
says "still there: it asked" 'terminal [0-9]+x[0-9]+ on'
[ -n "$(ours)" ] && echo "  ok: nothing was ended" || fail "ended without a yes"
shot close-asks
wtype -k Escape; sleep 0.5
# the desk goes and comes back: the shell is found again
before=$(ours)
kill "$desk"; wait "$desk" 2>/dev/null; desk=
sleep 0.5
[ -n "$before" ] && [ "$(ours)" = "$before" ] && echo "  ok: the shell outlives the desk" || fail "the program is gone: $before / $(ours)"
start again.log all
says "found again" ' ready id <org.omaplane.terminal> .*terminal [0-9]+x[0-9]+ on'
[ "$(ours)" = "$before" ] && echo "  ok: the same program" || fail "another program: $(ours)"
wtype -M ctrl -k c -m ctrl; sleep 0.5
typed 'echo back > out5'
has "and is typed into" out5 back
# at rest, and in a flood
p=$(ours | head -1)
sleep 2
a=$(cpu "$p"); d=$(cpu "$desk"); sleep 10
echo "  at rest, 10 s: program $(( $(cpu "$p") - a )) ticks, desk $(( $(cpu "$desk") - d )) ticks"
typed 'yes'
sleep 1
a=$(cpu "$p"); d=$(cpu "$desk"); m=$(grep VmRSS "/proc/$desk/status" | awk '{print $2}'); sleep 10
echo "  flood, 10 s: program $(( $(cpu "$p") - a )) ticks, desk $(( $(cpu "$desk") - d )) ticks, desk RSS $m -> $(grep VmRSS "/proc/$desk/status" | awk '{print $2}') kB, program $(grep VmRSS "/proc/$p/status" | awk '{print $2}') kB"
wtype -M ctrl -k c -m ctrl; sleep 0.5
typed 'echo still > out6'
has "the desk answers after a flood" out6 still
typed 'exit'
for _ in $(seq 30); do [ -z "$(ours)" ] && break; sleep 0.1; done
[ -z "$(ours)" ] && echo "  ok: the program ends with its shell" || fail "the program stays after exit"
for _ in $(seq 60); do last plane | grep -q 'slab\.' || break; sleep 0.1; done
last plane | grep -q 'slab\.' && fail "its window stays: $(last plane)" || echo "  ok: and its window goes"
act 'omaplane.app file=Terminal'
sleep 1.5
says "given once: a new shell with no question" 'terminal [0-9]+x[0-9]+ on'
act "app.close $APP"
for _ in $(seq 30); do [ -z "$(ours)" ] && break; sleep 0.1; done
[ -z "$(ours)" ] && echo "  ok: closing the window ends the program" || fail "the program stays after its window"
for _ in $(seq 40); do last plane | grep -q 'slab\.' || break; sleep 0.1; done
last plane | grep -q 'slab\.' && fail "the window stays when closed: $(last plane)" || echo "  ok: and the window goes"
# a safe connection has no hand in a terminal, and is not told what it shows
act 'omaplane.app file=Terminal'
sleep 1.5
kill "$desk"; wait "$desk" 2>/dev/null; desk=
start safe.log safe
says "found by a desk with a safe connection" 'terminal [0-9]+x[0-9]+ on'
typed 'printf "\033]2;secret words\007"; echo secret letters'
says "the person sees the title" 'title <secret words>'
refused() { # name, arguments of build/desk
  local what=$1
  shift
  timeout 10 build/desk "$@" >"$out/refused.log" 2>&1
  grep -q 'safe connection\|no picture' "$out/refused.log" && echo "  ok: safe may not $what" || fail "safe may $what: $(head -c 200 "$out/refused.log")"
}
refused type type 'echo agent >> out7'
refused "press keys" key Return
refused paste 'do' 'app.edit what=paste'
refused close 'do' "app.close $APP"
refused "press a button" press Allow
timeout 10 build/desk see >"$out/see.log" 2>&1
timeout 10 build/desk list >>"$out/see.log" 2>&1
grep -q 'Terminal' "$out/see.log" && ! grep -q 'secret' "$out/see.log" && echo "  ok: safe is told neither letters nor title" || fail "safe is told: $(grep -m3 'secret\|rror' "$out/see.log")"
sleep 0.5
[ ! -e "$H/out7" ] && echo "  ok: nothing an agent sent reached the shell" || fail "the agent typed into the shell"
typed 'exit'
for _ in $(seq 30); do [ -z "$(ours)" ] && break; sleep 0.1; done
# a changed app is asked about again
mkdir "$S/changed"
(cd "$S/changed" && unzip -q "$out/Terminal.omaplane" && echo '# changed' >>looks/plain.toml && zip -qrX "$H/Applications/new.zip" .) && mv "$H/Applications/new.zip" "$H/Applications/Terminal.omaplane"
kill "$desk"; wait "$desk" 2>/dev/null; desk=
start changed.log all
act 'omaplane.app file=Terminal'
sleep 1.5
says "a changed app is asked about again" 'terminal [0-9]+x[0-9]+ not-given'
[ -z "$(ours)" ] && echo "  ok: and gets no shell before the yes" || fail "a changed app got a shell"
[ "$failed" = 0 ] && echo "terminal: ok ($name), pictures in $out"
[ "$failed" = 0 ]
