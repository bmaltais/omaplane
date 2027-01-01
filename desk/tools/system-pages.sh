#!/usr/bin/env bash
# Omarchy's rows in the settings window and the Software Update page by real pointer and keys, in one hidden
# session, against made-up commands in a folder of their own (`OMAPLANE_SYSTEM`, first on PATH). The computer's own
# commands are out of reach: hidden from the session, which has no network. Checked: a session without the folder
# has no such rows; each row set and read back; a slow, a failing, a garbled, a silent and a missing command; a
# change made outside; Ctrl+Z; the search; the update asked and started only when told; the update channel asked
# about, switched in a terminal (one of the computer's, and a real window of the desk's), declined and failing; nothing
# run or drawn at rest.
# With --outlives: that the terminal the update is started in outlives omaplane and its scope (needs the person's
# systemd; only transient scopes of its own are made, and a stand-in writes a line in place of the update).
#   tools/system-pages.sh [--outlives] [OUT]
# shellcheck disable=SC2329
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

outlives=0
if [ "${1:-}" = --outlives ]; then
  outlives=1
  shift
fi

# the made-up commands: one script under all their names
stand_ins() { # folder
  mkdir -p "$1"
  cat >"$1/stand-in" <<'STAND'
#!/usr/bin/env bash
# Omarchy's commands of a made-up computer, by the name it is called. $SYSTEM_STATE holds what it is like, and
# mode.NAME makes one command slow, silent, failing, garbled or leave something running.
state=$SYSTEM_STATE
me=$(basename "$0")
echo "$me $*" >>"$state/calls"
mode=$(cat "$state/mode.$me" 2>/dev/null || true)
case "$mode" in
  slow*) sleep "${mode#slow }" ;;
  hang) exec sleep 100 ;;
  fail*) echo "working" ; printf '\033[31m%s\033[0m\n' "${mode#fail }" >&2 ; exit 1 ;;
  garbled) echo '<<<%%% nothing anyone knows' ; exit 0 ;;
  # what it starts holds our pipe long after it has ended
  child) sleep 30 & ;;
esac
get() { cat "$state/$1" 2>/dev/null || echo "$2"; }
put() { echo "$2" >"$state/$1"; }
flip() { if [ "$(get "$1" false)" = true ]; then put "$1" false; else put "$1" true; fi; }
case "$me" in
  omarchy-toggle-nightlight)
    if [ "${1:-}" = --status ]; then printf '{"enabled":%s,"temperature":6000}\n' "$(get night false)"; else flip night; fi ;;
  omarchy-shell)
    [ "$*" = "notifications isDnd" ] || { echo "the stand-in knows no $*" >&2; exit 1; }
    if [ "$(get dnd false)" = true ]; then echo on; else echo off; fi ;;
  omarchy-toggle-notification-silencing) flip dnd ;;
  omarchy-toggle-idle)
    case "${1:-}" in
      status) printf '{"enabled":%s,"class":"x"}\n' "$(get awake false)" ;;
      stay-awake) put awake true ;;
      allow-idle) put awake false ;;
      *) exit 1 ;;
    esac ;;
  omarchy-powerprofiles-list)
    on=$(get power balanced)
    for p in power-saver balanced performance; do printf '%s\t%s\n' "$p" "$([ "$p" = "$on" ] && echo 1 || echo 0)"; done ;;
  omarchy-powerprofiles-set) [ "$1" = autodetect ] && put power "$2" ;;
  omarchy-display-text-size)
    if [ $# = 0 ]; then printf 'text size: %s px\ngtk text-scaling-factor: 1.0\nterminal font: 9 pt\n' "$(get size 12)"; else put size "$1"; fi ;;
  omarchy-default-browser) if [ $# = 0 ]; then get browser firefox; else put browser "$1"; fi ;;
  omarchy-version) echo "4.1.0-1" ;;
  omarchy-update-available) echo "omarchy 4.1.0-1 -> 4.2.0-1" ;;
  omarchy-channel-current) get channel stable ;;
  omarchy-channel-set)
    # `set-says no`: the person said no in the terminal, or it failed
    sleep "$(get set-takes 0)"
    if [ "$(get set-says yes)" = yes ]; then put channel "$1"; else echo Cancelled.; fi ;;
  omarchy-launch-floating-terminal-with-presentation)
    # a terminal of the made-up world: a window where one is wanted, else in the foreground
    [ -e "$state/window" ] && exec foot -a org.omarchy.terminal sh -c '"$@"; sleep 3' sh "$@"
    exec "$@" ;;
  omarchy-update)
    sleep "$(get update-takes 0)"
    { echo "updated session $(ps -o sid= $$ | tr -d ' ') display ${WAYLAND_DISPLAY:-none} cgroup $(cat /proc/self/cgroup)"; } >>"$state/updated" ;;
  firefox | zen-browser) ;;
  tmux)
    # where shells are kept: what a new one is to run, run here
    while [ $# -gt 0 ] && [ "$1" != -- ]; do shift; done
    [ $# -gt 0 ] || exit 1
    shift
    exec "$@" ;;
  *) echo "the stand-in knows no $me $*" >&2; exit 1 ;;
esac
STAND
  chmod +x "$1/stand-in"
  local name
  for name in omarchy-toggle-nightlight omarchy-shell omarchy-toggle-notification-silencing omarchy-toggle-idle \
    omarchy-powerprofiles-list omarchy-powerprofiles-set omarchy-display-text-size omarchy-default-browser omarchy-version \
    omarchy-update-available omarchy-channel-current omarchy-channel-set omarchy-launch-floating-terminal-with-presentation \
    omarchy-update firefox zen-browser; do
    ln -sf stand-in "$1/$name"
  done
}

# ---- outside: the real commands out of reach
if [ -z "${SYSTEM_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out system-pages)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  dir=$(mktemp -d /tmp/desk-system.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  hide=()
  # what is in Omarchy's tree, its links in /usr/bin and what those commands would change the computer with
  [ -d /usr/share/omarchy ] && hide+=(--tmpfs /usr/share/omarchy)
  for at in /usr/bin/omarchy* /usr/local/bin/omarchy* /usr/bin/hyprctl /usr/bin/gsettings /usr/bin/powerprofilesctl /usr/bin/xdg-settings; do
    if [ -e "$at" ] && [ ! -L "$at" ]; then hide+=(--ro-bind /dev/null "$at"); fi
  done
  # a checkout of Omarchy's on PATH
  IFS=: read -ra folders <<<"$PATH"
  for at in "${folders[@]}"; do
    case "$at" in /usr/bin | /usr/sbin | /usr/local/bin | /bin | /sbin) continue ;; esac
    if compgen -G "$at/omarchy*" >/dev/null; then hide+=(--tmpfs "$(realpath "$at")"); fi
  done
  for at in "$HOME/omarchy" "$HOME/.config/omarchy" "$HOME/.config/hypr" "$HOME/.local/state/omarchy"; do
    [ -d "$at" ] && hide+=(--tmpfs "$at")
  done
  status=0
  if [ "$outlives" = 1 ]; then
    # the scope the desk runs in stands for omaplane's unit: stopped, all in it is ended
    unit=omaplane-proof-$$
    bus=${XDG_RUNTIME_DIR:?}
    # the real commands stay hidden; no namespace of its own for processes, which systemd is told by number
    timeout 100 systemd-run --user --scope --quiet --collect --unit="$unit" -- \
      bwrap --dev-bind / / "${hide[@]}" \
      env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY SYSTEM_INSIDE="$dir" SYSTEM_BUS="$bus" SYSTEM_UNIT="$unit" \
      "$here/tools/system-pages.sh" --outlives "$out" || status=$?
    echo "system pages: the scope omaplane ran in is stopped (ended with $status)"
    systemctl --user stop "$unit.scope" 2>/dev/null || true
    for _ in $(seq 300); do
      [ -s "$dir/state/updated" ] && break
      sleep 0.1
    done
    if [ -s "$dir/state/updated" ]; then
      echo "system pages: after it, the stand-in for the update wrote: $(head -1 "$dir/state/updated")"
      grep -q "$unit" "$dir/state/updated" && { echo "system pages: FAILED: it was in omaplane's scope"; status=1; }
      grep -q 'display omaplane-' "$dir/state/updated" && { echo "system pages: FAILED: it was on omaplane's display"; status=1; }
      [ "$status" != 1 ] && { echo "system pages: ok"; status=0; }
    else
      echo "system pages: FAILED: the update's stand-in did not outlive omaplane"
      status=1
    fi
    cp "$dir/state/calls" "$out/calls-outlives" 2>/dev/null || true
    exit "$status"
  fi
  start=$SECONDS
  timeout 380 bwrap --dev-bind / / "${hide[@]}" --unshare-net --unshare-pid --proc /proc --die-with-parent \
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY SYSTEM_INSIDE="$dir" "$here/tools/system-pages.sh" "$out" || status=$?
  echo "system pages: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

dir=$SYSTEM_INSIDE
out=$1

# ---- inside, first: the stand-ins, then the hidden session
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  mkdir -p "$dir/bin" "$dir/home" "$dir/state"
  : >"$dir/state/calls"
  stand_ins "$dir/bin"
  if [ "$outlives" = 1 ]; then
    # the real systemd-run, on the person's bus: the scope it makes is the proof
    cat >"$dir/bin/systemd-run" <<EOF
#!/usr/bin/env bash
export XDG_RUNTIME_DIR="$SYSTEM_BUS" DBUS_SESSION_BUS_ADDRESS="unix:path=$SYSTEM_BUS/bus"
exec /usr/bin/systemd-run "\$@"
EOF
    chmod +x "$dir/bin/systemd-run"
    echo 6 >"$dir/state/update-takes"
  fi
  unset OMARCHY_PATH
  export HOME=$dir/home PATH="$dir/bin:$PATH" SYSTEM_STATE=$dir/state OMAPLANE_SYSTEM=$dir/bin
  case "$HOME" in "$dir"/*) ;; *) echo "system pages: the home folder is not a scratch one"; exit 1 ;; esac
  # proof that only the stand-ins can be reached
  for name in "$dir"/bin/omarchy*; do
    name=$(basename "$name")
    [ "$(command -v "$name")" = "$dir/bin/$name" ] || { echo "system pages: $name is not the stand-in"; exit 1; }
    for at in $(type -ap "$name" | tail -n +2); do
      if [ -s "$at" ] && [ -x "$at" ]; then echo "system pages: the real $at can be run"; exit 1; fi
    done
  done
  status=0
  again=("$here/tools/system-pages.sh")
  [ "$outlives" = 1 ] && again+=(--outlives)
  timeout 370 tools/headless.sh "${again[@]}" "$out" || status=$?
  cp "$dir/state/calls" "$out/calls" 2>/dev/null || true
  exit "$status"
fi

# ---- inside the hidden session
failed=0
say() { echo "system pages: $*"; }
fail() { say "FAILED: $*"; failed=1; }
export XDG_CACHE_HOME=$dir/cache
state=$dir/state
log=$out/desk.log

mkfifo "$dir/pointer.fifo"
"$out/pointer" <"$dir/pointer.fifo" &
pointer=$!
exec 3>"$dir/pointer.fifo"
desk=
trap 'kill $desk "$pointer" 2>/dev/null || true; wait $desk 2>/dev/null || true' EXIT

# a desk on the page named, in Glass unless told otherwise
start() { # log, page, more --do ...
  log=$out/$1.log
  local page=$2
  shift 2
  if [ -n "$desk" ]; then kill "$desk" 2>/dev/null && wait "$desk" 2>/dev/null || true; fi
  build/desk --stats --check-views --do 'app.close console' --do 'look Glass' "$@" --do "settings $page" >"$log" 2>&1 &
  desk=$!
}
point() { echo "$*" >&3; sleep 0.07; }
click() { point "to $1 $2"; point down; point up; }
key() { wtype -s 100 -d 20 "$@"; }
system() { grep "^system:" "$log" | tail -1; }
row() { system | grep -o "{omarchy[^}]*}\|{omaplane[^}]*}" | grep -F -- "{$1 " || true; }
shows() { row "$1" | grep -cF -- "$2" || true; }
# where the control of that name is
at() { system | grep -o "\[$1 [0-9]*,[0-9]*\]" | head -1 | sed 's/.* \([0-9]*\),\([0-9]*\)\]/\1 \2/'; }
press() {
  local x y
  read -r x y <<<"$(at "$1")"
  [ -n "${y:-}" ] || { fail "nothing called $1: $(system)"; return 0; }
  click "$x" "$y"
}
menu_row() { grep "^menu:" "$log" | tail -1 | grep -o "\[row $1 [0-9]*,[0-9]*\]" | sed 's/.* \([0-9]*\),\([0-9]*\)\]/\1 \2/'; }
pick() { # a list's row, then the menu's
  press "set:$1"
  local x="" y=""
  for _ in $(seq 40); do
    read -r x y <<<"$(menu_row "$2")"
    [ -n "${y:-}" ] && break
    sleep 0.1
  done
  [ -n "${y:-}" ] || { fail "no menu row $2: $(grep '^menu:' "$log" | tail -1)"; return 0; }
  sleep 0.3
  click "$x" "$y"
}
until_() { # what, wanted, command...
  local got=
  for _ in $(seq 80); do
    got=$("${@:3}")
    [ "$got" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: '$got', not '$2': $(system)"
}
asked() { grep -c -- "^$1" "$state/calls" || true; }
value_of() { cat "$state/$1" 2>/dev/null || echo none; }
shot() { sleep 0.6; grim "$out/$1.png"; }
page_of() { system | awk '{ print $2 }'; }
go() { # Software Update is a part of General in Glass
  if [ "$1" = update ] && [ -z "$(at set:page:update)" ]; then go general && press set:link:page.update; else press "set:page:$1"; fi
  until_ "the page $1" "$1" page_of
}
quiet() { point "to 1900 1000"; }

if [ "$outlives" = 1 ]; then
  start outlives update
  until_ "the update page" 1 shows omarchy.version 'says <4.1.0-1>'
  press set:key:omarchy.update
  until_ "it says where it went" 1 shows omarchy.update 'Opened in a terminal'
  [ -s "$state/updated" ] && fail "the stand-in for the update did not take its time"
  say "omaplane's process $desk, its scope: $(cat "/proc/$desk/cgroup")"
  say "killing omaplane, then stopping its scope"
  kill -9 "$desk" 2>/dev/null || true
  wait "$desk" 2>/dev/null || true
  desk=
  [ -s "$state/updated" ] && fail "too late to prove anything"
  exit "$failed"
fi

none_said() { grep -c "there is no settings page called 'update'" "$log" || true; }

# ---- without a folder of commands a hidden session has none of these rows
for without in "OMAPLANE_SYSTEM=0" "-u OMAPLANE_SYSTEM"; do
  log=$out/none.log
  # shellcheck disable=SC2086 # two words
  env $without build/desk --stats --do 'app.close console' --do 'look Glass' --do 'settings update' >"$log" 2>&1 &
  desk=$!
  until_ "no update page ($without)" 1 none_said
  kill "$desk" && wait "$desk" 2>/dev/null || true
  desk=
done
[ ! -s "$state/calls" ] || fail "a command ran without the folder: $(cat "$state/calls")"

# ---- the update page
echo "slow 2" >"$state/mode.omarchy-version"
start update update
until_ "the version's row, dim until it has answered" 1 shows omarchy.version ' dim'
quiet
shot update-asking
until_ "the version" 1 shows omarchy.version 'says <4.1.0-1>'
until_ "what waits" 1 shows omarchy.updates 'says <4.2.0-1 waits>'
until_ "omaplane's own, of a build" 1 shows omaplane.version 'says <Development build>'
[ "$(asked omarchy-update-available)" = 1 ] || fail "asked what waits $(asked omarchy-update-available) times"
[ "$(asked 'omarchy-update ')" = 0 ] && [ "$(asked omarchy-launch)" = 0 ] || fail "an update without being told"
quiet
shot update
echo "slow 2" >"$state/mode.omarchy-update-available"
press set:key:omarchy.check
until_ "it says it looks" 1 shows omarchy.updates 'says <Checking…>'
until_ "and what it found" 1 shows omarchy.updates 'says <4.2.0-1 waits>'
[ "$(asked omarchy-update-available)" = 2 ] || fail "Check asked $(asked omarchy-update-available) times in all"
rm "$state/mode.omarchy-update-available" "$state/mode.omarchy-version"
press set:key:omarchy.update
press set:key:omarchy.update
until_ "the update started in its terminal" 1 asked 'omarchy-launch-floating-terminal-with-presentation'
until_ "with the updater" 1 asked 'omarchy-update '
[ "$(asked omarchy-launch)" = 1 ] || fail "pressed twice, started $(asked omarchy-launch) times"
until_ "it says where it went" 1 shows omarchy.update 'Opened in a terminal'
quiet
shot update-started
# a terminal that cannot be opened says so; one closed again leaves nothing under the row
sleep 5
echo "fail no terminal" >"$state/mode.omarchy-launch-floating-terminal-with-presentation"
press set:key:omarchy.update
until_ "no terminal is said" 1 shows omarchy.update 'under <The terminal did not open (it ended with code 1)>'
rm "$state/mode.omarchy-launch-floating-terminal-with-presentation"
echo 4 >"$state/update-takes"
press set:key:omarchy.update
until_ "started again" 2 asked 'omarchy-update '
press set:key:omarchy.update
until_ "the closed terminal leaves nothing" 1 shows omarchy.update 'under <>'
[ "$(asked omarchy-launch)" = 3 ] || fail "a second update over an open terminal: $(asked omarchy-launch) starts"

# ---- the update channel: said, asked about, switched only when agreed to
asks() { grep "^front:" "$log" | tail -1 | grep -o "asks \[[^]]*\] keep [a-z]*" || true; }
to_end() { # the page scrolled to its end
  local x y
  read -r x y <<<"$(at set:key:omarchy.update)"
  point "to ${x:-960} ${y:-500}"
  for _ in $(seq 12); do point "wheel -1"; done
  sleep 0.6
}
ticked() { local c out=""; for c in stable rc edge dev; do [ "$(shows "omarchy.channel.$c" 'pick value 1 ')" = 1 ] && out="$out$c"; done; echo "$out"; }
switched() { asked 'omarchy-channel-set '; }
channel() { shows omarchy.channel "says <$1> under <$2>"; }
question() { # the channel picked, its question up
  press "set:pick:omarchy.channel.$1"
  until_ "asked before the switch to $1" "asks [Switch to the $2 channel?] keep true" asks
}
agree() { key -k Right -k Return; }
to_end
until_ "the channel in use" 1 channel Stable ''
until_ "ticked" stable ticked
quiet
shot channel
press set:pick:omarchy.channel.stable
sleep 0.5
[ -z "$(asks)" ] || fail "the channel in use was asked about: $(asks)"
question edge Edge
shot channel-question
key -k Escape
until_ "Esc keeps" "" asks
question edge Edge
key -k Return
until_ "Cancel is the chosen key" "" asks
[ "$(switched)" = 0 ] || fail "switched without being told: $(grep channel-set "$state/calls")"
echo 4 >"$state/set-takes"
question edge Edge
agree
until_ "one switch" 1 switched
[ "$(asked 'omarchy-channel-set edge')" = 1 ] || fail "not edge: $(grep channel-set "$state/calls")"
until_ "it says what runs" 1 channel Stable 'Switching to Edge in a terminal of its own: answer what it asks there'
question rc 'Release candidate'
agree
until_ "one at a time" 1 channel Stable 'A terminal to switch to Edge is still open: close it first'
[ "$(switched)" = 1 ] || fail "a second switch over an open terminal"
until_ "read anew once the terminal is closed" 1 channel Edge ''
until_ "ticked anew" edge ticked
echo 1 >"$state/set-takes"
# said no in the terminal, or it failed
echo no >"$state/set-says"
question rc 'Release candidate'
agree
until_ "nothing is claimed" 1 channel Edge 'Omarchy does not say Release candidate: not switched, or not finished'
until_ "still ticked" edge ticked
quiet
shot channel-not-switched
question dev Dev
shot channel-dev-question
agree
until_ "of Dev it cannot tell" 1 channel Edge 'If the switch to Dev went through, it shows after a restart'
echo "fail no terminal" >"$state/mode.omarchy-launch-floating-terminal-with-presentation"
question stable Stable
agree
until_ "no terminal is said" 1 channel Edge 'The terminal did not open (it ended with code 1)'
rm "$state/mode.omarchy-launch-floating-terminal-with-presentation" "$state/set-says"
# what Omarchy says when it cannot tell, and when it cannot be asked
echo unknown >"$state/channel"
go energy
go update
until_ "unknown is shown" 1 channel Unknown ''
until_ "with no tick" "" ticked
quiet
shot channel-unknown
echo "fail OMARCHY_PATH: unbound variable" >"$state/mode.omarchy-channel-current"
go energy
go update
until_ "a failing read says why" 1 shows omarchy.channel 'under <OMARCHY_PATH: unbound variable>'
rm "$state/mode.omarchy-channel-current"
echo stable >"$state/channel"
press set:search
key 'release candidate'
until_ "the search finds the channel" 1 channel Stable ''
until_ "and its choices" stable ticked
quiet
shot channel-search
key -k Escape
key -k Escape

# the desk's own window, where shells are kept: the channel is read when that window is closed
ln -sf stand-in "$dir/bin/tmux"
: >"$state/window"
start window update
until_ "the update page" 1 shows omarchy.version 'says <4.1.0-1>'
to_end
until_ "the channel" 1 channel Stable ''
question edge Edge
agree
until_ "it runs in a window here" 1 channel Stable 'Switching to Edge in a terminal: answer what it asks there'
until_ "read when the window is closed" 1 channel Edge ''
echo no >"$state/set-says"
question stable Stable
agree
until_ "and after a no" 1 channel Edge 'Omarchy does not say Stable: not switched, or not finished'
rm "$dir/bin/tmux" "$state/window" "$state/set-says" "$state/set-takes"
echo stable >"$state/channel"

# ---- displays: a slow command, a toggle, the slider, undo
echo "slow 3" >"$state/mode.omarchy-toggle-nightlight"
start rest update
until_ "the update page again" 1 shows omarchy.version 'says <4.1.0-1>'
go displays
until_ "night light dim until the first answer" 1 shows omarchy.nightlight ' dim'
quiet
sleep 1
until_ "then off" 1 shows omarchy.nightlight 'switch value 0 '
rm "$state/mode.omarchy-toggle-nightlight"
press set:omarchy.nightlight
until_ "on, and read back" true value_of night
until_ "shown on" 1 shows omarchy.nightlight 'switch value 1 '
[ "$(asked 'omarchy-toggle-nightlight $')" = 1 ] || fail "turned $(asked 'omarchy-toggle-nightlight $') times"
read -r x y <<<"$(at set:omarchy.text_size)"
point "to $x $y"
point down
point "to $((x + 40)) $y"
point "to $((x + 400)) $y"
[ "$(asked 'omarchy-display-text-size 20')" = 0 ] || fail "sent before the slider was let go"
point up
until_ "the text's size, sent once when let go" 20 value_of size
until_ "read back" 1 shows omarchy.text_size 'value 20 '
[ "$(asked 'omarchy-display-text-size [0-9]')" = 1 ] || fail "sizes sent: $(grep 'text-size [0-9]' "$state/calls")"
quiet
shot displays
key -M ctrl -k z -m ctrl
until_ "Ctrl+Z takes the size back" 12 value_of size
until_ "and shows it" 1 shows omarchy.text_size 'value 12 '
key -M ctrl -k z -m ctrl
until_ "and again, the night light" false value_of night
key -M ctrl -M shift -k z -m shift -m ctrl
until_ "Ctrl+Shift+Z does it again" true value_of night
# a change made outside shows when the page is opened again
echo false >"$state/night"
go notifications
go displays
until_ "set outside, read on opening" 1 shows omarchy.nightlight 'switch value 0 '

# ---- what goes wrong
echo "fail hyprsunset could not be started" >"$state/mode.omarchy-toggle-nightlight"
go energy
go displays
until_ "a failing read says why" 1 shows omarchy.nightlight 'under <hyprsunset could not be started>'
quiet
shot failing
echo garbled >"$state/mode.omarchy-toggle-nightlight"
echo garbled >"$state/mode.omarchy-display-text-size"
go energy
go displays
until_ "a garbled answer" 1 shows omarchy.nightlight 'under <its answer was not understood>'
until_ "of the size too" 1 shows omarchy.text_size 'under <its answer was not understood>'
rm "$state/mode.omarchy-toggle-nightlight" "$state/mode.omarchy-display-text-size"
go energy
go displays
until_ "well again, the line is gone" 1 shows omarchy.nightlight 'under <>'
# something left running holds the command's pipe: the end of the command is what counts
echo child >"$state/mode.omarchy-toggle-nightlight"
press set:omarchy.nightlight
until_ "set though its pipe stays open" 1 shows omarchy.nightlight 'switch value 1 says <> under <>'
rm "$state/mode.omarchy-toggle-nightlight"

go energy
until_ "power and staying awake" 1 shows omarchy.power 'list value 1 says <Balanced>'
press set:omarchy.stay_awake
until_ "staying awake" true value_of awake
until_ "shown" 1 shows omarchy.stay_awake 'switch value 1 '
[ "$(asked 'omarchy-toggle-idle stay-awake')" = 1 ] || fail "stay-awake: $(grep idle "$state/calls")"
quiet
shot energy
pick omarchy.power Performance
until_ "the power mode" performance value_of power
until_ "shown" 1 shows omarchy.power 'says <Performance>'
[ "$(asked 'omarchy-powerprofiles-set autodetect performance')" = 1 ] || fail "power: $(grep powerprofiles-set "$state/calls")"
echo "fail Power profile is not available: power-saver" >"$state/mode.omarchy-powerprofiles-set"
pick omarchy.power 'Power saver'
until_ "a failed set says why under the row" 1 shows omarchy.power 'under <Power profile is not available: power-saver>'
until_ "and shows what was read back" 1 shows omarchy.power 'says <Performance>'
quiet
shot energy-failed
rm "$state/mode.omarchy-powerprofiles-set"

# a command that never answers: the desk goes on, and after ten seconds the row says so
echo hang >"$state/mode.omarchy-shell"
start silent notifications
until_ "dim while it is silent" 1 shows omarchy.dnd ' dim'
go energy
until_ "the desk goes on meanwhile" 1 shows omarchy.stay_awake 'switch value 1 '
go notifications
sleep 5
until_ "it says it does not answer" 1 shows omarchy.dnd 'under <It does not answer>'
quiet
shot silent
rm "$state/mode.omarchy-shell"
go energy
go notifications
until_ "asked again on opening" 1 shows omarchy.dnd 'switch value 0 says <> under <>'
press set:omarchy.dnd
until_ "do not disturb" true value_of dnd
until_ "shown" 1 shows omarchy.dnd 'switch value 1 '
quiet
shot notifications

go desktop
read -r x y <<<"$(at set:dock.size)"
point "to $x $y"
for _ in $(seq 25); do point "wheel -1"; done
until_ "the browser" 1 shows omarchy.browser 'says <Firefox>'
pick omarchy.browser Zen
until_ "the browser set" zen value_of browser
until_ "shown" 1 shows omarchy.browser 'says <Zen>'
quiet
shot desktop

# the search finds them, and a search asks nothing of the network
before=$(asked omarchy-update-available)
press set:search
key 'software update'
until_ "found by the search" 1 shows omarchy.version 'says <4.1.0-1>'
quiet
shot search
[ "$(asked omarchy-update-available)" = "$before" ] || fail "the search asked what waits"
key -k Escape
key -k Escape

# nothing runs and nothing is drawn at rest, with the window open
go update
until_ "back on the update page" 1 shows omarchy.updates 'says <4.2.0-1 waits>'
quiet
sleep 2
calls=$(wc -l <"$state/calls")
frames=$(grep -c '^frame ' "$log")
ticks=$(awk '{ print $14 + $15 }' "/proc/$desk/stat")
sleep 8
[ "$(wc -l <"$state/calls")" = "$calls" ] || fail "commands at rest: $(tail -3 "$state/calls")"
drawn=$(($(grep -c '^frame ' "$log") - frames))
say "pictures drawn at rest: $drawn in 8 s, processor $(($(awk '{ print $14 + $15 }' "/proc/$desk/stat") - ticks)) hundredths of a second"
[ "$drawn" -le 2 ] || fail "drawn at rest: $drawn"

# by night, and in a soft look
start night update --do 'night on'
until_ "by night" 1 shows omarchy.updates 'says <4.2.0-1 waits>'
quiet
shot night-update
go displays
until_ "by night, displays" 1 shows omarchy.text_size 'value 12 '
quiet
shot night-displays
log=$out/moulded.log
kill "$desk" && wait "$desk" 2>/dev/null || true
build/desk --stats --check-views --do 'app.close console' --do 'look Moulded' --do 'settings displays' >"$log" 2>&1 &
desk=$!
until_ "the soft look's pages" 1 shows omarchy.text_size 'value 12 '
quiet
shot moulded-displays
go update
until_ "and its update page" 1 shows omarchy.updates 'says <4.2.0-1 waits>'
quiet
shot moulded-update
start skylight update --do 'look Skylight'
until_ "Skylight's update page" 1 shows omarchy.version 'says <4.1.0-1>'
to_end
until_ "the channel in Skylight" 1 channel Stable ''
until_ "ticked there" stable ticked
quiet
shot skylight-channel
question dev Dev
shot skylight-channel-question
key -k Escape
until_ "kept" "" asks

# a command that is not there takes its row away
rm "$dir/bin/omarchy-toggle-nightlight" "$dir/bin/omarchy-launch-floating-terminal-with-presentation"
start missing displays
until_ "the page without night light" 1 shows omarchy.text_size 'value 12 '
[ -z "$(row omarchy.nightlight)" ] || fail "a row for a missing command: $(row omarchy.nightlight)"
quiet
shot missing
go update
until_ "no way to start the update" 1 shows omarchy.version 'says <4.1.0-1>'
[ -z "$(row omarchy.update)" ] || fail "an update key without a terminal"
to_end
until_ "the channel is still said" 1 shows omarchy.channel 'says <Stable>'
[ -z "$(row omarchy.channel.edge)" ] || fail "a way to switch without a terminal"
rm "$dir/bin/omarchy-channel-current"
start nochannel update
until_ "the page without the channel's command" 1 shows omarchy.version 'says <4.1.0-1>'
sleep 0.5
[[ $(system) != *omarchy.channel* ]] || fail "a channel row without its command: $(system)"

! grep -h 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out"/*.log || fail "messages of the card"
! grep -m 3 -h 'views differ' "$out"/*.log || fail "a view shows a stale picture"
[ "$failed" = 0 ] && say ok
exit "$failed"
