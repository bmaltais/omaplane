#!/usr/bin/env bash
# Joins takes in the order given into one film at 60 pictures a second, its sound at -16 LUFS with peaks under
# -1 dB, and a sheet of it with a picture a second. A part is FILE or FILE:SECONDS (only so much of it).
#   tools/film3/join.sh OUT.mp4 PART...
set -euo pipefail
out=$1
shift
inputs=()
graph=
join=
n=0
for part in "$@"; do
  file=${part%:*}
  long=()
  [ "$file" = "$part" ] || long=(-t "${part##*:}")
  inputs+=("${long[@]}" -i "$file")
  graph+="[$n:v]scale=1920:1080,fps=60,format=yuv420p,setsar=1[v$n];"
  length=${part##*:}
  [ "$file" != "$part" ] || length=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$file")
  # the sound of a part is as long as its pictures; a part without any is silent
  if ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$file" | grep -q .; then
    graph+="[$n:a]aresample=48000,aformat=channel_layouts=stereo,apad,atrim=duration=$length[a$n];"
  else
    graph+="anullsrc=r=48000:cl=stereo,atrim=duration=$length[a$n];"
  fi
  join+="[v$n][a$n]"
  n=$((n + 1))
done
ffmpeg -v error -y "${inputs[@]}" -filter_complex "${graph}${join}concat=n=$n:v=1:a=1[v][s];[s]loudnorm=I=-16:TP=-1.5:LRA=20,aresample=48000[a]" \
  -map '[v]' -map '[a]' -c:v libx264 -preset medium -crf 18 -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
  -c:a aac -b:a 192k -movflags +faststart "$out"
seconds=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out")
ffmpeg -v error -y -i "$out" -vf "fps=1,scale=320:180,tile=6x$(awk -v l="$seconds" 'BEGIN { printf "%d", (l + 6.99) / 6 }')" \
  -frames:v 1 -update 1 "${out%.mp4}-sheet.png"
