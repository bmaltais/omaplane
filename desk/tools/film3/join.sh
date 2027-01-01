#!/usr/bin/env bash
# Joins takes in the order given into one film at 1920x1080 and 60 pictures a second, each dissolving into the next,
# with the music under all of it (mix.py) at -16 LUFS and peaks under -1 dB, and a sheet of it with a picture a second.
#   tools/film3/join.sh OUT.mp4 MUSIC.wav PART...
# PART is FILE, and after commas any of: from=S (start there), long=S (only so much), hold=AT+S (the picture at AT of
# the file stands S longer), live (its recorded sound is the desk's own, the music app's in it; one part).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1 music=$2
shift 2
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
over=0.4
inputs=()
graph=
last='[v0]'
at=0
live=
live_at=0
n=0
for part in "$@"; do
  IFS=, read -r -a words <<<"$part"
  file=${words[0]}
  from=0 long='' hold='' here_live=''
  for word in "${words[@]:1}"; do
    case $word in
      from=*) from=${word#*=} ;;
      long=*) long=${word#*=} ;;
      hold=*) hold=${word#*=} ;;
      live) here_live=1 ;;
      *) echo "no such word: $word" >&2 && exit 1 ;;
    esac
  done
  [ -n "$long" ] || long=$(awk -v l="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$file")" -v f="$from" 'BEGIN { printf "%.4f", l - f }')
  more=
  if [ -n "$hold" ]; then
    more=",loop=loop=$(awk -v h="${hold#*+}" 'BEGIN { printf "%d", h * 60 }'):size=1:start=$(awk -v a="${hold%+*}" -v f="$from" 'BEGIN { printf "%d", (a - f) * 60 }'),setpts=N/60/TB"
    long_in=$long
    long=$(awk -v l="$long" -v h="${hold#*+}" 'BEGIN { printf "%.4f", l + h }')
  else
    long_in=$long
  fi
  inputs+=(-i "$file")
  graph+="[$n:v]fps=60,trim=start=$from:duration=$long_in,setpts=PTS-STARTPTS$more,trim=duration=$long,scale=1920:1080,format=yuv420p,setsar=1,settb=1/60[v$n];"
  if [ $n -gt 0 ]; then
    at=$(awk -v a="$at" -v o="$over" 'BEGIN { printf "%.4f", a - o }')
    graph+="${last}[v$n]xfade=transition=fade:duration=$over:offset=${at}[x$n];"
    last="[x$n]"
  fi
  if [ -n "$here_live" ]; then live=$file live_at=$at; fi
  at=$(awk -v a="$at" -v l="$long" 'BEGIN { printf "%.4f", a + l }')
  n=$((n + 1))
done
[ -n "$live" ] || { echo "no part is live" >&2; exit 1; }
timeout 200 python3 "$here/mix.py" "$work/sound.wav" "$music" "$at" "$live" "$live_at" "$over"
loud=$(ffmpeg -hide_banner -nostats -i "$work/sound.wav" -af ebur128 -f null - 2>&1 | awk '$1 == "I:" { v = $2 } END { print v }')
gain=$(awk -v l="$loud" 'BEGIN { printf "%.2f", -16 - l }')
timeout 500 ffmpeg -v error -y "${inputs[@]}" -i "$work/sound.wav" -filter_complex "${graph%;}" -map "$last" -map "$n:a" \
  -af "volume=${gain}dB,alimiter=limit=0.84:level=false" -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:a aac -b:a 192k -ar 48000 -movflags +faststart "$out"
ffmpeg -v error -y -i "$out" -vf "fps=1,scale=320:180,tile=6x$(awk -v l="$at" 'BEGIN { printf "%d", (l + 5.99) / 6 }')" \
  -frames:v 1 -update 1 "${out%.mp4}-sheet.png"
ffmpeg -hide_banner -nostats -i "$out" -vn -af ebur128=peak=true -f null - 2>&1 | grep -E "^ +(I|Peak):"
ffprobe -v error -show_entries stream=codec_type,width,height,avg_frame_rate,nb_frames -show_entries format=duration -of compact=p=0 "$out"
