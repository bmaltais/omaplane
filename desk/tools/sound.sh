#!/usr/bin/env bash
# The console with real sound, in one hidden session against a sound server of its own: PipeWire with a null
# output and input in a private runtime folder, and no sound device in sight, so the computer's sound cannot be
# reached. Four terminals on the plane play what a file says. Checked: a column for an app that sounds, none
# for one outside; its dial and mute key, both actions, a change made at the server, undo; the meter moves with
# sound and nothing is drawn in silence; the column goes with its app; the server restarted; no window moved.
# Pictures with 2, 4 and 6 columns by day and night go to OUT/montage.png.
#   tools/sound.sh [OUT]
# the parts and what they use are run by name
# shellcheck disable=SC2329
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

# ---- outside: a place of its own, with /dev/snd hidden and its own process ids, so nothing outlives it
if [ -z "${SOUND_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out sound)}")
  rm -rf "$out"
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  dir=$(mktemp -d /tmp/desk-sound.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  mkdir -p "$dir/config/wireplumber/wireplumber.conf.d" "$dir/run" "$dir/state" "$dir/home"
  chmod 700 "$dir/run"
  # no hardware: WirePlumber looks for none, and /dev/snd is hidden below besides
  printf 'wireplumber.profiles = { main = {\n  monitor.alsa = disabled\n  monitor.alsa-midi = disabled\n  monitor.bluez = disabled\n  monitor.bluez-midi = disabled\n  monitor.v4l2 = disabled\n  monitor.libcamera = disabled\n  support.reserve-device = disabled\n} }\n' \
    >"$dir/config/wireplumber/wireplumber.conf.d/no-devices.conf"
  start=$SECONDS
  status=0
  timeout 90 bwrap --dev-bind / / --tmpfs /dev/snd --unshare-pid --proc /proc --die-with-parent \
    env -u PULSE_RUNTIME_PATH -u PIPEWIRE_REMOTE -u PIPEWIRE_RUNTIME_DIR -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY \
    PULSE_SERVER="unix:$dir/run/pulse/native" SOUND_INSIDE="$dir" GIO_USE_VFS=local dbus-run-session -- "$here/tools/sound.sh" "$out" || status=$?
  echo "sound: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

dir=$SOUND_INSIDE
out=$1
private=(env "HOME=$dir/home" "XDG_RUNTIME_DIR=$dir/run" "PIPEWIRE_RUNTIME_DIR=$dir/run" "XDG_CONFIG_HOME=$dir/config" "XDG_STATE_HOME=$dir/state")

# ---- inside, first: the sound server
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  # what starts (again) the part that speaks to programs, and its devices
  cat >"$dir/pulse.sh" <<EOF
${private[*]} pipewire-pulse >>"$dir/pulse.log" 2>&1 &
echo \$! >"$dir/pulse.pid"
for _ in \$(seq 100); do pactl info >/dev/null 2>&1 && break; sleep 0.1; done
pactl load-module module-null-sink sink_name=test_out >/dev/null
pactl load-module module-null-sink media.class=Audio/Source/Virtual sink_name=test_mic >/dev/null
pactl set-default-sink test_out
pactl set-default-source test_mic
EOF
  "${private[@]}" pipewire >"$dir/pipewire.log" 2>&1 &
  "${private[@]}" wireplumber >"$dir/wireplumber.log" 2>&1 &
  timeout 15 bash "$dir/pulse.sh"
  # the headless session cuts off every sound system; this one, our own, is given back to it
  status=0
  timeout 75 tools/headless.sh env PULSE_SERVER="unix:$dir/run/pulse/native" "$here/tools/sound.sh" "$out" || status=$?
  [ "$status" = 0 ] || tail -20 "$dir/pulse.log"
  exit "$status"
fi

# ---- inside the hidden session
failed=0
say() { echo "sound: $*"; }
fail() { say "FAILED: $*"; failed=1; }
log=$out/desk.log
export HOME=$dir/home XDG_CONFIG_HOME=$dir/home/.config XDG_CACHE_HOME=$dir/cache XDG_DATA_HOME=$dir/data

# one second after another of a tone, and what plays it: the word in mode.N
python3 -c 'import math,struct,sys
# swelling and fading twice a second, so that a meter has something to move by
sys.stdout.buffer.write(b"".join(struct.pack("<h", int((3000 + 9000 * abs(math.sin(i * math.pi / 24000))) * math.sin(i * 2 * math.pi / 100))) for i in range(48000)) * 60)' >"$dir/tone.raw"
cat >"$dir/play.sh" <<EOF
while [ -e $dir/alive.\$1 ]; do
  case \$(cat $dir/mode.\$1) in
    tone) pacat --client-name=Tone\$1 --rate=48000 --channels=1 $dir/tone.raw & ;;
    quiet) pacat --client-name=Tone\$1 --channels=1 </dev/zero & ;;
    *) sleep 0.1; continue ;;
  esac
  echo \$! >$dir/pacat.\$1
  wait \$!
  sleep 0.1
done
EOF
for n in 1 2 3 4; do : >"$dir/alive.$n" && echo none >"$dir/mode.$n"; done
# what app N plays from now on: tone, quiet or none
play() {
  echo "$2" >"$dir/mode.$1"
  [ ! -s "$dir/pacat.$1" ] || kill "$(cat "$dir/pacat.$1")" 2>/dev/null || true
}

mkfifo "$dir/pointer.fifo"
"$out/pointer" <"$dir/pointer.fifo" &
pointer=$!
exec 3>"$dir/pointer.fifo"
# long names are cut to their column
names=(Browser Music "A very long editor name" Films)
args=(--stats --do 'sound.volume speakers 70' --do 'sound.mute microphone on')
wide=(34 34 34 118)
for n in 1 2 3 4; do args+=(--do "app.start foot -a '${names[n - 1]}' -o csd.preferred=none -W ${wide[n - 1]}x8 sh $dir/play.sh $n"); done
# three above the console; the fourth, a wide one, ends just left of it: there the console cannot grow far
for at in "1 -620 -330" "2 190 -330" "3 1000 -330" "4 -120 480"; do args+=(--do "app.move slab.$at"); done
build/desk "${args[@]}" >"$log" 2>&1 &
desk=$!
trap 'kill "$desk" "$pointer" 2>/dev/null || true; wait "$desk" 2>/dev/null || true; : ; rm -f "$dir"/alive.*' EXIT

point() { echo "$*" >&3; sleep 0.07; }
click() { point "to ${1%,*} ${1#*,}"; point down; point up; }
key() { wtype -s 120 -d 20 "$@"; }
frames() { grep -c '^frame' "$log" || true; }
last() { grep "^$1:" "$log" | tail -1; }
# what the console shows of the column named $1, and one value of it
column() { last sound | tr '|' '\n' | grep -F "[$1]" || true; }
shows() { column "$1" | sed -n "s/.* $2 \([^ ]*\).*/\1/p"; }
dial() { column "$1" | sed -n 's/.* at \([^ ]*\) at .*/\1/p'; }
mutekey() { column "$1" | sed -n 's/.* at [^ ]* at \([^ ]*\).*/\1/p'; }
columns() { last sound | grep -o '|' | wc -l; }
slabs() { last plane | grep -o 'slab\.[0-9]* [a-z]* at=-*[0-9]*,-*[0-9]*' | sed 's/ [a-z]* at=/ /' | tr '\n' ';'; }
# what the server has of program $1's stream: "volume mute"
server() {
  pactl list sink-inputs | awk -v n="\"$1\"" '/^Sink Input #/ { v = ""; m = "" } /^\tMute:/ { m = $2 } /^\tVolume:/ { match($0, /[0-9]+%/); v = substr($0, RSTART, RLENGTH - 1) } /application.name = / && $3 == n { print v " " m }'
}
speakers() { echo "$(pactl get-sink-volume test_out | grep -o '[0-9]*%' | head -1 | tr -d '%') $(pactl get-sink-mute test_out | awk '{ print $2 }')"; }
until_() { # what, wanted, command...
  local got=
  for _ in $(seq 50); do
    # one that fails (nothing there yet) is not yet what is wanted: under set -e it would end the script unsaid
    got=$("${@:3}") || true
    [ "$got" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: '$got', not '$2'"
}
# until no frame for 0.4 s
settle() {
  local a b
  for _ in $(seq 40); do
    a=$(frames)
    sleep 0.4
    b=$(frames)
    [ "$a" != "$b" ] || return 0
  done
  fail "never at rest: $(last state)"
}
# apps may be playing, so it is not waited for rest
picture() {
  sleep 0.6
  grim "$out/$1-day.png"
  key -k n
  sleep 0.6
  grim "$out/$1-night.png"
  key -k n
  sleep 0.4
}

until_ "the desk and its four apps" 4 sh -c "grep '^plane:' '$log' | tail -1 | grep -o ' running ' | wc -l"
until_ "the computer's two columns" 2 columns
until_ "sound.volume at the start" "70 no" speakers
until_ "sound.mute at the start" "yes" sh -c "pactl get-source-mute test_mic | awk '{ print \$2 }'"
pactl set-source-mute test_mic 0
until_ "a change at the server shows" false shows Microphone muted
before=$(slabs)
picture 2

# a program that is not on the plane gets no column
pacat --client-name=Outside --rate=48000 --channels=1 "$dir/tone.raw" &
outside=$!
until_ "the outside program sounds" "100 no" server Outside
sleep 0.5
[ "$(columns)" = 2 ] || fail "a program outside has a column: $(last sound)"
a=$(frames)
sleep 0.7
[ $(($(frames) - a)) -ge 8 ] || fail "the speakers' meter does not move: $(($(frames) - a)) frames"
[ "$(shows Speakers level)" -gt 20 ] || fail "the speakers' level: $(column Speakers)"
kill "$outside"

play 1 tone
until_ "a column for the app that sounds" 3 columns
until_ "named as on its bar" false shows Browser off
[[ "$(last sound)" == "sound: x 660 width 455 "* ]] || fail "the console does not grow to the left: $(last sound)"
# the meter moves with the sound, and rests in silence
a=$(frames)
sleep 0.7
[ $(($(frames) - a)) -ge 8 ] || fail "the meter does not move: $(($(frames) - a)) frames"
[ "$(shows Browser level)" -gt 20 ] || fail "the level: $(column Browser)"
play 1 quiet
until_ "silence" 0 shows Browser level
settle
a=$(frames)
sleep 1
[ "$(frames)" = "$a" ] || fail "$(($(frames) - a)) frames in a second of silence"
until_ "the silent program's stream" "100 no" server Tone1

# the dial by the wheel, the mute key by a click
d=$(dial Browser) m=$(mutekey Browser)
point "to ${d%,*} ${d#*,}"
for _ in 1 2 3 4 5; do point "wheel -1"; done
until_ "the dial turned" "95 no" server Tone1
until_ "and shows it" 95 shows Browser volume
click "$m"
until_ "the mute key" "95 yes" server Tone1
# one notch after another is one step
point "to 300 900"
key -k z
until_ "undo takes the mute back" "95 no" server Tone1
key -k z
until_ "undo takes the dial back" "100 no" server Tone1
key -M ctrl -M shift -k z -m shift -m ctrl
until_ "and does it again" "95 no" server Tone1
# both actions, from the menus of the dial and the key
point "to ${d%,*} ${d#*,}"
point rdown
point rup
until_ "the dial's menu" "1" sh -c "grep '^menu:' '$log' | tail -1 | grep -c 'open true kind desk.dial'"
key -k r
until_ "sound.volume from the dial's menu" "100 no" server Tone1
point "to ${m%,*} ${m#*,}"
point rdown
point rup
until_ "the key's menu" "1" sh -c "grep '^menu:' '$log' | tail -1 | grep -c 'open true kind desk.mute'"
key -k q
until_ "sound.mute from the key's menu" "100 yes" server Tone1
click "$(mutekey Browser)"
until_ "heard again" "100 no" server Tone1
# changes made elsewhere
pactl set-sink-input-volume "$(pactl list sink-inputs | awk '/^Sink Input #/ { id = substr($3, 2) } /application.name = "Tone1"/ { print id }')" 40%
until_ "a volume set at the server" 40 shows Browser volume
pactl set-sink-mute test_out 1
until_ "a mute set at the server" true shows Speakers muted
pactl set-sink-mute test_out 0

play 2 tone
until_ "a second app" 4 columns
play 1 tone
picture 4
[[ "$(last sound)" == "sound: x 660 width 600 "* ]] || fail "four columns are not where the desk was: $(last sound)"
play 3 tone
play 4 tone
until_ "four apps" 6 columns
picture 6
[[ "$(last sound)" == "sound: x 660 width 890 "* ]] || fail "the console did not grow away from the window on its left: $(last sound)"
[ "$(slabs)" = "$before" ] || fail "a window moved: $before -> $(slabs)"

# the server goes and comes back
for n in 1 2 3 4; do play "$n" none; done
kill "$(cat "$dir/pulse.pid")"
until_ "without a server: the two, off" 2 columns
until_ "off" true shows Speakers off
timeout 15 bash "$dir/pulse.sh"
until_ "back" false shows Speakers off
play 1 tone
until_ "and its app's column" 3 columns
until_ "and its meter again" 1 sh -c "sleep 0.3; grep '^sound:' '$log' | tail -8 | grep -c 'Browser\] [^|]* level [1-9]' | sed 's/^[1-9].*/1/'"

# a column goes with its app
rm "$dir/alive.1"
play 1 none
until_ "the column goes with its app" 2 columns
[ "$(slabs)" = "${before#slab.1 *;}" ] || fail "a window moved: $before -> $(slabs)"

# closed by its menu, it meters nothing (the desk's one connection stays, for the HUD's sound tab); opened again
connected() { pactl list clients | grep -c 'omaplane console' || true; }
metering() { pactl list source-outputs | grep -c 'application.name = "omaplane console"' || true; }
read -r x y <<<"$(last console | sed 's/.* frame \(-*[0-9]*\),\(-*[0-9]*\) .*/\1 \2/')"
[ "$(connected)" = 1 ] || fail "the console's connections: $(connected)"
point "to $x $y"
point rdown
point rup
until_ "the console's menu" 1 sh -c "grep '^menu:' '$log' | tail -1 | grep -c 'row Close'"
settle
row=$(last menu | sed 's/.*\[row Close \([0-9]*,[0-9]*\)\].*/\1/')
click "$row"
until_ "closed: nothing is metered" 0 metering
[ "$(connected)" = 1 ] || fail "closed, the desk's connection: $(connected)"
key -M ctrl z -m ctrl
until_ "opened again" 1 connected

# an app's own sounds (ambient.blood): none on the desk; stepped into, a stream and a column; "on the desk", there
# too, with a meter; muted at its column, no stream
rm -f "$dir"/alive.* && for n in 2 3 4; do play "$n" none; done
until_ "the terminals end" 0 sh -c "grep '^plane:' '$log' | tail -1 | grep -c ' slab\\.' || true"
kill "$desk" && wait "$desk" 2>/dev/null || true
OMAPLANE_SAMPLE=1 build/desk --stats --do 'thing.start sample' --do 'app.maximize sample.land' >"$log" 2>&1 &
desk=$!
own() { pactl list sink-inputs | grep -c 'application.name = "Sample land"' || true; }
sleep 4
until_ "stepped into, its app sounds" 1 own
until_ "in a column of its own" false shows 'Sample land' off
key -k Escape
until_ "out again, its stream is gone" 0 own
key /
key 'apps sound on the desk' -k Return
until_ "asked for, it sounds on the desk" 1 own
until_ "and its meter moves" 1 sh -c "sleep 0.3; grep '^sound:' '$log' | tail -8 | grep -c 'Sample land\] [^|]* level [1-9]' | sed 's/^[1-9].*/1/'"
click "$(mutekey 'Sample land')"
until_ "muted at its column, no stream" 0 own
click "$(mutekey 'Sample land')"
until_ "and back" 1 own
kill -0 "$desk" 2>/dev/null || fail "the desk ended: $(tail -5 "$log")"
! grep 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$log" || fail "messages of the card"

# two screens, and one of the two windows is hidden, so that it gets no frames while the console's meters run in the
# other: the desk still sleeps between two events (it once span at a whole core), and the one seen, where a cube turns,
# does not build all it shows anew for each picture (12 % of a core). It is some 3 %, of the processor's time and not
# the clock's; the limit is 8. The hidden one is the first, which hears what is of no window.
kill "$desk" && wait "$desk" 2>/dev/null || true
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
export SWAYSOCK
swaymsg -q create_output
build/desk --stats --change app.screens=1 --do 'thing.start cube' >"$log" 2>&1 &
desk=$!
of_window() { grep -c "^frame .* of window $1\$" "$log" || true; }
spent() { awk '{ print $14 + $15 }' "/proc/$desk/stat"; }
until_ "a window on each screen" 2 sh -c "grep -o '^frame .* of window [0-9]*' '$log' | sed 's/.* //' | sort -u | wc -l"
pacat --client-name=Outside --rate=48000 --channels=1 "$dir/tone.raw" &
outside=$!
until_ "the console is metered" 1 sh -c "pactl list source-outputs | grep -c 'application.name = \"omaplane console\"'"
hidden=$(swaymsg -t get_tree | python3 -c 'import json, sys
def windows(n):
    return [n["id"]] * (n.get("app_id") == "omaplane") + [w for c in n["nodes"] + n["floating_nodes"] for w in windows(c)]
print(windows(json.load(sys.stdin))[0])')
swaymsg -q "[con_id=$hidden] fullscreen disable, move container to workspace 9"
sleep 1.5
read -r a b c <<<"$(spent) $(of_window 2) $(of_window 3)"
sleep 2
ticks=$(($(spent) - a)) b=$(($(of_window 2) - b)) c=$(($(of_window 3) - c))
[ "$b" = 0 ] && [ "$c" -ge 20 ] || fail "not the first window hidden and the other drawn: $b and $c pictures"
[ "$ticks" -lt $(($(getconf CLK_TCK) * 2 * 8 / 100)) ] || fail "with a hidden window the desk spends $((ticks * 50 / $(getconf CLK_TCK))) % of a core"
say "with a hidden window: $((ticks * 50 / $(getconf CLK_TCK))) % of a core"
kill "$outside"
magick montage -label '%t' -tile 2x -geometry 960x540+4+4 "$out"/{2,4,6}-{day,night}.png "$out/montage.png"
[ "$failed" = 0 ] && say ok
exit "$failed"
