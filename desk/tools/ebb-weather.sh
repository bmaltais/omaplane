#!/usr/bin/env bash
# Ebb's real weather in a hidden session, against a made-up weather service on this computer, which the desk reaches
# only by `--net-test` (never the real one). Checked: nothing is asked or sent until "Real" is chosen; "Don't allow"
# leaves it by hand and sends nothing; a yes, a place looked for and chosen, the sky over the wallpaper changes; the
# window and the wallpaper do not both ask; the wallpaper asks with the window closed, by rounded coordinates; the
# yes taken back sends nothing more. Pictures go to OUT. Under a minute.
#   tools/ebb-weather.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out ebb-weather)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh || exit 1
  tools/pack-app.sh ../apps/ebb "$out" >"$out/pack.log" 2>&1 || { tail -20 "$out/pack.log"; exit 1; }
  exec nice tools/headless.sh timeout 85 "$PWD/tools/ebb-weather.sh" "$out" "${2:-glass}"
fi
out=$1
case ${2:-glass} in sky) look=Skylight ;; plain) look=Moulded ;; *) look=Glass ;; esac
n=$2
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache XDG_CONFIG_HOME=$S/home/.config XDG_STATE_HOME=$S/home/.state
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "ebb-weather: not a scratch home"; exit 9; }
mkdir -p "$HOME/Applications" "$XDG_CONFIG_HOME/omaplane"
cp "$out/Ebb.omaplane" "$HOME/Applications/"
printf 'chooser.asked = On\nlook = %s\n' "$look" >"$XDG_CONFIG_HOME/omaplane/settings.conf"
asked=$out/$n-asked.log
log=$out/$n-desk.log
: >"$asked"
: >"$log"
: >"$out/$n-do.log"
timeout 75 python3 -I tools/ebb-weather-standin.py "$asked" "$S/port" >"$out/$n-server.log" 2>&1 &
server=$!
for _ in $(seq 50); do [ -s "$S/port" ] && break; sleep 0.1; done
port=$(cat "$S/port")
desk=0
trap 'kill $desk $server 2>/dev/null; wait $desk 2>/dev/null' EXIT
failed=0
fail() { echo "ebb-weather: FAILED: $*"; failed=1; }
d() { timeout 12 "$PWD/build/desk" "$@" >>"$out/$n-do.log" 2>&1; }
see() { d wait "$@" || { fail "not seen: $1"; d picture "$out/$n-failed.png"; }; }
start() {
  build/desk --agents all --stats --net-test "api.open-meteo.com=127.0.0.1:$port" \
    --net-test "geocoding-api.open-meteo.com=127.0.0.1:$port" >>"$log" 2>&1 &
  desk=$!
  for _ in $(seq 100); do [ -S "$XDG_RUNTIME_DIR/omaplane-agents/$desk.sock" ] && break; sleep 0.1; done
  d settled 6000
}
last() { grep '^bundles: ' "$log" | tail -1; }
wall() { last | grep -o 'wallpaper-app [^{]*' | tail -1; }
said() {
  for _ in $(seq 80); do last | grep -q -- "$1" && return 0; sleep 0.1; done
  fail "not said: $1"; d picture "$out/$n-failed.png"; last | cut -c1-3000 >"$out/$n-failed.txt"
}
# a part of Ebb's window by its id
win() { d see window Ebb; grep -o '^window slab\.[0-9]*' "$out/$n-do.log" | tail -1 | grep -o '[0-9]*$'; }
part() { d press "ab:$(win):$1" || fail "not pressed: $1"; sleep 0.4; }
count() { grep -c "$1" "$asked"; }
state=$XDG_STATE_HOME/omaplane/apps/org.omaplane.ebb.state

start
d do "omaplane.app file=$HOME/Applications/Ebb.omaplane"
said '<u-real=Chosen by hand>'
sleep 1
last | grep -q 'rights given' && fail "the right is there unasked"
d see
grep -q 'Let “Ebb”' "$out/$n-do.log" && fail "Ebb asks when it opens"
d picture "$out/$n-1-by-hand.png"
part real-1
see "Don’t allow" 6000
d picture "$out/$n-2-question.png"
d press "Don’t allow"
said '<u-real=Not allowed to go online: by hand>'
d picture "$out/$n-3-refused.png"
[ ! -s "$asked" ] || fail "sent without a yes"
part real-1
see "Allow" 6000
d press "Allow"
said '<u-real=Type a place and press Enter>'
[ ! -s "$asked" ] || fail "sent before a place was named"
part find
d type "Some where"
d key Enter
said '<spot-0=Somewhere, A Region, Nowhere>'
d picture "$out/$n-4-places.png"
[ "$(count '^/v1/search?name=Some%20where&')" = 1 ] || fail "the search: $(cat "$asked")"
part spot-0
said '<u-real=7°C · Rain>'
[ "$(count '^/v1/forecast?latitude=10.50&longitude=-20.05&current=')" = 1 ] || fail "the forecast: $(cat "$asked")"
sleep 2
d picture "$out/$n-5-window-rain.png"
part unit-1
said '<u-real=45°F · Rain>'
# as the wallpaper it has the weather already: neither run asks again
part use
for _ in $(seq 80); do wall | grep -q 'sky 1 [1-9]' && break; sleep 0.1; done
wall | grep -q 'sky 1 [1-9][0-9]* wind -' || fail "no rain blown to the left over the wallpaper: $(wall)"
sleep 4
d picture "$out/$n-6-wallpaper-rain.png"
[ "$(count '^/v1/forecast?')" = 1 ] || fail "asked twice within half an hour: $(cat "$asked")"
d do "app.close app=Ebb"
# half an hour later, as it were: the wallpaper's run asks, with the window closed, and keeps the answer
kill $desk; wait $desk 2>/dev/null
sed -i 's/"tried":[0-9]*/"tried":1/; s/"at":[0-9]*/"at":1/; s/"code":63/"code":0/' "$state"
start
for _ in $(seq 100); do grep -q '"code":63' "$state" && break; sleep 0.1; done
grep -q '"code":63' "$state" || fail "the wallpaper's answer is not kept: $(cat "$state")"
[ "$(count '^/v1/forecast?')" = 2 ] || fail "the wallpaper does not ask by itself: $(cat "$asked")"
for _ in $(seq 60); do wall | grep -q 'sky 1 [1-9]' && break; sleep 0.1; done
wall | grep -q 'sky 1 [1-9]' || fail "no rain with the window closed: $(wall)"
# the window opened again asks nothing, and hears the wallpaper's answers
d do "omaplane.app file=$HOME/Applications/Ebb.omaplane"
said '<u-real=45°F · Rain>'
d picture "$out/$n-7-again.png"
[ "$(count '^/v1/forecast?')" = 2 ] || fail "the window asks too: $(cat "$asked")"
# taken back: by hand, and nothing more is sent, also half an hour later
d do "app.menu_row app=Ebb id=~right"
said '<u-real=Not allowed to go online: by hand>'
sleep 1
wall | grep -q 'sky 0 ' || fail "the rain stays after the yes was taken back: $(wall)"
d picture "$out/$n-8-taken-back.png"
d do "app.close app=Ebb"
kill $desk; wait $desk 2>/dev/null
sed -i 's/"tried":[0-9]*/"tried":1/' "$state"
start
sleep 3
[ "$(count .)" = 3 ] || fail "sent after the yes was taken back: $(cat "$asked")"
grep -i 'trap\|panic\|app stopped:\|not kept' "$log" && fail "the desk's log says wrong things"
[ $failed = 0 ] && echo "ebb-weather: ok ($n), pictures in $out"
exit $failed
