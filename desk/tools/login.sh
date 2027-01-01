#!/usr/bin/env bash
# Start at login (src/at_login.blood), in hidden sways. `switch`: a stand-in systemctl that refuses, and a unit of
# that name that is not ours. `session`: a systemd of the check's own (its own runtime, config and unit folders, a
# cgroup under this shell's), never the person's: the desk's switch writes and enables the unit, the target starts
# it, and it is crashed, restarted, quit, met by a desk started by hand, and logged out. Under a minute.
# `keys`: the other switch of the machine's state, *Super keys in omaplane* (src/keys_switch.blood), on made-up bindings.
#   tools/login.sh [OUT]
# the parts are run by name, by window.sh's checks
# shellcheck disable=SC2329,SC2016
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"

entries() {
  entry test-alpha 'Alpha Shell' 'foot -o csd.preferred=none bash --norc --noprofile'
  entry test-bravo 'Bravo Shell' 'foot -o csd.preferred=none bash --norc --noprofile'
}
unit_file() { echo "$XDG_CONFIG_HOME/systemd/user/omaplane.service"; }
# a copy of the desk in a folder whose name a unit has to escape
place_desk() {
  bin="$dir/a 100% place"
  mkdir -p "$bin" "$dir/looks"
  cp build/desk "$bin/omaplane"
  cp -R ../looks/. "$dir/looks/"
}
# a desk started by hand from that copy, which moves the switch to $1
switch_to() {
  : >"$dir/desk.log"
  (cd "$bin" && exec ./omaplane --demo-sound --stats --do "setting.set app.at_login $1") >"$dir/desk.log" 2>&1 &
  desk=$!
}
hand_gone() {
  kill "$desk"
  wait "$desk" 2>/dev/null || true
  desk=
}

part_switch() {
  export XDG_STATE_HOME=$dir/state
  place_desk
  mkdir "$dir/bin"
  printf '#!/bin/sh\necho "$@" >>%q\necho "Failed to connect to bus: no such file" >&2\nexit 1\n' "$dir/asked" >"$dir/bin/systemctl"
  chmod +x "$dir/bin/systemctl"
  export PATH="$dir/bin:$PATH"
  switch_to 1
  logged "no word of the failure" "$dir/desk.log" 'Cannot turn Start at login on: Failed to connect'
  grep -q -- '--user enable omaplane.service' "$dir/asked" || fail "not asked: $(cat "$dir/asked")"
  [ ! -e "$(unit_file)" ] || fail "a unit that could not be enabled is left"
  sleep 1.5
  [ "$(grep -c 'Cannot turn' "$dir/desk.log")" = 1 ] || fail "tried again and again"
  ! grep -q at_login "$XDG_CONFIG_HOME/omaplane/settings.conf" 2>/dev/null || fail "the switch is in the settings' file"
  hand_gone
  printf '[Unit]\nDescription=mine\n' >"$(unit_file)"
  : >"$dir/asked"
  switch_to 1
  logged "no word of the foreign unit" "$dir/desk.log" 'omaplane did not write'
  [ "$(cat "$(unit_file)")" = "$(printf '[Unit]\nDescription=mine')" ] || fail "the foreign unit was written over"
  [ ! -s "$dir/asked" ] || fail "asked of systemctl: $(cat "$dir/asked")"
  hand_gone
  : >"$dir/desk.log"
  (cd "$bin" && exec ./omaplane --demo-sound --stats) >"$dir/desk.log" 2>&1 &
  desk=$!
  logged "the desk did not start" "$dir/desk.log" '^socket '
  sleep 1
  mkdir -p "$XDG_CONFIG_HOME/systemd/user/graphical-session.target.wants"
  ln -s ../omaplane.service "$XDG_CONFIG_HOME/systemd/user/graphical-session.target.wants/omaplane.service"
  ask 'start at login'
  logged "enabled outside, not shown" "$dir/desk.log" 'Cannot turn Start at login off: .*did not write'
  hand_gone
  say "a refusal is said and leaves nothing; a unit that is not ours is left alone; one enabled outside shows on"
}

# Super keys in omaplane: the switch writes and takes its line, follows the file, and says why it cannot
part_keys() {
  local bindings=$XDG_CONFIG_HOME/hypr/bindings.lua was=$dir/bindings.was line
  place_desk
  mkdir -p "$dir/hypr" "$XDG_CONFIG_HOME/hypr"
  cp hypr/omaplane.lua "$dir/hypr/"
  line="pcall(dofile, \"$dir/hypr/omaplane.lua\")"
  printf -- '-- mine\no.bind("SUPER + X", "Mine", "mine")\n' >"$bindings"
  cp "$bindings" "$was"
  (cd "$bin" && exec ./omaplane --demo-sound --stats) >"$dir/desk.log" 2>&1 &
  desk=$!
  logged "the desk did not start" "$dir/desk.log" '^socket '
  sleep 1
  ask 'super keys'
  holds "not on" eval 'grep -qxF -- "$line" "$bindings"'
  [ "$(head -n 2 "$bindings")" = "$(cat "$was")" ] || fail "more than our line changed: $(cat "$bindings")"
  cmp -s "$bindings.omaplane-bak" "$was" || fail "no copy of the file as it was"
  # the search stays with the switch chosen: Enter moves it again
  wtype -s 300 -k Return
  holds "not off again" cmp -s "$bindings" "$was"
  # put there outside: the switch shows on, so the next press takes it away
  echo "$line" >>"$bindings"
  sleep 2.5
  wtype -s 300 -k Return
  holds "a line put there outside was not followed" cmp -s "$bindings" "$was"
  rm "$bindings"
  wtype -s 300 -k Return
  logged "no word of the missing file" "$dir/desk.log" 'Cannot turn Super keys in omaplane on: there is no '
  [ ! -e "$bindings" ] || fail "a file was made"
  sleep 1.5
  [ "$(grep -c 'Cannot turn' "$dir/desk.log")" = 1 ] || fail "tried again and again"
  ! grep -q super_keys "$XDG_CONFIG_HOME/omaplane/settings.conf" 2>/dev/null || fail "the switch is in the settings' file"
  hand_gone
  say "the Super keys' switch writes and takes its line only, follows the file, and says why it cannot"
}

# every process of the check's own systemd
of_manager() { find "$sub" -name cgroup.procs -exec cat {} + 2>/dev/null; }
end_manager() {
  local p
  [ -n "${sub:-}" ] && [ -d "$sub" ] || return 0
  # it is ours and keeps nothing: ended outright
  kill -9 "$manager" 2>/dev/null || true
  wait "$manager" 2>/dev/null || true
  for p in $(of_manager); do kill -9 "$p" 2>/dev/null || true; done
  for _ in $(seq 50); do
    [ -z "$(of_manager)" ] && break
    sleep 0.1
  done
  find "$sub" -depth -type d -exec rmdir {} + 2>/dev/null || fail "a cgroup stays: $sub"
  # its folders that nothing may open, which the session could not remove
  chmod -R u+rwX "$XDG_RUNTIME_DIR/systemd" 2>/dev/null || true
}
sc() { timeout 20 systemctl --user "$@"; }
of_unit() { sc show omaplane.service -p "$1" --value; }
unit_is() { # what, ActiveState
  for _ in $(seq 150); do
    [ "$(of_unit ActiveState)" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: $(of_unit ActiveState), not $2: $(tail -5 "$dir/unit.log")"
}
# the hosts that have no desk
waiting() { find "$XDG_RUNTIME_DIR/omaplane" -maxdepth 1 -type s -name 'host-*' 2>/dev/null | wc -l; }
# the host the unit's desk started
# the unit's process only stands by (src/comeback.blood); the desk is its child. No process is looked for below an
# empty or zero number
unit_desk() {
  local main
  main=$(of_unit MainPID)
  [ "${main:-0}" -gt 1 ] || return 0
  pgrep -P "$main" -x omaplane || true
}
unit_host() {
  local d
  d=$(unit_desk)
  [ -z "$d" ] || pgrep -P "$d" -f -- '--host-own' || true
}
# kill the unit's desk, and wait for the next one
crash_desk() {
  local was
  was=$(unit_desk)
  [ -n "$was" ] || { fail "the unit has no desk"; return; }
  kill -9 "$was"
  holds "no desk after a crash" eval '[ -n "$(unit_desk)" ] && [ "$(unit_desk)" != '"$was"' ]'
}
apps_now() { pgrep -P "$host" | sort | tr '\n' ' '; }
same() { # what: the same host and apps, and a desk has the host
  holds "$1: the host is not taken up" eval '[ "$(waiting)" = 0 ]'
  [ "$(apps_now)" = "$apps" ] || fail "$1: apps $(apps_now), were $apps"
}
windows() { swaymsg -t get_tree | grep -c '"app_id": "omaplane"' || true; }
# the search, and what is typed into it
ask() {
  wtype -s 100 -M ctrl -k Escape -m ctrl
  wtype -s 300 -d 15 /
  wtype -s 600 -d 15 "$1" -s 600 -k Return
}
open_app() { # its name, how many there are to be then
  local h
  ask "$1"
  for _ in $(seq 100); do
    h=$(unit_host)
    [ -n "$h" ] && [ "$(pgrep -P "$h" | wc -l)" -ge "$2" ] && return 0
    sleep 0.1
  done
  fail "no app $1"
}
quit_keeping() {
  ask 'quit the desk'
  sleep 1
  wtype -s 100 -k Return
  unit_is "Quit" inactive
}

part_session() {
  export XDG_STATE_HOME=$dir/state
  # nothing below may reach the person's systemd: ours is found by the runtime folder of this hidden session
  [ "$XDG_RUNTIME_DIR" = "$OMAPLANE_HEADLESS" ] || { fail "not a runtime folder of our own"; return; }
  place_desk
  local units=$dir/units config=$XDG_CONFIG_HOME/systemd/user t host apps pid n
  mkdir -p "$units/omaplane.service.d" "$config"
  for t in basic shutdown exit start; do printf '[Unit]\nDefaultDependencies=no\n' >"$units/$t.target"; done
  printf '[Unit]\n' >"$units/graphical-session.target"
  printf '[Unit]\nPartOf=graphical-session.target\nAfter=graphical-session.target\n' >"$units/app-graphical.slice"
  printf '[Service]\nStandardOutput=append:%s\nStandardError=append:%s\n' "$dir/unit.log" "$dir/unit.log" >"$units/omaplane.service.d/check.conf"
  : >"$dir/unit.log"
  sub=/sys/fs/cgroup$(cut -d: -f3 /proc/self/cgroup)/omaplane-login-$$
  mkdir "$sub" || { fail "no cgroup for a systemd of our own"; return; }
  trap 'stop; end_manager; kill $pointer 2>/dev/null || true' EXIT
  (
    echo "$BASHPID" >"$sub/cgroup.procs" && exec env -i HOME="$HOME" PATH="$PATH" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" \
      XDG_CONFIG_HOME="$XDG_CONFIG_HOME" XDG_STATE_HOME="$XDG_STATE_HOME" XDG_DATA_HOME="$XDG_DATA_HOME" \
      XDG_CACHE_HOME="$XDG_CACHE_HOME" WAYLAND_DISPLAY="$WAYLAND_DISPLAY" OMAPLANE_HEADLESS="$OMAPLANE_HEADLESS" \
      DBUS_SESSION_BUS_ADDRESS=disabled: SYSTEMD_UNIT_PATH="$config:$units" SYSTEMD_GENERATOR_PATH=/nonexistent \
      SYSTEMD_ENVIRONMENT_GENERATOR_PATH=/nonexistent /usr/lib/systemd/systemd --user --unit=start.target --log-target=console
  ) >"$dir/systemd.log" 2>&1 &
  manager=$!
  holds "no systemd of our own: $(tail -5 "$dir/systemd.log")" sc show -p Version

  switch_to 1
  holds "not enabled: $(tail -3 "$dir/desk.log")" sc is-enabled -q omaplane.service
  cp "$(unit_file)" "$dir/omaplane.service"
  [ "$(of_unit ActiveState)" = inactive ] || fail "turning it on started a desk"
  systemd-analyze verify --user "$(unit_file)" >"$dir/verify.log" 2>&1 || fail "verify: $(cat "$dir/verify.log")"
  hand_gone
  # its host has no app and ends: else the unit's desk would take that one up
  holds "the host by hand stays" eval '[ -z "$(hosts_here)" ]'

  sc start graphical-session.target
  unit_is "started by the target" active
  sleep 2
  open_app 'alpha shell' 1
  sleep 1
  open_app 'bravo shell' 2
  sleep 1
  pid=$(of_unit MainPID)
  host=$(unit_host) apps=$(apps_now)
  grep -q 'omaplane\.service' "/proc/$pid/cgroup" || fail "the desk is not the unit's"
  grep -q '\.scope$' "/proc/$host/cgroup" || fail "the host has no scope of its own: $(cat "/proc/$host/cgroup")"

  crash_desk
  same "the desk killed"
  [ "$(of_unit MainPID) $(of_unit NRestarts)" = "$pid 0" ] || fail "systemd started it too: $(of_unit NRestarts)"
  # the one that stands by is killed: then systemd starts anew
  kill -9 "$pid"
  holds "killed: not started again" eval '[ "$(of_unit NRestarts)" = 1 ] && [ "$(of_unit ActiveState)" = active ]'
  same "killed -9"
  # the new desk has its host before it has a window that takes keys
  sleep 3
  grim "$dir/after-crash.png"
  say "started by the target; the desk or its unit's process killed -9, back with the same apps"

  pid=$(of_unit MainPID)
  n=$(unit_desk)
  ask 'restart omaplane'
  holds "no restart from within" grep -qa -- --restarted "/proc/$n/cmdline"
  sleep 1
  [ "$(of_unit MainPID) $(of_unit NRestarts) $(of_unit ActiveState)" = "$pid 1 active" ] || fail "restart: $(of_unit MainPID) $(of_unit NRestarts)"
  [ "$(unit_desk)" = "$n" ] || fail "restart: another process"
  ! grep -qa -- --at-login "/proc/$n/cmdline" || fail "--at-login kept by a restart"
  same "restart"
  say "Restart omaplane: the same process of the same unit, still active"

  quit_keeping
  sleep 3
  [ "$(of_unit ActiveState)" = inactive ] || fail "back after Quit"
  [ "$(apps_now)" = "$apps" ] || fail "Quit and keep: apps $(apps_now)"
  say "Quit: stays down, the apps kept"

  : >"$dir/desk.log"
  "$bin/omaplane" --demo-sound --stats >"$dir/desk.log" 2>&1 &
  desk=$!
  logged "the desk by hand did not start" "$dir/desk.log" '^socket '
  sc start omaplane.service
  holds "no word that one runs" grep -q 'omaplane runs already' "$dir/unit.log"
  unit_is "over a desk by hand" inactive
  hand_gone
  say "a desk by hand runs: the unit's start stands back"

  sc reset-failed omaplane.service 2>/dev/null || true
  sc start omaplane.service
  for n in 1 2; do
    unit_is "start $n" active
    sleep 2
    crash_desk
  done
  sleep 2
  n=$(unit_desk)
  [ -n "$n" ] && kill -9 "$n"
  unit_is "three crashes" inactive
  sleep 3
  [ "$(of_unit ActiveState)" = inactive ] || fail "up again after three crashes"
  [ "$(apps_now)" = "$apps" ] || fail "three crashes: apps $(apps_now)"
  say "three crashes within a minute: it stays down, the apps wait"

  # the host of the desk that left the apps alone has none and ends
  sleep 5
  sc reset-failed omaplane.service 2>/dev/null || true
  # and a screen that comes after the desk, as a dock's does: it is on every screen as shipped
  sc start omaplane.service
  unit_is "after reset" active
  holds "the host is not taken up" eval '[ "$(waiting)" = 0 ]'
  sleep 2
  [ "$(windows)" = 1 ] || fail "not one window: $(windows)"
  swaymsg -q create_output
  holds "the screen that came has no window" eval '[ "$(windows)" = 2 ]'
  say "a screen that came after the desk got its window"
  quit_keeping
  sc stop graphical-session.target
  for n in $host $apps; do went "$n" || fail "logout: $n goes on: $(tr '\0' ' ' <"/proc/$n/cmdline")"; done
  say "logout after Quit and keep: host and apps ended"

  switch_to 0
  holds "not off: $(tail -3 "$dir/desk.log")" eval '[ ! -e "$(unit_file)" ]'
  ! sc is-enabled -q omaplane.service 2>/dev/null || fail "still enabled"
  [ ! -e "$config/graphical-session.target.wants/omaplane.service" ] || fail "the link stays"
  hand_gone
  end_manager
}

checks login "$@" -- switch keys session
