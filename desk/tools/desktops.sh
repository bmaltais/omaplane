#!/usr/bin/env bash
# Several desktops of a flat desk, in hidden sessions: one desktop is the desk as it was, with no line in the
# plane's file; a new one by its key, empty, its windows' places kept; back and on by the keys; an app's icon goes
# to its desktop; the one in use is kept over a restart; closing one brings its window back. About 40 s a part.
# With OMAPLANE_BEFORE=/path/to/an/older/desk the part `one` also compares the two pictures.
#   tools/desktops.sh [OUT] [PART...]
# shellcheck disable=SC2329,SC2016
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
keeper=("${no_keeper[@]}")

entries() {
  entry test-alpha Alpha 'foot -o csd.preferred=none -o cursor.blink=no -a test-alpha -T Window sleep 600'
  entry test-bravo Bravo 'foot -o csd.preferred=none -o cursor.blink=no -a test-bravo -T Window sleep 600'
}

trial=(--do 'app.close console' --do 'look Glass' --do 'app.start test-alpha' --do 'app.start test-bravo')
apps_up() { await "both apps" plane "| slab.2 "; settle; }
shot() { point "to 1200 300"; settle; sleep 0.5; grim "$dir/$1.png"; }
shot_here() { sleep 0.5; grim "$dir/$1.png"; }
super() { wtype -s 100 -M logo -M ctrl -k "$1" -m ctrl -m logo; settle; }
dock_app() { last dock | grep -o "\[$1:[0-9]*\*\? [0-9]*,[0-9]*\]" | grep -o '[0-9]*,[0-9]*\]' | tr ',]' '  '; }
saved() { cat "$XDG_STATE_HOME/omaplane/plane" 2>/dev/null; }

part_one() {
  run "${trial[@]}"
  apps_up
  shot now
  super Left
  has "the keys between desktops are nobody's with one" plane "keys="
  ! grep -q '^desktops:' "$dir/desk.log" || fail "a line about desktops with one"
  saved >"$dir/saved.txt"
  ! grep -q '@desktops' "$dir/saved.txt" || fail "the plane's file says desktops with one"
  [ -n "${OMAPLANE_BEFORE:-}" ] || return 0
  stop
  rm -rf "$XDG_STATE_HOME" "$XDG_CONFIG_HOME/omaplane"
  : >"$dir/desk.log"
  # (from its own folder: it reads its own looks there)
  pushd "$(dirname "$OMAPLANE_BEFORE")/.." >/dev/null
  "$OMAPLANE_BEFORE" --demo-sound --stats --app-wait 2 "${keeper[@]}" "${trial[@]}" >"$dir/desk.log" 2>&1 &
  desk=$!
  popd >/dev/null
  apps_up
  shot before
  # (the clock and the date in the top bar may have turned between the two)
  local n
  n=$(differ "$dir/now.png" "$dir/before.png" "1920x1040+0+40")
  say "one desktop against the one before: $n pixels differ under the top bar"
  [ "$n" = 0 ] || fail "one desktop is not as it was"
}

part_two() {
  run "${trial[@]}"
  apps_up
  local a b
  a=$(place slab.1) b=$(place slab.2)
  shot one
  super d
  await "a second desktop, in use" desktops "at 2 of 2"
  settle
  shot two
  [ "$(differ "$dir/one.png" "$dir/two.png" "1920x900+0+40")" -gt 10000 ] || fail "the windows are still seen on the new desktop"
  [ "$(place slab.1) $(place slab.2)" = "$a $b" ] || fail "switching moved a window"
  holds "the file says two" grep -q '@desktops count 2 at 1 stride 4040' "$XDG_STATE_HOME/omaplane/plane"
  super Left
  await "back" desktops "at 1 of 2"
  shot back
  say "back on the first: $(differ "$dir/one.png" "$dir/back.png" "1920x1040+0+40") pixels differ"
  # on an empty desktop no app has the keys, and Ctrl and an arrow go across as on the Mac
  super Right
  await "on again" desktops "at 2 of 2"
  press -M ctrl -k Left -m ctrl
  await "by Ctrl and an arrow, from an empty desktop" desktops "at 1 of 2"
  super Right
  await "and on once more" desktops "at 2 of 2"
  # an app's icon goes to its window's desktop
  # shellcheck disable=SC2046
  click $(dock_app Alpha)
  settle
  await "to Alpha's desktop" desktops "at 1 of 2"
  super Right
  await "on again" desktops "at 2 of 2"
  # over a restart the one in use is the one in use
  run --do 'app.close console' --do 'look Glass'
  await "still the second" desktops "at 2 of 2"
  settle
  super Left
  await "and the first is there" desktops "at 1 of 2"
  super F4
  await "closed" desktops "at 1 of 1"
  holds "no line left" sh -c '! grep -q @desktops "$XDG_STATE_HOME/omaplane/plane"'
}

# the x the plane's file has for the console
console_x() { saved | grep -o '^console .* x -*[0-9.]*' | grep -o '[-0-9.]*$'; }

part_three() {
  # three desktops, the console on the second, a window on the first
  run --do 'look Glass'
  await "up" plane "middle="
  settle
  super d
  super d
  await "three" desktops "at 3 of 3"
  super Left
  super Left
  await "on the first" desktops "at 1 of 3"
  sleep 1
  run --do 'look Glass' --do 'app.desktop console 2' --do 'app.start test-alpha'
  await "its window" apps "1 "
  settle
  sleep 1
  local x
  x=$(console_x)
  say "app.desktop: the console is at $x"
  [ "${x%.*}" -gt 3000 ] || fail "app.desktop did not move the console: $(saved)"
  super Right
  await "to the second" desktops "at 2 of 3"
  shot second
  super F4
  await "the middle one closed" desktops "at 1 of 2"
  settle
  sleep 1
  say "after the close the console is at $(console_x)"
  [ "$(console_x | cut -d. -f1)" = "$((${x%.*} - 4040))" ] || fail "the console did not go to the desktop on the left: $(console_x), was $x"
  # a window in the hand as the desktop is switched lies down where it is
  local px py
  px=$(($(of slab.1 1) + 80)) py=$(($(of slab.1 2) - 16))
  # shellcheck disable=SC2046
  point "to $(at $px $py)"
  point down
  # shellcheck disable=SC2046
  point "to $(at $((px + 100)) $((py + 60)))"
  sleep 0.2
  super Right
  await "switched with a window in the hand" desktops "at 2 of 2"
  point "to 600 600"
  point up
  settle
  [ "$(of slab.1 1)" -lt 2000 ] || fail "the window in the hand was taken along: $(place slab.1)"
}

# a window that comes after the desktop was left opens on the one in use, and pulls nobody back
part_late() {
  entry test-late Late 'sh -c "sleep 4; exec foot -o csd.preferred=none -o cursor.blink=no -a test-late -T Window sleep 600"'
  run --do 'app.close console' --do 'look Glass' --do 'app.start test-late'
  await "its empty slab" plane "| slab.1 "
  super d
  await "a second desktop, in use" desktops "at 2 of 2"
  await "its window" apps "1 "
  sleep 0.5
  settle
  has "nobody pulled back" desktops "at 2 of 2"
  [ "$(of slab.1 1)" -gt 3000 ] || fail "the late window is not on the desktop in use: $(place slab.1)"
}

# the slide, slowed to seconds: both desktops seen half way, close beside one another; turned round and cut short
# by a press it leaves nothing aside. Pictures at four times in each look.
painted() { magick "$1" -fuzz 8% -fill black +opaque "$2" -fuzz 0 -fill white +opaque black -format '%[fx:round(mean*w*h)]' info:; }
across() { wtype -s 60 -M logo -M ctrl -k "$1" -m ctrl -m logo; }
part_slide() {
  entry test-red Red 'foot -o csd.preferred=none -o cursor.blink=no -o colors-dark.background=cc2222 -a test-red -T Red sleep 600'
  entry test-green Green 'sh -c "sleep 5; exec foot -o csd.preferred=none -o cursor.blink=no -o colors-dark.background=22aa22 -a test-green -T Green sleep 600"'
  local look n t r g
  for look in Glass Skylight; do
    rm -rf "$XDG_STATE_HOME" "$XDG_CONFIG_HOME/omaplane"
    run --preset "$look" --change overall.speed=7 --do 'app.close console' --do 'app.start test-red' --do 'app.start test-green'
    await "$look: Red's window" apps "1 "
    across d
    await "$look: a second desktop" desktops "at 2 of 2"
    await "$look: Green's window" apps "2 "
    sleep 4
    settle
    shot "$look-second"
    across Left
    n=0
    for t in 0.1 0.35 0.2 0.2 0.25 1.2; do
      sleep $t
      n=$((n + 1))
      grim "$dir/$look-slide$n.png"
    done
    sleep 4
    settle
    shot "$look-first"
    # (a window's keys have a little of each colour: a window's body is far more)
    local bg half=0
    bg=$(painted "$dir/$look-first.png" '#22aa22')
    for n in 1 2 3 4 5 6; do
      r=$(painted "$dir/$look-slide$n.png" '#cc2222') g=$(painted "$dir/$look-slide$n.png" '#22aa22')
      say "$look, picture $n of the slide: $r px of Red, $g of Green"
      [ "$r" -le 20000 ] || [ "$g" -le 20000 ] || half=$n
    done
    say "$look: both desktops are seen in picture $half"
    [ "$half" != 0 ] || fail "$look: both desktops are not seen half way"
    [ "$bg" -lt 5000 ] || fail "$look: the desktop left is still seen"
    # turned round midway
    across Right
    sleep 1
    across Left
    sleep 5
    settle
    shot "$look-turned"
    n=$(differ "$dir/$look-first.png" "$dir/$look-turned.png" "1920x900+0+60")
    say "$look: turned round, $n pixels differ from the desktop at rest"
    [ "$n" -lt 500 ] || fail "$look: a turned slide leaves something behind"
    # a press ends it at once
    across Right
    sleep 0.6
    click 1900 600
    sleep 0.3
    shot "$look-cut"
    n=$(differ "$dir/$look-second.png" "$dir/$look-cut.png" "1920x900+0+60")
    say "$look: cut short by a press, $n pixels differ from the desktop at rest"
    [ "$n" -lt 500 ] || fail "$look: a press did not end the slide"
  done
}

# the desktop's icons are on every desktop: small in the strip's pictures, and with both desktops of a slide
part_icons() {
  entry test-red Red 'foot -o csd.preferred=none -o cursor.blink=no -o colors-dark.background=cc2222 -a test-red -T Red sleep 600'
  mkdir -p "$dir/files/Box" "$HOME/.config"
  echo made >"$dir/files/one.txt"
  printf 'XDG_DESKTOP_DIR="%s/files"\n' "$dir" >"$HOME/.config/user-dirs.dirs"
  run --preset Glass --change overall.speed=7 --do 'app.close console' --do 'app.start test-red'
  await "Red's window" apps "1 "
  await "the files" desktop "[one.txt "
  across d
  await "a second desktop" desktops "at 2 of 2"
  sleep 4
  settle
  shot second
  across Left
  sleep 0.9
  grim "$dir/half-way.png"
  sleep 5
  settle
  shot first
  [ "$(differ "$dir/first.png" "$dir/second.png" "200x300+1720+40")" -lt 200 ] || fail "the icons are not the same on both desktops"
  super_e
  await "All windows" windows "up true"
  point "to 960 12"
  sleep 4
  settle
  grim "$dir/strip.png"
}

# Task View shows the windows of the desktop the strip points at, Mission Control does not
part_peek() {
  entry test-red Red 'foot -o csd.preferred=none -o cursor.blink=no -o colors-dark.background=cc2222 -a test-red -T Red sleep 600'
  entry test-green Green 'sh -c "sleep 5; exec foot -o csd.preferred=none -o cursor.blink=no -o colors-dark.background=22aa22 -a test-green -T Green sleep 600"'
  local look r g
  for look in Skylight Glass; do
    rm -rf "$XDG_STATE_HOME" "$XDG_CONFIG_HOME/omaplane"
    run --change app.shells=0 --do 'app.close console' --do "look $look" --do 'app.start test-red' --do 'app.start test-green'
    await "$look: Red's window" apps "1 "
    across d
    await "$look: a second desktop" desktops "at 2 of 2"
    await "$look: Green's window" apps "2 "
    sleep 1
    across Left
    await "$look: back on the first" desktops "at 1 of 2"
    settle
    open_all
    # shellcheck disable=SC2046
    point "to $(strip_at 1)"
    settle
    # shellcheck disable=SC2046
    point "to $(strip_at 2)"
    settle
    shot_here "$look-peek"
    r=$(painted "$dir/$look-peek.png" '#cc2222') g=$(painted "$dir/$look-peek.png" '#22aa22')
    say "$look, pointing at the second desktop: $r px of Red, $g of Green"
    if [ "$look" = Skylight ]; then
      [ "$g" -gt 100000 ] && [ "$r" -lt 20000 ] || fail "$look: the second desktop's window is not the one shown"
    else
      [ "$r" -gt 50000 ] || fail "$look: the windows changed"
    fi
    point "to 300 500"
    settle
    shot_here "$look-unpeek"
    r=$(painted "$dir/$look-unpeek.png" '#cc2222') g=$(painted "$dir/$look-unpeek.png" '#22aa22')
    say "$look, off the strip: $r px of Red, $g of Green"
    [ "$r" -gt 50000 ] && [ "$g" -lt 20000 ] || fail "$look: the one in use is not shown again"
    # left by a key while another is shown, the windows are where they were
    # shellcheck disable=SC2046
    point "to $(strip_at 2)"
    settle
    press -k Escape
    await "$look: out of All windows" windows "up false"
    settle
    shot_here "$look-left"
    [ "$(painted "$dir/$look-left.png" '#cc2222')" -gt 100000 ] || fail "$look: the window of the one in use did not come back"
    open_all
    # shellcheck disable=SC2046
    point "to $(strip_at 2)"
    settle
    # shellcheck disable=SC2046
    click $(strip_at 2)
    await "$look: a press goes there" desktops "at 2 of 2"
    await "$look: out" windows "up false"
    settle
    shot_here "$look-there"
    [ "$(painted "$dir/$look-there.png" '#22aa22')" -gt 100000 ] || fail "$look: the window of the second is not seen"
  done
}

# two screens: each slides its own width, with its own windows only, and both are as they were after
part_screens() {
  entry test-red Red 'foot -o csd.preferred=none -o cursor.blink=no -o colors-dark.background=cc2222 -a test-red -T Red sleep 600'
  entry test-green Green 'foot -o csd.preferred=none -o cursor.blink=no -o colors-dark.background=22aa22 -a test-green -T Green sleep 600'
  SWAYSOCK=$(ls "$XDG_RUNTIME_DIR"/sway-ipc.*.sock)
  export SWAYSOCK
  swaymsg -q create_output
  sleep 1
  run --preset Skylight --change app.shells=0 --change overall.speed=7 --do 'app.close console' --do 'app.start test-red' --do 'app.start test-green' --do 'app.move slab.1 300 200' --do 'app.move slab.2 2300 200'
  await "the windows" plane "slab.2 running"
  sleep 5
  settle
  shot_here screens-rest
  across d
  sleep 0.6
  grim "$dir/screens-slide.png"
  sleep 4
  settle
  across Left
  sleep 0.6
  grim "$dir/screens-back.png"
  sleep 4
  settle
  shot_here screens-after
  local p r g
  for p in slide back; do
    # a screen's picture shows its own window only
    r=$(painted "$dir/screens-$p.png[1920x1080+1920+0]" '#cc2222') g=$(painted "$dir/screens-$p.png[1920x1080+0+0]" '#22aa22')
    say "mid $p: $r px of Red on the second screen, $g of Green on the first"
    [ "$r" -lt 5000 ] && [ "$g" -lt 5000 ] || fail "a screen's slide shows the other's window"
  done
  r=$(painted "$dir/screens-slide.png[1920x1080+0+0]" '#cc2222') g=$(painted "$dir/screens-slide.png[1920x1080+1920+0]" '#22aa22')
  say "mid slide, each screen's own: $r px of Red on the first, $g of Green on the second"
  [ "$r" -gt 20000 ] && [ "$g" -gt 20000 ] || fail "a screen does not show the desktop it leaves"
  # (the keys may have gone to the other window: the windows' bodies are compared)
  for p in cc2222 22aa22; do
    r=$(painted "$dir/screens-rest.png" "#$p") g=$(painted "$dir/screens-after.png" "#$p")
    say "#$p: $r px before, $g after going and coming back"
    [ "$((r - g))" -lt 500 ] && [ "$((g - r))" -lt 500 ] || fail "two screens are not as they were"
  done
}

# All windows' strip by hand, in each look: one more, a card dragged onto it, a press there, one closed, undone
super_e() { press -M logo -k e -m logo; }
# the x and y of `{NAME x,y ...}` of the strip, and of the shut after it
strip_at() { last windows | grep -o "{$1 [0-9]*,[0-9]*" | grep -o '[0-9]*,[0-9]*$' | tr , ' '; }
shut_at() { last windows | grep -o "{$1 [0-9]*,[0-9]* shut [0-9]*,[0-9]*" | grep -o '[0-9]*,[0-9]*$' | tr , ' '; }
card_at() { last windows | grep -o "\[$1 [-0-9,]*\]" | tr -d ']' | awk '{ split($2, r, ","); print int(r[1] + r[3] / 2), int(r[2] + r[4] / 2) }'; }
open_all() {
  super_e
  await "All windows" windows "up true rest true"
}
# a card to desktop $2 of the strip, or to the one more
carry() {
  # shellcheck disable=SC2046
  point "to $(card_at "$1")"
  point down
  point "to 960 $edge"
  settle
  # shellcheck disable=SC2046
  point "to $(strip_at "$2")"
  settle
  [ -z "${3:-}" ] || grim "$dir/$3.png"
  point up
  settle
}
strip_part() { # look, a y on the strip
  edge=$2
  run --do 'app.close console' --do "look $1" --do 'app.start test-alpha' --do 'app.start test-bravo'
  apps_up
  local a b
  a=$(of slab.1 1) b=$(of slab.2 1)
  open_all
  grim "$dir/strip-one.png"
  has "a strip with one desktop" windows "{new "
  # shellcheck disable=SC2046
  point "to $(strip_at new)"
  settle
  # shellcheck disable=SC2046
  click $(strip_at new)
  await "one more, from the strip" desktops "at 1 of 2"
  settle
  has "and the view stays" windows "up true"
  carry slab.2 2 carried
  holds "the file has Bravo on the second" test "$(of slab.2 1)" -gt 3000
  # shellcheck disable=SC2046
  point "to $(strip_at 1)"
  settle
  grim "$dir/strip-two.png"
  # shellcheck disable=SC2046
  click $(strip_at 2)
  await "a press goes there" desktops "at 2 of 2"
  await "out of All windows" windows "up false"
  settle
  grim "$dir/bar-two.png"
  # Skylight's bar has the windows of the desktop in use, Glass's all
  if [ "$1" = Skylight ]; then
    ! last dock | grep -q '\[Alpha:' || fail "the bar has an app of another desktop: $(last dock)"
  else
    has "the bar has every app" dock "[Alpha:"
  fi
  press -M logo -M ctrl -k Left -m ctrl -m logo
  await "back by keys" desktops "at 1 of 2"
  open_all
  # three, with a window on the second and on the third, and the middle one closed
  # shellcheck disable=SC2046
  click $(strip_at new)
  await "three" desktops "at 1 of 3"
  settle
  carry slab.1 3
  [ "$(of slab.1 1)" -gt 7000 ] || fail "Alpha is not on the third: $(place slab.1)"
  # a window carried away leaves Skylight's bar at once
  if [ "$1" = Skylight ]; then ! last dock | grep -q '\[Alpha:\|\[Bravo:' || fail "the bar keeps what was carried away: $(last dock)"; fi
  point "to 960 $edge"
  settle
  # shellcheck disable=SC2046
  point "to $(strip_at 2)"
  settle
  grim "$dir/strip-three.png"
  # shellcheck disable=SC2046
  click $(shut_at 2)
  await "the middle one closed" desktops "at 1 of 2"
  await "the view stays" windows "up true rest true"
  settle
  [ "$(of slab.2 1)" = "$b" ] || fail "Bravo did not go to the left: $(place slab.2)"
  [ "$(of slab.1 1)" = $((a + 4040)) ] || fail "Alpha did not move one back: $(place slab.1)"
  grim "$dir/strip-closed.png"
  press -k 2
  await "a digit goes there" desktops "at 2 of 2"
  press -M logo -M ctrl -k Left -m ctrl -m logo
  await "and back" desktops "at 1 of 2"
  open_all
  press -M ctrl -k Right -m ctrl
  await "Ctrl and an arrow go across from All windows" desktops "at 2 of 2"
  # the Mac stays in the view
  if [ "$1" = Glass ]; then
    await "and All windows stays" windows "up true rest true"
    press -k Escape
  fi
  # undo after a close: Alpha's move, which ended on the third, goes back from where the close left it
  click 1700 500
  await "the desk has the keys" plane "keys= "
  press -M ctrl -k z -m ctrl
  holds "undo puts Alpha back on the first" test "$(of slab.1 1)" = "$a"
}

part_glass() { strip_part Glass 12; }
part_skylight() { strip_part Skylight 940; }

checks desktops "$@" -- one two three late slide icons screens peek glass skylight
