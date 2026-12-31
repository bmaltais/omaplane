#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329,SC2016
# Omarchy's window and app keys as they reach omaplane (../hypr/omaplane.lua hands them over): a terminal comes,
# apps are minimised, brought back, filled, left and closed by them, the app with the keys is told none of them,
# and omaplane stays. Stand-ins take the place of Omarchy's launchers. Needs foot. Pictures and logs go to OUT.
#   tools/superkeys.sh [OUT]
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"

entries() {
  mkdir -p "$out/bin"
  # the app the keys are pressed over: every byte it is given lands in a file
  printf '#!/bin/sh\nstty raw -echo\nexec cat >"$1"\n' >"$out/bin/listen"
  entry test-listen Listener "foot -o csd.preferred=none $out/bin/listen $out/typed"
  local name
  mkdir -p "$out/there"
  for name in terminal browser files editor; do
    printf '#!/bin/sh\necho "%s $PWD $*" >>"$HOME/launched"\nexec foot -o csd.preferred=none -T %s sleep 100\n' \
      "$name" "$name" >"$out/bin/omarchy-launch-$name"
    [ "$name" != terminal ] || sed -i "s|^exec foot|cd '$out/there'\nexec foot|" "$out/bin/omarchy-launch-$name"
  done
  mv "$out/bin/omarchy-launch-files" "$out/bin/xdg-open"
  chmod +x "$out/bin/"*
}

# a key with the logo key held, and with `shift` before it with Shift too
super() {
  local held=(-M logo) let_go=(-m logo)
  if [ "$1" = shift ]; then
    held+=(-M shift)
    let_go+=(-m shift)
    shift
  fi
  press "${held[@]}" -k "$1" "${let_go[@]}"
}
# nothing runs on: what was pressed had its effect, or none, by now
started() { # what, how many launches there are to be
  local what=$1 n=$2
  holds "$what" eval "[ \"\$(wc -l <'$dir/home/launched')\" = $n ]"
}
parked() { [[ "$(plane)" == *"| $1 parked "* ]]; }

part_keys() {
  : >"$dir/home/launched"
  export PATH="$out/bin:$PATH"
  run --do 'app.start test-listen'
  until_ "the listener" "slab.1 running"
  settle
  local x y
  read -r x y <<<"$(on1 100 100)"
  click "$x" "$y"
  until_ "keys to the listener" " keys=slab.1 "
  press z
  holds "the listener hears a plain key" grep -q z "$out/typed"

  super Return
  started "Super+Enter starts a terminal" 1
  grep -qE '^terminal .* --(dir|pid)=' "$dir/home/launched" || fail "no folder asked: $(cat "$dir/home/launched")"
  until_ "a terminal on the plane, with the keys" " keys=slab.2 "
  settle
  # minimised, and back: the keys go to the listener meanwhile
  super m
  holds "Super+M minimises the app in use" parked slab.2
  until_ "the keys go to the one used before" " keys=slab.1 "
  settle
  # over the listener: filled and put back, and a way with nothing there
  super f
  super f
  super Up
  [ "$(od -An -c "$out/typed" | tr -d ' ')" = z ] || fail "the app was told a key: $(od -c "$out/typed")"
  super w
  gone "Super+W closes the app in use" slab.1
  alive
  settle
  super m
  holds "Super+M brings the minimised one back" eval '! parked slab.2'
  until_ "with the keys" " keys=slab.2 "
  settle
  # a second listener, so that what follows is pressed over an app that hears
  press -M logo -k Return -m logo
  started "a second terminal" 2
  # the first one's shell went elsewhere: the second starts there (by the folder, or by the window's process)
  grep -qE " $out/there |--pid=" <<<"$(tail -1 "$dir/home/launched")" || fail "not in the folder of the terminal in use: $(tail -1 "$dir/home/launched")"
  until_ "a second terminal" " keys=slab.3 "
  settle
  super shift b
  started "Super+Shift+B starts the browser" 3
  until_ "the browser" " keys=slab.4 "
  settle
  super shift f
  started "Super+Shift+F starts the file manager" 4
  until_ "the files" " keys=slab.5 "
  settle
  super shift n
  started "Super+Shift+N starts the editor" 5
  until_ "the editor" " keys=slab.6 "
  settle
  super shift Return
  started "Super+Shift+Enter starts the browser" 6
  until_ "the second browser" " keys=slab.7 "
  settle
  local size
  size=$(of slab.7 3)x$(of slab.7 4)
  super f
  holds "Super+F fills the view with it" eval '[ "$(of slab.7 3)x$(of slab.7 4)" != "'"$size"'" ]'
  settle
  super f
  holds "Super+F puts it back" eval '[ "$(of slab.7 3)x$(of slab.7 4)" = "'"$size"'" ]'
  settle
  say "plane: $(plane)"
  super Left
  holds "Super+Left goes to an app" eval '[[ "$(plane)" != *" keys=slab.7 "* ]]'
  settle
  say "plane: $(plane)"
  super q
  holds "Super+Q closes the app in use" eval '[ "$(plane | grep -o "| slab\.[0-9]*" | wc -l)" = 5 ]'
  alive
  # with no app in use they do nothing: the view is home, and the keys are the desk's
  press -M ctrl -k Escape -m ctrl
  press -k Escape
  until_ "no app in use" " focus= keys= "
  local before
  before=$(plane)
  super w
  super f
  super m
  alive
  [ "$(plane)" = "$before" ] || fail "with no app in use something happened: $(plane)"
}

# an app that fills the view does not hide one started over it
part_filled() {
  export PATH="$out/bin:$PATH"
  run --do 'app.start test-listen'
  until_ "the listener" "slab.1 running"
  settle
  local x y
  read -r x y <<<"$(on1 100 100)"
  click "$x" "$y"
  until_ "keys to the listener" " keys=slab.1 "
  local size
  size=$(of slab.1 3)x$(of slab.1 4)
  super f
  holds "it fills the view" eval '[ "$(of slab.1 3)x$(of slab.1 4)" != "'"$size"'" ]'
  settle
  super Return
  until_ "a terminal over it, with the keys" " keys=slab.2 "
  settle
  # as a small one of the shape it keeps
  holds "the filled one is back in its place" eval '[ "$(of slab.1 3)" = "'"${size%x*}"'" ]'
  say "plane: $(plane)"
  grim "$dir/started-over-filled.png"
  alive
}

checks superkeys "$@" -- keys filled
