#!/usr/bin/env bash
# The apps in a process of their own (`desk --host`, `--host-apart`): a cube turns through it, desks are killed and
# new ones show it again, replaced pictures go back to their app, nothing is left after 300 buffers, and the time
# from a commit to the desk having it, without and with. Under a minute. Run it under tools/validate.sh to have the
# Vulkan layer watch the desks.
#   tools/apart.sh [OUT]
# shellcheck disable=SC2329  # the parts are run by name, by window.sh's checks
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"
export PYTHONDONTWRITEBYTECODE=1
entries() { :; }
others=

host_up() { # starts the host; sets `hostp` and `socket`, where its apps connect
  # shellcheck disable=SC2086  # a list of numbers
  trap 'kill $others 2>/dev/null || true; stop; kill $pointer 2>/dev/null || true' EXIT
  build/desk --host >"$dir/host.log" 2>&1 &
  hostp=$!
  others="$others $hostp"
  logged "the host did not start" "$dir/host.log" 'apps at '
  socket=$(sed -n 's/.*apps at //p' "$dir/host.log")
}
# a desk, its log begun anew (the ones before are kept in all.log)
desk_up() { # arguments of the desk
  cat "$dir/desk.log" >>"$dir/all.log" 2>/dev/null || true
  : >"$dir/desk.log"
  build/desk --demo-sound --stats "$@" >"$dir/desk.log" 2>&1 &
  desk=$!
  logged "the desk did not start" "$dir/desk.log" '^socket '
}
app() { # command line; its number in `appp`
  env -u DISPLAY -u VK_INSTANCE_LAYERS WAYLAND_DISPLAY="$socket" "$@" >>"$dir/app.log" 2>&1 &
  appp=$!
  others="$others $appp"
}
ended() { # what every part ends with
  ! grep -q 'Xid' <(journalctl -k --since "@$started" 2>/dev/null) || fail "an Xid in the kernel log"
  cat "$dir/desk.log" >>"$dir/all.log"
  ! grep -q 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$dir/all.log" || fail "validation messages"
}
slabs() { last apps | grep -o ' | ' | wc -l; }
one_slab() { for _ in $(seq 250); do [ "$(slabs)" = 1 ] && return 0; sleep 0.1; done; fail "$1: $(last apps)"; }
# the middle of the window, where the desk says it sees it (`seen X,Y X,Y X,Y X,Y`, its corners round)
spot() { last apps | grep -o ' seen [^|]*' | awk '{split($2,a,","); split($4,c,","); printf "%d,%d 160x160\n", (a[1]+c[1])/2-80, (a[2]+c[2])/2-80}'; }
# waits until the view has stopped moving
stands() { local was; for _ in $(seq 40); do was=$(spot); sleep 0.3; [ "$(spot)" != "$was" ] || return 0; done; fail "$1: the view never stood still"; }
picture() { grim -g "$(spot)" -t ppm - | sha256sum | cut -c1-16; }
turns() { local a; a=$(picture); sleep 0.25; [ "$(picture)" != "$a" ]; }

part_cube() {
  started=$(date +%s)
  host_up
  desk_up --host-apart
  sleep 0.3
  app vkcube --wsi wayland
  local cube=$appp n
  one_slab "no cube on the plane"
  stands "the first desk"
  grim "$dir/first.png"
  turns || fail "the cube does not turn"
  # the check sees a cube that stands still
  kill -STOP "$cube"
  sleep 0.3
  ! turns || fail "something else moves where the cube is looked at"
  kill -CONT "$cube"
  for n in 1 2 3 4 5; do
    kill -9 "$desk"
    wait "$desk" 2>/dev/null || true
    sleep 0.2
    desk_up --host-apart
    one_slab "kill $n: no cube"
    stands "kill $n"
    turns || fail "kill $n: the cube does not turn"
    kill -0 "$cube" 2>/dev/null || fail "kill $n: the cube is gone"
    kill -0 "$hostp" 2>/dev/null || fail "kill $n: the host is gone"
    say "kill $n: a new desk shows cube $cube turning, host $hostp"
  done
  grim "$dir/after.png"
  ended
}

# ---- replaced pictures go back, once the desk has said it has read past them ----
part_release() {
  started=$(date +%s)
  host_up
  desk_up --host-apart
  sleep 0.3
  app python3 -I "$here/../host/tools/late.py" late "$dir/late.log"
  logged "the app did not get as far as waiting" "$dir/late.log" waiting
  touch "$dir/late.log.go"
  logged "the app did not finish" "$dir/late.log" 'done'
  ! grep -q FAILED "$dir/late.log" || fail "$(grep FAILED "$dir/late.log")"
  # one that is killed while the host waits for its picture
  kill "$appp"
  app python3 -I "$here/../host/tools/late.py" never "$dir/never.log"
  logged "the second app did not wait" "$dir/never.log" waiting
  kill -9 "$appp"
  sleep 0.3
  kill -0 "$hostp" || fail "the host is gone"
  kill -0 "$desk" || fail "the desk is gone"
  say "a late picture was shown and the buffer before it given back"
  ended
}

# ---- 300 buffers: no descriptor left in either process ----
# the fewest descriptors of a few looks
fewest() { local n least=100000; for _ in 1 2 3 4 5; do n=$(find "/proc/$1/fd" -mindepth 1 | wc -l); [ "$n" -ge "$least" ] || least=$n; sleep 0.05; done; echo "$least"; }
part_churn() {
  started=$(date +%s)
  host_up
  desk_up --host-apart
  sleep 0.5
  local host0 desk0 host1 desk1
  host0=$(fewest "$hostp") desk0=$(fewest "$desk")
  app python3 -I "$here/../host/tools/rogue_card.py" churn "$dir/churn.log"
  logged "no warm pictures" "$dir/churn.log" '^warm'
  host1=$(fewest "$hostp") desk1=$(fewest "$desk")
  touch "$dir/churn.log.go"
  logged "the pictures were not all shown" "$dir/churn.log" '^churned'
  say "descriptors: host $host0 before, $host1 after 100 buffers, $(fewest "$hostp") after 300; desk $desk0, $desk1, $(fewest "$desk")"
  [ "$(fewest "$hostp")" -le $((host1 + 2)) ] || fail "the host's descriptors grow with buffers"
  [ "$(fewest "$desk")" -le $((desk1 + 2)) ] || fail "the desk's descriptors grow with buffers"
  kill -9 "$appp"
  sleep 0.7
  say "descriptors after the app is gone: host $(fewest "$hostp"), desk $(fewest "$desk")"
  [ "$(fewest "$hostp")" -le $((host0 + 1)) ] || fail "the host keeps descriptors: $host0, then $(fewest "$hostp")"
  [ "$(fewest "$desk")" -le $((desk0 + 1)) ] || fail "the desk keeps descriptors: $desk0, then $(fewest "$desk")"
  [ "$(slabs)" = 0 ] || fail "a slab of a dead app stays: $(last apps)"
  ended
}

# ---- commit to the desk having it ----
# median, 95th and 99th of the `had` lines, ms, and how many
figures() { grep '^had ' "$dir/desk.log" | cut -d' ' -f2 | sort -n | awk '{a[NR]=$1} END {if (NR==0) exit 1; printf "%.3f %.3f %.3f of %d\n", a[int(NR*0.5)]/1e6, a[int(NR*0.95)]/1e6, a[int(NR*0.99)]/1e6, NR}'; }
timed() { # label, arguments of the desk
  local label=$1 where=$socket
  shift
  desk_up --times "$@"
  sleep 0.3
  # without the option the desk's own socket
  [ "$*" ] || where=$(sed -n 's/^socket //p' "$dir/desk.log" | tail -1)
  env -u DISPLAY -u VK_INSTANCE_LAYERS WAYLAND_DISPLAY="$where" timeout 30 python3 -I "$here/../host/tools/stamp.py" 300 >>"$dir/app.log" 2>&1 || fail "$label: the stamping app failed"
  sleep 0.2
  say "$label: median, 95th, 99th ms: $(figures)"
  stop
}
part_time() {
  started=$(date +%s)
  host_up
  local run
  for run in 1 2; do
    timed "without-$run"
    timed "with-$run" --host-apart
  done
  ended
}

# the measure alone, so that the other parts do not run into its figures
if [ -n "${OMAPLANE_HEADLESS:-}" ]; then checks apart "$@"; fi
out=${1:-build/apart} status=0
(checks apart "$out" -- cube release churn) || status=1
(checks apart "$out-time" -- time) || status=1
exit "$status"
