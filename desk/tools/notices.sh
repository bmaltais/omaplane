#!/usr/bin/env bash
# Notification Center by real pointer and keys, in one hidden session with a made-up home: its two files of notices
# are written here, so no real notice is ever read. Checked: a press on the clock opens it and it comes from the
# edge; the notices stacked by app, newest first, unfolded, one closed, a stack and all cleared, here only (the
# files are left as they were); a press on a card starts nothing; a new notice while open; the clock again, Esc and
# a press beside close it; nothing is drawn at rest; no word of a notice is in the log. Pictures by day and night.
# Then Skylight: the same as a pane over the month, its key for do not disturb (made-up commands), and the wheel.
#   tools/notices.sh [OUT]
# shellcheck disable=SC2329
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

if [ -z "${NOTICES_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out notices)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  dir=$(mktemp -d /tmp/desk-notices.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  mkdir -p "$dir/home/.local/state/omarchy/notifications"
  hide=()
  for at in "$HOME/.config/omarchy" "$HOME/.config/hypr" "$HOME/.local/state/omarchy"; do
    [ -d "$at" ] && hide+=(--tmpfs "$at")
  done
  status=0
  start=$SECONDS
  # the person's own notices are out of reach, whatever HOME says
  timeout 220 bwrap --dev-bind / / "${hide[@]}" --unshare-net --unshare-pid --proc /proc --die-with-parent \
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY NOTICES_INSIDE="$dir" GIO_USE_VFS=local \
    tools/headless.sh "$here/tools/notices.sh" "$out" || status=$?
  echo "notices: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

dir=$NOTICES_INSIDE
out=$1
: "${OMAPLANE_HEADLESS:?only inside tools/headless.sh}"
export HOME=$dir/home
files=$HOME/.local/state/omarchy/notifications
now=$(date +%s)
row() { # key, app, summary, body, seconds ago
  printf '{"key":"%s","app":"%s","summary":"%s","body":"%s","ts":%s,"closed_ts":%s,"execArgv":"[\\"touch\\",\\"%s/ran\\"]"}' \
    "$1" "$2" "$3" "$4" "$((now - $5))" "$((now - $5))" "$dir"
}
printf '[%s,%s,%s,%s]\n' \
  "$(row n4 Mail 'Made-up Sender' 'A made-up line about nothing at all, long enough that it runs on to a second line of its card and then some more' 20)" \
  "$(row n3 Chat 'Team room' '<b>Lunch</b> at noon &amp; bring cups' 300)" \
  "$(row n2 Mail 'Another Sender' 'Second made-up message' 900)" \
  "$(row n1 Mail 'A Third' 'Third made-up message' 7500)" >"$files/history.json"
echo '[]' >"$files/live.json"
before=$(sha256sum "$files/history.json" | cut -d' ' -f1)
# one of the senders is an installed app, with a picture of its own
mkdir -p "$XDG_DATA_HOME/applications"
printf '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect width="64" height="64" rx="14" fill="#2f7de1"/></svg>\n' >"$dir/mail.svg"
printf '[Desktop Entry]\nType=Application\nName=Mail\nExec=true\nIcon=%s/mail.svg\n' "$dir" >"$XDG_DATA_HOME/applications/made-up-mail.desktop"

failed=0
say() { echo "notices: $*"; }
fail() { say "FAILED: $*"; failed=1; }
log=$out/desk.log
mkfifo "$dir/pointer.fifo"
"$out/pointer" <"$dir/pointer.fifo" &
pointer=$!
exec 3>"$dir/pointer.fifo"
desk=
trap 'kill $desk "$pointer" 2>/dev/null || true; wait $desk 2>/dev/null || true' EXIT
build/desk --stats --check-views --do 'app.close console' --do 'look Glass' >"$log" 2>&1 &
desk=$!
point() { echo "$*" >&3; sleep 0.07; }
click() { point "to $1 $2"; point down; point up; }
quiet() { point "to 400 900"; }
key() { wtype -s 100 -d 30 "$@"; }
line() { grep "^notices: " "$log" | tail -1 || true; }
has() { line | grep -cF -- "$1" || true; }
at() { line | grep -o "\[$1 [0-9]*,[0-9]*\]" | sed -n "${2:-1}p" | sed 's/.* \([0-9]*\),\([0-9]*\)\]/\1 \2/'; }
press() { # spot, which
  local x y
  read -r x y <<<"$(at "$1" "${2:-1}")"
  [ -n "${y:-}" ] || { fail "nothing called $1: $(line)"; return 0; }
  click "$x" "$y"
}
until_() { # what, wanted, command...
  local got=
  for _ in $(seq 50); do
    got=$("${@:3}")
    [ "$got" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: '$got', not '$2': $(line)"
}
key_at() { grep "^top:" "$log" | tail -1 | sed -n 's/.*\[time \([0-9]*\)+\([0-9]*\).*/\1 \2/p'; }
bar_has_key() { grep "^top:" "$log" | tail -1 | grep -c '\[time ' || true; }
press_clock() {
  local x w
  read -r x w <<<"$(key_at)"
  [ -n "${w:-}" ] || { fail "no clock in the bar"; return 0; }
  click $((x + w / 2)) 15
}
open_it() {
  press_clock
  until_ "open" 1 has 'open true far 1.0 '
}
closed() { until_ "${1:-closed}" 0 has 'open true '; }
shot() { sleep 0.7; grim "$out/$1.png"; }
lines() { grep -c . "$log" || true; }

until_ "the clock in the bar" 1 bar_has_key
sleep 0.5
[ -z "$(line)" ] || fail "something of it before it was opened: $(line)"
open_it
until_ "four notices in two stacks" 1 has 'count 4 stacks 2 unfolded 0 gone 0 icons 1 first 0 off 0 '
quiet
shot day
sleep 1
n=$(lines)
sleep 2
say "lines said in 2 s at rest, open: $(($(lines) - n))"
# the wheel sends a stack up and out, and brings it back
point "to 1700 400"
point "wheel -1"
until_ "one stack sent up" 1 has 'first 1 '
point "wheel 1"
until_ "and back" 1 has 'first 0 '
# the stack unfolds, and folds
press card
until_ "Mail unfolded" 1 has 'stacks 2 unfolded 1 '
quiet
shot day-unfolded
press less
until_ "folded" 1 has 'unfolded 0 '
press card
until_ "unfolded again" 1 has 'unfolded 1 '
# the key on a card's corner comes with the pointer
read -r x y <<<"$(at card 2)"
point "to $x $y"
shot day-pointed
press close 2
until_ "one closed" 1 has 'count 3 '
# a card of one: a press goes to its app, which is not open: nothing happens, and nothing is run
press card 3
sleep 0.5
[ ! -e "$dir/ran" ] || fail "a notice's command was run"
[ "$(has 'open true ')" = 1 ] || fail "a press on a card closed it"
# a new one while it is open
printf '[%s]\n' "$(row n9 Clock 'Made-up alarm' 'Ring' 0)" >"$files/live.json"
quiet
sleep 0.6
point "to 420 900"
until_ "the new one" 1 has 'count 4 stacks 3 '
press closestack
until_ "Mail's stack gone" 1 has 'count 2 stacks 2 '
press clear
quiet
until_ "all gone" 1 has 'count 0 stacks 0 '
shot day-empty
[ "$(sha256sum "$files/history.json" | cut -d' ' -f1)" = "$before" ] || fail "the history file was changed"
# the clock again closes it
press_clock
closed "the clock again"
# and they stay cleared; one more notice is there
open_it
until_ "still cleared" 1 has 'count 0 '
key -k Escape
closed "Esc"
printf '[%s,%s]\n' "$(row n10 Chat 'Team room' 'One more made-up line' 10)" "$(row n11 Chat 'Team room' 'And another' 4000)" >"$files/live.json"
open_it
until_ "two more" 1 has 'count 2 stacks 1 '
click 700 600
closed "a press beside"
sleep 1.5
# from the start of a minute: the clock's turning is a picture of its own
[ "$(date +%-S)" -lt 55 ] || sleep 6
n=$(lines)
sleep 2
say "lines said in 2 s at rest, closed: $(($(lines) - n))"
[ "$(($(lines) - n))" -le 1 ] || fail "the desk goes on when it is closed"
# the search has a row for it
build_key() { grep "^top:" "$log" | tail -1 | sed -n 's/.*\[search \([0-9]*\)+\([0-9]*\).*/\1 \2/p'; }
read -r x w <<<"$(build_key)"
click $((x + w / 2)) 15
found() { grep "^search:" "$log" | tail -1 | grep -c -- "$1" || true; }
until_ "the search" 1 found ' rows'
key "notification center"
until_ "its row is chosen" 1 found 'chosen 0 \[Notification Center\]'
if [ "$(found 'chosen 0 \[Notification Center\]')" = 1 ]; then
  key -k Return
  until_ "opened from the search" 1 has 'open true far 1.0 '
  key -k Escape
  closed "Esc after the search"
else
  key -k Escape
fi
# by night
printf '[%s,%s,%s]\n' \
  "$(row m1 Mail 'Made-up Sender' 'A made-up line about nothing at all, long enough that it runs on to a second line of its card' 40)" \
  "$(row m2 Mail 'Another Sender' 'Second made-up message' 900)" \
  "$(row m3 Chat 'Team room' 'Lunch at noon' 1900)" >"$files/live.json"
echo '[]' >"$files/history.json"
kill "$desk" && wait "$desk" 2>/dev/null || true
log=$out/night.log
build/desk --stats --check-views --do 'app.close console' --do 'look Glass' --do 'night on=true' >"$log" 2>&1 &
desk=$!
until_ "the clock in the bar by night" 1 bar_has_key
sleep 0.5
open_it
until_ "open by night" 1 has 'count 3 stacks 2 '
quiet
shot night
kill -0 "$desk" || fail "the desk has ended"
for w in 'Made-up Sender' 'Team room' 'Lunch' 'made-up message'; do
  ! grep -qF -- "$w" "$out/desk.log" "$out/night.log" || fail "a notice's words are in the log"
done
# ---- Skylight: the same notices as a pane over the month, which the taskbar's clock opens ----
kill "$desk" && wait "$desk" 2>/dev/null || true
# do not disturb is two made-up commands of Omarchy's
mkdir -p "$dir/system"
printf '#!/bin/sh\nif [ -e %s/dnd ]; then echo on; else echo off; fi\n' "$dir" >"$dir/system/omarchy-shell"
printf '#!/bin/sh\nif [ -e %s/dnd ]; then rm %s/dnd; else : >%s/dnd; fi\n' "$dir" "$dir" "$dir" >"$dir/system/omarchy-toggle-notification-silencing"
chmod +x "$dir/system/"*
export OMAPLANE_SYSTEM=$dir/system
line() { grep "^clock: " "$log" | tail -1 || true; }
on_bar() { grep "^dock: " "$log" | tail -1 | grep -o '{clock [0-9]*,[0-9]*' | grep -o '[0-9]*,[0-9]*' | tr ',' ' ' || true; }
on_bar_there() { [ -n "$(on_bar)" ] && echo 1 || echo 0; }
# shellcheck disable=SC2046
press_taskbar() { click $(on_bar); }
box() { line | sed -n "s/.* $1 \([0-9]*\),\([0-9]*\),\([0-9]*\),\([0-9]*\) .*/\1 \2 \3 \4/p"; }
titled() { line | sed -n 's/.* month \[\([^]]*\)\].*/\1/p'; }
skylight() { # log, more
  log=$out/$1.log
  build/desk --stats --check-views --do 'app.close console' --do 'look Skylight' "${@:2}" >"$log" 2>&1 &
  desk=$!
  until_ "the clock on the taskbar" 1 on_bar_there
  sleep 0.5
  press_taskbar
  until_ "Skylight's panes open" 1 has 'open true far 1.0 '
}
# the two panes: as wide, at the same place across, 12 px between
stands() {
  local mx my mw _ nx ny nw nh
  read -r mx my mw _ <<<"$(box pane)"
  read -r nx ny nw nh <<<"$(box notices)"
  [ "${nx:-}" = "${mx:-x}" ] && [ "${nw:-}" = "$mw" ] && [ $((ny + nh + 12)) = "$my" ] || fail "$1: the panes do not line up: $(line)"
}
printf '[%s,%s,%s,%s]\n' \
  "$(row s4 Mail 'Made-up Sender' 'A made-up line about nothing at all, long enough that it runs on to a second line of its card and then some more' 20)" \
  "$(row s3 Chat 'Team room' '<b>Lunch</b> at noon &amp; bring cups' 300)" \
  "$(row s2 Mail 'Another Sender' 'Second made-up message' 900)" \
  "$(row s1 Mail 'A Third' 'Third made-up message' 1500)" >"$files/history.json"
echo '[]' >"$files/live.json"
before=$(sha256sum "$files/history.json" | cut -d' ' -f1)
skylight skylight --do 'night on=false'
until_ "four notices over the month, the switch read" 1 has 'count 4 stacks 2 first 0 gone 0 icons 1 quiet off '
stands "with notices"
quiet
shot sky-day
sleep 1
n=$(lines)
sleep 2
[ "$(($(lines) - n))" -le 1 ] || fail "the desk goes on while the panes are open at rest: $(($(lines) - n)) lines"
read -r x y <<<"$(at card 2)"
point "to $x $y"
shot sky-day-pointed
press close 2
until_ "one closed" 1 has 'count 3 stacks 2 first 0 gone 1 '
press card 2
sleep 0.5
[ ! -e "$dir/ran" ] || fail "a notice's command was run"
[ "$(has 'open true ')" = 1 ] || fail "a press on a card closed it"
press bell
until_ "do not disturb on" 1 has 'quiet on '
[ -e "$dir/dnd" ] || fail "the switch was not run"
quiet
shot sky-day-quiet
press bell
until_ "and off again" 1 has 'quiet off '
press clear
until_ "all cleared" 1 has 'count 0 stacks 0 '
stands "with none"
read -r _ _ _ h <<<"$(box notices)"
[ "$h" -lt 120 ] || fail "with none it is $h high"
quiet
shot sky-day-empty
[ "$(sha256sum "$files/history.json" | cut -d' ' -f1)" = "$before" ] || fail "the history file was changed by Skylight's pane"
press_taskbar
until_ "the clock again closes both" 0 has 'open true '
# more than the room holds: the wheel moves through them, over the month it still turns the month
many=$(for i in $(seq 14); do row "w$i" "App$((i / 5))" "Made-up title $i" 'A made-up line' $((i * 60)); echo; done | paste -sd,)
printf '[%s]\n' "$many" >"$files/history.json"
# (a press on the clock straight after the one that closed it is not taken)
quiet
sleep 0.6
press_taskbar
until_ "many" 1 has 'count 14 stacks 3 first 0 '
read -r nx ny _ _ <<<"$(box notices)"
point "to $((nx + 100)) $((ny + 200))"
point "wheel -1"
until_ "one gone up" 1 has 'first 1 '
for _ in $(seq 16); do point "wheel -1"; done
sleep 0.5
last_first=$(line | sed -n 's/.* first \([0-9]*\) .*/\1/p')
[ "$last_first" -gt 1 ] && [ "$last_first" -lt 13 ] || fail "the wheel goes past the last: first $last_first"
[ "$(has '[card ')" = 1 ] || fail "no card after the wheel: $(line)"
shot sky-day-many
for _ in $(seq 16); do point "wheel 1"; done
until_ "and back to the top" 1 has 'first 0 '
was=$(titled)
read -r mx my _ _ <<<"$(box pane)"
point "to $((mx + 100)) $((my + 200))"
point "wheel 1"
sleep 0.5
[ "$(titled)" != "$was" ] || fail "the wheel over the month does not turn it: $(line)"
key -k Escape
until_ "Esc closes both" 0 has 'open true '
kill "$desk" && wait "$desk" 2>/dev/null || true
printf '[%s,%s,%s]\n' \
  "$(row k1 Mail 'Made-up Sender' 'A made-up line about nothing at all, long enough that it runs on to a second line of its card' 40)" \
  "$(row k2 Mail 'Another Sender' 'Second made-up message' 900)" \
  "$(row k3 Chat 'Team room' 'Lunch at noon' 1900)" >"$files/history.json"
skylight skylight-night --do 'night on=true'
until_ "three by night" 1 has 'count 3 stacks 2 '
quiet
shot sky-night
for w in 'Made-up Sender' 'Team room' 'Lunch' 'made-up message' 'Made-up title'; do
  ! grep -qF -- "$w" "$out/skylight.log" "$out/skylight-night.log" || fail "a notice's words are in the log"
done
grep -E 'panic|error:' "$log" | head -5 || true
[ "$failed" = 0 ] && say ok
exit "$failed"
