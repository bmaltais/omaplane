#!/usr/bin/env bash
# Blood 0.0.25 and wgpu-native 29.0.1.1 from their release files, unpacked under ~/.local/share/omaplane-blood
# (and copies the library into prototype/blood/vendor, which git ignores). Run again any time.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
root=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}
blood_url=https://github.com/anomalyco/blood/releases/download/v0.0.25
wgpu_url=https://github.com/gfx-rs/wgpu-native/releases/download/v29.0.1.1
wgpu_zip=wgpu-linux-x86_64-release.zip
# Arch's validation layer, for tools/validate.sh only, unpacked and not installed (it uses the system's
# spirv-tools); the digest is the one in Arch's package database
vvl=vulkan-validation-layers-1.4.370.0-1-x86_64.pkg.tar.zst
vvl_url=https://archive.archlinux.org/packages/v/vulkan-validation-layers
vvl_sha=9601d0e3afed463c1bc5e2bfdc6868116eaaf7d7c9fb810e6dc26dd1e4b3288c
# the Rust prototype's naga (../values/Cargo.lock)
naga_version=30.0.2
# the release asset's digest as GitHub lists it; wgpu-native publishes no checksum file
wgpu_sha=95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a
mkdir -p "$root/dl"
if [ ! -x "$root/blood/blood" ]; then
  tar=blood-0.0.25-linux-x86_64.tar.gz
  (cd "$root/dl" && curl -fsSLO "$blood_url/$tar" && curl -fsSLO "$blood_url/SHA256SUMS.txt" &&
    grep " $tar\$" SHA256SUMS.txt | sha256sum -c -)
  mkdir -p "$root/blood" && tar -xzf "$root/dl/$tar" -C "$root/blood" && rm "$root/dl/$tar"
fi
if [ ! -f "$root/wgpu/lib/libwgpu_native.a" ]; then
  (cd "$root/dl" && curl -fsSLO "$wgpu_url/$wgpu_zip" && echo "$wgpu_sha  $wgpu_zip" | sha256sum -c -)
  mkdir -p "$root/wgpu" && unzip -q -o "$root/dl/$wgpu_zip" -d "$root/wgpu" && rm "$root/dl/$wgpu_zip"
fi
if [ "$("$root/naga/bin/naga" --version 2>/dev/null)" != "$naga_version" ]; then
  nice cargo install naga-cli --version "=$naga_version" --locked --root "$root/naga"
fi
if [ ! -f "$root/validation/usr/lib/libVkLayer_khronos_validation.so" ]; then
  (cd "$root/dl" && curl -fsSLO "$vvl_url/$vvl" && echo "$vvl_sha  $vvl" | sha256sum -c -)
  mkdir -p "$root/validation" && bsdtar -xf "$root/dl/$vvl" -C "$root/validation" && rm "$root/dl/$vvl"
fi
# Blood reads only a package's own regular files, so these are copies, not links
rm -rf "$here/vendor"
mkdir -p "$here/vendor/wgpu/static" "$here/vendor/wgpu/include/webgpu"
cp "$root"/wgpu/include/webgpu/*.h "$here/vendor/wgpu/include/webgpu/"
cp "$root/wgpu/lib/libwgpu_native.a" "$here/vendor/wgpu/static/"
echo "blood: $root/blood/blood"
