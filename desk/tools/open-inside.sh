#!/usr/bin/env bash
# the parts are run by name (window.sh)
# shellcheck disable=SC2329,SC2016
# Links from programs that started elsewhere (../hypr/open-inside.sh): first the stand-in alone, among made-up
# commands only, with every case that must leave the command as it was and every one that could go round for ever;
# then, in a hidden session, a shell with the outer environment opens a link with omaplane in front and without.
# Nothing of the person's is read or written: every case has a home, a runtime folder and a PATH of its own.
#   tools/open-inside.sh [OUT]      OMAPLANE_ALONE=1: only the first half, no window. Needs strace, jq, python3, foot.
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"

names=(omarchy-launch-browser omarchy-launch-webapp omarchy-launch-files omarchy-launch-editor xdg-terminal-exec)

# ---- the stand-in alone ----

bad=0
is() { # what, got, wanted
  [ "$2" = "$3" ] || { echo "open-inside: FAILED: $1: got '$2', wanted '$3'"; bad=1; }
}

# a made-up world in $t: tools (all the stand-in needs, and nothing of Omarchy's), home, run, real
world() {
  rm -rf "$t/w"
  w=$t/w
  mkdir -p "$w/tools" "$w/home/.local/bin" "$w/run/omaplane" "$w/real"
  local tool
  for tool in bash sh timeout jq cat env; do ln -s "$(command -v "$tool")" "$w/tools/$tool"; done
  printf '#!/bin/sh\ncat "%s/active"\n' "$w" >"$w/tools/hyprctl"
  chmod +x "$w/tools/hyprctl"
  echo '{"class":"firefox","pid":1}' >"$w/active"
  b=$w/home/.local/bin
  local name
  for name in "${names[@]}"; do install -m755 "$here/hypr/open-inside.sh" "$b/$name"; done
}
# a real command that writes what it was given
real() { # folder, name
  mkdir -p "$1"
  cat >"$1/$2" <<REAL
#!/bin/sh
echo run >>"$w/runs"
printf '[%s]' "\$@" >"$w/args"
env >"$w/env"
exit 7
REAL
  chmod +x "$1/$2"
}
# runs `$@` as a shell outside would, traced, with room for only a few processes more than run now ($more), so that
# one that went round would stop there; its exit code in $code, what it said in $said
outer() { # PATH, command...
  local path=$1 room
  shift
  rm -f "$w/runs" "$w/args" "$w/env" "$w/trace"
  room=$(($(ps -L -u "$(id -u)" --no-headers | wc -l) + ${more:-25}))
  code=0
  (ulimit -u "$room" && exec timeout 10 strace -f -qq -e trace=execve -o "$w/trace" env -i HOME="$w/home" \
    XDG_RUNTIME_DIR="$w/run" WAYLAND_DISPLAY=wayland-1 DISPLAY=:0 HYPRLAND_INSTANCE_SIGNATURE=made PATH="$path" \
    "$@") >"$w/said" 2>&1 || code=$?
  said=$(cat "$w/said")
}
# programs run under the name, the stand-in itself among them
execs() { grep -cE "execve\\(\"[^\"]*/$1\",.*= 0\$|execve resumed.*= 0\$" <(grep -E "/$1\"" "$w/trace") || true; }
got() { sed -n "s/^$1=//p" "$w/env"; }
untouched() { # what
  is "$1: display" "$(got WAYLAND_DISPLAY) $(got DISPLAY) $(got HYPRLAND_INSTANCE_SIGNATURE)" "wayland-1 :0 made"
  is "$1: exit" "$code" 7
}
# an omaplane that is in front: its file, a socket, this script's process standing for it
in_front() { # pid, since
  local stat fields
  IFS= read -r -d '' stat </proc/$$/stat || true
  read -r -a fields <<<"${stat##*) }"
  printf 'OMAPLANE_PID=%s\nOMAPLANE_SINCE=%s\nWAYLAND_DISPLAY=omaplane-9\nCHROME_CONFIG_HOME=%s\nPATH=/nowhere\nLD_PRELOAD=/nowhere\nEVIL=$(touch %s/evil)\n' \
    "${1:-$$}" "${2:-${fields[19]}}" "$w/br owsers" "$w" >"$w/run/omaplane/$$.env"
  [ -S "$w/run/omaplane-9" ] || python3 -I -c 'import socket,sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$w/run/omaplane-9"
  echo "{\"class\":\"omaplane\",\"pid\":$$}" >"$w/active"
}

alone() {
  t=$(mktemp -d)
  trap 'rm -rf "$t"' RETURN
  local n=omarchy-launch-browser odd=$'a b\n$(false) "c" *' p

  # nothing real: said, 127, and nothing more is started, however the folder is named
  for p in plain twice linked; do
    world
    case $p in
      plain) outer "$b:$w/tools" "$b/$n" url ;;
      twice) outer "$b:$b:$b/:$w/tools" "$b/$n" url ;;
      linked)
        mv "$b" "$w/home/dots"
        ln -s "$w/home/dots" "$b"
        outer "$b:$w/home/dots:$w/tools" "$b/$n" url
        ;;
    esac
    is "missing, $p: exit" "$code" 127
    is "missing, $p: programs of that name" "$(execs $n)" 1
    [[ $said == *"no such command"* ]] || is "missing, $p: said" "$said" "no such command"
  done

  # the real one runs once, whichever way our folder is on PATH
  for p in twice linked copy; do
    world
    real "$w/real" $n
    case $p in
      twice) outer "$b:$b:$w/real:$w/tools" "$b/$n" "$odd" two ;;
      linked)
        mv "$b" "$w/home/dots"
        ln -s "$w/home/dots" "$b"
        outer "$b:$w/home/dots:$w/real:$w/tools" "$b/$n" "$odd" two
        ;;
      copy)
        mkdir "$w/copy"
        cp "$b/$n" "$w/copy/"
        outer "$b:$w/copy:$w/real:$w/tools" "$b/$n" "$odd" two
        ;;
    esac
    untouched "$p"
    is "$p: arguments" "$(cat "$w/args")" "[$odd][two]"
    is "$p: programs of that name" "$(execs $n)" 2
  done

  # a command of the person's that calls ours again by name, as it is and through a shell of its own
  for p in 'exec omarchy-launch-browser "$@"' 'omarchy-launch-browser "$@"; exit $?'; do
    world
    mkdir "$w/wrap"
    printf '#!/bin/sh\necho run >>"%s/runs"\n%s\n' "$w" "$p" >"$w/wrap/$n"
    chmod +x "$w/wrap/$n"
    outer "$b:$w/wrap:$w/tools" "$b/$n" url
    is "calls itself ($p): exit" "$code" 127
    is "calls itself ($p): runs" "$(wc -l <"$w/runs")" 2
  done
  world
  mkdir "$w/wrap"
  printf '#!/bin/sh\necho run >>"%s/runs"\nsh -c "omarchy-launch-browser; exit \\$?"\nexit $?\n' "$w" >"$w/wrap/$n"
  chmod +x "$w/wrap/$n"
  # two processes stay for each pass
  more=120 outer "$b:$w/wrap:$w/tools" "$b/$n" url
  is "calls itself through shells: exit" "$code" 127
  is "calls itself through shells: runs" "$(wc -l <"$w/runs")" 32

  # omaplane in front: its environment; a shell whose mark another process left is served as any
  world
  real "$w/real" $n
  in_front
  outer "$b:$w/real:$w/tools" env OMAPLANE_OPEN_VIA="$n=1 $n=1" TMUX=x "$b/$n" "$odd"
  is "front: exit" "$code" 7
  is "front: arguments" "$(cat "$w/args")" "[$odd]"
  is "front: display" "$(got WAYLAND_DISPLAY) '$(got DISPLAY)' '$(got HYPRLAND_INSTANCE_SIGNATURE)' '$(got TMUX)'" "omaplane-9 '' '' ''"
  is "front: browsers" "$(got CHROME_CONFIG_HOME)" "$w/br owsers"
  is "front: only known names" "$(got LD_PRELOAD)$(got EVIL)$(got PATH | grep -c nowhere)" 0
  is "front: nothing was run from the file" "$(ls "$w/evil" 2>/dev/null)" ""

  # every doubt leaves all as it was
  for p in other stale dead nofile nohyprctl nojq nosocket loose; do
    world
    real "$w/real" $n
    in_front
    case $p in
      other) echo "{\"class\":\"firefox\",\"pid\":$$}" >"$w/active" ;;
      stale) in_front $$ 1 ;;
      dead) echo '{"class":"omaplane","pid":999999999}' >"$w/active" ;;
      nofile) rm "$w/run/omaplane/$$.env" ;;
      nohyprctl) printf '#!/bin/sh\nexit 1\n' >"$w/tools/hyprctl" ;;
      nojq) rm "$w/tools/jq" ;;
      nosocket) rm "$w/run/omaplane-9" ;;
      loose)
        mv "$w/run/omaplane/$$.env" "$w/loose"
        ln -s "$w/loose" "$w/run/omaplane/$$.env"
        ;;
    esac
    outer "$b:$w/real:$w/tools" "$b/$n" url
    untouched "$p"
    is "$p: arguments" "$(cat "$w/args")" "[url]"
  done

  # install.sh puts them in and takes them out, and leaves the person's files alone
  world
  rm -r "$b"
  mkdir -p "$b"
  printf '#!/bin/sh\n# mine\n' >"$b/xdg-terminal-exec"
  ln -s "$w/gone" "$b/omarchy-launch-files"
  install_sh() { env -i HOME="$w/home" XDG_RUNTIME_DIR="$w/run" PATH=/usr/bin:/bin bash "$here/../install.sh" "$@" >"$w/said" 2>&1; }
  install_sh keys || is "install.sh keys" "$(cat "$w/said")" ""
  for p in omarchy-launch-browser omarchy-launch-webapp omarchy-launch-editor; do
    is "keys puts $p" "$(cmp "$here/hypr/open-inside.sh" "$b/$p" 2>&1)" ""
    [ -x "$b/$p" ] || is "$p runs" no yes
  done
  for p in keys no-keys; do
    install_sh $p || is "install.sh $p" "$(cat "$w/said")" ""
    is "$p keeps the person's file" "$(cat "$b/xdg-terminal-exec")" $'#!/bin/sh\n# mine'
    is "$p keeps the person's link" "$(readlink "$b/omarchy-launch-files") $(ls "$w/gone" 2>/dev/null)" "$w/gone "
    [[ $(cat "$w/said") == *xdg-terminal-exec* ]] || is "$p names the file" "$(cat "$w/said")" "xdg-terminal-exec"
  done
  is "no-keys takes ours" "$(cd "$b" && echo *)" "omarchy-launch-files xdg-terminal-exec"
}

# ---- in a hidden session ----

entries() {
  mkdir -p "$out/bin"
  local name
  # made-up commands in Omarchy's place: what each is given is written down
  for name in "${names[@]}"; do
    printf '#!/bin/sh\nprintf "[%%s]" "$@" >"$MADE/%s.args"\nenv >"$MADE/%s.env"\n' "$name" "$name" >"$out/bin/$name"
  done
  # as Omarchy's starts a browser
  echo 'systemd-run --user --quiet made-browser "$@"; exit 7' >>"$out/bin/omarchy-launch-browser"
  echo 'case $WAYLAND_DISPLAY in omaplane-*) exec foot -o csd.preferred=none -T opened sleep 60 ;; esac' >>"$out/bin/omarchy-launch-files"
  printf '#!/bin/sh\nprintf "%%s\\n" "$@" >"$MADE/systemd-run.args"\n' >"$out/bin/systemd-run"
  printf '#!/bin/sh\ncat "$MADE/active"\n' >"$out/bin/hyprctl"
  chmod +x "$out/bin/"*
}

part_links() {
  export PATH="$out/bin:/usr/bin:/bin" OMAPLANE_BIN="$HOME/.local/bin" MADE="$dir/made"
  mkdir -p "$MADE"
  run --do 'setting.set app.open_inside 1'
  holds "the switch puts the stand-ins in" test -x "$OMAPLANE_BIN/xdg-terminal-exec"
  [ "$failed" = 0 ] || return 0
  local told=$XDG_RUNTIME_DIR/omaplane/$desk.env
  holds "the desk tells of itself" test -s "$told"
  [ "$(stat -c %a "$told") $(stat -c %a "${told%/*}")" = "600 700" ] || fail "the file is not the person's alone"
  # the shell of a server that started on the desktop
  shell() { env -i HOME="$HOME" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" WAYLAND_DISPLAY="$WAYLAND_DISPLAY" MADE="$MADE" \
    HYPRLAND_INSTANCE_SIGNATURE=made PATH="$OMAPLANE_BIN:$out/bin:/usr/bin:/bin" timeout 10 sh -c "$1"; }
  local code=0

  echo '{"class":"firefox","pid":1}' >"$MADE/active"
  shell 'omarchy-launch-browser "http://example.org/a b"' || code=$?
  [ "$code" = 7 ] || fail "behind: exit $code"
  grep -qx "WAYLAND_DISPLAY=$WAYLAND_DISPLAY" "$MADE/omarchy-launch-browser.env" || fail "behind: the display changed"
  ! grep -q CHROME_CONFIG_HOME "$MADE/omarchy-launch-browser.env" || fail "behind: omaplane's browsers"
  ! grep -q -- --setenv "$MADE/systemd-run.args" || fail "behind: omaplane's systemd-run"

  echo "{\"class\":\"omaplane\",\"pid\":$desk}" >"$MADE/active"
  code=0
  shell 'omarchy-launch-browser "http://example.org/a b"' || code=$?
  [ "$code" = 7 ] || fail "in front: exit $code"
  [ "$(cat "$MADE/omarchy-launch-browser.args")" = "[http://example.org/a b]" ] || fail "in front: the arguments"
  grep -q '^WAYLAND_DISPLAY=omaplane-' "$MADE/omarchy-launch-browser.env" || fail "in front: the display"
  local want
  for want in --setenv=WAYLAND_DISPLAY --setenv=CHROME_CONFIG_HOME --setenv=HYPRLAND_INSTANCE_SIGNATURE=; do
    grep -qx -- "$want" "$MADE/systemd-run.args" || fail "in front: a service does not get $want"
  done
  shell 'omarchy-launch-files'  &
  until_ "its window is on the plane" "slab.1 running"
  say "plane: $(plane)"
  settle
  grim "$dir/opened-inside.png"

  # taken out by the script, the switch says so; as the desk ends, its file goes
  env -i HOME="$HOME" PATH=/usr/bin:/bin bash "$here/../install.sh" no-keys >"$dir/no-keys.log" 2>&1 || fail "no-keys"
  [ ! -e "$OMAPLANE_BIN/xdg-terminal-exec" ] || fail "no-keys left a stand-in"
  sleep 2
  [ ! -e "$OMAPLANE_BIN/xdg-terminal-exec" ] || fail "the switch put it back"
  alive
  # a desk with no app open: Q ends it
  run
  told=$XDG_RUNTIME_DIR/omaplane/$desk.env
  holds "the next desk tells of itself" test -s "$told"
  until_ "the next desk" " focus="
  settle
  press q
  holds "the file goes with the desk" test ! -e "$told"
}

if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  here=$PWD
  alone
  [ "$bad" = 0 ] || exit 1
  echo "open-inside: the stand-in alone: ok"
  [ -z "${OMAPLANE_ALONE:-}" ] || exit 0
fi
checks open-inside "$@" -- links
