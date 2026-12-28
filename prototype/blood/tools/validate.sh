#!/usr/bin/env bash
# Runs a command with the Khronos validation layer and its synchronisation checks, from
# ~/.local/share/omaplane-blood/validation (the Arch package vulkan-validation-layers, unpacked, not
# installed). Its messages go to the command's standard output; fails when there is one.
#   tools/validate.sh COMMAND...
set -euo pipefail
v=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/validation/usr
[ -f "$v/lib/libVkLayer_khronos_validation.so" ] || { echo "no validation layer under $v" >&2; exit 2; }
log=$(mktemp)
trap 'rm -f "$log"' EXIT
status=0
VK_LAYER_PATH=$v/share/vulkan/explicit_layer.d LD_LIBRARY_PATH=$v/lib VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation \
  VK_LAYER_VALIDATE_SYNC=1 "$@" 2>&1 | tee "$log" || status=$?
n=$(grep -c 'Validation \(Error\|Warning\)\|VUID-\|SYNC-' "$log" || true)
echo "validation messages: $n"
[ "$status" = 0 ] && [ "$n" = 0 ]
