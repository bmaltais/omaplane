# Paint

Pictures drawn with the pointer, an app of one file on the part `canvas` ([desk/README.md](../../desk/README.md), "Apps
in one file"). `desk/tools/pack-app.sh apps/paint OUT` makes `OUT/Paint.omaplane`.

The keys show drawings (`src/signs.blood`, our own); the name comes under the pointer.

It has three faces (`looks/`): Skylight's ribbon, the plain one, and in Glass a toolbar in the title row (value
`bar = "toolbar"`): groups of keys as capsules, shapes, colours and widths in popovers, what does not fit behind
">>", the zoom at the foot. There New, Open and Save are the menu's and the keys' alone.

| Tool | Key | |
|---|---|---|
| Pencil | `P` | hard pixels |
| Brush | `B` | smooth, two and a half times the width |
| Eraser | `E` | paints white, four times the width |
| Fill | `F` | the area of one colour round the pointer |
| Line, Box, Oval, Arrow | `L` `R` `O` `A` | `Shift`: every eighth of a turn, or square |
| Text | `T` | click and type; `Enter` puts it down, `Shift+Enter` a new line, `Esc` drops it |
| Pick | `I` | takes a colour from the picture |
| Select | `V` | drag to move; arrows move a pixel (`Shift`: ten); `Del` takes away |

The left button draws with the first colour, the right one with the second; the right button on a colour makes it the
second, `X` swaps them. `[` `]` change the width, `+` `-` the zoom (`Ctrl+0`: 100 %), the arrows move a large picture.
`Ctrl+Z`, `Ctrl+Shift+Z` or `Ctrl+Y`, `Ctrl+N` for a new picture.

## Files

Pictures are PNG files, opened and saved in omaplane's chooser: `Ctrl+O`, `Ctrl+S`, `Ctrl+Shift+S`, the File menu and
the keys **Open** and **Save**. Paint also opens a `.png` from the Files window (Open With) or dropped on its window.
The title says the file's name and marks unsaved changes; **New**, opening another file and closing the window ask
about them first. What is see-through in a file is laid on white. A file that is no PNG, or larger than the limits, is
refused in the foot line, and the picture there is stays.

## Limits

An app has 64 MB and a fixed budget of work for each event, so:

- A picture is at most 2048 on a side and 2,304,000 pixels (1920 × 1200).
- The last 200 steps undo. At most 300 objects and 60,000 of their points stay movable, and no more ink than can be
  drawn again in one go (about 6 million pixels of a brush); older ones become part of the picture. So after very broad
  scribbles fewer steps undo.
- One fill covers at most 20,000 rows of pixels; a more intricate area is said to be too much.
- A text is at most 200 letters, in Selawik.

## Not yet

- JPEG and other kinds of picture; recent files. A picture not saved is gone if the app stops or the desk ends: only
  the tool, the colours, the width and the size are kept.
- Copy, paste and resizing of what is chosen; turning, cropping and scaling the picture (`shot` can do them).
- The wheel does not zoom or scroll: the canvas hears strokes only.

## Code

`src/pic.blood` the picture, its steps and its PNG, `src/file.blood` its file, `src/app.blood` the tools, `src/view.blood` the keys and menus,
`src/lib.blood` the events, `shot/` from Bloodshot. The looks (`looks/`) place the same parts: `plain`, `glass`,
`skylight`. Tests: `blood test paint` and `blood test shot` from the repo's root; in a window
`desk/tools/paint-app.sh [OUT [glass|sky|plain]]`.
