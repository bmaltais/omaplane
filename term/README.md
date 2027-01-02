# The terminal's program

`omaplane-terminal SOCKET APP ID COLS ROWS [ROWS_KEPT]` holds one shell and what is on its screen, for a window of the desk
(`../desk/README.md`, "A terminal"). The desk starts one for each terminal; it is built beside the desk by
`../desk/tools/build.sh`.

- The screen is Blood's `vt`, the shell Blood's `pty` (MIT, <https://github.com/anomalyco/blood>).
- The shell is `$SHELL -l` in the home folder, `/bin/sh` when `SHELL` says none.
- It listens at `SOCKET` (mode 0600, in a folder the desk makes 0700) and hears one desk at a time, of the same user.
- `wire/` says what the two say: one JSON object to a line, with bounds. It sends only the rows that changed, at most
  30 times a second, and only when the last ones have gone.
- It also finds words in all it keeps, gives the address under a cell when the desk asks, clears, and names the
  program in front and its folder for a window's title.
- What the shell prints can only change the screen. The screen's own answers (where the cursor is, what kind of
  terminal it is) go back to the shell; nothing else it asks for is done: no clipboard, no link, no file.
- It sleeps in `poll`. It ends when the shell ends, when the desk says its window is closed and nothing runs under
  the shell (or the person said yes), and after ten minutes with no desk and nothing running.

Another system, or a server behind a web page, can put a program of its own in its place that says the same.
