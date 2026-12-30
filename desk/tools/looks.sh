#!/usr/bin/env bash
# Looks and materials taken up while the desk runs, in one hidden sway, on copies of the shipped files and a
# person's folder of its own: a look of one's own is edited, a material is replaced by a rename as an editor
# saves, a look is broken and mended, the pane of glass is changed under the AI models tab (against stand-in
# commands), a look is removed, and all rests afterwards. What a change means is unit tests (kit/src/shelf_tests).
#   tools/looks.sh [OUT]
# shellcheck disable=SC2329  # the part is run by name, by window.sh's checks
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

entries() { :; }

# the middle of the screen: without the clock above and the words below
shot() { sleep 0.4; grim -g "0,80 1920x820" "$dir/$1.png"; }
differ() { ! cmp -s "$dir/$1.png" "$dir/$2.png" || fail "$3: the picture is the same"; }
same() { cmp -s "$dir/$1.png" "$dir/$2.png" || fail "$3: the picture changed"; }
count() { grep -c -- "$1" "$dir/desk.log" || true; }
# the files have been read this many times
read_anew() {
  holds "read anew ($1)" eval "[ \$(count 'the looks were read anew') -ge $1 ]"
  settle
}
# as an editor that writes beside the file and renames over it
saved() { printf '%b' "$2" >"$1.tmp"; mv "$1.tmp" "$1"; }

part_live() {
  local own=$XDG_CONFIG_HOME/omaplane looks=$dir/looks bin=$dir/bin name x px pw frames_at ticks_at
  cp -R ../looks "$looks"
  mkdir -p "$own/looks" "$own/materials" "$bin"
  # stand-ins for the model tools, so that the tab of glass is there and nothing real is asked
  for name in omarchy omarchy-models omarchy-local-ai startdgx omarchy-agent-usage-update; do
    cat >"$bin/$name" <<'STAND'
#!/bin/sh
case "$(basename "$0") $1" in
  "omarchy-local-ai status") echo '{"models": {"small": {"recipe": "small", "name": "Small Talker", "kind": "text", "unit": "active", "fits": true, "fit_reason": "", "error": ""}}, "vram_free_gib": 15.4, "vram_total_gib": 24.0}' ;;
  "startdgx hosts") echo '{}' ;;
esac
STAND
    chmod +x "$bin/$name"
  done
  unset OMARCHY_PATH
  export PATH="$bin:$PATH" OMAPLANE_MODELS=1 XDG_STATE_HOME=$dir/state
  for name in omarchy omarchy-local-ai startdgx; do
    [ "$(command -v "$name")" = "$bin/$name" ] || { fail "$name is not the stand-in"; return 0; }
  done
  printf 'look = Mine\nmodels.glass = On\n' >"$own/settings.conf"
  printf 'base = moulded\n' >"$own/looks/mine.toml"

  build/desk --stats --check-views --values "$looks" >"$dir/desk.log" 2>&1 &
  desk=$!
  await "the start" state "look Mine "
  await "the tab of the models" models 'shown true t 1.0 '
  point "to 1500 700"
  settle
  shot start

  # a look of one's own is offered with the shipped ones
  point "to 300 700"
  point rdown
  point rup
  await "the ground's menu" menu '[row Look '
  local mx my
  read -r mx my <<<"$(last menu | sed -n 's/.*\[row Look \([0-9]*\),\([0-9]*\)\].*/\1 \2/p')"
  point "to $mx $my"
  await "one's own look in it" menu '[sub Mine '
  wtype -s 100 -k Escape
  wtype -s 100 -k Escape
  await "the menu closes" menu 'open false'
  point "to 1500 700"
  settle
  shot start

  # written in place, and on the screen within about half a second
  local before t0 ms
  before=$(frames)
  t0=$(date +%s%N)
  printf 'base = moulded\n[day]\nambient = 0.25\n[plastic]\ngloss = 0.9\n' >"$own/looks/mine.toml"
  for _ in $(seq 200); do
    [ "$(frames)" = "$before" ] || break
    sleep 0.01
  done
  ms=$((($(date +%s%N) - t0) / 1000000))
  say "a changed look drawn after $ms ms"
  [ "$ms" -lt 800 ] || fail "a changed look took $ms ms"
  read_anew 1
  shot look
  differ start look "a changed look"

  # a material, replaced by a rename
  saved "$own/materials/plastic.toml" 'day_r = 0.8\nday_g = 0.3\nday_b = 0.2\nnight_r = 0.3\nnight_g = 0.1\nnight_b = 0.1\n'
  read_anew 2
  shot material
  differ look material "a changed material"

  # broken: said with its line, and the last good one stays
  printf 'base = moulded\n[day]\nambient = \n' >"$own/looks/mine.toml"
  logged "a broken look is not said" "$dir/desk.log" 'looks/mine.toml:3: not a section or a number.*the last good one stays'
  settle
  grim "$dir/broken-said.png"
  shot broken
  same material broken "a broken look"
  # another file changes meanwhile: not said again
  saved "$own/materials/velvet.toml" 'gloss = 0.1\n'
  sleep 0.6
  [ "$(count 'looks/mine.toml:3')" = 1 ] || fail "said $(count 'looks/mine.toml:3') times"

  # mended
  saved "$own/looks/mine.toml" 'base = moulded\n[day]\nambient = 0.9\n'
  holds "mended is taken up" eval 'sleep 0.4; shot mended; ! cmp -s "$dir/broken.png" "$dir/mended.png"'
  settle

  # the pane of glass, under the open tab
  read -r px pw <<<"$(last models | sed -n 's/.* panel \([0-9]*\),[0-9]*,\([0-9]*\),.*/\1 \2/p')"
  x=$((px + pw / 2))
  click "$x" 12
  await "the tab opens" models 'open true far 1.0 '
  point "to 1500 700"
  settle
  shot glass
  cp "$looks/materials/glass-pane.toml" "$own/materials/glass-pane.toml"
  saved "$own/materials/glass-pane.toml" 'blur = 40\nday_r = 1.0\nday_g = 0.4\nday_b = 0.4\nbend = 60\nrim = 30\n'
  holds "a changed pane is taken up" eval 'sleep 0.4; shot pane; ! cmp -s "$dir/glass.png" "$dir/pane.png"'
  settle
  rm "$own/materials/glass-pane.toml"
  holds "the shipped pane is back" eval 'sleep 0.4; shot shipped; cmp -s "$dir/glass.png" "$dir/shipped.png"'
  wtype -s 100 -k Escape
  await "the tab closes" models 'open false '
  settle

  # removed: its base is shown
  rm "$own/looks/mine.toml"
  logged "a removed look is not said" "$dir/desk.log" 'the look Mine is gone: Moulded is shown'
  settle

  # at rest nothing is read and nothing drawn, though the desk writes files of its own beside them
  sleep 5.5
  frames_at=$(frames)
  ticks_at=$(awk '{ print $14 + $15 }' "/proc/$desk/stat")
  name=$(count 'the looks were read anew')
  touch "$own/other.conf"
  sleep 4
  say "at rest: $(($(frames) - frames_at)) pictures, $(($(awk '{ print $14 + $15 }' "/proc/$desk/stat") - ticks_at)) hundredths of a second of processor in 4 s"
  [ $(($(frames) - frames_at)) -le 1 ] || fail "drawn at rest"
  [ "$(count 'the looks were read anew')" = "$name" ] || fail "read for no change"

  # a broken own look never keeps the desk from starting
  stop
  printf 'base = moulded\n[day\n' >"$own/looks/mine.toml"
  printf 'look = Mine\n' >"$own/settings.conf"
  build/desk --stats --check-views --values "$looks" >"$dir/desk.log" 2>&1 &
  desk=$!
  await "a start with a broken look" state "look Mine "
  logged "not said at the start" "$dir/desk.log" 'looks/mine.toml:2.*shown until it is mended'
  settle
  grim "$dir/broken-start.png"
  # mended, it is the look in use
  saved "$own/looks/mine.toml" 'base = moulded\n[day]\nambient = 0.3\n'
  read_anew 1
  grim "$dir/mended-start.png"
}

checks looks "$@" -- live
