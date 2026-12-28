#!/usr/bin/env bash
# Remakes evidence/. Offscreen: no window, no compositor. Build first: cargo build --release
#   tools/evidence.sh            all pictures
#   tools/evidence.sh settings   only those of the settings view
#   tools/evidence.sh recessed   only Recessed beside its mock-up
#   tools/evidence.sh menus      only the menus, both forms
#   tools/evidence.sh mode       only settings mode
set -euo pipefail
cd "$(dirname "$0")/.."
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY
out=evidence
mkdir -p $out
work=$(mktemp -d "${TMPDIR:-/tmp}/values-evidence.XXXXXX")
trap 'rm -rf "$work"' EXIT
bin=target/release/values-proto
# never the owner's presets: the pictures are of the built-in ones and of two made here
shot() { timeout 60 $bin --presets "$work/presets" --view board --shot "$@" >/dev/null; }
label() { magick "$1" -gravity northwest -background '#c2185b' -splice 0x34 -fill white -pointsize 24 -annotate +12+4 "$2" "$3"; }

# ---- the menus: the sun in its three disk versions, its lengths, its submenu as a ring and in place; the lists ----
menus() {
  local night dial key opt
  one() { # file, thing, x,y, options...
    local file=$1 thing=$2 from=$3
    shift 3
    timeout 60 $bin --presets "$work/presets" --away --menu "$thing" --from "$from" --shot "$file" "$@" >/dev/null
  }
  crop() { # file, geometry, thing, x,y, options...
    local file=$1 geometry=$2
    shift 2
    one "$work/full.png" "$@"
    magick "$work/full.png" -crop "$geometry" +repage -strip "$file"
  }
  dial=$($bin --presets "$work/presets" --away --where desk.dial.1)
  dial=${dial/ /,}
  key=$($bin --presets "$work/presets" --away --where desk.mute.1)
  key=${key/ /,}
  for night in day night; do
    opt=()
    [ $night = night ] && opt=(--night)
    one $out/menu-list-dial-$night.png desk.dial.1 $dial --num menu.form=0 "${opt[@]}"
    one $out/menu-list-key-$night.png desk.mute.1 $key --num menu.form=0 "${opt[@]}"
    one $out/menu-list-edge-$night.png surface 1900,1060 --num menu.form=0 --menu-entries 12 "${opt[@]}"
    # gap and line, a plain disk, a coloured disk: of the surface's menu above, of a dial's below
    local n=0 version
    # the second entry level where the disk alone is shown: the first would bring its ring
    for version in "--num menu.disk=0" "--num menu.tint=0" ""; do
      n=$((n + 1))
      crop "$work/a.png" 440x480+810+220 surface 900,420 --chosen 1 $version "${opt[@]}"
      crop "$work/b.png" 440x480+310+220 desk.dial.1 $dial $version "${opt[@]}"
      magick "$work/a.png" "$work/b.png" -append "$work/v$n.png"
    done
    magick "$work/v1.png" "$work/v2.png" "$work/v3.png" -background '#c2185b' -splice 6x0 +append -chop 6x0 -strip $out/sun-slices-$night.png
    # three, four and seven entries, the submenu and its list form, and by the corners, by night beside day
    crop "$work/$night-3.png" 440x440+810+200 surface 900,420 --chosen 1 --menu-entries 3 "${opt[@]}"
    crop "$work/$night-4.png" 440x440+310+200 desk.dial.1 $dial "${opt[@]}"
    crop "$work/$night-7.png" 440x440+810+200 surface 900,420 --chosen 1 --menu-entries 7 --num menu.form=1 "${opt[@]}"
    # the submenu as an outer ring round the disk beside the in-place form, in the middle and by a corner
    crop "$work/ring.png" 640x480+820+220 surface 900,420 --sub 0 "${opt[@]}"
    crop "$work/place.png" 640x480+820+220 surface 900,420 --sub 0 --in-place "${opt[@]}"
    magick "$work/ring.png" "$work/place.png" -background '#c2185b' -splice 6x0 +append -chop 6x0 -strip $out/sun-ring-$night.png
    crop "$work/ring.png" 640x480+1280+600 surface 1915,1075 --sub 0 "${opt[@]}"
    crop "$work/place.png" 640x480+1280+600 surface 1915,1075 --sub 0 --in-place "${opt[@]}"
    magick "$work/ring.png" "$work/place.png" -background '#c2185b' -splice 6x0 +append -chop 6x0 "$work/$night-ringedge.png"
    # the ring's height and overlap in Moulded, Low and Recessed
    local set
    for set in 1 3 4; do
      crop "$work/$night-set$set.png" 520x380+860+270 surface 900,420 --sub 0 --set $set "${opt[@]}"
    done
    magick "$work/$night-set1.png" "$work/$night-set3.png" "$work/$night-set4.png" -background '#c2185b' -splice 6x0 +append -chop 6x0 "$work/$night-sets.png"
    # a ring come by itself: in sight by turning (its entry level), in sight by pointing (its entry is not), gone into
    crop "$work/turn.png" 640x620+810+30 surface 900,420 "${opt[@]}"
    crop "$work/point.png" 640x620+810+30 surface 900,420 --chosen 3 --peek 0 --hover m.0 "${opt[@]}"
    crop "$work/in.png" 640x620+810+30 surface 900,420 --sub 0 "${opt[@]}"
    magick "$work/turn.png" "$work/point.png" "$work/in.png" -background '#c2185b' -splice 6x0 +append -chop 6x0 -strip $out/sun-ring-open-$night.png
    crop "$work/$night-list.png" 560x440+810+200 surface 900,420 --sub 0 --num menu.form=0 "${opt[@]}"
    crop "$work/$night-edge.png" 560x640+1360+440 surface 1915,1075 "${opt[@]}"
    crop "$work/$night-corner.png" 560x640+0+0 surface 4,4 "${opt[@]}"
  done
  local name
  magick "$work/day-ringedge.png" "$work/night-ringedge.png" -background '#c2185b' -splice 0x6 -append -chop 0x6 -strip $out/sun-ring-edge.png
  magick "$work/day-sets.png" "$work/night-sets.png" -background '#c2185b' -splice 0x6 -append -chop 0x6 -strip $out/sun-ring-looks.png
  for name in 3 4 7 list; do
    magick "$work/day-$name.png" "$work/night-$name.png" +append -strip $out/sun-$name.png
  done
  magick "$work/day-edge.png" "$work/day-corner.png" "$work/night-edge.png" -background '#c2185b' -splice 6x0 +append -chop 6x0 -strip $out/sun-edge.png
}
if [ -z "${1:-}" ] || [ "$1" = menus ]; then
  menus
  if [ "${1:-}" = menus ]; then ls $out/menu-* $out/sun-*; exit 0; fi
fi

# ---- settings mode: off, on, a thing pointed at, a card open; a sheet per look, day above night, half size ----
mode() {
  local set name night dial i
  local args=(--away)
  dial=$($bin --presets "$work/presets" --away --where desk.dial.1)
  for set in 1:moulded 3:low 4:recessed; do
    name=${set#*:}
    local rows=()
    for night in day night; do
      local opt=(--set "${set%:*}") parts=()
      [ $night = night ] && opt+=(--night)
      i=0
      for what in "off" "on|--mode on" "pointed at|--mode on --hover desk.dial.1" "card open|--mode on --card desk.dial.1 --from ${dial/ /,}"; do
        local more=()
        [[ $what == *"|"* ]] && read -ra more <<<"${what#*|}"
        timeout 60 $bin --presets "$work/presets" "${args[@]}" "${opt[@]}" "${more[@]}" --shot "$work/m.png" >/dev/null
        magick "$work/m.png" -resize 50% "$work/h.png"
        label "$work/h.png" "$name, $night: ${what%%|*}" "$work/m$i.png"
        parts+=("$work/m$i.png")
        i=$((i + 1))
      done
      magick "${parts[@]}" -background '#808080' -splice 6x0 +append "$work/row-$night.png"
      rows+=("$work/row-$night.png")
    done
    magick "${rows[@]}" -background '#808080' -append -define png:compression-level=9 "$out/mode-$name.png"
  done
  # held, with the panel there; and the menu's entry, as a list and as a sun
  timeout 60 $bin --presets "$work/presets" --mode held --hover desk.mute.3 --shot $out/mode-held-panel.png >/dev/null
  for i in 0 1; do
    timeout 60 $bin --presets "$work/presets" "${args[@]}" --num menu.form=$i --menu surface --from 900,420 --chosen 5 --shot "$work/menu$i.png" >/dev/null
    magick "$work/menu$i.png" -crop 900x620+500+100 +repage "$work/c$i.png"
  done
  magick "$work/c0.png" "$work/c1.png" -background '#808080' -splice 6x0 +append "$out/mode-menu.png"
}
if [ -z "${1:-}" ] || [ "$1" = mode ]; then
  mode
  if [ "${1:-}" = mode ]; then ls $out/mode-*; exit 0; fi
fi

# ---- Recessed beside its mock-up (left: the mock-up, right: ours) ----
recessed() {
  local mock=${OMAPLANE_MOCKUP:-$HOME/StartFS/github/workbench/omalook/mockups/recessed.html} browser night k name mx my ox oy w h
  browser=$(find "$HOME/.cache/ms-playwright" -name chrome-headless-shell -type f | sort | tail -1)
  if [ ! -f "$mock" ] || [ -z "$browser" ]; then
    echo "skipped recessed-*: no mock-up or no chrome-headless-shell" >&2
    return 0
  fi
  rm -f $out/recessed-*.png
  cp "$mock" "$work/day.html"
  sed 's/<html lang="en">/<html lang="en" data-theme="dark">/' "$mock" >"$work/night.html"
  # name, the mock-up's place, ours, size: all in px of the 1x pictures
  local places=(
    "keys 46 878 100 74 330 150"
    "switch 380 582 104 320 310 76"
    "slider 52 600 100 660 300 110"
    "field 425 882 852 164 330 60"
    "strip 1165 878 92 578 330 60"
    "edge 560 660 1780 840 140 110"
  )
  for night in day night; do
    local opt=()
    [ $night = night ] && opt=(--night)
    for k in 1 3; do
      timeout 90 "$browser" --hide-scrollbars --no-first-run --user-data-dir="$work/browser" --window-size=1540,1780 \
        --force-device-scale-factor=$k --screenshot="$work/mock-$night-$k.png" "file://$work/$night.html" >/dev/null 2>&1
    done
    shot "$work/ours.png" --set 4 --no-tuner "${opt[@]}"
    local rows=() close=()
    for name in "${places[@]}"; do
      read -r name mx my ox oy w h <<<"$name"
      magick \( "$work/mock-$night-1.png" -crop "${w}x$h+$mx+$my" +repage \) \( "$work/ours.png" -crop "${w}x$h+$ox+$oy" +repage \) \
        -background '#c2185b' -splice 6x0 +append "$work/r-$name.png"
      rows+=("$work/r-$name.png")
      # 3x for what is small: ours with the camera brought near
      case $name in keys | switch | slider) ;; *) continue ;; esac
      shot "$work/near.png" --set 4 --no-tuner --look "$((ox + w / 2)),$((oy + h / 2)),3" "${opt[@]}"
      magick \( "$work/mock-$night-3.png" -crop "$((3 * w))x$((3 * h))+$((3 * mx))+$((3 * my))" +repage \) \
        \( "$work/near.png" -gravity center -crop "$((3 * w))x$((3 * h))+0+0" +repage +gravity \) \
        -background '#c2185b' -splice 6x0 +append "$work/c-$name.png"
      close+=("$work/c-$name.png")
    done
    magick "${rows[@]}" -background '#c2185b' -splice 0x6 -append -strip $out/recessed-1x-$night.png
    magick "${close[@]}" -background '#c2185b' -splice 0x6 -append -strip $out/recessed-3x-$night.png
  done
}
if [ "${1:-}" != settings ]; then recessed; fi
[ "${1:-}" = recessed ] && { ls $out/recessed-*; exit 0; }

# ---- the settings view ----
settings() { # file, options...
  local file=$1
  shift
  timeout 60 $bin --presets "$work/presets" --shot "$out/settings-$file.png" "$@" >/dev/null
  magick "$out/settings-$file.png" -strip -define png:compression-level=9 "$out/settings-$file.png"
}
rm -f $out/settings-*.png
for night in day night; do
  opt=()
  [ $night = night ] && opt=(--night)
  # each way of opening, closed and open; flat has nothing to open, so its start and further down
  settings flat-$night "${opt[@]}"
  settings flat-scrolled-$night --scroll 40 "${opt[@]}"
  settings unfold-closed-$night --way unfold "${opt[@]}"
  settings unfold-open-$night --way unfold --open light,materials,glass "${opt[@]}"
  settings spill-closed-$night --way spill "${opt[@]}"
  settings spill-open-$night --way spill --open parts,key --focus s.key.pressed "${opt[@]}"
  settings tray-closed-$night --way tray "${opt[@]}"
  settings tray-open-$night --way tray --open parts --focus group.dial "${opt[@]}"
  settings tray-nested-$night --way tray --open parts,dial "${opt[@]}"
  # search, with what the result changes ringed on the desk
  settings search-$night --search shiny --focus go.overall.gloss "${opt[@]}"
  settings search-part-$night --search button --focus go.key.rest "${opt[@]}"
  # changed marks: rows, a face's controls and closed groups
  changes=(--over light_height=50 --over depth=130 --num key.edge=8 --num dial.dome=-3)
  settings changed-flat-$night "${changes[@]}" "${opt[@]}"
  settings changed-unfold-$night --way unfold --open shape,parts "${changes[@]}" "${opt[@]}"
done
# C held: the preset without the changes above
settings compare-day --compare --over light_height=50 --over depth=130 --num key.edge=8 --num dial.dome=-3
# presets of one's own on the shelf, and the field for a name
mkdir -p "$work/presets"
printf 'name = Soft evening\nbase = moulded\n\n[overall]\nsoftness = 170\nlight_height = 24\n\n[key]\nedge = 9\nradius = 20\n' >"$work/presets/soft-evening.toml"
printf 'name = Deep square\nbase = low\n\n[overall]\ndepth = 200\ncorners = 30\n\n[dial]\nrest = 16\ndome = -3\n' >"$work/presets/deep-square.toml"
settings presets-day --set 4 --focus look.3
settings naming-day --set 4 --naming "Deep square, evening"
rm -rf "$work/presets"
# the ends of depth and light height, which the contrast rule names
settings depth-0 --over depth=0 --way unfold --open shape
settings depth-200 --over depth=200 --way tray --open parts
settings light-low-night --over light_height=20 --night --way spill --open materials
settings light-high --over light_height=70

# ---- settings on the things themselves ----
mute=(--away --card desk.mute.0 --from '310,678')
for night in day night; do
  opt=()
  [ $night = night ] && opt=(--night)
  settings things-away-$night --away "${opt[@]}"
  # the raised copy: a key, with its hint of what a drag does
  settings things-key-$night "${mute[@]}" "${opt[@]}"
  # the bare surface
  settings things-surface-$night --away --card surface --from 1000,400 "${opt[@]}"
  # the sun on its dome, moved, with the keys' ring
  settings things-sun-$night --away --focus sun --over light_direction=60 --over light_height=55 "${opt[@]}"
  # search with the panel away: a part is one line
  settings things-find-$night --away --search button --focus goto.key "${opt[@]}"
done
settings things-key-more-day "${mute[@]}" --state 2 --more --num key.edge=9
settings things-dial-day --card desk.dial.1 --from 340,400
settings things-meter-night --away --card gauge.1 --from 610,560 --night
settings things-switch-day --away --card thing.switch --from 1400,702
settings things-field-day --away --card thing.field --from 1400,776
settings things-tray-day --away --card lining --from 500,400 --num use.velvet=1
settings things-dial-depth-200 --away --card desk.dial.1 --from 470,400 --over depth=200
settings things-hint-day --away --hover desk.mute.1
settings things-find-panel-day --search button --focus goto.key
settings things-find-both-day --search round --focus go.overall.roundness
settings things-depth-0 --over depth=0
# the copy on its way out of its key, and a group on its way shut
for p in 0.15 0.5 0.85; do
  settings things-rise-$p "${mute[@]}" --progress $p
  settings things-shut-$p --way unfold --shutting materials --progress $p
done
for k in rise shut; do
  crop=1300x640+150+160
  [ $k = shut ] && crop=650x800+1265+240
  order=(0.15 0.5 0.85)
  # shutting reads from open to shut: the number is how much is still out
  [ $k = shut ] && order=(0.85 0.5 0.15)
  frames=("${order[@]/#/$out/settings-things-$k-}")
  magick "${frames[@]/%/.png}" -crop $crop +repage -background '#c2185b' -splice 6x0 +append -resize 1920x -strip "$out/settings-things-$k.png"
  rm "$out/settings-things-$k"-0.*.png
done

[ "${1:-}" = settings ] && { du -sh $out; ls $out/settings-*; exit 0; }

sets=(moulded keycaps low)

# the board and the desk of each set, by day and at night
for i in 1 2 3; do
  name=${sets[i - 1]}
  shot "$out/board-$name-day.png" --set $i
  shot "$out/board-$name-night.png" --set $i --night
  shot "$out/desk-$name-day.png" --set $i --view desk --no-tuner
  shot "$out/desk-$name-night.png" --set $i --view desk --no-tuner --night
done

# key and dial states of the three sets under one another, 3x
for night in day night; do
  opt=()
  [ $night = night ] && opt=(--night)
  parts=()
  for i in 1 2 3; do
    name=${sets[i - 1]}
    shot "$work/k.png" --set $i --look 404,188,3 "${opt[@]}"
    shot "$work/d.png" --set $i --look 404,734,3 "${opt[@]}"
    magick \( "$work/k.png" -crop 1650x780+40+150 +repage \) \( "$work/d.png" -crop 1650x590+40+220 +repage \) -append "$work/s.png"
    label "$work/s.png" "$name (3x): rest, pointed, pressed, on, focused, disabled" "$work/p$i.png"
    parts+=("$work/p$i.png")
  done
  magick "${parts[@]}" -background '#808080' -splice 8x0 +append -define png:compression-level=9 "$out/states-3x-$night.png"
done

# every accent: primary key, icon key, switch, checkbox, radio, strip and slider
parts=()
for night in day night; do
  for a in orange indigo emerald amber yellow navy pink grey; do
    opt=()
    [ $night = night ] && opt=(--night)
    shot "$work/a.png" --accent $a "${opt[@]}"
    magick "$work/a.png" -crop 752x592+16+146 +repage "$work/c.png"
    label "$work/c.png" "$a, $night" "$work/a-$a-$night.png"
    parts+=("$work/a-$a-$night.png")
  done
done
magick montage "${parts[@]}" -tile 4x -geometry +4+4 -background '#808080' "$out/accents.png"

# the ends of the overall sliders
shot $out/depth-0.png --over depth=0
shot $out/depth-200.png --over depth=200
shot $out/light-top-right.png --over light_direction=51
shot $out/light-lowest.png --over light_height=20

# materials: the desk's and the board's gauges at 3x, glass off beside glass on, by day and at night
pair() { # file, crop, options...: the same picture with glass off and on
  local out=$1 crop=$2
  shift 2
  shot "$work/off.png" "$@" --no-glass
  shot "$work/on.png" "$@"
  magick \( "$work/off.png" -crop "$crop" +repage \) \( "$work/on.png" -crop "$crop" +repage \) -background '#c2185b' -splice 6x0 +append "$out"
}
rows=()
for night in day night; do
  opt=()
  [ $night = night ] && opt=(--night)
  pair "$work/desk.png" 720x520+600+280 --set 2 --view desk --no-tuner --look 960,561,3 "${opt[@]}"
  pair "$work/readout.png" 360x180+780+450 --set 2 --look 899,860,3 "${opt[@]}"
  pair "$work/meter.png" 360x260+780+410 --set 2 --look 149,860,3 "${opt[@]}"
  magick "$work/readout.png" "$work/meter.png" -background '#808080' -gravity center -append "$work/board.png"
  magick "$work/desk.png" "$work/board.png" -background '#808080' -gravity north +append "$work/row.png"
  label "$work/row.png" "$night, 3x: desk gauges, then a board readout and meter; glass off | on" "$work/$night.png"
  rows+=("$work/$night.png")
done
magick "${rows[@]}" -background '#808080' -append $out/glass-3x.png

# the velvet lining off and on, by day and at night
rows=()
for night in day night; do
  opt=()
  [ $night = night ] && opt=(--night)
  shot "$work/off.png" --set 2 --view desk --no-tuner --look 886,400,3 "${opt[@]}"
  shot "$work/on.png" --set 2 --view desk --no-tuner --look 886,400,3 --velvet "${opt[@]}"
  magick \( "$work/off.png" -crop 940x500+490+290 +repage \) \( "$work/on.png" -crop 940x500+490+290 +repage \) -background '#c2185b' -splice 6x0 +append "$work/row.png"
  label "$work/row.png" "$night, 3x: velvet off | on" "$work/$night.png"
  rows+=("$work/$night.png")
done
magick "${rows[@]}" -background '#808080' -append $out/velvet-3x.png

# the desk as a whole at its own size: nothing, glass, glass and velvet
parts=()
for night in day night; do
  opt=()
  [ $night = night ] && opt=(--night)
  i=0
  for m in "--no-glass" "" "--velvet"; do
    shot "$work/w.png" --set 2 --view desk --no-tuner $m "${opt[@]}"
    magick "$work/w.png" -crop 660x560+630+230 +repage "$work/w$i-$night.png"
    i=$((i + 1))
  done
  magick "$work/w0-$night.png" "$work/w1-$night.png" "$work/w2-$night.png" +append "$work/$night.png"
  parts+=("$work/$night.png")
done
magick "${parts[@]}" -append "$work/all.png"
label "$work/all.png" "1x, day and night: no materials | glass | glass and velvet" $out/desk-materials.png

# the camera leaning with glass on, and the light going round
parts=()
for t in 0 16 32 -25; do
  shot "$work/t.png" --set 2 --view desk --no-tuner --look 960,561,3 --tilt $t
  magick "$work/t.png" -crop 560x640+620+220 +repage "$work/c.png"
  label "$work/c.png" "camera $t degrees" "$work/t$t.png"
  parts+=("$work/t$t.png")
done
magick "${parts[@]}" -background '#c2185b' -splice 6x0 +append $out/glass-lean-3x.png
parts=()
for a in light_direction=0 light_direction=90 light_direction=180 light_direction=270 light_height=20 light_height=70; do
  shot "$work/l.png" --set 2 --view desk --no-tuner --look 886,561,3 --over $a
  magick "$work/l.png" -crop 300x520+810+280 +repage "$work/c.png"
  label "$work/c.png" "${a#light_}" "$work/l-$a.png"
  parts+=("$work/l-$a.png")
done
magick "${parts[@]}" -background '#c2185b' -splice 4x0 +append $out/glass-lights-3x.png

du -sh $out
ls $out
