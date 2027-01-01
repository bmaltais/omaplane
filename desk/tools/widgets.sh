#!/usr/bin/env bash
# The desktop's widgets by real pointer and keys, in one hidden session with a made-up home, in Glass. Checked:
# "Edit Widgets" in the desktop's menu and under Notification Center's cards; a press on a card adds a widget at the
# next free place; the minus takes one off; a drag comes to rest on the grid, not over another; Done, Esc and a press
# on the empty desktop end it; outside editing a drag moves none; the icons give way; they are still there after a
# restart; a window lies over them and Show the desktop uncovers them. Pictures by day and night.
#   tools/widgets.sh [OUT]
# shellcheck disable=SC2329
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

if [ -z "${WIDGETS_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out widgets)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  dir=$(mktemp -d /tmp/desk-widgets.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  mkdir -p "$dir/home"
  hide=()
  for at in "$HOME/.config/omarchy" "$HOME/.config/hypr" "$HOME/.local/state/omarchy"; do
    [ -d "$at" ] && hide+=(--tmpfs "$at")
  done
  status=0
  start=$SECONDS
  timeout 180 bwrap --dev-bind / / "${hide[@]}" --unshare-net --unshare-pid --proc /proc --die-with-parent \
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY WIDGETS_INSIDE="$dir" GIO_USE_VFS=local \
    tools/headless.sh "$here/tools/widgets.sh" "$out" || status=$?
  echo "widgets: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

dir=$WIDGETS_INSIDE
out=$1
: "${OMAPLANE_HEADLESS:?only inside tools/headless.sh}"
export HOME=$dir/home
desktop=$(sed -n 's/^XDG_DESKTOP_DIR="\(.*\)"/\1/p' "$XDG_CONFIG_HOME/user-dirs.dirs")
mkdir -p "$desktop"
echo made-up >"$desktop/notes.txt"

failed=0
say() { echo "widgets: $*"; }
fail() { say "FAILED: $*"; failed=1; }
log=$out/desk.log
mkfifo "$dir/pointer.fifo"
"$out/pointer" <"$dir/pointer.fifo" &
pointer=$!
exec 3>"$dir/pointer.fifo"
desk=
trap 'kill $desk "$pointer" 2>/dev/null || true; wait $desk 2>/dev/null || true' EXIT
point() { echo "$*" >&3; sleep 0.07; }
click() { point "to $1 $2"; point down; point up; }
drag() { point "to $1 $2"; point down; point "to $((($1 + $3) / 2)) $((($2 + $4) / 2))"; point "to $3 $4"; point up; }
rclick() { point "to $1 $2"; point rdown; point rup; }
key() { wtype -s 100 -d 30 "$@"; }
line() { grep "^widgets: " "$log" | tail -1 || true; }
count() { line | { grep -o "\[$1 " || true; } | wc -l; }
at() { line | grep -o "\[$1 -*[0-9]*,-*[0-9]*" | sed -n "${2:-1}p" | sed 's/.* \(.*\),\(.*\)/\1 \2/'; }
editing() { line | { grep -c "editing true" || true; }; }
until_() { # what, wanted, command...
  local got=
  for _ in $(seq 50); do
    got=$("${@:3}")
    [ "$got" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: '$got', not '$2': $(line)"
}
press() { # spot, which
  local x y
  read -r x y <<<"$(at "$1" "${2:-1}")"
  [ -n "${y:-}" ] || { fail "nothing called $1: $(line)"; return 0; }
  click "$x" "$y"
  sleep 0.3
}
shot() { sleep 0.8; grim "$out/$1.png"; }
# the menu row on the empty desktop
menu_row() {
  rclick 900 600
  sleep 0.6
  local x y
  read -r x y <<<"$(grep "^menu:" "$log" | tail -1 | sed -n "s/.*\[row $1 \(-*[0-9]*\),\(-*[0-9]*\)\].*/\1 \2/p")"
  [ -n "${y:-}" ] || { fail "no menu row $1: $(grep '^menu:' "$log" | tail -1)"; return 0; }
  click "$x" "$y"
}
start() { # log, more
  log=$out/$1.log
  build/desk --stats --check-views --values ../looks --do 'app.close console' --do 'look Glass' "${@:2}" >"$log" 2>&1 &
  desk=$!
  for _ in $(seq 100); do grep -q '^state: ' "$log" && break; sleep 0.1; done
  sleep 2
}
stop() { kill "$desk" && wait "$desk" 2>/dev/null || true; }
icon_at() { grep "^desktop: " "$log" | tail -1 | grep -o 'notes\.txt[^]]*' | head -1; }

start desk --do 'night on=false'
before=$(icon_at)
menu_row 'Edit Widgets'
until_ "editing by the menu" 1 editing
shot editing-empty
press add-calendar
until_ "a calendar" 1 count calendar
press add-clock
press add-load
until_ "a clock" 1 count clock
until_ "the load" 1 count load
shot editing-day
# three on the grid, none over another
say "added: $(line | grep -o '\[\(calendar\|clock\|load\) [^]]*\]' | tr '\n' ' ')"
press add-clock
until_ "a second clock" 2 count clock
# the minus of the second clock (its corner) takes it off
read -r x y <<<"$(at clock 2)"
click $((x - 82 + 5)) $((y - 82 + 5))
until_ "one clock again" 1 count clock
# the clock dragged to the middle comes to rest on the grid; over the calendar, beside it
read -r x y <<<"$(at clock)"
drag "$x" "$y" 700 400
sleep 0.5
read -r x2 y2 <<<"$(at clock)"
[ "$x2" -gt 600 ] && [ $(((x2 - 82 - 16) % 90)) = 0 ] || fail "the clock did not come to the grid: $x2 $y2"
read -r cx cy <<<"$(at calendar)"
drag "$x2" "$y2" "$cx" "$cy"
sleep 0.5
read -r x3 y3 <<<"$(at clock)"
dx=$((x3 - cx)); dy=$((y3 - cy))
[ "${dx#-}" -ge 164 ] || [ "${dy#-}" -ge 164 ] || fail "the clock lies on the calendar: $x3 $y3 on $cx $cy"
drag "$x3" "$y3" 700 400
sleep 0.5
press "done"
until_ "Done ends it" 0 editing
until_ "three stay" 3 bash -c "grep '^widgets: ' '$log' | tail -1 | grep -o '\[[a-z]* ' | wc -l"
after=$(icon_at)
[ "$after" = "$before" ] || fail "the icon moved with no widget on it: $after"
# dragged onto the icons' corner, the icon gives way; dragged back, it returns
menu_row 'Edit Widgets'
until_ "editing" 1 editing
read -r x y <<<"$(at clock)"
drag "$x" "$y" 1900 100
sleep 0.8
[ "$(icon_at)" != "$before" ] || fail "the icon stayed under the widget: $(icon_at)"
shot icon-gives-way
read -r x2 y2 <<<"$(at clock)"
drag "$x2" "$y2" "$x" "$y"
sleep 0.8
[ "$(icon_at)" = "$before" ] || fail "the icon did not come back: '$(icon_at)' for '$before'"
press "done"
# outside editing nothing is dragged
read -r x y <<<"$(at clock)"
drag "$x" "$y" 1100 500
sleep 0.5
[ "$(at clock)" = "$x $y" ] || fail "dragged outside editing: $(at clock) from $x $y"
shot day
# an idle desk says nothing: from the start of a minute
[ "$(date +%-S)" -lt 50 ] || sleep 11
sleep 1
n=$(grep -c . "$log")
sleep 4
m=$(grep -c . "$log")
say "lines said in 4 s at rest: $((m - n))"
[ $((m - n)) -le 2 ] || fail "the desk does not rest: $((m - n)) lines"
# Esc, and a press on the empty desktop
menu_row 'Edit Widgets'
until_ "editing again" 1 editing
key -k Escape
until_ "Esc ends it" 0 editing
menu_row 'Edit Widgets'
until_ "editing" 1 editing
click 1500 400
until_ "a press on the empty desktop ends it" 0 editing
kept=$(grep '^look\.Glass\.desktop\.widgets = ' "$XDG_CONFIG_HOME/omaplane/settings.conf" || true)
say "kept: $kept"
[ -n "$kept" ] || fail "nothing kept in the settings file"
stop

# a restart, a window over them, Show the desktop, Notification Center's key, night
places() { line | grep -o '\[\(calendar\|clock\|load\) [^]]*\]' | sort | tr '\n' ' '; }
was=$(log=$out/desk.log; places)
start again --do 'night on=true' --do 'settings'
[ "$(places)" = "$was" ] || fail "after a restart: '$(places)' for '$was'"
shot night-window
key -M logo d -m logo
sleep 1.2
shot night-shown
key -M logo d -m logo
sleep 1
# Notification Center: the clock in the bar, then the key under its widgets
x=$(grep '^top:' "$log" | tail -1 | sed -n 's/.*\[time \([0-9]*\)+\([0-9]*\).*/\1 \2/p' | awk '{ print $1 + int($2 / 2) }')
click "$x" 15
sleep 1.2
shot night-notices
read -r ex ey <<<"$(grep '^notices: ' "$log" | tail -1 | sed -n 's/.*\[edit \([0-9]*\),\([0-9]*\).*/\1 \2/p')"
if [ -n "${ey:-}" ]; then
  click "$ex" "$ey"
  until_ "editing from Notification Center" 1 editing
  shot night-editing
  press "done"
  until_ "Done" 0 editing
else
  fail "no Edit Widgets key: $(grep '^notices: ' "$log" | tail -1)"
fi
stop
grep -i 'panic\|differs\|thread ' "$out"/desk.log "$out"/again.log && fail "errors in the log"
[ "$failed" = 0 ] || exit 1
say ok
