#!/usr/bin/env bash
# The HUD's "AI models" tab by real pointer and keys, in one hidden session, against made-up commands:
# `omarchy-local-ai`, `omarchy` and `startdgx` stand-ins that keep a small state, one of their hosts never
# answering, and made-up usage records with a stand-in `omarchy-agent-usage-update`. The computer's own commands
# and records are hidden, the home and the state folder are scratch folders and there is no network, so that no
# real model, machine or account can be reached. Checked: the closed tab and its mark, what is asked while closed,
# open, what runs on top, the sections folding by click and by keys with one open at a time, the movement of one as
# it opens, a start that goes from Starting to Running, a stop, a stop on another host, a start that fails, the
# keys, the subscriptions' lines and their update, Esc, that nothing is asked and no picture drawn once all is
# still, a long list that keeps its height, the setting that hides it, and in Skylight the chip on the taskbar and
# the pane it opens over it. With a look with keys, Glass and Skylight: what a running model offers, each by the
# exact command it runs, and no agent on a computer that is not paired. Pictures by day and by night.
#   tools/models-tab.sh [OUT] [PART...]   PART: tab (the tab itself), accounts, actions; without one, all
# shellcheck disable=SC2329
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
here=$PWD

agents=(omarchy-agent-account-add omarchy-default-agent omarchy-agent-account-use omarchy-agent-account-rename
  omarchy-agent-account-remove omarchy-agent xdg-terminal-exec xdg-open)

# ---- outside: the real commands out of reach
if [ -z "${MODELS_INSIDE:-}" ]; then
  for part in "${@:2}"; do
    case "$part" in tab | accounts | actions) ;; *) echo "models tab: no part $part"; exit 2 ;; esac
  done
  out=$(realpath -m "${1:-$(fresh_out models-tab)}")
  rm -rf "$out"
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer"
  dir=$(mktemp -d /tmp/desk-models.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  hide=()
  names=(omarchy-local-ai omarchy omarchy-models startdgx omarchy-default-agent)
  for at in /usr/bin/omarchy-agent* /usr/local/bin/omarchy-agent*; do
    if [ -e "$at" ]; then names+=("$(basename "$at")"); fi
  done
  for name in "${names[@]}"; do
    for at in "/usr/bin/$name" "/usr/local/bin/$name"; do
      if [ -e "$at" ] && [ ! -L "$at" ]; then hide+=(--ro-bind /dev/null "$at"); fi
    done
  done
  [ -d /usr/share/omarchy-local-ai ] && hide+=(--tmpfs /usr/share/omarchy-local-ai)
  [ -d /usr/share/omarchy/bin ] && hide+=(--tmpfs /usr/share/omarchy/bin)
  state=${XDG_STATE_HOME:-$HOME/.local/state}
  for at in "$HOME/omarchy" "$HOME/.config/omarchy" "$HOME/.config/startdgx" "$HOME/.ssh" "$HOME/.claude" "$HOME/.codex" \
    "$state/omarchy" "$HOME/.local/state/omarchy"; do
    [ -d "$at" ] && hide+=(--tmpfs "$at")
  done
  start=$SECONDS
  status=0
  timeout 500 bwrap --dev-bind / / "${hide[@]}" --unshare-net --unshare-pid --proc /proc --die-with-parent \
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY MODELS_INSIDE="$dir" "$here/tools/models-tab.sh" "$out" "${@:2}" || status=$?
  echo "models tab: in $((SECONDS - start)) s, pictures in $out"
  exit "$status"
fi

dir=$MODELS_INSIDE
out=$1

# ---- inside, first: the stand-ins, then the hidden session
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  mkdir -p "$dir/bin" "$dir/home" "$dir/state"
  : >"$dir/calls"
  # made-up usage records, written an hour ago
  records=$dir/xdg/omarchy/agents/usage
  mkdir -p "$records"
  now=$(date +%s)
  at() { date -u -d "@$((now + $1))" +%Y-%m-%dT%H:%M:%S.000000+00:00; }
  cat >"$records/claude.json" <<EOF
{"id": "claude", "name": "Plain Agent", "tierLabel": "max 20x", "updatedAt": "$(at -3600)", "limits": [
  {"label": "Session (5h)", "percent": 0.26, "resetsAt": "$(at 7830)"}, {"label": "Weekly", "percent": 0.85, "resetsAt": "$(at 273900)"}]}
EOF
  cat >"$records/codex.json" <<EOF
{"id": "codex", "name": "Twin", "updatedAt": "$(at -3600)", "limits": [], "accounts": [
  {"id": "main", "label": "Main", "active": true, "primary": true, "email": "nobody@example.com", "plan": "plus", "limits": [{"label": "Weekly", "percent": 0.41, "resetsAt": "$(at 90000)"}]},
  {"id": "work", "label": "Work", "email": "nobody@example.org", "plan": "team", "usageStatusText": "Sign-in expired", "stale": true,
   "limits": [{"label": "Weekly", "percent": 0.07, "resetsAt": ""}]}]}
EOF
  cat >"$records/grok.json" <<EOF
{"id": "grok", "name": "Old Figures", "tierLabel": "Pro", "updatedAt": "$(at -3600)", "limitsStale": true,
 "limitsFetchedAt": $(((now - 10830) * 1000)), "limits": [{"label": "Monthly", "percent": 0.62, "resetsAt": "$(at 1040000)"}]}
EOF
  cat >"$records/openrouter.json" <<EOF
{"id": "openrouter", "name": "Prepaid Router", "tierLabel": "Prepaid", "updatedAt": "$(at -3600)", "limits": [],
 "balance": {"remaining": 12.4, "funded": 50, "currency": "USD"}}
EOF
  echo '{"id": "none", "name": "Never Signed In", "ready": false, "tierLabel": "", "limits": []}' >"$records/none.json"
  cat >"$dir/bin/omarchy-agent-usage-update" <<'UPDATE'
#!/usr/bin/env bash
# the stand-in writes one record anew, after a while
echo "omarchy-agent-usage-update $*" >>"$MODELS_STATE/../calls"
file=$XDG_STATE_HOME/omarchy/agents/usage/claude.json
sleep 2
sed "s/\"percent\": 0.26/\"percent\": 0.31/; s/\"updatedAt\": \"[^\"]*\"/\"updatedAt\": \"$(date -u +%Y-%m-%dT%H:%M:%SZ)\"/" "$file" >"$file.new"
mv "$file.new" "$file"
UPDATE
  chmod +x "$dir/bin/omarchy-agent-usage-update"
  cat >"$dir/bin/stand-in" <<'STAND'
#!/usr/bin/env bash
# omarchy-local-ai, omarchy and startdgx of a made-up world, by the name it is called
state=$MODELS_STATE
me=$(basename "$0")
echo "$me $*" >>"$state/../calls"
unit() { cat "$state/$1" 2>/dev/null || echo inactive; }
model() { # recipe name kind fits reason
  local shared=false update=null
  if [ -e "$state/shared-$1" ]; then shared=true; fi
  if [ -e "$state/update-$1" ]; then update='{"image": true, "download_bytes": null}'; fi
  printf '"%s": {"recipe": "%s", "name": "%s", "kind": "%s", "unit": "%s", "fits": %s, "fit_reason": "%s", "error": "", "shared": %s, "update": %s}' \
    "$1" "$1" "$2" "$3" "$(unit "$1")" "$4" "$5" "$shared" "$update"
}
change() { # recipe verb
  if [ "$1" = picture-maker ]; then
    sleep 1
    echo "Loading the weights"
    echo "Error: the image is missing" >&2
    exit 1
  fi
  if [ "$2" = start ]; then
    echo activating >"$state/$1"
    sleep 3
    echo active >"$state/$1"
  else
    echo deactivating >"$state/$1"
    sleep 2
    echo inactive >"$state/$1"
  fi
}
case "$me $1" in
  "omarchy-local-ai status")
    printf '{"models": {%s, %s, %s, %s}, "vram_free_gib": 15.4, "vram_total_gib": 24.0}\n' \
      "$(model big-thinker 'Big Thinker 70B' text false 'Needs 48.0 GiB GPU memory (only 15.4 GiB free)')" \
      "$(model picture-maker 'Picture Maker XL' image true '')" \
      "$(model small-talker 'Small Talker 4B' text true '')" \
      "$(model tiny-voice 'Tiny Voice' voice true '')"
    ;;
  "omarchy models") change "$3" "$2" ;;
  "omarchy-models share")
    if [ "${3:-}" = --off ]; then rm -f "$state/shared-$2"; else : >"$state/shared-$2"; fi
    ;;
  "omarchy-models update") rm -f "$state/update-$3" ;;
  "omarchy-models logs") echo "a made-up log" ;;
  "omarchy-models network") ;;
  "startdgx hosts") echo '{"someone@crunchbox": {}, "someone@sleepybox": {}}' ;;
  "startdgx status")
    host=${*: -1}
    if [ "$host" = someone@sleepybox ]; then exec sleep 100; fi
    more=
    if [ -e "$state/many" ]; then
      for n in $(seq 30); do more="$more, $(model "spare-$n" "Spare Model $n" text true '')"; done
    fi
    printf '{"models": {%s, %s%s}, "ram_available_gib": 91.6, "ram_total_gib": 121.6}\n' \
      "$(model giant-coder 'Giant Coder 120B with a name long enough to be cut' text true '')" \
      "$(model far-seer 'Far Seer 27B' text true '')" "$more"
    ;;
  "startdgx start" | "startdgx stop") change "$3" "$2" ;;
  *) echo "Error: the stand-in knows no $me $*" >&2; exit 1 ;;
esac
STAND
  chmod +x "$dir/bin/stand-in"
  for name in omarchy-local-ai omarchy omarchy-models startdgx; do ln -s stand-in "$dir/bin/$name"; done
  for name in "${agents[@]}"; do cp "$here/tools/agents-standins.sh" "$dir/bin/$name"; done
  echo claude >"$dir/state/default"
  echo active >"$dir/state/far-seer"
  unset OMARCHY_PATH
  export HOME=$dir/home XDG_STATE_HOME=$dir/xdg PATH="$dir/bin:$PATH" MODELS_STATE=$dir/state
  case "$HOME:$XDG_STATE_HOME" in "$dir"/*:"$dir"/*) ;; *) echo "models tab: the home or state folder is not a scratch one"; exit 1 ;; esac
  # proof that only the stand-ins can be reached
  for name in omarchy-local-ai omarchy omarchy-models startdgx omarchy-agent-usage-update "${agents[@]:0:6}"; do
    [ "$(command -v "$name")" = "$dir/bin/$name" ] || { echo "models tab: $name is not the stand-in"; exit 1; }
    for at in $(type -ap "$name" | tail -n +2); do
      if [ -s "$at" ] && [ -x "$at" ]; then echo "models tab: the real $at can be run"; exit 1; fi
    done
  done
  status=0
  OMAPLANE_MODELS=1 timeout 490 tools/headless.sh "$here/tools/models-tab.sh" "$out" "${@:2}" || status=$?
  cp "$dir/calls" "$out/calls"
  exit "$status"
fi

# ---- inside the hidden session
failed=0
say() { echo "models tab: $*"; }
fail() { say "FAILED: $*"; failed=1; }
parts=" ${*:2} "
wants() { [ -z "${parts// /}" ] || [[ $parts == *" $1 "* ]]; }
log=$out/desk.log
export XDG_CACHE_HOME=$dir/cache
# the hidden session has a state folder of its own: the made-up records go there
case "$XDG_STATE_HOME" in "$XDG_RUNTIME_DIR"/*) ;; *) echo "models tab: the state folder is not the session's own"; exit 1 ;; esac
mkdir -p "$XDG_STATE_HOME/omarchy/agents"
cp -R "$dir/xdg/omarchy/agents/usage" "$XDG_STATE_HOME/omarchy/agents/"

mkfifo "$dir/pointer.fifo"
"$out/pointer" <"$dir/pointer.fifo" &
pointer=$!
exec 3>"$dir/pointer.fifo"
build/desk --stats --check-views --do 'app.close console' >"$log" 2>&1 &
desk=$!
trap 'kill "$desk" "$pointer" 2>/dev/null || true; wait "$desk" 2>/dev/null || true' EXIT

point() { echo "$*" >&3; sleep 0.07; }
click() { point "to $1 $2"; point down; point up; }
key() { wtype -s 100 -d 20 "$@"; }
tab() { grep "^models:" "$log" | tail -1; }
has() { tab | grep -cF -- "$1" || true; }
until_() { # what, wanted, command...
  local got=
  for _ in $(seq 80); do
    got=$("${@:3}")
    [ "$got" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: '$got', not '$2': $(tab)"
}
# where the key of the model whose name starts so is
keyed() { tab | grep -o "\[$1[^]]*\]" | head -1 | grep -o '[0-9]*,[0-9]*]' | tr ',]' '  '; }
# where the heading of the section of that name is
headed() { tab | grep -o "{$1;[^}]*}" | head -1 | grep -o '[0-9]*,[0-9]*}' | tr ',}' '  '; }
press_key() {
  local x y
  read -r x y <<<"$(keyed "$1")"
  [ -n "${y:-}" ] || { fail "no key for $1: $(tab)"; return 0; }
  click "$x" "$y"
}
# a section's heading is pressed, and the movement waited for
fold() {
  local x y
  read -r x y <<<"$(headed "$1")"
  [ -n "${y:-}" ] || { fail "no heading for $1: $(tab)"; return 0; }
  click "$x" "$y"
  sleep 0.1
  still
}
still() { until_ "it comes to rest" 1 has ' stir 1.0 '; }
# how a section stands: open or shut
stands() { tab | grep -o "{$1;[^}]*}" | grep -o 'open\|shut' || true; }
opened() { # the one that is open, of those named
  local n out=
  for n in Subscriptions 'This computer' crunchbox sleepybox; do
    [ "$(stands "$n")" = open ] && out="$out$n,"
  done
  echo "$out"
}
tall() { tab | sed -n 's/.* panel [0-9]*,[0-9]*,[0-9]*,\([0-9]*\).*/\1/p'; }
scrolled() { tab | sed -n 's/.* scroll \([0-9]*\) of .*/\1/p'; }
asked() { grep -c "$1" "$dir/calls" || true; }
# the taskbar's line, x y of its piece $1, and whether the chip is there
docked() { grep "^dock:" "$log" | tail -1; }
piece() { docked | grep -o "{$1 [0-9]*,[0-9]*" | grep -o '[0-9]*,[0-9]*' | tr ',' ' '; }
has_key() { docked | grep -cF '{models ' || true; }
# the pane's left edge, width and foot
lies() { tab | sed -n 's/.* panel \([0-9]*\),\([0-9]*\),\([0-9]*\),\([0-9]*\) .*/\1 \2 \3 \4/p' | awk '{ print $1 "," $3 "," $2 + $4 }'; }
# the desk's processor time so far, in hundredths of a second
ticks() { awk '{ print $14 + $15 }' "/proc/$desk/stat"; }
shot() { sleep 0.5; grim "$out/$1.png"; }

until_ "the closed tab" 1 has 'shown true t 1.0 '
until_ "this computer asked once at the start" 1 asked 'omarchy-local-ai status'
[ "$(asked startdgx)" = 0 ] || fail "hosts asked while closed"
read -r px pw <<<"$(tab | sed -n 's/.* panel \([0-9]*\),[0-9]*,\([0-9]*\),.*/\1 \2/p')"
x=$((px + pw / 2))
point "to 700 600"
shot closed-idle

if wants tab; then
  [ "$(asked omarchy-agent-usage)" = 0 ] || fail "usage updated while closed"
  click "$x" 12
  until_ "it opens" 1 has 'open true far 1.0 '
  until_ "this computer's models" 1 has '[Small Talker 4B; Text; Start '
  until_ "what runs on the other host has a card, while one never answers" 1 has '[Far Seer 27B; crunchbox · Running; Stop '
  until_ "the silent one is still asked" 1 has '{sleepybox; Asking…; shut'
  [ "$(opened)" = 'This computer,' ] || fail "at first open: $(opened) $(tab)"
  [ "$(has '[Big Thinker 70B; Does not fit · needs 48.0 GiB; ')" = 1 ] || fail "no reason for what does not fit: $(tab)"
  [ "$(has '{This computer; 15 GiB free; open')" = 1 ] && [ "$(has '{crunchbox; 1 running · 92 GiB free; shut')" = 1 ] || fail "headings: $(tab)"
  until_ "the fullest limit on the shut subscriptions" 1 has '{Subscriptions; 85 % high; shut'
  [ "$(has 'Plain Agent')" = 0 ] || fail "a shut section shows its lines: $(tab)"
  until_ "old figures are written anew" 1 asked omarchy-agent-usage-update
  sleep 3
  point "to 700 600"
  shot first-open

  fold Subscriptions
  [ "$(opened)" = 'Subscriptions,' ] || fail "one open at a time: $(opened)"
  [ "$(has '<Plain Agent; Max 20x default ')" = 1 ] || fail "the default agent is not marked: $(tab)"
  [ "$(has '(Session; 31 %; 2 h')" = 1 ] || fail "a plan and its windows: $(tab)"
  [ "$(has '(Weekly; 85 %; 3 d 4 h high)')" = 1 ] || fail "not marked: $(tab)"
  [ "$(has '(Weekly; 41 %; 1 d')" = 1 ] && [ "$(has '(Weekly; 7 %; ) {Figures')" = 0 ] && [ "$(has '[Sign in again; key ')" = 1 ] || fail "accounts: $(tab)"
  [ "$(has '(Monthly; 62 %; 12 d')" = 1 ] && [ "$(has '{Figures from 3 h ago}')" = 1 ] || fail "stale: $(tab)"
  [ "$(has "(Balance; ; \$12.40 left)")" = 1 ] || fail "the balance: $(tab)"
  [ "$(has 'Never Signed In')" = 0 ] && [ "$(has '@')" = 0 ] || fail "shows what it should not: $(tab)"
  [ "$(grep -c -- --force "$dir/calls" || true)" = 0 ] || fail "updated by force"
  point "to 700 600"
  shot subscriptions
  fold crunchbox
  [ "$(opened)" = 'crunchbox,' ] || fail "one open at a time: $(opened)"
  [ "$(has '[Giant Coder 120B')" = 1 ] || fail "the host's lines: $(tab)"
  point "to 700 600"
  shot remote-open
  fold crunchbox
  [ "$(opened)" = '' ] || fail "a press on the open one shuts it: $(opened)"
  point "to 700 600"
  shot all-shut
  fold 'This computer'
  [ "$(opened)" = 'This computer,' ] || fail "not open again: $(opened)"

  read -r kx ky <<<"$(keyed "Small Talker")"
  point "to $((kx - 120)) $ky"
  shot pointed
  read -r kx ky <<<"$(keyed "Big Thinker")"
  click "$((kx - 40))" "$ky"
  shot pointed-no-key
  press_key "Small Talker"
  until_ "it says it starts, its key at rest" 1 has '[Small Talker 4B; This computer · Starting…; Stop rests '
  still
  point "to 700 600"
  shot starting
  press_key "Small Talker"
  until_ "and then that it runs" 1 has '[Small Talker 4B; This computer · Running; Stop '
  [ "$(asked 'omarchy models start small-talker')" = 1 ] || fail "started $(asked 'omarchy models start') times"
  [ "$(asked 'stop small-talker')" = 0 ] || fail "a resting key stopped something"
  [ "$(asked 'start big-thinker')" = 0 ] || fail "a line with no key started something"
  [ "$(has '[Small Talker 4B; Running; Stop ')" = 1 ] || fail "what runs is not in its computer's list: $(tab)"
  point "to 700 600"
  shot running
  press_key "Small Talker"
  until_ "it says it stops" 1 has '[Small Talker 4B; This computer · Stopping…; Stop rests '
  until_ "and then that it is stopped" 1 has '[Small Talker 4B; Text; Start '
  press_key "Picture Maker"
  until_ "a start that fails says why" 1 has '[Picture Maker XL; Image; Failed: the image is missing; Start '
  [ "$(has '1 failed')" = 1 ] || fail "the heading does not say so: $(tab)"
  point "to 700 600"
  shot failed
  press_key "Far Seer"
  until_ "a stop on the other host" 1 asked 'startdgx stop someone@crunchbox far-seer'
  until_ "its card goes" 0 has '{Running}'

  # the keys: the first arrow shows where they are, on the first heading; then down to the voice model
  key -k Down -k Down -k Down -k Down -k Down -k Down
  still
  [ "$(has '[Tiny Voice; Voice; Start keys ')" = 1 ] || fail "the keys are not on the voice model: $(tab)"
  shot keys
  key -k Return
  until_ "Enter presses the key of the line the keys are on, which they stay with" 1 has '[Tiny Voice; Running; Stop keys '
  # up to the subscriptions' heading: Right opens, Left shuts, and Enter both
  for _ in 1 2 3 4 5; do key -k Up; done
  key -k Right
  still
  [ "$(opened)" = 'Subscriptions,' ] || fail "Right does not open: $(opened)"
  key -k Left
  still
  [ "$(opened)" = '' ] || fail "Left does not shut: $(opened)"
  key -k Down
  key -k Return
  still
  [ "$(opened)" = 'This computer,' ] || fail "Enter does not open: $(opened)"
  key -k Down
  key -k Left
  still
  [ "$(opened)" = '' ] && [ "$(has '{This computer; 1 running · 1 failed high; shut keys')" = 1 ] || fail "Left on a line does not shut its section: $(tab)"
  shot keys-heading
  key -k Right
  still
  point "to 700 600"
  was=$(ticks)
  reads=$(asked status)
  sleep 10
  say "processor open: $(($(ticks) - was)) hundredths of a second in 10 s, $(($(asked status) - reads)) reads"
  until_ "the host that never answers is given up" 1 has '{sleepybox; Does not answer; shut'
  shot silent
  # at rest nothing is drawn but for what a minute that passes changes
  sleep 1
  frames=$(grep -c '^frame ' "$log")
  sleep 6
  drawn=$(($(grep -c '^frame ' "$log") - frames))
  say "pictures drawn at rest with the tab open: $drawn in 6 s"
  [ "$drawn" -le 2 ] || fail "drawn at rest: $drawn pictures in 6 s"
  key -k Escape
  until_ "Esc closes" 0 has ' open true '
  point "to 700 600"
  until_ "closed, the mark of a running model" 1 has 'lit true'
  shot closed-running
  before=$(asked status)
  was=$(ticks)
  sleep 7
  [ "$(asked status)" = "$before" ] || fail "asked while closed: $before, then $(asked status)"
  say "processor closed: $(($(ticks) - was)) hundredths of a second in 7 s"
  [ $(($(ticks) - was)) -lt 100 ] || fail "busy while closed"
  click "$x" 12
  until_ "it opens again" 1 has 'open true far 1.0 '
  [ "$(opened)" = 'This computer,' ] || fail "what was open is not remembered: $(opened)"
  key -k Escape
  until_ "closed" 0 has ' open true '

  # a section on its way: a slow flight, and pictures of it
  kill "$desk" && wait "$desk" 2>/dev/null || true
  log=$out/desk-slow.log
  build/desk --stats --check-views --do 'app.close console' --do 'setting.set app.flight 1' >"$log" 2>&1 &
  desk=$!
  until_ "the closed tab, slow" 1 has 'shown true t 1.0 '
  click "$x" 12
  until_ "open, slowly" 1 has 'open true far 1.0 '
  until_ "and its headings" 1 has '{Subscriptions; '
  until_ "and what runs" 1 has '[Tiny Voice; '
  sleep 1
  read -r hx hy <<<"$(headed Subscriptions)"
  point "to $hx $hy"
  point down
  point up
  for n in 1 2 3 4 5 6; do
    grim "$out/moving-$n.png"
    sleep 0.07
  done
  still
  [ "$(grep -c ' stir 0\.' "$log")" != 0 ] || fail "no movement was seen on its way"

  # with reduced motion all is where it goes at once
  kill "$desk" && wait "$desk" 2>/dev/null || true
  log=$out/desk-reduced.log
  build/desk --stats --check-views --do 'app.close console' --do 'setting.set app.reduced 1' >"$log" 2>&1 &
  desk=$!
  until_ "the closed tab, with reduced motion" 1 has 'shown true t 1.0 '
  click "$x" 12
  until_ "it is open" 1 has 'open true far 1.0 '
  until_ "and lists what runs" 1 has '[Tiny Voice; '
  fold Subscriptions
  [ "$(opened)" = 'Subscriptions,' ] || fail "with reduced motion: $(opened)"
  [ "$(grep -c ' stir 0\.' "$log")" = 0 ] || fail "it moved, with reduced motion"

  # by night
  kill "$desk" && wait "$desk" 2>/dev/null || true
  log=$out/desk-night.log
  build/desk --stats --check-views --do 'app.close console' --do 'night on' >"$log" 2>&1 &
  desk=$!
  until_ "the closed tab by night" 1 has 'shown true t 1.0 '
  until_ "and its mark" 1 has 'lit true'
  point "to 700 600"
  shot night-closed
  click "$x" 12
  until_ "open by night" 1 has 'open true far 1.0 '
  [ "$(asked omarchy-agent-usage-update)" = 1 ] || fail "fresh figures were updated"
  until_ "with its models" 1 has '[Small Talker 4B;'
  until_ "and what runs" 1 has '[Tiny Voice; '
  point "to 700 600"
  shot night-open
  read -r kx ky <<<"$(keyed "Small Talker")"
  point "to $((kx - 120)) $ky"
  shot night-pointed
  fold Subscriptions
  point "to 700 600"
  shot night-subscriptions

  # a list longer than the window: the wheel over it goes through it, and Down brings the keys' line into sight
  # (without the subscriptions, which would take the room of the lines looked for)
  rm "$XDG_STATE_HOME"/omarchy/agents/usage/*.json
  until_ "no subscription, no section" 0 has '{Subscriptions; '
  touch "$dir/state/many"
  until_ "the other host's heading" 1 has '{crunchbox; '
  fold crunchbox
  until_ "a long list" 1 has '[Spare Model 3;'
  [ "$(scrolled)" = 0 ] || fail "not at the top: $(tab)"
  read -r kx ky <<<"$(keyed "Spare Model 3")"
  point "to $((kx - 150)) $ky"
  for _ in 1 2 3; do point "wheel -1"; done
  until_ "the wheel scrolls it, by px" 156 scrolled
  still
  point "to 700 600"
  shot long
  point "to $((kx - 150)) $ky"
  # as high wherever it is scrolled to, though its lines are not, and on the way
  steady=$(tall)
  for step in '-1 208' '-1 260' '1 208' '1 156' '1 104' '1 52' '1 0'; do
    point "wheel ${step% *}"
    [ "$(tall)" = "$steady" ] || fail "on the way to ${step#* } it is $(tall) high, not $steady"
    until_ "scrolled to ${step#* }" "${step#* }" scrolled
    still
    [ "$(tall)" = "$steady" ] || fail "at ${step#* } it is $(tall) high, not $steady"
  done
  [ "$(has '[Spare Model 30;')" = 0 ] || fail "the list is not long: $(tab)"
  for _ in $(seq 40); do wtype -d 10 -k Down; done
  still
  until_ "the keys bring the last into sight" 1 has '{sleepybox; '
  [ "$(has '[Spare Model 30;')" = 1 ] || fail "not at the end: $(tab)"
  point "to 700 600"
  shot long-end
  key -k Escape
  until_ "closed again" 0 has ' open true '

  # without the tools for models: the tab is there for the subscriptions alone
  kill "$desk" && wait "$desk" 2>/dev/null || true
  log=$out/desk-usage.log
  rm "$dir/bin/omarchy-local-ai" "$dir/bin/startdgx"
  cp "$dir"/xdg/omarchy/agents/usage/*.json "$XDG_STATE_HOME/omarchy/agents/usage/"
  build/desk --stats --check-views --do 'app.close console' >"$log" 2>&1 &
  desk=$!
  until_ "a tab for the subscriptions alone" 1 has 'shown true t 1.0 '
  click "$x" 12
  until_ "which shows them, open" 1 has '{Subscriptions; 85 % high; open'
  until_ "and their plans" 1 has '<Plain Agent; Max 20x'
  [ "$(has '{This computer')" = 0 ] && [ "$(has 'No machine')" = 0 ] || fail "machines without tools: $(tab)"
  point "to 700 600"
  shot usage-alone
  ln -s stand-in "$dir/bin/omarchy-local-ai"
  ln -s stand-in "$dir/bin/startdgx"

  # Skylight: the chip is on the taskbar, left of network and sound, and what it opens is a pane over the bar
  for n in off on; do
    kill "$desk" && wait "$desk" 2>/dev/null || true
    log=$out/desk-skylight-$n.log
    build/desk --stats --check-views --do 'app.close console' --do 'look Skylight' --do "night $n" >"$log" 2>&1 &
    desk=$!
    until_ "Skylight's key on the bar" 1 has_key
    [ "$(piece models | cut -d' ' -f1)" -lt "$(piece quick | cut -d' ' -f1)" ] || fail "the chip is not left of network and sound: $(docked)"
    [ "$(has 'shown true')" = 0 ] || fail "a tab beside a bar that has the key: $(tab)"
    point "to 700 600"
    shot "skylight-closed-$n"
    read -r bx by <<<"$(piece models)"
    click "$bx" "$by"
    until_ "its key opens the pane" 1 has 'open true far 1.0 '
    until_ "with what runs" 1 has '[Tiny Voice; '
    still
    # 360 wide, 12 from the right edge and over the bar of 48
    until_ "where it lies" 1548,360,1020 lies
    point "to 700 600"
    shot "skylight-open-$n"
    was=$(tall)
    fold Subscriptions
    [ "$(opened)" = 'Subscriptions,' ] || fail "Skylight, one open at a time: $(opened)"
    [ "$(tall)" -gt "$was" ] || fail "the pane does not grow with its lines: $was, then $(tall)"
    [ "$(lies)" = 1548,360,1020 ] || fail "its foot moved as a section opened: $(tab)"
    point "to 700 600"
    shot "skylight-subscriptions-$n"
    key -k Escape
    until_ "Esc closes the pane" 0 has ' open true '
    until_ "and it goes" 0 has 'shown true'
    click "$bx" "$by"
    until_ "its key opens it again" 1 has 'open true far 1.0 '
    click "$bx" "$by"
    until_ "and closes it" 0 has 'shown true'
    click "$bx" "$by"
    until_ "open once more" 1 has 'open true far 1.0 '
    click 700 600
    until_ "a press beside closes it" 0 has 'shown true'
    # closed it draws nothing but for what a minute that passes changes
    sleep 1
    frames=$(grep -c '^frame ' "$log")
    sleep 3
    [ $(($(grep -c '^frame ' "$log") - frames)) -le 2 ] || fail "drawn with the pane closed"
  done
fi

# adding, the default agent and the accounts (agents_run.blood), in Skylight and in Glass, by day and by night
# the middle of the key or line whose words are these
spot() { tab | grep -oE "$1[^]>}]*[]>}]" | head -1 | grep -oE '[0-9]+,[0-9]+' | tail -1 | tr ',' ' '; }
tap() {
  local x y
  read -r x y <<<"$(spot "$1")"
  [ -n "${y:-}" ] || { fail "nothing to press for $1: $(tab)"; return 0; }
  click "$x" "$y"
  sleep 0.2
  still
  point "to 700 600"
}
topped() { grep "^top:" "$log" | tail -1 | grep -cF '[models ' || true; }
secret=sk-made-up-0123456789
echo active >"$dir/state/far-seer"
if wants accounts; then
  for look in Skylight Glass; do
    for n in off on; do
      kill "$desk" && wait "$desk" 2>/dev/null || true
      log=$out/desk-agents-$look-$n.log
      echo claude >"$dir/state/default"
      : >"$dir/calls"
      build/desk --stats --check-views --do 'app.close console' --do "look $look" --do "night $n" >"$log" 2>&1 &
      desk=$!
      if [ "$look" = Skylight ]; then
        until_ "Skylight's key on the bar" 1 has_key
        read -r bx by <<<"$(piece models)"
      else
        until_ "Glass's key on the top bar" 1 topped
        bx=$(($(grep "^top:" "$log" | tail -1 | grep -o '\[models [0-9]*' | grep -o '[0-9]*$') + 7)) by=15
      fi
      click "$bx" "$by"
      until_ "$look: it opens" 1 has 'open true far 1.0 '
      until_ "$look: with the key that adds" 1 has '{key + '
      until_ "$look: and the subscriptions" 1 has '{Subscriptions; '
      still
      fold crunchbox
      until_ "$look: a model running on another computer is in that one's list, switched on" 1 has '[Far Seer 27B; Running; Stop '
      point "to 700 600"
      shot "$look-$n-0-switches"
      if [ "$look $n" = "Glass on" ]; then
        read -r sx sy <<<"$(keyed 'Far Seer 27B; Running')"
        [ -n "${sy:-}" ] || fail "no switch on the running model: $(tab)"
        click "${sx:-0}" "${sy:-0}"
        until_ "its switch stops it, there" 1 asked 'startdgx stop someone@crunchbox far-seer'
        until_ "and then it is off" 1 has '[Far Seer 27B; Text; Start '
        point "to 700 600"
        shot "$look-$n-0-switched-off"
      fi
      [ "$(stands Subscriptions)" = open ] || fold Subscriptions
      point "to 700 600"
      shot "$look-$n-1-subscriptions"
      tap '<Twin · Work; Team'
      until_ "$look: a line's keys" 1 has '[Forget; key '
      shot "$look-$n-2-keys"
      tap '\[Default; key'
      until_ "$look: the default is chosen" 1 asked 'omarchy-default-agent --select codex'
      [ "$(asked 'omarchy-agent-account-use codex work')" = 1 ] || fail "the account was not taken into use"
      tap '<Twin · Main; Plus'
      read -r ax ay <<<"$(spot '\[Open; key')"
      # no `tap`: the pane closes for the window
      click "$ax" "$ay"
      until_ "$look: it opens in a terminal" 1 asked 'omarchy-agent --inline --agent codex --cli'
      until_ "$look: the pane is gone for the window" 0 has 'open true'
      sleep 1
      point "to $bx $by"
      click "$bx" "$by"
      until_ "$look: open again" 1 has 'open true far 1.0 '
      still
      tap '<Twin · Main; Plus'
      tap '\[Forget; key'
      sleep 0.6
      shot "$look-$n-3-forget"
      [ "$(asked omarchy-agent-account-remove)" = 0 ] || fail "forgotten before it was agreed to"
      key -k Return
      sleep 0.5
      [ "$(asked omarchy-agent-account-remove)" = 0 ] || fail "Enter on the question's chosen key forgot it"
      has 'open true' >/dev/null
      [ "$(has 'open true far 1.0 ')" = 1 ] || { click "$bx" "$by"; until_ "$look: open after the question" 1 has 'open true far 1.0 '; }
      still
      tap '\{key \+'
      until_ "$look: the choice" 1 has '[Grok; Sign in '
      [ "$(has '[Claude; Add account ')" = 1 ] || fail "not told that it is a further account: $(tab)"
      shot "$look-$n-4-add"
      tap '\[Grok; Sign in'
      until_ "$look: a code to confirm" 1 has '{code ABCD-1234}'
      [ "$(has '[Open page; key ')" = 1 ] && [ "$(has '[Stop; key ')" = 1 ] || fail "keys of the sign-in: $(tab)"
      [ "$(asked xdg-open)" = 0 ] || fail "a page was opened without a press"
      shot "$look-$n-5-code"
      tap '\[Open page; key'
      until_ "$look: the page" 1 asked 'xdg-open https://example.com/sign-in'
      tap '\[Stop; key'
      until_ "$look: the sign-in is stopped" 1 asked '^stopped grok'
      until_ "$look: and back at the sections" 1 has '{key + '
      [ "$(has '{Subscriptions; ')" = 1 ] || tap '\{key Back'
      until_ "$look: sections again" 1 has '{Subscriptions; '
      tap '\{key \+'
      # the last of the choices is out of sight: the wheel reaches it
      point "to $((x)) 300"
      read -r ax ay <<<"$(spot '\[Claude; Add')"
      point "to $ax $ay"
      for _ in $(seq 12); do point "wheel -1"; done
      still
      tap '\[OpenRouter; Paste'
      until_ "$look: a field for the key" 1 has '{field API key: }'
      # typed in Skylight, pasted in Glass, as a key usually comes
      if [ "$look" = Skylight ]; then
        wtype -d 10 "$secret"
      else
        wl-copy --foreground -- "$secret" &
        copier=$!
        sleep 0.5
        wtype -M ctrl -k v -m ctrl
      fi
      until_ "$look: dots" 1 has "{field API key: •••••••••••••••••••••}"
      point "to 700 600"
      shot "$look-$n-6-key"
      key -k Return
      until_ "$look: the key has arrived" 1 asked "given ${#secret} characters"
      until_ "$look: signed in, back at the sections" 1 has '{Subscriptions; '
      if [ "$look" = Glass ]; then kill "$copier" 2>/dev/null || true; fi
      ! grep -rlF -- "$secret" "$log" "$dir/calls" "$dir/state" "$XDG_STATE_HOME" "$XDG_CONFIG_HOME" 2>/dev/null | grep . || fail "the key was written somewhere"
      # once: a further account with its name, a new name, and a lapsed sign-in renewed, whose link is only copied
      if [ "$look-$n" = Skylight-off ]; then
        until_ "back at the sections" 1 has '{key + '
        tap '<Twin · Main; Plus'
        tap '\[Rename; key'
        until_ "a field for the name" 1 has '{field New name: }'
        wtype -d 10 Spare
        key -k Return
        until_ "renamed" 1 asked 'omarchy-agent-account-rename codex main Spare'
        tap '<Twin · Main; Plus'
        [ "$(has '[Add; key ')" = 1 ] || tap '<Twin · Main; Plus'
        tap '\[Add; key'
        until_ "a name for the further account" 1 has '{field Work: }'
        wtype -d 10 Side
        shot "$look-$n-7-name"
        key -k Return
        until_ "it signs in by that name" 1 asked 'omarchy-agent-account-add --events codex Side'
        key -k Escape
        until_ "Escape stops it" 1 asked '^stopped codex Side'
        until_ "and goes back" 1 has '{Subscriptions; '
        tap '\[Sign in again; key'
        until_ "a lapsed one signs in again" 1 asked 'omarchy-agent-account-add --events --reauth work codex'
        until_ "its page is not opened beside the other account" 1 has '[Copy link; key '
        shot "$look-$n-8-again"
        tap '\[Stop; key'
        [ "$(asked xdg-open)" = 1 ] || fail "a private page was opened"
      fi
      cp "$dir/calls" "$out/calls-$look-$n"
    done
  done
fi

# what a running model offers (models.blood), in a look with keys (the session's own) and in Glass and Skylight,
# which have switches: each action by the exact command it runs
called() { grep -cxF -- "$1" "$dir/calls" || true; }
survey=$dir/home/.local/state/omarchy/agent-local/network.json
case "$survey" in "$dir"/*) ;; *) echo "models tab: the survey is not in a scratch home"; exit 1 ;; esac
mkdir -p "${survey%/*}"
# this computer can share; of the two models of the other one it is paired with one
surveyed() { # paired
  printf '{"schema": 1, "can_share": true, "models": {"crunchbox/far-seer": {"host": "crunchbox", "recipe": "far-seer", "paired": %s, "unit": "active"}, "crunchbox/giant-coder": {"host": "crunchbox", "recipe": "giant-coder", "paired": false, "unit": "active"}}}\n' "$1" >"$survey"
}
# the card of the model whose name starts so has a second key, which unfolds its line
unfold() {
  tap "\[more $1"
  until_ "$look: $1 unfolds" 1 has "$2"
}
reopen() {
  until_ "$look: the pane is gone for the window" 0 has 'open true'
  sleep 1
  point "to $bx $by"
  click "$bx" "$by"
  until_ "$look: open again" 1 has 'open true far 1.0 '
  still
}
# a start that fails, then its line pressed beside its key unfolds the key that shows its log
logged() {
  press_key 'Picture Maker XL; Image'
  until_ "$look: the failure" 1 has 'Failed: the image is missing'
  read -r kx ky <<<"$(keyed 'Picture Maker XL; Image')"
  click "$((kx - 150))" "$ky"
  still
  until_ "$look: its log is offered" 1 has '[Show the log; key '
  point "to 700 600"
  shot "actions-$look-$n-5-log"
  [ "$(asked 'omarchy-models logs')" = 0 ] || fail "$look: the log was asked unasked"
  # no `tap`: the pane closes for the window
  read -r ax ay <<<"$(spot '\[Show the log; key')"
  click "${ax:-0}" "${ay:-0}"
  until_ "$look: the log" 1 called 'omarchy-models logs picture-maker'
}
if wants actions; then
  for run in 'keys off' 'Glass off' 'Glass on' 'Skylight off' 'Skylight on'; do
    read -r look n <<<"$run"
    kill "$desk" && wait "$desk" 2>/dev/null || true
    log=$out/desk-actions-$look-$n.log
    surveyed true
    echo claude >"$dir/state/default"
    rm -f "$dir/home/.config/omarchy/defaults/local-model" "$dir/state"/shared-* "$dir/state/picture-maker"
    echo inactive >"$dir/state/tiny-voice"
    for m in small-talker far-seer giant-coder; do echo active >"$dir/state/$m"; done
    : >"$dir/state/update-small-talker"
    : >"$dir/calls"
    if [ "$look" = keys ]; then
      # the look is remembered from the run before: one with keys is named
      build/desk --stats --check-views --do 'app.close console' --do 'look Moulded' --do "night $n" >"$log" 2>&1 &
      desk=$!
      until_ "the closed tab" 1 has 'shown true t 1.0 '
      bx=$x by=12
    else
      build/desk --stats --check-views --do 'app.close console' --do "look $look" --do "night $n" >"$log" 2>&1 &
      desk=$!
      if [ "$look" = Skylight ]; then
        until_ "Skylight's key on the bar" 1 has_key
        read -r bx by <<<"$(piece models)"
      else
        until_ "Glass's key on the top bar" 1 topped
        bx=$(($(grep "^top:" "$log" | tail -1 | grep -o '\[models [0-9]*' | grep -o '[0-9]*$') + 7)) by=15
      fi
    fi
    click "$bx" "$by"
    until_ "$look: it opens" 1 has 'open true far 1.0 '
    # on the card here, and under it where the card's key stops
    if [ "$look" = keys ]; then
      first='[Small Talker 4B; This computer · Running; Stop '
    else
      first='[Small Talker 4B; This computer · Running; Open in Pi '
    fi
    until_ "$look: the running model's card" 1 has "$first"
    until_ "$look: and the other computer's" 1 has '[more Giant Coder'
    still
    point "to 700 600"
    shot "actions-$look-$n-1-cards"
    if [ "$look" = keys ]; then
      # the keys: a card, then its second key, which Enter unfolds and shuts
      key -k Down -k Down -k Return
      until_ "$look: Enter on a card's second key unfolds it" 1 has '[Open in Pi; key '
      key -k Return
      until_ "$look: and shuts it" 0 has '[Open in Pi; key '
    fi
    unfold 'Small Talker' '[Update; key '
    [ "$(has '[Make default; key ')" = 1 ] && [ "$(has '[Share; key ')" = 1 ] || fail "$look: what a model here offers: $(tab)"
    shot "actions-$look-$n-2-unfolded"
    unfold 'Giant Coder' '{Pair this computer in Omarchy to open an agent}'
    # one line at a time, and nothing an unpaired computer cannot do
    [ "$(has '[Share; key ')" = 0 ] && [ "$(has '[Make default; key ')" = 0 ] && [ "$(has '[Open in Pi; key ')" = 0 ] || fail "$look: offered on an unpaired computer: $(tab)"
    [ "$(has '[Giant Coder 120B with a name lon…; crunchbox · Running; Open in Pi ')" = 0 ] || fail "$look: an agent's key on an unpaired computer: $(tab)"
    shot "actions-$look-$n-3-unpaired"
    tap '\[more Giant Coder'
    [ "$n" = off ] || continue
    # an agent on the model: here by its recipe, there by Omarchy's host and recipe
    for who in 'Small Talker 4B;This computer;small-talker' 'Far Seer 27B;crunchbox;crunchbox/far-seer'; do
      IFS=';' read -r name host target <<<"$who"
      if [ "$look" = keys ]; then
        unfold "$name" '[Open in Pi; key '
        read -r ax ay <<<"$(spot '\[Open in Pi; key')"
      else
        read -r ax ay <<<"$(spot "\[$name; $host · Running; Open in Pi")"
      fi
      # no `tap`: the pane closes for the window
      click "${ax:-0}" "${ay:-0}"
      until_ "$look: an agent on $target" 1 called "omarchy-agent --inline --local-model $target --cli"
      reopen
    done
    # the other keys are the same on their line in every look: Glass and Skylight press them all
    if [ "$look" = keys ]; then
      logged
      reopen
      # on a failed model's line Right unfolds its log's key, Left shuts it
      for _ in $(seq 30); do
        [ "$(has 'Failed: the image is missing; Start keys ')" = 1 ] && break
        key -k Down
        sleep 0.2
      done
      key -k Right
      until_ "$look: Right unfolds the log" 1 has '[Show the log; key '
      key -k Left
      until_ "$look: Left shuts it" 0 has '[Show the log; key '
      cp "$dir/calls" "$out/calls-actions-$look"
      continue
    fi
    unfold 'Small Talker' '[Make default; key '
    tap '\[Make default; key'
    until_ "$look: the default" 1 called 'omarchy-default-agent --select local small-talker'
    sleep 0.5
    unfold 'Small Talker' '[Default; rests key '
    shot "actions-$look-$n-4-default"
    tap '\[Default; rests key'
    [ "$(asked 'omarchy-default-agent --select')" = 1 ] || fail "$look: the resting Default was pressed"
    tap '\[Share; key'
    until_ "$look: shared" 1 called 'omarchy-models share small-talker'
    sleep 0.5
    unfold 'Small Talker' '[Stop sharing; key '
    tap '\[Stop sharing; key'
    until_ "$look: and no more" 1 called 'omarchy-models share small-talker --off'
    sleep 0.5
    unfold 'Small Talker' '[Update; key '
    tap '\[Update; key'
    until_ "$look: updated" 1 called 'omarchy-models update --detach small-talker'
    sleep 0.5
    unfold 'Small Talker' '[Share; key '
    [ "$(has '[Update; key ')" = 0 ] || fail "$look: updated, and still offered: $(tab)"
    logged
    [ "$(grep '^omarchy-models ' "$dir/calls" | grep -vcxF 'omarchy-models network --write')" = 4 ] || fail "$look: other commands ran: $(grep '^omarchy-models ' "$dir/calls")"
    [ "$(called 'omarchy-models network --write')" -ge 1 ] || fail "$look: Omarchy was not asked which computers it is paired with"
    cp "$dir/calls" "$out/calls-actions-$look"
  done
  # paired no longer: no agent on that computer, by its card or under it
  kill "$desk" && wait "$desk" 2>/dev/null || true
  log=$out/desk-actions-unpaired.log
  surveyed false
  : >"$dir/calls"
  echo active >"$dir/state/far-seer"
  build/desk --stats --check-views --do 'app.close console' --do 'look Glass' >"$log" 2>&1 &
  desk=$!
  look=unpaired
  until_ "Glass's key on the top bar" 1 topped
  click "$(($(grep "^top:" "$log" | tail -1 | grep -o '\[models [0-9]*' | grep -o '[0-9]*$') + 7))" 15
  until_ "it opens" 1 has 'open true far 1.0 '
  until_ "the card of a computer no longer paired" 1 has '[more Far Seer'
  still
  [ "$(has 'crunchbox · Running; Open in Pi')" = 0 ] || fail "an agent offered unpaired: $(tab)"
  unfold 'Far Seer' '{Pair this computer in Omarchy to open an agent}'
  [ "$(asked omarchy-agent)" = "$(asked omarchy-agent-)" ] || fail "an agent was opened unpaired"
fi

if wants accounts; then
  # nobody signed in: it opens on the models
  kill "$desk" && wait "$desk" 2>/dev/null || true
  log=$out/desk-nobody.log
  rm "$XDG_STATE_HOME"/omarchy/agents/usage/*.json
  build/desk --stats --check-views --do 'app.close console' --do 'look Skylight' --do 'night off' >"$log" 2>&1 &
  desk=$!
  until_ "nobody signed in: the key on the bar" 1 has_key
  read -r bx by <<<"$(piece models)"
  click "$bx" "$by"
  until_ "it opens on the models" 1 has '{Running}'
  [ "$(has '[Grok; Sign in ')" = 0 ] || fail "the choice hides the models"
  key -k Escape
  until_ "Esc closes it" 1 has 'shown false '

  # and no models either: it opens on the choice, and Esc closes that
  kill "$desk" && wait "$desk" 2>/dev/null || true
  log=$out/desk-alone.log
  mkdir "$dir/away" && mv "$dir"/bin/{omarchy-local-ai,startdgx} "$dir/away/"
  few=$dir/bin:/usr/bin
  # the real ones are never to be reached
  for name in omarchy-local-ai startdgx; do
    if PATH=$few command -v "$name" >/dev/null; then fail "a real $name is in reach"; exit 1; fi
  done
  PATH=$few build/desk --stats --check-views --do 'app.close console' --do 'look Skylight' --do 'night off' >"$log" 2>&1 &
  desk=$!
  until_ "nothing to show: the key on the bar" 1 has_key
  read -r bx by <<<"$(piece models)"
  click "$bx" "$by"
  until_ "it opens on the choice" 1 has '[Grok; Sign in '
  point "to 700 600"
  shot nobody
  key -k Escape
  until_ "Esc closes the choice" 1 has 'shown false '
  mv "$dir"/away/* "$dir/bin/"
  ! grep -l '@example' "$out"/desk*.log || fail "an address is shown"

  # hidden by its setting: no tab, and nothing asked
  kill "$desk" && wait "$desk" 2>/dev/null || true
  log=$out/desk-hidden.log
  build/desk --stats --check-views --do 'app.close console' --do 'setting.set models.show 0' >"$log" 2>&1 &
  desk=$!
  sleep 2
  before=$(asked status)
  was=$(ticks)
  sleep 6
  [ "$(asked status)" = "$before" ] || fail "asked while hidden"
  [ $(($(ticks) - was)) -lt 100 ] || fail "busy while hidden: $(($(ticks) - was)) hundredths of a second in 6 s"
  [ "$(has 'shown true')" = 0 ] || fail "shown though hidden"
fi

kill -0 "$desk" 2>/dev/null || fail "the desk ended: $(tail -5 "$log")"
! grep 'VUID-\|SYNC-\|Validation \(Error\|Warning\)' "$out"/desk*.log || fail "messages of the card"
! grep -m 3 'views differ' "$out"/desk*.log || fail "a view shows a stale picture"
[ "$failed" = 0 ] && say ok
exit "$failed"
