# Writer

A word processor as one app of omaplane (`Writer.omaplane`): a sheet of paper, typed in. A first version.

The document engine (reading and writing `.docx`, PDF out, the paragraphs and their letters' ways) is taken from
[Blood-Office](https://github.com/saboorsarem/Blood-Office) by **Saboor Sarem**, MIT licence
([office/LICENSE](office/LICENSE)). About Writer says so too.

## What it does

- Styles (title, heading 1 to 3, text, quote, code), bold, italic, underline, sizes, six colours, left, middle, right,
  bullets and numbers; undo and redo; find and replace; the words counted.
- Opens `.docx`, `.md` and `.txt`; saves `.docx` and `.md`; writes PDF.
- Keys: Ctrl+B, I, U, Z, Shift+Z, F, N, O, S, Shift+S.

## Your files are not damaged

Writer keeps less than other word processors write. A file it did not write itself is never saved over: Save asks for
a new name, and the original stays as it was. "Its own" means that writing what was read gives the same bytes again.

## What is lost or missing in this version

- Of a file made elsewhere, the new copy does not have: pictures and drawings, footnotes in their places (their text
  comes as a last paragraph), text boxes, tracked changes, comments, fields, the levels of a list, the styles' own
  letters and spacing.
- Tables are shown, not typed in.
- PDF has Latin letters only: Writer says how many letters came out as `?`.
- A file of up to 8 MB, about 1.2 MB of text (some 400 pages).
- No spelling check, no pages on the screen (one long sheet), no headers or footers to type in, no pictures, no links.

## The engine

`office/` holds the five files of it that Writer needs, at the commit in [office/UPSTREAM](office/UPSTREAM), with our
changes kept in the copy and merged with what is new there by `desk/tools/upstream.sh apps/writer/office --take`
(as `pdf/` and `text/`). Changed here: a short row of a table is filled; a tab stop is no tab; `strike` off is read;
numbered lists stay numbered; paragraphs of one cell are lines of it; merged cells keep their place; no coloured table
heads. `office/src/decimal.blood` is the number writing of its `formula.blood`.

## Working on it

`blood test --release apps/writer` from the repo's root; `tools/writer-app.sh` in `desk/` runs the app in a hidden
session in both looks. How a page is typed in: [desk/README.md](../../desk/README.md), "A page that is typed in".
