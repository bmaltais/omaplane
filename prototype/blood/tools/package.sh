#!/usr/bin/env bash
# The package of a release: builds the desk and packs it with what it reads at run time and the notices of what it
# is made with, as build/omaplane-VERSION-x86_64.tar.gz and its .sha256. Needs what README.md's "Repeat" says.
#   tools/package.sh VERSION
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:?tools/package.sh VERSION}
root=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}
tools/build.sh --release
name=omaplane-$version-x86_64
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
to=$tmp/$name
mkdir -p "$to/blood" "$to/values" "$to/notices/blood"
install -m755 build/desk "$to/blood/omaplane"
cp -r ../values/sets ../values/materials "$to/values/"
install -m755 tools/package-start.sh "$to/omaplane"
cp "$root"/blood/{LICENSE,THIRD-PARTY-NOTICES.md,UNICODE-LICENSE.txt} "$to/notices/blood/"
# the text shaders' notice, which their licence asks to go along
sed -n '1,/^$/p' ../values/src/slug.wgsl | sed 's|^// \{0,1\}||' >"$to/notices/slug.txt"
grep -q 'Copyright (c) 2017 Eric Lengyel' "$to/notices/slug.txt" || { echo "package: the notice of slug.wgsl is not found" >&2; exit 1; }
echo "$version ($(git log -1 --format=%h))" >"$to/VERSION"
tar -C "$tmp" --owner=0 --group=0 --sort=name -czf "build/$name.tar.gz" "$name"
(cd build && sha256sum "$name.tar.gz" >"$name.tar.gz.sha256" && cat "$name.tar.gz.sha256")
