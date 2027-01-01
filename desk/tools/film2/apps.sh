# shellcheck shell=bash
# The film's made-up apps, sourced by tour.sh: `made_up DIR WINDOW_SH` writes DIR/share (XDG_DATA_DIRS, so that no
# installed app is listed) and DIR/icons.
made_up() {
  local out=$1 id name colour mark file
  mkdir -p "$out/share/applications" "$out/icons"
  # of the system's shared data only what the card's driver is found by
  cp -R /usr/share/vulkan "$out/share/vulkan"
  while IFS='|' read -r id name colour mark file size extra; do
    printf '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect x="3" y="3" width="58" height="58" rx="15" fill="#%s"/><path d="%s" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/></svg>\n' \
      "$colour" "$mark" >"$out/icons/$id.svg"
    printf '[Desktop Entry]\nType=Application\nName=%s\nIcon=%s\nExec=foot -a %s -T %s -o locked-title=yes -o resize-by-cells=no %s--font=monospace:size=17 --window-size-pixels=%s sh %s %s\n' \
      "$name" "$out/icons/$id.svg" "$id" "$name" "$extra" "$size" "$2" "$file" >"$out/share/applications/$id.desktop"
  done <<'APPS'
film-notes|Notes|e8a21c|M19 22h26M19 32h26M19 42h16|list|450x440|-o colors-dark.background=fbfbfd -o colors-dark.foreground=252a37 
film-tides|Tides|1c87c9|M13 27c7-8 12 8 19 0s12 8 19 0M13 40c7-8 12 8 19 0s12 8 19 0|tides|500x430
film-garden|Garden|3a9d5d|M32 50V30M32 32c-2-11-9-15-18-14 0 9 7 15 18 14M32 28c2-9 9-14 18-13 0 9-7 14-18 13|garden|600x370
film-letters|Letters|d9573b|M14 20h36v25H14zM15 22l17 14 17-14|letters|620x370|-o colors-dark.background=fbfbfd -o colors-dark.foreground=252a37 
APPS
}
