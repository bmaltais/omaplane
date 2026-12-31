#!/usr/bin/env bash
# No look marks another (src/by_look.blood), by pictures in one hidden session: a look reached from another is,
# pixel for pixel, as started in it; what is chosen in one does not show in another; and a settings file of before
# is taken over by its look alone, with a copy kept. About a minute and a half.
#   tools/isolation.sh [OUT]
# shellcheck disable=SC2329,SC2016
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
keeper=("${no_keeper[@]}")

entries() { :; }

# only the folders of this check and its session are ever written or emptied here
ours() {
  case "${XDG_CONFIG_HOME:-}" in "$dir"/home/*) ;; *) return 1 ;; esac
  case "${XDG_STATE_HOME:-}" in "$OMAPLANE_HEADLESS"/*) ;; *) return 1 ;; esac
}

# the desk from a settings file of the text `$1`, then what is asked; its picture as `$2`
picture() {
  ours || { fail "the folders are not the check's own"; exit 1; }
  stop
  rm -rf "$XDG_STATE_HOME/omaplane" "$XDG_CONFIG_HOME/omaplane"
  mkdir -p "$XDG_CONFIG_HOME/omaplane"
  printf '%b' "$1" >"$XDG_CONFIG_HOME/omaplane/settings.conf"
  # whether a desk that remembers nothing has the console is its first look's to say (`[desk] console`), and is then
  # the person's: closed in both pictures
  run --do 'app.close console' "${@:3}"
  settle
  point "to 1200 400"
  sleep 0.5
  settle
  grim "$dir/$2.png"
}

# the look `$1` started, against the desk from the file `$3` with the look then picked, both with what else is asked
# done first. A minute that turns between the two pictures moves the clock: both are taken again, once
as_started() { # look, what, file, more
  local look=$1 name=$1-$2
  for _ in 1 2; do
    picture "look = $look\n" "$name-fresh" "${@:4}"
    picture "$3" "$name" "${@:4}" --do "look $look"
    cmp -s "$dir/$name-fresh.png" "$dir/$name.png" && return 0
  done
  fail "$look $2 is not as started ($dir/$name.png against $dir/$name-fresh.png)"
}

# choices of a look that would show if they reached another
choices() {
  local k
  for k in 'app.accent = emerald' 'app.flat = Off' 'menu.form = Sun' 'dock.size = 96' 'dock.place = Left' 'dock.align = Left' 'clock.show = Never' 'app.desktop_icons = Off'; do
    printf 'look.%s.%s\\n' "$1" "$k"
  done
}

# every window's size, as the desk says them
sizes() { plane | grep -o ' size=[0-9]*x[0-9]*' | tr -d '\n'; }

part_looks() {
  local pair a b
  for pair in Glass:Skylight Skylight:Glass Glass:Moulded Moulded:Glass Skylight:Moulded Moulded:Skylight Glass:Low Skylight:Recessed; do
    a=${pair%:*} b=${pair#*:}
    as_started "$b" "after-$a" "look = $a\n"
  done
  # picked with Settings open: the window takes the new look's size. It stays where it lay, so sizes are held
  for pair in Skylight:Glass Glass:Skylight; do
    a=${pair%:*} b=${pair#*:}
    picture "look = $b\n" "settings-$b" --do settings
    local fresh picked
    fresh=$(sizes)
    picture "look = $a\n" "settings-$b-after-$a" --do settings --do "look $b"
    picked=$(sizes)
    [ -n "$fresh" ] && [ "$fresh" = "$picked" ] || fail "Settings open, $b after $a: $picked, as started $fresh"
  done
}

part_chosen() {
  local pair a b
  for pair in Glass:Skylight Skylight:Glass Glass:Moulded; do
    a=${pair%:*} b=${pair#*:}
    as_started "$b" "after-choices-in-$a" "look = $a\n$(choices "$a")"
  done
  old_file
}

old_file() {
  local conf old='look = Glass\ndock.size = 96\napp.accent = emerald\napp.flat = Off\n'
  conf=$XDG_CONFIG_HOME/omaplane/settings.conf
  picture "$old" old
  [ -f "$conf.before-looks" ] || fail "no copy of the file of before"
  [ "$(cat "$conf.before-looks")" = "$(printf '%b' "$old")" ] || fail "the copy is not the file of before"
  grep -qx 'look.Glass.dock.size = 96' "$conf" || fail "not taken over: $(cat "$conf")"
  grep -qx 'look.Glass.app.flat = Off' "$conf" || fail "not taken over: $(cat "$conf")"
  ! grep -qE '^(dock\.|app\.accent|app\.flat)' "$conf" || fail "a general line stays: $(cat "$conf")"
  # what was chosen is seen in its look as before, and in no other
  picture 'look = Glass\nlook.Glass.dock.size = 96\nlook.Glass.app.accent = emerald\nlook.Glass.app.flat = Off\n' new
  # a minute that turned between them moved the clock: both again, once
  if ! cmp -s "$dir/old.png" "$dir/new.png"; then
    picture "$old" old
    picture 'look = Glass\nlook.Glass.dock.size = 96\nlook.Glass.app.accent = emerald\nlook.Glass.app.flat = Off\n' new
    cmp -s "$dir/old.png" "$dir/new.png" || fail "the look of a file of before is not as it was"
  fi
  as_started Skylight after-old "$old"
  as_started Moulded after-old "$old"
}

checks isolation "$@" -- looks chosen
