#!/usr/bin/env bash
# Fetches the Fluent System Icons named in names.txt from Microsoft's repository at a pinned commit, cuts its two
# icon fonts down to them and writes codes.txt: how a look's file writes each (`@regular/filled`, the glyphs' code
# points in hex). Needs curl, python3 and uv (which fetches fontTools). Nothing downloaded is run.
#   looks/icons/fluent/fetch.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
commit=acc9fdaa5aa29883ff9acf9b5c944c18d2eb7331
from=https://raw.githubusercontent.com/microsoft/fluentui-system-icons/$commit
got=$(mktemp -d)
trap 'rm -rf "$got"' EXIT
for weight in Regular Filled; do
  curl -sfL "$from/fonts/FluentSystemIcons-$weight.ttf" -o "$got/$weight.ttf"
  curl -sfL "$from/fonts/FluentSystemIcons-$weight.json" -o "$got/$weight.json"
done
curl -sfL "$from/LICENSE" -o "$here/LICENSE"
python3 -I - "$here" "$got" <<'PY'
import json, sys
here, got = sys.argv[1], sys.argv[2]
names = [l.strip() for l in open(here + '/names.txt') if l.strip() and not l.startswith('#')]
for weight in ('Regular', 'Filled'):
    table = json.load(open(f'{got}/{weight}.json'))
    codes = [table[f'ic_fluent_{n}_{weight.lower()}'] for n in names]
    open(f'{got}/{weight}.codes', 'w').write(','.join('%X' % c for c in codes))
PY
# the filled font's glyphs take the regular font's code points: one code stands for an icon in both
cat > "$got/codes.py" <<'PY'
import json, sys
from fontTools.ttLib import TTFont, newTable
from fontTools.ttLib.tables._c_m_a_p import CmapSubtable
here, got = sys.argv[1], sys.argv[2]
names = [l.strip() for l in open(here + '/names.txt') if l.strip() and not l.startswith('#')]
regular = json.load(open(f'{got}/Regular.json'))
filled = json.load(open(f'{got}/Filled.json'))
path = here + '/FluentSystemIcons-Filled.ttf'
font = TTFont(path)
old = font.getBestCmap()
new = {regular[f'ic_fluent_{n}_regular']: old[filled[f'ic_fluent_{n}_filled']] for n in names}
tables = []
for platform, encoding, form, codes in ((3, 1, 4, {c: g for c, g in new.items() if c < 0x10000}), (3, 10, 12, new)):
    t = CmapSubtable.newSubtable(form)
    t.platformID, t.platEncID, t.language, t.cmap = platform, encoding, 0, codes
    tables.append(t)
font['cmap'].tables = tables
font.recalcTimestamp = False
font.save(path)
open(here + '/codes.txt', 'w').write(''.join('%s @%x\n' % (n, regular[f'ic_fluent_{n}_regular']) for n in names))
PY
cd "$got"
tools=(uv run --quiet --no-project --with fonttools==4.60.1)
for weight in Regular Filled; do
  "${tools[@]}" pyftsubset "$got/$weight.ttf" --unicodes-file="$got/$weight.codes" \
    --name-IDs='*' --no-hinting --no-recalc-timestamp --output-file="$here/FluentSystemIcons-$weight.ttf"
done
"${tools[@]}" python3 -I "$got/codes.py" "$here" "$got"
ls -l "$here"
