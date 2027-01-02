#!/usr/bin/env bash
# The Arch package of a release: builds the desk and packs it with what it reads at run time and the notices of what
# it is made with, as build/omaplane-VERSION-1-x86_64.pkg.tar.zst and its .sha256. Needs what README.md's "Repeat"
# says, and makepkg.
#   tools/package.sh VERSION      # 0.1.0
set -euo pipefail
cd "$(dirname "$0")/.."
export OMAPLANE_VERSION=${1:?tools/package.sh VERSION}
root=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}
tools/build.sh --release
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export OMAPLANE_STAGE=$tmp/stage PKGDEST=$tmp/out BUILDDIR=$tmp/build
lib=$OMAPLANE_STAGE/usr/lib/omaplane
notices=$OMAPLANE_STAGE/usr/share/licenses/omaplane
mkdir -p "$lib/looks" "$notices/blood" "$PKGDEST" "$BUILDDIR" "$tmp/recipe"
install -m755 build/desk "$lib/omaplane"
install -m644 build/omarchy-menu.js build/a11y.py "$lib/"
# the runner of .omaplane apps and the licence of the engine in it; a release without it is no release
install -m755 build/omaplane-runner "$lib/"
# the program of an app's terminal
install -m755 build/omaplane-terminal "$lib/"
# the everyday apps, a file each with its own notices in it; the person's copy in ~/Applications goes before one of
# these (src/bundle_list.blood)
for app in calculator characters ebb markdown paint radio terminal text-editor; do tools/pack-app.sh "../apps/$app" "$lib/apps-included"; done
install -Dm644 ../runner/LICENSE-wasmtime -t "$notices/wasmtime"
install -Dm755 -t "$lib/omarchy-ask" build/omarchy-ask/omarchy-menu-select build/omarchy-ask/omarchy-menu-input
install -m644 build/omarchy-ask/.omaplane-ask "$lib/omarchy-ask/"
# System Monitor's reader
install -m755 build/omaplane-monitor "$lib/"
# the reader of PDFs, its engine taken from sanguina, and the notices of the fonts and names in it
install -m755 build/omaplane-pdf "$lib/"
install -Dm644 ../pdf/LICENSE ../pdf/THIRD-PARTY-NOTICES.md -t "$notices/sanguina"
# beside the program: what Update in the settings runs, and the version it compares with (src/release_run.blood)
install -m644 ../install.sh "$lib/"
echo "$OMAPLANE_VERSION" >"$lib/version"
# every folder of the looks, so that a new one is not forgotten
looks=(../looks/*/)
cp -R "${looks[@]%/}" ../looks/wash*.toml "$lib/looks/"
# loaded by the person's own key bindings, if they want it
install -Dm644 hypr/omaplane.lua -t "$OMAPLANE_STAGE/usr/share/omaplane/hypr"
# put in ~/.local/bin by the person's switch or install.sh keys
install -Dm644 hypr/open-inside.sh -t "$OMAPLANE_STAGE/usr/share/omaplane/hypr"
install -Dm755 tools/package/omaplane "$OMAPLANE_STAGE/usr/bin/omaplane"
install -Dm644 tools/package/omaplane.desktop -t "$OMAPLANE_STAGE/usr/share/applications"
install -Dm644 tools/package/omaplane.svg -t "$OMAPLANE_STAGE/usr/share/icons/hicolor/scalable/apps"
install -m644 ../LICENSE "$notices/"
# Selawik (SIL OFL, unchanged, from github.com/microsoft/Selawik 1.01), which a look is written in
install -Dm644 ../looks/fonts/selawik/LICENSE.txt "$notices/selawik/LICENSE.txt"
install -Dm644 ../looks/icons/fluent/LICENSE "$notices/fluent-system-icons/LICENSE"
install -m644 "$root"/blood/{LICENSE,THIRD-PARTY-NOTICES.md,UNICODE-LICENSE.txt} "$notices/blood/"
# the terminal's screen and shell are Blood's own packages, under Blood's licence above
printf '%s\n' "omaplane's terminal uses Blood's packages vt and pty, MIT licence (../blood/LICENSE):" 'https://github.com/anomalyco/blood' >"$notices/blood/vt-pty.txt"
# the text of the editor, taken from Scarlet
install -Dm644 ../text/LICENSE "$notices/scarlet/LICENSE"
# the text shaders' notice, which their licence asks to go along
sed -n '1,/^$/p' ../engine/shaders/slug.wgsl | sed 's|^// \{0,1\}||' >"$notices/slug.txt"
grep -q 'Copyright (c) 2017 Eric Lengyel' "$notices/slug.txt" || { echo "package: the notice of slug.wgsl is not found" >&2; exit 1; }
cp tools/package/PKGBUILD "$tmp/recipe/"
as=()
if [ "$(id -u)" = 0 ]; then # makepkg refuses root, which a container's build is
  chown -R nobody "$tmp"
  as=(runuser -u nobody --)
fi
(cd "$tmp/recipe" && "${as[@]}" env HOME="$tmp" PKGEXT=.pkg.tar.zst makepkg --force --nodeps)
name=omaplane-$OMAPLANE_VERSION-1-x86_64.pkg.tar.zst
cp "$PKGDEST/$name" build/
(cd build && sha256sum "$name" >"$name.sha256" && cat "$name.sha256")
