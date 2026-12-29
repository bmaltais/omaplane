# cube

The glowing cube: an app of its own (issue #46; owner, 2026-12-28: apps are separate, omaplane covers the desktop
and what apps need, and it alone renders). It is what a thing is, not what is drawn: it knows nothing of the desk.
Linked into the desk's binary until there is an interface between processes. Version in `package.blood`.

`src/solid.blood` has all of it: its sizes and how it stands, how it turns, swings and changes from cube to ball to
ring, its colours over time, its light, its menu rows and its settings.

## The interface (`../thing`)

Plain values both ways: no callbacks into the desk and no pointers into it. `thing.kind` is the whole of it; both
this package and the desk take it.

| From the app | |
|---|---|
| `About` | app id, word (`thing.start cube`, settings `cube.KEY`), title, search words, icon strokes; half size new, least and most; how far it floats, the square it keeps, how far its body reaches; its settings, and the group they are filed under |
| `new(number) -> State` | how one starts: turned, spinning, shape `from`>`to` at `morph`, its own clocks |
| `take(state, values, message) -> Reply` | messages: `Step { dt, moving }`, `Next { moving }`, `Shape { to, moving }`. The reply is the new state, or a setting it wants set instead |
| `look(state, values) -> Look` | the accent or a hue, the glow and its reach, whether it moves by itself, the shape it has or is to have next |
| `rows(values) -> Vec<Row>` | menu rows: next, set, step or choose a setting, or a submenu; `cap` is a key that does the row |

`values` are the app's settings' values in the order `About` lists them; the desk keeps them (with undo and the
person's file). The desk keeps each thing's `State` and hands it back.

The desk does for every such thing alike (`../blood/src/things*.blood`, `thing_light.blood`): place, picking,
dragging, turning and flinging by hand, lifting, minimising, groups, keeping, shadows, lamps, drawing. The shapes
are drawn by `../blood/shaders/thing.wgsl`: `from` and `to` are 0 a cube with round edges, 1 a ball, 2 a ring.

The apps that come with the desk are listed in `../blood/src/bundled.blood`. Another is a package like this one, its
line there, and a `Dep` in the desk's `package.blood` (and a workspace member).

## Not there yet

To load an app while the desk runs, or run it as a process of its own:

- a wire form of these values and a socket, with the calls as messages and answers (the desk asks `look` each
  frame for each thing seen, so the state and look would be pushed by the app when they change, or cached);
- time: the app would be told when it is seen and run its own clock, or be sent `Step` each frame;
- finding and starting installed apps, and what to do with a thing whose app is not there (kept, shown as a tile);
- shapes and materials of its own: today a shape is one of the three numbers the desk's shader knows;
- settings, actions and menu rows that arrive after the desk has built its tables.

## Check

    blood test cube.solid        # in prototype/: how it moves and changes, its settings and rows
    blood test desk.app          # in prototype/: the desk takes it, and a made-up second app, by the list alone
