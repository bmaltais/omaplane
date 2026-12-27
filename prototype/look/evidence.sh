#!/usr/bin/env bash
# Regenerates everything in out/ and index.html, offscreen. Nothing appears on the screen.
set -euo pipefail
cd "$(dirname "$0")"
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY
mkdir -p out/cycles out/standard out/video
nice cargo build --release
blender -b -P scene.py -- export
timeout 1800 blender -b -P scene.py -- stills 128
timeout 600 ./target/release/look stills
timeout 900 ./target/release/look video
for t in day night; do
  for pair in "rt-climate-$t climate-B-$t" "video-B-$t videolight-B-$t" "video-C-$t videolight-C-$t"; do
    read -r from to <<<"$pair"
    ffmpeg -y -loglevel error -framerate 24 -i "out/frames/$from/%04d.png" -c:v libx264 -crf 17 -preset slow -pix_fmt yuv420p -movflags +faststart "out/video/$to.mp4"
  done
done
kit=${NEU_KIT:-$HOME/github/neumorphism-ui/assets}
for t in light dark; do
  ffmpeg -y -loglevel error -i "$kit/preview-kit-$t.png" -vf crop=1064:808:118:1214 "out/standard/input-$t.png"
done
timeout 1500 python3 tools/bench.py
python3 tools/contrast.py
timeout 600 ./target/release/look simple
# levels 4-6: tools/bench_simple.py shots|dial|4k|window|rest LEVEL (results in out/bench_simple.json)
python3 tools/page.py
