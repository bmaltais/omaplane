#!/usr/bin/env bash
# What is new in the code taken from other projects, and taking it over. Each such folder has a file UPSTREAM: the
# repo, the commit its files were taken at, and which. Their changes since then are merged into our copies, which keep
# what was changed here. Nothing fetched is run.
#   tools/upstream.sh                 what is new, for every folder with an UPSTREAM
#   tools/upstream.sh FOLDER          the same for one, with the differences
#   tools/upstream.sh FOLDER --take   merges them in and notes the new commit: read the differences first, then test
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
said() { sed -n "s/^$2 *= *//p" "$1/UPSTREAM"; }

look() { # folder, and "", diff or take
  local dir=$1 how=$2 repo commit from to new old state bad=0 changed=0
  repo=$(said "$dir" repo) commit=$(said "$dir" commit) from=$(said "$dir" from) to=$(said "$dir" to)
  case $repo in https://*) ;; *) echo "$dir: the repo is not an https address" >&2 && return 1 ;; esac
  [[ $commit =~ ^[0-9a-f]{40}$ ]] || { echo "$dir: the commit is not a whole one" >&2 && return 1; }
  local git=(git -C "$tmp/$dir/repo")
  mkdir -p "$tmp/$dir/repo"
  "${git[@]}" init -q
  timeout 60 "${git[@]}" fetch -q --depth 1 "$repo" "$commit" && timeout 60 "${git[@]}" fetch -q --depth 1 "$repo" HEAD
  new=$("${git[@]}" rev-parse FETCH_HEAD)
  [ "$new" != "$commit" ] || { echo "$dir: up to date (${commit:0:8})" && return; }
  for f in $(said "$dir" files); do
    case $f in */* | .*) echo "$dir: $f is not a plain name" >&2 && return 1 ;; esac
    old=$tmp/$dir/old.$f
    "${git[@]}" show "$commit:$from/$f" >"$old"
    if ! "${git[@]}" show "$new:$from/$f" >"$tmp/$dir/new.$f" 2>/dev/null; then
      echo "  $f: gone there" && bad=1 && continue
    fi
    cmp -s "$old" "$tmp/$dir/new.$f" && continue
    changed=1
    cp "$to/$f" "$tmp/$dir/ours.$f"
    state=merges
    git merge-file -q -L ours -L "${commit:0:8}" -L "${new:0:8}" "$tmp/$dir/ours.$f" "$old" "$tmp/$dir/new.$f" || state='needs a hand: both sides changed the same lines'
    [ "$state" = merges ] || bad=1
    echo "  $f: $(diff "$old" "$tmp/$dir/new.$f" | grep -c '^[<>]') lines changed there, $state"
    [ "$how" != diff ] || diff -u --label "${commit:0:8}/$f" --label "${new:0:8}/$f" "$old" "$tmp/$dir/new.$f" || true
  done
  "${git[@]}" show "$new:LICENSE" 2>/dev/null | cmp -s - "$dir/LICENSE" || echo "  LICENSE: not as the one here, read it"
  echo "$dir: $([ $changed = 1 ] && echo "new at ${new:0:8}" || echo "its files are as they were at ${new:0:8}"), here ${commit:0:8}"
  [ "$how" = take ] || return 0
  [ $bad = 0 ] || { echo "$dir: nothing taken over" >&2 && return 1; }
  for f in $(said "$dir" files); do [ ! -e "$tmp/$dir/ours.$f" ] || cp "$tmp/$dir/ours.$f" "$to/$f"; done
  sed -i "s/^commit *=.*/commit = $new/" "$dir/UPSTREAM"
  echo "$dir: taken over; now the tests"
}

if [ $# -gt 0 ]; then
  dir=${1%/}
  [ -e "$dir/UPSTREAM" ] || { echo "upstream: $dir has no UPSTREAM" >&2 && exit 2; }
  look "$dir" "$([ "${2:-}" = --take ] && echo take || echo diff)"
else
  for u in */UPSTREAM apps/*/*/UPSTREAM; do look "${u%/UPSTREAM}" ''; done
fi
