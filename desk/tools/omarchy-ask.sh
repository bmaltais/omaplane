#!/usr/bin/env bash
# The stand-ins for Omarchy's pickers (helpers/omarchy-ask.sh) without omaplane and without a window: that one can
# never run itself, that it hands over to Omarchy's own (here a made-up one) with the same arguments and input, and
# what it does with a desk that answers, dismisses, is silent or goes. The desk is this script. No real command of
# Omarchy's can be reached: PATH holds the made-up one first.
#   tools/omarchy-ask.sh
set -euo pipefail
cd "$(dirname "$0")/.."
src=$PWD/helpers/omarchy-ask.sh
dir=$(mktemp -d /tmp/desk-ask.XXXXXX)
trap 'rm -rf "$dir"' EXIT
mkdir -p "$dir/ours" "$dir/real" "$dir/copy" "$dir/link" "$dir/door"
touch "$dir/ours/.omaplane-ask"
for name in omarchy-menu-select omarchy-menu-input; do
  install -m755 "$src" "$dir/ours/$name"
  cat >"$dir/real/$name" <<REAL
#!/usr/bin/env bash
printf '%s' "$name"
printf ' [%s]' "\$@"
echo
[ -t 0 ] || while IFS= read -r line; do echo "in [\$line]"; done
exit 3
REAL
  chmod +x "$dir/real/$name"
done
base=$PATH
failed=0
fail() { echo "omarchy-ask: FAILED: $*"; failed=1; }
# run as the menu would: our folder first. $out, $status
run() {
  status=0
  out=$(PATH=$dir/ours:$1:$base timeout 20 "$dir/ours/$2" "${@:3}" 2>&1 </dev/null) || status=$?
}
is() { [ "$status" = "$2" ] && [ "$out" = "$3" ] || fail "$1: status $status, '$out'"; }

# ---- no omaplane: Omarchy's own, with the same arguments and input
run "$dir/real" omarchy-menu-select 'A title' one 'two words' -- --width 400
is "handed over" 3 'omarchy-menu-select [A title] [one] [two words] [--] [--width] [400]'
run "$dir/real" omarchy-menu-input Word --width 400
is "input handed over" 3 'omarchy-menu-input [Word] [--width] [400]'
status=0
out=$(printf 'a b\nc\n' | PATH=$dir/ours:$dir/real:$base timeout 20 "$dir/ours/omarchy-menu-select" T) || status=$?
is "options on the input" 3 $'omarchy-menu-select [T]\nin [a b]\nin [c]'

# ---- it can never run itself
# a link to it, and a whole copy of it without the mark, each later on PATH as if it were Omarchy's
cp "$src" "$dir/copy/omarchy-menu-select"
ln -s "$dir/ours/omarchy-menu-select" "$dir/link/omarchy-menu-select"
PATH=$dir/ours:$dir/link:$base run "$dir/link" omarchy-menu-select T a
[ "$status" = 127 ] && [[ $out == *"not found"* ]] || fail "a link to itself: status $status, '$out'"
chmod +x "$dir/copy/omarchy-menu-select"
run "$dir/copy" omarchy-menu-select T a
[ "$status" = 70 ] && [[ $out == *"inside itself"* ]] || fail "a copy of itself: status $status, '$out'"
status=0
out=$(printf 'a\n' | OMAPLANE_ASKING=1 PATH=$dir/ours:$dir/real:$base timeout 20 "$dir/ours/omarchy-menu-select" T 2>&1) || status=$?
[ "$status" = 70 ] || fail "the mark is not heeded: $status '$out'"
# another omaplane's folder is passed over too
mkdir -p "$dir/other"
touch "$dir/other/.omaplane-ask"
cp "$src" "$dir/other/omarchy-menu-select"
chmod +x "$dir/other/omarchy-menu-select"
run "$dir/other:$dir/real" omarchy-menu-select T a
is "two of ours on PATH" 3 'omarchy-menu-select [T] [a]'

# ---- a desk: a door that is read, and answers by $1
mkfifo -m 600 "$dir/door/door"
desk() { # answer | dismiss | silent | gone
  rm -f "$dir/asked"
  exec 4<>"$dir/door/door"
  (
    IFS= read -r -t 10 name <&4 || exit 0
    q=$dir/door/$name
    cp "$q/ask" "$dir/asked"
    stat -c %a "$q" "$q/ask" >"$dir/modes"
    [ "$1" = silent ] && exit 0
    : >"$q/seen"
    [ "$1" = answer ] && printf '%s\n' "$2" >"$q/answer"
    [ "$1" = gone ] || : >"$q/done"
  ) &
  answering=$!
}
ask() { # pid of the desk, command and arguments
  echo "$1" >"$dir/door/pid"
  OMAPLANE_ASK=$dir/door run "$dir/real" "${@:2}"
  wait "$answering"
  exec 4>&-
  [ -z "$(compgen -G "$dir/door/q.*")" ] || fail "a question's folder is left: ${*:2}"
}
desk answer 'two words'
ask $$ omarchy-menu-select 'A "title"' 'one' '*	two words' -- --selected one --width 3
is "answered" 0 'two words'
[ "$(jq -c . "$dir/asked")" = '{"kind":"select","prompt":"A \"title\"","multiple":false,"selected":["one"],"options":["one","*\ttwo words"]}' ] || fail "asked: $(cat "$dir/asked")"
[ "$(tr '\n' ' ' <"$dir/modes")" = '700 600 ' ] || fail "others may read the question: $(cat "$dir/modes")"
desk dismiss
ask $$ omarchy-menu-input Word
is "dismissed" 1 ''
desk answer ''
ask $$ omarchy-menu-input Word
is "an empty line" 0 ''
desk silent
ask $$ omarchy-menu-input Word
is "a silent desk" 3 'omarchy-menu-input [Word]'
# a desk that goes while the person is asked
sleep 1 &
gone=$!
desk gone
ask "$gone" omarchy-menu-select T a b
is "a desk that went" 3 'omarchy-menu-select [T] [a] [b]'
# a desk that is gone already, and what it does not know: Omarchy's own, and nothing is asked
echo 999999999 >"$dir/door/pid"
OMAPLANE_ASK=$dir/door run "$dir/real" omarchy-menu-select T a
is "no such desk" 3 'omarchy-menu-select [T] [a]'
echo $$ >"$dir/door/pid"
for more in '--on-change x' '--change-key k' '--new-thing' '--width none'; do
  # shellcheck disable=SC2086
  OMAPLANE_ASK=$dir/door run "$dir/real" omarchy-menu-select T a -- $more
  [ "$status" = 3 ] || fail "'$more' was not handed over: $status '$out'"
done

[ "$failed" = 0 ] && echo "omarchy-ask: ok"
exit "$failed"
