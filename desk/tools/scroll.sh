#!/usr/bin/env bash
# the parts are run by name (window.sh), and what `holds` is given to eval is expanded then
# shellcheck disable=SC2329,SC2016
# Scrolling, in a hidden sway, into an app that writes down what it hears (../../host/tools/scroller.py). A finger's
# scrolls and their end, and a wheel's notches as ever; Ctrl, a finger that ends on nothing and an app that closed;
# the Settings window with both; an app with an old pointer; and one on another computer (a stand-in `ssh`, as
# tools/far.sh has it). The app is a desk's own host's, a process apart, and in `here` one the desk serves itself.
# Pictures and logs go to OUT.
#   tools/scroll.sh [OUT [PART...]]
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"

scroller="python3 -I $here/../host/tools/scroller.py"
entries() {
  entry test-scroller Scroller "sh -c 'exec $scroller \$OUT_LOG'"
  entry test-old Old "sh -c 'exec $scroller \$OUT_LOG 4'"
}

# what the app has heard of scrolling since last asked (`frame` lines left out: a motion of the pointer has one too)
heard() { grep -vx 'in\|out\|mapped\|frame' "$OUT_LOG" 2>/dev/null | tr '\n' ';' || true; }
forget() { : >"$OUT_LOG"; }
hears() { # what, all that the app is to have heard since `forget`
  for _ in $(seq 50); do
    [ "$(heard)" = "$2" ] && break
    sleep 0.1
  done
  # and nothing more comes after
  sleep 0.3
  [ "$(heard)" = "$2" ] || fail "$1: heard '$(heard)', wanted '$2'"
  forget
}
over_app() {
  local x y
  read -r x y <<<"$(on1 200 150)"
  point "to $x $y"
}
off_app() { point "to 60 500"; }
on_app() { # the app has its window and the pointer
  until_ "the app comes" "slab.1 running"
  logged "the app did not map" "$OUT_LOG" '^mapped'
  settle
  over_app
  sleep 0.2
  forget
}
begin() { # entry
  export OUT_LOG=$dir/app.log
  : >"$OUT_LOG"
  run --do "app.start ${1:-test-scroller}"
  on_app
}

# the gesture of a finger and what a wheel does, as the app hears them; the same wherever the app is
gestures() {
  point "finger 0 3"
  point "finger 0 2.5"
  hears "less than a notch arrives at once, with its length and the finger source" "source 1;axis 0 768;source 1;axis 0 640;"
  point "finger -1.25 0"
  hears "sideways too" "source 1;axis 1 -320;"
  off_app
  point lift
  hears "the end reaches it after the pointer has left, once for each axis scrolled" "source 1;stop 0;stop 1;"
  point lift
  hears "and once only" ""
  over_app
  local n sum
  for n in $(seq 30); do point "finger 0 0.3"; done
  sleep 0.5
  # 0.3 px is sent as 76/256
  sum=$(awk '$1 == "axis" { s += $3 } END { print s + 0 }' "$OUT_LOG")
  [ "$sum" = $((30 * 76)) ] || fail "30 small scrolls add up to $sum, not $((30 * 76))"
  forget
  point lift
  hears "one stop for the axis scrolled" "source 1;stop 0;"
  point "wheel -1"
  hears "a wheel's notch as ever" "source 0;discrete 0 1;axis 0 3840;"
  point lift
  hears "a wheel is owed no end" ""
  point "slide 0 4"
  point rest
  hears "a continuous source is named so, and its end" "source 2;axis 0 1024;source 2;stop 0;"
  point "slide 0 4"
  point "finger 0 4"
  hears "and the finger after it is a finger again" "source 2;axis 0 1024;source 1;axis 0 1024;"
  point lift
  hears "" "source 1;stop 0;"
}

part_finger() {
  begin
  [ -n "$(own_host)" ] || fail "the app is not a process apart"
  gestures

  # a finger that goes on over nothing ends the app's part, and its lifting says nothing more
  point "finger 0 3"
  off_app
  point "finger 0 3"
  hears "scrolling on over bare ground ends it" "source 1;axis 0 768;source 1;stop 0;"
  point lift
  hears "not twice" ""

  # Ctrl takes the gesture for the view
  over_app
  settle
  local was
  was=$(view)
  point "finger 0 3"
  wtype -s 100 -M ctrl -s 2500 -m ctrl &
  local held=$!
  sleep 0.5
  point "finger 0 40"
  point "finger 0 40"
  hears "with Ctrl the app has the end and not the scroll" "source 1;axis 0 768;source 1;stop 0;"
  point lift
  wait "$held"
  settle
  [ "$(view)" != "$was" ] || fail "Ctrl and a finger did not zoom: $(view)"
  hears "not twice after the zoom" ""
}

# the app goes in the middle of a gesture
part_gone() {
  begin
  point "finger 0 3"
  hears "a scroll before the app goes" "source 1;axis 0 768;"
  local host app
  host=$(own_host)
  app=$(pgrep -P "$host" | head -1)
  kill "$app"
  gone "the closed app stays" slab.1
  point lift
  sleep 0.5
  alive
  kill -0 "$host" 2>/dev/null || fail "the host ended"
}

part_here() {
  OMAPLANE_HERE=1
  begin
  [ -z "$(own_host)" ] || fail "the desk does not serve the app itself"
  gestures
}

part_old() {
  begin test-old
  point "finger 0 3"
  point lift
  point "wheel -1"
  # an old pointer has no source, stop or notches: the lengths alone, as it had them
  hears "an app with an old pointer hears lengths only" "axis 0 768;axis 0 3840;"
}

part_settings() {
  # a page longer than its window; its picture is the window's middle, clear of the map that comes and goes
  run --do 'settings hud'
  until_ "the settings window" "settings"
  settle
  point "to 960 600"
  settle
  grim "$dir/0.png"
  local n
  for n in $(seq 8); do point "finger 0 15"; done
  point lift
  settle
  grim "$dir/finger.png"
  [ "$(differ "$dir/0.png" "$dir/finger.png" 500x500+710+330)" -gt 1000 ] || fail "a finger does not scroll Settings"
  for n in $(seq 12); do point "wheel 1"; done
  settle
  grim "$dir/back.png"
  point "wheel -2"
  settle
  grim "$dir/wheel.png"
  [ "$(differ "$dir/back.png" "$dir/wheel.png" 500x500+710+330)" -gt 1000 ] || fail "the wheel does not scroll Settings"
  alive
}

part_far() {
  export OUT_LOG=$dir/app.log
  : >"$OUT_LOG"
  # as ssh: options, `--`, the computer, the command; a /run/user of its own, so that ours is never touched
  mkdir -p "$dir/bin" "$OMAPLANE_HEADLESS/far"
  cat >"$dir/bin/ssh" <<END
#!/bin/sh
while [ "\$1" != -- ]; do shift; done
exec bwrap --die-with-parent --dev-bind / / --tmpfs /run/user --unsetenv XDG_RUNTIME_DIR \\
  --setenv TMPDIR $OMAPLANE_HEADLESS/far --setenv XDG_STATE_HOME $dir/far-state -- $here/build/desk --far
END
  chmod +x "$dir/bin/ssh"
  PATH=$dir/bin:$PATH run --do "app.start_on far $scroller $OUT_LOG"
  on_app
  gestures
}

checks scroll "$@" -- finger gone here old settings far
