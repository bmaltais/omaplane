# shellcheck shell=bash
# Sourced by the tools: text to evdev key codes of a US keyboard, sent to the host.
declare -A code=([1]=2 [2]=3 [3]=4 [4]=5 [5]=6 [6]=7 [7]=8 [8]=9 [9]=10 [0]=11 [-]=12 [=]=13
  [q]=16 [w]=17 [e]=18 [r]=19 [t]=20 [y]=21 [u]=22 [i]=23 [o]=24 [p]=25
  [a]=30 [s]=31 [d]=32 [f]=33 [g]=34 [h]=35 [j]=36 [k]=37 [l]=38 [\;]=39 [\']=40
  [z]=44 [x]=45 [c]=46 [v]=47 [b]=48 [n]=49 [m]=50 [,]=51 [.]=52 [/]=53)
declare -A shifted=([_]=12 [+]=13 [:]=39 [\"]=40 [\<]=51 [\>]=52 [\?]=53)

tap() {
  cmd key "$1" down
  cmd key "$1" up
}

type_text() {
  local i c
  for ((i = 0; i < ${#1}; i++)); do
    c=${1:i:1}
    if [[ $c == " " ]]; then
      tap 57
    elif [[ $c == $'\n' ]]; then
      tap 28
    elif [[ -n ${shifted[$c]:-} ]]; then
      cmd key 42 down
      tap "${shifted[$c]}"
      cmd key 42 up
    elif [[ -n ${code[${c,,}]:-} ]]; then
      if [[ $c == [A-Z] ]]; then
        cmd key 42 down
        tap "${code[${c,,}]}"
        cmd key 42 up
      else
        tap "${code[$c]}"
      fi
    else
      echo "no key for '$c'"
      return 1
    fi
  done
}
