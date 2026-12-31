#!/usr/bin/env bash
# The pictures of the card that asks how the desktop should look (desk/README.md, "The first start"): each look
# whose file names a `picture`, shot in a hidden session with the same made-up windows and desktop, then made
# 640x400 and small. No computer's icon theme, wallpaper or app is in them: the three icons are drawn here.
# Written to OUT as NAME.png as the look's file says; copy them to looks/pictures when they look right.
#   tools/look-pictures.sh OUT
# the part is run by name, by window.sh, and what `holds` is given to eval is expanded then
# shellcheck disable=SC2329,SC2016
set -euo pipefail
export LOOK_OUTPUT=960x600
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
keeper=("${no_keeper[@]}")

# name, colour, the strokes of its sign on a 64 box
icon() {
  printf '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64"><rect x="4" y="4" width="56" height="56" rx="14" fill="%s"/><path d="%s" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/></svg>\n' "$2" "$3" >"$icons/apps/$1.svg"
}

# an icon theme of our own, the only one there: the folders, files and bin are the ones omaplane draws
entries() {
  local theme=$out/data/icons/hicolor kind name
  icons=$theme/scalable
  mkdir -p "$icons/apps" "$icons/places" "$icons/mimetypes"
  printf '[Icon Theme]\nName=Hicolor\nDirectories=scalable/apps,scalable/places,scalable/mimetypes\n' >"$theme/index.theme"
  for kind in apps places mimetypes; do
    printf '[scalable/%s]\nSize=64\nMinSize=16\nMaxSize=512\nType=Scalable\n' "$kind" >>"$theme/index.theme"
  done
  cp ../looks/icons/glass/folder.svg ../looks/icons/glass/folder-download.svg "$icons/places/"
  cp ../looks/icons/glass/bin-empty.svg "$icons/places/user-trash.svg"
  cp ../looks/icons/glass/page-text.svg "$icons/mimetypes/text-x-generic.svg"
  icon terminal '#30384a' 'M18 22 L30 32 L18 42 M34 43 H46'
  icon notes '#d99a2b' 'M20 20 H44 M20 32 H44 M20 44 H34'
  for name in terminal notes; do
    entry "$name" "${name^}" 'true'
    echo "Icon=$name" >>"$out/data/applications/$name.desktop"
  done
}

windows() { # the two made-up windows' texts
  cat >"$dir/notes.sh" <<'TEXT'
printf '\033[?25l\n  \033[1mSaturday\033[0m\n\n  [x] water the plants\n  [x] call the framer\n  [ ] book the train\n  [ ] sort the photos\n\n  \033[1mFor the trip\033[0m\n\n  map, charger, warm socks,\n  the small camera\n'
sleep 600
TEXT
  cat >"$dir/terminal.sh" <<'TEXT'
printf '\033[?25l\033[1;32m~/garden\033[0m $ ls\n\033[1;34mbeds\033[0m  \033[1;34mdrawings\033[0m  plan.txt  seeds.csv\n\033[1;32m~/garden\033[0m $ sort -k3 seeds.csv | head -4\nbasil    March    12\ncarrot   April    40\npumpkin  May       6\nradish   March    60\n\033[1;32m~/garden\033[0m $ \n'
sleep 600
TEXT
}

part_all() {
  local file stem name picture at1 at2
  windows
  for file in ../looks/sets/*.toml; do
    picture=$(sed -n 's/^picture *= *//p' "$file")
    [ -n "$picture" ] || continue
    stem=$(basename "$file" .toml)
    name=${stem^}
    rm -rf "$HOME" "$dir/state"
    mkdir -p "$HOME/.config" "$dir/desktop/Photos" "$dir/desktop/Trips" "$dir/system"
    # none of the computer's icon themes and apps, but the graphics driver is found there too
    ln -sfn /usr/share/vulkan "$dir/system/vulkan"
    echo 'beans, then basil' >"$dir/desktop/Plan.txt"
    printf 'XDG_DESKTOP_DIR="%s/desktop"\n' "$dir" >"$HOME/.config/user-dirs.dirs"
    # a flat desktop's screen starts at the plane's corner; a 3D desk looks at the middle of its board
    # there one window is in use; on a 3D desk the camera would go to it
    local front=(--do 'keys.give slab.2')
    at1='140 90' at2='390 230'
    grep -qx 'desk.held=1' < <(build/desk --values ../looks --preset "$name" --numbers) || { at1='620 350' at2='970 500' front=(); }
    XDG_STATE_HOME=$dir/state XDG_DATA_DIRS=$dir/system build/desk --values ../looks --preset "$name" \
      --tilt 42 --turn -18 --look 960,545,1.18 --change app.shells=0 --do 'app.close console' --check-views --stats \
      --do "app.start foot -a notes -T Notes -W 30x17 -o colors-dark.background=fbf6ea -o colors-dark.foreground=3a352c -o colors-dark.bright0=3a352c sh $dir/notes.sh" \
      --do "app.start foot -a terminal -T Terminal -W 44x13 sh $dir/terminal.sh" \
      --do "app.move slab.1 $at1" --do "app.move slab.2 $at2" "${front[@]}" \
      >"$dir/desk.log" 2>&1 &
    desk=$!
    await "$name starts" state "look $name "
    sleep 3
    # no pointer in the picture
    point "to 1915 600"
    sleep 1
    grim "$dir/$stem.png"
    cp "$dir/desk.log" "$dir/$stem.log"
    stop
    magick "$dir/$stem.png" -filter Lanczos -resize 640x400! -strip -dither FloydSteinberg -colors 224 "PNG8:$out/$picture"
    echo "$name: $out/$picture $(stat -c %s "$out/$picture") bytes"
  done
}

checks look-pictures "$@" -- all
