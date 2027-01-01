#!/usr/bin/env bash
# Omarchy's menu in the search, by real keys in one hidden session, against a made-up Omarchy: a folder of stand-ins
# (`OMAPLANE_SYSTEM`) with a small menu file, Omarchy's own MenuModel.js (a copy: code, no data of anybody's) and
# programs that only write down how they were called. The computer's own Omarchy, its folders, pacman and the system
# are out of reach, and that is checked before anything is pressed.
# Checked: the rows in Glass and Skylight, day and night (the pictures); rows found by label, path and search words; a condition hides, ticks, dims; an entry added, changed and
# removed shows without a restart; a broken file of the person's keeps the rest; a row runs its exact line, its
# windows' display ours and the shell's the desktop's; the questions, Cancel running nothing; our own row in place of
# theirs; the one row when the menu cannot be read; nothing without the folder.
#   tools/omarchy-menu.sh [OUT]
# shellcheck disable=SC2329
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

# ---- outside: the real commands out of reach
if [ -z "${MENU_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out omarchy-menu)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  model=
  for at in "${OMARCHY_PATH:-}" "$HOME/omarchy" /usr/share/omarchy; do
    [ -n "$at" ] && [ -f "$at/shell/plugins/menu/MenuModel.js" ] && model=$at/shell/plugins/menu/MenuModel.js && break
  done
  node=$(command -v node || true)
  if [ -z "$model" ] || [ -z "$node" ]; then echo "omarchy-menu: skipped: no Omarchy or no Node.js here"; exit 0; fi
  node=$(node -e 'process.stdout.write(process.execPath)')
  dir=$(mktemp -d /tmp/desk-menu.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  mkdir -p "$dir/bin/omarchy/shell/plugins/menu" "$dir/bin/omarchy/default/omarchy" "$dir/home" "$dir/state"
  cp "$model" "$dir/bin/omarchy/shell/plugins/menu/MenuModel.js"
  ln -s "$node" "$dir/bin/node"
  hide=(--tmpfs /run/dbus --tmpfs /dev/snd)
  [ -d /usr/share/omarchy ] && hide+=(--tmpfs /usr/share/omarchy)
  for at in /usr/bin/omarchy* /usr/local/bin/omarchy* /usr/bin/pacman /usr/bin/pacman-conf /usr/bin/systemctl /usr/bin/hyprctl; do
    if [ -e "$at" ] && [ ! -L "$at" ]; then hide+=(--ro-bind /dev/null "$at"); fi
  done
  IFS=: read -ra folders <<<"$PATH"
  for at in "${folders[@]}"; do
    case "$at" in /usr/bin | /usr/sbin | /usr/local/bin | /bin | /sbin) continue ;; esac
    if compgen -G "$at/omarchy*" >/dev/null; then hide+=(--tmpfs "$(realpath "$at")"); fi
  done
  for at in "$HOME/omarchy" "$HOME/.config/omarchy" "$HOME/.config/hypr" "$HOME/.local/state/omarchy"; do
    [ -d "$at" ] && hide+=(--tmpfs "$at")
  done
  start=$SECONDS
  status=0
  timeout 180 bwrap --dev-bind / / "${hide[@]}" --unshare-net --unshare-pid --proc /proc --die-with-parent \
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u PULSE_SERVER -u OMARCHY_PATH MENU_INSIDE="$dir" "$here/tools/omarchy-menu.sh" "$out" || status=$?
  echo "omarchy-menu: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

dir=$MENU_INSIDE
out=$1
bin=$dir/bin

# the made-up menu; $1: rows more
menu() {
  cat >"$bin/omarchy/default/omarchy/omarchy-menu.jsonc" <<JSON
{
  // a made-up menu
  "tools": {"label":"Tools"},
  "tools.font": {"label":"Font"},
  "tools.font.big": {"label":"Big Font","action":"standin-run big","checked":"test -f $dir/state/checked"},
  "tools.font.there": {"label":"There Font","action":"standin-run there","disabled":"test -f $dir/state/there"},
  "tools.font.hidden": {"label":"Hidden Font","action":"standin-run hidden","when":"test -f $dir/state/shown"},
  "tools.say": {"label":"Say Hello","searchTerms":["greet"],"action":"standin-run hello 'two words' && omarchy-shell shell summon omarchy.test"},
  "system": {"label":"System"},
  "system.shutdown": {"label":"Shutdown","action":"standin-run shutdown"},
  "remove": {"label":"Remove","aliases":["uninstall"],"searchTerms":["delete"]},
  "remove.gaming": {"label":"Gaming"},
  "remove.gaming.game": {"label":"Font Game","action":"standin-run remove-game"},
  "appearance": {"label":"Appearance"},
  "appearance.dock": {"label":"Dock"},
  "appearance.dock.left": {"label":"Dock Left","action":"standin-run dock"},
  "trigger": {"label":"Trigger"},
  "trigger.toggle": {"label":"Toggle"},
  "trigger.toggle.nightlight-on": {"label":"Nightlight On","action":"standin-run nightlight"}$1
}
JSON
}

# ---- inside, first: the stand-ins, the proof, the hidden session
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  : >"$dir/state/calls"
  cat >"$bin/stand-in" <<STAND
#!/usr/bin/env bash
# every command of a made-up Omarchy: writes down how it was called
printf '%s' "\$(basename "\$0")" >>"$dir/state/calls"
printf ' [%s]' "\$@" >>"$dir/state/calls"
printf ' on %s\n' "\${WAYLAND_DISPLAY:-none}" >>"$dir/state/calls"
case "\$(basename "\$0") \$*" in
  "omarchy-toggle-nightlight --status") echo '{"enabled":false}' ;;
esac
STAND
  chmod +x "$bin/stand-in"
  names=(standin-run omarchy-shell omarchy-menu omarchy-toggle-nightlight pacman pacman-conf)
  for name in "${names[@]}"; do ln -sf stand-in "$bin/$name"; done
  menu ''
  echo '{ "mine": {"label":"Mine"}, "mine.tool": {"label":"My Own Tool","action":"standin-run mine"} }' >"$bin/omarchy-menu.jsonc"
  touch "$dir/state/checked" "$dir/state/there"
  export HOME=$dir/home PATH="$bin:$PATH" OMAPLANE_SYSTEM=$bin
  for name in "${names[@]}"; do
    [ "$(command -v "$name")" = "$bin/$name" ] || { echo "omarchy-menu: $name is not the stand-in"; exit 1; }
    for at in $(type -ap "$name" | tail -n +2) "/usr/bin/$name"; do
      if [ -s "$at" ] && [ -x "$at" ]; then echo "omarchy-menu: the real $at can be run"; exit 1; fi
    done
  done
  for at in "$dir/home/omarchy" /usr/share/omarchy; do
    [ -z "$(ls -A "$at" 2>/dev/null)" ] || { echo "omarchy-menu: $at can be read"; exit 1; }
  done
  echo "omarchy-menu: proof: omarchy-menu is $(command -v omarchy-menu); pacman is $(command -v pacman); no /usr/share/omarchy"
  status=0
  timeout 150 tools/headless.sh "$here/tools/omarchy-menu.sh" "$out" || status=$?
  cp "$dir/state/calls" "$out/calls" 2>/dev/null || true
  exit "$status"
fi

# ---- inside the hidden session
failed=0
say() { echo "omarchy-menu: $*"; }
fail() { say "FAILED: $*"; failed=1; }
export XDG_CACHE_HOME=$dir/cache
state=$dir/state
session=$WAYLAND_DISPLAY
desk=
trap 'kill $desk 2>/dev/null || true; wait $desk 2>/dev/null || true' EXIT

start() { # log, more arguments
  log=$out/$1.log
  shift
  if [ -n "$desk" ]; then kill "$desk" 2>/dev/null && wait "$desk" 2>/dev/null || true; fi
  build/desk --stats --demo-sound --check-views --do 'app.close console' --do 'look Glass' "$@" >"$log" 2>&1 &
  desk=$!
}
key() { wtype -s 60 -d 15 "$@"; }
search() { grep "^search:" "$log" | tail -1 || true; }
front() { grep "^front:" "$log" | tail -1 || true; }
question() { front | grep -o 'asks \[[^]]*\]' || true; }
up() { front | grep -c 'shown true t 1.0 ' || true; }
rows() { search | grep -cF -- "$1" || true; }
chosen() { search | grep -o 'chosen [0-9]* \[[^]]*\]' | sed 's/^[^[]*//' || true; }
until_() { # what, wanted, command...
  local got=
  for _ in $(seq 60); do
    got=$("${@:3}") || true
    [ "$got" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: '$got', not '$2': $(search) / $(question)"
}
called() { grep -c -- "^standin-run \[$1\]" "$state/calls" || true; }
ran() { grep -c '^standin-run ' "$state/calls" || true; }
# the search anew with these words
find_() {
  if [ "$(up)" = 1 ]; then key -k Escape; [ "$(up)" = 0 ] || { sleep 0.2; [ "$(up)" = 0 ] || key -k Escape; }; until_ "the search went" 0 up; fi
  key /
  until_ "the search came" 1 up
  sleep 0.3
  key "$1"
}
shot() { sleep 0.5; grim "$out/$1.png"; }

# ---- without a folder of commands there is no row and nothing is run
log=$out/none.log
OMAPLANE_SYSTEM=0 build/desk --stats --demo-sound --do 'app.close console' --do 'look Glass' >"$log" 2>&1 &
desk=$!
until_ "the desk is up" 1 grep -c -m1 '^frame ' "$log"
find_ 'greet'
sleep 0.8
[ "$(rows 'Say Hello')" = 0 ] || fail "a row without the folder: $(search)"
[ ! -s "$state/calls" ] || fail "a command ran without the folder: $(cat "$state/calls")"

# ---- in the looks, by day and by night: the same rows
for look in Glass Skylight; do
  for night in false true; do
    name=$look-$([ $night = true ] && echo night || echo day)
    start "$name" --do "look $look" --do "night on=$night"
    until_ "the desk is up" 1 grep -c -m1 '^frame ' "$log"
    find_ 'font'
    until_ "$name: a row" 1 rows 'Big Font ✓ (Run) <Tools › Font › Big Font>'
    shot "$name"
  done
done
# Skylight's pane of apps, typed in: found there too (the Start key on the bar, by the pointer)
start pane --do 'look Skylight'
until_ "the desk is up" 1 grep -c -m1 '^frame ' "$log"
mkfifo "$dir/pointer.fifo"
"$out/pointer" <"$dir/pointer.fifo" &
pointer=$!
exec 3>"$dir/pointer.fifo"
sleep 1
for word in 'to 825 1055' down up; do echo "$word" >&3; sleep 0.1; done
until_ "the pane" 1 grep -c -m1 '^launcher:.*shown true' "$log"
sleep 0.5
key 'font'
until_ "found in the pane" 1 grep -c -m1 '^launcher:.*\[row Big Font ✓ ' "$log"
shot pane
exec 3>&-
wait "$pointer" 2>/dev/null || true
[ "$(ran)" = 0 ] || fail "run by looking: $(cat "$state/calls")"

# ---- rows
kill "$desk" && wait "$desk" 2>/dev/null || true
desk=
: >"$state/calls"
start menu
until_ "the desk is up" 1 grep -c -m1 '^frame ' "$log"
[ ! -s "$state/calls" ] || fail "a command ran before the search: $(cat "$state/calls")"
find_ 'font'
until_ "a ticked one, with its path" 1 rows 'Big Font ✓ (Run) <Tools › Font › Big Font>'
until_ "one already there is ticked and dim" 1 rows 'There Font ✓ () <Tools › Font › There Font> dim'
[ "$(rows 'Hidden Font')" = 0 ] || fail "hidden by its condition, yet listed"
[ "$(rows 'Font Game')" = 0 ] || fail "under Remove, and the words do not remove"
shot font
# the one already there is not taken
for _ in 1 2 3 4 5 6; do
  case $(chosen) in "[There Font ✓]") break ;; esac
  key -k Down
  sleep 0.15
done
until_ "the dim one chosen" "[There Font ✓]" chosen
key -k Return
sleep 0.5
[ "$(up)" = 1 ] && [ "$(ran)" = 0 ] || fail "the one already there was taken: $(cat "$state/calls")"

# ---- a run: the exact line, our display for its windows, the desktop's for the shell
find_ 'greet'
until_ "found by its search words" "[Say Hello]" chosen
key -k Return
until_ "it ran" 1 called 'hello\] \[two words'
until_ "and its second command" 1 grep -c "^omarchy-shell \[shell\] \[summon\] \[omarchy.test\] on $session\$" "$state/calls"
ours=$(grep '^standin-run \[hello\]' "$state/calls" | sed 's/.* on //')
[ "$ours" != "$session" ] && [ "$ours" != none ] || fail "its windows would open on '$ours', the session is '$session'"
until_ "the search went" 0 up

# ---- a question first; Cancel is what Enter does
find_ 'shutdown'
until_ "found" "[Shutdown]" chosen
key -k Return
until_ "asked by its whole path" "asks [System › Shutdown?]" question
shot question
sleep 0.3
key -k Return
until_ "the question is gone" "" question
sleep 0.6
[ "$(called shutdown)" = 0 ] || fail "ran though cancelled"
find_ 'shutdown'
key -k Return
until_ "asked again" "asks [System › Shutdown?]" question
sleep 0.3
key -k Right -k Return
until_ "agreed: it ran" 1 called shutdown
sleep 0.5
find_ 'remove font'
until_ "named by what removes" 1 rows 'Font Game (Run) <Remove › Gaming › Font Game>'
until_ "chosen" "[Font Game]" chosen
key -k Return
until_ "asked" "asks [Remove › Gaming › Font Game?]" question
sleep 0.3
key -k Escape
until_ "Esc" "" question
sleep 0.6
[ "$(called remove-game)" = 0 ] || fail "removed though cancelled"

# ---- Omarchy's own desktop, and our row in place of theirs
find_ 'dock left'
until_ "said at the right" 1 rows "Dock Left (Omarchy's desktop)"
find_ 'nightlight'
until_ "ours stands for theirs" 1 rows 'Night light (Open) <Settings › '
[ "$(rows 'Nightlight On')" = 0 ] || fail "listed twice: $(search)"

# ---- the file changes: added, changed, removed, without a restart
menu ', "tools.new": {"label":"Brand New","action":"standin-run new"}'
find_ 'brand new'
until_ "added" 1 rows 'Brand New (Run) <Tools › Brand New>'
menu ', "tools.new": {"label":"Brand Newer","action":"standin-run newer"}'
find_ 'brand new'
until_ "changed" 1 rows 'Brand Newer (Run)'
menu ''
find_ 'brand new'
sleep 0.8
[ "$(rows 'Brand')" = 0 ] || fail "removed, yet listed: $(search)"
find_ 'own tool'
until_ "the person's" 1 rows 'My Own Tool (Run)'
echo '{ "mine.tool": broken' >"$bin/omarchy-menu.jsonc"
find_ 'own tool'
sleep 0.8
[ "$(rows 'My Own')" = 0 ] || fail "a broken file's row: $(search)"
find_ 'greet'
until_ "a broken file of the person's keeps the rest" 1 rows 'Say Hello (Run)'

# ---- a function missing: the one row, which opens Omarchy's menu
sed -i 's/guardScript: guardScript,//' "$bin/omarchy/shell/plugins/menu/MenuModel.js"
find_ 'greet'
until_ "one row, and why" 1 rows "Open Omarchy's menu (Open) <Omarchy's MenuModel.js has no guardScript>"
[ "$(rows 'Say Hello')" = 0 ] || fail "rows of a menu that cannot be read"
shot fallback
find_ 'open omarchy'
until_ "chosen by its own name" "[Open Omarchy's menu]" chosen
key -k Return
until_ "Omarchy's own menu is opened" 1 grep -c "^omarchy-menu \[\] on $session\$" "$state/calls"

# nothing but what was pressed ran
[ "$(ran)" = 2 ] || fail "run: $(grep '^standin-run' "$state/calls")"
grep -q 'panicked\|blood trap' "$out"/*.log && fail "the desk broke"
[ "$failed" = 0 ] && say ok
exit "$failed"
