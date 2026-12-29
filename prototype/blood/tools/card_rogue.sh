# Sourced by card.sh, parts `rules`, `churn` and `greedy` (../host/tools/rogue_card.py): beside each, vkcube
# draws on the card all along and must go on drawing. The desk starts with the usual limit of 1024 open files.
# shellcheck shell=bash disable=SC2154  # out, here, part and failed are card.sh's
# without the validation layer (tools/validate.sh): its messages are not ours to fix
prlimit --nofile=1024: build/desk --demo-sound --stats --app "env -u VK_INSTANCE_LAYERS vkcube --wsi wayland" >"$out/desk.log" 2>&1 &
desk=$!
rogue=
trap 'kill "$desk" ${rogue:+"$rogue"} 2>/dev/null || true' EXIT
slabs() { apps | grep -o ' | ' | wc -l; }
fds() { find "/proc/$desk/fd" -mindepth 1 | wc -l; }
# MiB of the card the desk holds
memory() { nvidia-smi -q -d PIDS | grep -A4 "Process ID *: $desk\$" | awk '/Used GPU Memory/ { print $5 }'; }
# the fewest of a few looks: a frame on its way holds a descriptor for a moment
fewest() {
  local least=99999 n
  for _ in $(seq 10); do
    n=$(fds)
    if ((n < least)); then least=$n; fi
    sleep 0.03
  done
  echo "$least"
}
draws() {
  local before
  before=$(frames)
  sleep 0.5
  [ "$(frames)" -gt "$before" ] || fail "no frames after $1: the other app stands still"
  [ "$(slabs)" -ge 1 ] || fail "the other app's slab is gone after $1"
  kill -0 "$desk" 2>/dev/null || fail "the desk ended after $1: $(tail -3 "$out/desk.log")"
}
# a start under load takes a while
for _ in $(seq 200); do
  grep -q '^apps.* | ' "$out/desk.log" && break
  sleep 0.1
done
[ "$(slabs)" = 1 ] || { fail "vkcube has no slab; $(apps)"; exit 1; }
socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'omaplane-*' -printf '%f' -quit)
[ -n "$socket" ] || { fail "no socket of ours"; exit 1; }
sleep 0.5
start_fds=$(fewest)

start_rogue() { # mode, log name
  env -u DISPLAY WAYLAND_DISPLAY="$socket" python3 -I "$here/../host/tools/rogue_card.py" "$1" "$out/$2" >>"$out/app.log" 2>&1 &
  rogue=$!
}
# waits for the word $1 in the log $2, up to $3 seconds
heard() {
  for _ in $(seq $(($3 * 10))); do
    if grep -qx "$1" "$out/$2" 2>/dev/null; then return 0; fi
    if grep -q FAILED "$out/$2" 2>/dev/null || ! kill -0 "$rogue" 2>/dev/null; then break; fi
    sleep 0.1
  done
  fail "no '$1' from the client: $(tail -3 "$out/$2"); $(tail -3 "$out/app.log")"
  exit 1
}
stop_rogue() {
  kill -9 "$rogue"
  wait "$rogue" 2>/dev/null || true
  rogue=
}

case $part in
greedy)
  # eight apps with 250 descriptors each: twice what 1024 open files would be
  greedy=()
  trap 'kill "$desk" ${rogue:+"$rogue"} "${greedy[@]}" 2>/dev/null || true' EXIT
  for n in $(seq 8); do
    start_rogue greedy "greedy$n.log"
    greedy+=("$rogue")
    heard holding "greedy$n.log" 30
  done
  held=$(fds)
  [ "$held" -ge 2000 ] || fail "only $held descriptors held"
  start_rogue good good.log
  heard 'done' good.log 30
  stop_rogue
  draws "the greedy ones"
  cube=$(pgrep -P "$desk" -x vkcube | head -1)
  limit=$(awk '/^Max open files/ { print $4 }' "/proc/$cube/limits")
  [ "$limit" = 1024 ] || fail "our apps get a limit of $limit open files, not the 1024 we had"
  for pid in "${greedy[@]}"; do kill -9 "$pid"; wait "$pid" 2>/dev/null || true; done
  greedy=()
  sleep 0.7
  [ "$(fewest)" -le $((start_fds + 2)) ] || fail "descriptors stay: $start_fds before, $(fewest) after"
  say "8 greedy apps hold $held descriptors, a ninth still hands over its picture; after them $(fewest), before $start_fds"
  ;;
rules)
  start_rogue rules rules.log
  heard 'done' rules.log 30
  cat "$out/rules.log"
  stop_rogue
  sleep 0.5
  draws "the rogue client"
  [ "$(fewest)" -le $((start_fds + 2)) ] || fail "descriptors stay: $start_fds before, $(fewest) after"
  say "descriptors: $start_fds before, $(fewest) after; the other app goes on"
  ;;
churn)
  start_rogue churn first.log
  heard warm first.log 20
  warm_fds=$(fewest) warm_mem=$(memory)
  touch "$out/first.log.go"
  heard churned first.log 80
  end_fds=$(fewest) end_mem=$(memory)
  say "1000 pictures: descriptors $warm_fds to $end_fds, card memory $warm_mem to $end_mem MiB"
  [ "$end_fds" -le $((warm_fds + 2)) ] || fail "descriptors grow with pictures"
  [ "$end_mem" -le $((warm_mem + 8)) ] || fail "card memory grows with pictures"
  stop_rogue
  sleep 0.7
  gone_fds=$(fewest) gone_mem=$(memory)
  # killed while it draws
  start_rogue churn second.log
  heard warm second.log 20
  touch "$out/second.log.go"
  sleep 1
  stop_rogue
  sleep 0.7
  draws "a kill in the middle"
  last_fds=$(fewest) last_mem=$(memory)
  say "killed after and in the middle: descriptors $start_fds before the apps, $gone_fds, $last_fds; card memory $gone_mem, $last_mem MiB"
  [ "$last_fds" -le $((start_fds + 2)) ] || fail "descriptors stay after a kill"
  [ "$last_mem" -le $((gone_mem + 8)) ] || fail "card memory stays after a kill"
  [ "$(slabs)" = 1 ] || fail "a slab of a dead app stays: $(apps)"
  ;;
esac
grep -q FAILED "$out"/*.log 2>/dev/null && fail "$(grep -h FAILED "$out"/*.log | head -3)"
grep 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out/desk.log" && fail "validation messages"
[ "$failed" = 0 ] && say ok
return 0
