#!/usr/bin/env bash
# omaplane's own releases by real pointer in one hidden session (src/release_run.blood), with the build laid out as
# install.sh does in a made-up home, against a made-up GitHub: stand-ins for curl, the terminal, xdg-open and the
# shipped install.sh, in a folder of their own (`OMAPLANE_SYSTEM`, first on PATH). No network, and the home is a
# scratch one. Checked: nothing is asked while the daily switch is off; a newer, the same, an older and a rubbish
# answer and no network; What is new; Update runs the shipped installer in a window and the restart is offered; the
# switch asks once a day and says a new version once; a build says what it is and offers nothing.
#   tools/self-update.sh [OUT]
# shellcheck disable=SC2329
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

# one script under the names of what would go online, open a browser or a terminal
stand_ins() { # folder
  mkdir -p "$1"
  cat >"$1/stand-in" <<'STAND'
#!/usr/bin/env bash
state=$UPDATE_STATE
me=$(basename "$0")
echo "$me $*" >>"$state/calls"
case "$me" in
  # where /releases/latest of a made-up GitHub leads; no such file: no network
  curl)
    sleep "$(cat "$state/curl-takes" 2>/dev/null || echo 0.3)"
    [ -e "$state/latest" ] || { echo "curl: (6) Could not resolve host" >&2; exit 6; }
    printf '%s' "$(cat "$state/latest")" ;;
  xdg-open) ;;
  omarchy-version) echo "4.1.0-1" ;;
  # as Omarchy's: its words are one line of shell
  omarchy-launch-floating-terminal-with-presentation)
    # shellcheck disable=SC2016
    [ -e "$state/window" ] && exec foot -a org.omarchy.terminal sh -c 'bash -c "$*"; sleep 2' sh "$*"
    exec bash -c "$*" ;;
  tmux)
    while [ $# -gt 0 ] && [ "$1" != -- ]; do shift; done
    [ $# -gt 0 ] || exit 1
    shift
    exec "$@" ;;
  *) echo "the stand-in knows no $me $*" >&2; exit 1 ;;
esac
STAND
  chmod +x "$1/stand-in"
  local name
  for name in curl xdg-open omarchy-version omarchy-launch-floating-terminal-with-presentation; do ln -s stand-in "$1/$name"; done
}

# ---- outside: a scratch home and no network
if [ -z "${UPDATE_INSIDE:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out self-update)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  dir=$(mktemp -d /tmp/desk-update.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  mkdir -p "$dir/bin" "$dir/home" "$dir/state"
  : >"$dir/state/calls"
  stand_ins "$dir/bin"
  start=$SECONDS
  status=0
  timeout 200 bwrap --dev-bind / / --unshare-net --unshare-pid --proc /proc --die-with-parent \
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u OMARCHY_PATH UPDATE_INSIDE="$dir" UPDATE_STATE="$dir/state" \
    HOME="$dir/home" PATH="$dir/bin:$PATH" OMAPLANE_SYSTEM="$dir/bin" OMAPLANE_LOOK_MS=400 \
    tools/headless.sh "$here/tools/self-update.sh" "$out" || status=$?
  cp "$dir/state/calls" "$out/calls" 2>/dev/null || true
  echo "self-update: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

# ---- inside the hidden session
dir=$UPDATE_INSIDE
out=$1
state=$dir/state
case "$HOME" in "$dir"/*) ;; *) echo "self-update: the home folder is not a scratch one"; exit 1 ;; esac
[ "$(command -v curl)" = "$dir/bin/curl" ] || { echo "self-update: curl is not the stand-in"; exit 1; }
failed=0
say() { echo "self-update: $*"; }
fail() { say "FAILED: $*"; failed=1; }

# install.sh's layout, in a folder with a space in its name; its installer is a stand-in that says what it was run
# with, and puts a "newer" program and version in place as the real one does
export XDG_DATA_HOME="$dir/my data" XDG_CACHE_HOME=$dir/cache
app="$XDG_DATA_HOME/omaplane-app"
mkdir -p "$app/program"
cp build/desk "$app/program/omaplane"
cp build/omarchy-menu.js "$app/program/"
ln -s "$here/../looks" "$app/looks"
echo 0.5.0 >"$app/program/version"
cat >"$app/program/install.sh" <<'INSTALL'
#!/usr/bin/env bash
cd "$(dirname "$0")"
echo "install.sh $* in $PWD" >>"$UPDATE_STATE/installed"
echo "omaplane (stand-in installer) is updating..."
sleep "$(cat "$UPDATE_STATE/install-takes" 2>/dev/null || echo 0)"
cp omaplane omaplane.new && mv omaplane.new omaplane
echo 0.6.0 >version
INSTALL

mkfifo "$dir/pointer.fifo"
"$out/pointer" <"$dir/pointer.fifo" &
pointer=$!
exec 3>"$dir/pointer.fifo"
desk=
trap 'kill $desk "$pointer" 2>/dev/null || true; wait $desk 2>/dev/null || true' EXIT

stop() { if [ -n "$desk" ]; then kill "$desk" 2>/dev/null && wait "$desk" 2>/dev/null || true; desk=; fi; }
# the installed copy, on the settings page of omaplane's updates
start() { # log, look, more --do ...
  log=$out/$1.log
  local look=$2
  shift 2
  stop
  (cd "$app/program" && exec ./omaplane --stats --do 'app.close console' --do "look $look" "$@" --do 'settings update') >"$log" 2>&1 &
  desk=$!
}
point() { echo "$*" >&3; sleep 0.07; }
click() { point "to $1 $2"; point down; point up; }
system() { grep "^system:" "$log" | tail -1; }
row() { system | grep -o "{$1 [^}]*}" || true; }
shows() { row "$1" | grep -cF -- "$2" || true; }
at() { system | grep -o "\[$1 [0-9]*,[0-9]*\]" | head -1 | sed 's/.* \([0-9]*\),\([0-9]*\)\]/\1 \2/'; }
press() {
  local x y
  read -r x y <<<"$(at "$1")"
  [ -n "${y:-}" ] || { fail "nothing called $1: $(system)"; return 0; }
  click "$x" "$y"
}
until_() { # what, wanted, command...
  local got=
  for _ in $(seq 100); do
    got=$("${@:3}")
    [ "$got" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: '$got', not '$2': $(system)"
}
looked() { grep -c '^curl ' "$state/calls" || true; }
said() { grep -c -- "$1" "$log" || true; }
shot() { point "to 1900 1060"; sleep 0.7; grim "$out/$1.png"; }
tag() { echo "https://github.com/bmaltais/omaplane/releases/tag/v$1" >"$state/latest"; }
look() { # what the made-up GitHub says ("": no network), what the version's row then says
  if [ -n "$1" ]; then echo "$1" >"$state/latest"; else rm -f "$state/latest"; fi
  local n
  n=$(looked)
  press set:key:omaplane.check
  until_ "one request more" "$((n + 1))" looked
  until_ "the answer '$2'" 1 shows omaplane.version "under <$2>"
}

# ---- the switch is off as shipped: nothing is asked
tag 0.6.0
start newer Glass
until_ "the version that runs" 1 shows omaplane.version 'says <0.5.0>'
until_ "not looked" 1 shows omaplane.version 'under <Not looked for a newer one yet>'
until_ "the switch is off" 1 shows app.update_check 'value 0 '
sleep 2
[ "$(looked)" = 0 ] || fail "something was asked without being told: $(cat "$state/calls")"
[ -z "$(row omaplane.update)" ] && [ -z "$(row omaplane.news)" ] || fail "an update offered before any look: $(system)"
shot glass-day-before

# ---- newer
press set:key:omaplane.check
until_ "a new version" 1 shows omaplane.version 'under <A new version: 0.6.0>'
until_ "Update is offered" 1 shows omaplane.update 'says <Update>'
until_ "and what is new" 1 shows omaplane.news 'says <What is new>'
grep -qxF 'curl -q -fsSLI --proto =https --proto-redir =https --max-time 10 -o /dev/null -w %{url_effective} https://github.com/bmaltais/omaplane/releases/latest' "$state/calls" || fail "curl was run otherwise: $(cat "$state/calls")"
shot glass-day-newer
press set:key:omaplane.news
until_ "the release's page is opened" 1 grep -cxF 'xdg-open https://github.com/bmaltais/omaplane/releases/tag/v0.6.0' "$state/calls"

[ "$(said 'omaplane 0.6.0 is out')" = 0 ] || fail "words over the page that says it"

# ---- the search has the same
log=$out/search.log
stop
(cd "$app/program" && exec ./omaplane --stats --do 'app.close console' --do 'look Glass' --do 'search on=on') >"$log" 2>&1 &
desk=$!
found() { grep "^search:" "$log" | tail -1 | grep -cF -- "$1" || true; }
until_ "the search is up" 1 found ' rows'
wtype -s 300 -d 20 'update omaplane'
until_ "Update omaplane is found first" 1 found 'chosen 0 [Update omaplane]'
shot search
start newer-again Glass
until_ "the page again" 1 shows omaplane.version 'under <A new version: 0.6.0>'

# ---- the same, older, rubbish, no network
look "https://github.com/bmaltais/omaplane/releases/tag/v0.5.0" "This is the newest release"
[ -z "$(row omaplane.update)" ] || fail "Update offered for the same version"
look "https://github.com/bmaltais/omaplane/releases/tag/v0.4.0" "Newer than the newest release, 0.4.0"
[ -z "$(row omaplane.update)" ] || fail "Update offered for an older version"
look '<html>sign in to the hotel</html>' "GitHub's answer could not be read"
look "https://github.com/bmaltais/omaplane/releases/tag/v1;touch $state/run" "GitHub's answer could not be read"
look "" "GitHub could not be reached"
[ ! -e "$state/run" ] || fail "an answer was run"
shot glass-day-no-network

# ---- a newer one again, by night and in Skylight
look "https://github.com/bmaltais/omaplane/releases/tag/v0.6.0" "A new version: 0.6.0"
start skylight-night Skylight --do 'night on=on'
until_ "what was found is kept" 1 shows omaplane.version 'under <A new version: 0.6.0>'
shot skylight-night
start skylight-day Skylight --do 'night on=off'
until_ "Skylight by day" 1 shows omaplane.version 'under <A new version: 0.6.0>'
shot skylight-day
start glass-night Glass --do 'night on=on'
until_ "Glass by night" 1 shows omaplane.version 'under <A new version: 0.6.0>'
shot glass-night
[ "$(looked)" = 7 ] || fail "asked $(looked) times, not 7: a start must not ask"

# ---- Update: the shipped installer, in a window here
ln -sfn stand-in "$dir/bin/tmux"
: >"$state/window"
echo 3 >"$state/install-takes"
start update Glass --do 'night on=off'
until_ "Update is there" 1 shows omaplane.update 'says <Update>'
press set:key:omaplane.update
until_ "it says it updates" 1 shows omaplane.update 'under <Updating in a terminal: answer what it asks there>'
sleep 1.5
shot update-window
press set:key:omaplane.update 2>/dev/null || true
until_ "installed, not yet started again" 1 shows omaplane.version 'under <0.6.0 is installed: restart omaplane to run it>'
until_ "the restart is offered" 1 said 'a new version of omaplane is ready'
[ "$(cat "$state/installed")" = "install.sh  in $app/program" ] || fail "the installer ran otherwise: $(cat "$state/installed" 2>/dev/null)"
[ -z "$(row omaplane.update)" ] || fail "Update still offered once installed"
shot update-done
echo 0.5.0 >"$app/program/version"
rm "$state/window" "$state/install-takes" "$dir/bin/tmux"

# ---- the daily switch
rm -f "$XDG_STATE_HOME/omaplane/release"
: >"$state/calls"
start daily Glass
until_ "the switch is there" 1 shows app.update_check 'value 0 '
sleep 1
[ "$(looked)" = 0 ] || fail "asked with the switch off"
press set:app.update_check
until_ "turned on, it looks" 1 looked
until_ "and finds" 1 shows omaplane.version 'under <A new version: 0.6.0>'
until_ "and says so in passing" 1 said 'omaplane 0.6.0 is out'
shot daily-told
until_ "what was found is kept" 1 grep -cxF 'told 0.6.0' "$XDG_STATE_HOME/omaplane/release"
start daily-again Glass
until_ "still on" 1 shows app.update_check 'value 1 '
sleep 2
[ "$(looked)" = 1 ] || fail "asked again within the day: $(looked)"
stop
sed -i 's/^checked .*/checked 1000/' "$XDG_STATE_HOME/omaplane/release"
start daily-next Glass
until_ "a day later it looks again" 2 looked
until_ "still on, a day later" 1 shows app.update_check 'value 1 '
until_ "the update row is there" 1 shows omaplane.update 'says <Update>'
sleep 0.5
press set:app.update_check
until_ "turned off" 1 shows app.update_check 'value 0 '

# ---- a build in its source folder
stop
: >"$state/calls"
log=$out/build.log
build/desk --stats --do 'app.close console' --do 'look Glass' --do 'settings update' >"$log" 2>&1 &
desk=$!
until_ "it says which it is" 1 shows omaplane.version 'says <Development build>'
until_ "and offers nothing" 1 shows omaplane.version 'no update is offered here'
for id in omaplane.check omaplane.update omaplane.news app.update_check; do
  [ -z "$(row $id)" ] || fail "a build offers $id"
done
shot build
[ "$(looked)" = 0 ] || fail "a build asked"
stop

if [ "$failed" = 0 ]; then say "ok"; fi
exit "$failed"
