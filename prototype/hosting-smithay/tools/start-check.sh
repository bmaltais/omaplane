#!/usr/bin/env bash
# Inside headless.sh: run start.sh as the owner would, quit with F10, and check nothing is left behind.
# TILE=1 also opens a second desktop window, so that the host gets half the screen.
. "$(dirname "$0")/env.sh"
log=$S/start.log
"$here/start.sh" >"$log" 2>&1 &
p=$!
sleep 9
if [ -n "${TILE:-}" ]; then
  foot --app-id=other >"$S/other.log" 2>&1 &
  o=$!
  sleep 2
  "$probe" shot "$S/start-tiled.ppm" 2>/dev/null
  echo "host alive after shot: $(kill -0 $p 2>/dev/null && echo yes || echo no)"
  stop $o
  sleep 1
  echo "host alive after the other window closed: $(kill -0 $p 2>/dev/null && echo yes || echo no)"
fi
tree() { local c; for c in $(ps -o pid= --ppid "$1"); do echo "$c"; tree "$c"; done; }
kids=$(tree $p | tr '\n' ' ')
echo "processes under start.sh: $(wc -w <<<"$kids")"
"$probe" key $F10 2>/dev/null
timeout 10 tail --pid=$p -f /dev/null || { echo "start.sh did not exit"; kill $p; }
wait $p; echo "start.sh exit $?"
sleep 1
left=0; for k in $kids; do [ -d "/proc/$k" ] && { left=$((left + 1)); ps -o pid,cmd -p "$k" || tail -1 | cut -c1-150; }; done
echo "processes left: $left"
echo "profile folders left: $(find "${TMPDIR:-/tmp}" -maxdepth 1 -name 'hosting-smithay.*' | wc -l)"
grep -E "^HOST (apps|window)|panic" "$log"
