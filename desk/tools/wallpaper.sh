#!/usr/bin/env bash
# The ground's wallpaper while the desk runs, in one hidden sway, with a look and a person's folder of its own:
# a look brings a wash, then a picture, then a broken one (said once, the plain ground), the person's setting
# goes over the look, and all rests. Which wins, how a picture fits and how a line is read are unit tests
# (kit/src/wallpaper_tests, engine/src/wallpaper_tests).
#   tools/wallpaper.sh [OUT]
# shellcheck disable=SC2329  # the part is run by name, by window.sh's checks
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"

entries() { :; }

# without the clock above
shot() { sleep 0.4; grim -g "0,80 1920x900" "$dir/$1.png"; }
differ() { ! cmp -s "$dir/$1.png" "$dir/$2.png" || fail "$3: the picture is the same"; }
same() { cmp -s "$dir/$1.png" "$dir/$2.png" || fail "$3: the picture changed"; }
# until the screen is, or is no longer, a saved one
until_same() { holds "$2" eval "sleep 0.3; shot now; cmp -s '$dir/now.png' '$dir/$1.png'"; settle; shot "$3"; }
until_other() { holds "$2" eval "sleep 0.3; shot now; ! cmp -s '$dir/now.png' '$dir/$1.png'"; settle; shot "$3"; }
saved() { printf '%b' "$2" >"$1.tmp"; mv "$1.tmp" "$1"; }

# a PNG of bright bands, without a library
picture() {
  python3 -I - "$1" "${2:-960}" "${3:-540}" <<'PNG'
import struct, sys, zlib
w, h = int(sys.argv[2]), int(sys.argv[3])
rows = b"".join(b"\0" + bytes(c for x in range(w) for c in ((x * 255) // w, (y * 255) // h, 200 if (x // 60 + y // 60) % 2 else 40)) for y in range(h))
def chunk(t, d):
    return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
PNG
}

start_desk() {
  build/desk --stats --check-views --values ../looks >"$dir/desk.log" 2>&1 &
  desk=$!
  await "the start" state "look Mine "
  point "to 1500 700"
  settle
}

part_live() {
  local own=$XDG_CONFIG_HOME/omaplane frames_at
  export XDG_STATE_HOME=$dir/state
  mkdir -p "$own/looks"
  picture "$own/looks/bands.png"
  printf 'not a picture' >"$own/looks/broken.png"
  printf 'look = Mine\n' >"$own/settings.conf"
  printf 'base = moulded\n' >"$own/looks/mine.toml"
  start_desk
  shot plain

  # a look brings the shipped wash, then a picture beside its own file
  saved "$own/looks/mine.toml" 'base = moulded\n[day]\nwallpaper = wash\n'
  until_other plain "a look's wash is shown" wash
  saved "$own/looks/mine.toml" 'base = moulded\n[day]\nwallpaper = bands.png\n'
  until_other wash "a look's picture is shown" bands
  differ plain bands "a look's picture"

  # one that is broken: said once, and the plain ground
  saved "$own/looks/mine.toml" 'base = moulded\n[day]\nwallpaper = broken.png\n'
  logged "a broken picture is not said" "$dir/desk.log" 'wallpaper: .*broken.png: .*the plain ground is shown'
  until_same plain "the plain ground after a broken picture" broken
  touch "$own/looks/mine.toml"
  sleep 1
  [ "$(grep -c 'wallpaper: .*broken.png' "$dir/desk.log")" = 1 ] || fail "said $(grep -c 'wallpaper: .*broken.png' "$dir/desk.log") times"

  # a wash of the look's own, edited while it is shown
  printf '[day-1]\nx = 0.2\ny = 0.5\nsize = 0.7\nstrength = 1\nr = 0.9\ng = 0.2\nb = 0.2\n' >"$own/looks-wash.toml"
  saved "$own/looks/mine.toml" 'base = moulded\n[day]\nwallpaper = ../looks-wash.toml\n'
  until_other plain "a look's own wash is shown" red
  differ wash red "a wash of the look's own"

  # the person's setting goes over the look: theirs, then none
  stop
  saved "$own/looks/mine.toml" 'base = moulded\n[day]\nwallpaper = wash\n'
  printf 'look = Mine\nwallpaper.show = Picture\nwallpaper.file = %s\n' "$own/looks/bands.png" >"$own/settings.conf"
  start_desk
  until_same bands "the person's picture over the look's wash" theirs
  stop
  printf 'look = Mine\nwallpaper.show = None\n' >"$own/settings.conf"
  start_desk
  until_same plain "none over the look's wash" none

  # its path typed in the search, over that none
  press / -s 300 "$own/looks/bands.png" -s 300 -k Return
  until_same bands "the picture whose path is typed" typed

  # one of the person's folder picked by its name in the search, and its twin at night
  stop
  mkdir -p "$own/wallpapers"
  cp "$own/looks/bands.png" "$own/wallpapers/zebra.png"
  printf 'look = Mine\nwallpaper.show = None\n' >"$own/settings.conf"
  start_desk
  press / -s 300 "wallpaper zebra" -s 300 -k Return -s 300 -k Escape
  until_same bands "the wallpaper picked by name" named
  grep -qx 'look\.[A-Za-z]*\.wallpaper.file = wallpapers/zebra.png' "$own/settings.conf" || fail "the choice is not kept by its name"

  # at rest nothing is drawn, with a wallpaper up
  stop
  printf 'look = Mine\nwallpaper.show = Wash\n' >"$own/settings.conf"
  start_desk
  until_same wash "the person's wash" washed
  sleep 5.5
  frames_at=$(frames)
  sleep 4
  say "at rest: $(($(frames) - frames_at)) pictures in 4 s"
  [ $(($(frames) - frames_at)) -le 1 ] || fail "drawn at rest"
}

# how many pixels of a strip at the left differ from the plain ground's
beside() { magick compare -metric AE "$dir/plain.png[200x500+40+100]" "$dir/$1.png[200x500+40+100]" null: 2>&1 | cut -d' ' -f1 || true; }

# each way of laying a picture of another shape than the screen, taken up while the desk runs
part_fit() {
  local own=$XDG_CONFIG_HOME/omaplane way
  export XDG_STATE_HOME=$dir/state
  mkdir -p "$own/looks"
  picture "$own/looks/square.png" 540 540
  printf 'base = moulded\n' >"$own/looks/mine.toml"
  printf 'look = Mine\n' >"$own/settings.conf"
  start_desk
  shot plain
  printf 'look = Mine\nwallpaper.show = Picture\nwallpaper.file = %s\n' "$own/looks/square.png" >"$own/settings.conf"
  stop
  start_desk
  until_other plain "the picture fills the screen, as it starts" Fill
  local last=Fill
  for way in Fit Stretch Centre; do
    press / -s 300 "wallpaper fit" -s 300 -k Right -s 300 -k Escape
    until_other "$last" "the picture laid as $way" "$way"
    last=$way
  done
  # beside a fitted picture is the plain ground, beside a filling one the picture
  [ "$(beside Fit)" = 0 ] || fail "not the plain ground beside a fitted picture: $(beside Fit) pixels"
  [ "$(beside Fill)" != 0 ] || fail "the plain ground beside a filling picture"
  press / -s 300 "wallpaper fit" -s 300 -k Left -s 300 -k Left -s 300 -k Left -s 300 -k Escape
  until_same Fill "filled again" refilled
}

checks wallpaper "$@" -- live fit
