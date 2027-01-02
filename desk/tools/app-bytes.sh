#!/usr/bin/env bash
# A file's bytes to an app and back through the runner, with no window: tools/bytes-app is given some and gives them
# back in the other order. Build the desk first (tools/build.sh).
#   tools/app-bytes.sh
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
out=$(fresh_out app-bytes) || exit 1
trap 'rm -rf "$out"' EXIT
[ -x build/omaplane-runner ] || ../runner/build.sh build/omaplane-runner || exit 1
tools/pack-app.sh tools/bytes-app "$out" >/dev/null || exit 1
# bytes that are no text: a NUL, line ends, 255
printf 'a\000b\nc\377\r\n#take\n' >"$out/in"
n=$(wc -c <"$out/in")
{
  printf '{"start":{}}\n#data %s\n' "$n"
  cat "$out/in"
  printf '{"file":{"write":{"handle":1}}}\n#take\n'
} | timeout 60 build/omaplane-runner "$out/Bytes.omaplane" >"$out/said"
python3 -I - "$out/in" "$out/said" <<'PY'
import sys
given = open(sys.argv[1], 'rb').read()
said = open(sys.argv[2], 'rb').read()
want = b'#data %d\n' % len(given) + given[::-1]
ok = said.count(b'\n{"parts"') >= 1 and b'%d bytes' % len(given) in said and said.endswith(want)
print('app-bytes: ok' if ok else 'app-bytes: FAILED: %r' % said)
sys.exit(0 if ok else 1)
PY
