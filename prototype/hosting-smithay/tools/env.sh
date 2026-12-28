# shellcheck shell=bash
# shellcheck disable=SC2034  # these are used by the scripts that source this file
# Shared by the test scripts, run inside headless.sh. S is where logs and pictures go (not committed).
# These scripts inject pointer and keyboard input: refuse to run anywhere but inside headless.sh.
[ -n "${HS_HEADLESS:-}" ] && [ "${WAYLAND_DISPLAY:-}" = "$HS_HEADLESS" ] || { echo "run me as: tools/headless.sh $0" >&2; exit 1; }
here=$(dirname "$(realpath "${BASH_SOURCE[0]}")")/..
S=${S:?set S to a scratch folder}
probe=$here/target/probe
host=$here/target/release/hosting-smithay
CHROME="/usr/lib/chromium/chromium --ozone-platform=wayland --user-data-dir=$S/chprof --no-first-run \
--no-default-browser-check --password-store=basic --disable-sync --disable-extensions --disable-background-networking \
--enable-logging=stderr"
fresh_profile() { rm -rf "${S:?}/chprof"; }
stop() { local p; kill "$@" 2>/dev/null; for p in "$@"; do timeout 10 tail --pid="$p" -f /dev/null || kill -9 "$p"; done; }
# F-key codes for probe: F1..F10 are 59..68
F1=59 F2=60 F3=61 F4=62 F6=64 F7=65 F10=68
