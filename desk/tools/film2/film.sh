#!/usr/bin/env bash
# The finished film out of the three clips, with its sound: the opening (the paper clip's first part), the tour, the
# desk really used in 3D, the landing and the end card (the paper clip's rest, so that last and first picture meet).
# Needs ffmpeg and numpy. The clips are made by play.sh, tour.sh and used.sh, each into a folder of its own:
#   tools/film2/film.sh PAPER.mp4 TOUR.mp4 USED.mp4 OUT_DIR
# writes OUT_DIR/omaplane-film.mp4 (60 s), omaplane-film-short.mp4 (28 s) and a sheet of each, a picture a second.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
paper=$1 tour=$2 used=$3 out=$4
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# cut NAME FILE FROM SECONDS [HOLD_AT HOLD]: a part, lossless; with HOLD, the picture at HOLD_AT stands HOLD s longer
cut() {
  local name=$1 file=$2 from=$3 long=$4 more=
  if [ $# -gt 4 ]; then
    more=",loop=loop=$(awk -v h="$6" 'BEGIN { printf "%d", h * 24 }'):size=1:start=$(awk -v a="$5" -v f="$from" 'BEGIN { printf "%d", (a - f) * 24 }')"
  fi
  ffmpeg -v error -y -i "$file" -vf "trim=start=$from:duration=$long,setpts=PTS-STARTPTS$more,setpts=N/24/TB,fps=24,format=yuv420p" \
    -c:v libx264 -qp 0 -preset ultrafast "$work/$name.mp4"
}
long_of() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1"; }
# join OUT OVER PART...: the parts, each dissolving into the next over OVER s
join() {
  local out=$1 over=$2 i=0 at=0 last='[0:v]' graph=
  shift 2
  local inputs=()
  for part in "$@"; do
    inputs+=(-i "$work/$part.mp4")
    if [ $i -gt 0 ]; then
      graph+="${last}[$i:v]xfade=transition=fade:duration=$over:offset=$(awk -v a="$at" -v o="$over" 'BEGIN { printf "%.4f", a - o }')[v$i];"
      last="[v$i]"
      at=$(awk -v a="$at" -v o="$over" -v l="$(long_of "$work/$part.mp4")" 'BEGIN { printf "%.4f", a + l - o }')
    else
      at=$(long_of "$work/$part.mp4")
    fi
    i=$((i + 1))
  done
  ffmpeg -v error -y "${inputs[@]}" -filter_complex "${graph%;}" -map "$last" -c:v libx264 -qp 0 -preset ultrafast "$out"
}
# finish PICTURES EVENTS OUT RATE_OPTIONS...: the sound made for its length at -16 LUFS, and the file
finish() {
  local pictures=$1 events=$2 file=$3 long loud
  shift 3
  long=$(long_of "$pictures")
  python3 "$here/music.py" "$work/music.wav" "$long" "$events"
  loud=$(ffmpeg -nostats -i "$work/music.wav" -af ebur128 -f null - 2>&1 | awk '$1 == "I:" { v = $2 } END { print v }')
  ffmpeg -v error -y -i "$pictures" -i "$work/music.wav" -map 0:v -map 1:a \
    -af "volume=$(awk -v l="$loud" 'BEGIN { printf "%.2f", -16 - l }')dB,alimiter=limit=0.84:level=false" \
    -c:v libx264 -preset slow "$@" -pix_fmt yuv420p -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
    -c:a aac -b:a 160k -ar 48000 -movflags +faststart -shortest "$file"
  ffmpeg -v error -y -i "$file" -vf "fps=1,scale=384:216,tile=6x$(awk -v l="$long" 'BEGIN { printf "%d", (l + 5.99) / 6 }')" \
    -frames:v 1 -update 1 "${file%.mp4}-sheet.png"
}
mkdir -p "$out"
cut opening "$paper" 0 6.0
# the tour, less the second in which the Settings window opens (the desk moves the windows aside and back, which
# reads as a fault at 24 pictures a second): the Start pane dissolves into the window
cut tour1 "$tour" 0 14.35
cut tour2 "$tour" 15.4 18.1
join "$work/tour.mp4" 0.4 tour1 tour2
cut used "$used" 0 15.6
# the end card stands 2.4 s longer than in the paper clip
cut end "$paper" 5.6 5.4 9.6 2.4
join "$work/long.mp4" 0.4 opening tour used end
cat >"$work/long.events" <<'E'
2.3 whoosh
5.6 whoosh
8.7 click
12.2 click
13.6 click
15.0 whoosh
17.7 click
19.9 click
22.05 soft
23.75 soft
25.75 click
28.15 whoosh
29.95 soft
31.45 soft
31.75 chime
42.7 click
45.15 click
47.15 click
47.35 key
47.55 key
47.75 key
47.95 key
49.05 soft
53.95 land
E
finish "$work/long.mp4" "$work/long.events" "$out/omaplane-film.mp4" -crf 18

cut s1 "$paper" 0 4.4
cut s2 "$tour" 2.2 4.6
cut s3 "$tour" 8.8 2.6
cut s4 "$tour" 17.6 4.8
cut s5 "$tour" 24.0 4.4
cut s6 "$used" 9.2 4.0
cut s7 "$paper" 5.8 5.2
join "$work/short.mp4" 0.35 s1 s2 s3 s4 s5 s6 s7
cat >"$work/short.events" <<'E'
2.3 whoosh
4.95 click
9.0 whoosh
11.1 soft
14.9 click
15.6 whoosh
24.0 land
E
finish "$work/short.mp4" "$work/short.events" "$out/omaplane-film-short.mp4" -crf 20 -maxrate 3800k -bufsize 7600k
