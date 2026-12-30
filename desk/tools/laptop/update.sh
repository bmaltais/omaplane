#!/usr/bin/env bash
# Fetches the newest omaplane from the main computer (the folder named in `from`, over ssh). What is here stays
# as it is when that computer cannot be reached, or when the new program lacks a library here. A window that is
# open goes on with the version it started with.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
from=$(<"$here/from")
# on the main computer this folder is the newest itself
[ "$from" != "$(hostname):$here" ] || exit 0
next=$here/.next
if ! timeout 60 rsync -a --delete -e 'ssh -o BatchMode=yes -o ConnectTimeout=3' "$from/" "$next/" 2>"$here/update.log"; then
  echo "omaplane: the main computer cannot be reached, staying at $(cat "$here/version")"
  exit 1
fi
if cmp -s "$next/version" "$here/version"; then
  echo "omaplane: up to date, $(cat "$here/version")"
  exit 0
fi
missing=$(ldd "$next/blood/omaplane" 2>&1 | grep 'not found' || true)
if [ -n "$missing" ]; then
  echo "omaplane: the new version needs something this computer lacks; run omarchy update. Staying at $(cat "$here/version")"
  echo "$missing"
  exit 1
fi
# rsync puts each file in place by renaming, so nothing that runs is written over; the version goes last
rsync -a --exclude=/version "$next/" "$here/"
cp "$next/version" "$here/version"
echo "omaplane: updated to $(cat "$here/version")"
