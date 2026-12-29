#!/usr/bin/env bash
# The settings in Blood against the Rust, all in one go: check, lint and test; the table (ids, words, ranges,
# the defaults of the four looks) and 27 searches against the Rust's own settings.rs; presets saved by each and
# loaded by the other, the files byte for byte; pictures after five changes and of each other's presets, by
# tools/compare.sh's measure. Offscreen only. Pictures go to build/settings.
#   tools/settings.sh
# REF_COMMIT (ff3a81a): the Rust whose settings are the reference. RUST: a built values-proto that draws what
# this folder draws, for the pictures; without it the one built in ../values, else ../values is built into
# build/rust-here.
set -euo pipefail
cd "$(dirname "$0")/.."
start=$SECONDS
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
ref_commit=${REF_COMMIT:-ff3a81a}
out=build/settings
mkdir -p "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

tools/build.sh >"$tmp/build.log" 2>&1 || { cat "$tmp/build.log"; exit 1; }

# side by side: the checks of the code, the oracle, the Rust that draws
(
  { "$blood" check && "$blood" lint && nice "$blood" test; } >"$tmp/code.log" 2>&1 || { touch "$tmp/code.bad"; }
) &
(
  git -C .. archive "$ref_commit" -- values/src values/sets | tar -x -C "$tmp"
  src=$tmp/values/src
  mkdir -p "$tmp/oracle"
  cp "$src"/{settings,look,sets,colour}.rs tools/settings-oracle.rs "$tmp/oracle/"
  { echo '#[derive(Clone, Copy)]'; sed -n '/^pub struct Habit/,/^}/p;/^impl Default for Habit/,/^}/p' "$src/app.rs" | grep -v '^#'; } >"$tmp/oracle/habit.rs"
  CARGO_MANIFEST_DIR=$tmp/values nice rustc --edition 2024 -A warnings "$tmp/oracle/settings-oracle.rs" -o "$tmp/the-oracle"
) &
oracle_job=$!
rust=${RUST:-}
[ -n "$rust" ] || [ ! -x ../values/target/release/values-proto ] || rust=$PWD/../values/target/release/values-proto
if [ -z "$rust" ]; then
  CARGO_TARGET_DIR=$PWD/build/rust-here/target nice cargo build --release --offline --manifest-path ../values/Cargo.toml --bin values-proto >"$tmp/cargo.log" 2>&1 \
    || { cat "$tmp/cargo.log"; exit 1; }
  rust=$PWD/build/rust-here/target/release/values-proto
fi
wait "$oracle_job"
oracle() { "$tmp/the-oracle" "$PWD/../values" "$@"; }
# the Blood program, with no presets folder unless one is named after
desk() { timeout 60 build/desk --demo-sound --presets "$tmp/none" "$@"; }

# Settings Blood has and the Rust does not, all of them here; their rows and finds are left out of what is
# compared, and each must be in Blood's table and not in the Rust's.
blood_only=(app.shadows app.shells app.flight console.at_start pointer.lies cube.colour cube.brightness cube.reach cube.speed cube.shape cube.paused)
# and the groups that are Blood's alone
blood_groups=(cube)
printf '%s\n' "${blood_only[@]}" "${blood_groups[@]/#/group:}" >"$tmp/blood-only"
# a list or a search without them
shared() { awk -F'\t' 'NR == FNR { only[$1]; next } !($1 in only) && !($1 == "group" && ("group:" $2) in only)' "$tmp/blood-only" -; }

bad=0
same() { # what, a, b
  if cmp -s "$2" "$3"; then
    echo "same: $1 ($(wc -l <"$2") lines)"
  else
    echo "DIFFERENT: $1"
    diff "$2" "$3" | head -10
    bad=1
  fi
}

# the table: every row, group, range and the four looks' values
oracle list >"$tmp/rust.list"
desk --list >"$tmp/blood.all"
for id in "${blood_only[@]}"; do
  if ! grep -qxF "$id" <(cut -f1 "$tmp/blood.all") || grep -qxF "$id" <(cut -f1 "$tmp/rust.list"); then
    echo "DIFFERENT: $id is listed as Blood's alone, and is not"
    bad=1
  fi
done
shared <"$tmp/blood.all" >"$tmp/blood.list"
same "the table and the defaults of the four looks" "$tmp/rust.list" "$tmp/blood.list"

# set values: snapped to their steps and kept in their ranges, said and marked as changed
changed=(key.rest=10.3 overall.depth=137 overall.light_height=90 overall.light_direction=44 menu.tint=33 menu.lift=7
  app.accent=3 glow.day=7 plastic.gloss=0.33 glass.tint=0.155 tray.floor=-30 dial.dome=-2.3 use.glass=0 accent.slider=2 glow.night_tint=3)
args=()
for c in "${changed[@]}"; do args+=(--change "$c"); done
oracle list "${changed[@]}" >"$tmp/rust.changed"
desk "${args[@]}" --list 2>"$tmp/blood.said" | shared >"$tmp/blood.changed"
same "after ${#changed[@]} changes" "$tmp/rust.changed" "$tmp/blood.changed"

words=(shadow softer blur dark "color switch" colour round corner hover press glass velvet menu sun height "deeper tray"
  shiny button "dial knob" "slider width" "parts keys" outline 3d COLOUR "  lip   rounder " "nothing-like-this" "")
: >"$tmp/rust.find"
: >"$tmp/blood.find"
found=0
for w in "${words[@]}"; do
  { echo "== $w"; oracle find "$w"; } >>"$tmp/rust.find"
  { echo "== $w"; desk --find "$w" | shared; } >>"$tmp/blood.find"
  found=$((found + 1))
done
same "$found searches" "$tmp/rust.find" "$tmp/blood.find"

# presets: each saves the same changes; the files are the same, and each loads the other's to the same numbers
five=(overall.light_direction=60 key.rest=10 tray.floor=-8 overall.corners=150 glow.day=40.2 plastic.gloss=0.35)
args=()
for c in "${five[@]}"; do args+=(--change "$c"); done
for base in moulded:1 keycaps:2; do
  name="Mine Café ${base%:*}"
  # a setting of Blood's own is changed too: it is the person's, so no preset file holds it
  timeout 60 build/desk --demo-sound --presets "$tmp/by-blood" --set "${base#*:}" "${args[@]}" --change app.shadows=20 --save "$name" 2>>"$tmp/blood.said"
  oracle save "$tmp/by-rust" "$name" "${base%:*}" "${five[@]}" >>"$tmp/rust.said"
done
if diff -r "$tmp/by-blood" "$tmp/by-rust" >/dev/null; then
  echo "same: preset files written by each ($(find "$tmp/by-blood" -type f | wc -l))"
else
  echo "DIFFERENT: preset files"
  diff -r "$tmp/by-blood" "$tmp/by-rust" | head
  bad=1
fi
for name in "Mine Café moulded" "Mine Café keycaps"; do
  for by in blood rust; do
    oracle load "$tmp/by-$by" "$name" >"$tmp/rust.numbers"
    timeout 60 build/desk --demo-sound --presets "$tmp/by-$by" --preset "$name" --numbers >"$tmp/blood.numbers" 2>>"$tmp/blood.said"
    same "'$name' saved by $by, loaded by both" "$tmp/rust.numbers" "$tmp/blood.numbers"
  done
done

# pictures: as tools/compare.sh, without lettering equal to 1 of 255; with it, only the title's few pixels
picture() { # name, rust options, blood options, "" or --no-text
  local id=$1${4:+-notext}
  # shellcheck disable=SC2086
  # once more if the card was full (other work on the machine)
  eval "timeout 60 \"\$rust\" --view desk --no-tuner $2 $4 --shot \"$out/rust-$id.png\"" >/dev/null 2>&1 \
    || { sleep 3; eval "timeout 60 \"\$rust\" --view desk --no-tuner $2 $4 --shot \"$out/rust-$id.png\"" >/dev/null; }
  eval "timeout 60 build/desk --demo-sound $3 $4 --shot \"$out/blood-$id.png\"" >/dev/null 2>>"$tmp/blood.said"
  local who
  for who in rust blood; do magick "$out/$who-$id.png" -alpha off -fill black -draw "rectangle 396,6 1900,30" "$tmp/$who-$id.png"; done
  magick "$tmp/rust-$id.png" "$tmp/blood-$id.png" -compose difference -composite -separate -evaluate-sequence max "$tmp/max-$id.png"
  magick "$tmp/max-$id.png" -format '%[fx:round(maxima*255)]' info: >"$tmp/largest-$id"
  magick "$tmp/max-$id.png" -threshold 0.5% -format '%[fx:round(mean*w*h)]' info: >"$tmp/over1-$id"
  magick "$tmp/max-$id.png" -threshold 0.9% -format '%[fx:round(mean*w*h)]' info: >"$tmp/over2-$id"
}
options() { # --num or --change, ID=V...
  local flag=$1 c
  shift
  for c in "$@"; do printf ' %s %s' "$flag" "$c"; done
}
a=(overall.light_direction=60 key.rest=10 tray.floor=-8 overall.corners=150 app.night=1)
b=(dial.dome=4 overall.depth=130 glow.day=40 app.accent=3 use.glass=0)
c=(overall.softness=200 tray.lip=4 panel.rest=16 ink.edge_line=60 use.velvet=1)
none="--presets \"$tmp/none\""
cases=(
  "five-moulded|$none --set 1$(options --num "${a[@]}")|$none --set 1$(options --change "${a[@]}")"
  "five-recessed|$none --set 4$(options --num "${b[@]}")|$none --set 4$(options --change "${b[@]}")"
  "five-low|$none --set 3 --night$(options --num "${c[@]}")|$none --set 3 --night$(options --change "${c[@]}")"
  "preset-by-blood|--presets \"$tmp/by-blood\" --set 6|--presets \"$tmp/by-blood\" --preset \"Mine Café moulded\""
  "preset-by-rust|--presets \"$tmp/by-rust\" --set 5|--presets \"$tmp/by-rust\" --preset \"Mine Café keycaps\""
)
# Rust's --set 5 is the first of the user's presets by file name (keycaps), 6 the next
for case in "${cases[@]}"; do
  IFS='|' read -r name r bl <<<"$case"
  for kind in "" --no-text; do
    while [ "$(jobs -rp | wc -l)" -ge 2 ]; do wait -n || true; done
    picture "$name" "$r" "$bl" "$kind" &
  done
done
wait
for case in "${cases[@]}"; do
  name=${case%%|*}
  if [ -s "$tmp/over2-$name" ] && [ -s "$tmp/over2-$name-notext" ]; then
    printf 'picture %-16s without lettering %s apart, with it %s apart at %s pixels (>2)\n' "$name" \
      "$(cat "$tmp/largest-$name-notext")" "$(cat "$tmp/largest-$name")" "$(cat "$tmp/over2-$name")"
    # five-low: two pixels of the tray's far edge, 4 apart: one MSAA sample of an edge. Blood at b76fc99 has the
    # same from a set file holding these numbers, so it is the drawing's, not the settings'.
    allowed=0
    [ "$name" != five-low ] || allowed=2
    { [ "$(cat "$tmp/over1-$name-notext")" -le "$allowed" ] && [ "$(cat "$tmp/over2-$name")" -le 40 ]; } || { echo "DIFFERENT: picture $name"; bad=1; }
  else
    echo "DIFFERENT: no picture of $name"
    bad=1
  fi
done

wait
if [ -e "$tmp/code.bad" ]; then
  echo "DIFFERENT: check, lint or test:"
  tail -30 "$tmp/code.log"
  bad=1
else
  echo "clean: check, lint, test ($(grep -o 'passed=[0-9]*' "$tmp/code.log" | tail -1))"
fi
echo "$((SECONDS - start)) s, pictures in $out"
exit "$bad"
