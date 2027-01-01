#!/usr/bin/env bash
# Looks and materials taken up while the desk runs, in one hidden sway, on copies of the shipped files and a
# person's folder of its own: a look of one's own is edited, a material is replaced by a rename as an editor
# saves, a look is broken and mended, the pane of glass is changed under the AI models tab (against stand-in
# commands), a look of glass panes is changed under an open menu, a look is removed, and all rests afterwards. Then: a look with colours of its own, a shipped look's
# file taken away, and no look file at all. Beside it, a material's folder of made pictures: shown, changed,
# broken, mended, removed. A window on pictured ground is moved and resized: its frame keeps its own grain. What a
# change means is unit tests (kit/src/shelf_tests, theme_tests, pictured_tests).
#   tools/looks.sh [OUT]
# the part is run by name, by window.sh's checks, and what `holds` is given to eval is expanded then
# shellcheck disable=SC2329,SC2016
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
keeper=("${no_keeper[@]}")

entries() {
  entry test-term Terminal 'foot -o csd.preferred=none -o pad=0x0 -o resize-by-cells=no -W 60x20 sleep 600'
}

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

  # a look whose panes are glass: drawn so, another glass and no glass taken up while it runs
  saved "$own/looks/mine.toml" 'base = glass\n'
  sleep 0.6
  settle
  point "to 300 400"
  point rdown
  point rup
  # Glass lists the Mac's own rows on the ground: the look is chosen at the sign
  await "the ground's menu" menu '[row Change Wallpaper'
  settle
  shot pane-menu
  saved "$own/materials/glass-menu.toml" 'day_r = 1.0\nday_g = 0.4\nday_b = 0.4\n'
  holds "a pane's glass is taken up" eval 'sleep 0.4; shot pane-other; ! cmp -s "$dir/pane-menu.png" "$dir/pane-other.png"'
  settle
  rm "$own/materials/glass-menu.toml"
  holds "the shipped glass is back" eval 'sleep 0.4; shot pane-back; cmp -s "$dir/pane-menu.png" "$dir/pane-back.png"'
  saved "$own/looks/mine.toml" 'base = glass\n[see-through]\nmenus = 0\n'
  holds "a solid menu is taken up" eval 'sleep 0.4; shot pane-solid; ! cmp -s "$dir/pane-menu.png" "$dir/pane-solid.png"'
  wtype -s 100 -k Escape
  wtype -s 100 -k Escape
  await "the menu closes" menu 'open false'
  point "to 1500 700"
  settle
  rests "at rest with tabs and a dock of glass"
  saved "$own/looks/mine.toml" 'base = moulded\n[day]\nambient = 0.9\n'
  sleep 0.6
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
  # what the desk complained of is kept beside its state, each line with its time
  holds "complaints are kept" eval 'grep -q "^20..-..-.. ..:..:.. desk: the looks were read anew" "$XDG_STATE_HOME/omaplane/desk.log"'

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

  files_case "$looks" "$own"
}

# the ground at the left alone, which the material covers too: what is said of a broken one comes in the middle
side() { sleep 0.4; grim -g "0,80 600x700" "$dir/$1.png"; }

# a material's folder of small pictures, made here: stripes, their normals and their roughness. With a second
# word the colour is mottled, so that no two places of it look alike
material() { # folder [mottled]
  python3 -I - "$@" <<'PNG'
import struct, sys, zlib
w, h = 64, 64
def png(path, pixel):
    rows = b"".join(b"\0" + bytes(c for x in range(w) for c in pixel(x, y)) for y in range(h))
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
png(sys.argv[1] + "/planks_diff_1k.png", lambda x, y: (190, 120, 60) if x // 8 % 2 else (90, 50, 20))
png(sys.argv[1] + "/planks_nor_gl_1k.png", lambda x, y: (200, 128, 220) if x // 8 % 2 else (56, 128, 220))
png(sys.argv[1] + "/planks_rough_1k.png", lambda x, y: (90, 90, 90))
if len(sys.argv) > 2:
    spot = lambda x, y: 40 + ((x // 4) * 97 + (y // 4) * 57 + (x // 4) * (y // 4) * 31) % 13 * 16
    png(sys.argv[1] + "/planks_diff_1k.png", lambda x, y: (spot(x, y), spot(x, y) * 2 // 3, spot(x, y) // 3))
PNG
}

part_pictured() {
  local own=$XDG_CONFIG_HOME/omaplane looks=$dir/looks at
  cp -R ../looks "$looks"
  mkdir -p "$own/looks" "$own/materials"
  export XDG_STATE_HOME=$dir/state
  printf 'base = moulded\n[panel]\nmaterial = planks\n[ground]\nmaterial = planks\n' >"$own/looks/wood.toml"
  printf 'look = Wood\n' >"$own/settings.conf"
  build/desk --stats --check-views --values "$looks" >"$dir/desk.log" 2>&1 &
  desk=$!
  await "the start" state "look Wood "
  point "to 1500 700"
  settle
  side plain

  # a folder put there is taken up
  mkdir "$own/materials/planks"
  material "$own/materials/planks"
  holds "the material is shown" eval 'side pictured; ! cmp -s "$dir/plain.png" "$dir/pictured.png"'
  settle
  side pictured

  # its file beside it, and a picture written anew, change it live
  saved "$own/materials/planks.toml" 'size = 160\nturn = 90\ncalm = 0.2\n'
  holds "its numbers are taken up" eval 'side turned; ! cmp -s "$dir/pictured.png" "$dir/turned.png"'
  settle
  side turned
  cp "$own/materials/planks/planks_rough_1k.png" "$own/materials/planks/planks_diff_1k.png"
  holds "a changed picture is taken up" eval 'side repainted; ! cmp -s "$dir/turned.png" "$dir/repainted.png"'
  settle

  # broken: said once, and drawn plain
  printf 'not a picture' >"$own/materials/planks/planks_diff_1k.png"
  logged "a broken picture is not said" "$dir/desk.log" 'material planks: .*planks_diff_1k.png: .*drawn plain'
  holds "a broken one is drawn plain" eval 'side broken; cmp -s "$dir/plain.png" "$dir/broken.png"'
  settle
  touch "$own/materials/planks/planks_nor_gl_1k.png"
  sleep 0.8
  at=$(grep -c 'material planks:' "$dir/desk.log")
  [ "$at" = 1 ] || fail "said $at times"

  # mended, then removed
  material "$own/materials/planks"
  holds "mended" eval 'side mended; cmp -s "$dir/turned.png" "$dir/mended.png"'
  settle
  rm -r "$own/materials/planks" "$own/materials/planks.toml"
  holds "removed" eval 'side gone; cmp -s "$dir/plain.png" "$dir/gone.png"'
  settle
  rests "at rest with a look that named pictures"
}

# a piece of a picture, at a place on the plane, straight at zoom 1
piece() { # picture, x y of the plane, size, to
  local sx sy
  read -r sx sy <<<"$(at "$2" "$3")"
  magick "$dir/$1.png" -crop "$4+$sx+$sy" +repage "$dir/$5.png"
}
# the two look alike: not to the last shade, as the dither goes by the screen's pixels and what stands near shades
alike() { # piece, piece
  [ "$(magick "$dir/$1.png" "$dir/$2.png" -alpha off -compose difference -composite -separate -evaluate-sequence max -threshold 9% -format '%[fx:round(mean*w*h)]' info:)" -le 20 ]
}
# how far two pieces show the same pattern, whatever light falls on each: 1 wholly, about 0 not at all
likeness() { # piece, piece
  python3 -I -c 'import sys, statistics as s
a, b = (open(p, "rb").read() for p in sys.argv[1:])
print(s.correlation(a, b))' <(magick "$dir/$1.png" -colorspace gray -depth 8 gray:-) <(magick "$dir/$2.png" -colorspace gray -depth 8 gray:-)
}
# a picture with window number N, as tipped and raised as it is, laid back to where x y w h were seen flat
laid_back() { # picture, to, N, x y w h
  local u v from to map=
  for u in 0 "$6"; do
    for v in 0 "$7"; do
      from=$(seen "$3" "$u" "$v")
      to=$(at $(($4 + u)) $(($5 + v)))
      map="$map ${from// /,} ${to// /,}"
    done
  done
  magick "$dir/$1.png" -virtual-pixel black -distort Perspective "$map" "$dir/$2.png"
}
# the frame's lower and right sides of the window at x y w h, and a piece of bare ground
frame_of() { # picture x y w h
  piece "$1" $(($2 + 20)) $(($3 + $5 + 3)) "$(($4 - 40))x7" "$1-under"
  piece "$1" $(($2 + $4 + 3)) $(($3 + 20)) "7x$(($5 - 40))" "$1-right"
  magick "$dir/$1.png" -crop 300x200+1550+820 +repage "$dir/$1-ground.png"
}

part_dragged() {
  local own=$XDG_CONFIG_HOME/omaplane looks=$dir/looks x y w h nx ny nw sx sy
  cp -R ../looks "$looks"
  mkdir -p "$own/looks" "$own/materials/planks"
  export XDG_STATE_HOME=$dir/state
  material "$own/materials/planks" mottled
  printf 'size = 600\n' >"$own/materials/planks.toml"
  printf 'base = moulded\n[panel]\nmaterial = planks\n[ground]\nmaterial = planks\n' >"$own/looks/wood.toml"
  printf 'look = Wood\n' >"$own/settings.conf"
  run --values "$looks" --do 'app.start test-term' --do 'app.move slab.1 250 150'
  until_ "a terminal" "slab.1 running"
  point "to 1800 1000"
  settle
  x=$(of slab.1 1) y=$(of slab.1 2) w=$(of slab.1 3) h=$(of slab.1 4)
  # taken by its bar once, so that it is marked before as it is after
  read -r sx sy <<<"$(at $((x + 100)) $((y - 20)))"
  click "$sx" "$sy"
  point "to 1800 1000"
  settle
  grim "$dir/before.png"
  frame_of before "$x" "$y" "$w" "$h"

  # moved by its bar, and seen while still held
  point "to $sx $sy"
  point down
  point "to $((sx - 60)) $((sy + 80))"
  point "to $((sx - 111)) $((sy + 171))"
  holds "it moves" eval '[ "$(of slab.1 1)" != "$x" ]'
  settle
  grim "$dir/during.png"
  nx=$(of slab.1 1) ny=$(of slab.1 2)
  # in the hand it is raised and tipped
  laid_back during held "$(win_of slab.1)" "$x" "$y" "$w" "$h"
  point up
  point "to 1800 1000"
  settle
  grim "$dir/after.png"
  [ "$nx $ny" = "$(of slab.1 1) $(of slab.1 2)" ] || fail "it moved at the release: $(place slab.1)"
  frame_of held "$x" "$y" "$w" "$h"
  frame_of after "$nx" "$ny" "$w" "$h"
  local side like
  magick "$dir/during.png" -crop 300x200+1550+820 +repage "$dir/during-ground.png"
  for side in under right; do
    like=$(likeness "before-$side" "held-$side")
    say "in the hand the frame's $side side is $like like it was"
    awk -v a="$like" 'BEGIN { exit !(a > 0.85) }' || fail "during a drag the frame's $side side shows other grain: $like"
    alike "before-$side" "after-$side" || fail "after a drag the frame's $side side shows other grain"
  done
  alike before-ground during-ground || fail "during a drag the ground's grain moved"
  alike before-ground after-ground || fail "after a drag the ground's grain moved"

  # widened by its left side: the grain stays with the right one, which has not moved
  read -r sx sy <<<"$(at $((nx - 8)) $((ny + h / 2)))"
  drag "$sx" "$sy" $((sx - 120)) "$sy"
  point "to 1800 1000"
  holds "it widens" eval '[ "$(of slab.1 3)" -gt "$w" ]'
  settle
  grim "$dir/widened.png"
  nw=$(of slab.1 3)
  [ $(($(of slab.1 1) + nw)) = $((nx + w)) ] || fail "the right side moved: $(place slab.1)"
  frame_of widened "$(of slab.1 1)" "$ny" "$nw" "$h"
  alike after-right widened-right || fail "widened by its left side the grain slid"
}

# a start on the files as they are, with these settings
again() { # settings.conf's text
  stop
  printf '%b' "$1" >"$XDG_CONFIG_HOME/omaplane/settings.conf"
  build/desk --stats --check-views --values "$dir/looks" >"$dir/desk.log" 2>&1 &
  desk=$!
}

files_case() { # the shipped folder's copy, the person's
  local looks=$1 own=$2
  # without the red plastic of above, which lies over every ground
  rm "$own/looks/mine.toml" "$own"/materials/*.toml

  # a look of one's own with its own colours: a few lines
  mkdir -p "$own/colours"
  again ''
  await "a start on the first look" state "look Moulded "
  settle
  shot plain-colours
  printf 'base = moulded\ncolours = dusk\n' >"$own/looks/dusk.toml"
  printf '[day]\ncanvas = "#c9b6e4"\nraised = "#d6c6ee"\nwell = "#c9b6e4"\nface_hi = "#d8c9ef"\nface_lo = "#c1add9"\n' >"$own/colours/dusk.toml"
  again 'look = Dusk\n'
  await "a start on one's own colours" state "look Dusk "
  settle
  shot dusk
  differ plain-colours dusk "a look with its own colours"
  # words that cannot be read are mended and said, and a changed colour shows at once
  saved "$own/colours/dusk.toml" '[day]\ncanvas = "#e8d0c0"\nraised = "#efdcd0"\nink = "#eeeeee"\n'
  logged "unreadable words are not said" "$dir/desk.log" 'colours/dusk.toml: by day ink cannot be read on its grounds'
  settle
  shot mended-words
  differ dusk mended-words "changed colours"

  # a shipped file taken away while its look is in use: the next one of the shelf
  again ''
  await "a start on the first look" state "look Moulded "
  settle
  rm "$looks/sets/moulded.toml"
  logged "a removed shipped look is not said" "$dir/desk.log" 'the look Moulded is gone: Low is shown'
  settle
  await "the next look is shown" state "look Low "
  # and at a start it is simply not there
  again 'look = Moulded\n'
  await "a start without it" state "look Low "
  logged "not said at the start" "$dir/desk.log" 'there is no preset called Moulded'

  # no look files at all: the program's plain look, said; a file that comes back is taken up
  rm "$looks"/sets/*.toml "$own"/looks/*.toml
  again ''
  await "a start with no looks" state "look Plain "
  logged "the plain look is not said" "$dir/desk.log" "the program's plain look is shown"
  settle
  grim "$dir/no-files.png"
  cp ../looks/sets/low.toml "$looks/sets/low.toml"
  logged "a look that comes is not taken up" "$dir/desk.log" 'the look Plain is gone: Low is shown'
  settle
}

checks looks "$@" -- live pictured dragged
