#!/usr/bin/env bash
# the parts are run by name (window.sh), and what `holds` is given to eval is expanded then
# shellcheck disable=SC2329,SC2016
# Copy and paste, in a hidden sway, between apps on the plane (../../host/tools/clipper.py, and foot): one app to
# another, the primary selection and a terminal's middle click, an app without the keys, an app that never answers,
# the app that copied closing; an app asking for the front with a start's token and without; and with the sway outside, whose clipboard is its own: what it had when the desk
# started, and copies both ways while the desk has no keys (data-control; sway has ext's). Pictures and logs go to
# OUT.
#   tools/clip.sh [OUT]
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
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
  WAYLAND_DISPLAY=$socket timeout "${LIMIT:-8}" "$@"
}
# the clipboard of the hidden sway
outside() { on "${WAYLAND_DISPLAY:-}" "$@"; }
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
  # copied on the desktop before the desk starts
  printf from-before | outside wl-copy >/dev/null 2>&1
  run --app "$clipper $dir/a.log $dir/a.fifo" --app "$clipper $dir/b.log $dir/b.fifo" \
    --app "foot -o csd.preferred=none -o pad=0x0 -o font=monospace:size=12 -W 40x8 sh $dir/cat.sh"
  until_ "three apps" "slab.3 running"
  settle

  keys_to a 1
  logged "what the desktop had is not offered at the start" "$dir/a.log" '^offer clipboard .*UTF8_STRING'
  is from-before outside wl-paste || fail "the desk took the desktop's selection at its start"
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

  around
}

# what is selected, asked by this command, is these words
is() { [ "$("${@:2}" --no-newline 2>/dev/null)" = "$1" ]; }
offers_picture() { grep -qx image/png < <(inside wl-paste --list-types 2>/dev/null); }

# The sway outside and the desk while it has no keys: another workspace there, which hides it
around() {
  local socket n status=0 waiting
  socket=$(sed -n 's/^socket //p' "$dir/desk.log")
  # a program without a window on the plane (data-control)
  inside() { on "$socket" "$@"; }
  swaymsg -q workspace 2
  printf from-outside | outside wl-copy >/dev/null 2>&1
  holds "copied outside, not heard without the keys" is from-outside inside wl-paste
  printf from-inside | inside wl-copy >/dev/null 2>&1
  holds "copied inside, not on the desktop" is from-inside outside wl-paste
  printf prim-outside | outside wl-copy --primary >/dev/null 2>&1
  holds "the primary selection from outside" is prim-outside inside wl-paste --primary
  printf prim-inside | inside wl-copy --primary >/dev/null 2>&1
  holds "the primary selection to outside" is prim-inside outside wl-paste --primary

  # a program outside that says when it is asked for bytes: a picture nobody pastes is not read
  app around
  # shellcheck disable=SC2086 # a command and its arguments
  LIMIT=40 outside $clipper "$dir/around.log" "$dir/around.fifo" control >"$dir/around.out" 2>&1 &
  tell around copy clipboard "image/png=@$dir/big"
  holds "the picture's type did not arrive" offers_picture
  sleep 0.5
  ! grep -q '^send' "$dir/around.log" || fail "a picture nobody pasted was read"
  inside wl-paste -t image/png >"$dir/pasted"
  [ "$(sum "$dir/pasted")" = "$(sum "$dir/big")" ] || fail "the picture pasted is not the one copied"
  [ "$(grep -c '^send' "$dir/around.log")" = 1 ] || fail "read more than pasted: $(grep -c '^send' "$dir/around.log")"

  # it ends while a paste waits for it: neither that nor the desk hangs
  n=$(lines around)
  tell around copy clipboard "$TEXT=never"
  # shellcheck disable=SC2016 # eval expands it
  holds "the type did not arrive" eval 'inside wl-paste --list-types 2>/dev/null | grep -qxF "$TEXT"'
  inside wl-paste -t "$TEXT" >"$dir/waited" 2>&1 &
  waiting=$!
  heard "asked" around "$n" "send clipboard $TEXT"
  printf meanwhile | inside wl-copy --primary >/dev/null 2>&1
  holds "the desk stands while a paste waits outside" is meanwhile outside wl-paste --primary
  tell around quit
  wait "$waiting" || status=$?
  [ "$status" != 124 ] || fail "the paste outlived the program it waited for"
  holds "still offered after its program ended" eval '! inside wl-paste >/dev/null 2>&1'

  # another takes the selection from a copy of ours, and the desk, given the keys again, does not take it back
  printf ours | inside wl-copy >/dev/null 2>&1
  holds "not copied to the desktop" is ours outside wl-paste
  printf taken | outside wl-copy >/dev/null 2>&1
  holds "another took the selection, not heard" is taken inside wl-paste
  swaymsg -q workspace 1
  printf taken >"$dir/taken"
  # b had the keys inside all along; the click is its input, as a person's before Ctrl+C
  poke 2
  pastes "text from outside" b clipboard "$TEXT" "$dir/taken"
  is taken outside wl-paste || fail "the desk took the selection back"
  tell b copy clipboard "$TEXT=hi-outside"
  holds "an app's copy did not reach the desktop" is hi-outside outside wl-paste
}

# the fewest descriptors of process $1 over a few looks
fds() { local n least=100000; for _ in 1 2 3 4 5; do n=$(find "/proc/$1/fd" -mindepth 1 | wc -l); [ "$n" -ge "$least" ] || least=$n; sleep 0.05; done; echo "$least"; }

# ---- 100 drags, each dropped and read: nothing is left open ----
part_drags() {
  local ax ay bx by i a d=0 h=0 d1 h1=0
  app a
  app b
  run --app "$clipper $dir/a.log $dir/a.fifo" --app "$clipper $dir/b.log $dir/b.fifo"
  until_ "two apps" "slab.2 running"
  settle
  a=$(lines a)
  keys_to a 1
  heard "the click is over" a "$a" release
  tell b take 3 1
  read -r ax ay <<<"$(at $(($(of slab.1 1) + 80)) $(($(of slab.1 2) + 50)))"
  read -r bx by <<<"$(at $(($(of slab.2 1) + 80)) $(($(of slab.2 2) + 50)))"
  for i in $(seq 102); do
    a=$(lines a)
    point "to $ax $ay"
    point down
    # its own: started on the click before, whose release may still come, it is called off by that
    heard "drag $i: the press" a "$a" press
    tell a "drag 3 $i"
    heard "drag $i takes the pointer" a "$a" "pointer out"
    point "to $bx $by"
    point "to $((bx + 4)) $((by + 4))"
    point up
    heard "drag $i is finished" a "$a" finished
    [ "$failed" = 0 ] || return 0
    # counted when two have been through: what is made once is there
    if [ "$i" = 2 ]; then
      sleep 0.3
      d=$(fds "$desk")
      [ -z "$(its_host)" ] || h=$(fds "$(its_host)")
    fi
  done
  sleep 0.3
  d1=$(fds "$desk")
  [ -z "$(its_host)" ] || h1=$(fds "$(its_host)")
  say "descriptors before and after 100 drags: desk $d, $d1; host $h, $h1"
  [ "$d1" -le $((d + 1)) ] && [ "$h1" -le $((h + 1)) ] || fail "descriptors are left open"
}

# ---- over the screens' edge onto a window that fills the other screen, and onto one that lies there ----
part_across() {
  swaymsg -q create_output
  app a
  app b
  run --screens all --app "$clipper $dir/a.log $dir/a.fifo" --app "$clipper $dir/b.log $dir/b.fifo"
  local one two a b x y how
  # the views by their numbers, that of the left screen first
  holds "no two views with two apps" eval '[ "$(grep -oE "^[0-9]+\.apps: .* seen .* seen " "$dir/desk.log" | cut -d. -f1 | sort -u | wc -l)" = 2 ]'
  sleep 1
  read -r one two <<<"$(grep -oE '^[0-9]+\.apps:' "$dir/desk.log" | cut -d. -f1 | sort -un | tr '\n' ' ')"
  # the point $3 $4 of window $2 as view $1 sees it; the pointer is over both screens side by side
  window() { python3 -I tools/seen.py "$(grep "^$1\.apps:" "$dir/desk.log" | tail -1 | sed 's/^[0-9]*\.//')" "$2" "$3" "$4"; }
  over() { point "to $(((1920 * ($1 - 1) + $2) / 2)) $3"; }
  a=$(lines a)
  read -r x y <<<"$(window "$one" 1 80 50)"
  over 1 "$x" "$y"
  point down
  point up
  heard "a click on a gives it the keys" a "$a" "keys on"
  tell b take 3 1
  for how in lies fills; do
    if [ "$how" = fills ]; then
      read -r x y <<<"$(window "$two" 2 30 -16)"
      over 2 "$x" "$y"
      point down
      point up
      point down
      point up
      holds "b does not fill screen 2" eval '[[ "$(plane)" == *" large=slab."* ]]'
      sleep 1
    fi
    a=$(lines a) b=$(lines b)
    read -r x y <<<"$(window "$one" 1 80 50)"
    over 1 "$x" "$y"
    point down
    heard "$how: the press" a "$a" press
    tell a "drag 3 $how"
    heard "$how: the drag takes the pointer" a "$a" "pointer out"
    over 1 $((x + 8)) "$y"
    read -r x y <<<"$(window "$two" 2 80 50)"
    over 2 "$x" "$y"
    over 2 $((x + 4)) $((y + 4))
    heard "$how: enter" b "$b" "dnd enter"
    sleep 0.3
    point up
    heard "$how: the data" b "$b" "got clipboard text/plain ${#how} $(printf %s "$how" | sha1sum | cut -c1-40)"
    heard "$how: finished" a "$a" finished
    sleep 0.3
  done
}

# ---- what one app drags is dropped on another; the pointer says so on the way ----
part_drag() {
  app a
  app b
  run --app "$clipper $dir/a.log $dir/a.fifo" --app "$clipper $dir/b.log $dir/b.fifo"
  until_ "two apps" "slab.2 running"
  settle
  keys_to a 1
  tell b take 3 1
  local a b x y n
  # twice: the second finds nothing left of the first
  for n in one two; do
    a=$(lines a) b=$(lines b)
    poke 1
    read -r x y <<<"$(at $(($(of slab.1 1) + 80)) $(($(of slab.1 2) + 50)))"
    point "to $x $y"
    point down
    heard "the press" a "$a" press
    tell a "drag 3 $n"
    heard "the drag takes the pointer" a "$a" "pointer out"
    point "to $((x + 8)) $y"
    read -r x y <<<"$(at $(($(of slab.2 1) + 80)) $(($(of slab.2 2) + 50)))"
    point "to $x $y"
    point "to $((x + 4)) $((y + 4))"
    heard "enter" b "$b" "dnd enter"
    logged "the pointer does not say copy" "$dir/desk.log" '^pointer: copy'
    point up
    heard "drop" b "$b" "dnd drop"
    heard "the data" b "$b" "got clipboard text/plain 3 $(printf %s "$n" | sha1sum | cut -c1-40)"
    heard "finished" a "$a" finished
    sleep 0.3
  done
  # called off by Esc
  a=$(lines a)
  read -r x y <<<"$(at $(($(of slab.1 1) + 80)) $(($(of slab.1 2) + 50)))"
  point "to $x $y"
  point down
  tell a "drag 3 off"
  heard "the drag takes the pointer" a "$a" "pointer out"
  point "to $((x + 8)) $y"
  sleep 0.3
  wtype -s 100 -k Escape
  heard "Esc calls it off" a "$a" "cancelled clipboard"
  point up
  # nothing is left open after 100 copies, each pasted outside
  # a press is what an app copies by; a has the keys already
  poke 1
  sleep 0.3
  local d h=0 h1=0 i d1
  tell a copy clipboard "$TEXT=0"
  holds "the first copy is not outside" is 0 outside wl-paste
  d=$(fds "$desk")
  [ -z "$(its_host)" ] || h=$(fds "$(its_host)")
  for i in $(seq 100); do
    tell a copy clipboard "$TEXT=$i"
    holds "copy $i is not outside" is "$i" outside wl-paste
  done
  sleep 0.3
  d1=$(fds "$desk")
  [ -z "$(its_host)" ] || h1=$(fds "$(its_host)")
  say "descriptors before and after 100 copies and pastes: desk $d, $d1; host $h, $h1"
  [ "$d1" -le $((d + 1)) ] && [ "$h1" -le $((h + 1)) ] || fail "descriptors are left open"
  # the apps' host outlives its desk, when there is one
  [ -n "$(its_host)" ] || return 0
  # a desk that is killed calls off what is dragged; what an app has copied, its successor offers outside. A
  # third app, started beside the desk on the host's socket, says what it hears
  app c
  env -u DISPLAY WAYLAND_DISPLAY="$(apps_socket)" python3 -I "$here/../host/tools/clipper.py" "$dir/c.log" "$dir/c.fifo" >"$dir/c.out" 2>&1 &
  local c=$!
  until_ "a third app" "slab.3 running"
  settle
  keys_to c 3
  a=$(lines c)
  # (the clipper's drag keeps its bytes where the copy's are: the same words and type for both)
  tell c copy clipboard "text/plain=kept-by-c"
  heard "c hears of its own copy" c "$a" "offer clipboard text/plain"
  read -r x y <<<"$(at $(($(of slab.3 1) + 80)) $(($(of slab.3 2) + 50)))"
  point "to $x $y"
  point down
  tell c "drag 3 kept-by-c"
  heard "a drag under way" c "$a" "pointer out"
  a=$(lines c)
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  point up
  heard "the desk's death calls it off" c "$a" "cancelled clipboard"
  outside wl-copy --clear >/dev/null 2>&1
  : >"$dir/desk.log"
  build/desk --demo-sound --stats "${way[@]}" >"$dir/desk.log" 2>&1 &
  desk=$!
  holds "the new desk does not offer outside what the app holds" is kept-by-c outside wl-paste
  # and what the desktop holds wins over it
  kill -9 "$desk"
  wait "$desk" 2>/dev/null || true
  printf from-outside | outside wl-copy >/dev/null 2>&1
  : >"$dir/desk.log"
  build/desk --demo-sound --stats "${way[@]}" >"$dir/desk.log" 2>&1 &
  desk=$!
  logged "no second new desk" "$dir/desk.log" '^socket '
  sleep 1
  is from-outside outside wl-paste || fail "the apps' copy took the desktop's selection: $(outside wl-paste | head -c 60)"
  kill "$c" 2>/dev/null || true
}

# ---- the desk's own fields, by the search: what another program copied is pasted there, what is copied there is
# pasted elsewhere, a copied file is its path, and a holder that never answers holds up nothing ----
part_field() {
  app a
  run --app "$clipper $dir/a.log $dir/a.fifo"
  until_ "an app" "slab.1 running"
  settle
  local socket a
  socket=$(sed -n 's/^socket //p' "$dir/desk.log")
  inside() { on "$socket" "$@"; }
  search() { press -M logo -k space -m logo; await "the search is not up" front "shown true t 1.0 "; }
  leave() { press -k Escape; await "the search did not go" front "shown false t 0.0 "; }

  printf 'from another\nsecond line' | outside wl-copy >/dev/null 2>&1
  search
  press -M ctrl v -m ctrl
  await "another program's text is not pasted" front "query [from another]"

  press -M ctrl a -m ctrl
  press "from the search"
  press -M ctrl a c -m ctrl
  holds "copied in the search, not on the desktop" is "from the search" outside wl-paste
  holds "copied in the search, not for the apps" is "from the search" inside wl-paste
  # Ctrl+Insert, as Super+C sends
  press -M ctrl a -m ctrl
  press "by insert"
  press -M ctrl a -k Insert -m ctrl
  holds "Ctrl+Insert in the search does not copy" is "by insert" outside wl-paste
  press "from the search"
  press -M ctrl a c -m ctrl
  press -M ctrl x -m ctrl
  await "not cut" front "query []"
  press -M shift -k Insert -m shift
  await "its own copy is not pasted" front "query [from the search]"
  leave

  # an app's copy of a file, and no plain text: Shift+Insert, as Super+V sends
  poke 1
  sleep 0.3
  a=$(lines a)
  tell a copy clipboard "text/uri-list=file:///tmp/My%20things/a.png"
  heard "an app copies a file" a "$a" "offer clipboard text/uri-list"
  search
  press -M shift -k Insert -m shift
  await "a copied file is not its path" front "query [/tmp/My things/a.png]"
  leave

  poke 1
  sleep 0.3
  a=$(lines a)
  tell a copy clipboard "$TEXT=never"
  heard "a source that will not answer" a "$a" "offer clipboard $TEXT"
  search
  press -M ctrl v -m ctrl
  heard "asked" a "$a" "send clipboard $TEXT"
  press "typed"
  await "the desk stands while a field's paste waits" front "query [typed]"
  # past its time
  sleep 2.5
  has "an unanswered paste changed the field" front "query [typed]"
  alive
}

# ---- an app that asks for the front gets it with a start's token, and is only marked without ----
# the search of a look that opens it as the field alone, and a sum's result on the clipboard
part_sum() {
  app a
  run --app "$clipper $dir/a.log $dir/a.fifo" --do 'look Glass'
  until_ "an app" "slab.1 running"
  settle
  press -M logo -k space -m logo
  await "the search is not up" front "shown true t 1.0 "
  [[ "$(last front)" == *" seen 0 "* ]] || fail "rows before anything is typed: $(last front)"
  press -k Down
  [[ "$(last front)" != *" seen 0 "* ]] || fail "Down does not bring the rows: $(last front)"
  press '12*7'
  await "the sum is not in the field" front "query [12*7]"
  press -k Return
  await "the search did not go" front "shown false t 0.0 "
  holds "the sum's result is not copied" is 84 outside wl-paste
}
part_front() {
  app a
  app b
  # a start of ours that shows no window: its token is handed to an app that runs, as a browser's second start does
  echo "echo \"\$XDG_ACTIVATION_TOKEN\" >$dir/token" >"$dir/token.sh"
  run --app "$clipper $dir/a.log $dir/a.fifo" --app "$clipper $dir/b.log $dir/b.fifo" --app "sh $dir/token.sh"
  until_ "two apps" "slab.2 running"
  logged "a start was given no token" "$dir/token" .
  settle
  keys_to b 2
  tell a front made-up
  heard "it asks" a 0 asked
  until_ "an ask without a good token is not marked" " title=Clipper asks "
  sleep 0.5
  [[ "$(plane)" == *" keys=slab.2 "* ]] || fail "an ask without a good token took the keys: $(plane)"
  tell a front "@$dir/token"
  until_ "an ask with a start's token does not take the keys" " keys=slab.1 "
}

# ---- an app killed while it reads, while it gives, while it drags: the others go on ----
part_killed() {
  : >"$dir/empty"
  local n
  for n in a b c d; do app "$n"; done
  run --app "$clipper $dir/a.log $dir/a.fifo" --app "$clipper $dir/b.log $dir/b.fifo" \
    --app "$clipper $dir/c.log $dir/c.fifo" --app "$clipper $dir/d.log $dir/d.fifo"
  until_ "four apps" "slab.4 running"
  settle
  # the app that writes this log, not the desk, whose words have it too
  end() {
    local pid
    if pid=$(pgrep -f -- "^python3 -I [^ ]*clipper.py $dir/$1.log"); then kill -9 "$pid"; else fail "app $1 was not there"; fi
  }
  tell b take 3 1
  keys_to a 1
  n=$(lines a)
  tell a copy clipboard "$TEXT=never"
  heard "a copy that is not answered" a "$n" "offer clipboard $TEXT"
  # the one that pastes
  keys_to c 3
  n=$(lines a)
  tell c paste clipboard "$TEXT"
  heard "c asks" a "$n" "send clipboard $TEXT"
  end c
  gone "the reader killed in a paste stays" slab.3
  # the one that copied, while it is pasted from
  keys_to b 2
  n=$(lines b)
  local m
  m=$(lines a)
  tell b paste clipboard "$TEXT"
  heard "b asks" a "$m" "send clipboard $TEXT"
  end a
  heard "the source killed: the paste ends" b "$n" "$(got clipboard "$TEXT" "$dir/empty")"
  heard "and nothing is offered" b "$n" "offer clipboard none"
  gone "the source killed in a paste stays" slab.1
  settle
  # the one that drags, over the other
  local x y b
  keys_to d 4
  n=$(lines d)
  b=$(lines b)
  read -r x y <<<"$(at $(($(of slab.4 1) + 80)) $(($(of slab.4 2) + 50)))"
  point "to $x $y"
  point down
  tell d "drag 3 dragged"
  heard "the drag takes the pointer" d "$n" "pointer out"
  point "to $((x + 8)) $y"
  read -r x y <<<"$(at $(($(of slab.2 1) + 80)) $(($(of slab.2 2) + 50)))"
  point "to $x $y"
  point "to $((x + 4)) $((y + 4))"
  heard "enter" b "$b" "dnd enter"
  end d
  heard "the drag is over with its app" b "$b" "dnd leave"
  point up
  gone "the app killed in a drag stays" slab.4
  settle
  # the one that is left clicks, copies and is heard outside, and the link stood
  keys_to b 2
  n=$(lines b)
  tell b copy clipboard "$TEXT=still-here"
  heard "b copies" b "$n" "offer clipboard $TEXT"
  holds "what the last one copies is not outside" is still-here outside wl-paste
  alive
  ! grep -q 'host said\|host is gone' "$dir/desk.log" || fail "the link was lost"
  [ -z "$hostd" ] || { kill -0 "$hostd" 2>/dev/null && ! grep -q 'desk is dropped' "$dir/host.log"; } || fail "the host or its link is gone: $(cat "$dir/host.log")"
}

checks clip "$@" -- apps across drag drags field sum front killed
