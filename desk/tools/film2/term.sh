#!/bin/sh
# The film's terminal window: a month and a folder, as anybody's terminal. term.sh NAME
printf '\n'
cal -n 2 --color=always
printf '\n\033[38;5;208mdesk $\033[0m ls\n'
printf 'holiday  invoices  music  notes  pictures  recipes\n\n\033[38;5;208mdesk $\033[0m '
# its name, now that there is something to see
printf '\033]2;%s\007' "$1"
exec sleep 100000
