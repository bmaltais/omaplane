# Characters

A map of signs for omaplane, in one file (`Characters.omaplane`, about 125 KB, 3,392 signs): arrows, maths, currency, punctuation,
Greek, Latin with accents, Cyrillic, boxes, shapes, keys and other symbols, with their Unicode names.

Make it from `desk/`: `tools/pack-app.sh ../apps/characters`. Put the file in `~/Applications`.

## Using it

- Pick a group at the side, or search: words of the name in any order (`arrow right`), a code point (`U+2192`,
  `20AC`), or the sign itself, pasted.
- A press chooses a sign and shows it large, with its name and code point.
- Press it again, press **Copy**, or press `Enter` or `Ctrl+C` to copy it.
- **Favourite** (`Ctrl+D`) keeps a sign in *Favourites*. What you copy is listed in *Recently used*, 60 at the most.
  Both are kept between starts.
- The arrow keys move between signs, `PageUp` and `PageDown` between pages, `Escape` empties the search.

## Not in this version

- **Emoji.** omaplane draws letters from their outlines only, so colour emoji would be empty squares. The emoji
  blocks are left out.
- **Choosing a font.** The app is boxed and sees no fonts: signs are drawn in omaplane's own type and what it falls
  back to. Which signs have a glyph depends on the fonts installed.
- The grid does not scroll by itself to a sign chosen with the arrow keys that lies below what is shown.

## Checks

From the repo's root, `blood test characters`. In a hidden session, from `desk/`: `tools/characters-app.sh`.

## Credits

Names and code points come from the Unicode Character Database 16.0, © Unicode, Inc., under the Unicode License V3
(`licenses/Unicode-3.0.txt`, also inside the app's file). `tools/pack-names.py` writes `src/names.blood` from the copy
Python ships.

The idea of groups, search and a large view of the chosen sign is common to character maps, such as
[Character Map UWP](https://github.com/character-map-uwp/Character-Map-UWP) (MIT) and the Character Viewer of macOS.
No code, data, names or pictures of either are used.
