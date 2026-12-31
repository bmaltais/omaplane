#!/usr/bin/env bash
# The keys omaplane takes over (../hypr/omaplane.lua), in a Hyprland of the check's own, itself a window of a
# hidden sway: with omaplane active they act on its plane, with another window active they do what Omarchy's do.
# Stand-ins that write a line take the place of Omarchy's commands. About 20 s. Needs Omarchy, Hyprland, foot,
# wtype, wl-clipboard, gcc.
#   tools/hyprkeys.sh
# shellcheck disable=SC2016
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  [ -x build/desk ] || tools/build.sh
  exec timeout 90 tools/headless.sh tools/hyprkeys.sh "$@"
fi
: "${OMARCHY_PATH:?this check uses the helpers and bindings of Omarchy}"
dir=$OMAPLANE_HEADLESS/hyprkeys
mkdir -p "$dir/bin" "$dir/home" "$dir/config/foot"
export HOME=$dir/home XDG_CONFIG_HOME=$dir/config XDG_CACHE_HOME=$dir/cache
said=$dir/said typed=$dir/typed
: >"$said"
: >"$typed"
fail() {
  echo "hyprkeys: FAILED: $1"
  echo "said: $(tr '\n' ';' <"$said")"
  echo "plane: $(grep '^plane' "$dir/desk.log" 2>/dev/null | tail -1)"
  exit 1
}
inner=
desk=
other=
tidy() {
  # shellcheck disable=SC2086 # those not started: no word
  kill $other $desk $inner 2>/dev/null || true
  tools/end-shells.sh || true
  wait 2>/dev/null || true
}
trap tidy EXIT

printf '#!/bin/sh\nstty raw -echo\nexec cat >"%s"\n' "$typed" >"$dir/bin/listen"
# one that omaplane starts has omaplane's display: it says "inside", and its terminal listens
for name in omarchy-launch-terminal omarchy-launch-browser omarchy-launch-files omarchy-launch-editor \
  omarchy-menu omarchy-hyprland-window-minimize omarchy-voice mine; do
  cat >"$dir/bin/$name" <<SH
#!/bin/sh
case \${WAYLAND_DISPLAY-} in omaplane-*) where=inside ;; *) where=outside ;; esac
echo "\$where $name" >>"$said"
[ \$where-$name != inside-omarchy-launch-terminal ] || exec foot -o csd.preferred=none listen
SH
done
chmod +x "$dir/bin/"*
export PATH="$dir/bin:$PATH"
# as Omarchy's terminals paste and copy
printf '[key-bindings]\nclipboard-copy=Control+Insert\nclipboard-paste=Shift+Insert\nprimary-paste=none\n' >"$dir/config/foot/foot.ini"

# Hyprland asks for xdg_wm_base 6 and sway has 5: asked for as 5, in this Hyprland alone
gcc -shared -fPIC -O1 -o "$dir/five.so" tools/five.c -lwayland-client
cat >"$dir/hypr.lua" <<LUA
package.path = "$OMARCHY_PATH/?.lua;" .. package.path
-- the check's keyboard has a keymap of its own
hl.config({ misc = { disable_hyprland_logo = true }, animations = { enabled = false }, input = { resolve_binds_by_sym = true } })
require("default.hypr.helpers")
require("default.hypr.bindings.clipboard")
omaplane_elsewhere = { ["SUPER + SHIFT + N"] = "mine" }
dofile("$PWD/hypr/omaplane.lua")
LUA
LD_PRELOAD=$dir/five.so Hyprland -c "$dir/hypr.lua" >"$dir/hypr.log" 2>&1 &
inner=$!
lock=
for _ in $(seq 100); do
  lock=$(find "$XDG_RUNTIME_DIR/hypr" -name hyprland.lock 2>/dev/null | head -1 || true)
  [ -n "$lock" ] && [[ $(hyprctl -i 0 monitors 2>/dev/null) == *Monitor* ]] && break
  kill -0 "$inner" 2>/dev/null || fail "Hyprland did not start: $(grep -v '^ ' "$dir/hypr.log" | tail -5)"
  sleep 0.1
done
[ -n "$lock" ] || fail "Hyprland did not start"
HYPRLAND_INSTANCE_SIGNATURE=$(basename "$(dirname "$lock")")
WAYLAND_DISPLAY=$(sed -n 2p "$lock")
export HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY
[[ $(hyprctl configerrors) != *omaplane.lua* ]] || fail "$(hyprctl configerrors)"

until_() { # what, command
  local what=$1
  shift
  for _ in $(seq 150); do
    if "$@" >/dev/null 2>&1; then return 0; fi
    sleep 0.1
  done
  fail "$what"
}
plane_has() { [[ "$(grep '^plane' "$dir/desk.log" | tail -1) " == *"$1"* ]]; }
said_() { grep -qx "$1" "$said"; }
active() { [[ $(hyprctl activewindow) == *"class: $1"$'\n'* ]]; }
full() { [[ $(hyprctl clients) == *'fullscreen: 2'* ]]; }
key() { # key, and with `shift` before it with Shift too
  if [ "$1" = shift ]; then
    wtype -s 150 -M logo -M shift -k "$2" -m shift -m logo
  else
    wtype -s 150 -M logo -k "$1" -m logo
  fi
  sleep 0.4
}

build/desk --demo-sound --stats --app-wait 2 >"$dir/desk.log" 2>&1 &
desk=$!
until_ "no full screen window: $(tail -3 "$dir/desk.log")" full
until_ "omaplane is not active" active omaplane

# bars that come later stay under omaplane (bars.sh), also once the configuration was read again: an update does that
over() { [[ $(hyprctl getoption layers:allow_new_top_layers_over_existing_fullscreen) == *"$1"* ]]; }
hyprctl eval 'hl.config({ layers = { allow_new_top_layers_over_existing_fullscreen = true } })' >/dev/null
over true || fail "the option for bars is not told"
hyprctl reload >/dev/null
until_ "after a reload new bars come over omaplane" over false
[[ $(hyprctl configerrors) != *omaplane.lua* ]] || fail "$(hyprctl configerrors)"

key Return
until_ "Super+Enter did not start a terminal on the plane" plane_has " keys=slab.1 "
said_ 'inside omarchy-launch-terminal' || fail "the terminal was not omaplane's"
sleep 0.5
wl-copy 'pasted-by-super-v'
sleep 0.3
# Omarchy sends Insert by name, so the keyboard in use has to have that key: the check's has only what it types,
# so it is given one, pressed once the sending is over
copying() { wtype -s 150 -M logo -k "$1" -m logo -s 500 -k Insert; sleep 0.4; }
copying c
copying v
until_ "Super+V did not paste in the terminal on the plane: $(od -c "$typed" | head -3)" grep -q pasted-by-super-v "$typed"
! grep -q $'\x03' "$typed" || fail "Super+C sent Ctrl+C to the terminal"
key f
full || fail "Super+F took omaplane out of full screen"
key w
until_ "Super+W did not close the terminal" eval '! plane_has "| slab.1 "'
active omaplane || fail "Super+W closed omaplane"
kill -0 "$desk" || fail "omaplane ended"
key q
key m
kill -0 "$desk" || fail "Super+Q ended omaplane"
! grep -q '^outside' "$said" || fail "a command ran outside with omaplane active"

foot -a other sleep 60 >"$dir/other.log" 2>&1 &
other=$!
until_ "no other window" active other
: >"$said"
key Return
until_ "Super+Enter elsewhere" said_ 'outside omarchy-launch-terminal'
key shift b
until_ "Super+Shift+B elsewhere" said_ 'outside omarchy-launch-browser'
key shift f
until_ "Super+Shift+F elsewhere" said_ 'outside omarchy-launch-files'
key shift n
until_ "a key said to do something else elsewhere" said_ 'outside mine'
key space
until_ "Super+Space elsewhere" said_ 'outside omarchy-menu'
key m
until_ "Super+M elsewhere" said_ 'outside omarchy-hyprland-window-minimize'
key d
until_ "Super+D elsewhere" said_ 'outside omarchy-voice'
key w
until_ "Super+W elsewhere did not close the window" eval '! kill -0 "$other" 2>/dev/null'
kill -0 "$desk" || fail "omaplane ended"
echo "hyprkeys: ok"
