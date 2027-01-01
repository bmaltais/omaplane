#!/usr/bin/env bash
# The runner against apps that paint wrongly: each is made here, packed and run with a file as descriptor 3. No
# windows.
#   tools/canvas-runner.sh
set -u
cd "$(dirname "$0")/.." || exit 1
[ -x build/omaplane-runner ] || ../runner/build.sh build/omaplane-runner || exit 1
dir=$(mktemp -d)
trap 'rm -r "${dir:?}"' EXIT
app=$dir/hostile
mkdir -p "$app/src"
printf 'Package {\n    name: "hostile"\n    caps: []\n    ffi: Ffi { symbols: ["oa_*"] }\n}\n' >"$app/package.blood"
printf 'id = "org.omaplane.sample.hostile"\nname = "Hostile"\nmaker = "omaplane"\nabi = 1\nasks = []\n' >"$app/app.toml"
# the event's line is answered word for word, and painting writes one byte past what it was given when x is 7
cat >"$app/src/lib.blood" <<'APP'
namespace hostile

@export("oa_state_size")
pub fn state_size() -> u32 { 4u32 }

@export("oa_start")
pub fn start(mut s: u32, ev: [u8], mut out: [u8]) -> u32 { echo(ev, mut out) }

@export("oa_event")
pub fn event(mut s: u32, ev: [u8], mut out: [u8]) -> u32 { echo(ev, mut out) }

fn echo(ev: [u8], mut out: [u8]) -> u32 {
    for i in 0..ev.len() { out[i] = ev[i] }
    ev.len().to_u32()
}

@export("oa_paint")
pub fn paint(mut s: u32, x: u32, y: u32, w: u32, h: u32, mut out: [u8]) {
    for i in 0..out.len() { out[i] = 7u8 }
    if x == 7 { out[out.len()] = 1u8 }
}
APP
tools/pack-app.sh "$app" "$dir" >/dev/null 2>"$dir/pack.log" || { tail -20 "$dir/pack.log"; exit 1; }
failed=0
says() { # name, line, what the answer must hold
  truncate -s 0 "$dir/canvas"
  truncate -s 4096 "$dir/canvas"
  local got
  got=$(printf '%s\n' "$2" | timeout 20 build/omaplane-runner "$dir/Hostile.omaplane" 3<>"$dir/canvas")
  if [[ $got == *"$3"* ]]; then echo "  ok: $1"; else echo "  FAILED: $1: $(cut -c1-200 <<<"$got")"; failed=1; fi
}
says "a rectangle inside is painted" '{"paint":{"w":8,"h":8,"rect":[1,1,2,2]}}' '"rect":[1,1,2,2]'
[ "$(tr -cd '\007' <"$dir/canvas" | wc -c)" = 16 ] && echo "  ok: 16 bytes in the canvas" || { echo "  FAILED: the canvas holds other bytes"; failed=1; }
says "a rectangle outside" '{"paint":{"w":8,"h":8,"rect":[1,1,8,2]}}' 'it painted outside its canvas'
says "a size too large" '{"paint":{"w":5000,"h":8,"rect":[0,0,1,1]}}' 'its canvas must be 1 to 4096'
says "a write past its buffer stops in its own memory" '{"paint":{"w":8,"h":8,"rect":[7,0,1,1]}}' '"error"'
[ "$(tr -d '\0' <"$dir/canvas" | wc -c)" = 0 ] && echo "  ok: and nothing reached the canvas" || { echo "  FAILED: bytes in the canvas"; failed=1; }
exit "$failed"
