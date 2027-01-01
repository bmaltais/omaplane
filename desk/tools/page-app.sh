#!/usr/bin/env bash
# The page part on the Markdown viewer, in a hidden sway: opened, scrolled by wheel, keys and the contents, a link
# pressed, a web address shown and copied, resized, words chosen and copied, and a text of 1 MB opened.
#   tools/page-app.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
# shellcheck disable=SC2015
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out page-app)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  [ -x build/omaplane-runner ] || ../runner/build.sh build/omaplane-runner || exit 1
  tools/pack-app.sh ../apps/markdown "$out" >/dev/null 2>&1 || exit 1
  # the same viewer with a long text in place of its help
  rm -rf "${out:?}/big-app"
  mkdir -p "$out/big-app/apps"
  cp -R ../apps/markdown "$out/big-app/apps/markdown"
  sed -i 's/^name = .*/name = "Big"/; s/^id = .*/id = "org.omaplane.markdown.big"/' "$out/big-app/apps/markdown/app.toml"
  sed -i 's/^fn document() -> str .*/fn document() -> str {\n    let out: str = ""\n    for i in 0..4400u64 { out.push("## Part $i\\n\\nSome *words* of a long text, with `code` and a [link](#part-1), and more of them so that the paragraph is a few rows long in any window: the quick brown fox jumps over the lazy dog, again and again.\\n\\n- one point\\n- another\\n\\n") }\n    out\n}/' "$out/big-app/apps/markdown/src/lib.blood"
  tools/pack-app.sh "$out/big-app/apps/markdown" "$out" >/dev/null 2>&1 || { echo "page-app: the long one does not pack"; exit 1; }
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 150 "$PWD/tools/page-app.sh" "$out" "${2:-glass}"
fi
out=$1
case ${2:-glass} in
  sky) look=Skylight ;;
  plain) look=Moulded ;;
  *) look=Glass ;;
esac
name=${2:-glass}
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache XDG_CONFIG_HOME=$S/home/.config XDG_STATE_HOME=$S/home/.state
H=$HOME
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "page-app: not a scratch home"; exit 9; }
mkdir -p "$H/Applications" "$XDG_CONFIG_HOME"
cp "$out/Markdown.omaplane" "$out/Big.omaplane" "$H/Applications/"

mkfifo "$S/p.fifo"
"$out/pointer" <"$S/p.fifo" &
ptr=$!
exec 3>"$S/p.fifo"
desk=
stop() {
  [ -z "$desk" ] || { kill "$desk" 2>/dev/null; wait "$desk" 2>/dev/null; }
  kill "$ptr" 2>/dev/null
}
trap stop EXIT
failed=0
fail() { echo "page-app: FAILED: $*"; failed=1; }
now=$out/$name.log
build/desk --demo-sound --stats --app-wait 2 --preset "$look" --agents all --do 'app.close console' >"$now" 2>&1 &
desk=$!
act() { timeout 20 build/desk "do" "$1" >>"$out/act.log" 2>&1 || fail "do $1"; timeout 20 build/desk settled >>"$out/act.log" 2>&1; }
point() { echo "$*" >&3; sleep 0.1; }
click() { point "to $1 $2"; point down; point up; sleep 0.3; }
key() { wtype -k "$1"; sleep 0.25; }
ctrl() { wtype -M ctrl -k "$1" -m ctrl; sleep 0.25; }
last() { grep "^bundles:" "$now" | tail -1; }
says() { # name, pattern
  for _ in $(seq 80); do last | grep -qE "$2" && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: wanted /$2/, got $(last | cut -c1-700)"
}
at() { last | NAME="$1" python3 -I -c 'import os,re,sys
m=re.search(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read())
print(*m.groups()) if m else print("")'; }
where() { # part: x y into $x $y
  for _ in $(seq 30); do read -r x y <<<"$(at "$1")"; [ -n "${x:-}" ] && return 0; sleep 0.1; done
  fail "no part $1 in $(last | cut -c1-700)"
  return 1
}
link() { # id: press it
  local dx dy
  read -r dx dy <<<"$(last | sed -nE "s/.* link <$1 (-?[0-9]+) (-?[0-9]+)>.*/\\1 \\2/p")"
  [ -n "${dx:-}" ] || { fail "no link $1 in sight"; return; }
  where p~page && click $((x + dx)) $((y + dy))
}
shot() { sleep 0.7; grim "$out/$name-$1.png"; }
top() { echo 'blocks top 0 off 0 '; }

for _ in $(seq 80); do grep -qE '^bundles:.*apps <Big> <Markdown>' "$now" && break; sleep 0.1; done
act 'omaplane.app file=Markdown'
says "opened, laid out" " ready id <org.omaplane.markdown> .* page [0-9]+ $(top)"
says "its contents at the side" '<t0=Markdown>.*<t1=.*Reading>'
shot open
where p~page || exit 1
px=$x py=$y
point "to $px $py"
point "wheel -3"
says "the wheel scrolls" ' blocks top [0-9]+ off [1-9]| blocks top [1-9]'
shot scrolled
key End
says "End goes to the end" ' blocks top [1-9][0-9]* '
shot end
key Home
says "Home to the start" " $(top)"
key Next
says "Page Down goes on" ' blocks top [1-9]'
key Home
link l0
says "a link to a part of the page goes there" ' blocks top [1-9]'
shot linked
key Home
link l1
says "a web address is only shown" '<address=https://example.org/a/page>'
shot address
where p~copy && click "$x" "$y"
sleep 0.5
copied=$(timeout 3 wl-paste -n 2>/dev/null)
[ "$copied" = "https://example.org/a/page" ] && echo "  ok: and copied when asked" || fail "copied <$copied>"
key Escape
# a row of the contents
for _ in 1 2 3; do where p~t5 && break; done
click "$x" "$y"
says "a heading at the side is gone to" ' blocks top [1-9]'
shot contents
where p~page; px=$x py=$y
key Home
sleep 0.5
point "to $((px - 200)) $((py - 120))"; point down
point "to $px $((py - 60))"; point "to $((px + 120)) $((py - 20))"; point up
says "a drag chooses" ' chosen [0-9]+\.[0-9]+-([1-9][0-9]*\.[0-9]+|0\.[1-9])'
shot selected
ctrl c
sleep 0.8
copied=$(timeout 3 wl-paste -n 2>/dev/null)
[ "${#copied}" -gt 10 ] && echo "  ok: copied: $(printf %s "$copied" | head -c 60 | tr '\n' '|')…" || fail "copied <$copied>"
sleep 0.6
point "to $((px - 100)) $((py - 100))"; point down; point up; point down; point up; sleep 0.3
ctrl c
sleep 0.8
copied=$(timeout 3 wl-paste -n 2>/dev/null)
echo "  a double press copies <$copied>"
[ -n "$copied" ] && [ "${#copied}" -lt 20 ] || fail "a word: <$copied>"
word=$copied
sleep 0.6
for _ in 1 2 3; do point down; point up; done
sleep 0.3
ctrl c
sleep 0.8
copied=$(timeout 3 wl-paste -n 2>/dev/null)
[ "${#copied}" -gt "${#word}" ] && [ "${#copied}" -gt 20 ] && echo "  ok: a triple press takes the block" || fail "the block: <$copied>"
point "to $px $py"
point rdown; point rup
shot menu
key Escape
key Home
point "finger 0 60"; point "finger 0 60"; point lift
says "two fingers scroll" ' blocks top [1-9]| blocks top 0 off [1-9]'
key Home
read -r bx by <<<"$(last | sed -nE 's/.* bar <(-?[0-9]+) (-?[0-9]+)>.*/\1 \2/p')"
if [ -n "${bx:-}" ]; then
  point "to $((px + bx)) $((py + by))"; point down; point "to $((px + bx)) 1060"; point up
  says "the bar is dragged to the end" ' blocks top [1-9][0-9]* '
  read -r bx by <<<"$(last | sed -nE 's/.* bar <(-?[0-9]+) (-?[0-9]+)>.*/\1 \2/p')"
  point "to $((px + bx)) $((py + by))"; point down; point "to $((px + bx)) 40"; point up
  says "and back to the start" " $(top)"
else fail "no bar"; fi
ctrl a
ctrl c
sleep 0.8
copied=$(timeout 3 wl-paste -n 2>/dev/null)
printf %s "$copied" | grep -q 'What it leaves out' && echo "  ok: all of it chosen and copied" || fail "all: $(printf %s "$copied" | head -c 80)"
click "$px" "$py"
# a safe look at the screen does not tell the page's words
timeout 20 build/desk see >"$out/see.txt" 2>&1
grep -q 'It shows a text with' "$out/see.txt" && fail "an agent is told the page" || echo "  ok: no agent is told the page's words"
act 'night on=true'
shot night
act 'night on=false'
wide=$(last | sed -nE 's/.* wide ([0-9]+).*/\1/p')
act 'app.resize app=Markdown width=520 height=480'
says "resized: wrapped again" ' wide [1-5][0-9][0-9]\b'
echo "  the column was $wide, now $(last | sed -nE 's/.* wide ([0-9]+).*/\1/p')"
shot narrow
ctrl w
t0=$(date +%s%N)
timeout 20 build/desk "do" 'omaplane.app file=Big' >>"$out/act.log" 2>&1
says "a text of 1 MB opens" 'org.omaplane.markdown.big> .* page [0-9]{5} blocks top 0 '
echo "  measured: $((($(date +%s%N) - t0) / 1000000)) ms to the page, program start and all"
shot big
where p~page; point "to $x $y"
key End
says "and its end is there at once" ' blocks top 1[0-9]{4} '
key Home
where p~page
point "to $x $y"; point "wheel -5"
says "and scrolls" ' blocks top [1-9]'
grep -E 'panic|error:|stopped' "$now" | head -5
[ "$failed" = 0 ] && echo "page-app: ok ($name), pictures in $out"
exit "$failed"
