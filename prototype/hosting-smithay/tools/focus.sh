#!/usr/bin/env bash
# shellcheck disable=SC2046,SC2086  # aim.py prints "x y": split into two arguments on purpose
# Inside headless.sh (with a floating rule for app_id "other"): another window of the desktop takes the
# keyboard and closes; the hosted terminal and page must get it back.
. "$(dirname "$0")/env.sh"
log=$S/focus.log; rm -f "${S:?}/focus-before" "${S:?}/focus-other" "${S:?}/focus-after"
fresh_profile
"$host" "$CHROME file://$here/tools/input.html" "foot -- bash --norc" >"$log" 2>&1 &
p=$!
sleep 7
"$probe" key $F6 sleep 300 type "echo x\$WHO > $S/focus-before" key 28 sleep 500 2>/dev/null
foot --app-id=other -- env WHO=other-window bash --norc >"$S/other.log" 2>&1 &
o=$!
sleep 2
"$probe" type "echo x\$WHO > $S/focus-other" key 28 sleep 500 2>/dev/null
stop $o
sleep 1
# the hosted terminal first, then F6 back to the page and type into its text field
"$probe" type "echo x\$WHO > $S/focus-after" key 28 sleep 500 key $F6 sleep 300 move $("$here/tools/aim.py" 0 390 147 0 0 1) click left sleep 200 type "back" sleep 500 key $F10 2>/dev/null
timeout 10 tail --pid=$p -f /dev/null || { echo "host did not exit"; kill $p; }
for f in before other after; do echo "$f: $(cat "$S/focus-$f" 2>/dev/null || echo MISSING)"; done
grep -o 'input "[^"]*"' "$log" | tail -1
