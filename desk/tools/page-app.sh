#!/usr/bin/env bash
# The page part on the Markdown viewer, in a hidden sway and a made-up home: a made file opened by the menu,
# scrolled by wheel, keys and the contents, a link pressed, a web address shown and copied, words chosen and copied,
# resized, read again; others opened by Open With and by a double press in Files (an empty one, one that is not
# text, one of 1 MB).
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
  tools/pack-app.sh ../apps/text-editor "$out" >/dev/null 2>&1 || exit 1
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 170 "$PWD/tools/page-app.sh" "$out" "${2:-glass}"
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
cp "$out/Markdown.omaplane" "$H/Applications/"
cp "$out/Text Editor.omaplane" "$H/Applications/TextEditor.omaplane"
D=$H/Documents
mkdir -p "$D"
cat >"$D/notes.md" <<'NOTE'
# Markdown

This is the **Markdown viewer**. It shows a text with its headings at the side: press one to go there. Drag to
choose words, twice for a word, three times for a paragraph, and `Ctrl+C` copies them.

## Reading

- Scroll with the wheel, two fingers, the bar, or the keys: `Up`, `Down`, `PageUp`, `PageDown`, `Home`, `End`.
- A link [to a part of this page](#tables) goes there.
- A [web address](https://example.org/a/page) is only shown at the foot, with a key to copy it. Nothing is opened
  or fetched by itself.

## What it draws

Text may be *italic*, **bold**, ***both***, ~~struck out~~ or `code`. A long line is wrapped to the window, and
wrapped again when you change its size.

### Lists

1. Numbered items
2. With a list inside
   - a point
   - another, with enough words in it to run on to a second line when the window is a narrow one, so that the
     indent can be seen
3. And the last

- [x] a task that is done
- [ ] a task that is not

### Quotes and code

> A quoted passage.
>
> > And one quoted inside it.

```blood
fn main() {
    print("hello")
}
```

### Tables

| Key        | What it does        | Pages |
|:-----------|:--------------------|------:|
| `Ctrl+A`   | Chooses all of it   |     1 |
| `Ctrl+C`   | Copies what is chosen |  12 |
| `Escape`   | Shuts the foot      |   128 |

---

## What it leaves out

HTML is shown as it is written:

<div align="center">not run, only read</div>

A picture is its words: ![a drawing of a plane](plane.png). Nothing is fetched from the net.

## Files

A made file for the check.
NOTE
printf '# Other\n\nAnother file, short.\n' >"$D/other.md"
: >"$D/empty.md"
printf '\000\001\002\377' >"$D/bytes.md"
# the made text has backticks of its own
# shellcheck disable=SC2016
python3 -I -c 'import sys
open(sys.argv[1], "w").write("".join("## Part %d\n\nSome *words* of a long text, with `code` and a [link](#part-1), and more of them so that the paragraph is a few rows long in any window: the quick brown fox jumps over the lazy dog, again and again.\n\n- one point\n- another\n\n" % i for i in range(4400)))' "$D/big.md"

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
seen() { grep "^files:" "$now" | tail -1; }
file_at() { seen | NAME="file:$1" python3 -I -c 'import os,re,sys
m=re.findall(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read())
print(*m[-1]) if m else print("")'; }
file_where() { # name: its place into $x $y
  for _ in $(seq 40); do read -r x y <<<"$(file_at "$1")"; [ -n "${x:-}" ] && return 0; sleep 0.1; done
  fail "no file $1 in $(seen | cut -c1-700)"
  return 1
}
twice() { point "to $1 $2"; point down; point up; point down; point up; sleep 0.8; }
folder() { act "files.open folder=$D"; sleep 0.5; }
top() { echo 'blocks top 0 off 0 '; }

for _ in $(seq 80); do grep -qE '^bundles:.*apps <Markdown> <Text Editor>' "$now" && break; sleep 0.1; done
act 'omaplane.app file=Markdown'
says "without a file, a start page with a key" '\[p~open '
shot start
act 'app.menu_row app=Markdown id=open'
for _ in $(seq 40); do seen | grep -q 'ch-ok' && break; sleep 0.1; done
seen | grep -q 'file:picture' && fail "another kind is offered"
shot chooser
file_where notes.md && twice "$x" "$y"
says "opened by the menu's Open, laid out" " ready id <org.omaplane.markdown> .* page [0-9]+ $(top)"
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
act 'app.resize app=notes.md width=520 height=480'
says "resized: wrapped again" ' wide [1-5][0-9][0-9]\b'
echo "  the column was $wide, now $(last | sed -nE 's/.* wide ([0-9]+).*/\1/p')"
shot narrow
act 'app.resize app=notes.md width=920 height=660'
# read again where it was, after the file changed
where p~page; point "to $x $y"; point "wheel -6"
says "scrolled down" ' blocks top [1-9]'
before=$(last | sed -nE 's/.* blocks top ([0-9]+) .*/\1/p')
printf '\n## Added later\n' >>"$D/notes.md"
ctrl r
says "Reload reads it again" 'Added later>'
says "where it was" " blocks top $before "
shot reloaded
# Open With offers both, and the viewer takes another file from its top
folder
file_where other.md && { click "$x" "$y"; point rdown; point rup; sleep 0.8; shot files-menu; key Escape; }
act "files.do what=open-with app=$H/Applications/Markdown.omaplane"
says "Open With gives it to the viewer, from its top" "<t0=Other>.* page [0-9]+ $(top)|page [0-9]+ $(top).*<t0=Other>"
shot other
folder
file_where empty.md && twice "$x" "$y"
says "an empty file, by a double press" '\[p~open '
shot empty
folder
file_where bytes.md && twice "$x" "$y"
says "one that is not text" '\[p~open '
shot not-text
folder
file_where big.md
t0=$(date +%s%N)
twice "$x" "$y"
says "a file of 1 MB, by a double press" ' page [0-9]{5} blocks top 0 '
echo "  measured: $((($(date +%s%N) - t0) / 1000000)) ms from the press to the page (0.8 s of it waiting)"
shot big
where p~page; point "to $x $y"
key End
says "and its end is there at once" ' blocks top 1[0-9]{4} '
key Home
where p~page
point "to $x $y"; point "wheel -5"
says "and scrolls" ' blocks top [1-9]'
folder
file_where notes.md && { click "$x" "$y"; }
act "files.do what=open-with app=$H/Applications/TextEditor.omaplane"
says "Open With gives it to the editor too" 'org.omaplane.text-editor>.*text [1-9][0-9]* bytes'
shot editor
grep -E 'panic|error:|stopped' "$now" | head -5
[ "$failed" = 0 ] && echo "page-app: ok ($name), pictures in $out"
exit "$failed"
