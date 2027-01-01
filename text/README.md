# The text of an editor

From [Scarlet](https://github.com/parthchilwerwar/Scarlet) by parthchilwerwar (MIT, `LICENSE` here, unchanged): its
`text/` package, which is plain Blood over `std`. `UPSTREAM` names the commit and the files;
`desk/tools/upstream.sh text` shows what is new there, and with `--take` merges it in. The namespace is
still `scarlet.text`, so that a later version is easy to take over. The desk's `edit` part (`desk/README.md`, Apps in
one file) is a thin layer over it.

Taken, each from the file of the same name in Scarlet's `text/` at that commit: `buffer`, `doc`, `moves`, `find`,
`write`, `widths`, and the tests `text_tests` and `widths_tests` (all `.blood`, here in `src/`).

Left out: `blocks` (proposed changes, which need a `diff` package), `units` (places as language servers count them),
their tests, and `bench`.

Changed:
- `shift.blood` is new: the one thing `doc` takes of `blocks`, the struct `Shift`, as it stood there.
- `write.blood`: brackets and quotes no longer close by themselves (`PAIRS` is empty), and Backspace no longer takes
  both halves of an empty pair (nor reads the byte after the caret for it). That is for code; here the editor is a plain
  text one.
- `text_tests.blood`: the test "brackets and quotes" went with them.
