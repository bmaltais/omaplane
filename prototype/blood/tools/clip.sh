#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329
# Copy and paste, in hidden sways, between apps on the plane (../../host/tools/clipper.py, and foot) and with
# the sway outside, whose clipboard is its own. Pictures and logs go to OUT.
#   tools/clip.sh [OUT]
# apps:    one app to another, the primary selection and a terminal's middle click, an app without the keys,
#          an app that never answers, the app that copied closing.
# outside: both ways, both selections, several types, a picture of several MB, a clipboard manager outside, and
#          programs without a window (wl-clipboard, nvim by it).
set -euo pipefail
# shellcheck source=window.sh
source "$(dirname "$0")/window.sh"

clipper="python3 -I $here/../host/tools/clipper.py"
entries() { :; }

# a command on a socket of the hidden session: never anyone's own clipboard
on() { # socket, command
  local socket=$1
  shift
  case ${XDG_RUNTIME_DIR:-} in '' | /run/user/*) echo "clip.sh: not a hidden session" >&2 && exit 1 ;; esac
  [ "$XDG_RUNTIME_DIR" = "${OMAPLANE_HEADLESS:-}" ] && [ -S "$XDG_RUNTIME_DIR/${socket:-none}" ] ||
    { echo "clip.sh: not the hidden compositor" >&2 && exit 1; }
  WAYLAND_DISPLAY=$socket timeout 8 "$@"
}
# the clipboard of the hidden sway
outside() { on "${WAYLAND_DISPLAY:-}" "$@"; }
# a program on the plane, as one run in its terminal is: a client of the desk's socket
inside() { on "$(sed -n 's/^socket //p' "$dir/desk.log" | head -1)" "$@"; }
# nvim without a screen, its system clipboard by wl-clipboard
editor() { inside nvim --clean --headless -i NONE "$@" +q >/dev/null 2>&1 || fail "nvim did not end: $*"; }
# gives the outside this to offer: standard input, then wl-copy's options
offered() { outside wl-copy "$@" >/dev/null 2>&1; }

declare -A to
app_names=()
# the apps: `apps NAME...` readies their pipes and prints the options that start them
app() { # name
  mkfifo "$dir/$1.fifo"
  local fd
  exec {fd}<>"$dir/$1.fifo"
  to[$1]=$fd
  app_names+=("$1")
}
tell() { # app, words
  local a=$1
  shift
  echo "$*" >&"${to[$a]}"
}
lines() { wc -l <"$dir/$1.log" 2>/dev/null || echo 0; }
# waits for a line of app $2 past line $3 that is exactly $4 (25 s)
heard() { # what, app, from, line
  for _ in $(seq 250); do
    grep -qxF -- "$4" <(tail -n "+$(($3 + 1))" "$dir/$2.log" 2>/dev/null) && return 0
    sleep 0.1
  done
  fail "$1: app $2 did not log '$4' but: $(tail -n "+$(($3 + 1))" "$dir/$2.log" | cut -c1-120 | tr '\n' ';')"
}
# an app's window is its slab slab.N, in the order they were started
poke() { # slab number: a click in it, input of the kind an app copies by
  local x y
  read -r x y <<<"$(at $(($(of "slab.$1" 1) + 80)) $(($(of "slab.$1" 2) + 50)))"
  click "$x" "$y"
}
keys_to() { # app, slab number
  local n
  n=$(lines "$1")
  poke "$2"
  heard "a click on $1 gives it the keys" "$1" "$n" "keys on"
}
# the middle button, or two clicks of the left, with Shift held: a terminal of ours keeps its shell in a tmux
# that has the mouse, and Shift is how the terminal itself is meant
shifted() {
  wtype -s 100 -M shift -s 900 -m shift &
  local held=$!
  sleep 0.3
  "$@"
  wait "$held"
}
middle_button() {
  swaymsg -q seat seat0 cursor press button2
  sleep 0.1
  swaymsg -q seat seat0 cursor release button2
}
sum() { sha1sum "$1" | cut -c1-40; }
# `got` of app $1 for these bytes
got() { # board, type, file
  echo "got $1 $2 $(stat -c %s "$3") $(sum "$3")"
}
pastes() { # what, app, board, type, file the bytes are to be
  local n
  n=$(lines "$2")
  tell "$2" paste "$3" "$4"
  heard "$1" "$2" "$n" "$(got "$3" "$4" "$5")"
}

TEXT="text/plain;charset=utf-8"

part_apps() {
  head -c 5000000 /dev/urandom >"$dir/big"
  printf hello-from-a >"$dir/hello"
  printf primary-from-a >"$dir/prim"
  printf primary-from-ahello-from-a >"$dir/word"
  : >"$dir/empty"
  echo "exec cat >$dir/typed" >"$dir/cat.sh"
  app a
  app b
  run --app "$clipper $dir/a.log $dir/a.fifo" --app "$clipper $dir/b.log $dir/b.fifo" \
    --app "foot -o csd.preferred=none -o pad=0x0 -o font=monospace:size=12 -W 40x8 sh $dir/cat.sh"
  until_ "three apps" "slab.3 running"
  settle

  keys_to a 1
  heard "the focused app's offer at the start" a 0 "offer clipboard none"
  local a b
  b=$(lines b)
  a=$(lines a)
  tell a copy clipboard "$TEXT=hello-from-a" "image/png=@$dir/big"
  heard "a hears of its own copy" a "$a" "offer clipboard $TEXT,image/png"
  sleep 0.3
  [ "$(lines b)" = "$b" ] || fail "an app without the keys was told: $(tail -n "+$((b + 1))" "$dir/b.log")"
  keys_to b 2
  heard "b is offered it with the keys" b "$b" "offer clipboard $TEXT,image/png"
  pastes "text to another app" b clipboard "$TEXT" "$dir/hello"
  pastes "a picture of 5 MB to another app" b clipboard image/png "$dir/big"

  # the primary selection, pasted in the terminal by the middle button, then the clipboard by its key
  keys_to a 1
  a=$(lines a)
  tell a copy primary "$TEXT=primary-from-a"
  heard "a primary selection" a "$a" "offer primary $TEXT"
  local x y
  read -r x y <<<"$(at $(($(of slab.3 1) + 25)) $(($(of slab.3 2) + 8)))"
  click "$x" "$y"
  until_ "keys to the terminal" "focus=slab.3 "
  settle
  shifted middle_button
  sleep 0.3
  wtype -s 120 -d 15 -M ctrl -M shift v -m shift -m ctrl -s 300 -k Return
  logged "Shift and the middle button, then Ctrl+Shift+V, in the terminal" "$dir/typed" "^primary-from-ahello-from-a$"

  # the terminal copies: its own selection of the word (primary), and a plain double click, which its kept shell
  # takes and copies to the clipboard by the terminal
  shifted double "$x" "$y"
  sleep 0.5
  double "$x" "$y"
  sleep 0.5
  b=$(lines b)
  keys_to b 2
  pastes "what was selected in the terminal" b primary "$TEXT" "$dir/word"
  pastes "what the terminal copied" b clipboard "$TEXT" "$dir/word"

  # a source that never answers holds up nothing
  keys_to a 1
  a=$(lines a)
  tell a copy clipboard "$TEXT=never"
  heard "a source that will not answer" a "$a" "offer clipboard $TEXT"
  keys_to b 2
  b=$(lines b)
  tell b paste clipboard "$TEXT"
  heard "asked" b "$b" "pasting clipboard $TEXT"
  grim "$dir/waiting.png"
  local f
  f=$(frames)
  read -r x y <<<"$(at $(($(of slab.3 1) + 25)) $(($(of slab.3 2) + 60)))"
  click "$x" "$y"
  wtype -s 120 -d 15 alive -k Return
  logged "the desk goes on while a paste waits" "$dir/typed" "^alive$"
  [ "$(frames)" -gt "$f" ] || fail "no frame while a paste waits"
  ! grep -q '^got' <(tail -n "+$((b + 1))" "$dir/b.log") || fail "the unanswered paste ended"

  # the app that copied goes: nothing is offered, and its offer gives nothing
  keys_to b 2
  b=$(lines b)
  tell a quit
  heard "the source closed" b "$b" "offer clipboard none"
  b=$(lines b)
  tell b old clipboard "$TEXT"
  heard "the old offer gives nothing" b "$b" "$(got clipboard "$TEXT" "$dir/empty")"
}

part_outside() {
  head -c 5000000 /dev/urandom >"$dir/in.png"
  head -c 4000000 /dev/urandom >"$dir/out.png"
  printf from-outside >"$dir/from"
  printf primary-outside >"$dir/prim"
  app a
  app c
  printf from-outside | offered
  run --app "$clipper $dir/a.log $dir/a.fifo" --app "$clipper $dir/c.log $dir/c.fifo"
  until_ "two apps" "slab.2 running"
  settle

  # no manager outside: what the app that closes copied goes with it
  keys_to c 2
  local a c
  c=$(lines c)
  tell c copy clipboard "$TEXT=short-lived"
  heard "c copies" c "$c" "offer clipboard $TEXT"
  until_says outside "short-lived" --no-newline
  tell c quit
  for _ in $(seq 50); do outside wl-paste --no-newline >/dev/null 2>&1 || break && sleep 0.1; done
  ! outside wl-paste --no-newline >/dev/null 2>&1 || fail "a closed app's copy stayed outside: $(outside wl-paste | head -c 40)"

  # outside to inside
  printf from-outside | offered
  keys_to a 1
  logged "the app is offered what was copied outside" "$dir/a.log" "^offer clipboard .*$TEXT"
  pastes "text from outside" a clipboard "$TEXT" "$dir/from"
  a=$(lines a)
  offered --type image/png <"$dir/in.png"
  heard "a picture copied outside" a "$a" "offer clipboard image/png"
  pastes "a picture of 5 MB from outside" a clipboard image/png "$dir/in.png"

  # inside to outside, several types of one copy; each inside copy after input, as a person's Ctrl+C is
  poke 1
  a=$(lines a)
  tell a copy clipboard "$TEXT=hi-outside" "image/png=@$dir/out.png" "text/uri-list=file:///tmp/a%20file"
  heard "copied inside" a "$a" "offer clipboard $TEXT,image/png,text/uri-list"
  until_says outside "hi-outside" --no-newline --type "$TEXT"
  outside wl-paste --list-types >"$dir/types"
  if ! grep -qx image/png "$dir/types" || ! grep -qx text/uri-list "$dir/types"; then fail "types outside: $(tr '\n' ' ' <"$dir/types")"; fi
  outside wl-paste --type image/png >"$dir/pasted.png"
  cmp -s "$dir/out.png" "$dir/pasted.png" || fail "the picture outside: $(stat -c %s "$dir/pasted.png") bytes, not the same"
  until_says outside "file:///tmp/a%20file" --no-newline --type text/uri-list
  # the app's own copy, seen again outside, is still the app's
  printf hi-outside >"$dir/own"
  pastes "its own copy" a clipboard "$TEXT" "$dir/own"

  # the primary selection, both ways
  poke 1
  a=$(lines a)
  tell a copy primary "$TEXT=primary-inside"
  until_says outside "primary-inside" --primary --no-newline
  printf primary-outside | offered --primary
  heard "the primary selection taken outside" a "$a" "cancelled primary"
  logged "offered inside" "$dir/a.log" "^offer primary .*TEXT"
  pastes "primary from outside" a primary "$TEXT" "$dir/prim"

  # emptied outside, so is it inside
  a=$(lines a)
  outside wl-copy --clear
  heard "cleared outside" a "$a" "offer clipboard none"

  # wl-clipboard and nvim in a terminal: both ways, and no window for it
  printf to-wl-paste | offered
  until_says inside to-wl-paste --no-newline
  until_says inside primary-outside --primary --no-newline
  editor "+call writefile([getreg('+')], '$dir/nvim')"
  [ "$(cat "$dir/nvim")" = to-wl-paste ] || fail "nvim pasted '$(head -c 60 "$dir/nvim")'"
  # (input, as typing the command is: the desktop takes no copy without it)
  poke 1
  printf from-wl-copy | inside wl-copy >/dev/null 2>&1 || fail "wl-copy did not end"
  until_says outside from-wl-copy --no-newline
  poke 1
  editor "+call setreg('+', 'from-nvim')"
  until_says outside from-nvim --no-newline
  ! grep -q wl-clipboard "$dir/desk.log" || fail "wl-clipboard opened a window: $(grep -m1 wl-clipboard "$dir/desk.log" | cut -c1-200)"

  # a manager outside takes the copy over: it lasts past the app, inside and out
  poke 1
  a=$(lines a)
  tell a copy clipboard "$TEXT=kept"
  until_says outside "kept" --no-newline
  outside wl-paste --no-newline >"$dir/kept"
  offered <"$dir/kept"
  heard "the manager has it now" a "$a" "cancelled clipboard"
  tell a quit
  sleep 0.3
  [ "$(outside wl-paste --no-newline)" = kept ] || fail "the manager's copy did not last"
}
# wl-paste there with these options until it says this (8 s)
until_says() { # inside or outside, text, options
  local where=$1 want=$2 said=
  shift 2
  for _ in $(seq 80); do
    said=$("$where" wl-paste "$@" 2>/dev/null) && [ "$said" = "$want" ] && return 0
    sleep 0.1
  done
  fail "$where has '${said:0:60}', not '$want'"
}

checks clip "$@" -- apps outside
