#!/usr/bin/env bash
# Made-up `omarchy-agent-account-add`, `omarchy-default-agent`, account commands, a terminal and a browser opener for
# tools/models-tab.sh, by the name they are called. They keep a small state and write their calls; of what is pasted
# into a sign-in only its length is written.
state=$MODELS_STATE
me=$(basename "$0")
echo "$me $*" >>"$state/../calls"
case $me in
  omarchy-default-agent)
    if [ "${1:-}" = --select ]; then
      echo "$2" >"$state/default"
      # the local model a default of `local` opens, where Omarchy keeps it (the home is the check's own)
      if [ -n "${3:-}" ]; then
        mkdir -p "$HOME/.config/omarchy/defaults"
        echo "$3" >"$HOME/.config/omarchy/defaults/local-model"
      fi
    else
      cat "$state/default" 2>/dev/null
    fi
    exit 0 ;;
  xdg-terminal-exec)
    # a local model's agent and its log run, after what the desk's shell keeper puts before them, so that their
    # words reach their programs as a terminal gives them
    args=("$@")
    for i in "${!args[@]}"; do
      if [ "${args[$i]}" = TERM_PROGRAM_VERSION ]; then args=("${args[@]:i+1}") && break; fi
    done
    case "${args[*]}" in "omarchy-agent --inline --local-model "* | "sh -c omarchy-models logs "*) "${args[@]}" </dev/null >/dev/null || true ;; esac
    exit 0 ;;
  omarchy-agent-account-add) ;;
  # the others only say that they were called
  *) exit 0 ;;
esac
if [ "$1" = --check ]; then
  printf '%s\n' 'claude additional' 'codex additional' 'grok first' 'agy first' 'copilot first' 'cursor first' \
    'muse first' 'opencode first' 'minimax first' 'zai first' 'fireworks first' 'openrouter first' 'deepseek first'
  exit 0
fi
[ "$1" = --events ] || exit 1
shift
trap 'echo "stopped $*" >>"$state/../calls"; exit 130' TERM
if [ "$1" = openrouter ]; then
  echo '@@omarchy key Paste your OpenRouter API key'
  echo '@@omarchy status Paste your OpenRouter API key'
  read -r key
  echo "given ${#key} characters" >>"$state/../calls"
  echo '@@omarchy done Signed in'
  exit 0
fi
echo '@@omarchy status Sign in in the browser window that opened'
echo 'Open https://example.com/sign-in to go on'
echo 'Enter code: ABCD-1234'
sleep 100 &
wait $!
