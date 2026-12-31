#!/usr/bin/env bash
# the part is run by name (window.sh)
# shellcheck disable=SC2329
# Apps on another computer (app.start_on), in a hidden sway: the other computer is a stand-in `ssh` on the desk's
# PATH, which runs this desk with `--far` and, as over ssh, no XDG_RUNTIME_DIR; bwrap gives it a /run/user of its
# own, so that the person's is never touched: `far` finds none there and makes a folder, `other` finds one. A terminal and a GTK window
# (../../host/tools/menu.py) come, are typed in, resized, open a menu past their window and close; a far end that
# is killed takes its window and nothing else; a computer that is not reached says so. Pictures and logs go to OUT.
#   tools/far.sh [OUT]
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"
# shellcheck source-path=SCRIPTDIR source=../../host/tools/sweep.sh
source "$here/../host/tools/sweep.sh"

entries() { :; }

pids() { cat "$dir"/far/pid.* 2>/dev/null || true; }
ended() { ! kill -0 "$1" 2>/dev/null; }

part_apps() {
  # short, for a socket's path, and gone with the hidden session
  local run_far=$OMAPLANE_HEADLESS/far
  mkdir -p "$dir/bin" "$dir/far" "$run_far"
  # as ssh: options, `--`, the computer, the command
  cat >"$dir/bin/ssh" <<END
#!/bin/sh
while [ "\$1" != -- ]; do shift; done
# they come one after the other, so that each always gets the same place
after() { for _ in \$(seq 200); do [ -e "$dir/far/\$1" ] && return; sleep 0.1; done; }
[ "\$2" != nowhere ] || { after two; exit 255; }
echo \$\$ >"$dir/far/pid.\$\$"
own=
[ "\$2" = far ] || { after one; own="--dir /run/user/$(id -u)"; }
exec bwrap --die-with-parent --dev-bind / / --tmpfs /run/user \$own --unsetenv XDG_RUNTIME_DIR \\
  --setenv TMPDIR $run_far --setenv XDG_STATE_HOME $dir/far/state --setenv GSK_RENDERER cairo \\
  -- $here/build/desk --far
END
  chmod +x "$dir/bin/ssh"
  # it writes down what is typed; `scroll` pours lines and then shows a coloured page, `again` draws all anew and
  # shows the same page
  cat >"$dir/cat.sh" <<'END'
echo "$XDG_RUNTIME_DIR" >>"$1/runtime"
page() { printf '\033[H\033[2J'; for i in 1 2 3 4 5 6; do printf '\033[3%smcoloured text that stays %s\033[0m \033[4%sm      \033[0m\n' $i $i $i; done; }
while read -r line; do
  case $line in
    scroll) for i in $(seq 100); do printf '%s a line wide enough to count as video\n' $(seq "$i" $((i + 30))); sleep 0.01; done; page ;;
    again) seq 30; sleep 0.5; page ;;
    *) echo "$line" >>"$1/typed" ;;
  esac
done
END
  PATH=$dir/bin:$PATH run --times \
    --do "app.start_on far foot -o csd.preferred=none -o pad=0x0 -o font=monospace:size=12 -W 40x8 sh $dir/cat.sh $dir" \
    --do "app.start_on other python3 -I $here/../host/tools/menu.py" \
    --do "app.start_on nowhere foot"
  until_ "the terminal from far" "slab.1 running"
  touch "$dir/far/one"
  until_ "the window from far" "slab.2 running"
  touch "$dir/far/two"
  logged "a computer that is not reached" "$dir/desk.log" 'slab\.3 ended.*'
  settle
  grim "$dir/far.png"

  # keys and pointer
  local x y w h
  read -r x y <<<"$(at $(($(of slab.1 1) + 25)) $(($(of slab.1 2) + 8)))"
  click "$x" "$y"
  until_ "keys to the far terminal" "focus=slab.1 "
  wtype -s 120 -d 15 hello -k Return
  logged "typed in the far terminal" "$dir/typed" "^hello$"
  # it got the folder the far end found or made, never the person's
  grep -qE "^($run_far/omaplane-far-|/run/user/$(id -u)\$)" "$dir/runtime" || fail "the far app's runtime folder: $(cat "$dir/runtime")"

  # resized by its corner: the far app is asked, and its picture comes at the new size. Smaller: a side that grows
  # may be stopped by a neighbour, and which one that is depends on which window came first
  w=$(of slab.2 3) h=$(of slab.2 4)
  read -r x y <<<"$(at $(($(of slab.2 1) + w + 6)) $(($(of slab.2 2) + h + 6)))"
  drag "$x" "$y" $((x - 40)) $((y - 110))
  until_ "the far window resized" "size=$((w - 40))x$((h - 110)) app_id=python3"
  settle

  # its menu reaches past the window; an item is chosen with the pointer
  read -r x y <<<"$(at $(($(of slab.2 1) + 30)) $(($(of slab.2 2) + 16)))"
  click "$x" "$y"
  logged "the menu's button" "$dir/far/state/omaplane/far-apps.log" '^button '
  holds "no menu of the far app" grep -q '^apps:.*menus 1' "$dir/desk.log"
  settle
  grim "$dir/menu.png"
  click "$x" $((y + 50))
  logged "chosen in the far menu" "$dir/far/state/omaplane/far-apps.log" '^chose '

  # the terminal closes: its far end ends with it
  local first second
  read -r x y <<<"$(at $(($(of slab.1 1) + 25)) $(($(of slab.1 2) + 8)))"
  click "$x" "$y"
  until_ "keys to the far terminal again" "focus=slab.1 "
  # made large enough for it, it scrolls as video, and once it rests its page is exactly the one drawn without
  w=$(of slab.1 3) h=$(of slab.1 4)
  read -r x y <<<"$(at $(($(of slab.1 1) + w + 6)) $(($(of slab.1 2) + h + 6)))"
  drag "$x" "$y" $((x + 360)) $((y + 240))
  until_ "the far terminal resized" "size=$((w + 360))x$((h + 240)) app_id=foot"
  settle
  # the keys stay with it
  wtype -s 120 -d 15 scroll -k Return
  logged "the scrolling far terminal went as video" "$dir/desk.log" ' video, ready'
  # shellcheck disable=SC2016 # eval expands it
  holds "no whole picture after it rested" eval 'sleep 0.5; grep "^far picture" "$dir/desk.log" | tail -1 | grep -q "as it is"'
  settle
  grim "$dir/rested.png"
  wtype -s 120 -d 15 again -k Return
  sleep 0.8
  settle
  grim "$dir/again.png"
  local crop
  read -r x y <<<"$(at "$(of slab.1 1)" "$(of slab.1 2)")"
  crop=$(of slab.1 3)x$(of slab.1 4)+$x+$y
  [ "$(differ "$dir/rested.png" "$dir/again.png" "$crop")" = 0 ] || fail "the rested far picture is not the exact one: $(differ "$dir/rested.png" "$dir/again.png" "$crop") pixels"

  wtype -s 120 -M ctrl d -m ctrl
  gone "the far terminal stayed" slab.1
  # shellcheck disable=SC2016 # eval expands it
  holds "its far end stayed" eval '[ "$(for p in $(pids); do kill -0 $p 2>/dev/null && echo $p; done | wc -l)" = 1 ]'

  # the other far end is killed: its window goes, the desk goes on
  for second in $(pids); do ended "$second" || first=$second; done
  kill -KILL "$first"
  gone "the window of a killed far end stayed" slab.2
  alive
  until_ "the desk's own slab is still there" "slab.3 ended"
  # a folder a far end made went with it, but for the killed one's
  local left
  left=$(find "$run_far" -mindepth 1 -maxdepth 1 -name 'omaplane-far-*' | wc -l)
  [ "$left" -le 1 ] || fail "folders left by far ends: $(ls "$run_far")"
  for left in "$run_far"/omaplane-far-*; do [ ! -d "$left" ] || sweep "$left"; done
}

checks far "$@" -- apps
