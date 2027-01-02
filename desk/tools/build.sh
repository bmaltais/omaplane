#!/usr/bin/env bash
# build/desk. Extra arguments go to `blood build`.
set -euo pipefail
cd "$(dirname "$0")/.."
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
../engine/tools/shaders.sh
mkdir -p build
# what reads Omarchy's menu, beside the program (src/omarchy_menu_run.blood)
cp helpers/omarchy-menu.js build/
# what asks another program's window what is in it (src/agent_link_inside.blood)
cp helpers/a11y.py build/
# its stand-ins for Omarchy's two pickers, in a folder that goes first on the PATH of what the menu starts
mkdir -p build/omarchy-ask
touch build/omarchy-ask/.omaplane-ask
install -m755 helpers/omarchy-ask.sh build/omarchy-ask/omarchy-menu-select
install -m755 helpers/omarchy-ask.sh build/omarchy-ask/omarchy-menu-input
# the Blood packages package.lock names, into ~/.cache/blood; nothing to do once they are there
"$blood" pkg fetch >/dev/null
# the runner of `.omaplane` apps, a program of its own beside the desk; without it the desk says an app cannot be run
rm -f build/omaplane-runner
../runner/build.sh build/omaplane-runner >&2 || echo "build: no runner, so .omaplane apps cannot be run with this build" >&2
# the reader of PDFs, a program of its own beside the desk, run in a box (src/pdf_run.blood): always optimised, or a
# page takes many times as long
rm -f build/omaplane-pdf
(cd ../pdf/reader && nice "$blood" build omaplane_pdf.main -o ../../desk/build/omaplane-pdf --release) >&2
# System Monitor's reader, a program of its own beside the desk (src/monitor_win.blood)
rm -f build/omaplane-monitor
(cd ../monitor && nice "$blood" build monitor.reader.main -o ../desk/build/omaplane-monitor --release) >&2
# a terminal's program (../term), which has the shell of an app's terminal
(cd ../term && nice "$blood" build term.prog.main -o ../desk/build/omaplane-terminal)
exec nice "$blood" build desk.app.main -o build/desk "$@"
