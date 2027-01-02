# The PDF engine

From [sanguina](https://github.com/rafadc/sanguina) by Rafa de Castro (MIT, `LICENSE` here, unchanged; the fonts and
the names of glyphs in `src/font_data.blood` have their own notices, `THIRD-PARTY-NOTICES.md`, unchanged): its
`engine/`, plain Blood over `std`, without its reader window or its command. It and our program
(`reader/`) are a workspace of their own, outside the repo's. `UPSTREAM` names the commit and the
files; `desk/tools/upstream.sh pdf` shows what is new there, and with `--take` merges it in. The namespace is still
`sg`, so that a later version is easy to take over.

Only `omaplane-pdf` (`reader/`) is built with it: a PDF is a stranger's file, read in a box, never in the desk.

Taken: every `.blood` file of `engine/`, into `engine/src/`.

Changed, to build with Blood 0.0.30 (it was written for 0.0.23):
- `impl` without `pub` or `priv`; what `d.get` gives is named before `d.st` is looked into (`crypt`, `font`, `info`, `text`).
- `interp.blood`, `shade.blood`: a `.clone()` in a test each.
- `engine/package.blood` is ours: a library named after the namespace.

Used by our program besides, outside this folder: `reader/src/find.blood` is sanguina's `reader/find.blood` with its
namespace and test name changed and `look` taking characters (`upstream.sh` does not follow it), and the selection there does as its
`reader/select.blood` does.
