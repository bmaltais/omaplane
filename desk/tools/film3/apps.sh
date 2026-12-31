# shellcheck shell=bash
# The apps of the flat scenes, real ones, sourced by session.sh: `film_apps DIR DESK` writes DIR/share
# (XDG_DATA_DIRS: the system's shared data, but only these apps are listed), a made-up home with the shipped
# pictures in it. So no list of what is installed here is in the picture.
film_apps() {
  local dir=$1 desk=$2 entry
  mkdir -p "$dir/share/applications" "$dir/home/Pictures"
  for entry in /usr/share/*; do
    [ "$entry" = /usr/share/applications ] || ln -s "$entry" "$dir/share/"
  done
  for entry in blender org.gnome.DiskUtility org.gnome.Papers libreoffice-writer libreoffice-calc libreoffice-draw \
    libreoffice-impress org.kde.kdenlive com.obsproject.Studio com.github.xournalpp.xournalpp; do
    [ ! -f "/usr/share/applications/$entry.desktop" ] || cp "/usr/share/applications/$entry.desktop" "$dir/share/applications/"
  done
  cp "$desk"/../looks/wallpapers/*.jpg "$dir/home/Pictures/"
  printf "PROMPT_COMMAND=\nPS1='\\\\[\\\\e[38;5;208m\\\\]desk \$ \\\\[\\\\e[0m\\\\]'\n" >"$dir/rc"
  printf 'cal -n 3 --color=always\necho\nls --color=always\n' >>"$dir/rc"
  # Files without its side bar (it names this computer's drives), its menu and its status line, its pictures large
  mkdir -p "$XDG_CONFIG_HOME/glib-2.0/settings"
  cat >"$XDG_CONFIG_HOME/glib-2.0/settings/keyfile" <<'EOF'
[org/nemo/window-state]
start-with-sidebar=false
start-with-menu-bar=false
start-with-status-bar=false

[org/nemo/icon-view]
default-zoom-level='largest'
captions=['none','none','none']
EOF
  app "$dir" terminal Terminal foot System "foot -a terminal -T Terminal -o locked-title=yes -o resize-by-cells=no --font=monospace:size=11 --window-size-pixels=780x500 sh -c \"cd $desk && exec bash --noprofile --rcfile $dir/rc -i\""
  app "$dir" nemo Files system-file-manager Utility "nemo --no-desktop $dir/home/Pictures"
  app "$dir" pictures Pictures mpv Graphics "mpv --wayland-app-id=pictures --no-config --no-osc --no-terminal --image-display-duration=inf --keepaspect-window=no --panscan=1.0 --title=Pictures --autofit=760x430 $dir/home/Pictures/mirror-peak.jpg"
}

app() {
  printf '[Desktop Entry]\nType=Application\nName=%s\nIcon=%s\nCategories=%s;\nStartupWMClass=%s\nExec=%s\n' \
    "$3" "$4" "$5" "$2" "$6" >"$1/share/applications/$2.desktop"
}
