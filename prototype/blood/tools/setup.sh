#!/usr/bin/env bash
# What the build and its checks need beside the system's own, under ~/.local/share/omaplane-blood: Blood 0.0.25
# from its release, naga (WGSL to SPIR-V) through cargo, and the Vulkan validation layer. Run again any time.
set -euo pipefail
root=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}
blood_url=https://github.com/anomalyco/blood/releases/download/v0.0.25
# Arch's validation layer, for tools/validate.sh only, unpacked and not installed (it uses the system's
# spirv-tools); the digest is the one in Arch's package database
vvl=vulkan-validation-layers-1.4.370.0-1-x86_64.pkg.tar.zst
vvl_url=https://archive.archlinux.org/packages/v/vulkan-validation-layers
vvl_sha=9601d0e3afed463c1bc5e2bfdc6868116eaaf7d7c9fb810e6dc26dd1e4b3288c
# the Rust prototype's naga (../values/Cargo.lock)
naga_version=30.0.2
mkdir -p "$root/dl"
if [ ! -x "$root/blood/blood" ]; then
  tar=blood-0.0.25-linux-x86_64.tar.gz
  (cd "$root/dl" && curl -fsSLO "$blood_url/$tar" && curl -fsSLO "$blood_url/SHA256SUMS.txt" &&
    grep " $tar\$" SHA256SUMS.txt | sha256sum -c -)
  mkdir -p "$root/blood" && tar -xzf "$root/dl/$tar" -C "$root/blood" && rm "$root/dl/$tar"
fi
if [ "$("$root/naga/bin/naga" --version 2>/dev/null)" != "$naga_version" ]; then
  nice cargo install naga-cli --version "=$naga_version" --locked --root "$root/naga"
fi
if [ ! -f "$root/validation/usr/lib/libVkLayer_khronos_validation.so" ]; then
  (cd "$root/dl" && curl -fsSLO "$vvl_url/$vvl" && echo "$vvl_sha  $vvl" | sha256sum -c -)
  mkdir -p "$root/validation" && bsdtar -xf "$root/dl/$vvl" -C "$root/validation" && rm "$root/dl/$vvl"
fi
echo "blood: $root/blood/blood"
