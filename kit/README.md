# The kit

What omaplane's looks are made of, a Blood package of its own: sets, materials, presets, colours, the numbers of a
look resolved from them, and the two shared shapes that are here already, a tab of the window's edge and its pane of
glass.

**Who may use it:** the desk and any package above the engine. The kit itself uses the engine and `thing` (the places
at the window's edge) and nothing of the desk or the space; the compiler and `../desk/tools/blocks.sh` refuse it.

| File | What |
|---|---|
| `src/sets.blood` | a set file of `../looks/sets` into its numbers and the materials its parts name |
| `src/materials.blood` | material files, the shipped ones and a person's own |
| `src/look.blood`, `look_parts.blood` | a set's numbers resolved into one `Look` |
| `src/globals.blood` | a look, a theme and an accent as the engine's light and materials |
| `src/colour.blood` | the themes' colours, the accents, contrast |
| `src/presets.blood` | presets' files: a built-in look and the numbers that differ |
| `src/range.blood` | the range of each number of a set, and how a number is written |
| `src/tab.blood`, `glass.blood` | a tab's outline and how it opens; its pane as see-through glass |

## Using it

```
let said: Vec<str> = []                                  // what had to be said about a person's files
let lib = kit.materials.Library.open("../looks", "", mut said) // the looks folder, seen from desk/
let set = kit.sets.Set.load("../looks/sets/moulded.toml")?
lib.into_set(mut set, mut said)
let look = kit.look.Look.of(set)?                        // every number a page is drawn from
let accent = kit.colour.accent(0, 0, false)              // the first accent, by day
let edge = kit.tab.outline(engine.geom.rect(100.0, 0.0, 224.0, kit.tab.DEEP), kit.tab.SHOULDER)
```

A package that uses it names it in its `package.blood`:
`Dep { name: "kit", source: .Path { path: "../kit" }, allow_ffi: true, caps: [.Fs] }`.

## Not here yet

The parts themselves (keys, knobs, sliders, plates, bars, the text field) are still drawn in `../desk/src`
(`scene.blood`, `parts.blood` and their neighbours). The desk's table of settings, the person's changes to a look
and their undo stay in the desk, as they also hold the desk's own habits.

`blood test kit` from the repository's root.
