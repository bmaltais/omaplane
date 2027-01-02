#!/usr/bin/env bash
# Omarchy's menu in the search, by real keys in one hidden session, against a made-up Omarchy: a folder of stand-ins
# (`OMAPLANE_SYSTEM`) with a small menu file, Omarchy's own MenuModel.js (a copy: code, no data of anybody's) and
# programs that only write down how they were called. The computer's own Omarchy, its folders, pacman and the system
# are out of reach, and that is checked before anything is pressed.
# Checked: the rows in Glass and Skylight, day and night (the pictures); rows found by label, path and search words; a condition hides, ticks, dims; an entry added, changed and
# removed shows without a restart; a broken file of the person's keeps the rest; a row runs its exact line, its
# windows' display ours and the shell's the desktop's; the questions, Cancel running nothing; our own row in place of
# theirs; the one row when the menu cannot be read; nothing without the folder.
# Browsing, by pointer and by keys: Glass's menu under the plane (submenus to the side, five deep, the power rows,
# a provider's row, a long list), a ground menu that turns at the screen's edge, and Skylight's pane (pages) and
# right clicks.
# The submenus Omarchy fills while it runs (a copy of its Menu.qml holds their lines, made-up commands answer them):
# found and browsed in three looks, each row's line run, the tick following, a changed Menu.qml. The questions of a
# made-up action that asks as Omarchy's pickers are asked: answered here, Esc, and with omaplane gone asked of the
# made-up real ones. (The stand-ins for the pickers by themselves: tools/omarchy-ask.sh.)
# Settings: the menu's pages in Glass and Skylight, their rows pressed, and a row added to the file. Whole: the installed menu with
# every command of it replaced, page by page.
#   tools/omarchy-menu.sh [OUT [search] [glass] [ground] [skylight] [lists] [menus] [asks] [settings] [whole]]
# No part: all of them, which takes longer than one run's usual limit: name two or three.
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
  mkdir -p "$dir/bin/omarchy/shell/plugins/menu" "$dir/bin/omarchy/default/omarchy" "$dir/bin/omarchy/default/i18n/en" "$dir/home" "$dir/state"
  # our own data folder, with one app of ours; the graphics drivers are found through it too
  mkdir -p "$dir/data/applications"
  ln -s /usr/share/vulkan "$dir/data/vulkan"
  cp "$model" "$dir/bin/omarchy/shell/plugins/menu/MenuModel.js"
  cp "${model%/*}/Menu.qml" "$dir/bin/omarchy/shell/plugins/menu/Menu.qml"
  # the installed menu's names and tree; every command in it is replaced before anything can read it
  if [ -f "${model%/shell/*}/default/omarchy/omarchy-menu.jsonc" ]; then
    python3 - "${model%/shell/*}/default/omarchy/omarchy-menu.jsonc" "$dir/whole.jsonc" <<'PY'
import re, sys
id_, n, out = "", 0, []
for line in open(sys.argv[1], encoding="utf-8"):
    at = re.match(r'\s*"([^"]+)"\s*:\s*\{', line)
    if at: id_ = at.group(1)
    def put(m):
        global n
        n += 1
        return '"%s":"%s"' % (m.group(1), {"action": "standin-run " + id_, "when": "true", "disabled": "false", "checked": "true" if n % 3 == 0 else "false"}[m.group(1)])
    out.append(re.sub(r'"(action|when|disabled|checked)"\s*:\s*"(?:[^"\\]|\\.)*"', put, line))
text = "".join(out)
for m in re.finditer(r'"(action|when|disabled|checked)"\s*:\s*([^,}\n]*)', text):
    if not re.fullmatch(r'"(standin-run [\w.-]+|true|false)"', m.group(2).strip()): sys.exit("a command is left: " + m.group(0))
open(sys.argv[2], "w", encoding="utf-8").write(text)
PY
  fi
  echo '{"menu.screensaverTerminalEffects": "Terminal Effects"}' >"$dir/bin/omarchy/default/i18n/en/shell.json"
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
  timeout 390 bwrap --dev-bind / / "${hide[@]}" --unshare-net --unshare-pid --proc /proc --die-with-parent \
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u PULSE_SERVER -u OMARCHY_PATH MENU_INSIDE="$dir" "$here/tools/omarchy-menu.sh" "$out" "${@:2}" || status=$?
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
  "trigger.toggle.nightlight-on": {"label":"Nightlight On","action":"standin-run nightlight"},
  "trigger.shot": {"label":"Screenshot","action":"omarchy-capture-screenshot"}$1
}
JSON
}

# ---- inside, first: the stand-ins, the proof, the hidden session
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  : >"$dir/state/calls"
  cat >"$bin/stand-in" <<STAND
#!/usr/bin/env bash
# every command of a made-up Omarchy: writes down how it was called
# in one write: two of them may run at the same time, and their lines would mix
args=\$(printf ' [%s]' "\$@")
printf '%s%s on %s\n' "\$(basename "\$0")" "\$args" "\${WAYLAND_DISPLAY:-none}" >>"$dir/state/calls"
case "\$(basename "\$0") \$*" in
  "omarchy-toggle-nightlight --status") echo '{"enabled":false}' ;;
  "omarchy-font-current ") cat "$dir/state/font" ;;
  "omarchy-font-list ") printf '%s\\n' "Mono A" "Mono B" "It's Mono" ;;
  "omarchy-screensaver-current ") echo star-field ;;
  "omarchy-screensaver-list ") printf '%s\\n' terminal-effects star-field ;;
  "omarchy-kernel get") echo linux ;;
  "omarchy-kernel list") printf '%s\\n' linux linux-lts ;;
  "omarchy-language ") echo en ;;
  "omarchy-language list") printf 'English\\ten\\tEnglish\\nDansk\\tda\\tDanish\\n' ;;
  "omarchy-boot-backend ") echo systemd-boot ;;
  "omarchy-snapshot list") printf '1\\tSnapshot 1 (3.0 \xc2\xb7 2027-01-01)\\n' ;;
  omarchy-menu-*) exit 5 ;;
esac
STAND
  chmod +x "$bin/stand-in"
  names=(standin-run omarchy-shell omarchy-menu omarchy-toggle-nightlight pacman pacman-conf omarchy-menu-select
    omarchy-menu-input omarchy-font-current omarchy-font-list omarchy-font-set omarchy-screensaver-current
    omarchy-screensaver-list omarchy-screensaver-set omarchy-kernel omarchy-language omarchy-boot-backend
    omarchy-snapshot omarchy-launch-floating-terminal-with-presentation)
  for name in "${names[@]}"; do ln -sf stand-in "$bin/$name"; done
  echo 'Mono B' >"$dir/state/font"
  # an action that asks as Omarchy's own do, and writes down what it was answered
  cat >"$bin/standin-asks" <<ASKS
#!/usr/bin/env bash
note() { echo "\$*" >>"$dir/state/answers"; }
a=\$(omarchy-menu-select "Pick a colour" Red \$'*\\tGreen' Blue)
note "colour \$? [\$a]"
[ "\${1:-}" = once ] && exit
b=\$(omarchy-menu-input "Say a word")
note "word \$? [\$b]"
c=\$(printf '%s\\n' x y | omarchy-menu-select "From the input")
note "input \$? [\$c]"
d=\$(omarchy-menu-select "Many" one two -- --multiple --selected two)
note "many \$? [\$d]"
ASKS
  chmod +x "$bin/standin-asks"
  # Hyprland's bindings, the lock's alone
  cat >"$bin/hyprctl" <<'BINDS'
#!/usr/bin/env bash
[ "$*" = binds ] && printf 'bindd\n\tmodmask: 68\n\tsubmap: \n\tkey: SUPER + CTRL + L\n\tkeycode: 0\n\tdescription: Lock system\n\tdispatcher: __lua\n'
BINDS
  chmod +x "$bin/hyprctl"
  printf '[Desktop Entry]\nType=Application\nName=Stand-in App\nExec=standin-run app\n' >"$dir/data/applications/standin.desktop"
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
  timeout 370 tools/headless.sh "$here/tools/omarchy-menu.sh" "$out" "${@:2}" || status=$?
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

# ---- browsing: the pointer, and the menu's and the pane's lines
parts=("${@:2}")
[ "${#parts[@]}" -gt 0 ] || parts=(search clipboard glass ground skylight lists menus asks settings whole)
wants() { [[ " ${parts[*]} " == *" $1 "* ]]; }
hand() {
  mkfifo "$dir/pointer.fifo"
  "$out/pointer" <"$dir/pointer.fifo" &
  pointer=$!
  exec 3>"$dir/pointer.fifo"
  sleep 1
}
unhand() { exec 3>&-; wait "$pointer" 2>/dev/null || true; rm -f "$dir/pointer.fifo"; }
at() { echo "to $1 $2" >&3; sleep "${3:-0.1}"; }
click() { at "$1" "$2"; echo down >&3; sleep 0.08; echo up >&3; sleep 0.15; }
rclick() { at "$1" "$2"; echo rdown >&3; sleep 0.08; echo rup >&3; sleep 0.25; }
shot_is_up() { grep "^shot:" "$log" | tail -1 | grep -vc 'off' || true; }
menu_() { grep "^menu:" "$log" | tail -1 || true; }
pane() { grep "^launcher:" "$log" | tail -1 || true; }
has() { menu_ | grep -cF -- "$1" || true; }
in_pane() { pane | grep -cF -- "$1" || true; }
# where a row is: of the menu ("row", "sub", "up0"), "x y"
spot() {
  local said
  said=$(menu_)
  grep -qF "[$1 " <<<"$said" && sed -n "s/.*\[$1 \([0-9]*\),\([0-9]*\)\].*/\1 \2/p" <<<"$said"
}
cell() { pane | sed -n "s/.*\[$1 \([0-9]*\),\([0-9]*\)\].*/\1 \2/p"; }
# onto a row, by small steps as a hand goes, so that the way there is over what lies between
reach() {
  local to x y
  to=$(spot "$1") || true
  [ -n "$to" ] || { fail "no '$1' to point at: $(menu_)"; return 0; }
  read -r x y <<<"$to"
  for i in 1 2 3 4 5 6; do at $((hx + (x - hx) * i / 6)) $((hy + (y - hy) * i / 6)) 0.04; done
  at $((x + 2)) "$y" 0.05
  hx=$((x + 2)) hy=$y
}
press() { echo down >&3; sleep 0.08; echo up >&3; sleep 0.15; }
more_menu() {
  local long='' i
  for i in $(seq -w 1 60); do long+=", \"long.r$i\": {\"label\":\"Row $i\",\"action\":\"standin-run row$i\"}"; done
  menu ", \"appearance.deep\": {\"label\":\"Deep\"}, \"appearance.deep.two\": {\"label\":\"Two\"}, \"appearance.deep.two.three\": {\"label\":\"Three\"},
  \"appearance.deep.two.three.leaf\": {\"label\":\"Leaf Five\",\"action\":\"standin-run leaf\"},
  \"appearance.fonts\": {\"label\":\"Faces\",\"provider\":\"somethingnew\"},
  \"system.lock\": {\"label\":\"Lock\",\"action\":\"standin-run lock\"},
  \"system.suspend\": {\"label\":\"Suspend\",\"action\":\"standin-run suspend\",\"when\":\"test ! -f $dir/state/nosuspend\"},
  \"system.reboot\": {\"label\":\"Reboot\",\"action\":\"standin-run reboot\"},
  \"system.logout\": {\"label\":\"Logout\",\"action\":\"standin-run logout\"},
  \"long\": {\"label\":\"Long\"}$long"
}
browse_start() { # log, arguments
  more_menu
  : >"$state/calls"
  start "$@"
  until_ "the desk is up" 1 grep -c -m1 '^frame ' "$log"
  sleep 1
}
# Glass's menu under the plane, by its sign
sign() {
  click 27 15
  hx=27 hy=15
  until_ "the sign's menu" 1 has '[row Omarchy '
}

# the search's fourth key in Glass: only with Omarchy's row of the clipboard's history, and it does what the row does
part_clipboard() {
  local to x y
  browse_start clipboard-none
  hand
  key /
  until_ "the search came" 1 up
  at 900 300 0.3; at 960 280 0.5
  until_ "no row, three keys" 0 rows '{scope3 '
  unhand
  more_menu
  menu ', "trigger.clipboard-history": {"label":"Clipboard History","action":"omarchy-shell shell summon omarchy.clipboard"}'
  : >"$state/calls"
  start clipboard
  until_ "the desk is up" 1 grep -c -m1 '^frame ' "$log"
  sleep 2
  hand
  key /
  until_ "the search came" 1 up
  at 900 300 0.3; at 960 280 0.5
  until_ "the row, four keys" 1 rows '{scope3 '
  shot clipboard-keys
  to=$(search | sed -n 's/.*{scope3 \([0-9]*\),\([0-9]*\)}.*/\1 \2/p')
  if [ -n "$to" ]; then
    read -r x y <<<"$to"
    click "$x" "$y"
    until_ "the key: the row's line" 1 grep -c '^omarchy-shell \[shell\] \[summon\] \[omarchy.clipboard\]' "$state/calls"
    until_ "and the search went" 0 up
  fi
  : >"$state/calls"
  key /
  until_ "the search came again" 1 up
  sleep 0.5
  key -M ctrl 4 -m ctrl
  until_ "Ctrl+4: the row's line" 1 grep -c '^omarchy-shell \[shell\] \[summon\] \[omarchy.clipboard\]' "$state/calls"
  unhand
}

part_glass() {
  browse_start glass --do 'look Glass'
  hand
  sign
  until_ "the Mac's rows" 1 has '[row Restart… '
  [ "$(has '[row Sleep ')$(has '[row Shut Down… ')$(has '[row Lock Screen ')$(has '[row Log Out ')" = 1111 ] || fail "power rows: $(menu_)"
  # a key is said where Hyprland has one: the lock's, and none for the rows that have none
  until_ "the lock's key" 1 has 'key:Lock Screen=Super+Ctrl+L'
  [ "$(has 'key:Log Out')$(has 'key:Quit an App')" = 00 ] || fail "a key nothing has: $(menu_)"
  reach "row Omarchy"
  until_ "its submenu" 1 has 'sub Omarchy:'
  reach "sub Appearance"
  until_ "the next, under a resting pointer" 1 has 'sub Appearance:'
  reach "sub Deep"
  until_ "and the next" 1 has 'sub Deep:'
  until_ "one level down" 1 has 'path /Omarchy/'
  shot glass-two
  reach "sub Two"
  until_ "a fourth" 1 has 'sub Two:'
  reach "sub Three"
  until_ "a fifth" 1 has 'sub Three:'
  reach "sub Leaf Five"
  until_ "as deep as Omarchy's" 1 has 'path /Omarchy/Appearance/Deep/Two/'
  shot glass-five
  press
  until_ "the fifth level's row ran" 1 called leaf
  # Omarchy's Screenshot is omaplane's own
  sign
  reach "row Omarchy"
  until_ "its submenu" 1 has 'sub Omarchy:'
  reach "sub Trigger"
  until_ "the next" 1 has 'sub Trigger:'
  reach "sub Screenshot"
  press
  until_ "omaplane's screenshot is up" 1 shot_is_up
  key -k Escape
  until_ "and leaves" 0 shot_is_up
  # back by the pointer: a row of the first level, and the submenus go
  sign
  reach "row Omarchy"
  until_ "its submenu again" 1 has 'sub Omarchy:'
  reach "sub Appearance"
  until_ "next" 1 has 'sub Appearance:'
  reach "up0 Settings…"
  sleep 0.8
  until_ "back at the first level" 1 has 'sub none path / '
  # the provider's one row opens Omarchy's menu there
  reach "row Omarchy"
  until_ "sub" 1 has 'sub Omarchy:'
  reach "sub Appearance"
  until_ "next" 1 has 'sub Appearance:'
  reach "sub Faces"
  press
  until_ "Omarchy's menu at that place" 1 grep -c "^omarchy-menu \[summon\] \[appearance.fonts\] on $session\$" "$state/calls"
  # a power row runs Omarchy's; those that end the session ask
  sign
  reach "row Lock Screen"
  press
  until_ "locked" 1 called lock
  sign
  reach "row Shut Down…"
  press
  until_ "asked" "asks [System › Shutdown?]" question
  key -k Escape
  until_ "no question" "" question
  sleep 0.5
  [ "$(called shutdown)" = 0 ] || fail "shut down though cancelled"
  # by keys: Down to Omarchy, Right into it, Right into Tools, Left out, Esc
  sign
  at 600 600
  for _ in $(seq 20); do
    [ "$(has 'lit Omarchy ')" = 1 ] && break
    key -k Down
    sleep 0.12
  done
  until_ "Down reaches it" 1 has 'lit Omarchy '
  key -k Right
  until_ "Right opens it" 1 has 'sub Omarchy:Tools:true'
  key -k Right
  until_ "Right again, a level down" 1 has 'sub Tools:Font:true path /Omarchy/'
  key -k Right
  until_ "and into Font" 1 has 'path /Omarchy/Tools/'
  # ticked, dimmed and hidden as the conditions say
  [ "$(has '✓Big Font')$(has 'dim:There Font')$(has 'Hidden Font')" = 110 ] || fail "conditions: $(menu_)"
  key -k Left -k Left
  until_ "and back out of Font" 1 has 'sub Tools:Font:false path /Omarchy/'
  key -k Left
  until_ "Left again, a level up" 1 has 'sub Omarchy:Tools:false path / '
  # a list longer than the screen scrolls with the keys
  key -k Right
  for _ in $(seq 20); do
    [ "$(has 'Omarchy:Long:true')" = 1 ] && break
    key -k Down
    sleep 0.12
  done
  key -k Right
  until_ "the long one" 1 has 'sub Long:Row 01:true'
  [ "$(has '[sub Row 60 ')" = 0 ] || fail "the whole of a list longer than the screen: $(menu_)"
  shot glass-long
  key -k Up
  until_ "its last, scrolled to" 1 has '[sub Row 60 '
  [ "$(has '[sub Row 01 ')" = 0 ] || fail "not scrolled: $(menu_)"
  key -k Escape -k Escape -k Escape -k Escape
  # hidden by its condition, and a row whose id is gone is not listed
  unhand
  touch "$state/nosuspend"
  browse_start glass-hidden --do 'look Glass' --do 'night on=true'
  sed -i 's/"system.lock": {"label":"Lock","action":"standin-run lock"},//' "$bin/omarchy/default/omarchy/omarchy-menu.jsonc"
  hand
  sign
  key -k Escape
  sleep 0.5
  sign
  [ "$(has '[row Sleep ')$(has '[row Lock Screen ')" = 00 ] || fail "hidden or gone, yet listed: $(menu_)"
  reach "row Omarchy"
  until_ "sub by night" 1 has 'sub Omarchy:'
  reach "sub Appearance"
  until_ "next" 1 has 'sub Appearance:'
  reach "sub Deep"
  until_ "next by night" 1 has 'sub Deep:'
  shot glass-night
  unhand
  rm -f "$state/nosuspend"
}

part_ground() {
  browse_start ground --do 'look Moulded'
  hand
  rclick 1900 400
  until_ "the ground's menu" 1 has '[row Omarchy '
  hx=1900 hy=400
  reach "row Omarchy"
  until_ "its submenu" 1 has 'sub Omarchy:'
  reach "sub Tools"
  until_ "the next" 1 has 'sub Tools:'
  local row under
  row=$(spot "row Tools")
  under=$(spot "sub Font")
  [ -n "$under" ] && [ "${under% *}" -lt "${row% *}" ] || fail "not turned at the edge: row $row, sub $under"
  shot ground-turned
  unhand
  # a sun has one ring: there the row opens Omarchy's menu as a list of its own
  browse_start ground-sun --do 'look Moulded' --do 'setting.set id=menu.form value=1'
  hand
  rclick 960 540
  until_ "the sun" 1 has 'form sun'
  local to x y
  to=$(spot "row Omarchy") || true
  read -r x y <<<"$to"
  click "$x" "$y"
  until_ "a list of its own" 1 has 'kind omarchy form list'
  unhand
}

part_skylight() {
  browse_start skylight --do 'look Skylight'
  hand
  click 825 1055
  until_ "the pane" 1 in_pane '[extra Omarchy '
  shot pane-list
  read -r x y <<<"$(cell 'extra Omarchy')"
  click "$x" "$y"
  until_ "its page" 1 in_pane 'page Omarchy'
  read -r x y <<<"$(cell 'row Appearance >')"
  click "$x" "$y"
  until_ "a page in it" 1 in_pane 'page Appearance'
  shot pane-page
  read -r x y <<<"$(cell 'back key')"
  click "$x" "$y"
  until_ "Back" 1 in_pane 'page Omarchy'
  key -k Down -k Right
  until_ "Right goes in" 1 in_pane 'page Tools'
  key -k Left
  until_ "Left comes back" 1 in_pane 'page Omarchy'
  key -k Escape
  until_ "Esc: the apps" 0 in_pane ' page '
  # the power key's rows
  read -r x y <<<"$(pane | sed -n 's/.*{key0 \([0-9]*\),\([0-9]*\)}.*/\1 \2/p')"
  click "$x" "$y"
  until_ "Omarchy's power rows" 1 in_pane '<Shut down '
  [ "$(in_pane '<Sleep ')$(in_pane '<Lock ')$(in_pane '<Quit omaplane ')" = 111 ] || fail "power: $(pane)"
  [[ "$(pane)" == *"<Lock "*"<Sleep "*"<Shut down "*"<Restart "* ]] || fail "the power rows' order: $(pane)"
  shot pane-power
  read -r x y <<<"$(pane | sed -n 's/.*<Lock \([0-9]*\),\([0-9]*\)>.*/\1 \2/p')"
  click "$x" "$y"
  until_ "locked" 1 called lock
  # a right click on Start
  rclick 825 1055
  until_ "Start's menu" 1 has '[row Omarchy '
  hx=825 hy=1055
  reach "row Omarchy"
  until_ "its submenu" 1 has 'sub Omarchy:'
  reach "sub Appearance"
  until_ "a level more" 1 has 'sub Appearance:'
  shot start-right
  unhand
  # the same list and page by night
  browse_start skylight-night --do 'look Skylight' --do 'night on=true'
  hand
  click 825 1055
  until_ "the pane by night" 1 in_pane '[extra Omarchy '
  shot pane-list-night
  read -r x y <<<"$(cell 'extra Omarchy')"
  click "$x" "$y"
  until_ "its page by night" 1 in_pane 'page Omarchy'
  read -r x y <<<"$(cell 'row Appearance >')"
  click "$x" "$y"
  until_ "a page in it by night" 1 in_pane 'page Appearance'
  shot pane-page-night
  unhand
}

# Omarchy's menu as pages of the Settings window, in both looks: a choice by its list, a switch, a hidden and a
# dimmed row, a question before a dangerous one, and an entry added to the file
# shellcheck disable=SC2016 # lines for Omarchy's bash
settings_menu() { # rows more
  local s=$dir/state
  menu ", \"appearance.side\": {\"label\":\"Side\"},
  \"appearance.side.left\": {\"label\":\"Left\",\"action\":\"echo left >$s/side; standin-run side-left\",\"checked\":\"grep -q left $s/side\"},
  \"appearance.side.right\": {\"label\":\"Right\",\"action\":\"echo right >$s/side; standin-run side-right\",\"checked\":\"grep -q right $s/side\"},
  \"appearance.shine\": {\"label\":\"Shine\",\"action\":\"touch $s/shine; standin-run shine\",\"checked\":\"test -f $s/shine\"},
  \"appearance.gone\": {\"label\":\"Gone\",\"action\":\"standin-run gone\",\"when\":\"test -f $s/shown\"},
  \"appearance.there\": {\"label\":\"There\",\"action\":\"standin-run there\",\"disabled\":\"true\"},
  \"appearance.reset\": {\"label\":\"Reset Looks\",\"action\":\"standin-run reset\"}$1"
}
sys() { grep "^system:" "$log" | tail -1 || true; }
in_sys() { sys | grep -cF -- "$1" || true; }
press_part() { # a part's name
  local to x y
  for _ in $(seq 40); do
    to=$(sys | sed -n "s/.*\[$1 \([0-9]*\),\([0-9]*\)\].*/\1 \2/p")
    [ -n "$to" ] && break
    sleep 0.1
  done
  [ -n "$to" ] || { fail "$look: no '$1' to press: $(sys)"; return 0; }
  sleep 0.3
  read -r x y <<<"$(sys | sed -n "s/.*\[$1 \([0-9]*\),\([0-9]*\)\].*/\1 \2/p")"
  click "$x" "$y"
}
# the column's last but one, which a short window has scrolled out of sight; then its Appearance
to_omarchy() {
  if [ "$look" = Glass ]; then at 714 600 0.2; echo 'wheel -30' >&3; sleep 1; fi
  press_part 'set:page:omarchy'
  press_part 'set:link:page.omarchy:appearance'
}
part_settings() {
  local look night
  for look in Glass Skylight; do
    night=false
    [ "$look" = Skylight ] && night=true
    settings_menu ''
    : >"$state/calls"
    echo left >"$state/side"
    rm -f "$state/shine" "$state/shown"
    start "settings-$look" --do "look $look" --do "night on=$night" --do 'settings sounds'
    until_ "the desk is up" 1 grep -c -m1 '^frame ' "$log"
    hand
    to_omarchy
    until_ "$look: the choice, Left in use" 1 in_sys '{menu:appearance.side list value 0 says <Left>'
    until_ "$look: a switch, off" 1 in_sys '{menu:appearance.shine switch value 0 '
    [ "$(in_sys '{menu:appearance.there key value 0 says <✓> under <> dim}')" = 1 ] || fail "$look: not dim: $(sys)"
    [ "$(in_sys 'appearance.gone')" = 0 ] || fail "$look: hidden by its condition, yet shown: $(sys)"
    shot "settings-$look"
    [ "$(ran)" = 0 ] || fail "$look: run by looking: $(cat "$state/calls")"
    press_part 'set:key:menu:appearance.there'
    press_part 'set:menu:appearance.side'
    until_ "$look: its list" 1 has '✓Left'
    shot "settings-$look-list"
    hx=0 hy=0
    read -r hx hy <<<"$(spot 'row Right')"
    click "$hx" "$hy"
    until_ "$look: Right ran" 1 called side-right
    until_ "$look: and is read back" 1 in_sys '{menu:appearance.side list value 1 says <Right>'
    press_part 'set:menu:appearance.shine'
    until_ "$look: the switch ran" 1 called shine
    until_ "$look: and is on" 1 in_sys '{menu:appearance.shine switch value 1 '
    press_part 'set:key:menu:appearance.reset'
    until_ "$look: asked first" "asks [Appearance › Reset Looks?]" question
    shot "settings-$look-question"
    sleep 0.3
    key -k Escape
    until_ "$look: no question" "" question
    sleep 0.5
    [ "$(called reset)$(called there)" = 00 ] || fail "$look: ran: $(cat "$state/calls")"
    # an entry added: there when the page is come to again
    # (the first press after a question is taken as any other)
    sleep 1
    settings_menu ', "appearance.extra": {"label":"Extra One","action":"standin-run extra"}'
    to_omarchy
    until_ "$look: added without a restart" 1 in_sys '{menu:appearance.extra key '
    press_part 'set:key:menu:appearance.extra'
    until_ "$look: and runs" 1 called extra
    unhand
  done
}

# the whole installed menu, its commands replaced: every page opens, and how long the pages take
part_whole() {
  [ -f "$dir/whole.jsonc" ] || { echo "omarchy-menu: whole: skipped: no menu file here"; return 0; }
  local look page
  for look in Glass Skylight; do
    cp "$dir/whole.jsonc" "$bin/omarchy/default/omarchy/omarchy-menu.jsonc"
    : >"$state/calls"
    start "whole-$look" --do "look $look" --do 'settings sounds'
    until_ "the desk is up" 1 grep -c -m1 '^frame ' "$log"
    hand
    for page in appearance trigger setup update; do
      if [ "$page" = appearance ]; then to_omarchy; else
        press_part 'set:page:omarchy'
        press_part "set:link:page.omarchy:$page"
      fi
      sleep 1
      until_ "$look: $page has rows" yes page_full
      shot "whole-$look-$page"
    done
    [ "$(ran)" = 0 ] || fail "$look: run by looking: $(cat "$state/calls")"
    unhand
  done
}
page_full() { if [ "$(in_sys '{menu:')" -gt 0 ]; then echo yes; else echo no; fi; }

part_search() {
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
    name=$look-$([ "$night" = true ] && echo night || echo day)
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
unhand
[ "$(ran)" = 0 ] || fail "run by looking: $(cat "$state/calls")"

# ---- rows
kill "$desk" && wait "$desk" 2>/dev/null || true
desk=
: >"$state/calls"
start menu
until_ "the desk is up" 1 grep -c -m1 '^frame ' "$log"
# (the conditions are asked once at the start, and some ask pacman; nothing else may run)
early=$(grep -vE '^pacman(-conf)? ' "$state/calls" || true)
[ -z "$early" ] || fail "a command ran before the search: $early"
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
find_ 'screenshot'
until_ "omaplane's own screenshot" 1 rows '[Screenshot'
[ "$(rows 'Trigger › Screenshot')" = 0 ] || fail "listed twice: $(search)"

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
cp "$bin/omarchy-menu.jsonc" "$dir/menu.kept"
echo '{ "mine.tool": broken' >"$bin/omarchy-menu.jsonc"
find_ 'own tool'
sleep 0.8
[ "$(rows 'My Own')" = 0 ] || fail "a broken file's row: $(search)"
find_ 'greet'
until_ "a broken file of the person's keeps the rest" 1 rows 'Say Hello (Run)'

# ---- a function missing: the one row, which opens Omarchy's menu
cp "$bin/omarchy/shell/plugins/menu/MenuModel.js" "$dir/model.kept"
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
# whole again for the parts after this one
cp "$dir/menu.kept" "$bin/omarchy-menu.jsonc"
cp "$dir/model.kept" "$bin/omarchy/shell/plugins/menu/MenuModel.js"
}

# the submenus filled by a line of Omarchy's
# shellcheck disable=SC2016 # the menu's conditions are lines for Omarchy's bash
LISTS=', "appearance.font": {"label":"Font","provider":"fonts"}, "appearance.screensaver": {"label":"Screensaver","provider":"screensavers"},
  "setup": {"label":"Setup"}, "setup.language": {"label":"Language","provider":"languages"},
  "update": {"label":"Update"}, "update.kernel": {"label":"Kernel","when":"(( $(omarchy-kernel list | wc -l) > 1 ))","provider":"kernels"},
  "system.snapshots": {"label":"Snapshots","when":"[[ $(omarchy-boot-backend) == systemd-boot ]]","provider":"snapshots"},
  "apps": {"label":"Apps","provider":"apps","action":"standin-run dock-apps"},
  "tools.odd": {"label":"Odd Things","provider":"somethingnew"}'

lists_start() { # log, look, night
  menu "$LISTS"
  : >"$state/calls"
  echo 'Mono B' >"$state/font"
  # (the ground part leaves the menus' form a sun, which holds no submenu)
  XDG_DATA_DIRS=$dir/data start "$1" --do "look $2" --do "night on=$3" --do 'setting.set id=menu.form value=0'
  until_ "the desk is up" 1 grep -c -m1 '^frame ' "$log"
  sleep 1
}
# how often a command was run with just these words, on whichever display
lines_() { sed 's/ on [^ ]*$//' "$state/calls" | grep -cxF -- "$1" || true; }
# the words, and a row that stands; then it is taken and its line is run
found_() { find_ "$1"; until_ "$look: found by '$1'" 1 rows "$2"; }
taken() { # words, row, the line run
  find_ "$1"
  until_ "$look: '$2' chosen for '$1'" "[$2]" chosen
  key -k Return
  until_ "$look: ran '$3'" 1 lines_ "$3"
}

part_lists() {
  local look night name
  for look in Glass Skylight Moulded; do
    for night in false true; do
      name=lists-$look-$([ "$night" = true ] && echo night || echo day)
      lists_start "$name" "$look" "$night"
      found_ 'mono' 'Mono B ✓ (Run) <Appearance › Font › Mono B>'
      shot "$name"
      [ "$night" = true ] && continue
      found_ 'star field' 'Star Field ✓ (Run) <Appearance › Screensaver › Star Field>'
      found_ 'terminal effects' 'Terminal Effects (Run)'
      found_ 'linux lts' 'linux-lts (Run) <Update › Kernel › linux-lts>'
      found_ 'danish' 'Dansk (Run) <Setup › Language › Dansk>'
      found_ 'snapshot 1' 'Snapshot 1 (Run) <System › Snapshots › Snapshot 1>'
      found_ 'odd things' 'Odd Things (Run) <Tools › Odd Things>'
      found_ 'stand-in' 'Stand-in App'
      [ "$(grep -cE '^omarchy-[a-z-]*-set ' "$state/calls")" = 0 ] || fail "$look: run by looking: $(cat "$state/calls")"
    done
  done

}

# each list's row runs the line Omarchy's Menu.qml gives it; and the lists browsed
part_menus() {
  local look night name
  look=Glass
  lists_start lists-run Glass false
  taken "it's mono" "It's Mono" "omarchy-font-set [It's Mono]"
  taken 'star field' 'Star Field ✓' 'omarchy-screensaver-set [star-field]'
  taken 'linux lts' 'linux-lts' 'omarchy-kernel [set] [linux-lts]'
  taken 'dansk' 'Dansk' 'omarchy-language [da]'
  taken 'snapshot 1' 'Snapshot 1' 'omarchy-launch-floating-terminal-with-presentation [omarchy-snapshot] [boot] [1]'
  taken 'odd things' 'Odd Things' 'omarchy-menu [summon] [tools.odd]'
  # the tick goes with the one in use
  echo 'Mono A' >"$state/font"
  sleep 2.2
  found_ 'mono' 'Mono A ✓ (Run)'
  # Omarchy's file changes: its new line, without a restart
  cp "$bin/omarchy/shell/plugins/menu/Menu.qml" "$dir/qml.kept"
  sed -i 's/"omarchy-font-set " + /"omarchy-font-set --new " + /' "$bin/omarchy/shell/plugins/menu/Menu.qml"
  find_ 'mono b'
  sleep 1.5
  taken 'mono b' 'Mono B' 'omarchy-font-set [--new] [Mono B]'
  cp "$dir/qml.kept" "$bin/omarchy/shell/plugins/menu/Menu.qml"

  # browsed: Glass's submenus, and our apps under Apps
  lists_start lists-menu-glass Glass false
  hand
  sign
  reach "row Omarchy"
  until_ "its submenu" 1 has 'sub Omarchy:'
  reach "sub Appearance"
  until_ "next" 1 has 'sub Appearance:'
  reach "sub Font"
  until_ "the fonts, the one in use ticked" 1 has '✓Mono B'
  shot lists-menu-Glass
  reach "sub Mono A"
  press
  until_ "a font from the menu" 1 grep -c '^omarchy-font-set \[Mono A\]' "$state/calls"
  sign
  reach "row Omarchy"
  until_ "sub" 1 has 'sub Omarchy:'
  reach "sub Apps"
  until_ "our apps" 1 has 'Stand-in App'
  shot lists-apps-Glass
  reach "sub Stand-in App"
  press
  until_ "the app is started" 1 called app
  unhand
  # Skylight's pages
  for night in false true; do
    name=lists-page-Skylight-$([ "$night" = true ] && echo night || echo day)
    lists_start "$name" Skylight "$night"
    hand
    click 825 1055
    until_ "the pane" 1 in_pane '[extra Omarchy '
    for word in 'extra Omarchy' 'row Appearance >' 'row Font >'; do
      sleep 0.5
      read -r x y <<<"$(cell "$word")"
      click "$x" "$y"
    done
    until_ "the fonts' page" 1 in_pane '[row Mono B ✓ '
    shot "$name"
    unhand
  done
  # a neumorphic look's ground menu
  lists_start lists-menu-Moulded Moulded false
  hand
  rclick 1500 400
  until_ "the ground's menu" 1 has '[row Omarchy '
  hx=1500 hy=400
  reach "row Omarchy"
  until_ "its submenu" 1 has 'sub Omarchy:'
  reach "sub Appearance"
  until_ "next" 1 has 'sub Appearance:'
  reach "sub Screensaver"
  until_ "the screensavers" 1 has 'Star Field'
  shot lists-menu-Moulded
  unhand
}

# what a made-up action asks, asked and answered here
answered() { grep -cxF -- "$1" "$dir/state/answers" || true; }
asks_start() { # log, look, night
  menu ', "tools.ask": {"label":"Ask Things","action":"standin-asks"}, "tools.once": {"label":"Ask Once","action":"standin-asks once"}'
  : >"$state/calls"
  : >"$state/answers"
  start "$1" --do "look $2" --do "night on=$3"
  until_ "the desk is up" 1 grep -c -m1 '^frame ' "$log"
  sleep 1
}
choose_action() { # words, the row's name
  find_ "$1"
  until_ "$look: '$2' found" "[$2]" chosen
  key -k Return
}
part_asks() {
  local look night name q
  for look in Glass Skylight Moulded; do
    for night in false true; do
      name=asks-$look-$([ "$night" = true ] && echo night || echo day)
      asks_start "$name" "$look" "$night"
      choose_action 'ask things' 'Ask Things'
      until_ "$look: asked for a colour" "[Red]" chosen
      [ "$(rows 'Red (Select)')$(rows 'Green (Select)')$(rows 'Blue (Select)')" = 111 ] || fail "$look: the list: $(search)"
      shot "$name-list"
      q=$XDG_RUNTIME_DIR/omaplane/ask-$desk
      [ "$(stat -c %a "$q/door" "$q" | tr '\n' ' ')" = '600 700 ' ] || fail "the door is not the person's alone: $(ls -ld "$XDG_RUNTIME_DIR"/omaplane/ask-*{,/*} 2>&1)"
      key 'gre'
      until_ "$look: narrowed" "[Green]" chosen
      key -k Return
      until_ "$look: a colour answered" 1 answered 'colour 0 [Green]'
      until_ "$look: asked for a word" "[OK]" chosen
      key 'two words'
      sleep 0.4
      shot "$name-line"
      key -k Return
      until_ "$look: the word answered" 1 answered 'word 0 [two words]'
      until_ "$look: asked from the input" "[x]" chosen
      key -k Escape
      until_ "$look: Esc is Omarchy's 1" 1 answered 'input 1 []'
      until_ "$look: many" 1 rows '✓ two (Tick)'
      key -k Down -k Return
      until_ "$look: one more ticked" 1 rows '✓ one (Tick)'
      shot "$name-many"
      key -k Up -k Return
      until_ "$look: many answered" 1 answered 'many 0 [["one","two"]]'
      until_ "$look: the questions are gone" 0 up
      [ -z "$(compgen -G "$XDG_RUNTIME_DIR/omaplane/ask-*/q.*")" ] || fail "$look: a question's folder is left"
      [ "$(grep -c '^omarchy-menu-' "$state/calls")" = 0 ] || fail "$look: Omarchy's own was asked too: $(cat "$state/calls")"
      grep -q 'two words' "$log" && fail "$look: what was typed is in the log"
    done
  done

  # omaplane goes while it asks: Omarchy's own is asked, with the same
  look=Glass
  asks_start asks-gone Glass false
  choose_action 'ask once' 'Ask Once'
  until_ "asked" "[Red]" chosen
  kill "$desk" && wait "$desk" 2>/dev/null || true
  desk=
  until_ "Omarchy's own, with omaplane gone" 1 answered 'colour 5 []'
  grep -q "^omarchy-menu-select \[Pick a colour\] \[Red\] \[\*.Green\] \[Blue\] on " "$state/calls" || fail "not handed over as asked: $(cat "$state/calls")"
}

for part in search clipboard glass ground skylight lists menus asks settings whole; do
  wants "$part" || continue
  "part_$part"
  say "$part done in $SECONDS s"
done
grep -q 'panicked\|blood trap' "$out"/*.log && fail "the desk broke"
[ "$failed" = 0 ] && say ok
exit "$failed"
