#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329,SC2086,SC2016
# Terminals keep their shells, and whatever is started from an app in the desk opens in it, while the person's
# own terminal and browser run outside (../launch/src/keep.blood, inside.blood). Omarchy's own scripts are run, on
# a private session bus and a made-up `systemd --user`; scratch homes and profiles, no network, no keyring. Needs
# Omarchy, ghostty, foot, tmux and Chrome or Chromium. Pictures and logs go to OUT.
#   tools/shells.sh [OUT]
# kept:   a shell outlives a desk that is killed, comes back at its place and takes keys; closing its slab ends it.
# update: Update now of the settings, with made-up commands: the update runs in a window here, goes on when desk and
#         host are killed, comes back once and is not started again.
# inside: in ghostty, omarchy-launch-browser opens on a slab; the page plays its film and takes typing.
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
: "${OMARCHY_PATH:?this check runs the scripts of Omarchy}"

quiet='--password-store=basic --no-first-run --no-default-browser-check --disable-background-networking --disable-component-update --proxy-server=http://127.0.0.1:9 --ozone-platform=wayland --autoplay-policy=no-user-gesture-required --window-size=1280,900'

entries() {
  entry test-term Terminal 'foot -o csd.preferred=none -o pad=0x0 -W 60x20 bash --norc'
  entry test-terminal Ghostty omarchy-launch-terminal
  entry chromium-test 'Test Browser' 'test-browser %U'
  cp tools/page.html "$out/data/page.html"
  film "$out/data/v.mp4"
}

sockets() { find "$XDG_RUNTIME_DIR/omaplane/shells" -name '*.sock' 2>/dev/null; }
# the windows on the hidden screen itself, the desk's left aside
windows_outside() { swaymsg -t get_tree | jq -r '.. | objects | select(.pid? and .app_id) | .app_id' | grep -vx omaplane | sort | tr '\n' ' '; }

part_kept() {
  local sock shell x y before n=1
  run --do 'app.start test-term' --do 'app.move slab.1 40 80' --do 'view.set 960 540' --do 'group.new slab.1'
  until_ "a terminal" "slab.1 running"
  settle
  [ "$(sockets | wc -l)" = 1 ] || fail "no kept shell: $(sockets)"
  sock=$(sockets)
  shell=$(tmux -S "$sock" display -p '#{pane_pid}')
  # a click into it gives it the keys, then a line typed
  type_in() {
    read -r x y <<<"$(seen "$n" 100 100)"
    click "$x" "$y"
    until_ "keys to the terminal" " keys=slab.$n "
    sleep 0.3
    wtype -s 120 -d 5 "$1"
    wtype -k Return
  }
  type_in "mark=kept-$$"
  # moved by its bar, so that there is a place to come back to
  read -r x y <<<"$(seen 1 100 -20)"
  point "to $x $y"
  point down
  point "to $((x + 30)) $((y + 60))"
  point up
  settle
  before=$(place slab.1)

  # the desk and the apps' host both die, so that the shell is all that is left (a desk that dies alone leaves its
  # terminals running: apart.sh)
  # shellcheck disable=SC2046  # none or one number
  kill -9 "$desk" $(its_host)
  wait "$desk" 2>/dev/null || true
  desk=
  sleep 0.3
  kill -0 "$shell" 2>/dev/null || fail "the shell ended with the desk"
  run
  # in its group again, under a new number: the group's list kept the old one taken
  until_ "the shell's slab again, in its group" "group 1: slab."
  n=$(plane | sed 's/.*group 1: slab\.\([0-9]*\).*/\1/')
  until_ "the shell runs again" "slab.$n running"
  holds "not where it was: $(place "slab.$n"), was $before" eval '[ "$(place "slab.$n")" = "$before" ]'
  settle
  type_in "echo \$mark >$dir/mark"
  holds "not the same shell" grep -qx "kept-$$" "$dir/mark"
  # the close key on its title bar
  read -r x y <<<"$(seen "$n" $(($(of "slab.$n" 3) - 12)) -20)"
  click "$x" "$y"
  holds "the shell goes on after its slab was closed" bash -c "! kill -0 $shell"
  gone "the slab stays" "slab.$n"
  [ -z "$(sockets)" ] || fail "left behind: $(sockets)"
}

part_update() {
  local x y name ran=$dir/updates
  : >"$ran"
  mkdir -p "$dir/system"
  # shellcheck disable=SC2016 # the scripts' own
  printf '#!/bin/sh\nexec setsid foot -o csd.preferred=none --app-id=org.omarchy.terminal sh -c "$*; read -r _"\n' >"$dir/system/omarchy-launch-floating-terminal-with-presentation"
  printf '#!/bin/sh\necho began >>%s\nsleep 8\necho ended >>%s\n' "$ran" "$ran" >"$dir/system/omarchy-update"
  for name in omarchy-version omarchy-update-available; do printf '#!/bin/sh\necho 4.1.0-1\n' >"$dir/system/$name"; done
  chmod +x "$dir/system/"*
  ln -s "$(command -v tmux)" "$dir/system/tmux"
  export OMAPLANE_SYSTEM=$dir/system
  run --do 'app.close console' --do 'look Glass' --do 'settings update'
  holds "no Update now: $(last system)" eval '[[ "$(last system)" == *set:key:omarchy.update* ]]'
  settle
  read -r x y <<<"$(last system | grep -o 'set:key:omarchy.update [0-9]*,[0-9]*' | sed 's/.* //; s/,/ /')"
  click "$x" "$y"
  holds "the update did not start" grep -q began "$ran"
  holds "it has no window here: $(plane)" eval '[[ "$(plane)" == *app_id=org.omarchy.terminal* ]]'
  [ -z "$(windows_outside)" ] || fail "outside: $(windows_outside)"
  grim "$dir/update.png"
  # shellcheck disable=SC2046  # none or one number
  kill -9 "$desk" $(its_host)
  wait "$desk" 2>/dev/null || true
  desk=
  grep -q ended "$ran" && fail "too late to prove anything"
  holds "the update ended with the desk" grep -q ended "$ran"
  run
  holds "its window did not come back: $(plane)" eval '[[ "$(plane)" == *" running"* ]]'
  sleep 2
  [ "$(grep -c began "$ran")" = 1 ] || fail "the update ran again"
}

# A session as a person's: their own programs, their bus, and a manager of services, all outside the desk.
outside_world() {
  mkdir -p "$dir/bin" "$XDG_CONFIG_HOME"
  export XDG_STATE_HOME=$dir/state
  export PATH=$dir/bin:$OMARCHY_PATH/bin:/usr/local/bin:/usr/bin XDG_CURRENT_DESKTOP=Hyprland GTK_A11Y=none
  unset BROWSER TERMINAL LAUNCH_TERMINAL
  # a bus with no service of the machine's to wake
  printf '<busconfig><type>session</type><listen>unix:dir=%s</listen><policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>\n' \
    "$XDG_RUNTIME_DIR" >"$dir/bus.conf"
  dbus-daemon --config-file="$dir/bus.conf" --print-address=1 --nofork >"$dir/bus" 2>"$dir/bus.log" &
  bus=$!
  for _ in $(seq 50); do [ -s "$dir/bus" ] && break; sleep 0.1; done
  export DBUS_SESSION_BUS_ADDRESS
  DBUS_SESSION_BUS_ADDRESS=$(head -1 "$dir/bus")
  env >"$dir/manager.env"
  cat >"$dir/bin/systemd-run" <<EOS
#!/usr/bin/env bash
# the person's service manager, as far as a start goes: a service has the manager's environment and what
# --setenv names; a scope runs where it is asked from
set=() scope=false
while [[ \${1:-} == -* ]]; do
  case \$1 in
    --scope) scope=true ;;
    --setenv=*=*) set+=("\${1#--setenv=}") ;;
    --setenv=*) n=\${1#--setenv=}; set+=("\$n=\${!n-}") ;;
    --) shift; break ;;
  esac
  shift
done
if \$scope; then exec env "\${set[@]}" "\$@"; fi
mapfile -t manager < <(grep -E '^[A-Za-z_][A-Za-z0-9_]*=' "$dir/manager.env")
setsid -f env -i "\${manager[@]}" "\${set[@]}" "\$@" >>"$dir/services.log" 2>&1
EOS
  printf '#!/bin/sh\nexec %s %s "$@"\n' "$(command -v google-chrome-stable || command -v chromium)" "$quiet" >"$dir/bin/test-browser"
  chmod +x "$dir/bin/systemd-run" "$dir/bin/test-browser"
  printf '[Default Applications]\nx-scheme-handler/http=chromium-test.desktop\nx-scheme-handler/https=chromium-test.desktop\ntext/html=chromium-test.desktop\n' \
    >"$XDG_CONFIG_HOME/mimeapps.list"
  echo com.mitchellh.ghostty.desktop >"$XDG_CONFIG_HOME/xdg-terminals.list"
}

# what was started outside, and inside: the browsers and terminals of this run, known by their scratch home
end_world() {
  stop
  local p
  for p in $(pgrep -x 'chrome|chromium|chrome_crashpad|ghostty' || true); do
    if [[ "$(tr '\0' '\n' 2>/dev/null <"/proc/$p/environ" || true)" == *"HOME=$HOME"$'\n'* ]] ||
      grep -qF " $out/data/omaplane/" < <(ls -l "/proc/$p/fd" 2>/dev/null); then kill "$p" 2>/dev/null || true; fi
  done 2>/dev/null
  # the outer browser, by its profile's lock
  p=$(readlink "$XDG_CONFIG_HOME/google-chrome/SingletonLock" "$XDG_CONFIG_HOME/chromium/SingletonLock" 2>/dev/null | head -1 || true)
  [ -z "$p" ] || kill "${p##*-}" 2>/dev/null || true
  kill $pointer $bus 2>/dev/null || true
  sleep 0.5
  # the linter stumbles over the links in a browser's profiles
  rm -rf "$out/data/omaplane" "$XDG_CONFIG_HOME"
}

part_inside() {
  trap end_world EXIT
  outside_world
  local before x y win
  # outside: the person's terminal, and a browser without a window, as Omarchy keeps one
  ghostty --gtk-single-instance=true >"$dir/outside.log" 2>&1 &
  test-browser --no-startup-window --keep-alive-for-test >>"$dir/outside.log" 2>&1 &
  holds "no ghostty outside" eval '[[ "$(windows_outside)" == *ghostty* ]]'
  holds "no browser outside" eval '[ -n "$(find "$XDG_CONFIG_HOME" -name SingletonSocket 2>/dev/null | head -1)" ]'
  before=$(windows_outside)

  run --do 'app.start test-terminal' --do 'app.move slab.1 40 80' --do 'view.set 960 540'
  until_ "a terminal in ghostty" "slab.1 running"
  has "not ghostty's" plane "app_id=com.mitchellh.ghostty"
  holds "its shell is not kept" eval '[ "$(sockets | wc -l)" = 1 ]'
  settle
  # its middle: a window that sized itself after it was placed may hang over the edge
  read -r x y <<<"$(seen 1 $(($(of slab.1 3) / 2)) $(($(of slab.1 4) / 2)))"
  click "$x" "$y"
  until_ "keys to the terminal" " keys=slab.1 "
  sleep 0.5
  wtype -s 150 -d 5 "omarchy-launch-browser file://$out/data/page.html"
  wtype -k Return
  holds "the browser is not on a slab" eval '[[ "$(plane)" == *"slab.2 running"*chrom* ]]'
  # the film plays in the page
  holds "the page's film does not play" eval '[[ "$(plane)" =~ title=fps=[0-9]+\ frames=[1-9][0-9] ]]'
  sleep 0.5
  [ "$(windows_outside)" = "$before" ] || fail "outside now $(windows_outside)(were: $before)"
  # and the page takes what is typed into its field
  win=$(last apps | grep -oE "[0-9]+ [0-9]+x[0-9]+ at $(of slab.2 1),$(of slab.2 2) " | cut -d' ' -f1)
  read -r x y <<<"$(seen "$win" 190 108)"
  click "$x" "$y"
  until_ "keys to the browser" " keys=slab.2 "
  sleep 0.3
  wtype -s 150 -d 20 quickfox
  until_ "the typing does not arrive" "title=typed=quickfox"
  grim "$dir/inside.png"
}

checks shells "$@" -- kept update inside
