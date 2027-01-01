#!/usr/bin/env bash
# A scene: a hidden session with a home of its own, a desk that takes agents (`--agents all`), the steps of a file
# played on it (`omaplane steps --file`, README "Agents"), and the end. Where a step fails, OUT holds a picture of
# that moment.
#   tools/scene.sh [--look L] [--size WxH[@S]] [--settings FILE] STEPS-FILE OUT
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

if [ -z "${SCENE_INSIDE:-}" ]; then
  look='' size=1440x900 settings=''
  while [ $# -gt 2 ]; do
    case $1 in
    --look) look=$2 ;;
    --size) size=$2 ;;
    --settings) settings=$2 ;;
    *) break ;;
    esac
    shift 2
  done
  [ $# -eq 2 ] || { sed -n 's/^#   //p' "$0" >&2 && exit 2; }
  steps=$(realpath "$1")
  out=$(realpath -m "$2")
  # never a home that holds something: only one that an earlier scene made
  [ ! -e "$out/home" ] || [ -e "$out/home/.scene" ] || { echo "scene: $out/home is not a scene's" >&2 && exit 2; }
  rm -rf "${out:?}/home" "$out/omaplane-failed.png"
  mkdir -p "$out/home/.config/omaplane"
  : >"$out/home/.scene"
  conf=$out/home/.config/omaplane/settings.conf
  if [ -n "$settings" ]; then cp "$settings" "$conf"; else echo 'chooser.asked = On' >"$conf"; fi
  if [ -n "$look" ]; then sed -i '/^look *=/d' "$conf" && echo "look = $look" >>"$conf"; fi
  scale=1
  case $size in *@*) scale=${size#*@} size=${size%@*} ;; esac
  [ -x "$here/../build/desk" ] || "$here/build.sh"
  SCENE_INSIDE=1 LOOK_OUTPUT=$size LOOK_SCALE=$scale exec timeout 200 "$here/headless.sh" "$here/scene.sh" "$steps" "$out"
fi

steps=$1 out=$2
[ "${XDG_RUNTIME_DIR:-}" = "${OMAPLANE_HEADLESS:-none}" ] || { echo "scene: not a hidden session" >&2 && exit 1; }
export HOME=$out/home XDG_CACHE_HOME=$out/home/cache
unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME
cd "$here/.."
build/desk --agents all >"$out/desk.log" 2>&1 &
desk=$!
trap 'kill $desk 2>/dev/null || true' EXIT
for _ in $(seq 100); do
  [ -S "$XDG_RUNTIME_DIR/omaplane-agents/$desk.sock" ] && break
  sleep 0.1
done
timeout 20 "$here/../build/desk" settled 8000 >/dev/null || { echo "scene: no desk: $(tail -3 "$out/desk.log")" >&2 && exit 1; }
cd "$out" && timeout 150 "$here/../build/desk" steps --file "$steps"
