#!/usr/bin/env bash
# omaplane's stand-in for Omarchy's omarchy-menu-select and omarchy-menu-input (tools/build.sh copies it under both
# names). It is first on the PATH of what omaplane starts from Omarchy's menu, and nowhere else: it asks in omaplane
# and answers as Omarchy's does, with the same arguments, output and exit status. Whatever it cannot do (arguments it
# does not know, omaplane gone or silent) goes to Omarchy's own.
#
# OMAPLANE_ASK: the asking desk's folder, which only the person can read. A question is a folder of its own in it:
# `ask` (JSON), then the desk's `seen`, then `answer` (none: dismissed) and `done`.
set -uo pipefail

name=${0##*/}
# It must never run itself: a command that calls itself fills the machine with processes.
if [ -n "${OMAPLANE_ASKING:-}" ]; then
  echo "$name: omaplane's stand-in was run inside itself; not run again" >&2
  exit 70
fi
export OMAPLANE_ASKING=1
# Its folder leaves PATH before anything else is run, and so does every other copy's (`.omaplane-ask` marks them).
kept=
IFS=: read -ra folders <<<"$PATH"
for folder in "${folders[@]}"; do
  [[ -e ${folder:-.}/.omaplane-ask || ${folder:-.} -ef ${0%/*} ]] && continue
  kept+=${kept:+:}$folder
done
PATH=$kept

original=("$@")
options=()
from_input=0
question=

hand_over() {
  [ -z "$question" ] || rm -rf -- "$question"
  local real
  real=$(command -v "$name") || real=${OMARCHY_PATH:-/usr/share/omarchy}/bin/$name
  if [[ ! -x $real || $real -ef $0 ]]; then
    echo "$name: Omarchy's own is not found" >&2
    exit 127
  fi
  # options read from the input are given to it the same way
  if ((from_input)); then
    printf '%s\n' "${options[@]}" | "$real" "${original[@]}"
    exit
  fi
  exec "$real" "${original[@]}"
}

# ---- the arguments, as Omarchy's take them; anything else is for Omarchy's own to answer
kind=${name#omarchy-menu-}
multiple=false
selected=()
size() { [[ ${1:-} =~ ^[+]?0*[1-9][0-9]*$ ]]; }
case $kind in
select)
  (($# > 0)) && [[ $1 != -h && $1 != --help ]] || hand_over
  prompt=$1
  shift
  while (($# > 0)) && [[ $1 != -- ]]; do
    options+=("$1")
    shift
  done
  (($# > 0)) && shift
  while (($# > 0)); do
    case $1 in
    --multiple) multiple=true ;;
    --selected)
      (($# > 1)) || hand_over
      selected+=("$2")
      shift
      ;;
    --width | --height | --maxheight)
      size "${2:-}" || hand_over
      shift
      ;;
    *) hand_over ;;
    esac
    shift
  done
  if ((${#options[@]} == 0)) && [[ ! -t 0 ]]; then
    mapfile -t options
    from_input=1
  fi
  ((${#options[@]} > 0)) || hand_over
  ;;
input)
  prompt=${1:-Input}
  (($# > 0)) && shift
  while (($# > 0)); do
    if [[ $1 != --width ]] || ! size "${2:-}"; then hand_over; fi
    shift 2
  done
  ;;
*) hand_over ;;
esac

# ---- is omaplane there
door=${OMAPLANE_ASK:-}
[[ -n $door && -p $door/door && -r $door/pid ]] || hand_over
desk=$(<"$door/pid")
if ! [[ $desk =~ ^[0-9]+$ ]] || ! kill -0 "$desk" 2>/dev/null; then hand_over; fi

umask 077
question=$(mktemp -d "$door/q.XXXXXX") || { question=; hand_over; }
trap 'rm -rf -- "$question"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

jq -nc --arg kind "$kind" --arg prompt "$prompt" --argjson multiple "$multiple" \
  --argjson selected "$( ((${#selected[@]})) && printf '%s\0' "${selected[@]}" | jq -Rsc 'split("\u0000")[:-1]' || echo '[]')" \
  '{kind: $kind, prompt: $prompt, multiple: $multiple, selected: $selected, options: $ARGS.positional}' \
  --args -- "${options[@]}" >"$question/ask.new" || hand_over
mv "$question/ask.new" "$question/ask" || hand_over
# opened for reading too, so that this never waits when nobody listens
{ printf '%s\n' "${question##*/}" 1<>"$door/door"; } 2>/dev/null || hand_over

for ((i = 0; i < 60; i++)); do
  [[ -e $question/seen ]] && break
  sleep 0.05
done
[[ -e $question/seen ]] || hand_over

# ---- the person's time
looked=0
until [[ -e $question/done ]]; do
  sleep 0.05
  if ((++looked % 10 == 0)); then
    kill -0 "$desk" 2>/dev/null || hand_over
  fi
done
[[ -s $question/answer ]] || exit 1
cat "$question/answer"
