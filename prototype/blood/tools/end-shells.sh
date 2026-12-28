#!/usr/bin/env bash
# Ends the shells kept (../launch/src/keep.blood) in this hidden session, and only there. A check that starts the
# desk again would else find the terminals of the run before. (At the session's end headless.sh's sweep ends them.)
set -uo pipefail
[ -n "${OMAPLANE_HEADLESS:-}" ] && [ "$OMAPLANE_HEADLESS" = "${XDG_RUNTIME_DIR:-}" ] || exit 1
for s in "$OMAPLANE_HEADLESS"/omaplane/shells/*.sock; do
  [ -S "$s" ] || continue
  timeout 5 tmux -S "$s" kill-server 2>/dev/null
  rm -f "${s%.sock}".*
done
exit 0
