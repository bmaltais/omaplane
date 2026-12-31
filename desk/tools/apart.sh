#!/usr/bin/env bash
# The apps in a process of their own (a desk's own host; `desk --host`, `--host-apart` for one started by hand):
# a cube turns through it, desks are killed and new ones show it again, replaced pictures go back to their app, nothing is left after 300 buffers; in shared
# memory a terminal is typed into, scrolled, resized and closed, no half picture is read, 300 sizes leave nothing;
# a popup menu; a host short of descriptors; the host is the apps' parent, so that a killed one leaves none, and a
# start it cannot or does not make is told; 100 starts and ends leave nothing; a host outlives its desk and the
# next desk takes it over, a desk restarts from within and tells of a new program file, a terminal, a browser and a player as they were and every window where it was; one of another version of the words is
# left alone; a quit asks what becomes of the open apps; a killed host is followed by another, a few times; and the time from a commit to the desk having it,
# without and with.
# Above three minutes for all parts. Run it under tools/validate.sh to have the Vulkan layer watch the desks.
#   tools/apart.sh [OUT [PART...]]
# the parts are run by name, by window.sh's checks, and what `holds` is given to eval is expanded then
# shellcheck disable=SC2329,SC2016
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
export PYTHONDONTWRITEBYTECODE=1
entries() {
  entry test-cube Cube 'vkcube --wsi wayland'
  entry test-still Still 'sleep 600'
  entry test-more More 'sleep 601'
  entry test-last Last 'sleep 602'
  entry test-fails Fails "sh -c 'exit 3'"
  entry test-term Terminal 'foot -o csd.preferred=none -o key-bindings.fullscreen=F11 bash --norc --noprofile'
  entry test-long Long "true $(head -c 70000 /dev/zero | tr '\0' x)"
}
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
  # appended to: a host that outlives a desk writes on into its log
  build/desk --demo-sound --stats "$@" >>"$dir/desk.log" 2>&1 &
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
  desk_up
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
    desk_up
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
  desk_up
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

# ---- an app that breaks a rule, and one whose buffer the card refuses, end alone ----
part_faults() {
  started=$(date +%s)
  host_up
  desk_up
  sleep 0.3
  app vkcube --wsi wayland
  local cube=$appp
  one_slab "no cube on the plane"
  stands "the cube"
  app python3 -I "$here/../host/tools/rogue_card.py" refuse "$dir/refuse.log"
  logged "the second app drew nothing" "$dir/refuse.log" '^shown'
  holds "no second window" eval '[ "$(slabs)" = 2 ]'
  touch "$dir/refuse.log.go"
  logged "the card took the buffer, or the app was not ended" "$dir/refuse.log" 'ended, the graphics card cannot take this buffer'
  logged "the broken rule did not end its app" "$dir/refuse.log" 'ok a broken rule: ended'
  one_slab "a slab of an ended app stays"
  stands "the cube alone"
  turns || fail "the cube stands still"
  kill -0 "$cube" "$hostp" "$desk" 2>/dev/null || fail "the cube, the host or the desk is gone"
  ! grep -q 'desk is dropped' "$dir/host.log" || fail "the link was lost: $(grep dropped "$dir/host.log")"
  ! grep -q 'host said\|host is gone' "$dir/desk.log" || fail "the link was lost"
  say "a broken rule and a refused buffer each ended their app; the cube turns on"
  ended
}

# ---- 300 buffers: no descriptor left in either process ----
# the fewest descriptors of a few looks
fewest() { local n least=100000; for _ in 1 2 3 4 5; do n=$(find "/proc/$1/fd" -mindepth 1 | wc -l); [ "$n" -ge "$least" ] || least=$n; sleep 0.05; done; echo "$least"; }
part_churn() {
  started=$(date +%s)
  host_up
  desk_up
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

# ---- a terminal: typed into, scrolled, resized, large, full screen, the same after a new desk, closed ----
foot='foot -o csd.preferred=none -o pad=0x0 -o resize-by-cells=no -o font=monospace:size=12 -o key-bindings.fullscreen=F11 -W 60x20 bash --norc --noprofile'
# the window's size as the desk has it, and the picture of what is in it
size_of() { last apps | grep -oE '[0-9]+x[0-9]+ at ' | head -1 | cut -d' ' -f1; }
content() { local x y s; read -r x y <<<"$(seen 1 0 0)"; s=$(size_of); grim -g "$x,$y $s" "$1"; }
settled_picture() { local was; for _ in $(seq 40); do content "$1"; was=$(sha256sum <"$1"); sleep 0.25; content "$1"; [ "$(sha256sum <"$1")" != "$was" ] || return 0; done; fail "the picture never stood still"; }
inside() { local x y; read -r x y <<<"$(seen 1 "$1" "$2")"; point "to $x $y"; }
type_() { wtype -s 100 -d 10 "$1" -k Return; }
mapped() { grep -c 'memfd:host-picture' "/proc/$1/maps" || true; }
part_foot() {
  started=$(date +%s)
  host_up
  desk_up
  sleep 0.3
  # shellcheck disable=SC2086  # a command line
  app $foot
  local term=$appp x y was
  one_slab "no terminal on the plane"
  stands "the terminal"
  inside 300 200
  point down
  point up
  until_ "a click gives it the keys" " keys=slab.1 "
  type_ "echo Hi >$dir/typed; seq 300"
  holds "the shell did not get the keys" grep -qx Hi "$dir/typed"
  settled_picture "$dir/bottom.png"
  inside 300 200
  point "wheel 3"
  settled_picture "$dir/scrolled.png"
  [ "$(differ "$dir/bottom.png" "$dir/scrolled.png")" -gt 100 ] || fail "the wheel moved nothing"
  point "wheel -3"
  # resized by a corner, and the shell hears of it
  was=$(size_of)
  read -r x y <<<"$(seen 1 $((${was%x*} + 8)) $((${was#*x} + 8)))"
  drag "$x" "$y" $((x + 60)) $((y + 40))
  holds "not resized from $was" eval "[ \"\$(size_of)\" != $was ]"
  stands "after the resize"
  local small
  small=$(size_of)
  inside 100 100
  type_ "clear; stty size >$dir/size"
  holds "the shell's size" test -s "$dir/size"
  [ "$(cat "$dir/size")" != "20 60" ] || fail "the terminal kept its cells"
  # large by a double click on its bar, typed into, and back
  sleep 0.4
  read -r x y <<<"$(seen 1 100 -20)"
  double "$x" "$y"
  until_ "large" " large=slab.1 "
  holds "as large as the view: $(size_of)" eval '[ "$(size_of)" = 1920x1042 ]'
  stands "large"
  type_ "echo large >$dir/large"
  holds "no keys when large" grep -qx large "$dir/large"
  sleep 0.5
  double 200 18
  holds "put back: $(size_of)" eval "[ \"\$(size_of)\" = $small ]"
  stands "put back"
  # full screen by the terminal's own key, and back
  wtype -s 100 -k F11
  holds "full screen: $(size_of)" eval '[ "$(size_of)" = 1920x1080 ]'
  sleep 0.5
  grim "$dir/full.png"
  wtype -s 100 -k F11
  holds "back from full screen: $(size_of)" eval "[ \"\$(size_of)\" = $small ]"
  stands "back from full screen"
  # a killed desk's successor shows the same terminal with its text
  type_ "clear; seq 7"
  settled_picture "$dir/before.png"
  [ "$(mapped "$hostp")" = 1 ] || fail "$(mapped "$hostp") files mapped for one terminal"
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  desk_up
  one_slab "no terminal after the new desk"
  stands "the second desk"
  inside 300 200
  point down
  point up
  until_ "keys again" " keys=slab.1 "
  settled_picture "$dir/after.png"
  # the same but for what shade falls on it, the view being the new desk's
  local n
  n=$(magick compare -fuzz 6% -metric AE "$dir/before.png" "$dir/after.png" null: 2>&1 | cut -d' ' -f1) || true
  [ "${n%%.*}" = 0 ] || fail "not the same terminal: $n pixels differ"
  # closed by the button on its bar
  read -r x y <<<"$(seen 1 $((${small%x*} - 11)) -21)"
  click "$x" "$y"
  holds "the close button" eval "! kill -0 $term 2>/dev/null"
  holds "its slab goes" eval '[ "$(slabs)" = 0 ]'
  holds "a file of a closed terminal stays mapped" eval '[ "$(mapped "$hostp")" = 0 ]'
  ended
}

# ---- no half picture: an app that draws as fast as its buffers come back ----
part_tear() {
  started=$(date +%s)
  host_up
  # read by a slow stand-in for a desk, which sees a picture that is written while it is read
  app python3 -I "$here/../host/tools/shm.py" flood "$dir/flood.log" 2.5
  local flood=$appp
  timeout 20 python3 -I "$here/../host/tools/standin.py" read "$dir/standin.log" 2 || fail "$(cat "$dir/standin.log")"
  grep -qE '^read [1-9][0-9]+ pictures of 4 colours' "$dir/standin.log" || fail "$(cat "$dir/standin.log")"
  say "$(tail -1 "$dir/standin.log")"
  kill "$flood"
  # a file the desk says it will read again is left alone
  app python3 -I "$here/../host/tools/shm.py" flood "$dir/flood-keep.log" 6
  flood=$appp
  timeout 20 python3 -I "$here/../host/tools/standin.py" keep "$dir/keep.log" 1 || fail "$(cat "$dir/keep.log")"
  grep -qx 'kept, then written' "$dir/keep.log" || fail "$(cat "$dir/keep.log")"
  say "$(tail -1 "$dir/keep.log")"
  kill "$flood"
  # a buffer destroyed while its copy is owed: its picture is shown all the same
  app python3 -I "$here/../host/tools/shm.py" drop "$dir/drop.log" "$dir/dropped.log"
  local dropper=$appp
  timeout 20 python3 -I "$here/../host/tools/standin.py" drop "$dir/dropped.log" "$dir/drop.log" || fail "$(cat "$dir/dropped.log")"
  say "$(tail -1 "$dir/dropped.log")"
  kill "$dropper"
  # and on the screen
  desk_up
  sleep 0.3
  app python3 -I "$here/../host/tools/shm.py" flood "$dir/screen.log" 4
  one_slab "no window"
  stands "the window"
  local n colours=
  for n in $(seq 12); do
    grim -g "$(spot)" "$dir/tear-$n.png"
    # one colour, but for the last bit of the drawing
    [ "$(magick "$dir/tear-$n.png" -posterize 2 -format %k info:)" = 1 ] || fail "two colours in one picture: $dir/tear-$n.png"
    colours="$colours $(magick "$dir/tear-$n.png" -posterize 2 -format '%[hex:p{0,0}]' info:)"
  done
  [ "$(tr ' ' '\n' <<<"$colours" | sort -u | grep -c .)" -gt 1 ] || fail "the picture never changed: $colours"
  ended
}

# ---- an app that goes from the card to shared memory and back ----
part_swap() {
  started=$(date +%s)
  host_up
  desk_up
  sleep 0.3
  app python3 -I "$here/../host/tools/shm.py" swap "$dir/swap.log"
  local n=0 colour
  for colour in FF0000 00FF00 0000FF FFFF00; do
    touch "$dir/swap.log.$n"
    logged "picture $n was not shown" "$dir/swap.log" "showed $n"
    [ "$n" != 0 ] || { one_slab "no window" && stands "the window"; }
    holds "picture $n is not $colour" eval "grim -g \"\$(spot)\" $dir/swap.png && [ \$(magick $dir/swap.png -format '%[hex:p{80,80}]' info:) = $colour ]"
    n=$((n + 1))
  done
  say "card, shared memory, card, shared memory: each shown"
  ended
}

# ---- a synchronised subsurface changes with its parent's commit, not before ----
part_subs() {
  started=$(date +%s)
  host_up
  desk_up
  sleep 0.3
  app python3 -I "$here/../host/tools/shm.py" subs "$dir/subs.log"
  local n=0 colour
  for colour in 0000FF 0000FF 00FF00 00FF00 FFFF00 FFFF00 0000FF 0000FF 00FF00; do
    touch "$dir/subs.log.$n"
    logged "step $n was not taken" "$dir/subs.log" "showed $n"
    [ "$n" != 0 ] || { one_slab "no window" && stands "the window"; }
    # an odd step commits to the child alone: time for it to be shown, if it wrongly were
    [ $((n % 2)) = 0 ] || sleep 0.4
    holds "step $n: the subsurface is not $colour" eval "grim -g \"\$(spot)\" $dir/subs.png && [ \$(magick $dir/subs.png -format '%[hex:p{80,80}]' info:) = $colour ]"
    [[ "$(magick "$dir/subs.png" -format '%[hex:p{5,5}]' info:)" == F[C-F]0000 ]] || fail "step $n: the window behind is not red"
    n=$((n + 1))
  done
  say "a synchronised subsurface in shared memory and on the card changed with its parent only"
  ended
}

# ---- 300 sizes: one file for the one surface, and none once the app is gone ----
part_resize() {
  started=$(date +%s)
  host_up
  desk_up
  sleep 0.5
  local host0 desk0 host1 desk1
  host0=$(fewest "$hostp") desk0=$(fewest "$desk")
  app python3 -I "$here/../host/tools/shm.py" resize "$dir/resize.log"
  logged "no warm sizes" "$dir/resize.log" '^warm'
  host1=$(fewest "$hostp") desk1=$(fewest "$desk")
  touch "$dir/resize.log.go"
  logged "the sizes were not all shown" "$dir/resize.log" '^resized'
  sleep 0.3
  say "descriptors: host $host0 before, $host1 after 100 sizes, $(fewest "$hostp") after 300; desk $desk0, $desk1, $(fewest "$desk")"
  say "memory kB: host $(memory "$hostp"), desk $(memory "$desk"); files mapped: host $(mapped "$hostp"), desk $(mapped "$desk")"
  [ "$(fewest "$hostp")" -le "$host1" ] && [ "$(fewest "$desk")" -le $((desk1 + 2)) ] || fail "descriptors grow with sizes"
  [ "$(mapped "$hostp")" = 1 ] && [ "$(mapped "$desk")" = 0 ] || fail "mappings stay"
  kill -9 "$appp"
  sleep 0.7
  [ "$(fewest "$hostp")" -le $((host0 + 1)) ] && [ "$(fewest "$desk")" -le $((desk0 + 1)) ] || fail "descriptors stay: host $(fewest "$hostp"), desk $(fewest "$desk")"
  [ "$(mapped "$hostp")" = 0 ] || fail "the file of a dead app stays mapped"
  ended
}
memory() { awk '/^VmRSS/ { print $2 }' "/proc/$1/status"; }

# ---- the host is the apps' parent: a new desk opens nothing anew, a killed host leaves no app ----
children() { pgrep -P "$1" | sort | tr '\n' ' '; }
shells() { find "$XDG_RUNTIME_DIR/omaplane/shells" -name '*.sock' 2>/dev/null; }
part_parent() {
  started=$(date +%s)
  host_up
  export XDG_STATE_HOME=$dir/state
  desk_up --do 'app.start test-cube' --do 'app.start test-term' --do 'app.start test-still'
  holds "not two windows" eval '[ "$(slabs)" = 2 ]'
  holds "three apps are not the host's children: $(children "$hostp")" eval '[ "$(children "$hostp" | wc -w)" = 3 ]'
  local apps shell p
  apps=$(children "$hostp")
  others="$others $apps"
  [ -z "$(pgrep -P "$desk" -x 'vkcube|foot|sleep' || true)" ] || fail "an app is the desk's child"
  holds "no kept shell" eval '[ "$(shells | wc -l)" = 1 ]'
  shell=$(tmux -S "$(shells)" display -p '#{pane_pid}')
  # the desk killed, the next shows the same terminal: its shell's note carries the host's number
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  desk_up
  holds "not two windows again" eval '[ "$(slabs)" = 2 ]'
  sleep 1
  [ "$(children "$hostp")" = "$apps" ] || fail "the apps are others: $(children "$hostp"), were $apps"
  [ "$(tmux -S "$(shells)" list-clients | wc -l)" = 1 ] || fail "the shell is shown twice"
  kill -9 "$hostp"
  for p in $apps; do holds "app $p outlives its host" eval "! kill -0 $p 2>/dev/null"; done
  kill -0 "$shell" 2>/dev/null || fail "the kept shell ended with the host"
  alive
  say "apps $apps are the host's children, a new desk opened none anew, and none outlived the host"
  ended
}

# ---- a start that cannot be said, made or answered is told ----
# from the search; the keys are taken back first from whatever app has them
ask() { wtype -s 100 -M ctrl -k Escape -m ctrl; wtype -s 300 -d 15 /; wtype -s 600 -d 15 "$1" -k Return; }
part_fails() {
  started=$(date +%s)
  host_up
  export XDG_STATE_HOME=$dir/state
  desk_up --do 'app.start test-long'
  logged "a command too long for a packet is not refused" "$dir/desk.log" 'too long'
  sleep 1
  [ -z "$(children "$hostp")" ] || fail "it was started"
  ask Still
  holds "no start after one refused: the link is gone" eval '[ -n "$(children "$hostp")" ]'
  others="$others $(children "$hostp")"
  # one that ends without a window: the host collects it and says how
  ask Fails
  until_ "an app's end is not told" " ended at="
  # the host cannot open the file of the apps' output: a folder stands there
  rm "$dir/state/omaplane/apps.log"
  mkdir "$dir/state/omaplane/apps.log"
  ask Cube
  logged "a start the host could not make is not told" "$dir/desk.log" 'could not start Cube: .*errno 21'
  # a host that does not answer: told, the desk goes on, and what is started late is ended
  local before
  before=$(children "$hostp")
  kill -STOP "$hostp"
  ask Terminal
  logged "no word of a host that does not answer" "$dir/desk.log" 'could not start Terminal: .*did not answer'
  alive
  kill -CONT "$hostp"
  sleep 1
  holds "a start given up goes on" eval "[ \"\$(children $hostp)\" = '$before' ]"
  say "too long, not made, not answered: each told, the link stays"
  ended
}

# ---- 100 starts and ends: nothing stays in either process ----
maps() { wc -l <"/proc/$1/maps"; }
pairs() { local i; many=(); for i in $(seq "$1"); do many+=(--do 'app.start test-still' --do "app.close slab.$i"); done; }
part_starts() {
  started=$(date +%s)
  host_up
  export XDG_STATE_HOME=$dir/state
  local many host1 desk1 hm dm
  pairs 1
  desk_up "${many[@]}"
  sleep 2
  holds "the first start goes on" eval '[ -z "$(children "$hostp")" ]'
  host1=$(fewest "$hostp") desk1=$(fewest "$desk") hm=$(maps "$hostp") dm=$(maps "$desk")
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  sleep 0.5
  pairs 100
  desk_up "${many[@]}"
  sleep 3
  holds "starts go on: $(children "$hostp")" eval '[ -z "$(children "$hostp")" ]'
  say "after 100 starts and ends: descriptors host $host1 then $(fewest "$hostp"), desk $desk1 then $(fewest "$desk"); mappings host $hm then $(maps "$hostp"), desk $dm then $(maps "$desk")"
  [[ "$(ps --ppid "$hostp,$desk" -o stat= || true)" != *Z* ]] || fail "a zombie"
  [ "$(fewest "$hostp")" -le "$host1" ] && [ "$(fewest "$desk")" -le $((desk1 + 2)) ] || fail "descriptors stay"
  [ "$(maps "$hostp")" -le $((hm + 4)) ] && [ "$(maps "$desk")" -le $((dm + 40)) ] || fail "mappings stay"
  alive
  ended
}

# ---- a host with no descriptor to spare waits, and then serves ----
part_starved() {
  started=$(date +%s)
  host_up
  local free=0 t
  while [ -e "/proc/$hostp/fd/$free" ]; do free=$((free + 1)); done
  prlimit --pid "$hostp" --nofile="$free":
  timeout 20 python3 -I "$here/../host/tools/standin.py" greet "$dir/greet.log" &
  local waits=$!
  sleep 0.3
  [ ! -s "$dir/greet.log" ] || fail "let in without a descriptor"
  t=$(awk '{ print $14 + $15 }' "/proc/$hostp/stat")
  sleep 1
  t=$(($(awk '{ print $14 + $15 }' "/proc/$hostp/stat") - t))
  [ "$t" -le 10 ] || fail "$t ticks of processor time in a second of waiting"
  prlimit --pid "$hostp" --nofile=1024:
  wait "$waits" || fail "not served after"
  grep -qx greeted "$dir/greet.log" || fail "not greeted"
  say "without a descriptor: $t ticks a second, then served"
  : >"$dir/desk.log"
  ended
}

part_popup() {
  started=$(date +%s)
  host_up
  desk_up
  sleep 0.3
  # a GTK app drawing in shared memory, with a menu
  app env GSK_RENDERER=cairo GDK_BACKEND=wayland GTK_USE_PORTAL=0 python3 -I "$here/../host/tools/menu.py"
  one_slab "no GTK window"
  stands "the GTK window"
  open_menu() { local x y; read -r x y <<<"$(seen 1 40 16)"; click "$x" "$y"; await "no menu" apps " menus 1 "; sleep 0.5; }
  open_menu
  local x y
  read -r x y <<<"$(seen 1 41 97)"
  click "$x" "$y"
  logged "the menu's item was not taken" "$dir/app.log" 'chose save'
  await "the menu stays" apps " menus 0 "
  open_menu
  read -r x y <<<"$(seen 1 250 150)"
  click "$x" "$y"
  await "a press outside leaves the menu" apps " menus 0 "
  # one that is open as the desk dies is closed: its app hears that no one holds it
  open_menu
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  desk_up
  one_slab "no GTK window after the new desk"
  await "a menu stays open without a desk" apps " menus 0 "
  stands "the GTK window again"
  open_menu
  say "a popup menu: opened, an item chosen, closed by a press outside and by the desk's death"
  ended
}

# ---- commit to the desk having it ----
# median, 95th and 99th of the `had` lines, ms, and how many
figures() { grep '^had ' "$dir/desk.log" | cut -d' ' -f2 | sort -n | awk '{a[NR]=$1} END {if (NR==0) exit 1; printf "%.3f %.3f %.3f of %d\n", a[int(NR*0.5)]/1e6, a[int(NR*0.95)]/1e6, a[int(NR*0.99)]/1e6, NR}'; }
timed() { # label, `shm` or `card`, arguments of the desk
  local label=$1 where what=$2 how=()
  shift 2
  [ "$what" = card ] || how=(shm)
  desk_up --times "$@"
  sleep 0.3
  where=$(sed -n 's/^socket //p' "$dir/desk.log" | tail -1)
  env -u DISPLAY -u VK_INSTANCE_LAYERS WAYLAND_DISPLAY="$where" timeout 30 python3 -I "$here/../host/tools/stamp.py" 150 "${how[@]}" >>"$dir/app.log" 2>&1 || fail "$label: the stamping app failed"
  sleep 0.2
  say "$label: median, 95th, 99th ms: $(figures)"
  stop
}
part_time() {
  started=$(date +%s)
  local run what
  for what in card shm; do
    for run in 1 2; do
      timed "$what-without-$run" "$what" --host-here
      timed "$what-with-$run" "$what"
    done
  done
  ended
}

# ---- a desk's own host: two desks have each their own, two new ones at once take one each ----
socket_in() { sed -n 's/^socket //p' "$1" | tail -1; }
# the sockets of the hosts that wait for a desk
waiting() { find "$XDG_RUNTIME_DIR/omaplane" -maxdepth 1 -type s -name 'host-*' 2>/dev/null | wc -l; }
another_desk() { # log; its number in `second`
  build/desk --demo-sound --stats "${@:2}" >"$1" 2>&1 &
  second=$!
  others="$others $second"
  logged "the other desk did not start" "$1" '^socket '
}
ends() { holds "$1 goes on: $2" eval "! kill -0 $2 2>/dev/null"; }
no_trace() { # socket of a host's apps
  [ ! -e "$XDG_RUNTIME_DIR/$1" ] && [ ! -e "$XDG_RUNTIME_DIR/$1.lock" ] || fail "the socket $1 stayed"
  [ ! -e "$XDG_RUNTIME_DIR/omaplane/$1.desk" ] || fail "the file of $1 stayed"
  [ "$(waiting)" = 0 ] || fail "a socket of a host that is gone: $(ls "$XDG_RUNTIME_DIR/omaplane")"
}
part_own() {
  started=$(date +%s)
  export XDG_STATE_HOME=$dir/state
  desk_up --do 'app.start test-still'
  local first=$desk h1 a1 second h2 a2 s1 s2 third
  h1=$(own_host)
  [ -n "$h1" ] || fail "the desk has no host of its own"
  holds "the first desk has no app" eval "[ -n \"\$(children $h1)\" ]"
  a1=$(children "$h1")
  another_desk "$dir/second.log" --do 'app.start test-still'
  h2=$(own_host "$second")
  [ -n "$h2" ] && [ "$h2" != "$h1" ] || fail "the second desk has no host of its own: $h1, $h2"
  holds "the second desk has no app" eval "[ -n \"\$(children $h2)\" ]"
  a2=$(children "$h2")
  others="$others $a1 $a2"
  s1=$(socket_in "$dir/desk.log") s2=$(socket_in "$dir/second.log")
  [ "$s1" != "$s2" ] || fail "one socket for two hosts: $s2"
  [ "$(waiting)" = 0 ] || fail "a host with a desk can be dialled: $(ls "$XDG_RUNTIME_DIR/omaplane")"
  kill -9 "$first" "$second"
  wait "$first" "$second" 2>/dev/null || true
  holds "the hosts of two killed desks do not wait" eval '[ "$(waiting)" = 2 ]'
  [ "$(stat -c %a "$XDG_RUNTIME_DIR/omaplane")" = 700 ] || fail "the folder is not the person's alone"
  { kill -0 "$h1" "$h2" "$a1" "$a2"; } 2>/dev/null || fail "a host or an app ended with its desk"
  # two at once: each takes one, and none starts another
  build/desk --demo-sound --stats >"$dir/third.log" 2>&1 &
  third=$!
  others="$others $third"
  : >"$dir/desk.log"
  another_desk "$dir/second.log"
  desk=$third
  logged "the third desk did not start" "$dir/third.log" '^socket '
  holds "a host still waits" eval '[ "$(waiting)" = 0 ]'
  [ "$(hosts_here | wc -l)" = 2 ] || fail "not the two hosts of before: $(hosts_here)"
  [ "$(printf '%s\n' "$(socket_in "$dir/third.log")" "$(socket_in "$dir/second.log")" | sort)" = "$(printf '%s\n' "$s1" "$s2" | sort)" ] ||
    fail "not one host each: $(socket_in "$dir/third.log") $(socket_in "$dir/second.log")"
  [ "$(children "$h1")$(children "$h2")" = "$a1$a2" ] || fail "the apps are others"
  # a quit leaves nothing: no process, no socket
  swaymsg -q "[pid=$third] kill"
  swaymsg -q "[pid=$second] kill"
  ends "closing the window does not end the desk" "$third"
  ends "closing the window does not end the desk" "$second"
  for p in $h1 $h2 $a1 $a2; do ends "after a quit" "$p"; done
  no_trace "$s1"
  no_trace "$s2"
  # a host without a desk goes with its last app
  desk_up --do 'app.start test-still'
  h1=$(own_host)
  holds "no app" eval "[ -n \"\$(children $h1)\" ]"
  a1=$(children "$h1") s1=$(socket_in "$dir/desk.log")
  kill "$desk"
  wait "$desk" 2>/dev/null || true
  holds "the host does not wait" eval '[ "$(waiting)" = 1 ]'
  kill "$a1"
  ends "a host with neither desk nor app" "$h1"
  no_trace "$s1"
  # nor does it go while an app that has let go of its starter is on its way
  desk_up
  h1=$(own_host) s1=$(socket_in "$dir/desk.log")
  env -u DISPLAY WAYLAND_DISPLAY="$s1" setsid -f sh -c 'sleep 2; exec foot sleep 60' >>"$dir/app.log" 2>&1
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  sleep 3
  kill -0 "$h1" 2>/dev/null || fail "the host went before the app that was on its way came"
  desk_up
  holds "the app that came without a desk is not there" eval '[ "$(slabs)" = 1 ]'
  stop
  ends "after a quit" "$h1"
  # the socket a killed host left is taken away by the next desk
  desk_up --do 'app.start test-still'
  h1=$(own_host)
  holds "no app" eval "[ -n \"\$(children $h1)\" ]"
  others="$others $(children "$h1")"
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  holds "the host does not wait" eval '[ "$(waiting)" = 1 ]'
  kill -9 "$h1"
  desk_up
  [ -n "$(own_host)" ] || fail "no host of its own after a dead socket"
  [ "$(waiting)" = 0 ] || fail "a dead socket stays"
  stop
  say "two desks, two hosts; two new ones took one each; a quit, a last app and a killed host leave nothing"
  ended
}

# ---- a host of another version of the words is left alone ----
part_other() {
  started=$(date +%s)
  export XDG_STATE_HOME=$dir/state
  mkdir -m 700 "$XDG_RUNTIME_DIR/omaplane"
  timeout 40 python3 -I - "$XDG_RUNTIME_DIR/omaplane" "$dir/other.log" <<'PY' &
import os, socket, struct, sys
folder, log = sys.argv[1], sys.argv[2]
listener = socket.socket(socket.AF_UNIX, socket.SOCK_SEQPACKET)
listener.bind(f"{folder}/host-{os.getpid()}")
listener.listen()
print("listens at", listener.getsockname(), file=open(log, "a"))
desk, _ = listener.accept()
desk.send(bytes([1]) + struct.pack("<II", 0x31464D4F, 99) + bytes(8))
print("got", len(desk.recv(65536)), "bytes", file=open(log, "a"))
PY
  local fake=$!
  others="$others $fake"
  logged "the other host does not listen" "$dir/other.log" listens
  desk_up --do 'app.start test-still'
  logged "no word of it" "$dir/desk.log" 'is left alone: .*version 99'
  holds "no app on a host of the desk's own" eval '[ -n "$(children "$(own_host)")" ]'
  wait "$fake" || fail "the other host: $(cat "$dir/other.log")"
  grep -qx 'got 0 bytes' "$dir/other.log" || fail "it was told something: $(cat "$dir/other.log")"
  local its
  its=$(sed -n 's/^listens at //p' "$dir/other.log")
  [ -S "$its" ] || fail "its socket was taken away while it ran"
  rm "$its"
  stop
  say "a host of another version: left alone, said, and our own started"
  ended
}

# ---- a terminal that ends while no desk is there: the next desk opens one on its shell ----
part_left() {
  started=$(date +%s)
  export XDG_STATE_HOME=$dir/state
  desk_up --do 'app.start test-term' --do 'app.start test-still'
  holds "no kept shell" eval '[ "$(shells | wc -l)" = 1 ]'
  holds "no terminal" eval '[ "$(slabs)" = 1 ]'
  local host shell term
  host=$(own_host)
  term=$(pgrep -P "$host" -x foot)
  shell=$(tmux -S "$(shells)" display -p '#{pane_pid}')
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  holds "the host does not wait" eval '[ "$(waiting)" = 1 ]'
  kill -9 "$term"
  holds "the terminal goes on" eval "! kill -0 $term 2>/dev/null"
  desk_up
  holds "no terminal on the shell: $(last apps)" eval '[ "$(slabs)" = 1 ] && [ "$(tmux -S "$(shells)" list-clients | wc -l)" = 1 ]'
  [ "$(own_host)" = "" ] && [ "$(hosts_here | tr '\n' ' ')" = "$host " ] || fail "not the same host: $(hosts_here)"
  kill -0 "$shell" 2>/dev/null || fail "the shell ended"
  # a desk of another name (the published one, after this) takes it over: the shell has its one terminal still
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  holds "the host does not wait for a desk of another name" eval '[ "$(waiting)" = 1 ]'
  ln -sf "$PWD/build/desk" "$OMAPLANE_HEADLESS/othername"
  : >"$dir/desk.log"
  "$OMAPLANE_HEADLESS/othername" --demo-sound --stats >>"$dir/desk.log" 2>&1 &
  desk=$!
  logged "the desk of another name did not start" "$dir/desk.log" '^socket '
  holds "no window under a desk of another name: $(last apps)" eval '[ "$(slabs)" = 1 ]'
  sleep 1
  [ "$(slabs)" = 1 ] && [ "$(tmux -S "$(shells)" list-clients | wc -l)" = 1 ] || fail "a second terminal on the shell under a desk of another name: $(last apps)"
  # and the host that was taken over ends under its new desk: another, with the kept shell
  others="$others $(children "$host")"
  kill -9 "$host"
  holds "no new host after one that was taken over" eval '[ -n "$(own_host)" ]'
  holds "no terminal on the shell of the host that ended" eval '[ -n "$(pgrep -P "$(own_host)" -x foot)" ] && [ "$(tmux -S "$(shells)" list-clients | wc -l)" = 1 ]'
  kill -0 "$shell" 2>/dev/null || fail "the shell ended with the host"
  alive
  stop
  say "a terminal that ended without a desk: a new one on the same shell, and on the next host"
  ended
}

# ---- the apps stay: a terminal, a browser and a player through killed desks ----
# gives the keys to the window of slab $1
keys_at() {
  local x y
  read -r x y <<<"$(seen "$(win_of "slab.$1")" 60 60)"
  click "$x" "$y"
  until_ "no keys for slab.$1" " keys=slab.$1 "
  sleep 0.3
}
# the colour in the middle of slab $1's window
colour() { local x y; read -r x y <<<"$(seen "$(win_of "slab.$1")" 200 150)"; grim -g "$x,$y 1x1" -t ppm - | magick - -format '%[hex:p{0,0}]' info:; }
is() { [ "$(colour "$1")" = "$2" ]; }
# which of the three slabs has the app $1
slab_of() { plane | grep -oE "slab\.[0-9]+ running [^|]*app_id=$1" | sed 's/slab\.\([0-9]*\) .*/\1/' | head -1; }
pressed=0
# each takes keys: a line in the terminal, a key that turns the page's colour, a key the player counts
each_takes_keys() { # what
  local t b m
  t=$(slab_of foot) b=$(slab_of '(google-)?[Cc]hrom') m=$(slab_of mpv)
  [ -n "$t" ] && [ -n "$b" ] && [ -n "$m" ] || { fail "$1: not the three windows: $(plane)"; return 0; }
  pressed=$((pressed + 1))
  keys_at "$t"
  wtype -s 120 -d 5 "echo $pressed >>$dir/typed"
  wtype -k Return
  holds "$1: the terminal takes no keys" grep -qx "$pressed" "$dir/typed"
  keys_at "$b"
  wtype -s 150 x
  # the page counts its keys itself, so its colour says that it is the page of before
  local shade=00FF00
  [ $((pressed % 2)) = 1 ] || shade=0000FF
  holds "$1: the browser takes no keys, or is another: $(colour "$b"), not $shade" is "$b" "$shade"
  keys_at "$m"
  wtype -s 150 x
  holds "$1: the player takes no keys" eval "[ \"\$(wc -l <$dir/player)\" = $pressed ]"
}
part_stays() {
  started=$(date +%s)
  export XDG_STATE_HOME=$dir/state
  film "$dir/film.mp4"
  echo "x run /bin/sh -c \"echo x >>$dir/player\"" >"$dir/input.conf"
  : >"$dir/player"
  cat >"$dir/page.html" <<'HTML'
<!doctype html><title>keys</title><style>html,body{margin:0;height:100%;background:#f00}</style>
<body><script>let n=0;addEventListener('keydown',()=>{document.body.style.background=++n%2?'#0f0':'#00f'})</script>
HTML
  # its profile holds links, which a build in this folder would trip over: in the session's own, gone with it
  local browser
  browser="$(command -v chromium || command -v google-chrome-stable) --user-data-dir=$OMAPLANE_HEADLESS/chrome --ozone-platform=wayland --password-store=basic --no-first-run --no-default-browser-check --disable-background-networking --disable-component-update --proxy-server=http://127.0.0.1:9 --mute-audio --window-size=800,600 file://$dir/page.html"
  local player="$here/tools/ours.sh mpv --no-config --vo=gpu-next --gpu-context=waylandvk --ao=null --hwdec=auto-safe --loop-file=inf --autofit=640x360 --input-conf=$dir/input.conf $dir/film.mp4"
  # from afar, so that all three are in sight wherever a desk puts them
  local far='view.set 960 540 0 0 0.5'
  desk_up --do "$far" --do 'app.start test-term' --do "app.start $browser" --do "app.start $player"
  holds "not three windows" eval '[ "$(slabs)" = 3 ]'
  local host apps shell
  host=$(own_host)
  apps=$(children "$host")
  [ "$(wc -w <<<"$apps")" = 3 ] || fail "not three apps: $apps"
  holds "no kept shell" eval '[ "$(shells | wc -l)" = 1 ]'
  shell=$(tmux -S "$(shells)" display -p '#{pane_pid}')
  # pictures and views come to stand: a film never rests
  sleep 3
  each_takes_keys "the first desk"
  local n signal host1 desk1 host2 desk2
  for n in 1 2 3 4; do
    signal=KILL
    [ $((n % 2)) = 1 ] || signal=TERM
    # the terminal goes on printing while no desk is there, and ends on a green screen
    if [ "$n" = 1 ]; then
      keys_at "$(slab_of foot)"
      wtype -s 120 -d 5 "sleep 1; seq 200000; printf '\\033[48;2;0;255;0m\\033[2J'; touch $dir/printed"
      wtype -k Return
      sleep 0.3
    fi
    kill -s "$signal" "$desk"
    wait "$desk" 2>/dev/null || true
    holds "$signal $n: the host does not wait for a desk" eval '[ "$(waiting)" = 1 ]'
    [ "$(children "$host")" = "$apps" ] || fail "$signal $n: the apps are others: $(children "$host"), were $apps"
    [ "$n" != 1 ] || holds "the terminal did not go on without a desk" test -e "$dir/printed"
    desk_up --do "$far"
    holds "$signal $n: not three windows" eval '[ "$(slabs)" = 3 ]'
    [ "$(hosts_here | tr '\n' ' ')" = "$host " ] || fail "$signal $n: not the same host: $(hosts_here)"
    sleep 2
    [ "$n" != 1 ] || holds "the terminal does not show its last state: $(colour "$(slab_of foot)")" is "$(slab_of foot)" 00FF00
    each_takes_keys "$signal $n"
    [ "$(slabs)" = 3 ] && [ "$(children "$host")" = "$apps" ] || fail "$signal $n: opened anew: $(plane)"
    [ "$(tmux -S "$(shells)" list-clients | wc -l)" = 1 ] || fail "$signal $n: the shell is shown twice"
    say "$signal $n: apps $apps of host $host, three windows, each takes keys; descriptors host $(fewest "$host") desk $(fewest "$desk")"
    [ "$n" != 2 ] || host1=$(fewest "$host") desk1=$(fewest "$desk")
  done
  host2=$(fewest "$host") desk2=$(fewest "$desk")
  # the browser and the player open and close some of their own
  [ "$host2" -le $((host1 + 8)) ] && [ "$desk2" -le $((desk1 + 8)) ] || fail "descriptors pile up: host $host1 then $host2, desk $desk1 then $desk2"
  [[ "$(ps --ppid "$host" -o stat= || true)" != *Z* ]] || fail "a zombie"
  grim "$dir/stays.png"
  # the kept shell is this desk's to end, as it was the first one's
  local x y t size
  t=$(slab_of foot)
  size=$(of "slab.$t" 3)
  keys_at "$t"
  read -r x y <<<"$(seen "$(win_of "slab.$t")" $((size - 12)) -20)"
  click "$x" "$y"
  holds "the shell goes on after its slab was closed" eval "! kill -0 $shell 2>/dev/null"
  stop
  say "a terminal, a browser and a player went through 2 kills and 2 ends of the desk"
  ended
}

# ---- every window comes back where and how it was ----
# the plane's list, one row a line, in an order of its own
listed() { plane | sed 's/^plane: //' | tr '|' '\n' | sed 's/^ *//;s/ *$//' | sort; }
# waits until the list stays as it is
listed_still() { local was; for _ in $(seq 40); do was=$(listed); sleep 0.7; [ "$(listed)" != "$was" ] || return 0; done; fail "$1: the list never stood still"; }
same_list() { # what
  holds "$1: not as it was" eval "[ \"\$(listed)\" = \"\$(cat $dir/before)\" ]"
  sleep 1
  [ "$(listed)" = "$(cat "$dir/before")" ] || fail "$1: it moved: $(diff <(listed) "$dir/before" | tr '\n' ';')"
}
gone_desk() { # signal
  kill -s "$1" "$desk"
  wait "$desk" 2>/dev/null || true
  holds "$1: the host does not wait for a desk" eval '[ "$(waiting)" = 1 ]'
}
# the size of slab $1's window as listed
size_in() { listed | sed -n "s/^slab\.$1 .* size=\([0-9x]*\) .*/\1/p"; }
is_size() { [ "$(size_in "$1")" = "$2" ]; }
one_shell_each() {
  local s
  [ "$(shells | wc -l)" = 6 ] || fail "$1: not six kept shells: $(shells | wc -l)"
  for s in $(shells); do [ "$(tmux -S "$s" list-clients | wc -l)" = 1 ] || fail "$1: a shell with $(tmux -S "$s" list-clients | wc -l) terminals"; done
}
part_places() {
  started=$(date +%s)
  export XDG_STATE_HOME=$dir/state
  local starts=() i view='view.set 960 540 0 0 0.5'
  for i in 1 2 3 4 5 6; do starts+=(--do 'app.start test-term'); done
  desk_up "${starts[@]}" --do 'app.start test-cube'
  holds "not seven windows" eval '[ "$(slabs)" = 7 ] && [ "$(shells | wc -l)" = 6 ]'
  listed_still "the first desk"
  local host apps old1 old5 old6
  host=$(own_host)
  apps=$(children "$host")
  old5=$(size_in 5) old6=$(size_in 6)
  # arranged by the next desk, whose windows are there when it starts: one resized and moved, one floating, two
  # in a group, one parked, one maximised with a border, and then another in its own full screen
  gone_desk KILL
  desk_up --do 'app.resize slab.1 500 300' --do 'app.move slab.1 -900 -600' --do 'app.lift slab.2 on' \
    --do 'group.new slab.3' --do 'group.add 1 slab.4' --do 'app.park slab.7 on' --do 'app.maximize slab.5 on on' \
    --do 'keys.give slab.6' --do "$view"
  holds "no keys for slab.6" eval '[[ "$(plane)" == *" keys=slab.6 "* ]]'
  listed_still "arranged"
  wtype -s 300 -k F11
  holds "no full screen: $(size_in 6)" is_size 6 1920x1080
  listed_still "full screen"
  listed >"$dir/before"
  grim "$dir/places-before.png"
  old1=$(size_in 1)
  [ "$old1" != "$old5" ] || fail "slab.1 was not resized: $old1"
  grep -q '^slab\.2 .* floating' "$dir/before" || fail "slab.2 does not float: $(cat "$dir/before")"
  grep -q '^slab\.7 parked' "$dir/before" || fail "slab.7 is not parked"
  grep -q 'slab\.3.*slab\.4' <(grep group "$dir/before") || fail "no group of two: $(cat "$dir/before")"
  local signal
  for signal in KILL TERM; do
    gone_desk "$signal"
    desk_up --do "$view"
    same_list "$signal"
    grim "$dir/places-$signal.png"
    [ "$(children "$host")" = "$apps" ] || fail "$signal: the apps are others"
    one_shell_each "$signal"
    say "$signal: $(wc -l <"$dir/before") rows as before"
  done
  # keys go where they were: F11 ends the full screen, and the window has its old size
  wtype -s 300 -k F11
  holds "back from full screen: $(size_in 6), was $old6" is_size 6 "$old6"
  # the other fills the view again, with its border, and is put back
  gone_desk KILL
  desk_up --do 'app.go slab.5' --do "$view"
  holds "not filled again" eval '[[ "$(plane)" == *" large=slab.5 "* ]]'
  listed_still "gone to"
  local framed
  framed=$(size_in 5)
  [ "${framed%x*}" -lt 1920 ] && [ "${framed#*x}" -lt 1042 ] || fail "no border round it: $framed"
  # a maximised one that fills the view as the desk ends fills it so again
  listed >"$dir/before"
  grim "$dir/framed-before.png"
  gone_desk KILL
  desk_up --do "$view"
  same_list "filled with a border"
  grim "$dir/framed-after.png"
  gone_desk TERM
  desk_up --do "$view" --do 'app.maximize slab.5 off'
  holds "put back: $(size_in 5), was $old5" is_size 5 "$old5"
  # one that came while no desk was there is placed as any new one, and the others stay
  listed_still "put back"
  local apps_at
  apps_at=$(socket_in "$dir/desk.log")
  listed | grep -v '^page=' >"$dir/before"
  gone_desk KILL
  env -u DISPLAY WAYLAND_DISPLAY="$apps_at" setsid -f foot -o csd.preferred=none sleep 600 >>"$dir/app.log" 2>&1
  sleep 1
  desk_up --do "$view"
  holds "the newcomer is not there" eval '[ "$(slabs)" = 8 ]'
  listed_still "a newcomer"
  [ -z "$(comm -23 <(sort "$dir/before") <(listed | sort))" ] || fail "a newcomer moved others: $(comm -23 <(sort "$dir/before") <(listed | sort) | tr '\n' ';')"
  # the last thing the person did is kept, though no app has said anything since
  local x y
  read -r x y <<<"$(seen "$(win_of slab.6)" 100 -20)"
  listed >"$dir/before"
  drag "$x" "$y" $((x + 60)) $((y + 40))
  holds "slab.6 not dragged" eval '[[ "$(listed)" != *"$(grep "^slab\.6 " "$dir/before")"* ]]'
  listed_still "dragged"
  listed >"$dir/before"
  gone_desk KILL
  desk_up --do "$view"
  same_list "dragged by its bar, then killed"
  others="$others $(children "$host")"
  stop
  say "seven windows through kills and ends of the desk: where and how they were, one terminal a shell"
  ended
}

# ---- restarted from within: everything stays; a changed program file and an older host are told of ----
desks() { grep -c '^socket ' "$dir/desk.log" || true; }
# until a desk has started after the first $2, and its list stands
again() { # what, how many there were
  holds "$1: no new desk: $(tail -3 "$dir/desk.log")" eval "[ \"\$(desks)\" -gt $2 ]"
  listed_still "$1"
}
told() { grep -c 'a new version of omaplane is ready' "$dir/desk.log" || true; }
asks() { [[ "$(last front)" == *"shown true"*"asks [$1]"* ]]; }
no_notice() { [[ "$(last front)" != *"shown true"* ]]; }
# a key of the notice, which is at the top middle: 0 the left one, 1 the right one
notice_key() { sleep 0.6; click $((965 + 126 * $1)) 126; }
# the file at the desk's path becomes another, as a publish does it
replaced_by() { cp "$1" "$dir/next" && chmod +x "$dir/next" && mv "$dir/next" "$dir/omaplane"; }
own_desk() { # arguments of the desk, run from a copy of the program that is this part's to replace
  # started as start.sh does it: from its own folder, by a path from there
  (cd "$dir" && exec ./omaplane --demo-sound --stats "$@") >>"$dir/desk.log" 2>&1 &
  desk=$!
}
same_apps() { # what
  [ "$(hosts_here | tr '\n' ' ')" = "$host " ] || fail "$1: not the same host: $(hosts_here), was $host"
  [ "$(children "$host")" = "$apps" ] || fail "$1: the apps are others: $(children "$host"), were $apps"
}
older_host() { # log
  [ -d "$XDG_RUNTIME_DIR/omaplane" ] || mkdir -m 700 "$XDG_RUNTIME_DIR/omaplane"
  timeout 60 python3 -I - "$XDG_RUNTIME_DIR/omaplane" "$1" --host-own fake <<'PY' &
import os, socket, struct, subprocess, sys
folder, log = sys.argv[1], sys.argv[2]
app = subprocess.Popen(["sleep", "600"], start_new_session=True)
listener = socket.socket(socket.AF_UNIX, socket.SOCK_SEQPACKET)
listener.bind(f"{folder}/host-{os.getpid()}")
listener.listen()
print("listens", app.pid, os.getpid(), file=open(log, "a"))
while True:
    desk, _ = listener.accept()
    desk.send(bytes([1]) + struct.pack("<II", 0x31464D4F, 99) + bytes(8))
    desk.recv(65536)
PY
  others="$others $!"
}
part_restart() {
  started=$(date +%s)
  export XDG_STATE_HOME=$dir/state OMAPLANE_LOOK_MS=300
  local host apps n i s
  # the list without where the view looks: a single window's view is not kept (../../host/NOTES.md, Places)
  listed() { plane | sed 's/^plane: //;s/ middle=[^ ]* tilt=[^ ]* turn=[^ ]* zoom=[^ ]*//' | tr '|' '\n' | sed 's/^ *//;s/ *$//' | sort; }
  cp build/desk "$dir/omaplane"
  mkdir -p "$dir/../looks" && cp -R ../looks/. "$dir/../looks/"
  : >"$dir/desk.log"
  own_desk --do 'app.start test-term' --do 'app.start test-term' --do 'app.start test-cube'
  holds "not three windows" eval '[ "$(slabs)" = 3 ] && [ "$(shells | wc -l)" = 2 ]'
  listed_still "the first desk"
  host=$(own_host)
  apps=$(children "$host")
  [ "$(wc -w <<<"$apps")" = 3 ] || fail "not three apps: $apps"
  # restarted by the desk that started the host itself
  n=$(desks)
  ask 'restart omaplane'
  again "the first restart" "$n"
  same_apps "the first restart"
  # arranged by the next desk: one maximised with a border, the keys in it
  gone_desk KILL
  own_desk --do 'app.move slab.1 -900 -600' --do 'group.new slab.1' --do 'app.maximize slab.2 on on' --do 'keys.give slab.2'
  holds "not arranged" eval '[[ "$(plane)" == *" keys=slab.2 "*"large=slab.2 "* ]]'
  listed_still "arranged"
  listed >"$dir/before"
  grim "$dir/restart-before.png"
  for i in 1 2 3 4 5; do
    n=$(desks)
    # the search from inside the app, which has the keys again as it goes
    wtype -s 300 -M logo -k space -m logo
    wtype -s 600 -d 15 'restart omaplane' -k Return
    again "restart $i" "$n"
    same_list "restart $i"
    same_apps "restart $i"
    kill -0 "$desk" 2>/dev/null || fail "restart $i: not the same process"
    for s in $(shells); do [ "$(tmux -S "$s" list-clients | wc -l)" = 1 ] || fail "restart $i: a shell with other than one terminal"; done
  done
  grim "$dir/restart-after.png"
  ! grep -qzx -- '--do' "/proc/$desk/cmdline" || fail "a one-time argument stays: $(tr '\0' ' ' <"/proc/$desk/cmdline")"
  say "five restarts: host $host, apps $apps, $(wc -l <"$dir/before") rows as before"
  # the program file is replaced under the desk: told once, Later keeps it away
  replaced_by build/desk
  holds "no notice: $(last front)" asks 'A new version of omaplane is ready'
  sleep 1
  grim "$dir/notice.png"
  notice_key 0
  holds "Later: still there" no_notice
  sleep 2
  [ "$(told)" = 1 ] || fail "told $(told) times"
  no_notice || fail "told again: $(last front)"
  replaced_by build/desk
  holds "no notice for the next file" asks 'A new version of omaplane is ready'
  n=$(desks)
  notice_key 1
  again "the notice's Restart" "$n"
  same_list "the notice's Restart"
  same_apps "the notice's Restart"
  [ "$(stat -Lc %i "/proc/$desk/exe")" = "$(stat -c %i "$dir/omaplane")" ] || fail "not the new file"
  say "told once, Later kept it away; Restart brought the new file, the apps still open"
  # one of other words: the notice says that a restart closes the apps
  printf '#!/bin/sh\necho omaplane words 99\n' >"$dir/script"
  replaced_by "$dir/script"
  holds "no notice for other words" asks 'A new version of omaplane is ready'
  sleep 1
  grim "$dir/notice-closes.png"
  notice_key 0
  # a file that is no program: the old desk stays, and says so
  echo 'no program' >"$dir/text"
  replaced_by "$dir/text"
  sleep 1.5
  n=$(desks)
  ask 'restart omaplane'
  logged "no word of a file that is no program" "$dir/desk.log" 'cannot restart: .*not a program'
  sleep 1
  grim "$dir/cannot.png"
  alive
  [ "$(desks)" = "$n" ] || fail "a new desk of a file that is no program"
  same_apps "no program"
  say "a file that is no program: the desk stays, and says why"
  others="$others $apps"
  stop
  # a waiting host of other words: told of, left when asked, closed when asked
  older_host "$dir/older.log"
  logged "the older host does not listen" "$dir/older.log" listens
  local its app
  read -r _ app its <"$dir/older.log"
  others="$others $app"
  desk_up
  holds "no word of the older one: $(last front)" asks '1 app still runs in an older omaplane'
  sleep 0.5
  grim "$dir/older.png"
  notice_key 0
  holds "Leave: still there" no_notice
  sleep 0.5
  kill -0 "$its" "$app" || fail "left, but ended"
  kill "$desk"
  wait "$desk" 2>/dev/null || true
  desk_up
  holds "no word of the older one: $(last front)" asks '1 app still runs in an older omaplane'
  notice_key 1
  holds "its app goes on" eval "! kill -0 $app 2>/dev/null"
  holds "it goes on" eval "! kill -0 $its 2>/dev/null"
  alive
  stop
  say "an older host: told of with its one app, left when asked, closed when asked"
  ended
}

# ---- a quit asks what becomes of the open apps ----
quit_card() { await "$1: no question" front 'asks [Quit omaplane?]'; }
card_gone() { holds "$1: the card stays" no_notice; }
# Q, on the desk: the keys are taken from the app first
quit_key() { wtype -s 100 -M ctrl -k Escape -m ctrl; wtype -s 300 q; }
desk_gone() { # what
  holds "$1: the desk goes on" eval "! kill -0 $desk 2>/dev/null"
  local s=0
  wait "$desk" || s=$?
  [ "$s" = 0 ] || fail "$1: the desk's exit: $s, $(tail -5 "$dir/desk.log")"
  desk=
}
kept() { # what: the host waits with the same apps
  desk_gone "$1"
  holds "$1: the host does not wait" eval '[ "$(waiting)" = 1 ]'
  same_apps "$1"
}
all_gone() { # what
  desk_gone "$1"
  local p
  for p in $host $apps; do ends "$1" "$p"; done
}
three_windows() { holds "$1: not three windows" eval '[ "$(slabs)" = 3 ]'; listed_still "$1"; }
part_quit() {
  started=$(date +%s)
  export XDG_STATE_HOME=$dir/state
  local host apps
  listed() { plane | sed 's/^plane: //;s/ middle=[^ ]* tilt=[^ ]* turn=[^ ]* zoom=[^ ]*//' | tr '|' '\n' | sed 's/^ *//;s/ *$//' | sort; }
  desk_up --do 'app.start test-term' --do 'app.start test-term' --do 'app.start test-cube'
  holds "not two terminals" eval '[ "$(slabs)" = 3 ] && [ "$(shells | wc -l)" = 2 ]'
  host=$(own_host)
  apps=$(children "$host")
  [ "$(wc -w <<<"$apps")" = 3 ] || fail "not three apps: $apps"
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  desk_up --do 'app.move slab.1 -900 -600' --do 'group.new slab.1'
  three_windows "arranged"
  listed >"$dir/before"
  # asked by Q; Q again and the window closed leave it; Esc stays in omaplane
  quit_key
  quit_card "Q"
  wtype -s 100 q
  swaymsg -q '[app_id=omaplane]' kill
  sleep 1
  alive
  quit_card "asked again"
  grim "$dir/quit-day.png"
  wtype -s 100 -k Escape
  card_gone "Esc"
  alive
  same_apps "Esc"
  same_list "Esc"
  # the compositor's close asks too; a press beside the card stays
  swaymsg -q '[app_id=omaplane]' kill
  quit_card "the compositor's close"
  sleep 0.6
  click 200 150
  card_gone "a press beside it"
  alive
  same_apps "a press beside it"
  # Enter keeps them running
  quit_key
  quit_card "to keep"
  wtype -s 300 -k Return
  kept "Enter"
  desk_up --night
  three_windows "the next desk"
  same_list "the next desk"
  same_apps "the next desk"
  no_notice || fail "asked at the start: $(last front)"
  # the right key, by the pointer, keeps them too
  ask 'quit the desk'
  quit_card "from the search"
  sleep 0.6
  grim "$dir/quit-night.png"
  click 1059 573
  kept "Keep them running"
  # the values of the action ask nothing
  timeout 30 build/desk --demo-sound --stats --do 'quit keep' >>"$dir/desk.log" 2>&1 || fail "quit keep: $(tail -5 "$dir/desk.log")"
  holds "quit keep: the host does not wait" eval '[ "$(waiting)" = 1 ]'
  same_apps "quit keep"
  desk_up
  three_windows "after quit keep"
  same_list "after quit keep"
  # Close them: by the pointer
  quit_key
  quit_card "to close"
  sleep 0.6
  click 889 573
  all_gone "Close them"
  [ "$(waiting)" = 0 ] || fail "a host waits after Close them"
  say "asked by Q, the search and the compositor; Esc and a press beside stay; Keep brought three windows back, Close them left nothing"
  # the terminals' shells are kept through a quit as before, and would come back: they are ended here
  tools/end-shells.sh
  # a script is not asked
  export XDG_STATE_HOME=$dir/state2
  desk_up --do 'app.start test-term'
  holds "no terminal" eval '[ "$(slabs)" = 1 ]'
  host=$(own_host) apps=$(children "$host")
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  timeout 30 build/desk --demo-sound --stats --do quit >>"$dir/desk.log" 2>&1 || fail "--do quit: $(tail -5 "$dir/desk.log")"
  desk=
  for p in $host $apps; do ends "--do quit" "$p"; done
  # no app window: gone at once
  tools/end-shells.sh
  export XDG_STATE_HOME=$dir/state3
  desk_up
  wtype -s 300 q
  desk_gone "no app"
  # apps the desk serves itself cannot outlive it: said, and Enter quits
  : >"$dir/desk.log"
  build/desk --demo-sound --stats --host-here --do 'app.start test-term' >>"$dir/desk.log" 2>&1 &
  desk=$!
  holds "no terminal of its own" eval '[ "$(slabs)" = 1 ] && [ -n "$(children "$desk")" ]'
  apps=$(children "$desk")
  others="$others $apps"
  listed_still "served here"
  quit_key
  quit_card "served here"
  sleep 0.6
  grim "$dir/quit-here.png"
  wtype -s 100 -k Return
  desk_gone "served here"
  for p in $apps; do ends "served here" "$p"; done
  say "a script is not asked; no app, no question; apps served here are said to close"
  ended
}

# ---- a host that ends under its desk: another, with the kept shells; after a few, the desk itself ----
part_lost() {
  started=$(date +%s)
  export XDG_STATE_HOME=$dir/state
  desk_up --do 'app.start test-term' --do 'app.move slab.1 40 80' --do 'view.set 960 540' --do 'group.new slab.1'
  until_ "a terminal" "slab.1 running"
  holds "no kept shell" eval '[ "$(shells | wc -l)" = 1 ]'
  local shell host old n
  shell=$(tmux -S "$(shells)" display -p '#{pane_pid}')
  ask Still
  host=$(own_host)
  holds "not two apps" eval "[ \"\$(children $host | wc -w)\" = 2 ]"
  for n in 1 2; do
    host=$(own_host) old=$(children "$host")
    others="$others $old"
    kill -9 "$host"
    holds "loss $n: no new host" eval "h=\$(own_host); [ -n \"\$h\" ] && [ \"\$h\" != $host ]"
    holds "loss $n: an app outlives its host" eval "! kill -0 $old 2>/dev/null"
    until_ "loss $n: the shell is not back in its group" "group 1: slab."
    holds "loss $n: the shell is not back" eval '[ -n "$(children "$(own_host)")" ]'
    holds "loss $n: the shell is not shown once" eval '[ "$(tmux -S "$(shells)" list-clients | wc -l)" = 1 ]'
    kill -0 "$shell" 2>/dev/null || fail "loss $n: the kept shell ended"
    alive
  done
  logged "the loss is not told" "$dir/desk.log" 'A new one runs'
  grim "$dir/lost.png"
  ask More
  holds "no start on the new host" eval '[ -n "$(pgrep -P "$(own_host)" -x sleep)" ]'
  others="$others $(children "$(own_host)")"
  # the third host that ends at once: no more are started
  kill -9 "$(own_host)"
  logged "the desk goes on starting hosts" "$dir/desk.log" 'Apps are run by omaplane itself now'
  holds "the shell is not the desk's to show" eval '[ -n "$(pgrep -P "$desk" -x foot)" ]'
  [ -z "$(own_host)" ] || fail "a fourth host"
  ask Last
  holds "no start by the desk itself" eval '[ -n "$(pgrep -P "$desk" -x sleep)" ]'
  others="$others $(pgrep -P "$desk" | tr '\n' ' ')"
  alive
  stop
  # and one that cannot be had at all
  export OMAPLANE_NO_HOST=1
  desk_up --do 'app.start test-still'
  logged "no word of a host that cannot be had" "$dir/desk.log" 'the apps are served here'
  holds "no start without a host" eval '[ -n "$(pgrep -P "$desk" -x sleep)" ]'
  others="$others $(pgrep -P "$desk" | tr '\n' ' ')"
  say "two hosts followed a killed one with the kept shell, the third did not; none to be had: served here"
  ended
}

# ---- the open apps are opened again at the next start, as after a restart of the computer ----
open_list() { echo "$dir/state/omaplane/open-apps"; }
listed_windows() { grep -c '^place1 ' "$(open_list)" 2>/dev/null || true; }
# the windows as they lie, whatever their slabs' numbers
shape() { listed | grep -E '^slab\.' | sed 's/^slab\.[0-9]* //;s/ title=.*//' | sort; }
# whether the window in group 1 is the one at this place
grouped() { local n; n=$(plane | grep -oE 'group 1: slab\.[0-9]+' | grep -oE '[0-9]+$'); [ -n "$n" ] && [ "$(of "slab.$n" 1),$(of "slab.$n" 2)" = "$1" ]; }
# host, desk, apps and kept shells end at once, and what only memory holds is gone
power_cut() {
  local hosts h p apps=
  hosts=$(hosts_here)
  for h in $hosts; do apps="$apps $(children "$h" || true)"; done
  [ -z "$desk" ] || { kill -9 "$desk" 2>/dev/null || true; wait "$desk" 2>/dev/null || true; }
  desk=
  for h in $hosts; do kill -9 "$h" 2>/dev/null || true; done
  for p in $apps; do kill -9 -- "-$p" 2>/dev/null || true; done
  tools/end-shells.sh
  for p in $hosts $apps; do ends "the power cut" "$p"; done
  rm -rf "$XDG_RUNTIME_DIR/omaplane"
}
three_back() { # what
  holds "$1: not three windows: $(plane)" eval '[ "$(slabs)" = 3 ]'
  holds "$1: not as they were: $(shape | tr '\n' ';')" eval "[ \"\$(shape)\" = \"\$(cat $dir/shape)\" ]"
  sleep 1
  [ "$(slabs)" = 3 ] && [ "$(shells | wc -l)" = 2 ] || fail "$1: more than were there: $(slabs) windows, $(shells | wc -l) shells"
}
folders() { local s; for s in $(shells); do tmux -S "$s" display -p '#{pane_current_path}'; done; }
part_reopen() {
  started=$(date +%s)
  export XDG_STATE_HOME=$dir/state OMAPLANE_REOPEN=1 OMAPLANE_REOPEN_GRACE_MS=3000 OMAPLANE_REOPEN_GUARD_MS=300
  local host apps p view='view.set 960 540 0 0 0.5'
  listed() { plane | sed 's/^plane: //;s/ middle=[^ ]* tilt=[^ ]* turn=[^ ]* zoom=[^ ]*//' | tr '|' '\n' | sed 's/^ *//;s/ *$//' | sort; }
  mkdir -p "$dir/a folder"
  desk_up --do 'app.start test-term' --do 'app.start test-term' --do 'app.start test-cube' --do 'app.start test-cube' --do "$view"
  holds "not four windows" eval '[ "$(slabs)" = 4 ] && [ "$(shells | wc -l)" = 2 ]'
  listed_still "the first desk"
  keys_at 1
  type_ "cd '$dir/a folder'"
  holds "the shell did not move" eval '[[ "$(folders)" == *"a folder"* ]]'
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  local in_group
  desk_up --do 'app.resize slab.1 500 300' --do 'app.move slab.1 -900 -600' --do 'group.new slab.2' \
    --do 'app.maximize slab.3 on on' --do 'app.close slab.4' --do "$view"
  holds "not arranged" eval '[ "$(slabs)" = 3 ] && [[ "$(plane)" == *"large=slab.3 "* ]]'
  listed_still "arranged"
  shape >"$dir/shape"
  in_group="$(of slab.2 1),$(of slab.2 2)"
  grouped "$in_group" || fail "no group: $(plane)"
  holds "not three on the list: $(cat "$(open_list)")" eval '[ "$(listed_windows)" = 3 ]'
  [ "$(stat -c %a "$(open_list)")" = 600 ] || fail "the list's mode: $(stat -c %a "$(open_list)")"
  sleep 1
  grep -q 'dir .*a%20folder ' "$(open_list)" || fail "no folder: $(cat "$(open_list)")"
  cp "$(open_list)" "$dir/open-apps.example"
  local was
  was=$(stat -c %y "$(open_list)")
  sleep 1
  [ "$(stat -c %y "$(open_list)")" = "$was" ] || fail "written at rest"
  grim "$dir/reopen-before.png"

  power_cut
  # as after another start of the computer, where the host's number is another program's that looks like one
  bash -c 'sleep 60; :' stand-in --host &
  local stand_in=$!
  sed -i "1s/ boot [^ ]* / boot before /;1s/ host [0-9]*/ host $stand_in/" "$(open_list)"
  desk_up --do "$view"
  three_back "after a power cut"
  kill "$stand_in"
  wait "$stand_in" 2>/dev/null || true
  holds "not in its group: $(plane)" grouped "$in_group"
  [[ "$(folders)" == *"a folder"* ]] || fail "not in its folder: $(folders | tr '\n' ' ')"
  grim "$dir/reopen-after.png"
  say "a power cut: three windows as they were, the closed one stayed closed"

  # Restart, and a quit that keeps them: the host has them, nothing is opened twice
  host=$(own_host) apps=$(children "$host")
  ask 'restart omaplane'
  holds "no new desk" eval '[ "$(grep -c "^socket " "$dir/desk.log")" = 2 ]'
  three_back "restarted"
  same_apps "restarted"
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  desk_up --do "$view"
  three_back "taken over"
  same_apps "taken over"
  say "Restart and a desk that takes the host over: nothing twice"

  # a quit that closes them: the kept shells' terminals come back by themselves, the other app is started
  ask 'quit the desk'
  close_them
  holds "the desk goes on after Close them" eval "! kill -0 $desk 2>/dev/null"
  wait "$desk" 2>/dev/null || true
  desk=
  for p in $host $apps; do ends "Close them" "$p"; done
  desk_up --do "$view"
  three_back "after Close them"
  holds "Close them: not in its group: $(plane)" grouped "$in_group"
  say "Close them: the three again, one terminal a shell"
  host=$(own_host) apps=$(children "$host")

  # apps end one by one, then the desk: as at a logout. Not within the 5 s in which an end counts against one
  # that was opened again
  sleep 5
  for p in $apps; do kill -9 -- "-$p" 2>/dev/null || true; sleep 0.2; done
  holds "windows stay" eval '[ "$(slabs)" = 0 ]'
  sleep 0.8
  [ "$(listed_windows)" = 3 ] || fail "the list shrank at once: $(cat "$(open_list)")"
  power_cut
  desk_up --do "$view"
  three_back "after a logout"
  say "apps that ended just before the desk came back"
  # and one that ends as it was opened again leaves the list
  host=$(own_host)
  kill -9 -- "-$(pgrep -P "$host" -x vkcube)"
  holds "an app that ended stays on the list" eval '[ "$(listed_windows)" = 2 ]'

  # a desk that ended just after it began to open apps again opens none the next time
  power_cut
  export OMAPLANE_REOPEN_GUARD_MS=600000
  desk_up --do "$view"
  holds "not two back" eval '[ "$(slabs)" = 2 ]'
  power_cut
  desk_up --do "$view"
  logged "no word of the loop" "$dir/desk.log" 'not reopening apps'
  sleep 1
  [ "$(slabs)" = 0 ] || fail "opened again in a loop: $(plane)"
  power_cut
  desk_up --do "$view"
  holds "not two back the time after" eval '[ "$(slabs)" = 2 ]'
  power_cut
  export OMAPLANE_REOPEN_GUARD_MS=300
  desk_up --change app.reopen=0
  sleep 2
  [ "$(slabs)" = 0 ] || fail "opened with the setting off: $(plane)"
  [ ! -e "$(open_list)" ] || [ "$(listed_windows)" = 2 ] || fail "written with the setting off"
  stop
  say "no loop of crashes, and nothing with the setting off"
  ended
}

# the measure alone, so that the other parts do not run into its figures
if [ -n "${OMAPLANE_HEADLESS:-}" ]; then checks apart "$@"; fi
out=${1:-$(fresh_out apart)} status=0
if [ $# -gt 1 ]; then shift; checks apart "$out" -- "$@"; fi
(checks apart "$out" -- cube release faults churn foot tear swap subs resize starved popup parent fails starts own other left stays places restart quit lost reopen) || status=1
(checks apart "$out-time" -- time) || status=1
exit "$status"
