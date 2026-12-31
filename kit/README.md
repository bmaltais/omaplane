# The kit

What omaplane's looks are made of, a Blood package of its own: the files of looks, materials, colours and bars, presets, the numbers of a
look resolved from them, and the two shared shapes that are here already, a tab of the window's edge and its pane of
glass.

**Who may use it:** the desk and any package above the engine. The kit itself uses the engine and `thing` (the places
at the window's edge) and nothing of the desk or the space; the compiler and `../desk/tools/blocks.sh` refuse it.

| File | What |
|---|---|
| `src/shelf.blood` | the looks there are, as the folders hold them: their order, what each lies over, and what a change of a file means |
| `src/bars.blood` | a bar's file (a dock, a tab, a taskbar) as plain values: its pane, its pieces, what a person may set |
| `src/formula.blood` | a number as a bar's file writes it, worked out with the names given |
| `src/pages.blood` | the file of a settings window's pages as plain values: sizes, signs, pages, boxes, rows |
| `src/sets.blood` | a look's file into its numbers, the materials its parts name and the lines it says about itself |
| `src/wallpaper.blood` | what a ground's wallpaper is: a look's line, who wins over it, a wash's file |
| `src/materials.blood` | material files, the shipped ones and a person's own, and the pane of glass |
| `src/pictured.blood` | a material's folder of pictures: which file is what, and what colour they give the material |
| `src/look.blood`, `look_parts.blood` | a set's numbers resolved into one `Look` |
| `src/globals.blood` | a look, day or night and an accent as the engine's light and materials |
| `src/colour.blood`, `paint.blood` | accents, contrast and the rules that keep words readable; a look's colours out of its files |
| `src/plain.blood` | the program's own look, for when no file can be read |
| `src/presets.blood` | presets' files: a look's name and the numbers that differ |
| `src/range.blood` | the range of each number of a set, and how a number is written |
| `src/tab.blood`, `glass.blood` | a tab's outline and how it opens; the panes of see-through glass |

## A theme of your own

No code: files in `$XDG_CONFIG_HOME/omaplane`, shown as soon as they are saved.

1. `looks/dusk.toml`: `base = moulded` (any look), then `colours = dusk` and, if you like, `accent = indigo`.
2. `colours/dusk.toml`: `[day]` and `[night]` with lines such as `canvas = "#c9b6e4"`; what is left out is grey,
   and words that could not be read are mended and said.
3. Below the first lines of the look, only what differs from its base (`[dial]`, `material = rubber`).
4. Choose Dusk where looks are chosen.

The whole format, with an example: [`../desk/README.md`](../desk/README.md#looks).

## Using it

```
let said: Vec<str> = []                                  // what had to be said about a person's files
let lib = kit.materials.Library.open("../looks", "", mut said) // the looks folder, seen from desk/
let set = kit.sets.Set.load("../looks/sets/moulded.toml")?
lib.into_set(mut set, mut said)
let look = kit.look.Look.of(set)?                        // every number a page is drawn from
let accent = kit.colour.accent(look.paint, 0, 0, false)  // the first accent, by day
let edge = kit.tab.outline(engine.geom.rect(100.0, 0.0, 224.0, kit.tab.DEEP), kit.tab.SHOULDER)
```

A package that uses it names it in its `package.blood`:
`Dep { name: "kit", source: .Path { path: "../kit" }, allow_ffi: true, caps: [.Fs] }`.

## Not here yet

The parts themselves (keys, knobs, sliders, plates, bars, the text field) are still drawn in `../desk/src`
(`scene.blood`, `parts.blood` and their neighbours). The desk's table of settings, the person's changes to a look
and their undo stay in the desk, as they also hold the desk's own habits.

`blood test kit` from the repository's root.
