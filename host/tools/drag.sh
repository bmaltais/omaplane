#!/usr/bin/env bash
# Drag and drop between two apps (tools/clipper.py) on the wire: who hears what, a copy and a move, the ways a
# drag is called off, and that no app can keep the pointer: one that hangs, one that ends. Run by check.sh.
#   tools/drag.sh [HOST]     (default build/host)
set -euo pipefail
cd "$(dirname "$0")/.."
bin=$(realpath "${1:-build/host}")
# shellcheck source-path=SCRIPTDIR source=env.sh
source tools/env.sh

fail() { echo "FAIL: $*"; tail -n 20 "$work/a.log" "$work/b.log"; cat "${work:?}/host.err"; exit 1; }

start_host "$bin"
declare -A to win of
n=0
for name in a b; do
  mkfifo "$work/$name.fifo"
  exec {fd}<>"$work/$name.fifo"
  to[$name]=$fd
  start_app "$name.out" timeout 40 python3 -I tools/clipper.py "$work/$name.log" "$work/$name.fifo"
  of[$name]=$app
  n=$((n + 1))
  cmd wait "$n" || { cat "$work/$name.out"; fail "app $name did not draw"; }
  cmd list
  win[$name]=$(grep -o 'win=[0-9]*' <<<"$reply" | tail -1 | cut -d= -f2)
done
tell() { local a=$1; shift; echo "$*" >&"${to[$a]}"; }
lines() { wc -l <"$work/$1.log"; }
heard() { # what, app, from, line
  for _ in $(seq 60); do
    grep -qxF -- "$4" <(tail -n "+$(($3 + 1))" "$work/$2.log") && return 0
    sleep 0.05
  done
  fail "$1: app $2 did not log '$4'"
}
never() { # what, app, from, line
  ! grep -qxF -- "$4" <(tail -n "+$(($3 + 1))" "$work/$2.log") || fail "$1: app $2 logged '$4'"
}
over() { cmd motion "${win[$1]}" "$2" 20; }
# a press on app a, and a drag of TEXT from it that copies and moves
drag() {
  local n
  cmd motion 0 0 0
  over a 10
  n=$(lines a)
  cmd button 272 down
  heard "the press" a "$n" press
  tell a "drag 3 $1"
  heard "the drag takes the pointer" a "$n" "pointer out"
}
sum() { printf %s "$1" | sha1sum | cut -d' ' -f1; }

tell b take 3 1
na=$(lines a) nb=$(lines b)
drag one
over b 20
heard "enter" b "$nb" "dnd enter"
heard "the target's wish" a "$na" "action 1"
cmd button 272 up
heard "drop" b "$nb" "dnd drop"
heard "the data" b "$nb" "got clipboard text/plain 3 $(sum one)"
heard "done" a "$na" performed
heard "finish" a "$na" finished
echo "ok dropped on another app: entered, copied, finished"

na=$(lines a) nb=$(lines b)
drag two
over b 20
heard "enter" b "$nb" "dnd enter"
cmd key 42 down
heard "Shift moves" a "$na" "action 2"
cmd key 42 up
cmd key 29 down
heard "Ctrl copies" a "$na" "action 1"
cmd key 29 up
cmd key 1 down
cmd key 1 up
heard "Esc" a "$na" "cancelled clipboard"
heard "Esc" b "$nb" "dnd leave"
cmd button 272 up
never "Esc" b "$nb" "dnd drop"
echo "ok Shift moves, Ctrl copies, Esc calls it off"

na=$(lines a) nb=$(lines b)
drag three
over b 20
heard "enter" b "$nb" "dnd enter"
cmd motion 0 0 0
heard "out" b "$nb" "dnd leave"
cmd button 272 up
heard "let go over nothing" a "$na" "cancelled clipboard"
echo "ok let go over nothing: the app keeps its thing"

# a target that hangs: nothing is taken, and the pointer is free again
na=$(lines a)
kill -STOP "$(pgrep -P "${of[b]}")"
drag four
over b 20
cmd button 272 up
heard "let go over a hung app" a "$na" "cancelled clipboard"
over a 30
n=$(lines a)
cmd button 272 down
heard "the pointer after a hung target" a "$n" press
cmd button 272 up
kill -CONT "$(pgrep -P "${of[b]}")"
echo "ok a hung app keeps no pointer"

# the source ends in the middle of a drag
nb=$(lines b)
drag five
over b 20
heard "enter" b "$nb" "dnd enter"
{ kill -9 "$(pgrep -P "${of[a]}")"; wait "${of[a]}"; } 2>/dev/null || true
heard "the source ended" b "$nb" "dnd leave"
cmd button 272 up
never "after its source ended" b "$nb" "dnd drop"
over b 40
nb=$(lines b)
cmd button 272 down
heard "the pointer after its source ended" b "$nb" press
cmd button 272 up
echo "ok a drag whose app ends is over, the pointer goes on"
cmd quit
