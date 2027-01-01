#!/usr/bin/env bash
# The Wi-Fi and Bluetooth pages and the Appearance page's pictures by real pointer and keys, in one hidden session,
# against a made-up computer: commands of its own in a folder (`OMAPLANE_SYSTEM`, first on PATH). The computer's own
# nmcli, bluetoothctl, system bus and network are out of reach, and that is checked before anything is pressed.
# Checked: without the folder no page and no command; the devices near by (found while the page is seen, the search
# ended with it; paired by a press, with no code, a number to compare, to type there or here; refused, cancelled); the lists, names with odd characters; asked before the only
# connection goes, and not otherwise; a join of an open, a known and a locked network; a wrong password, a slow
# answer; where the password goes (the program's standard input alone); forget; undo and the switch; the Control
# Centre's disc; Bluetooth; nothing run at rest.
#   tools/wireless.sh [OUT]
# shellcheck disable=SC2329
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

# ---- outside: the real commands and the system bus out of reach
if [ -z "${WIRELESS_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out wireless)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  dir=$(mktemp -d /tmp/desk-wireless.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  hide=(--tmpfs /run/dbus --tmpfs /dev/snd)
  [ -d /usr/share/omarchy ] && hide+=(--tmpfs /usr/share/omarchy)
  for at in /usr/bin/omarchy* /usr/local/bin/omarchy* /usr/bin/nmcli /usr/bin/bluetoothctl /usr/bin/hyprctl /usr/bin/iwctl /usr/bin/busctl; do
    if [ -e "$at" ] && [ ! -L "$at" ]; then hide+=(--ro-bind /dev/null "$at"); fi
  done
  IFS=: read -ra folders <<<"$PATH"
  for at in "${folders[@]}"; do
    case "$at" in /usr/bin | /usr/sbin | /usr/local/bin | /bin | /sbin) continue ;; esac
    if compgen -G "$at/omarchy*" >/dev/null; then hide+=(--tmpfs "$(realpath "$at")"); fi
  done
  for at in "$HOME/omarchy" "$HOME/.config/omarchy" "$HOME/.config/hypr" "$HOME/.local/state/omarchy"; do
    [ -d "$at" ] && hide+=(--tmpfs "$at")
  done
  start=$SECONDS
  status=0
  timeout 320 bwrap --dev-bind / / "${hide[@]}" --unshare-net --unshare-pid --proc /proc --die-with-parent \
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u PULSE_SERVER WIRELESS_INSIDE="$dir" "$here/tools/wireless.sh" "$out" || status=$?
  echo "wireless: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

dir=$WIRELESS_INSIDE
out=$1

# ---- inside, first: the stand-ins, the proof, the hidden session
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  mkdir -p "$dir/bin" "$dir/home" "$dir/state"
  : >"$dir/state/calls"
  cat >"$dir/bin/stand-in" <<'STAND'
#!/usr/bin/env bash
# nmcli, bluetoothctl and omarchy-shell of a made-up computer. $SYSTEM_STATE holds what it is like.
state=$SYSTEM_STATE
me=$(basename "$0")
# in one write: two of them run at the same time, and their lines would mix
line=$me
for a in "$@"; do printf -v line '%s %q' "$line" "$a"; done
printf '%s\n' "$line" >>"$state/calls"
get() { cat "$state/$1" 2>/dev/null || echo "$2"; }
put() { echo "$2" >"$state/$1"; }
addr() { echo "00:00:00:00:00:0$1"; }
uuid() { echo "00000000-0000-0000-0000-00000000000$1"; }
# the networks in the air: number, strength, security, name
air() {
  printf '1|80|WPA2|Home net\n2|60|WPA2|Cafe\n3|70||Open air\n4|50|WPA2|Flat 4: "up"\n5|40|WPA2 WPA3|-h --ask \033[31mred\n6|30|WPA2 802.1X|Office\n'
}
name_of() { air | awk -F'|' -v n="$1" '$1 == n { print $4 }'; }
# saved: a number a line
saved() { cat "$state/saved" 2>/dev/null || printf '1\n2\n'; }
esc() { local s=${1//\\/\\\\}; printf '%s' "${s//:/\\:}"; }
on() { [ "$(get wifi true)" = true ]; }
now() { get current 1; }
save() { { saved; echo "$1"; } | sort -u >"$state/saved.new"; mv "$state/saved.new" "$state/saved"; }
slow() { sleep "$(get slow 0)"; }
paired_now() {
  [ "$(get gone1 no)" = yes ] || echo "Device 00:00:00:00:00:01 Made-up phones"
  [ "$(get gone2 no)" = yes ] || printf 'Device 00:00:00:00:00:02 -x: \033keys\n'
  cat "$state/bonded" 2>/dev/null || true
}
# a question of the session's, and the line that answers it (none: the desk has gone)
ask() {
  printf '\r        \r\033[0;91m\033[0;91m[agent]\033[0m %s \033[0m' "$1"
  IFS= read -r answer || exit 0
  printf '%s\n' "$answer" >>"$state/session.input"
  printf '\n'
}
bonded() { grep -F "$mac" "$state/near" >>"$state/bonded"; printf '\r        \rPairing successful\n'; }
failed_as() { printf 'Failed to pair: org.bluez.Error.%s\n' "$1"; }
# a device whose name holds what a session would say (state/trick), as the client announces one
announce() { [ ! -e "$state/trick" ] || printf '[NEW] Device 00:00:00:00:00:19 %b\n' "$(cat "$state/trick")"; }
pair_with() {
  mac=$1
  printf 'Attempting to pair with %s\n' "$mac"
  announce
  case "$mac" in
    # no code: but first the device asks something of its own, which nobody asked for
    *:11)
      ask "Accept pairing (yes/no):"
      [ "$answer" = no ] || echo "$answer" >>"$state/accepted"
      bonded ;;
    # a number to compare, shown twice as the prompt is after other lines
    *:1a | *:12)
      # as a session does while a search runs beside it: every device's every change
      for i in $(seq 4000); do printf '[\033[0;93mCHG\033[0m] Device %s RSSI: -%s\n' "$mac" "$i"; done
      printf 'Request confirmation\n'
      printf '\r\033[0;91m[agent]\033[0m Confirm passkey 042137 (yes/no): \r        \r[\033[0;93mCHG\033[0m] Device %s Connected: yes\n' "$mac"
      ask "Confirm passkey 042137 (yes/no):"
      if [ "$answer" = yes ]; then bonded; else failed_as AuthenticationCanceled; fi ;;
    # a keyboard: the number is typed on it
    *:13)
      printf '[\033[0;91magent\033[0m] Passkey: \033[1;30m\033[1;37m482913\n\033[0m'
      until [ -e "$state/typed" ]; do sleep 0.2; done
      bonded ;;
    *:14)
      printf 'Request PIN code\n'
      ask "Enter PIN code:"
      if [ "$answer" = Qz7k42 ]; then bonded; else failed_as AuthenticationFailed; fi ;;
    *:15) failed_as AuthenticationRejected ;;
    # hangs: nothing more is said
    *) : ;;
  esac
}
case "$me $*" in
  "nmcli radio wifi") if on; then echo enabled; else echo disabled; fi ;;
  "nmcli radio wifi on") put wifi true ;;
  "nmcli radio wifi off") put wifi false ;;
  "nmcli -t -f TYPE,STATE,CONNECTION device")
    if on && [ "$(now)" != 0 ]; then echo "wifi:connected:$(esc "$(name_of "$(now)")")"; else echo "wifi:disconnected:"; fi ;;
  "nmcli -t -f DEVICE,TYPE,STATE,IP4-CONNECTIVITY device")
    if on && [ "$(now)" != 0 ]; then echo "wlan0:wifi:connected:full"; else echo "wlan0:wifi:disconnected:none"; fi
    case "$(get wire no)" in
      yes) echo "eth0:ethernet:connected:full" ;;
      nowhere) echo "eth0:ethernet:connected:limited" ;;
      *) echo "eth0:ethernet:unavailable:none" ;;
    esac
    echo "lo:loopback:connected (externally):unknown" ;;
  "nmcli -t -f IN-USE,BSSID,SIGNAL,SECURITY,SSID device wifi list --rescan "*)
    slow
    sleep "$(get slowscan 0)"
    air | while IFS='|' read -r n s sec name; do
      mark=' '
      [ "$n" = "$(now)" ] && mark='*'
      printf '%s:%s:%s:%s:%s\n' "$mark" "$(esc "$(addr "$n")")" "$s" "$sec" "$(esc "$name")"
    done ;;
  "nmcli -t -f NAME,UUID,TYPE,DEVICE connection show")
    saved | while read -r n; do
      dev=
      [ "$n" = "$(now)" ] && dev=wlan0
      printf '%s:%s:802-11-wireless:%s\n' "$(esc "$(name_of "$n")")" "$(uuid "$n")" "$dev"
    done
    echo "Wired:$(uuid 9):802-3-ethernet:" ;;
  "nmcli --wait 30 connection up uuid "*) slow; put current "${6: -1}" ;;
  "nmcli --wait 30 connection down uuid "*) put current 0 ;;
  "nmcli --wait 30 connection delete uuid "*)
    n=${6: -1}
    saved | grep -vx "$n" >"$state/saved.new" || true
    mv "$state/saved.new" "$state/saved"
    [ "$(now)" = "$n" ] && put current 0 ;;
  "nmcli --wait 30 device wifi connect "*) slow; n=${6: -1}; save "$n"; put current "$n" ;;
  "nmcli --ask --wait 30 device wifi connect "*)
    n=${7: -1}
    env >"$state/secret.env"
    tr '\0' '\n' <"/proc/$$/cmdline" >"$state/secret.args"
    # as NetworkManager does, the profile is made before the password is tried
    save "$n"
    echo "Passwords or encryption keys are required to access the wireless network."
    printf 'Password (802-11-wireless-security.psk): '
    IFS= read -r line || line=
    printf '%s\n' "$line" >>"$state/secret.input"
    more=$(cat)
    [ -z "$more" ] || printf 'more: %s\n' "$more" >>"$state/secret.input"
    slow
    if [ "$line" = "Zq9-right-pw" ]; then
      put current "$n"
    else
      # refused: it repeats what it was told and asks again, and waits
      echo "Error: $line was refused"
      echo "Passwords or encryption keys are required to access the wireless network."
      printf 'Password (802-11-wireless-security.psk): '
      exec sleep 60
    fi ;;
  "bluetoothctl show") printf 'Controller 00:00:00:00:00:00 (public)\n\tPowered: %s\n' "$([ "$(get bt true)" = true ] && echo yes || echo no)" ;;
  "bluetoothctl power on") put bt true ;;
  "bluetoothctl power off") put bt false ;;
  "bluetoothctl devices Paired")
    paired_now ;;
  "bluetoothctl devices Connected")
    [ "$(get phones yes)" = yes ] && [ "$(get gone1 no)" != yes ] && echo "Device 00:00:00:00:00:01 Made-up phones"
    [ "$(get keys no)" = yes ] && printf 'Device 00:00:00:00:00:02 -x: keys\n'
    cat "$state/joined" 2>/dev/null || true ;;
  # every device it knows: the paired ones and what a search has found (state/near)
  "bluetoothctl devices") paired_now; cat "$state/near" 2>/dev/null || true ;;
  "bluetoothctl --timeout 30 scan on")
    echo "$$" >>"$state/searches"
    announce
    if [ "$(get fails no)" = yes ]; then echo "Failed to start discovery: org.bluez.Error.NotReady"; else echo "Discovery started"; fi
    exec sleep "$(get searchfor 30)" ;;
  "bluetoothctl trust 00:00:00:00:00:"*) echo "Changing $2 trust succeeded" ;;
  "bluetoothctl connect 00:00:00:00:00:1"*)
    slow
    if [ "$2" = 00:00:00:00:00:14 ]; then echo "Failed to connect: org.bluez.Error.Failed"; exit 1; fi
    grep -F "$2" "$state/near" >>"$state/joined" ;;
  # the session a device is paired in: questions as BlueZ's shell prints them, with no line end after a prompt
  "bluetoothctl --agent KeyboardDisplay")
    echo "$$" >>"$state/sessions"
    env >"$state/session.env"
    printf '\033[0;94m[bluetooth]# \033[0mAgent registered\n'
    while IFS= read -r line; do
      printf '%s\n' "$line" >>"$state/session.input"
      case "$line" in "pair "*) pair_with "${line#pair }" ;; esac
    done ;;
  "bluetoothctl connect 00:00:00:00:00:02") if [ "$(get refuses no)" = yes ]; then echo "Failed to connect: org.bluez.Error.Failed"; exit 1; fi; put keys yes ;;
  "bluetoothctl disconnect 00:00:00:00:00:01") put phones no ;;
  "bluetoothctl remove 00:00:00:00:00:01") put gone1 yes ;;
  "omarchy-shell notifications isDnd") echo off ;;
  *) echo "the stand-in knows no $me $*" >&2; exit 1 ;;
esac
STAND
  chmod +x "$dir/bin/stand-in"
  for name in nmcli bluetoothctl omarchy-shell; do ln -sf stand-in "$dir/bin/$name"; done
  export HOME=$dir/home PATH="$dir/bin:$PATH" SYSTEM_STATE=$dir/state OMAPLANE_SYSTEM=$dir/bin
  # proof, before anything is pressed, that only the stand-ins can be reached
  for name in nmcli bluetoothctl omarchy-shell; do
    [ "$(command -v "$name")" = "$dir/bin/$name" ] || { echo "wireless: $name is not the stand-in"; exit 1; }
    for at in $(type -ap "$name" | tail -n +2) "/usr/bin/$name"; do
      if [ -s "$at" ] && [ -x "$at" ]; then echo "wireless: the real $at can be run"; exit 1; fi
    done
  done
  [ -z "$(ls -A /run/dbus 2>/dev/null)" ] || { echo "wireless: the system bus can be reached"; exit 1; }
  echo "wireless: proof: nmcli is $(command -v nmcli); /usr/bin/nmcli is $(stat -c '%s bytes, %F' /usr/bin/nmcli) here; /run/dbus is empty; no network"
  status=0
  timeout 300 tools/headless.sh "$here/tools/wireless.sh" "$out" || status=$?
  cp "$dir/state/calls" "$out/calls" 2>/dev/null || true
  exit "$status"
fi

# ---- inside the hidden session
failed=0
say() { echo "wireless: $*"; }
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

start() { # log, more arguments
  log=$out/$1.log
  shift
  if [ -n "$desk" ]; then kill "$desk" 2>/dev/null && wait "$desk" 2>/dev/null || true; fi
  build/desk --stats --check-views --do 'app.close console' --do 'look Glass' "$@" >"$log" 2>&1 &
  desk=$!
}
point() { echo "$*" >&3; sleep 0.07; }
click() { point "to $1 $2"; point down; point up; }
quiet() { point "to 1900 1000"; }
key() { wtype -s 100 -d 20 "$@"; }
system() { grep "^system:" "$log" | tail -1; }
row() { system | grep -o "{[a-z]*\.[^}]*}" | grep -F -- "{$1" || true; }
shows() { row "$1" | grep -cF -- "$2" || true; }
at() { system | grep -o "\[$1 [0-9]*,[0-9]*\]" | head -1 | sed 's/.* \([0-9]*\),\([0-9]*\)\]/\1 \2/'; }
press() {
  local x y
  read -r x y <<<"$(at "$1")"
  [ -n "${y:-}" ] || { fail "nothing called $1: $(system)"; return 0; }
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
put() { echo "$2" >"$state/$1"; }
shot() { sleep 0.6; grim "$out/$1.png"; }
question() { grep "^front:" "$log" | tail -1 | grep -o 'asks \[[^]]*\]' || true; }
asks() { until_ "asked: $1" "asks [$1]" question; }
unasked() { until_ "the question is gone" "" question; }
# the middle of the top bar's search key: it moves with the width of the date beside it
search_key() { grep '^top:' "$log" | tail -1 | grep -o '\[search [0-9]*+[0-9]*' | awk -F'[ +]' '{ print $2 + int($3 / 2) }'; }
# the question fades out before the next press
cancel() { sleep 0.3; key -k Return; unasked; sleep 0.5; }
# the stand-in's searches that still run are ended
stop_searches() { while read -r p; do kill "$p" 2>/dev/null || true; done < <(cat "$state/searches" 2>/dev/null); }
# (by Tab: the arrows go by side, and the key that agrees is at the left in Skylight)
agree() { sleep 0.3; key -k Tab -k Return; unasked; sleep 0.5; }
page_of() { system | awk '{ print $2 }'; }
go() { press "set:page:$1"; until_ "the page $1" "$1" page_of; }
lists() { asked 'nmcli -t -f IN-USE'; }
net() { echo "wifi.$1=00000000000$2"; }

# ---- without a folder of commands there is no page and nothing is run
log=$out/none.log
OMAPLANE_SYSTEM=0 build/desk --stats --do 'app.close console' --do 'look Glass' --do 'settings wifi' >"$log" 2>&1 &
desk=$!
none_said() { grep -c "there is no settings page called 'wifi'" "$log" || true; }
until_ "no Wi-Fi page without the folder" 1 none_said
kill "$desk" && wait "$desk" 2>/dev/null || true
desk=
[ ! -s "$state/calls" ] || fail "a command ran without the folder: $(cat "$state/calls")"

# ---- the lists
put slow 2
start wifi --agents all --do 'settings wifi'
until_ "the network in use" 1 shows "$(net current 1)" 'says <Home net> under <Connected>'
put slow 0
until_ "a known one" 1 shows "$(net known 2)" 'lock says <Cafe>'
until_ "an open one, without a lock" 1 shows "$(net other 3)" 'net value 3 says <Open air>'
until_ "a name with a colon and quotes" 1 shows "$(net other 4)" 'says <Flat 4: "up">'
until_ "a name that looks like an option, cleaned" 1 shows "$(net other 5)" 'says <-h --ask [31mred>'
[ "$(lists)" = 1 ] || fail "asked for the list $(lists) times"
quiet
shot wifi
calls=$(wc -l <"$state/calls")
sleep 4
[ "$(wc -l <"$state/calls")" = "$calls" ] || fail "commands at rest: $(tail -3 "$state/calls")"

# ---- the only connection: asked first
press "set:net:$(net other 3)"
asks "This computer would be offline"
quiet
shot wifi-offline
cancel
[ "$(asked 'nmcli --wait 30 device')" = 0 ] || fail "joined though cancelled"
press "set:net:$(net other 3)"
asks "This computer would be offline"
agree
until_ "the open one joined, by its address" 1 asked 'nmcli --wait 30 device wifi connect 00:00:00:00:00:03'
until_ "shown in use" 1 shows "$(net current 3)" 'under <Connected>'

# with a wire there is another way out: no question, and a known one goes by its UUID
put wire yes
put slow 3
press "set:net:$(net known 2)"
until_ "it says it joins" 1 shows "$(net known 2)" 'under <Joining…>'
[ -z "$(question)" ] || fail "asked though there is a wire"
put slow 0
until_ "the known one in use" 1 shows "$(net current 2)" 'under <Connected>'
[ "$(asked 'nmcli --wait 30 connection up uuid 00000000-0000-0000-0000-000000000002')" = 1 ] || fail "up: $(grep ' up ' "$state/calls")"

# while the networks are older than the saved connections, the row of the one just left has no keys: they would be
# the new one's
[ -n "$(at "set:do:1:$(net current 2)")" ] || fail "no Forget on the one in use"
put slowscan 3
press "set:net:$(net known 1)"
until_ "Home joined" 1 asked 'nmcli --wait 30 connection up uuid 00000000-0000-0000-0000-000000000001'
no_keys() { [ -n "$(row "$(net current 2)")" ] && [ -z "$(at "set:do:1:$(net current 2)")" ] && echo yes || echo no; }
until_ "no keys on the one just left" yes no_keys
put slowscan 0
until_ "Home in use" 1 shows "$(net current 1)" 'under <Connected>'
press "set:net:$(net known 2)"
until_ "Cafe again" 1 shows "$(net current 2)" 'under <Connected>'

# ---- the password
press "set:net:$(net other 4)"
until_ "the field under its network" 1 shows "$(net other 4)/secret" secret
key 'Wr0ng-se'
key 'cret'
quiet
shot wifi-password
# an agent with full access reads, types and presses nothing there; what the person types goes on
agent() { build/desk --desk "$desk" "$@" 2>&1 || true; }
agent see >"$out/agent-see"
grep -q '^note secret' "$out/agent-see" || fail "see does not say that a secret field is up"
for line in 'type agent-words' 'key a' 'key Ctrl+V' 'key Enter' 'point screen'; do
  # shellcheck disable=SC2086
  case $(agent ${line%% *} "${line#* }") in *'can only press Escape'*) ;; *) fail "an agent's '$line' went into a secret field" ;; esac
done
press "set:do:1:$(net other 4)/secret"
until_ "the wrong one is said by its kind" 1 shows "$(net other 4)" 'under <Wrong password>'
until_ "what the failed join made is deleted" 1 asked 'nmcli --wait 30 connection delete uuid 00000000-0000-0000-0000-000000000004'
until_ "the list is read again" 1 shows "$(net other 4)" 'says <Flat 4: "up">'
[ "$(tail -1 "$state/secret.input")" = "Wr0ng-secret" ] || fail "given: $(cat "$state/secret.input")"
quiet
shot wifi-wrong
# Ctrl+V, Ctrl+C and Ctrl+Z do nothing in the field; what is erased is not sent; a short one is not sent
key 'Zq9'
key -M ctrl -k v -k c -k z -k a -m ctrl
key -k Return
sleep 0.5
[ "$(asked 'nmcli --ask')" = 1 ] || fail "a short password was sent"
key -- '-right-pwX'
key -k BackSpace
put slow 3
key -k Return
until_ "a slow answer: it says it joins" 1 shows "$(net other 4)" 'under <Joining…>'
quiet
shot wifi-joining
put slow 0
until_ "joined with the password" 1 shows "$(net current 4)" 'under <Connected>'
[ "$(tail -1 "$state/secret.input")" = "Zq9-right-pw" ] || fail "given: $(cat "$state/secret.input")"
[ -z "$(row "$(net current 4)/secret")" ] || fail "the field stayed"
# where it went: standard input, and nowhere else
grep -q '^--ask$' "$state/secret.args" || fail "no --ask: $(cat "$state/secret.args")"
for word in Zq9 Wr0ng; do
  grep -q -- "$word" "$state/secret.args" "$state/secret.env" "$state/calls" && fail "the password is in the arguments or environment ($word)"
  grep -aq -- "$word" "/proc/$desk/environ" "/proc/$desk/cmdline" && fail "the password is in the desk's environment ($word)"
  found=$(grep -ral -- "$word" "$out" "$OMAPLANE_HEADLESS" "$XDG_CACHE_HOME" 2>/dev/null || true)
  [ -z "$found" ] || fail "the password ($word) is written in: $found"
done
say "the password: arguments $(tr '\n' ' ' <"$state/secret.args")| input $(wc -l <"$state/secret.input") lines, one a join"

# one saved meanwhile by another program is not this join's to delete
press "set:net:$(net other 5)"
until_ "a field" 1 shows "$(net other 5)/secret" secret
echo 5 >>"$state/saved"
key 'Wr0ng-secret'
key -k Return
until_ "it is known now" 1 shows "$(net known 5)" 'lock says'
[ "$(asked 'nmcli --wait 30 connection delete uuid 00000000-0000-0000-0000-000000000005')" = 0 ] || fail "deleted a saved connection that was not its own"
key -k Escape
grep -vx 5 "$state/saved" >"$state/saved.new"
mv "$state/saved.new" "$state/saved"
go bluetooth
go wifi
until_ "among the others again" 1 shows "$(net other 5)" 'lock says'

# the wire goes while the password is typed: asked, and what was typed is not sent
n=$(asked 'nmcli --ask')
press "set:net:$(net other 5)"
until_ "a field" 1 shows "$(net other 5)/secret" secret
put wire no
key 'Wr0ng-secret'
key -k Return
asks "This computer would be offline"
cancel
[ "$(asked 'nmcli --ask')" = "$n" ] || fail "sent though the wire had gone"
[ -z "$(row "$(net other 5)/secret")" ] || fail "the field stayed under the question"
# agreed to before the field opened: not asked again
press "set:net:$(net other 5)"
asks "This computer would be offline"
agree
until_ "a field" 1 shows "$(net other 5)/secret" secret
key 'Wr0ng-secret'
key -k Return
until_ "sent" $((n + 1)) asked 'nmcli --ask'
[ -z "$(question)" ] || fail "asked twice"
until_ "refused" 1 shows "$(net other 5)" 'under <Wrong password>'
until_ "its own is deleted" 1 asked 'nmcli --wait 30 connection delete uuid 00000000-0000-0000-0000-000000000005'
until_ "the list is read again" 1 shows "$(net other 5)" 'lock says'
key -k Escape
put wire yes

# Esc closes the field; leaving the page closes it too
press "set:net:$(net other 5)"
until_ "a field" 1 shows "$(net other 5)/secret" secret
key 'abc'
key -k Escape
until_ "Esc closes it" 0 shows "$(net other 5)/secret" secret
press "set:net:$(net other 5)"
until_ "a field" 1 shows "$(net other 5)/secret" secret
press "set:do:0:$(net other 5)/secret"
until_ "Cancel closes it" 0 shows "$(net other 5)/secret" secret
# the search opened over it: the field goes, so that the letters are the search's
press "set:net:$(net other 5)"
until_ "a field" 1 shows "$(net other 5)/secret" secret
click "$(search_key)" 14
until_ "gone under the search" 0 shows "$(net other 5)/secret" secret
key -k Escape
sleep 0.6
press "set:net:$(net other 5)"
until_ "a field again" 1 shows "$(net other 5)/secret" secret
go bluetooth
go wifi
until_ "the list again" 1 shows "$(net current 4)" 'under <Connected>'
[ -z "$(row "$(net other 5)/secret")" ] || fail "the field outlived its page"
press "set:net:$(net other 6)"
until_ "one that needs more than a password says so" 1 shows "$(net other 6)" 'under <It needs more than a password'

# Refresh asks once more, and forces a scan
n=$(lists)
read -r x y <<<"$(at set:omarchy.wifi)"
point "to $x $((y + 200))"
for _ in $(seq 20); do point "wheel -1"; done
sleep 0.6
press set:key:wifi.refresh
until_ "Refresh asks for the list" $((n + 1)) lists
[ "$(grep -c -- '--rescan yes$' "$state/calls")" = 1 ] || fail "no forced scan on Refresh"
for _ in $(seq 30); do point "wheel 1"; done
sleep 0.8

# ---- forget, behind a question
press "set:do:0:$(net known 1)"
asks "Forget Home net?"
quiet
shot wifi-forget
cancel
[ "$(asked 'nmcli --wait 30 connection delete uuid 00000000-0000-0000-0000-000000000001')" = 0 ] || fail "forgotten though cancelled"
press "set:do:0:$(net known 1)"
asks "Forget Home net?"
agree
until_ "forgotten" 1 asked 'nmcli --wait 30 connection delete uuid 00000000-0000-0000-0000-000000000001'
until_ "now among the others" 1 shows "$(net other 1)" 'says <Home net>'

# leaving the only connection asks; no name was ever an argument
# (a cable that leads to another machine only is no other connection)
put wire nowhere
press "set:do:0:$(net current 4)"
asks "This computer would be offline"
cancel
[ "$(asked 'nmcli --wait 30 connection down')" = 0 ] || fail "left though cancelled"
put wire no
grep -E 'Home|Cafe|Open air|Flat|31m|Office' "$state/calls" && fail "a network's name was an argument"

# ---- the switch: asked first, and no undo switches it
press set:omarchy.wifi
asks "This computer would be offline"
cancel
[ "$(asked 'nmcli radio wifi off')" = 0 ] || fail "switched off though cancelled"
press set:omarchy.wifi
asks "This computer would be offline"
agree
until_ "off" false value_of wifi
until_ "the lists are gone" 0 shows "$(net current 4)" 'says'
n=$(lists)
key -M ctrl -k z -m ctrl
key -M ctrl -M shift -k z -m shift -m ctrl
sleep 1
[ "$(asked 'nmcli radio wifi on')" = 0 ] || fail "undo switched Wi-Fi"
quiet
shot wifi-off
press set:omarchy.wifi
until_ "on again, without a question" true value_of wifi
until_ "and the list asked for" $((n + 1)) lists
# with a wire, off without a question
put wire yes
until_ "the list" 1 shows "$(net current 4)" 'under <Connected>'
press set:omarchy.wifi
until_ "off at once" false value_of wifi
put wifi true
put wire no

# ---- Bluetooth
printf 'Device 00:00:00:00:00:%s\n' '11 Made-up mouse' '17 00-00-00-00-00-17' '12 Made-up phone' >"$state/near"
go bluetooth
d1=bluetooth.devices=000000000001 d2=bluetooth.devices=000000000002
until_ "connected first" 1 shows "$d1" 'says <Made-up phones> under <Connected>'
until_ "a name with odd characters" 1 shows "$d2" 'says <-x: keys> under <Not connected>'
quiet
shot bluetooth
put refuses yes
press "set:do:0:$d2"
until_ "a failure in our words" 1 shows "$d2" 'under <It did not connect>'
put refuses no
press "set:net:$d2"
until_ "connected by a press on the row" 1 shows "$d2" 'under <Connected>'
press "set:do:0:$d1"
until_ "disconnected" 1 shows "$d1" 'under <Not connected>'
press "set:do:1:$d1"
asks "Forget Made-up phones?"
cancel
press "set:do:1:$d1"
asks "Forget Made-up phones?"
agree
until_ "forgotten" 0 shows "$d1" 'says'

# ---- devices near by: found while the page is seen, paired by a press
nr() { echo "bluetooth.nearby=0000000000$1"; }
dv() { echo "bluetooth.devices=0000000000$1"; }
# how many of the processes noted in a file of the stand-in's still run
alive() {
  local n=0 p s
  while read -r p; do
    s=$(awk '{ print $3 }' "/proc/$p/stat" 2>/dev/null || true)
    if [ -n "$s" ] && [ "$s" != Z ]; then n=$((n + 1)); fi
  done < <(cat "$state/$1" 2>/dev/null)
  echo "$n"
}
order() { { system | grep -o '{bluetooth.nearby=[0-9]*' || true; } | sed 's/.*=0000000000//' | tr '\n' ' '; }
inputs() { grep -cx -- "$1" "$state/session.input" 2>/dev/null || true; }
connect() { press "set:do:0:$(nr "$1")"; }
# a desk that `start` ends by a signal leaves its search to the search's own time: those are ended here before the
# next desk's are counted
anew() {
  kill "$desk" 2>/dev/null && wait "$desk" 2>/dev/null || true
  desk=
  stop_searches
  : >"$state/searches"
  start "$@"
}
until_ "a device near by" 1 shows "$(nr 11)" 'says <Made-up mouse>'
[ "$(shows "$(nr 01)" 'says')" = 0 ] || fail "a forgotten device is listed though no search has found it since"
until_ "it says it looks" 1 shows bluetooth.nearby 'says <Looking for devices…>'
[ "$(shows "$(nr 17)" 'says')" = 0 ] || fail "a device without a name is listed"
[ "$(alive searches)" = 1 ] || fail "searches under way: $(alive searches)"
# at rest the found ones are read and nothing else is run or drawn
quiet
sleep 3
calls=$(wc -l <"$state/calls")
frames=$(grep -c '^frame ' "$log" || true)
sleep 6
others=$(tail -n +$((calls + 1)) "$state/calls" | grep -vx 'bluetoothctl devices' || true)
[ -z "$others" ] || fail "run at rest: $others"
drawn=$(($(grep -c '^frame ' "$log" || true) - frames))
say "a search at rest: $(($(wc -l <"$state/calls") - calls)) readings and $drawn pictures in 6 s"
[ "$drawn" -le 2 ] || fail "drawn at rest: $drawn"
# new ones come after those there are
printf 'Device 00:00:00:00:00:%s\n' '13 Made-up keyboard' '14 Made-up gadget' '15 Made-up refuser' '16 Made-up sleeper' >>"$state/near"
until_ "more, in the order found" '11 12 13 14 15 16 ' order
read -r x y <<<"$(at set:omarchy.bluetooth)"
scroll_down() {
  point "to $x $((y + 300))"
  for _ in $(seq 20); do point "wheel -1"; done
  sleep 0.8
  quiet
}
scroll_up() {
  point "to $x $((y + 300))"
  for _ in $(seq 30); do point "wheel 1"; done
  sleep 0.8
}
scroll_down
shot bluetooth-nearby

# no code: what the device asks of its own is refused, and only the pairing asked for goes on
connect 11
until_ "paired, trusted and connected" 1 shows "$(dv 11)" 'says <Made-up mouse> under <Connected>'
[ "$(inputs 'pair 00:00:00:00:00:11')" = 1 ] || fail "told: $(cat "$state/session.input")"
[ "$(inputs no)" = 1 ] && [ "$(inputs yes)" = 0 ] && [ ! -e "$state/accepted" ] || fail "an unasked question: $(cat "$state/session.input")"
[ "$(asked 'bluetoothctl trust 00:00:00:00:00:11')" = 1 ] && [ "$(asked 'bluetoothctl connect 00:00:00:00:00:11')" = 1 ] || fail "not trusted and connected"
[ "$(shows "$(nr 11)" 'says')" = 0 ] || fail "still among those near by"
until_ "its session has ended" 0 alive sessions

# a number to compare: Enter cancels, the right key pairs
scroll_down
connect 12
asks "Pair with Made-up phone?"
sleep 0.5
quiet
shot bluetooth-code
cancel
until_ "a cancelled one has no session" 0 alive sessions
[ "$(inputs yes)" = 0 ] || fail "agreed to though cancelled"
until_ "the row is as before" 1 shows "$(nr 12)" 'under <>'
put slow 4
connect 12
asks "Pair with Made-up phone?"
sleep 0.5
agree
until_ "it says it connects" 1 shows "$(dv 12)" 'under <Connecting…>'
[ "$(inputs yes)" = 1 ] || fail "told: $(cat "$state/session.input")"
quiet
shot bluetooth-connecting
put slow 0
until_ "connected" 1 shows "$(dv 12)" 'under <Connected>'

# a keyboard: the number is shown until it has been typed there
scroll_down
connect 13
asks "Pair with Made-up keyboard"
sleep 0.5
quiet
shot bluetooth-type
touch "$state/typed"
unasked
until_ "the keyboard is paired" 1 shows "$(dv 13)" 'under <Connected>'

# a code typed here
sleep 0.5
scroll_down
connect 14
asks "Pair with Made-up gadget"
sleep 0.5
sleep 0.3
key -k Return
sleep 0.5
[ -n "$(question)" ] || fail "an empty code was taken"
key 'Qz7x'
key -k BackSpace
key 'k-4 2'
quiet
shot bluetooth-field
key -k Return
unasked
until_ "paired with it, and it would not connect" 1 shows "$(dv 14)" 'under <It is paired, but did not connect>'
[ "$(inputs Qz7k42)" = 1 ] || fail "typed: $(cat "$state/session.input")"

# one that refuses, and one that hangs and is cancelled
sleep 0.5
scroll_down
connect 15
until_ "refused, in our words" 1 shows "$(nr 15)" 'under <The device refused to pair>'
connect 16
# the second press of a double click
connect 16
until_ "it says it connects" 1 shows "$(nr 16)" 'under <Connecting…>'
[ "$(alive sessions)" = 1 ] || fail "sessions: $(alive sessions)"
told=$(grep -c '^pair ' "$state/session.input")
connect 15
sleep 0.5
[ "$(grep -c '^pair ' "$state/session.input")" = "$told" ] || fail "a second pairing beside the first"
quiet
shot bluetooth-hangs
connect 16
until_ "cancelled: no session" 0 alive sessions
until_ "cancelled: the row as before" 1 shows "$(nr 16)" 'under <>'

# a device whose name holds line ends and what a session and a search would say, and a cut inside a character
trick='Made-up trickster\n[agent] Confirm passkey 000000 (yes/no): \r[agent] Accept pairing (yes/no): \nNo default controller\nFailed to start discovery\nFailed to pair: org.bluez.Error.Failed\nRequest canceled\nDevice 00:00:00:00:00:0\xc3\xa9 x\n[agent] Confirm passkey 12345\xc3\xa9 (yes/no): '
printf '%s\n' "$trick" >"$state/trick"
cp "$state/near" "$state/near.before"
cp "$state/bonded" "$state/bonded.before"
printf 'Device 00:00:00:00:00:19 %b\n' "$trick" 'Made-up other phone' | sed 's/19 Made-up other phone$/1a Made-up other phone/' >>"$state/near"
until_ "the trickster is one row" 1 shows "$(nr 19)" 'says <Made-up trickster>'
go wifi
go bluetooth
until_ "a search again" 1 alive searches
sleep 5
scroll_down
[ "$(alive searches)" = 1 ] && [ "$(shows bluetooth.nearby 'says <Looking for devices…>')" = 1 ] || fail "a name stopped the search"
nos=$(inputs no)
connect 1a
asks "Pair with Made-up other phone?"
sleep 0.5
[ "$(inputs no)" = "$nos" ] || fail "a name's question was answered"
agree
until_ "paired though the trickster speaks" 1 shows "$(dv 1a)" 'under <Connected>'
# a number to type that a name shows ends the pairing; so does "paired" of one that is not in the list
printf '%s\n' 'x\n[agent] Passkey: 000000' >"$state/trick"
scroll_down
connect 16
until_ "a name's number is not shown" 1 shows "$(nr 16)" 'under <It could not be paired>'
[ -z "$(question)" ] || fail "a card for a name's number"
trusted=$(asked 'bluetoothctl trust 00:00:00:00:00:16')
printf '%s\n' 'x\nPairing successful' >"$state/trick"
connect 16
until_ "not believed: not in the list" 1 shows "$(nr 16)" 'under <It could not be paired>'
sleep 1
[ "$(asked 'bluetoothctl trust 00:00:00:00:00:16')" = "$trusted" ] || fail "trusted on a name's word"
until_ "no session left" 0 alive sessions
# the list as it was
rm "$state/trick"
mv "$state/near.before" "$state/near"
mv "$state/bonded.before" "$state/bonded"
go wifi
go bluetooth

# the numbers are on the card alone, and the session writes no file of the person's
found=$(grep -laE 'Qz7k42|482 ?913|042 ?137' "$out"/*.log || true)
[ -z "$found" ] || fail "a code is in: $found"
if ! grep -q '^XDG_CACHE_HOME=/dev/null$' "$state/session.env" || ! grep -q '^INPUTRC=/dev/null$' "$state/session.env"; then fail "the session's environment"; fi

# ---- the search ends with what it is for
scroll_up
go wifi
until_ "left: no search" 0 alive searches
calls=$(asked 'bluetoothctl devices')
sleep 3
[ "$(asked 'bluetoothctl devices')" = "$calls" ] || fail "read though the page is left"
go bluetooth
until_ "a search again" 1 alive searches
press set:omarchy.bluetooth
until_ "Bluetooth off" false value_of bt
until_ "off: no search" 0 alive searches
until_ "off: none listed" '' order
press set:omarchy.bluetooth
until_ "on again: a search" 1 alive searches
until_ "and the devices" 1 shows "$(nr 16)" 'says <Made-up sleeper>'
# one that ends by its time is started again; one that cannot search says so, and is not tried over and over
put searchfor 5
go wifi
go bluetooth
until_ "a search again" 1 alive searches
n=$(grep -c . "$state/searches")
until_ "started again when its time was up" $((n + 1)) grep -c . "$state/searches"
put searchfor 30
put fails yes
go wifi
go bluetooth
until_ "it says it cannot" 1 shows bluetooth.nearby 'says <The search could not be started>'
until_ "and none is left" 0 alive searches
n=$(grep -c . "$state/searches")
sleep 2
[ "$(grep -c . "$state/searches")" = "$n" ] || fail "tried again and again"
put fails no
go wifi
go bluetooth
until_ "tried anew at the next visit" 1 alive searches
# by night
anew bt-night --do 'settings bluetooth' --do 'night on'
until_ "by night" 1 shows "$(nr 16)" 'says <Made-up sleeper>'
read -r x y <<<"$(at set:omarchy.bluetooth)"
quiet
shot bluetooth-night
printf 'Device 00:00:00:00:00:22 Made-up tablet\n' >>"$state/near"
sed 's/\*:12)/*:12 | *:22)/' "$dir/bin/stand-in" >"$dir/bin/stand-in.new"
chmod +x "$dir/bin/stand-in.new"
mv "$dir/bin/stand-in.new" "$dir/bin/stand-in"
until_ "a tablet" 1 shows "$(nr 22)" 'says <Made-up tablet>'
scroll_down
connect 22
asks "Pair with Made-up tablet?"
sleep 0.5
quiet
shot bluetooth-code-night
key -k Escape
unasked
until_ "Esc cancels" 0 alive sessions
sleep 0.6
scroll_up
# minimised: the window the keys are with
press set:page:bluetooth
sleep 0.3
key -M logo -k m -m logo
until_ "minimised: no search" 0 alive searches
# closed, while a device is being paired
anew bt-close --do 'settings bluetooth'
until_ "open again" 1 alive searches
until_ "with its devices" 1 shows "$(nr 16)" 'says <Made-up sleeper>'
read -r x y <<<"$(at set:omarchy.bluetooth)"
scroll_down
connect 16
until_ "pairing" 1 alive sessions
key -M ctrl -k w -m ctrl
until_ "closed: no search" 0 alive searches
until_ "closed: no pairing" 0 alive sessions
# quit as a person does: nothing is left
anew bt-quit --do 'settings bluetooth'
until_ "open again" 1 alive searches
click "$(search_key)" 14
sleep 0.5
key 'Quit the desk'
sleep 0.3
key -k Return
gone() { kill -0 "$desk" 2>/dev/null && [ "$(awk '{ print $3 }' "/proc/$desk/stat" 2>/dev/null)" != Z ] && echo no || echo yes; }
until_ "it has quit" yes gone
until_ "quit: no search" 0 alive searches
# killed: the session's input closes, and the search has a time of its own, as its command says
anew bt-killed --do 'settings bluetooth'
until_ "open again" 1 alive searches
until_ "with its devices" 1 shows "$(nr 16)" 'says <Made-up sleeper>'
read -r x y <<<"$(at set:omarchy.bluetooth)"
scroll_down
connect 16
until_ "pairing" 1 alive sessions
kill -9 "$desk"
wait "$desk" 2>/dev/null || true
desk=
until_ "killed: the session ends by itself" 0 alive sessions
say "killed: $(alive searches) search left, which ends by its own --timeout 30"
stop_searches

# ---- Appearance: two pictures, by press and by day and night
start appearance --do 'settings appearance'
quiet
shot appearance-day
press set:app.night=1
night_value() { row app.night | grep -o 'value [0-9]*' || true; }
chosen() { grep -c . <<<"$(system | grep -o '\[set:app.night=1 [0-9]*,[0-9]*\]')"; }
sleep 0.8
quiet
shot appearance-night
press set:app.night=0
sleep 0.8

# ---- the Control Centre's disc asks too
put wifi true
put current 1
start control
tiles() { grep "^control:" "$log" | tail -1; }
has() { tiles | grep -cF -- "$1" || true; }
spot() { tiles | grep -o "\[$1 [0-9]*,[0-9]*\]" | head -1 | sed 's/.* \([0-9]*\),\([0-9]*\)\]/\1 \2/'; }
open_it() {
  local x="" w=""
  for _ in $(seq 60); do
    read -r x w <<<"$(grep "^top:" "$log" | tail -1 | sed -n 's/.*\[control \([0-9]*\)+\([0-9]*\).*/\1 \2/p')"
    [ -n "${w:-}" ] && break
    sleep 0.1
  done
  click $((x + w / 2)) 15
  until_ "open" 1 has 'open true far 1.0 '
}
disc() {
  local x y
  read -r x y <<<"$(spot disc.wifi)"
  click "$x" "$y"
}
open_it
until_ "the tile" 1 has '{wifi on'
disc
asks "This computer would be offline"
quiet
shot control-offline
cancel
[ "$(value_of wifi)" = true ] || fail "the disc switched off though cancelled"
open_it
disc
asks "This computer would be offline"
agree
until_ "off by the disc, once agreed" false value_of wifi

# ---- Skylight's quick settings list both in the pane, by the settings' own rows
stop_searches
: >"$state/searches"
: >"$state/secret.input"
rm -f "$state/saved"
put wifi true
put current 1
for night in 0 1; do
  start "sky-lists-$night" --do 'look Skylight' --change "app.night=$night"
  piece() { grep "^dock:" "$log" | tail -1 | grep -o "{$1 [0-9]*,[0-9]*" | grep -o '[0-9]*,[0-9]*' | tr ',' ' '; }
  keyed() { [ -n "$(piece quick)" ] && echo 1 || echo 0; }
  tap() { # a spot of the pane
    local x y
    for _ in $(seq 40); do [ -n "$(spot "$1")" ] && break; sleep 0.1; done
    read -r x y <<<"$(spot "$1")"
    [ -n "${y:-}" ] || { fail "nothing called $1: $(tiles)"; return 0; }
    click "$x" "$y"
  }
  until_ "the bar's key" 1 keyed
  read -r x y <<<"$(piece quick)"
  click "$x" "$y"
  until_ "open over the bar" 1 has 'open true far 1.0 '
  searches=$(asked 'bluetoothctl --timeout 30 scan on')
  listed=$(lists)
  until_ "the Wi-Fi tile" 1 has '[more.wifi '
  [ "$(lists)" = "$listed" ] || fail "the networks were asked for before their list was open"
  tap more.wifi
  until_ "the networks in the pane" 1 has "($(net other 4) <"
  quiet
  shot "sky-wifi-$night"
  if [ "$night" = 0 ]; then
    n=$(tiles | grep -o '(wifi\.[^)]*)' | grep -n -F "$(net other 4)" | cut -d: -f1)
    tap "net.$((n - 1)).-1"
    # it leaves the only connection: asked first, and the list is back after the answer
    asks "This computer would be offline"
    agree
    until_ "the password's field" 1 has "($(net other 4)/secret "
    key 'Wr0ng-secret'
    quiet
    shot sky-wifi-password
    key -k Return
    until_ "the password by its input" Wr0ng-secret tail -1 "$state/secret.input"
    ! grep -q 'Wr0ng-secret' "$state/calls" "$log" || fail "the password is in the arguments or the log"
    until_ "the wrong one is said" 1 has '<Wrong password>'
  fi
  tap back
  until_ "back to the tiles" 1 has 'list <>'
  tap more.bluetooth
  until_ "the devices in the pane" 1 has '(bluetooth.devices='
  until_ "a search while the list is open" "$((searches + 1))" asked 'bluetoothctl --timeout 30 scan on'
  quiet
  shot "sky-bluetooth-$night"
  tap back
  until_ "the search stops with the list" 0 alive searches
done
! grep -h 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out"/*.log || fail "messages of the card"
! grep -m 3 -h 'views differ' "$out"/*.log || fail "a view shows a stale picture"
[ "$failed" = 0 ] && say ok
exit "$failed"
