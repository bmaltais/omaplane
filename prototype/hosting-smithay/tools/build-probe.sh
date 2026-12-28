#!/usr/bin/env bash
# Builds the test probe (screen capture and input injection in a headless sway) into target/probe.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
out=$here/../target/probe-build; mkdir -p "$out"; cd "$out"
gen=()
for p in wlr-screencopy-unstable-v1 wlr-virtual-pointer-unstable-v1 virtual-keyboard-unstable-v1; do
  xml=$(find ~/.cargo/registry/src -name "$p.xml" -print -quit)
  wayland-scanner client-header "$xml" "$p.h"; wayland-scanner private-code "$xml" "$p.c"
  gcc -c "$p.c" -o "$p.o"; gen+=("$p.o")
done
# shellcheck disable=SC2046  # pkg-config prints several flags
g++ -std=c++20 -O2 -I. "$here/probe.cpp" "${gen[@]}" -o ../probe $(pkg-config --cflags --libs wayland-client xkbcommon)
