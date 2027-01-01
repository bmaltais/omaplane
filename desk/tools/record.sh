#!/usr/bin/env bash
# Recording the screen, in one hidden session with a sound server of its own (as tools/sound.sh: PipeWire with a
# null output in a private runtime folder, no sound device in sight) and a home of its own: the person's videos,
# settings and sound cannot be reached. Checked by ffprobe: size, length against the clock, rate, that the
# pictures move, the dot not in the film, nothing drawn while the desk is still, sound in step with what is
# seen, a second film beside the first, ffmpeg killed or hung, ffmpeg missing, a full disk, the desk closed (also
# behind a stuck sound server); without the card's encoder and a sound server at an odd size that then changes;
# recording the second of two screens, which then goes. From here (`record.here`): a film of 1080p from an odd
# window size stands still but for the app while the view flies, without the HUD or the dock; one of 4K; one goes
# on after its screen is gone, showing what a screen with its camera shows. One asked for at the start has the
# window's size, one stopped before its first picture leaves no file. Films and pictures go to OUT. `minute` instead records a minute at 1080p and says the time of a picture with and without.
#   tools/record.sh [OUT] [minute|stall]
# the parts and what they use are run by name
# shellcheck disable=SC2329
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

# ---- outside: a place of its own, /dev/snd hidden, a very small disk, its own process ids
if [ -z "${RECORD_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out record)}")
  rm -rf "$out"
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  dir=$(mktemp -d /tmp/desk-record.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  mkdir -p "$dir/config/wireplumber/wireplumber.conf.d" "$dir/run" "$dir/state" "$dir/home" "$dir/small"
  chmod 700 "$dir/run"
  printf 'wireplumber.profiles = { main = {\n  monitor.alsa = disabled\n  monitor.alsa-midi = disabled\n  monitor.bluez = disabled\n  monitor.bluez-midi = disabled\n  monitor.v4l2 = disabled\n  monitor.libcamera = disabled\n  support.reserve-device = disabled\n} }\n' \
    >"$dir/config/wireplumber/wireplumber.conf.d/no-devices.conf"
  start=$SECONDS
  status=0
  timeout 260 bwrap --dev-bind / / --tmpfs /dev/snd --size 40000 --tmpfs "$dir/small" --unshare-pid --proc /proc --die-with-parent \
    env -u PULSE_RUNTIME_PATH -u PIPEWIRE_REMOTE -u PIPEWIRE_RUNTIME_DIR -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY \
    PULSE_SERVER="unix:$dir/run/pulse/native" RECORD_INSIDE="$dir" GIO_USE_VFS=local dbus-run-session -- "$here/tools/record.sh" "$out" "${2:-}" || status=$?
  echo "record: in $((SECONDS - start)) s, films in $out"
  exit "$status"
fi

dir=$RECORD_INSIDE
out=$1
private=(env "HOME=$dir/home" "XDG_RUNTIME_DIR=$dir/run" "PIPEWIRE_RUNTIME_DIR=$dir/run" "XDG_CONFIG_HOME=$dir/config" "XDG_STATE_HOME=$dir/state")

# ---- inside, first: the sound server
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  "${private[@]}" pipewire >"$dir/pipewire.log" 2>&1 &
  "${private[@]}" wireplumber >"$dir/wireplumber.log" 2>&1 &
  "${private[@]}" pipewire-pulse >"$dir/pulse.log" 2>&1 &
  for _ in $(seq 100); do timeout 2 pactl info >/dev/null 2>&1 && break; sleep 0.1; done
  for _ in $(seq 50); do timeout 2 pactl load-module module-null-sink sink_name=test_out >/dev/null 2>&1 && break; sleep 0.1; done
  for _ in $(seq 50); do timeout 2 pactl set-default-sink test_out >/dev/null 2>&1 && break; sleep 0.1; done
  status=0
  timeout 240 tools/headless.sh env PULSE_SERVER="unix:$dir/run/pulse/native" "$here/tools/record.sh" "$out" "${2:-}" || status=$?
  exit "$status"
fi

# ---- inside the hidden session
failed=0
say() { echo "record: $*"; }
fail() { say "FAILED: $*"; failed=1; }
log=$out/desk.log
export HOME=$dir/home XDG_CONFIG_HOME=$dir/home/.config XDG_CACHE_HOME=$dir/cache XDG_DATA_HOME=$dir/data

# what a terminal runs: a clock of figures while $dir/move is there; at $dir/flash its whole window turns white
# and a tone starts, on a stream that has been playing silence
cat >"$dir/app.py" <<'PY'
import os, subprocess, sys, time, math, struct, select
d = sys.argv[1]
p = subprocess.Popen(["pacat", "--latency-msec=10", "--rate=48000", "--channels=1"], stdin=subprocess.PIPE)
quiet = bytes(960)
tone = b"".join(struct.pack("<h", int(12000 * math.sin(i * 2 * math.pi / 48))) for i in range(480))
n, on, due = 0, False, time.monotonic()
while True:
    if not on and os.path.exists(d + "/flash"):
        on = True
        sys.stdout.write("\033[H\033[107m" + (" " * 90 + "\r\n") * 23 + "\033[0m")
        sys.stdout.flush()
    p.stdin.write(tone if on else quiet)
    p.stdin.flush()
    if on and not os.path.exists(d + "/flash"):
        on = False
        sys.stdout.write("\033[2J\033[H")
        sys.stdout.flush()
    n += 1
    if os.path.exists(d + "/move") and n % 5 == 0:
        sys.stdout.write("%d %s\r\n" % (n, "#" * (n // 5 % 60)))
        sys.stdout.flush()
    due += 0.01
    time.sleep(max(0, due - time.monotonic()))
PY

mkfifo "$dir/pointer.fifo"
"$out/pointer" <"$dir/pointer.fifo" &
pointer=$!
exec 3>"$dir/pointer.fifo"
desk=
trap 'kill $desk "$pointer" 2>/dev/null || true' EXIT

point() { echo "$*" >&3; sleep 0.07; }
record_key() { wtype -s 60 -M alt -M shift -k r -m shift -m alt; }
frames() { grep -c '^frame' "$log" || true; }
now() { date +%s.%N; }
# waits up to 8 s for the log to hold $2 lines of the kind $1
wait_for() {
  for _ in $(seq 160); do
    [ "$(grep -c "$1" "$log" || true)" -ge "$2" ] && return 0
    sleep 0.05
  done
  fail "no $2 lines '$1': $(tail -3 "$log")"
  return 1
}
# until no picture for 0.6 s
settle() {
  local a b
  for _ in $(seq 20); do
    a=$(frames)
    sleep 0.6
    b=$(frames)
    [ "$a" != "$b" ] || return 0
  done
  fail "never at rest: $(tail -3 "$log" | cut -c1-200)"
}
wrap=()
start_desk() { # the program's arguments
  # (each line's time beside it, for `stall`)
  ${wrap[@]+"${wrap[@]}"} build/desk --stats "$@" > >(tee "$log" | python3 -uc 'import sys, time
for l in sys.stdin: print("%.4f" % time.time(), l[:40].rstrip(), flush=True)' >"$dir/times") 2>&1 &
  desk=$!
  wait_for '^frame' 1
  sleep 1.5
}
starts=0
end_desk() {
  starts=$((starts + 1))
  cp "$log" "$out/desk.$starts.log"
  kill "$desk" 2>/dev/null || true
  wait "$desk" 2>/dev/null || true
}
# the film's file of the last start
film() { grep '^recording: ' "$log" | tail -1 | awk '{ print $2 }'; }
probe() { ffprobe -v error -select_streams "$1" -show_entries "$2" -of csv=p=0 "$3" | head -1 | tr -d ','; }
shot() { ffmpeg -nostdin -loglevel error -y -ss "$2" -i "$1" -frames:v 1 "$3"; }
colour() { magick "$1" -format "%[fx:int(255*p{$2,$3}.r)] %[fx:int(255*p{$2,$3}.g)] %[fx:int(255*p{$2,$3}.b)]" info:; }
red() { read -r r g b <<<"$1" && [ "$r" -gt 190 ] && [ "$g" -lt 100 ] && [ "$b" -lt 100 ]; }
# whether an ffmpeg of this session still runs: other checks and the person have theirs
ours_left() {
  local p
  for p in $(pgrep -x ffmpeg -r R,S,D,T || true); do
    ! { grep -qzxF "XDG_RUNTIME_DIR=$OMAPLANE_HEADLESS" "/proc/$p/environ"; } 2>/dev/null || return 0
  done
  return 1
}
# the question a quit asks when app windows are open, answered so that they end too (its left key); a close that
# is timed starts then. No question: until the desk is gone.
close_them() {
  local _ last
  for _ in $(seq 100); do
    kill -0 "$desk" 2>/dev/null || return 0
    last=$(grep '^front:' "$log" | tail -1 || true)
    if [[ "$last" == *'shown true'*'asks [Quit omaplane?]'* ]]; then
      wtype -s 100 -k Left -k Return
      t0=$(now)
      return 0
    fi
    sleep 0.1
  done
}
# the colours of two pictures at a point, no channel more than 5 apart
alike() {
  awk -v a="$(colour "$1" "$3" "$4")" -v b="$(colour "$2" "$3" "$4")" \
    'BEGIN { split(a, p); split(b, q); for (i = 1; i <= 3; i++) if (p[i] - q[i] > 5 || q[i] - p[i] > 5) exit 1 }'
}
# the mean difference of two pictures, of 1
apart() { magick compare -metric MAE "$1" "$2" null: 2>&1 | sed 's/.*(\(.*\)).*/\1/' || true; }
last_shot() { ffmpeg -nostdin -loglevel error -y -sseof -0.4 -i "$1" -update 1 -frames:v 1 "$2"; }
# the film can be read to its end and holds at least $2 s
readable() {
  local s
  s=$(ffprobe -v error -select_streams v -show_entries packet=pts_time -of csv=p=0 "$1" | sort -n | awk 'NR == 1 { a = $1 } { b = $1 } END { printf "%.1f", b - a }')
  awk -v a="$s" -v b="$2" 'BEGIN { exit !(a >= b) }' || fail "only $s s of $1 can be read"
}

term=(--do "app.start foot -o csd.preferred=none -W 90x24 python3 $dir/app.py $dir")

if [ "${2:-}" = minute ]; then
  start_desk --times "${term[@]}"
  touch "$dir/move"
  sleep 12
  cp "$log" "$out/without.log"
  marked=$(wc -l <"$log")
  record_key
  wait_for '^recording: ' 1
  sleep 60
  record_key
  wait_for '^record: Recorded' 1
  tail -n +"$marked" "$log" >"$out/with.log"
  for part in without with; do
    grep -o '^app frame: processor [0-9]* us, card [0-9]*' "$out/$part.log" | awk '{ print $4 }' | sort -n | awk -v p="$part" '{ a[NR] = $1 } END { printf "record: %s recording, processor time of a picture: median %d us, 95th %d us, %d pictures\n", p, a[int(NR * 0.5)], a[int(NR * 0.95)], NR }'
    grep -o '^app frame: processor [0-9]* us, card [0-9]*' "$out/$part.log" | awk '{ print $7 }' | sort -n | awk -v p="$part" '{ a[NR] = $1 } END { printf "record: %s recording, card time of a picture: median %d us, 95th %d us\n", p, a[int(NR * 0.5)], a[int(NR * 0.95)] }'
  done
  grep '^record: ' "$log"
  f=$(film)
  cp "$f" "$out/minute.mp4"
  say "$(ffprobe -v error -count_packets -show_entries stream=codec_name,width,height,nb_read_packets:format=duration,size -of csv=p=0 "$f" | tr '\n' ' ')"
  end_desk
  exit "$failed"
fi

# the longest the screen stood still around the start of a film, three films: `stall` alone
if [ "${2:-}" = stall ]; then
  SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1) swaymsg -q output HEADLESS-1 resolution "${RECORD_SIZE:-1920x1080}"
  start_desk "${term[@]}"
  touch "$dir/move"
  sleep 4
  for k in 1 2 3; do
    a=$(now)
    record_key
    wait_for '^recording: ' "$k"
    b=$(now)
    sleep 3
    awk -v a="$a" -v b="$b" '$2 == "frame" && $1 > a - 1.5 { if (p && $1 - p > m[$1 < a ? 1 : p < b + 1 ? 2 : 3]) { m[$1 < a ? 1 : p < b + 1 ? 2 : 3] = $1 - p; at = $1 < b + 1 && $1 > a ? p - a : at } p = $1 }
      END { printf "record: longest still before %d ms, while it starts (%.1f s) %d ms, %.2f s after the key; in the film %d ms\n", m[1] * 1000, b - a, m[2] * 1000, at, m[3] * 1000 }' "$dir/times"
    record_key
    wait_for '^record: Recorded' "$k"
    sleep 2
  done
  cp "$dir/times" "$out/times"
  end_desk
  exit "$failed"
fi

start_desk "${term[@]}"
record_key
t0=
wait_for '^recording: ' 1 && t0=$(now)
dot=$(grep '^recording: ' "$log" | sed -n 's/.* dot \([0-9,]*\).*/\1/p')
dx=${dot%,*} dy=${dot#*,}
grep -q '^recording: .*without sound' "$log" && fail "no sound: $(tail -3 "$log")"
touch "$dir/move"
sleep 1
# the terminal is given the keys by a click, then typed into
point "to 1200 560"
point down
point up
wtype -s 100 -d 30 'typed while recording'
point "to 700 500"
sleep 0.5
grim "$out/screen.png"
red "$(colour "$out/screen.png" "$dx" "$dy")" || fail "no dot on the screen at $dot: $(colour "$out/screen.png" "$dx" "$dy")"
rm "$dir/move"
settle
a=$(frames)
sleep 2
[ $(($(frames) - a)) -le 1 ] || fail "$(($(frames) - a)) pictures drawn in 2 s of a still desk"
touch "$dir/flash"
sleep 1
rm "$dir/flash"
sleep 1
t1=$(now)
point "to $dx $dy"
point down
point up
wait_for '^record: Recorded' 1 || true
first=$(film)
cp "$first" "$out/first.mp4"
[[ "$first" == "$HOME"/Videos/omaplane-*.mp4 ]] || fail "not in the videos folder: $first"
[ "$(probe v stream=width,height "$first")" = 19201080 ] || fail "size $(probe v stream=width,height "$first")"
[ "$(probe v stream=codec_name,pix_fmt "$first")" = h264yuv420p ] || fail "kind $(probe v stream=codec_name,pix_fmt "$first")"
[ "$(probe a stream=codec_name "$first")" = aac ] || fail "no sound stream"
length=$(probe v stream=duration "$first")
clock=$(awk -v a="$t1" -v b="$t0" 'BEGIN { printf "%.3f", a - b }')
awk -v a="$length" -v b="$clock" 'BEGIN { d = a - b; exit !(d < 0.2 && d > -0.2) }' || fail "length $length s, by the clock $clock s"
say "length $length s, by the clock $clock s"
sound=$(probe a stream=duration "$first")
awk -v a="$sound" -v b="$length" 'BEGIN { d = a - b; exit !(d < 0.25 && d > -0.25) }' || fail "the sound is $sound s, the pictures $length s"
ffprobe -v error -select_streams v -show_entries packet=pts_time -of csv=p=0 "$first" | sort -n >"$out/times"
rate=$(awk 'NR == 1 { a = $1 } { b = $1; n++ } END { printf "%.1f", (n - 1) / (b - a) }' "$out/times")
# the most pictures in any one second
most=$(awk '{ t[NR] = $1 + 0; while (t[NR] - t[from + 1] >= 1) from++; if (NR - from > most) most = NR - from } END { print most }' "$out/times")
[ "$most" -le 63 ] || fail "$most pictures in one second"
say "$rate pictures a second on the whole, $most in the fullest second"
shot "$first" 0.6 "$out/a.png"
shot "$first" 1.6 "$out/b.png"
[ "$(magick compare -metric AE "$out/a.png" "$out/b.png" null: 2>&1 | awk '{ print int($1) }')" -gt 500 ] || fail "the pictures do not move"
red "$(colour "$out/a.png" "$dx" "$dy")" && fail "the dot is in the film"
# in step: the first white picture against the first loud sound
white=$(ffmpeg -nostdin -loglevel error -i "$first" -vf "fps=200,crop=200:100:1100:550,format=gray,scale=1:1" -f rawvideo - | python3 -c 'import sys
d = sys.stdin.buffer.read()
base = d[len(d) // 3]
print(next((i / 200 for i in range(len(d) // 3, len(d)) if d[i] > base + 80), -1))')
loud=$(ffmpeg -nostdin -loglevel error -i "$first" -map 0:a -af aresample=async=1:first_pts=0 -ac 1 -ar 8000 -f s16le - | python3 -c 'import sys, array
d = array.array("h", sys.stdin.buffer.read())
print(next((i / 8000 for i in range(len(d)) if abs(d[i]) > 3000), -1))')
say "white at $white s, tone at $loud s"
awk -v a="$white" -v b="$loud" 'BEGIN { d = a - b; exit !(a > 0 && b > 0 && d < 0.06 && d > -0.06) }' || fail "sound and picture are not in step"

# a second film, beside the first; ffmpeg killed in it
record_key
wait_for '^recording: ' 2
second=$(film)
[ "$second" != "$first" ] && [ -s "$first" ] || fail "the first film was written over"
touch "$dir/move"
sleep 4.5
# (the shell that runs it is the desk's child)
kill -9 "$(pgrep -P "$(pgrep -P "$desk" -x sh)" -x ffmpeg)"
wait_for '^record: Recording ended\|^record: Not recorded' 1
say "killed: $(grep '^record: Recording ended\|^record: Not recorded' "$log" | tail -1)"
kill -0 "$desk" 2>/dev/null || fail "the desk ended with ffmpeg"
rm "$dir/move"
# in fragments: what was written before the end can be played
left=$(ffprobe -v error -select_streams v -show_entries packet=pts_time -of csv=p=0 "$second" | sort -n | awk 'NR == 1 { a = $1 } { b = $1 } END { printf "%.1f", b - a }')
awk -v a="$left" 'BEGIN { exit !(a >= 1.5) }' || fail "only $left s of the killed film can be read"
say "readable after ffmpeg was killed 4.5 s in: $left s"
# one that hangs (stopped here): noticed, killed, said, the dot gone
record_key
wait_for '^recording: ' 3
hung=$(film)
sleep 3
kill -STOP "$(pgrep -P "$(pgrep -P "$desk" -x sh)" -x ffmpeg)"
since=$SECONDS
wait_for '^record: Recording ended, ffmpeg hung' 1 && say "ffmpeg hung: noticed within $((SECONDS - since)) s"
kill -0 "$desk" 2>/dev/null || fail "the desk ended with a hung ffmpeg"
sleep 0.5
grim "$out/hung.png"
red "$(colour "$out/hung.png" "$dx" "$dy")" && fail "the dot stays after the film ended by itself"
readable "$hung" 1.5
# the desk closed (from its search, after a click on bare ground) while it records: the film is whole
record_key
wait_for '^recording: ' 4
third=$(film)
sleep 1.5
point "to 250 850"
point down
point up
wtype -s 200 -d 30 '/quit the desk' -s 300 -k Return
close_them
wait_for '^record: Recording ended, omaplane closed' 1 && say "desk quit while recording: $(probe v stream=duration "$third") s"
end_desk
awk -v a="$(probe v stream=duration "$third")" 'BEGIN { exit !(a >= 1) }' || fail "after the desk's end the film is short"
# the desk killed: ffmpeg finishes by itself
wrap=()
start_desk
record_key
wait_for '^recording: ' 1
fourth=$(film)
sleep 3
kill -9 "$desk"
wait "$desk" 2>/dev/null || true
sleep 2
left=$(probe v stream=duration "$fourth")
awk -v a="$left" 'BEGIN { exit !(a >= 1.5) }' || fail "after the desk was killed the film has $left s"
ours_left && fail "ffmpeg is left running"
say "desk killed while recording: $left s can be played"

# no ffmpeg
mkdir -p "$dir/bin"
for p in env sh timeout; do ln -sf "$(command -v "$p")" "$dir/bin/$p"; done
wrap=(env "PATH=$dir/bin")
start_desk
record_key
wait_for '^record: Not record' 1 && say "no ffmpeg: $(grep '^record: Not record' "$log")"
kill -0 "$desk" 2>/dev/null || fail "the desk ended without ffmpeg"
end_desk
# a disk with no room
wrap=(env "HOME=$dir/small")
start_desk "${term[@]}"
touch "$dir/move"
record_key
wait_for '^record: Recording ended\|^record: Not record' 1 && say "full disk: $(grep '^record: R\|^record: N' "$log" | tail -1)"
rm "$dir/move"
kill -0 "$desk" 2>/dev/null || fail "the desk ended on a full disk"
end_desk

# a sound server that hangs, then the desk closed by the compositor: not held up, the film playable
SWAYSOCK=$(find "$OMAPLANE_HEADLESS" -maxdepth 1 -type s -name 'sway-ipc.*' | head -1)
[ -n "$SWAYSOCK" ] || { say "FAILED: no hidden sway to talk to"; exit 1; }
export SWAYSOCK
# (our own: inside there is no other)
pulse=$(pgrep -x pipewire-pulse)
wrap=()
start_desk
record_key
wait_for '^recording: ' 1
# stopped and asked for again while that one is being closed: the press is not lost
record_key
record_key
wait_for '^recording: ' 2
stuck=$(film)
sleep 3
kill -STOP "$pulse"
sleep 1
t0=$(now)
swaymsg -q '[app_id="omaplane"] kill'
# a host left by a desk before may have apps: then the desk asks
close_them
for _ in $(seq 200); do
  kill -0 "$desk" 2>/dev/null || break
  sleep 0.05
done
took=$(awk -v a="$(now)" -v b="$t0" 'BEGIN { printf "%.1f", a - b }')
kill -CONT "$pulse"
awk -v a="$took" 'BEGIN { exit !(a < 5.5) }' || fail "closing took $took s behind a stuck sound server"
say "closed behind a stuck sound server in $took s"
end_desk
ours_left && fail "ffmpeg is left running"
readable "$stuck" 1

# no encoder on the card (an ffmpeg that refuses it) and no sound server, at an odd size that then changes
mkdir -p "$dir/nonv"
printf '#!/bin/sh\ncase "$*" in *h264_nvenc*) exit 1 ;; esac\nexec %s "$@"\n' "$(command -v ffmpeg)" >"$dir/nonv/ffmpeg"
chmod +x "$dir/nonv/ffmpeg"
swaymsg -q output HEADLESS-1 resolution 1279x719
wrap=(env "PATH=$dir/nonv:$PATH" "PULSE_SERVER=unix:$dir/none")
# (asked at the desk's start, before the window has its size, which the film is to have)
start_desk --do "app.start foot -o csd.preferred=none -o colors.background=c86432 -W 60x12" --do record
wait_for '^recording: .*without sound' 1
small=$(film)
sleep 1
grim "$out/odd.png"
read -r x y <<<"$(grep '^apps:' "$log" | tail -1 | grep -o 'seen -*[0-9]*[.0-9]*,-*[0-9]*' | head -1 | sed 's/seen //;s/\.[0-9]*//;s/,/ /')"
sleep 0.5
swaymsg -q output HEADLESS-1 resolution 1100x700
wait_for '^record: Recording ended, the window changed its size.*(without sound)' 1
[ "$(probe v stream=width,height "$small")" = 1278718 ] || fail "odd size: $(probe v stream=width,height "$small")"
[ "$(probe v stream=codec_name,color_space "$small")" = h264bt709 ] || fail "not by libx264: $(probe v stream=codec_name,color_space "$small")"
last_shot "$small" "$out/odd-film.png"
for at in "$((x + 200)) $((y + 100))" "20 690" "640 360"; do
  # shellcheck disable=SC2086
  alike "$out/odd.png" "$out/odd-film.png" $at || fail "colours at $at: $(colour "$out/odd.png" $at) on the screen, $(colour "$out/odd-film.png" $at) in the film"
done
say "odd size, libx264, no sound server: $(probe v stream=duration "$small") s, resized"
end_desk
wrap=()

# from here, at 1080p from a window of 1279x719: the camera stays while the view flies and the app is typed into
# (the plane as it starts: the terminals earlier parts left are ended, and the desk gets a state folder of its own)
fresh() {
  tools/end-shells.sh
  wrap=(env "XDG_STATE_HOME=$OMAPLANE_HEADLESS/state-$starts")
}
# the pointer to a place of a screen of 1279x719: the tool speaks in 1920x1080
odd_to() { point "to $(($1 * 1920 / 1279)) $(($2 * 1080 / 719))"; }
swaymsg -q output HEADLESS-1 resolution 1279x719
fresh
start_desk --change app.record_size=1 "${term[@]}"
sleep 1
# where the app's window is, as the film's camera will have it
read -r ax ay bx2 by2 <<<"$(grep '^apps:' "$log" | tail -1 | sed 's/.* seen //' | python3 -c 'import re, sys
n = [float(v) for v in re.findall(r"-?[0-9.]+", sys.stdin.readline())][:8]
print(int(min(n[0::2])), int(min(n[1::2])), int(max(n[0::2])), int(max(n[1::2])))')"
grim "$out/here-before.png"
# the pointer is over the dock, where the film has none, so that in the film it shows only over the app
odd_to 640 690
wtype -s 100 "/record from here" -s 300 -k Return
wait_for '^recording: ' 1
t0=$(now)
here_film=$(film)
dot=$(grep '^recording: ' "$log" | sed -n 's/.* dot \([0-9,]*\).*/\1/p')
sleep 1
# the view flies off and turns; the app is given the keys by a click and typed into
wtype e -s 100 e -s 100 e -s 600
read -r x y <<<"$(grep '^apps:' "$log" | tail -1 | grep -o 'seen -*[0-9]*[.0-9]*,-*[0-9]*' | head -1 | sed 's/seen //;s/\.[0-9]*//g;s/,/ /')"
odd_to $((x + 120)) $((y + 80))
point down
point up
wtype -s 100 -d 30 'typed from here'
touch "$dir/move"
sleep 1
rm "$dir/move"
sleep 0.5
grim "$out/here-after.png"
took=$(awk -v a="$(now)" -v b="$t0" 'BEGIN { printf "%.3f", a - b }')
odd_to "${dot%,*}" "${dot#*,}"
point down
point up
wait_for '^record: Recorded' 1
[ "$(probe v stream=width,height "$here_film")" = 19201080 ] || fail "from here, size $(probe v stream=width,height "$here_film")"
length=$(probe v stream=duration "$here_film")
awk -v a="$length" -v b="$took" 'BEGIN { d = a - b; exit !(d < 0.3 && d > -0.3) }' || fail "from here, length $length s, by the clock $took s"
shot "$here_film" 0.5 "$out/here-a.png"
last_shot "$here_film" "$out/here-z.png"
magick "$out/here-z.png" -write "$out/camera.png" null:
# what changed between its first and last pictures: only inside the app, which is right of the middle
# (without single specks of the packing)
box=$(magick "$out/here-a.png" "$out/here-z.png" -compose difference -composite -colorspace gray -threshold 6% -morphology Open Square:1 -format '%@' info:)
IFS='x+' read -r bw bh bx by <<<"$box"
# (the film is 1920/1279 of the window)
{ [ "$bw" -gt 20 ] && [ "$bx" -ge $((ax * 1920 / 1279 - 12)) ] && [ "$by" -ge $((ay * 1920 / 1279 - 12)) ] \
  && [ $((bx + bw)) -le $((bx2 * 1920 / 1279 + 12)) ] && [ $((by + bh)) -le $((by2 * 1920 / 1279 + 12)) ]; } \
  || fail "from here, the film changed in $box, the app is at $ax,$ay to $bx2,$by2 of the window"
moved=$(apart "$out/here-before.png" "$out/here-after.png")
awk -v a="$moved" 'BEGIN { exit !(a > 0.01) }' || fail "the view did not move: $moved"
# neither the clock's tab at the top nor the dock at the bottom: the film is bare there, the screen is not
for at in "640 8" "640 690"; do
  read -r px py <<<"$at"
  awk -v a="$(colour "$out/here-a.png" $((px * 3 / 2)) $((py * 3 / 2)))" -v b="$(colour "$out/here-a.png" $((px * 3 / 2 + 300)) $((py * 3 / 2)))" \
    'BEGIN { split(a, p); split(b, q); for (i = 1; i <= 3; i++) if (p[i] - q[i] > 6 || q[i] - p[i] > 6) exit 1 }' || fail "from here, something of the HUD at $at"
done
say "from here: 1080p from 1279x719, $length s, changed only in $box"
end_desk
swaymsg -q output HEADLESS-1 resolution 1920x1080

# 4K from here, stopped by the key
fresh
start_desk --change app.record_size=2 --do record.here "${term[@]}"
wait_for '^recording: ' 1
four=$(film)
touch "$dir/move"
sleep 2
rm "$dir/move"
record_key
wait_for '^record: Recorded' 1
[ "$(probe v stream=width,height "$four")" = 38402160 ] || fail "4K size $(probe v stream=width,height "$four")"
readable "$four" 1
say "from here: 4K, $(probe v stream=duration "$four") s; $(grep 'pictures written' "$log" | tail -1)"
# the key twice at once: stopped before its first picture, which leaves no file
films=$(find "$HOME/Videos" -name '*.mp4' | wc -l)
wtype -s 60 -M alt -M shift -k r -k r -m shift -m alt
wait_for '^record: Not recorded: it was stopped before its first picture' 1
[ "$(find "$HOME/Videos" -name '*.mp4' | wc -l)" = "$films" ] || fail "a film without a picture left a file"
end_desk

# two screens: the second one is filmed, its dot only there, and then it goes
swaymsg -q create_output
start_desk --screens all "${term[@]}"
sleep 1
swaymsg -q focus output HEADLESS-2
sleep 0.3
wtype -M ctrl -k Escape -m ctrl
sleep 0.3
wtype e
sleep 1
record_key
wait_for '^recording: ' 1
two=$(film)
dot=$(grep '^recording: ' "$log" | sed -n 's/.* dot \([0-9,]*\).*/\1/p')
sleep 1.5
grim -o HEADLESS-1 "$out/screen1.png"
grim -o HEADLESS-2 "$out/screen2.png"
red "$(colour "$out/screen2.png" "${dot%,*}" "${dot#*,}")" || fail "no dot on the filmed screen"
red "$(colour "$out/screen1.png" "${dot%,*}" "${dot#*,}")" && fail "a dot on the other screen"
swaymsg -q output HEADLESS-2 disable
wait_for '^record: Recording ended, its window is gone' 1
kill -0 "$desk" 2>/dev/null || fail "the desk ended with a screen"
last_shot "$two" "$out/screen2-film.png"
awk -v a="$(apart "$out/screen2-film.png" "$out/screen2.png")" -v b="$(apart "$out/screen2-film.png" "$out/screen1.png")" \
  'BEGIN { exit !(a < 0.02 && b > 2 * a) }' || fail "the film is not of the second screen"
say "second of two screens filmed, then unplugged"
end_desk

# from here on the second screen, which then goes: the film goes on, its dot on the screen that is left. The
# first screen's camera is the film's: through a new picture of the app, and the app minimised and brought back
# on the second, the film ends as the first shows
swaymsg -q output HEADLESS-2 enable
fresh
start_desk --screens all --change app.record_size=1 --change app.reduced=1 "${term[@]}"
sleep 1
swaymsg -q focus output HEADLESS-2
sleep 0.3
wtype -s 100 "/record from here" -s 300 -k Return
wait_for '^recording: ' 1
on=$(film)
dot=$(grep '^recording: ' "$log" | sed -n 's/.* dot \([0-9,]*\).*/\1/p')
read -r x y <<<"$(grep '^[0-9]*\.apps:' "$log" | tail -1 | grep -o 'seen -*[0-9]*[.0-9]*,-*[0-9]*' | head -1 | sed 's/seen //;s/\.[0-9]*//g;s/,/ /')"
# (the two screens side by side are the pointer's range)
point "to $(((1920 + x + 120) / 2)) $((y + 80))"
point down
point up
touch "$dir/move"
sleep 0.7
rm "$dir/move"
wtype -s 100 -M alt -k p -m alt -s 700
wtype -s 100 -M ctrl -k Escape -m ctrl -s 200 "/bring back" -s 300 -k Return -s 1000
grim -o HEADLESS-1 "$out/beside.png"
swaymsg -q output HEADLESS-2 disable
sleep 1.5
grep -q '^record: Record' "$log" && fail "from here, ended with its screen: $(grep '^record: Record' "$log" | tail -1)"
# (sway has moved the gone screen's empty workspace here: back to the window that is left)
swaymsg -q '[app_id="omaplane"] focus'
sleep 0.5
grim "$out/left.png"
red "$(colour "$out/left.png" "${dot%,*}" "${dot#*,}")" || fail "no dot on the screen that is left"
point "to ${dot%,*} ${dot#*,}"
point down
point up
wait_for '^record: Recorded' 1
readable "$on" 1.5
last_shot "$on" "$out/beside-film.png"
# without the HUD above and below
for f in beside beside-film; do magick "$out/$f.png" -crop 1920x860+0+80 +repage "$out/$f-mid.png"; done
differ=$(apart "$out/beside-mid.png" "$out/beside-film-mid.png")
awk -v a="$differ" 'BEGIN { exit !(a < 0.015) }' || fail "from here, not as the screen with its camera shows: $differ"
say "from here: ends as the screen with its camera shows, $differ apart"
say "from here: went on after its screen was unplugged, $(probe v stream=duration "$on") s"
end_desk

! grep 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out"/*.log || fail "messages of the card"
[ "$failed" = 0 ] && say ok
exit "$failed"
