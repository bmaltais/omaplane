# Shared by the test scripts. S is where logs and pictures go (not committed).
here=$(dirname "$(realpath "${BASH_SOURCE[0]}")")/..
S=${S:-/tmp/hosting-qt-test}; mkdir -p "$S"
probe=$here/build/probe
export QT_QPA_PLATFORM=wayland QT_FORCE_STDERR_LOGGING=1
CHROME="/usr/lib/chromium/chromium --ozone-platform=wayland --user-data-dir=$S/chprof --no-first-run \
--no-default-browser-check --password-store=basic --disable-sync --disable-extensions --disable-background-networking \
--enable-logging=stderr ${CHROME_EXTRA:-}"
MPV="mpv --no-config --loop-file=inf --no-audio --osc=no --osd-level=0 --input-default-bindings=no --hwdec=no \
--keepaspect-window=no --msg-level=all=info"
fresh_profile() { rm -rf "${S:?}/chprof"; }
stop() { kill "$@" 2>/dev/null; for p in "$@"; do timeout 10 tail --pid="$p" -f /dev/null || kill -9 "$p"; done; }
# F-key codes for probe: F1..F10 are 59..68
F1=59 F2=60 F3=61 F4=62 F6=64 F7=65 F8=66 F9=67 F10=68
