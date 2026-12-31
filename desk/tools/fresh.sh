# shellcheck shell=bash
# Where a check writes when it is given no folder: a fresh one outside desk, its path said. Not one in build/: a
# check leaves links there, and `blood test` and `lint` refuse a package with links in it.
fresh_out() { # NAME
  local folder
  folder=$(mktemp -d "${TMPDIR:-/tmp}/omaplane-$1.XXXXXX") || return 1
  echo "$1 writes to $folder" >&2
  printf '%s\n' "$folder"
}
