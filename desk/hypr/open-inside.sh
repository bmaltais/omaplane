#!/bin/bash
# omaplane-stand-in: put here and taken away by omaplane (Settings: "Open links here"; install.sh keys, no-keys).
# Installed in ~/.local/bin under the names of the launchers Omarchy's programs call. While the active window is
# omaplane, the real command is run with the environment omaplane's own apps get, so that it opens there; in every
# other case, and on any doubt, it is run with the environment untouched. To be rid of it, delete the file.
name=${0##*/}
self=${BASH_SOURCE[0]}
own=${self%/*}
[[ $own != "$self" ]] || own=.

# The first program of our name in PATH that is not us: not in our folder, by whatever path it is named, and no copy
# of this file, wherever it lies.
find_real() {
  local -a dirs
  local dir file line n
  IFS=: read -r -a dirs <<<"${PATH-}"
  for dir in "${dirs[@]}"; do
    [[ $dir == /* && ! $dir -ef $own ]] || continue
    file=$dir/$name
    [[ -f $file && -x $file && ! $file -ef $self ]] || continue
    n=0
    while ((n++ < 3)) && IFS= read -r -n 200 line; do
      [[ $line != "# omaplane-stand-in:"* ]] || continue 2
    done 2>/dev/null <"$file"
    real=$file
    return 0
  done
  return 1
}

# How often this name has passed here already, and whether the last could be what called us: exec keeps the process,
# a command called by name is its child. A shell inside a terminal we opened is neither, and is served as any other.
passed=0 again=""
for word in ${OMAPLANE_OPEN_VIA-}; do
  [[ $word == "$name="* ]] || continue
  ((passed++))
  [[ $word != "$name=$$" && $word != "$name=$PPID" ]] || again=yes
done

if ! find_real; then
  echo "omaplane: $name: there is no such command beside omaplane's stand-in $self" >&2
  exit 127
fi
if [[ (-n $again && $passed -ge 2) || $passed -ge 16 ]]; then
  echo "omaplane: $name keeps calling itself ($real)" >&2
  exit 127
fi

# Gives ourselves the environment of the omaplane that is in front; false, with nothing changed, when none is.
enter() {
  local pid file key value stat line
  local file_pid="" since="" display="" stand_ins="" browsers=""
  local -a fields parts
  [[ ${XDG_RUNTIME_DIR-} == /* && -n ${HYPRLAND_INSTANCE_SIGNATURE-} ]] || return 1
  pid=$(timeout 1 hyprctl activewindow -j 2>/dev/null | jq -r 'select(.class == "omaplane") | .pid' 2>/dev/null) || return 1
  [[ $pid =~ ^[0-9]+$ ]] || return 1
  file=$XDG_RUNTIME_DIR/omaplane/$pid.env
  [[ -f $file && -O $file && ! -L $file ]] || return 1
  # read as data: these names and no others
  while IFS= read -r line; do
    key=${line%%=*} value=${line#*=}
    case $key in
      OMAPLANE_PID) file_pid=$value ;;
      OMAPLANE_SINCE) since=$value ;;
      OMAPLANE_STAND_INS) stand_ins=$value ;;
      WAYLAND_DISPLAY) display=$value ;;
      CHROME_CONFIG_HOME) browsers=$value ;;
    esac
  done <"$file"
  # of the omaplane that runs now, not of a dead one whose number has come round again
  [[ $file_pid == "$pid" && -n $since && -n $display ]] || return 1
  IFS= read -r -d '' stat 2>/dev/null <"/proc/$pid/stat"
  read -r -a fields <<<"${stat##*) }"
  [[ ${fields[19]-} == "$since" ]] || return 1
  if [[ $display == /* ]]; then [[ -S $display ]] || return 1; else [[ -S $XDG_RUNTIME_DIR/$display ]] || return 1; fi
  # it is in there already
  [[ ${WAYLAND_DISPLAY-} != "$display" ]] || return 1

  unset DISPLAY XAUTHORITY SWAYSOCK HYPRLAND_INSTANCE_SIGNATURE WAYLAND_SOCKET XDG_ACTIVATION_TOKEN \
    DESKTOP_STARTUP_ID OMAPLANE_VIA
  # an editor may go on in the caller's own terminal, tmux and all
  [[ $name == omarchy-launch-editor ]] || unset TMUX TMUX_PANE
  export WAYLAND_DISPLAY=$display XDG_SESSION_TYPE=wayland OMAPLANE_START=$pid.0
  [[ -z $browsers || -n ${CHROME_USER_DATA_DIR-} ]] || export CHROME_CONFIG_HOME=$browsers
  # omaplane's own stand-ins first: a browser is started through systemd-run, which does not pass our environment on
  if [[ $stand_ins == /* && -d $stand_ins ]]; then
    IFS=: read -r -a parts <<<"$PATH"
    PATH=$stand_ins
    for value in "${parts[@]}"; do [[ $value == */omaplane/bin ]] || PATH+=:$value; done
    export PATH
  fi
}

# a second pass goes straight to the real one
[[ -n $again ]] || enter
export OMAPLANE_OPEN_VIA="${OMAPLANE_OPEN_VIA-}${OMAPLANE_OPEN_VIA:+ }$name=$$"
exec "$real" "$@"
