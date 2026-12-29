#!/usr/bin/env bash
# Copy and paste between two apps (tools/clipper.py) on the wire: what an app is offered and when, pipes handed
# on, serials and types an app has no business with, drags, and nothing held after 200 copies and pastes. The
# outer desktop's side is ../blood/tools/clip.sh. Run by check.sh, or alone.
#   tools/clip.sh [HOST]     (default build/host)
set -euo pipefail
cd "$(dirname "$0")/.."
bin=$(realpath "${1:-build/host}")
# shellcheck source=env.sh
source tools/env.sh

fail() { echo "FAIL: $*"; tail -n 20 "$work/a.log" "$work/b.log" | cut -c1-120; cat "${work:?}/host.err"; exit 1; }

list() { cmd list; echo "$reply"; }
start_host "$bin"
declare -A to win
n=0
for name in a b; do
  mkfifo "$work/$name.fifo"
  exec {fd}<>"$work/$name.fifo"
  to[$name]=$fd
  start_app "$name.out" timeout 60 python3 -I tools/clipper.py "$work/$name.log" "$work/$name.fifo"
  n=$((n + 1))
  cmd wait "$n" || { cat "$work/$name.out"; fail "app $name did not draw"; }
  win[$name]=$(list | grep -o 'win=[0-9]*' | tail -1 | cut -d= -f2)
done
tell() { local a=$1; shift; echo "$*" >&"${to[$a]}"; }
lines() { wc -l <"$work/$1.log"; }
heard() { # what, app, from, line
  for _ in $(seq 100); do
    tail -n "+$(($3 + 1))" "$work/$2.log" | grep -qxF -- "$4" && return 0
    sleep 0.05
  done
  fail "$1: app $2 did not log '$4'"
}
quiet() { # what, app, from
  sleep 0.2
  [ "$(lines "$2")" = "$3" ] || fail "$1: app $2 heard $(tail -n "+$(($3 + 1))" "$work/$2.log" | cut -c1-120 | tr '\n' ';')"
}
focus() { cmd focus "${win[$1]}"; }
got() { printf 'got %s %s %s %s' "$1" "$2" "${#3}" "$(printf %s "$3" | sha1sum | cut -c1-40)"; }
pastes() { # what, app, board, bytes
  local n
  n=$(lines "$2")
  tell "$2" paste "$3" text/plain
  heard "$1" "$2" "$n" "$(got "$3" text/plain "$4")"
}
# an app's copy, heard by itself: it has the keys
copies() { # app, board, text
  local n
  n=$(lines "$1")
  tell "$1" copy "$2" "text/plain=$3"
  heard "$1 copies" "$1" "$n" "offer $2 text/plain"
}

focus a
heard "the offer with the keys" a 0 "offer clipboard none"
heard "the primary one" a 0 "offer primary none"
b=$(lines b)
copies a clipboard one
copies a primary two
quiet "an app without the keys gets no offer" b "$b"
focus b
heard "offered with the keys" b "$b" "offer clipboard text/plain"
heard "offered with the keys" b "$b" "offer primary text/plain"
pastes "clipboard" b clipboard one
pastes "primary" b primary two
echo "ok copied in one app, pasted in the other, both selections; no offer without the keys"

# serials: never given, none at all, and one from before what is selected now
for serial in 999999999 0; do
  n=$(lines b)
  tell b serial clipboard "$serial"
  heard "serial $serial" b "$n" "cancelled clipboard"
done
pastes "after bad serials" b clipboard one
copies b clipboard newer
a=$(lines a)
tell a copy clipboard text/plain=older
heard "a serial from before the newer copy" a "$a" "cancelled clipboard"
pastes "the newer copy stays" b clipboard newer
echo "ok bad serials are refused"

# the offer before this one gives nothing
copies b clipboard newest
n=$(lines b)
tell b old clipboard text/plain
heard "an old offer" b "$n" "$(got clipboard text/plain "")"
echo "ok an old offer gives nothing"

n=$(lines b)
tell b hostile
for _ in $(seq 100); do
  tail -n "+$((n + 1))" "$work/b.log" | grep -q '^offer clipboard text/plain,many/' && break
  sleep 0.05
done
types=$(tail -n "+$((n + 1))" "$work/b.log" | grep '^offer clipboard' | cut -d' ' -f3)
[[ $types == text/plain,many/0,*,many/126 ]] || fail "too long and too many types: ${types:0:80}"
n=$(lines b)
tell b drag
heard "a drag is over at once" b "$n" "cancelled clipboard"
echo "ok types too long or too many are dropped, a drag is over"

held() { find "/proc/$host_pid/fd" -mindepth 1 | wc -l; }
objects() { list | grep -o 'objects=[0-9]*' | cut -d= -f2; }
copies b clipboard counted
pastes "before counting" b clipboard counted
files=$(held) things=$(objects)
tell b many clipboard 200
n=$(lines b)
# a type of its own, to know its offer from those of the 200
tell b copy clipboard text/x-never=never
heard "a source that never answers" b "$n" "offer clipboard text/x-never"
for _ in $(seq 200); do echo "paste clipboard text/x-never"; done >&"${to[b]}"
for _ in $(seq 100); do
  [ "$(grep -c '^send clipboard text/x-never' "$work/b.log")" -ge 200 ] && break
  sleep 0.05
done
[ "$(grep -c '^send clipboard text/x-never' "$work/b.log")" -ge 200 ] || fail "200 pastes did not all reach the source"
copies b clipboard answered
pastes "after 200 that are never answered" b clipboard answered
[ "$(held)" = "$files" ] || fail "descriptors: $files before, $(held) after 200 copies and pastes"
(($(objects) <= things + 4)) || fail "objects: $things before, $(objects) after"
echo "ok 200 copies and 200 unanswered pastes leave nothing: $files descriptors, $things objects"

a=$(lines a)
focus a
heard "a" a "$a" "offer clipboard text/plain"
a=$(lines a)
tell b quit
heard "the app that copied closed" a "$a" "offer clipboard none"
tell a quit
for _ in $(seq 100); do
  [[ $(list) == "ok objects=0 "* ]] && break
  sleep 0.05
done
[[ $(list) == "ok objects=0 surfaces=0 "* ]] || fail "left over: $(list)"
echo "ok the source closed, nothing left"
cmd quit
