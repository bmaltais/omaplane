#!/usr/bin/env bash
# A browser already runs outside without a window, as Omarchy keeps one: started from the desk it still opens
# on a slab (src/starts.blood, own_browsers). Scratch profiles, no network, no keyring. Not in check.sh: it needs Chrome or Chromium.
#   [DESK=another build of the desk] tools/browser.sh [OUT]
set -euo pipefail
source "$(dirname "$0")/window.sh"

browser=$(command -v google-chrome-stable || command -v chromium)
quiet='--password-store=basic --no-first-run --no-default-browser-check --disable-background-networking --disable-component-update --proxy-server=http://127.0.0.1:9 --ozone-platform=wayland'
entries() { entry google-chrome Browser "$browser $quiet about:blank"; }

# the browsers of this run, known by its scratch home; they leave the desk's process group
end_browsers() {
  local p
  for p in $(pgrep -x 'chrome|chromium|chrome_crashpad' || true); do
    if [[ "$(tr '\0' '\n' 2>/dev/null <"/proc/$p/environ" || true)" == *"HOME=$HOME"$'\n'* ]]; then kill "$p" 2>/dev/null || true; fi
  done 2>/dev/null
}
outside() { swaymsg -t get_tree | grep -cE '"app_id": "(google-chrome|chromium|chrome-)' || true; }

part_outside() {
  # the scratch profiles go too: the linter stumbles over the links in them
  trap 'stop; end_browsers; kill $pointer 2>/dev/null || true; sleep 0.5; rm -rf "$out/data/omaplane" "$XDG_CONFIG_HOME"' EXIT
  mkdir -p "$XDG_CONFIG_HOME"
  unset DBUS_SESSION_BUS_ADDRESS
  # shellcheck disable=SC2086 # the options are words
  "$browser" $quiet --no-startup-window --keep-alive-for-test >"$dir/outside.log" 2>&1 &
  for _ in $(seq 60); do [ -S "$(find "$XDG_CONFIG_HOME" -name SingletonSocket 2>/dev/null | head -1)" ] && break; sleep 0.1; done
  [ -n "$(find "$XDG_CONFIG_HOME" -name SingletonSocket | head -1)" ] || fail "no browser runs outside"
  : >"$dir/desk.log"
  "${DESK:-build/desk}" --demo-sound --stats --do 'app.start google-chrome' >"$dir/desk.log" 2>&1 &
  desk=$!
  logged "the browser on a slab" "$dir/desk.log" '^plane.*slab\.1 running.*app_id=(google-chrome|chromium)'
  sleep 1
  grim "$dir/browser.png"
  [ "$(outside)" = 0 ] || fail "$(outside) browser windows outside"
}

checks browser "$@" -- outside
