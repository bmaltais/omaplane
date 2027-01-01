# shellcheck shell=bash
# What the window checks share (tools/front.sh and the like): each part of a check runs in a hidden sway of
# its own, the parts side by side. A check sources this, defines `part_NAME` functions and `entries` (the
# desktop entries its apps are started by), and ends with:  checks NAME "$@" -- PART...
# Sourced, not run. Every desk has a host for its apps, as it does in use: one that has lost its desk, else one of
# its own. With OMAPLANE_HERE=1 it serves them itself (`--host-here`), and with OMAPLANE_APART=1 one started by
# hand (`desk --host`) waits for it.
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD
failed=0
desk=
pointer=
hostd=
way=()
# A check that measures the desk at rest sets `keeper=("${no_keeper[@]}")`: a kept shell's tmux draws the screen
# again 5 s after it starts, a picture at rest that is not the desk's.
keeper=()
# shellcheck disable=SC2034
no_keeper=(--change app.shells=0)

say() { echo "$check: $*"; }
fail() { say "FAILED ($part): $*"; failed=1; }
entry() { # id, name, command line
  printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\n' "$2" "$3" >"$out/data/applications/$1.desktop"
}

checks() {
  check=$1
  shift
  if [ -n "${OMAPLANE_HEADLESS:-}" ]; then
    in_session "$2" "$3"
    exit "$failed"
  fi
  local given=()
  while [ "$1" != -- ]; do given+=("$1") && shift; done
  shift
  # parts named after the folder: only those
  [ ${#given[@]} -lt 2 ] || set -- "${given[@]:1}"
  out=$(realpath -m "${given[0]:-$(fresh_out "$check")}")
  rm -rf "$out"
  mkdir -p "$out/data/applications"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  entries
  local p start=$SECONDS status=0
  declare -A job
  for p in "$@"; do
    mkdir -p "$out/$p/home"
    # its time runs from when it has a session: with a published desk in use they wait their turn (headless.sh)
    nice tools/headless.sh timeout 100 "$here/tools/$check.sh" --in "$out" "$p" >"$out/$p.log" 2>&1 &
    job[$p]=$!
  done
  for p in "$@"; do
    local s=0
    wait "${job[$p]}" || s=$?
    cat "$out/$p.log"
    [ "$s" = 0 ] || { echo "$check: part $p failed (exit $s)" && status=1; }
  done
  echo "$check: in $((SECONDS - start)) s, pictures in $out"
  [ "$status" = 0 ] && echo "$check: ok"
  exit "$status"
}

# the options of the desk about to start; with OMAPLANE_APART, the host started by hand that it takes
host_first() {
  [ -z "${OMAPLANE_HERE:-}" ] || way=(--host-here)
  [ -n "${OMAPLANE_APART:-}" ] || return 0
  build/desk --host >"$dir/host.log" 2>&1 &
  hostd=$!
  way=()
  logged "the host did not start" "$dir/host.log" 'apps at '
}
# where the host of the desk there is takes apps: a host says it on its error output, a desk's own on its desk's
apps_socket() { cat "$dir/host.log" "$dir/desk.log" 2>/dev/null | sed -n 's/.*apps at //p' | head -1; }
# the host a desk started for itself; nothing when it has none
own_host() { pgrep -P "${1:-$desk}" -f -- '--host-own' || true; }
# every host of this session, whoever started it: by what it was given, so never one of the person's
hosts_here() {
  local p
  for p in $(pgrep -f -- ' --host(-own [^ ]*)?$' || true); do
    ! { grep -qzxF "XDG_RUNTIME_DIR=$OMAPLANE_HEADLESS" "/proc/$p/environ"; } 2>/dev/null || echo "$p"
  done
}
# until no process $1; whether it went
went() {
  for _ in $(seq 50); do kill -0 "$1" 2>/dev/null || return 0; sleep 0.1; done
  return 1
}
# the host of the desk there is, whoever started it, and the process whose children its apps are
its_host() { echo "${hostd:-$(own_host)}"; }
apps_parent() { local h; h=$(its_host); echo "${h:-$desk}"; }
host_end() {
  [ -n "$hostd" ] || return 0
  kill "$hostd" 2>/dev/null || true
  wait "$hostd" 2>/dev/null || true
  hostd=
}

# ends the program, the hosts and every app they started, each the leader of a group of its own: neither a killed
# desk nor its host, which outlives it, ends them
stop() {
  local hosts h p k kids=
  hosts=$(hosts_here)
  # a desk that was killed without a host leaves nothing for us
  [ -n "$desk$hosts" ] || { host_end; return 0; }
  # with a host the apps are its children
  for p in $desk $hosts; do
    for k in $(pgrep -P "$p" || true); do grep -qx "$k" <<<"$hosts" || kids="$kids $k"; done
  done
  if [ -n "$desk" ]; then
    kill "$desk" 2>/dev/null || true
    wait "$desk" 2>/dev/null || true
  fi
  for k in $kids; do kill -- "-$k" 2>/dev/null || true; done
  tools/end-shells.sh || true
  desk=
  # a host outlives its desk while it has an app, and one that was started inside an app is none of the groups
  # above: the host is ended, and its apps lose their server
  for h in $hosts; do
    kill "$h" 2>/dev/null || true
    went "$h" || { fail "a host does not end"; kill -9 "$h"; }
  done
  host_end
  ! grep -s 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$dir/desk.log" || fail "validation messages"
  # every desk runs with --check-views: a picture that was not drawn and should have been
  ! grep -s -m 3 'views differ' "$dir/desk.log" || fail "a view shows a stale picture"
  return 0
}

in_session() { # out, part
  out=$1 part=$2 dir=$1/$2
  export HOME=$dir/home XDG_CONFIG_HOME=$dir/home/.config XDG_CACHE_HOME=$dir/cache XDG_DATA_HOME=$out/data
  SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
  export SWAYSOCK
  trap 'stop; kill $pointer 2>/dev/null || true' EXIT
  trap 'exit 1' TERM INT
  mkfifo "$dir/pointer.fifo"
  "$out/pointer" <"$dir/pointer.fifo" &
  pointer=$!
  exec 3>"$dir/pointer.fifo"
  rm "$dir/pointer.fifo"
  local s=$SECONDS
  "part_$part"
  stop
  [ "$failed" = 0 ] && say "ok $part ($((SECONDS - s)) s)"
  return 0
}

point() { echo "$*" >&3; sleep 0.07; }
click() { point "to $1 $2"; point down; point up; }
double() { click "$1" "$2"; point down; point up; }
# a drag from x y to x y, held a moment before it is let go
drag() {
  point "to $1 $2"
  point down
  point "to $((($1 + $3) / 2)) $((($2 + $4) / 2))"
  point "to $3 $4"
  sleep 0.25
  point up
}
log() { echo "$dir/desk.log"; }
plane() { grep '^plane' "$dir/desk.log" | tail -1; }
state() { grep '^state' "$dir/desk.log" | tail -1; }
frames() { grep -c '^frame' "$dir/desk.log" || true; }
# waits until no frame has been drawn for 0.3 s, and at least one has been
settle() {
  local a b
  sleep 0.15
  a=$(frames)
  for _ in $(seq 33); do
    sleep 0.3
    b=$(frames)
    [ "$a" != "$b" ] || [ "$a" = 0 ] || return 0
    a=$b
  done
  fail "never settled"
}
# These wait up to 25 s: with other work on the machine a start can take many times its usual two.
until_() { # what, text the plane line has
  for _ in $(seq 250); do
    [[ "$(plane) " == *"$2"* ]] && return 0
    sleep 0.1
  done
  fail "$1: $(plane)"
}
logged() { # what, file, extended regular expression
  for _ in $(seq 250); do
    grep -qE -- "$3" "$2" 2>/dev/null && return 0
    sleep 0.1
  done
  fail "$1: no '$3' in $(tail -5 "$2" 2>/dev/null | tr '\n' ';')"
}
# the last line of one kind the program printed (plane, state, front, search, menu, things, apps)
last() { grep "^$1:" "$dir/desk.log" | tail -1; }
await() { # what, kind of line, text it has
  for _ in $(seq 250); do
    [[ "$(last "$2") " == *"$3"* ]] && return 0
    sleep 0.1
  done
  fail "$1: $(last "$2")"
}
has() { [[ "$(last "$2") " == *"$3"* ]] || fail "$1: $(last "$2")"; }
# keys, and the picture at rest again
press() { wtype -s 100 -d 20 "$@"; settle; }
# until this command holds; what was waited for
holds() { # what, command
  local what=$1
  shift
  for _ in $(seq 250); do
    if "$@" 2>/dev/null; then return 0; fi
    sleep 0.1
  done
  fail "$what: $(plane)"
}
# a short film for players and pages
film() { # file
  timeout 60 nice ffmpeg -nostdin -loglevel error -f lavfi -i testsrc2=size=640x360:rate=30 -t 10 \
    -c:v libx264 -preset ultrafast -pix_fmt yuv420p -y "$1"
}
gone() { # what, the plane's name of an app or thing
  for _ in $(seq 100); do
    [[ "$(plane)" == *"$2 "* ]] || return 0
    sleep 0.1
  done
  fail "$1: $(plane)"
}
ticks() { awk '{ print $14 + $15 }' "/proc/$desk/stat"; }
resident() { awk '/^VmRSS/ { print $2 }' "/proc/$desk/status"; }
rests() { # what: no frame and no processor time while nothing happens
  local a t
  sleep 0.4
  # the clock draws one picture as the minute turns: not while that is near
  [ "$(date +%-S)" -lt 58 ] || sleep 3
  a=$(frames) t=$(ticks)
  sleep 1
  # what each of them changed: seen twice under load (three pictures), the cause not known
  [ "$(frames)" = "$a" ] || { awk -v a="$a" '/^frame/ { n++ } n > a' "$dir/desk.log" | cut -c1-300; fail "$1: frames at rest: $a -> $(frames)"; }
  # other work on the machine makes a tick or two more of one second, and a start's last work may still run: a desk
  # that is busy is so in each of them
  for _ in 1 2 3 4 5; do
    [ $(($(ticks) - t)) -gt 2 ] || return 0
    t=$(ticks)
    sleep 1
  done
  fail "$1: $(($(ticks) - t)) ticks of processor time a second at rest"
}
# how many pixels of two pictures differ, within a crop if one is given
differ() { # picture, picture, crop
  local crop=()
  [ -z "${3:-}" ] || crop=(-crop "$3" +repage)
  magick \( "$1" "${crop[@]}" \) \( "$2" "${crop[@]}" \) -alpha off -compose difference -composite -separate -evaluate-sequence max -threshold 0 -format '%[fx:round(mean*w*h)]' info:
}
# the card a quit asks with when app windows are open, answered so that the apps end too: its left key, or with
# the apps served by the desk itself Enter, which quits
close_them() {
  await "no question before the quit" front 'asks [Quit omaplane?]'
  [ -n "${OMAPLANE_HERE:-}" ] || wtype -s 100 -k Left
  wtype -s 100 -k Return
}
alive() {
  kill -0 "$desk" 2>/dev/null || fail "the program ended: $(tail -5 "$dir/desk.log")"
}
run() {
  stop
  : >"$dir/desk.log"
  host_first
  build/desk --demo-sound --stats --check-views --app-wait 2 "${way[@]}" "${keeper[@]}" "$@" >"$dir/desk.log" 2>&1 &
  desk=$!
}
# field 1..4 (x, y, width, height) of slab $1
of() { plane | sed "s/.*| $1 [a-z]* at=\(-*[0-9]*\),\(-*[0-9]*\) size=\([0-9]*\)x\([0-9]*\) .*/\\$2/"; }
# x,y wxh of slab $1
place() { echo "$(of "$1" 1),$(of "$1" 2) $(of "$1" 3)x$(of "$1" 4)"; }
middle() { plane | sed 's/.* middle=\([^ ]*\) .*/\1/'; }
view() { plane | sed 's/.* \(middle=[^ ]* tilt=[^ ]* turn=[^ ]* zoom=[^ ]*\).*/\1/'; }
# the number of the window of slab $1: the one at the slab's place in the line of the windows
win_of() { last apps | grep -oE "[0-9]+ [0-9]+x[0-9]+ at $(of "$1" 1),$(of "$1" 2) " | cut -d' ' -f1; }
# a point of the screen for a point of the plane, straight at zoom 1
at() {
  local m
  m=$(middle)
  echo "$(($1 - ${m%,*} + 960)) $(($2 - ${m#*,} + 540))"
}
# where the view sees the point U V of window number N (from its corner, in its pixels; the bar is above, V < 0)
seen() { python3 tools/seen.py "$(grep '^apps' "$dir/desk.log" | tail -1)" "$1" "$2" "$3"; }
# the screen point of U V of a slab's window, straight at zoom 1
on1_of() { at $(($(of "$1" 1) + $2)) $(($(of "$1" 2) + $3)); }
on1() { on1_of slab.1 "$1" "$2"; }
