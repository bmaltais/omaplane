#!/bin/sh
# A made-up app's window for the film: its words, and nothing else. window.sh NAME
o() { printf '\033[38;5;208m%s\033[0m\n' "$1"; }
d() { printf '\033[38;5;245m%s\033[0m\n' "$1"; }
printf '\033[?25l\n'
# two are on paper, two on slate
case $1 in list | letters) printf '\033]11;#fbfbfd\007\033]10;#252a37\007' ;; esac
case $1 in
list)
  o '  Saturday'; echo
  printf '  [x] water the lemon tree\n  [x] mend the kite\n  [ ] bread, two loaves\n  [ ] ring the piano tuner\n  [ ] fold forty paper planes\n  [ ] find the blue scarf\n\n'
  d '  2 of 6 done' ;;
tides)
  o '  Harbour of Nowhere'; d '  tide, in metres'; echo
  n=0
  for v in 6 11 18 24 21 14 8 7 13; do
    n=$((n + 1)); printf '  %02d  \033[38;5;39m' $((n + 4)); i=0
    while [ $i -lt "$v" ]; do printf '▇'; i=$((i + 1)); done; printf '\033[0m\n'
  done ;;
garden)
  o '  Garden book'; echo
  printf '  bed     sown        up\n'; d '  ───────────────────────'
  printf '  beans   12 April    yes\n  chard   20 April    yes\n  leeks    2 May      not yet\n  dill     9 May      yes\n  squash  16 May      two\n\n'
  d '  rain this week: 14 mm' ;;
letters)
  o '  A letter'; echo
  printf '  Dear neighbour,\n\n  the plums are ripe and there are far\n  too many. Come with a basket, any\n  evening, and take what you like.\n\n'
  d '  draft, not sent' ;;
esac
# its name, now that there is something to see
printf '\033]2;%s\007' "$1"
exec sleep 100000
