#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329,SC2086,SC2016
# Whatever is started from the desk, or from an app in it, opens in it, while copies of the same programs run
# outside (../launch/src/inside.blood). Omarchy's own scripts are run, on a private session bus and a made-up
# `systemd --user`; scratch homes and profiles, no network, no keyring, no real agent. Needs Omarchy, ghostty,
# foot, tmux, Chrome or Chromium and GTK 4 for Python. About half a minute; pictures and logs go to OUT.
#   tools/inside.sh [OUT]
# terminals: the Terminal entry, a Terminal=true app and a TUI, in ghostty and then in foot, shells kept.
# apps:      the browser, a web app and a link; a GTK app; and one that hands its starts to the copy outside.
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"
: "${OMARCHY_PATH:?this check runs the scripts of Omarchy}"

quiet='--password-store=basic --no-first-run --no-default-browser-check --disable-background-networking --disable-component-update --proxy-server=http://127.0.0.1:9 --ozone-platform=wayland'

entries() {
  entry test-terminal Terminal omarchy-launch-terminal
  entry test-true Says 'say-where true-app'
  echo 'Terminal=true' >>"$out/data/applications/test-true.desktop"
  entry test-tui Tui 'omarchy-launch-tui say-where tui'
  entry omarchy-browser Browser 'omarchy-launch-browser %U'
  entry chromium-test 'Test Browser' 'test-browser %U'
  entry test-web Web 'omarchy-launch-webapp http://omaplane.invalid/'
  entry test-link Link 'xdg-open http://omaplane.invalid/'
  entry test-gtk Plain test-gtk
  entry test-unique Unique test-unique
}

sockets() { find "$XDG_RUNTIME_DIR/omaplane/shells" -name '*.sock' 2>/dev/null | wc -l; }
# the windows on the hidden screen itself, the desk's left aside
windows_outside() { swaymsg -t get_tree | jq -r '.. | objects | select(.pid? and .app_id) | .app_id' | grep -vx omaplane | sort | tr '\n' ' '; }
wait_for() { # what, a command that must succeed
  local what=$1
  shift
  for _ in $(seq 200); do
    if "$@"; then return 0; fi
    sleep 0.1
  done
  fail "$what: $(plane)"
}
running() { [ "$(plane | grep -o 'slab\.[0-9]* running' | wc -l)" = "$1" ]; }
slabs() { plane | grep -o 'slab\.[0-9]* [a-z]*' | wc -l; }
none_outside() { # after what
  sleep 1
  [ "$(windows_outside)" = "$before" ] || fail "$1: outside now $(windows_outside)(were: $before)"
}
program() { # name, then its text on stdin
  cat >"$dir/bin/$1"
  chmod +x "$dir/bin/$1"
}

# A session as a person's: their own programs, their bus, and a manager of services, all outside the desk.
outside_world() {
  mkdir -p "$dir/bin" "$XDG_CONFIG_HOME"
  # kept: what the started apps say (omaplane/apps.log) stays with the pictures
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
  program systemd-run <<EOF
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
EOF
  program say-where <<EOF
#!/bin/sh
echo "\$WAYLAND_DISPLAY" >"$dir/\$1"
exec sleep 60
EOF
}

# the browsers started inside: they leave the desk's process group, and write over their environment, so they are
# known by the files they hold in the desk's profiles
browsers_inside() {
  local p
  for p in $(pgrep -x 'chrome|chromium' || true); do
    if grep -qF " $out/data/omaplane/" < <(ls -l "/proc/$p/fd" 2>/dev/null); then echo "$p"; fi
  done
}
# the next desk is not to meet the last one's browser while it goes
afresh() {
  stop
  local p
  for p in $(browsers_inside); do kill "$p" 2>/dev/null || true; done
  wait_for "the browser inside does not end" eval '[ -z "$(browsers_inside)" ]'
}

# shellcheck disable=SC2317
end_world() {
  afresh
  local p
  for p in $(pgrep -x 'chrome|chromium|chrome_crashpad|ghostty' || true); do
    if [[ "$(tr '\0' '\n' 2>/dev/null <"/proc/$p/environ" || true)" == *"HOME=$HOME"$'\n'* ]]; then kill "$p" 2>/dev/null || true; fi
  done 2>/dev/null
  # the outer browser, by its profile's lock
  p=$(readlink "$XDG_CONFIG_HOME/google-chrome/SingletonLock" "$XDG_CONFIG_HOME/chromium/SingletonLock" 2>/dev/null | head -1 || true)
  [ -z "$p" ] || kill "${p##*-}" 2>/dev/null || true
  kill $pointer $bus 2>/dev/null || true
  sleep 0.5
  # the linter stumbles over the links in a browser's profiles
  rm -rf "$out/data/omaplane" "$XDG_CONFIG_HOME"
}

part_terminals() {
  trap end_world EXIT
  outside_world
  local socket before shell
  echo com.mitchellh.ghostty.desktop >"$XDG_CONFIG_HOME/xdg-terminals.list"
  ghostty --gtk-single-instance=true >"$dir/outside.log" 2>&1 &
  wait_for "no ghostty outside" eval '[[ "$(windows_outside)" == *ghostty* ]]'
  before=$(windows_outside)

  run --do 'app.start test-terminal' --do 'app.start test-true' --do 'app.start test-tui'
  wait_for "three terminals in ghostty" running 3
  none_outside "ghostty"
  [ "$(plane | grep -o 'app_id=[^ ]*' | grep -c 'ghostty\|org.omarchy')" = 3 ] || fail "not ghostty's: $(plane)"
  logged "the desk's socket" "$dir/desk.log" '^socket '
  socket=$(sed -n 's/^socket //p' "$dir/desk.log")
  wait_for "the Terminal=true app is elsewhere" grep -qx "$socket" "$dir/true-app"
  wait_for "the TUI is elsewhere" grep -qx "$socket" "$dir/tui"
  [ "$(sockets)" = 3 ] || fail "$(sockets) shells kept, not 3"
  grim "$dir/ghostty.png"

  # the Terminal entry's shell, started through setsid and a scope, is kept as any: it outlives the desk
  run --do 'app.start test-terminal'
  wait_for "a terminal" running 1
  wait_for "not kept" eval '[ "$(sockets)" = 1 ]'
  shell=$(tmux -S "$(find "$XDG_RUNTIME_DIR/omaplane/shells" -name '*.sock')" display -p '#{pane_pid}')
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  desk=
  kill -0 "$shell" 2>/dev/null || fail "the shell ended with the desk"
  run
  wait_for "the shell does not come back" running 1
  none_outside "ghostty, back"

  echo foot.desktop >"$XDG_CONFIG_HOME/xdg-terminals.list"
  rm -f "$dir/true-app" "$dir/tui"
  run --do 'app.start test-terminal' --do 'app.start test-tui'
  wait_for "two terminals in foot" running 2
  [ "$(plane | grep -o 'app_id=[^ ]*' | grep -c 'foot\|org.omarchy')" = 2 ] || fail "not foot's: $(plane)"
  wait_for "foot's TUI is elsewhere" grep -q omaplane "$dir/tui"
  wait_for "foot's shells are not kept" eval '[ "$(sockets)" = 2 ]'
  none_outside "foot"
}

part_apps() {
  trap end_world EXIT
  outside_world
  local before browser
  browser=$(command -v google-chrome-stable || command -v chromium)
  program test-browser <<EOF
#!/bin/sh
exec $browser $quiet "\$@"
EOF
  printf '[Default Applications]\nx-scheme-handler/http=omarchy-browser.desktop;chromium-test.desktop\nx-scheme-handler/https=omarchy-browser.desktop;chromium-test.desktop\n' \
    >"$XDG_CONFIG_HOME/mimeapps.list"
  for kind in gtk unique; do
    program "test-$kind" <<EOF
#!/usr/bin/python3
import gi
gi.require_version("Gtk", "4.0")
from gi.repository import Gio, Gtk
app = Gtk.Application(application_id="org.omaplane.Test${kind^}",
                      flags=Gio.ApplicationFlags.NON_UNIQUE if "$kind" == "gtk" else Gio.ApplicationFlags.DEFAULT_FLAGS)
app.connect("activate", lambda a: Gtk.ApplicationWindow(application=a, title="$kind", default_width=300, default_height=200).present())
app.run()
EOF
  done

  # outside: a browser without a window, as Omarchy keeps one, and a copy of each GTK app
  test-browser --no-startup-window --keep-alive-for-test >"$dir/outside.log" 2>&1 &
  wait_for "no browser outside" eval '[ -n "$(find "$XDG_CONFIG_HOME" -name SingletonSocket 2>/dev/null | head -1)" ]'
  test-gtk >>"$dir/outside.log" 2>&1 &
  test-unique >>"$dir/outside.log" 2>&1 &
  wait_for "no GTK apps outside" eval '[[ "$(windows_outside)" == *TestGtk*TestUnique* ]]'
  before=$(windows_outside)

  # the second is handed to the first, inside: its window comes, and no empty slab stays behind
  run --do 'app.start omarchy-browser' --do 'app.start test-web'
  wait_for "the browser and the web app" eval 'running 2 && [ "$(slabs)" = 2 ]'
  [ "$(plane | grep -o 'app_id=[^ ]*chrom' | wc -l)" = 2 ] || fail "not a browser's: $(plane)"
  none_outside "browser and web app"
  grim "$dir/browser.png"

  afresh
  run --do 'app.start test-web'
  wait_for "the web app alone" eval 'running 1 && [[ "$(plane)" == *app_id=chrome-omaplane.invalid* ]]'
  none_outside "web app"

  afresh
  run --do 'app.start test-link'
  wait_for "the link" eval 'running 1 && [[ "$(plane)" == *app_id=*chrom* ]]'
  none_outside "link"

  run --do 'app.start test-gtk'
  wait_for "the GTK app" running 1
  none_outside "GTK app"

  # its copy outside takes the start: not to be helped from here, and the slab says so
  run --do 'app.start test-unique'
  wait_for "the slab does not say where it went" eval '[[ "$(plane)" == *"slab.1 outside"* ]]'
  settle
  grim "$dir/outside.png"
}

checks inside "$@" -- terminals apps
