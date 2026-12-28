#!/usr/bin/env bash
# Types into the page and photographs it. ONLY inside tools/headless.sh:
#   tools/headless.sh tools/check.sh
# It refuses otherwise, because wtype would type into whatever has the focus.
if [ -z "${OMAPLANE_HEADLESS:-}" ] || [ "${XDG_RUNTIME_DIR:-}" != "${OMAPLANE_HEADLESS:-}" ]; then
  echo "refusing: run as tools/headless.sh tools/check.sh" >&2
  exit 1
fi
set -euo pipefail
cd "$(dirname "$0")/.."
target=${CARGO_TARGET_DIR:-$PWD/target}
export LANG=${LANG:-en_US.UTF-8}
work=$(mktemp -d "$XDG_RUNTIME_DIR/check.XXXXXX")
app=
clip=
# the headless seat has no keyboard until one is made, and keys sent in that moment are lost: hold one open
wtype -s 170000 &
keeper=$!
trap 'kill $app $clip $keeper 2>/dev/null || true; wait 2>/dev/null || true' EXIT
fail=0

start() { # options
  : >"$work/log"
  timeout 120 target/release/text-proto --stats "$@" >"$work/log" 2>&1 &
  app=$!
  for _ in $(seq 100); do
    grep -q 'first frame' "$work/log" && break
    sleep 0.1
  done
  grep 'first frame' "$work/log" || { cat "$work/log"; exit 1; }
  sleep 1
}
stop() { kill "$app" 2>/dev/null || true; wait "$app" 2>/dev/null || true; app=; }
key() { timeout 10 wtype -s 60 "$@"; sleep 0.4; }
last() { grep '^field' "$work/log" | tail -1; }
expect() { # what, pattern
  if grep -qF -- "$2" <<<"$(last)"; then echo "ok    $1: $(last)"; else echo "FAIL  $1: wanted $2, got: $(last)"; fail=1; fi
}
same() { # what, a, b
  local n
  n=$(magick compare -metric AE "$2" "$3" null: 2>&1 || true)
  if [ "${n%% *}" = 0 ]; then echo "ok    $1: identical"; else echo "FAIL  $1: $n pixels differ"; fail=1; fi
}

echo "== tilt and back returns the first picture (fake, frozen)"
start --fake --freeze
for mode in 1 2 3; do
  key "$mode"
  sleep 0.5
  grim "$work/first.png"
  key -k space
  sleep 1.2
  grim "$work/leaned.png"
  key -k space
  sleep 1.5
  grim "$work/back.png"
  same "mode $mode, lean and back" "$work/first.png" "$work/back.png"
  if cmp -s "$work/first.png" "$work/leaned.png"; then echo "FAIL  mode $mode did not lean"; fail=1; else echo "ok    mode $mode leaned"; fi
  key i; key i; key l; sleep 0.8; key 0; sleep 1.5
  grim "$work/back.png"
  same "mode $mode, free tilt and zoom then 0" "$work/first.png" "$work/back.png"
done
key 1

echo "== scrolling and selection by keys"
key -k Down; expect "down" "shown"
key -k Next; key -k Next
grep '^field' "$work/log" | tail -1
key -k End
grim "$work/end.png"; cp "$work/end.png" evidence/headless-end-of-list.png
key -k Home

echo "== typing, dead keys, n with tilde, selection, clipboard"
key /
key chrom; expect "plain text" 'field "chrom"'
grim evidence/headless-filtered.png
key -M ctrl a -m ctrl; key -k BackSpace
key caf; key -k dead_acute -k e; expect "e acute by dead key" 'field "café": 1 of 400'
key -M ctrl a -m ctrl; key -k dead_tilde -k n; key and; expect "n with tilde by dead key" 'field "ñand": 1 of 400'
grim evidence/headless-dead-keys.png
key -M shift -k Left -k Left -m shift
grim evidence/headless-selection.png
key x; expect "typing replaces the selection" 'field "ñax"'
key -M ctrl a -m ctrl
wl-copy --foreground quickshell >/dev/null 2>&1 &
clip=$!
sleep 0.5
key -M ctrl v -m ctrl; expect "paste" 'field "quickshell": 1 of 400'
key -M ctrl a -m ctrl; key -M ctrl c -m ctrl
kill "$clip" 2>/dev/null || true; clip=
sleep 0.3
got=$(timeout 5 wl-paste -n || true)
if [ "$got" = quickshell ]; then echo "ok    copy: $got"; else echo "FAIL  copy: '$got'"; fail=1; fi
key -k Escape; key -k Escape; expect "escape clears" 'field "": 400 of 400'
stop

echo "== pointer: row click, wheel, field, drag selection, on the lean too"
start --fake --freeze
pointer=$target/release/examples/pointer
mouse() { printf '%s\n' "sleep 500" "$@" "sleep 300" | timeout 20 "$pointer"; sleep 0.3; }
# row 5 of the list at rest (rows start at y 146, 24 px each)
mouse "to 700 254" down up
expect "click selects a row" 'selected Some(1069)'
mouse "to 700 400" "wheel 3" "sleep 500"
mouse "to 700 254" down up
expect "wheel scrolls three notches" 'scroll 216'
mouse "to 700 400" "wheel -3" "sleep 500"
mouse "to 700 92" down up
key chromium
expect "click focuses the field" 'field "chromium"'
mouse "to 591 92" down "to 640 92" up
key z
expect "drag selects, typing replaces" 'field "z'
key -k Escape; key -k Escape
# lean without zoom, then click: the row under the pointer on the tilted face
key g; sleep 1
grim "$work/lean.png"; cp "$work/lean.png" evidence/headless-lean.png
mouse "to 700 540" down up
grim evidence/headless-lean-selected.png
grep '^field' "$work/log" | tail -1
stop

echo "== frames presented at rest, live data, list focused (one per update)"
start
sleep 19.5
grep presented "$work/log" | tail -2
stop
echo "== same, filter field focused (updates and caret blinks for 10 s, then updates only)"
start --focus-field
sleep 29.5
grep presented "$work/log" | tail -3
stop
echo "== same, frozen (nothing should be drawn after the first frames)"
start --fake --freeze
sleep 19.5
grep presented "$work/log" | tail -2
stop
exit $fail
