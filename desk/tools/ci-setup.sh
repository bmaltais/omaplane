#!/usr/bin/env bash
# What the build and the unit tests need, in a bare Arch container (.github/workflows/release.yml).
set -euo pipefail
pacman -Syu --noconfirm --needed base-devel git clang rust libarchive wayland wayland-protocols libxkbcommon libdrm \
  vulkan-headers vulkan-icd-loader harfbuzz freetype2 fontconfig librsvg cairo glib2 adwaita-fonts zip
