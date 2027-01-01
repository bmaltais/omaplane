# A picture with objects over it

From [Bloodshot](https://github.com/eduardozf/bloodshot) by eduardozf (MIT, `LICENSE` here, unchanged), commit
`89925561237939e79ccfc7534d410b5c536f7831`: a part of its `shot/` package, the half with no host access. The
namespace is still `shot`. `UPSTREAM` lists the files, for merging in later versions.

Taken, from the file of the same name in `shot/`: `color`, `geom`, `object`, `doc`, `paint`, `render`, `extend`,
`font`, `command` (`render.encode` needs it) and the tests `color_tests`, `paint_tests`, `font_tests`, `model_tests`.

Left out: `measure`, `stitch`, `peek`, `shutter`, `speed`, `typing` and their tests (screen capture, scrolling
capture, sound, a ruler, and text editing with a caret).

Changed, as little as possible, so that their files still merge:
- `object.blood`, `render.blood`: one more kind, `Fill` (the bucket), which upstream has none of. Each is a line that
  calls into `fill.blood`.
- `model_tests.blood`: the tests of what was left out are removed.

Ours: `fill.blood` (the runs of a fill and the flood that finds them) and `fill_tests.blood`.
