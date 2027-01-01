#!/usr/bin/env bash
# Installs omaplane's newest release for you alone, in your home folder and without sudo, or updates it; and takes it
# away again.
#   curl -fsSL https://raw.githubusercontent.com/bmaltais/omaplane/main/install.sh | bash
#   ... | bash -s remove     takes omaplane, its keys and its start at login away; your settings stay
#   ... | bash -s doctor     looks for what usually goes wrong, mends what can be mended and says the rest
#   ... | bash -s keys       only hands Omarchy's Super keys to omaplane while it has the focus, and has links from
#                            outside (a herdr or tmux shell) open in omaplane while it is in front
#   ... | bash -s no-keys    only ends both
#   ... | bash -s no-login   ends its start at login (which is off until you turn it on in omaplane)
# A first install does `keys` too; an update leaves them as you have them. omaplane never starts by itself unless asked.
#   install.sh file PACKAGE  the same install from a package that is here, such as one of your own build
# Where omaplane is installed as a pacman package, that is what is updated and removed: pacman asks, with sudo.
set -euo pipefail

repo=https://github.com/bmaltais/omaplane
data=${XDG_DATA_HOME:-$HOME/.local/share}
# the program and its looks. Not $data/omaplane: what is yours is there
app=$data/omaplane-app
launcher=$HOME/.local/bin/omaplane
entry=$data/applications/omaplane.desktop
icon=$data/icons/hicolor/scalable/apps/omaplane.svg
mark="# Written by omaplane's install.sh"
bindings=${XDG_CONFIG_HOME:-$HOME/.config}/hypr/bindings.lua
# our line there, whichever copy of the file it names
line='^pcall(dofile, .*/hypr/omaplane\.lua")'
unit=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/omaplane.service
# the launchers our stand-in answers for, in ~/.local/bin (desk/src/open_inside.blood has the same names)
bin=$HOME/.local/bin
stand_ins="omarchy-launch-browser omarchy-launch-webapp omarchy-launch-files omarchy-launch-editor xdg-terminal-exec"

packaged() { pacman -Q omaplane >/dev/null 2>&1; }

# the keys' file: of the copy in the home folder, the package, or the copy of the repository this is run from
keys_file() {
  local file
  for file in "$app/hypr/omaplane.lua" /usr/share/omaplane/hypr/omaplane.lua \
    "$(cd "$(dirname "${BASH_SOURCE[0]:-/}")" 2>/dev/null && pwd)/desk/hypr/omaplane.lua"; do
    [ ! -e "$file" ] || { echo "$file"; return; }
  done
}

say() { printf '\033[1m%s\033[0m\n' "$*"; }
fail() { printf 'omaplane: %s\n' "$*" >&2; exit 1; }

keys() {
  local lua
  lua=$(keys_file)
  [ -n "$lua" ] || fail "omaplane is not installed, so there are no keys to hand over"
  [ -e "$bindings" ] || { echo "No $bindings here: Omarchy's keys are left as they are."; return; }
  if ! grep -q "$line" "$bindings"; then
    # a last line without its end gets one first
    [ -z "$(tail -c 1 "$bindings")" ] || echo >>"$bindings"
    printf 'pcall(dofile, "%s")\n' "$lua" >>"$bindings"
  fi
  echo "Omarchy's Super keys act in omaplane while it has the focus."
}

no_keys() {
  [ ! -e "$bindings" ] || sed -i --follow-symlinks "\\|$line|d" "$bindings"
  echo "Omarchy's Super keys are as they were."
}

# whether the file `$1` is a stand-in of ours: a file, not a link, with our line
stand_ours() { [ -f "$1" ] && [ ! -L "$1" ] && grep -q '^# omaplane-stand-in:' "$1"; }

# the stand-in's own file, beside the keys' one ("": this omaplane has none)
stand_file() {
  local lua
  lua=$(keys_file)
  [ -z "$lua" ] || [ ! -f "${lua%/*}/open-inside.sh" ] || echo "${lua%/*}/open-inside.sh"
}

# puts the stand-ins in; a file of the person's stays. With `ours`: only brings those that are there up to date
links() {
  local script name file
  script=$(stand_file)
  [ -n "$script" ] || { [ "${1-}" = ours ] || echo "This omaplane cannot open links from outside yet."; return; }
  for name in $stand_ins; do
    file=$bin/$name
    if stand_ours "$file"; then
      install -m755 "$script" "$file"
    elif [ "${1-}" = ours ]; then
      continue
    elif [ -e "$file" ] || [ -L "$file" ]; then
      echo "$file is yours and stays as it is: what $name opens, it opens as before."
    else
      install -Dm755 "$script" "$file"
    fi
  done
  [ "${1-}" = ours ] || echo "Links from outside open in omaplane while it is in front."
}

no_links() {
  local name file
  for name in $stand_ins; do
    file=$bin/$name
    if stand_ours "$file"; then
      rm -f "$file"
    elif [ -e "$file" ] || [ -L "$file" ]; then
      echo "$file is not omaplane's and stays."
    fi
  done
  echo "Links from outside open as ever."
}

no_login() {
  # only a unit that omaplane wrote (desk/src/at_login.blood)
  if [ -e "$unit" ] && grep -q '^# Written by omaplane' "$unit"; then
    systemctl --user disable omaplane.service >/dev/null 2>&1 || true
    rm -f "$unit"
  fi
  echo "omaplane does not start by itself: you log in to Omarchy as ever."
}

# whether the file `$1` is ours to write or remove: not there, or written by this script
ours() { [ ! -e "$1" ] || grep -qF "$mark" "$1"; }

# what the program needs and this computer lacks
missing() {
  local tool
  ldd "$1" 2>&1 | sed -n 's/^\s*\(.*\) => not found.*/\1/p'
  for tool in curl tmux; do command -v "$tool" >/dev/null || echo "$tool"; done
}

# puts the package `$1` of version `$2`, unpacked in `$3`, in the home folder
settle() {
  local new=$3/new file lacks
  mkdir -p "$3/box" "$new/program"
  bsdtar -xf "$1" -C "$3/box" usr
  mv "$3/box/usr/lib/omaplane/looks" "$3/box/usr/share/omaplane/hypr" "$3/box/usr/share/licenses" "$new/"
  # the program, and what it looks for beside itself
  mv "$3/box/usr/lib/omaplane/"* "$new/program/"
  lacks=$(missing "$new/program/omaplane" | tr '\n' ' ')
  [ -z "$lacks" ] || fail "this computer lacks what omaplane needs: $lacks- update Omarchy and try again; nothing was changed"
  for file in "$launcher" "$entry"; do ours "$file" || fail "$file is there and is not this script's: move it away first; nothing was changed"; done
  (cd "$new" && find . -type f -print0 | xargs -0 sha256sum) >"$3/files"
  mkdir -p "$app" "$(dirname "$launcher")" "$(dirname "$entry")" "$(dirname "$icon")"
  # an omaplane that is open goes on with the program it started with
  cp -R --remove-destination "$new/." "$app/"
  (cd "$app" && find . -type f) | while read -r file; do [ -e "$new/$file" ] || rm -f "$app/$file"; done
  cp "$3/files" "$app/files"
  echo "$2" >"$app/version"
  # the program finds its looks beside the folder it is started in
  printf '#!/bin/sh\n%s\ncd "%s" && exec ./omaplane "$@"\n' "$mark" "$app/program" >"$launcher"
  chmod +x "$launcher"
  { echo "$mark"; sed "s|^Exec=.*|Exec=\"$launcher\"|" "$3/box/usr/share/applications/omaplane.desktop"; } >"$entry"
  cp "$3/box/usr/share/icons/hicolor/scalable/apps/omaplane.svg" "$icon"
}

# `again`: also when the newest is there already
install_newest() {
  command -v pacman >/dev/null || fail "this needs Arch Linux with Omarchy (no pacman here)"
  [ "$(uname -m)" = x86_64 ] || fail "omaplane is built for x86_64 only"
  [ "$(id -u)" != 0 ] || fail "run this as yourself, without sudo"
  local latest version now="" file
  latest=$(curl -fsSLI -o /dev/null -w '%{url_effective}' "$repo/releases/latest") || fail "GitHub could not be reached"
  version=${latest##*/v}
  [[ $version =~ ^[0-9]+(\.[0-9]+)*$ ]] || fail "the newest release was not found"
  # (a copy put there by hand has its version beside the program only; updated, its keys too stay as they are)
  if packaged; then now=$(pacman -Q omaplane) now=${now#omaplane } now=${now%-*}; elif [ -e "$app/version" ]; then now=$(<"$app/version"); elif [ -e "$app/program/version" ]; then now=$(<"$app/program/version"); fi
  [ "${1-}" = again ] || [ "$now" != "$version" ] || { say "omaplane $version is the newest and is installed."; return; }
  dir=$(mktemp -d)
  trap 'rm -rf "$dir"' EXIT
  file=omaplane-$version-1-x86_64.pkg.tar.zst
  say "Fetching omaplane $version"
  (cd "$dir" && curl -fL --progress-bar -O "$repo/releases/download/v$version/$file" \
    && curl -fsSL -O "$repo/releases/download/v$version/$file.sha256" && sha256sum -c --quiet "$file.sha256") \
    || fail "omaplane did not come whole; nothing was changed"
  if packaged; then
    # this script may be what stands on the standard input: pacman's question is for the person
    # shellcheck disable=SC2024
    sudo pacman -U "$dir/$file" </dev/tty
  else
    settle "$dir/$file" "$version" "$dir"
  fi
  if [ -n "$now" ]; then links ours; else keys; links; fi
  say "omaplane $version is installed. Start it from the app menu, or type: omaplane"
  echo "It does not start by itself, and Omarchy is as it was: quit it (Q) and you are back."
}

# from the package file `$1`, which nobody has checked but you
install_file() {
  [ -f "${1-}" ] || fail "name the package file: install.sh file desk/build/omaplane-VERSION-1-x86_64.pkg.tar.zst"
  ! packaged || fail "omaplane is installed as a pacman package. Remove that first: sudo pacman -R omaplane"
  local version=${1##*/omaplane-} first=yes
  [ ! -e "$app/version" ] || first=no
  dir=$(mktemp -d)
  trap 'rm -rf "$dir"' EXIT
  settle "$1" "${version%%-*}" "$dir"
  if [ "$first" = no ]; then links ours; else keys; links; fi
  say "omaplane ${version%%-*} is installed from $1"
}

remove() {
  no_login >/dev/null
  no_keys
  no_links
  # shellcheck disable=SC2024
  if packaged; then sudo pacman -R omaplane </dev/tty; fi
  if [ -e "$app/version" ]; then
    rm -rf "$app"
    rm -f "$icon"
  fi
  local file
  for file in "$launcher" "$entry"; do if ours "$file"; then rm -f "$file"; fi; done
  say "omaplane is removed. If it is still open, it closes when you quit it."
  echo "Your settings stay in ~/.config/omaplane, ~/.local/state/omaplane and ~/.local/share/omaplane; delete those too if you want nothing left."
}

good() { printf '  \033[32mok\033[0m     %s\n' "$*"; }
mended() { printf '  \033[33mmended\033[0m %s\n' "$*"; }
wrong() { printf '  \033[31mwrong\033[0m  %s\n' "$*"; bad=$((bad + 1)); }

# whether the files that our lines name are there
named_there() {
  local file
  while read -r file; do [ -e "$file" ] || return 1; done < <(sed -n 's/^pcall(dofile, "\(.*\/hypr\/omaplane\.lua\)").*/\1/p' "$bindings")
}

doctor_links() {
  local name file found script ours=0 before=$bad
  script=$(stand_file)
  for name in $stand_ins; do
    file=$bin/$name
    if ! stand_ours "$file"; then
      [ ! -e "$file" ] && [ ! -L "$file" ] || echo "  $file is yours: what $name opens, it opens as before."
      continue
    fi
    ours=$((ours + 1))
    if [ -n "$script" ] && [ "$(sha256sum <"$script")" != "$(sha256sum <"$file")" ]; then
      install -m755 "$script" "$file"
      mended "$file was an older omaplane's"
    fi
    found=$(command -v "$name" || true)
    [ -x "$file" ] && [ "$found" -ef "$file" ] ||
      wrong "in this shell $name is ${found:-not found}, not $file: what it opens is not brought into omaplane (put $bin first on PATH)"
  done
  if [ "$ours" = 0 ]; then
    good "links from outside open as ever (to have them open in omaplane: the same command with keys)"
  elif ! command -v jq >/dev/null || ! command -v hyprctl >/dev/null; then
    wrong "links from outside open as ever: jq or hyprctl is missing"
  elif [ "$bad" = "$before" ]; then
    good "links from outside open in omaplane while it is in front"
  fi
}

doctor() {
  bad=0
  local lines vulkan lacks again="curl -fsSL https://raw.githubusercontent.com/bmaltais/omaplane/main/install.sh | bash"
  say "omaplane's doctor"
  if packaged; then
    if [ -z "$(pacman -Qkq omaplane 2>/dev/null)" ]; then good "$(pacman -Q omaplane) is installed as a package and whole"; else
      echo "  Files of the package are missing: it is installed again."
      install_newest again
      mended "the package is whole again"
    fi
    [ ! -e "$app/version" ] || wrong "it is in your home folder too, and one of the two is in the way: sudo pacman -R omaplane"
  elif [ ! -e "$app/version" ]; then
    wrong "omaplane is not installed. Install it: $again"
  elif (cd "$app" && sha256sum -c --quiet files) >/dev/null 2>&1 && [ -x "$launcher" ] && [ -e "$entry" ]; then
    good "omaplane $(<"$app/version") is installed in your home folder and whole"
  else
    echo "  Files are missing or damaged: it is installed again."
    install_newest again
    mended "omaplane is whole again"
  fi
  if [ -e "$app/version" ]; then
    lacks=$(missing "$app/program/omaplane" | tr '\n' ' ')
    [ -z "$lacks" ] || wrong "this computer lacks what omaplane needs: $lacks- update Omarchy"
    case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) wrong "$HOME/.local/bin is not on your PATH: start omaplane from the app menu, or type $launcher" ;; esac
  fi

  if ! command -v vulkaninfo >/dev/null; then
    good "the card was not asked (for that: sudo pacman -S vulkan-tools)"
  else
    vulkan=$(vulkaninfo --summary 2>/dev/null | grep -B5 -E 'deviceType *= PHYSICAL_DEVICE_TYPE_(DISCRETE|INTEGRATED|VIRTUAL)_GPU' || true)
    if grep -qE 'apiVersion *= (1\.[3-9]|[2-9])' <<<"$vulkan"; then
      good "the card draws with Vulkan 1.3 or newer"
    else
      wrong "no card with Vulkan 1.3 answers. Its driver is missing or too old: omaplane cannot draw without it"
    fi
  fi

  if [ -n "${HYPRLAND_INSTANCE_SIGNATURE-}" ]; then good "Hyprland runs"; else wrong "this is no Hyprland session: start omaplane from Omarchy's desktop"; fi

  lines=0
  [ ! -e "$bindings" ] || lines=$(grep -c "$line" "$bindings" || true)
  if [ "$lines" -gt 0 ] && ! named_there; then
    no_keys >/dev/null
    mended "the keys' line named a file that is gone; it is taken out"
  elif [ "$lines" -gt 1 ]; then
    no_keys >/dev/null
    keys >/dev/null
    mended "the keys' line was there $lines times; it is there once"
  elif [ "$lines" = 1 ]; then
    good "Omarchy's Super keys act in omaplane"
  else
    good "Omarchy's Super keys are left to Omarchy (to change that: the same command with keys)"
  fi

  doctor_links

  if systemctl --user is-failed --quiet omaplane.service 2>/dev/null; then
    systemctl --user reset-failed omaplane.service
    mended "it had given up starting at login after three crashes; it will try again"
  elif systemctl --user is-enabled --quiet omaplane.service 2>/dev/null; then
    good "it starts at login"
  fi

  if [ "$bad" = 0 ]; then say "Nothing is wrong."; else
    say "$bad to look at, above."
    echo "Still stuck? Say what happens, with the lines above, at $repo/issues"
    return 1
  fi
}

case ${1-install} in
  install) install_newest ;;
  file) install_file "${2-}" ;;
  remove) remove ;;
  doctor) doctor ;;
  keys) keys; links ;;
  no-keys) no_keys; no_links ;;
  no-login) no_login ;;
  *) fail "not known: $1 (install, file, remove, doctor, keys, no-keys, no-login)" ;;
esac
