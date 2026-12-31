#!/usr/bin/env bash
# The card that asks how the desktop should look (desk/README.md, "The first start"), each part in a hidden sway:
# a new install is asked, each picture pressed puts its look on the desk, Start keeps it and no start after asks;
# keys alone do the same, and Esc leaves the look that is on; a settings file or a remembered desk is never asked;
# the search puts the card up again; it lies whole in a small window, and with two screens on one only.
#   tools/first-look.sh [OUT]
# the part is run by name, by window.sh's checks, and what `holds` is given to eval is expanded then
# shellcheck disable=SC2329,SC2016
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=window.sh
source "$(dirname "$0")/window.sh"

entries() { :; }

conf() { cat "$XDG_CONFIG_HOME/omaplane/settings.conf" 2>/dev/null | grep -v '^#' | sort | tr '\n' ';' || true; }
kept() { # what, the settings file's lines, sorted, each with a ; after it
  for _ in $(seq 100); do
    [ "$(conf)" = "$2" ] && return 0
    sleep 0.1
  done
  fail "$1: the settings are [$(conf)]"
}
# a desk as a person starts it: nothing on the command line that says what is to be done
start() {
  stop
  : >"$dir/desk.log"
  OMAPLANE_FIRST_LOOK=1 build/desk --stats --check-views "$@" >"$dir/desk.log" 2>&1 &
  desk=$!
  # (with more screens than one the lines are numbered)
  holds "the start" eval 'grep -qE "^([0-9]+\.)?state: .* look " "$dir/desk.log"'
  settle
}
# nothing remembered and no settings
new() { rm -rf "$XDG_CONFIG_HOME/omaplane" "$dir/state"; }
asked() { await "$1: no card" front "card ring"; }
not_asked() { [[ "$(last front)" != *"card ring"* ]] || fail "$1: asked again: $(last front)"; }
gone_card() { holds "$1: the card stays" eval '[[ "$(last front)" == *"shown false t 0.0 "* ]]'; }
# presses the card's thing named $1 (a part's name, or what its key says)
tap() {
  local at
  at=$(last front | grep -oE "\| $1( [A-Za-z0-9 ✕]+)? at [0-9]+,[0-9]+" | grep -oE '[0-9]+,[0-9]+' | head -1)
  [ -n "$at" ] || { fail "nothing called $1 on the card: $(last front)"; return 0; }
  click "${at%,*}" "${at#*,}"
  settle
}

part_mouse() {
  export XDG_STATE_HOME=$dir/state
  new
  start
  asked "a new install"
  has "it is asked on the first look of the card" front "card ring choose.card.0 on Skylight first true pictures 3"
  has "and that look is on the desk" state "look Skylight "
  sleep 1
  grim "$dir/card-first.png"
  local i=0 look
  for look in Glass Moulded Skylight Glass; do
    case $look in Skylight) i=0 ;; Glass) i=1 ;; Moulded) i=2 ;; esac
    tap "choose.card.$i"
    await "$look is pressed" state "look $look "
    await "$look is on" front "on $look "
    has "$look: the card stays" front "shown true t 1.0 "
    # the desk has finished turning
    sleep 1.2
    settle
    grim "$dir/card-${look,,}.png"
  done
  [ ! -e "$XDG_CONFIG_HOME/omaplane/settings.conf" ] || fail "written before the answer"
  # from flat to 3D the desk turns behind the card, which stays: a picture on the way, to be looked at
  local at
  at=$(last front | grep -oE "\| choose.card.2 at [0-9]+,[0-9]+" | grep -oE '[0-9]+,[0-9]+')
  click "${at%,*}" "${at#*,}"
  sleep 0.25
  grim "$dir/glide.png"
  settle
  has "after the turn" front "shown true t 1.0 "
  tap choose.card.1
  press -s 100 -k slash
  has "a key of the desk's is the card's" front "card ring"
  click 20 400
  settle
  has "a press beside it does nothing" front "card ring"
  tap choose.start
  gone_card "Start"
  kept "Start keeps the look and says that it was asked" "chooser.asked = On;look = Glass;"
  start
  not_asked "after Start"
  has "the look is kept" state "look Glass "
  # the look it is asked on is an answer too
  new
  start
  asked "new again"
  tap choose.start
  gone_card "Start at once"
  kept "asked, with the first look" "chooser.asked = On;look = Skylight;"
  start
  not_asked "after Start with the first look"
  # the close key
  new
  start
  asked "new for the close key"
  tap choose.close
  gone_card "the close key"
  kept "closed" "chooser.asked = On;look = Skylight;"
  # another look by its name
  new
  start
  asked "new for a look by name"
  tap "choose.other.0"
  holds "the other look is on" eval '[[ "$(last state)" != *"look Skylight "* ]]'
  has "the card stays on it" front "card ring choose.other.0"
}

part_keys() {
  export XDG_STATE_HOME=$dir/state
  new
  start
  asked "a new install"
  # ended with the card up: not answered, with another look on neither
  press -s 100 -k Right -k Return
  await "another look, not kept" state "look Glass "
  settle
  start
  asked "after an end with no answer"
  press -s 100 -k Escape
  gone_card "Esc"
  kept "Esc" "chooser.asked = On;look = Skylight;"
  start
  not_asked "after Esc"
  new
  start
  press -s 100 -k Right
  has "right goes to the next picture" front "card ring choose.card.1 on Skylight"
  press -s 100 -k Right
  press -s 100 -k Left
  has "and left back" front "card ring choose.card.1"
  press -s 100 -k Return
  await "Enter puts it on" state "look Glass "
  has "and the card stays" front "card ring choose.card.1 on Glass"
  press -s 100 -k Tab
  has "Tab goes on" front "card ring choose.card.2"
  press -s 100 -k space
  await "space puts it on" state "look Moulded "
  press -s 100 -k Down
  has "down to the other looks" front "card ring choose.other.0"
  press -s 100 -k Down
  has "and to Start" front "card ring choose.start"
  press -s 100 -k Up
  press -s 100 -k Up
  has "up to the look that is on" front "card ring choose.card.2"
  press -s 100 -k Up
  has "and to the close key" front "card ring choose.close"
  press -s 100 -k Down
  press -s 100 -k Return
  gone_card "Enter on the look that is on keeps it"
  kept "kept by Enter" "chooser.asked = On;"
  # again by the search, and Esc leaves the look that is on, however it came
  press -s 100 -k slash
  press "choose a look"
  press -s 100 -k Return
  asked "the search's Choose a look"
  has "not as at a first start" front "on Moulded first false"
  press -s 100 -k Left
  press -s 100 -k Return
  await "a look after" state "look Glass "
  press -s 100 -k Escape
  gone_card "Esc"
  kept "Esc keeps the look that is on" "chooser.asked = On;look = Glass;"
  # and by the key on the settings page, under the row that picks the look
  start --do 'settings look.choose'
  press -s 100 -k Return
  asked "the settings page's key"
  sleep 1
  grim "$dir/from-settings.png"
  press -s 100 -k Escape
  gone_card "Esc"
}

part_never() {
  export XDG_STATE_HOME=$dir/state
  new
  mkdir -p "$XDG_CONFIG_HOME/omaplane"
  : >"$XDG_CONFIG_HOME/omaplane/settings.conf"
  start
  not_asked "with a settings file"
  new
  mkdir -p "$dir/state/omaplane"
  : >"$dir/state/omaplane/plane"
  start
  not_asked "with a remembered desk"
  # a check and a script are not asked
  new
  stop
  : >"$dir/desk.log"
  build/desk --stats >"$dir/desk.log" 2>&1 &
  desk=$!
  await "the start" state "look "
  sleep 0.5
  not_asked "in a hidden session that does not ask for it"
  new
  start --do 'night'
  not_asked "with an action on the command line"
}

part_small() {
  export XDG_STATE_HOME=$dir/state
  swaymsg -q output '*' resolution 1280x720
  new
  start
  asked "a new install"
  local look i=0
  for look in Skylight Glass Moulded; do
    # the pointer's places are of 1920x1080
    local at
    at=$(last front | grep -oE "\| choose.card.$i at [0-9]+,[0-9]+" | grep -oE '[0-9]+,[0-9]+')
    click "$((${at%,*} * 3 / 2))" "$((${at#*,} * 3 / 2))"
    await "$look is on" state "look $look "
    sleep 1.2
    settle
    grim "$dir/small-${look,,}.png"
    i=$((i + 1))
  done
  for at in $(last front | grep -oE 'at [0-9]+,[0-9]+' | cut -c4-); do
    { [ "${at%,*}" -lt 1280 ] && [ "${at#*,}" -lt 720 ]; } || fail "outside the window: $at"
  done
}

part_screens() {
  export XDG_STATE_HOME=$dir/state
  swaymsg -q create_output
  new
  mkdir -p "$XDG_CONFIG_HOME/omaplane"
  printf 'app.screens = All\napp.night = Night\n' >"$XDG_CONFIG_HOME/omaplane/settings.conf"
  start --do look.choose
  holds "no card on any screen" eval 'grep -q "front: .*card ring" "$dir/desk.log"'
  holds "the second screen" eval 'grep -q "^2\.state:" "$dir/desk.log"'
  sleep 1
  local views
  views=$(grep -E '^([0-9]+\.)?front: .*card ring' "$dir/desk.log" | cut -d: -f1 | sort -u | wc -l)
  [ "$views" = 1 ] || fail "the card is on $views screens"
  grim -o HEADLESS-1 "$dir/night.png"
}

checks first-look "$@" -- mouse keys never small screens
