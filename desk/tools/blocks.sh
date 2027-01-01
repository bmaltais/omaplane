#!/usr/bin/env bash
# The borders between the blocks (blocks.txt): a use from a block of one it may not use, counted as a file and a
# name it uses, per pair of blocks. More than blocks-kept.txt has fails, and so does a file of desk/src with no
# block. The uses are the compiler's (`blood show --callers`), so comments and strings are not among them. Tests
# are not counted: they ship in no block's program, and a new test would move the numbers.
# engine/, space/, kit/, outside/ and reel/ are apart: any use from one of them, its tests too, of what is not its own
# (`alone` below) fails, and none is kept. The compiler refuses a package what its manifest does not list; this also
# holds space/ to the engine's plain geometry, which it takes the whole engine for.
#   tools/blocks.sh [-v]     -v: every use across a border, not only those of a pair that grew
set -euo pipefail
cd "$(dirname "$0")/.."
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
# ../engine/src/spv.blood is generated, and a file that names what is in it does not load without it
[ -f ../engine/src/spv.blood ] || ../engine/tools/shaders.sh
"$blood" pkg fetch >/dev/null
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
unloaded() { # what blood said
  grep -ho '\[load\] rejected[^"\\]*' "$1" "$tmp/err" | sort -u | head
  echo "blocks: FAILED, blood could not read the tree (see blood check)"
  exit 1
}
# (blood takes these from the workspace's root)
"$blood" map desk/src engine/src outside/src host/src launch/src space/src kit/src bus/src thing/src apps reel/src --all --format=json >"$tmp/symbols" 2>"$tmp/err" ||
  unloaded "$tmp/symbols"
# shellcheck disable=SC2046 # a name per word: only tests' names have spaces, and they are left out
"$blood" show --callers --kind all --format=json $(python3 -I -c '
import json, sys
print(*sorted({s["name"] for s in json.load(open(sys.argv[1])) if s["kind"] not in ("test", "impl")}))
' "$tmp/symbols") >"$tmp/callers" 2>>"$tmp/err" || unloaded "$tmp/callers"
# a file that did not load would show no uses at all
! grep -qF '[load] rejected' "$tmp/err" || unloaded "$tmp/err"
python3 -I - "$tmp" "${1:-}" <<'PY'
import collections, fnmatch, json, pathlib, re, sys
tmp, verbose = pathlib.Path(sys.argv[1]), sys.argv[2] == "-v"
may, files, folders, block = {}, {}, [], None
bad = []
for line in open("tools/blocks.txt"):
    words = line.split("#")[0].split()
    if not words:
        continue
    if words[0].startswith("["):
        block = words[0][1:-1]
        may[block] = words[1:]
        continue
    for w in words:
        if "/" in w:
            folders.append((w, block))
        elif w in files:
            bad.append(f"{w} is in {files[w]} and in {block}")
        else:
            files[w] = block
src = {p.stem for p in pathlib.Path("src").glob("*.blood") if not p.stem.endswith("_tests")}
bad += [f"src/{f}.blood has no block" for f in sorted(src - set(files))]
bad += [f"{f} is listed in {files[f]}, and there is no src/{f}.blood" for f in sorted(set(files) - src)]

# the packages nothing is kept for, and what each may use
alone = {"engine": ("engine/", "thing/"), "space": ("space/", "thing/", "engine/src/geom."), "kit": ("kit/", "engine/", "thing/"), "reel": ("engine/", "thing/", "reel/"), "outside": ("outside/",), "bus": ("bus/",)}

def home(path):
    """(block, file without .blood) of a file as Blood names it; no block: not ours, or a test."""
    stem = pathlib.Path(path).stem
    if stem.endswith("_tests"):
        return None, stem
    if path.startswith("desk/src/"):
        return files.get(stem), stem
    return next((b for f, b in folders if fnmatch.fnmatch(path, f + "*")), None), stem

found = json.load(open(tmp / "callers"))
if not found["ok"]:
    sys.exit("blocks: blood could not answer for every name")
where = {s["name"]: s["file"] for s in json.load(open(tmp / "symbols"))}
uses = collections.defaultdict(set)
for item in found["items"]:
    to, stem = home(where[item["target"]])
    for c in item["callers"]:
        user, path = home(c["file"])[0], c["file"]
        package = path.split("/")[0]
        if package in alone:
            target = where[item["target"]]
            if not target.startswith(alone[package]):
                uses[package, to or target].add((path.split("/src/")[-1], item["target"]))
            continue
        # beside it only desk/src can reach up: the other packages have their own lists of what they depend on
        if not (path.startswith("desk/src/") and user and to) or c["kind"] == "test" or user == to:
            continue
        if "*" not in may[user] and to not in may[user] and f"{to}/{stem}" not in may[user]:
            uses[user, to].add((path.removeprefix("desk/src/"), item["target"]))
kept = {}
for line in open("tools/blocks-kept.txt"):
    if m := re.match(r"(\S+) -> (\S+) (\d+)\s*(#|$)", line):
        if m[1] in alone:
            bad.append(f"tools/blocks-kept.txt: nothing is kept for {m[1]}: {line.strip()}")
        else:
            kept[m[1], m[2]] = int(m[3])
lower = []
for pair in sorted(set(uses) | set(kept)):
    n, k = len(uses.get(pair, ())), kept.get(pair, 0)
    name = f"{pair[0]} -> {pair[1]}"
    if n > k:
        bad.append(f"{name}: {n} uses, {k} kept")
    elif n < k:
        lower.append(f"{name} {n}  # was {k}")
    if verbose or n > k:
        print(f"{name}: {n}")
        for file, used in sorted(uses.get(pair, ())):
            print(f"  {file}: {used}")
if lower:
    print("blocks: fewer than kept, lower these in tools/blocks-kept.txt (0: take the line out):")
    print(*("  " + x for x in lower), sep="\n")
for b in bad:
    print("blocks:", b)
total = sum(map(len, uses.values()))
print(f"blocks: {'FAILED' if bad else 'ok'}, {total} uses across borders in {len(uses)} pairs")
sys.exit(1 if bad else 0)
PY
