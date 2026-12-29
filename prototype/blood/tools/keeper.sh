#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329,SC2086,SC2016
# The shells terminals keep (../launch/src/keep.blood), in hidden sways, about a quarter of a minute. Pictures and
# logs go to OUT.
#   tools/keeper.sh [OUT]
# back:  a terminal's shell outlives a desk that is killed, is listed and attached as over ssh, comes back at its
#        place and size, and takes keys; closing its slab ends it with nothing left.
# quit:  a desk whose window is closed leaves its shell; another desk that runs takes nothing from it.
# own:   a command of its own: its folder and environment are this desk's, and the shell ends with it.
# plain: without tmux, and with the setting off, a terminal as before.
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

entries() {
  entry test-term Terminal 'foot -o csd.preferred=none -o pad=0x0 -W 60x20 bash --norc'
}

sockets() { find "$XDG_RUNTIME_DIR/omaplane/shells" -name '*.sock' 2>/dev/null; }
notes() { find "$XDG_RUNTIME_DIR/omaplane/shells" -type f 2>/dev/null; }
# the shells' settings are the program's own: a check reads through a server that runs
ask() { tmux -S "$sock" display -p "$1"; }
wait_for() { # what, a command that must succeed
  local what=$1
  shift
  for _ in $(seq 150); do
    if "$@"; then return 0; fi
    sleep 0.1
  done
  fail "$what"
}
no_slab() { [[ "$(plane)" != *"slab."* ]]; }
ended() { ! kill -0 "$1" 2>/dev/null; }
one_socket() { [ "$(sockets | wc -l)" = 1 ]; }
has_line() { grep -qxF -- "$2" "$1" 2>/dev/null; }
# a click into window 1, which gives it the keys, then a line typed
type_in() {
  local x y
  read -r x y <<<"$(seen 1 100 100)"
  click "$x" "$y"
  until_ "keys to the terminal" " keys=slab.1 "
  sleep 0.3
  wtype -s 120 -d 5 "$1"
  wtype -k Return
}
# the close key on slab.1's title bar
close_slab() {
  local x y
  read -r x y <<<"$(seen 1 $(($(of slab.1 3) - 12)) -20)"
  click "$x" "$y"
}

part_back() {
  local sock shell server before x y sx sy
  run --do 'app.start test-term' --do 'app.go slab.1'
  until_ "a terminal" "slab.1 running"
  settle
  one_socket || fail "no kept shell: $(notes)"
  sock=$(sockets)
  shell=$(ask '#{pane_pid}') server=$(ask '#{pid}')
  type_in "mark=kept-$$"
  # moved by its bar and made larger by its corner, so that there is a place and a size to come back to
  read -r sx sy <<<"$(on1 100 -20)"
  point "to $sx $sy"
  point down
  point "to $((sx + 30)) $((sy - 60))"
  point up
  settle
  read -r sx sy <<<"$(on1 $(($(of slab.1 3) + 5)) $(($(of slab.1 4) + 5)))"
  point "to $sx $sy"
  point down
  point "to $((sx + 90)) $((sy + 45))"
  point up
  settle
  before=$(place slab.1)

  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  desk=
  sleep 0.3
  kill -0 "$shell" 2>/dev/null || fail "the shell ended with the desk"
  # as over ssh: the list, and a terminal of another size attached to it
  tmux -S "$sock" ls -F '#{session_name} #{pane_current_command}' >"$dir/list" || fail "not listed"
  has_line "$dir/list" "shell bash" || fail "listed as: $(cat "$dir/list")"
  timeout 20 python3 -I "$here/tools/attach.py" "$sock" 'echo from-ssh-$mark' >"$dir/attached" || fail "cannot attach"
  grep -q "from-ssh-kept-$$" "$dir/attached" || fail "attached, but not to that shell"

  run
  until_ "the shell's slab again" "slab.1 running"
  wait_for "not where it was: $(place slab.1), was $before" test_place "$before"
  settle
  grim "$dir/back.png"
  type_in "echo \$mark >$dir/mark"
  wait_for "not the same shell" has_line "$dir/mark" "kept-$$"
  # another of 90 by 30 attached beside it: the one used last gives the size
  timeout 20 python3 -I "$here/tools/attach.py" "$sock" "stty size >$dir/theirs" >/dev/null || fail "cannot attach beside it"
  has_line "$dir/theirs" "30 90" || fail "attached and used, the size is $(cat "$dir/theirs" 2>/dev/null)"
  wtype -s 120 -d 5 "stty size >$dir/ours"
  wtype -k Return
  wait_for "no size" test -s "$dir/ours"
  has_line "$dir/ours" "30 90" && fail "back at the desk, the size stays the other's"

  settle
  close_slab
  wait_for "the shell goes on after its slab was closed" ended "$shell"
  wait_for "its server goes on" ended "$server"
  wait_for "the slab stays" no_slab
  [ -z "$(notes)$(sockets)" ] || fail "left behind: $(notes) $(sockets)"
}
test_place() { [ "$(place slab.1)" = "$1" ]; }

part_quit() {
  local sock shell first
  run --do 'app.start test-term'
  until_ "a terminal" "slab.1 running"
  one_socket || fail "no kept shell: $(notes)"
  sock=$(sockets)
  shell=$(ask '#{pane_pid}')

  # a second desk beside it takes nothing
  build/desk --demo-sound --stats >"$dir/second.log" 2>&1 &
  first=$!
  logged "the second desk" "$dir/second.log" '^plane'
  sleep 1
  grep -q 'slab\.' < <(grep '^plane' "$dir/second.log" | tail -1) && fail "a second desk took a shell that is shown"
  kill "$first"
  wait "$first" 2>/dev/null || true

  swaymsg -q "[pid=$desk] kill"
  local status=0
  wait "$desk" || status=$?
  desk=
  [ "$status" = 0 ] || fail "closing the window: exit $status"
  sleep 0.3
  kill -0 "$shell" 2>/dev/null || fail "the shell ended when the window was closed"
  run
  until_ "back after a close" "slab.1 running"
  [ "$(ask '#{pane_pid}')" = "$shell" ] || fail "another shell"
  # its shell ends: the slab goes, and nothing comes back
  tmux -S "$sock" send-keys exit Enter
  wait_for "the slab stays after exit" no_slab
  wait_for "the shell goes on" ended "$shell"
  run
  logged "a desk after that" "$dir/desk.log" '^plane'
  sleep 1
  no_slab || fail "an ended shell came back: $(plane)"
}

part_own() {
  mkdir -p "$dir/elsewhere"
  cat >"$dir/say.sh" <<EOF
#!/bin/sh
{ pwd; echo "\$WAYLAND_DISPLAY"; echo "\$MARKED"; echo "\${TMUX-unset}"; echo "\${TERM_PROGRAM-unset}"; echo "\${DISPLAY-unset}"; printf '%s\n' "\$@"; } >"$dir/said.new"
mv "$dir/said.new" "$dir/said"
while [ ! -e "$dir/go" ]; do sleep 0.1; done
EOF
  chmod +x "$dir/say.sh"
  # words as a shell reads them, and a semicolon at an end, which tmux would take for its own
  printf '[Desktop Entry]\nType=Application\nName=Own\nTerminal=true\nPath=%s\nExec=%s "a b" "c;"\n' "$dir/elsewhere" "$dir/say.sh" \
    >"$out/data/applications/test-own.desktop"
  export MARKED=this-run TMUX=/nowhere,1,0
  local socket
  run --do 'app.start test-own'
  logged "the desk's socket" "$dir/desk.log" '^socket '
  socket=$(sed -n 's/^socket //p' "$dir/desk.log")
  until_ "a terminal for a Terminal=true app" "slab.1 running"
  wait_for "the command did not run" test -e "$dir/said"
  one_socket || fail "its shell is not kept"
  diff <(printf '%s\n' "$dir/elsewhere" "$socket" this-run unset unset unset "a b" "c;") "$dir/said" >"$dir/diff" ||
    fail "folder, environment or words: $(tr '\n' ' ' <"$dir/diff")"
  : >"$dir/go"
  wait_for "the slab stays after its command ended" no_slab
  wait_for "a socket is left" test -z "$(sockets)"

  # a command line: the shell's quotes still count
  rm "$dir/go" "$dir/said"
  run --app "foot -e $dir/say.sh 'd  e' \"f;\""
  until_ "a command line's terminal" "slab.1 running"
  wait_for "the command did not run" test -e "$dir/said"
  one_socket || fail "a command line's shell is not kept"
  [ "$(tail -2 "$dir/said" | tr '\n' '|')" = 'd  e|f;|' ] || fail "words: $(tail -2 "$dir/said" | tr '\n' '|')"
  : >"$dir/go"
  wait_for "the slab stays after its command ended" no_slab
}

part_plain() {
  local p
  # in the hidden session: a package, which build/ is part of, may hold no link
  local bin=$OMAPLANE_HEADLESS/bin
  mkdir -p "$bin"
  for p in foot bash sh sleep setpriv prlimit; do ln -sf "$(command -v $p)" "$bin/$p"; done
  PATH=$bin run --do 'app.start test-term'
  until_ "a terminal without tmux" "slab.1 running"
  [ -z "$(notes)$(sockets)" ] || fail "kept without tmux: $(notes)"
  grep -qi 'tmux' "$dir/desk.log" "$dir/data/omaplane/apps.log" 2>/dev/null && fail "something was said of tmux"

  run --change app.shells=0 --do 'app.start test-term'
  until_ "a terminal with the setting off" "slab.1 running"
  [ -z "$(sockets)" ] || fail "kept with the setting off"
}

checks keeper "$@" -- back quit own plain
