# shellcheck shell=bash
# Sourced by the tools that make a session of their own (blood/tools/headless.sh, env.sh): nothing started in it
# outlives it.

# Ends every process started with the runtime folder $1: asks, then a moment later takes what is left. By what
# each process was given, not by name, and never this shell.
sweep() {
  local signal at pid found
  # never a real session's: only a folder made for a test
  case $1 in '' | /run/user/*) return 0 ;; esac
  for signal in TERM KILL; do
    found=0
    for at in /proc/[0-9]*/environ; do
      pid=${at#/proc/}
      pid=${pid%/environ}
      [ "$pid" != "$$" ] && [ "$pid" != "$BASHPID" ] || continue
      if { grep -qzxF "XDG_RUNTIME_DIR=$1" "$at"; } 2>/dev/null; then
        kill -s "$signal" "$pid" 2>/dev/null && found=1
      fi
    done
    [ "$found" = 1 ] || return 0
    if [ "$signal" = TERM ]; then sleep 0.3; fi
  done
}
