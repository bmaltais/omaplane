# cube

The glowing cube: an app of its own (issue #46; owner, 2026-12-28: apps are separate, omaplane covers the desktop
and what apps need, and it alone renders). It is what a thing is, not what is drawn: it knows nothing of the desk.
Linked into the desk's binary until there is an interface between processes. Version in `package.blood`.

`src/solid.blood` has all of it: its sizes and how it stands, how it turns, swings and changes from cube to ball to
ring, its colours over time, its light, its menu rows and its settings.

## The interface (`../../thing`)

Plain values both ways: no callbacks into the desk and no pointers into it. `thing.kind` is the whole of it; both
this package and the desk take it.

| From the app | |
|---|---|
| `About` | app id, word (`thing.start cube`, settings `cube.KEY`), title, search words, icon strokes; half size new, least and most; how far it floats, the square it keeps, how far its body reaches; `turns`: whether a drag of its body turns it (else it moves it); its settings, and the group they are filed under |
| `new(number) -> State` | how one starts: turned, spinning, shape `from`>`to` at `morph`, its own clocks, and `own`: eight numbers of the app's, what the thing is set to |
| `take(state, values, known, message) -> Reply` | a message (below). The reply is the new state, a setting it wants set instead, and `passed`: the message was not wanted, so the desk does its own |
| `look(state, values, known) -> Look` | the accent or a hue, the glow and its reach, whether it moves by itself, the shape it has or is to have next, `room` (how much of the desk's daylight falls on a model) and `own`: a version for each part it brings |
| `bring(state, values, known, part) -> Brought` | one part of its own, asked for when its version changes (`thing.kind.nothing` for an app with none) |
| `rows(values, known) -> Vec<Row>` | menu rows: next, set, step or choose a setting, or a submenu; `cap` is a key that does the row |
| `feed: Option<Feed>` | the app has a feed; `env`: the environment variables its process is given |
| `keep(numbers, text, mut kept)` | optional: makes what is costly to make of a feed's block, once, into `Known.kept` |

| Message | When; passed: what the desk does |
|---|---|
| `Step { dt, moving }` | time has passed; with `dt` 0 also when the feed said something new, and after a message that changed a thing that does not move by itself |
| `Next { moving }`, `Shape { to, moving }` | the next shape; this shape again (undo) |
| `Point { touch }`, `Leave` | the pointer on its body or a spot, on every move; it left |
| `Press { touch }` | the button went down on the body |
| `Drag { touch }` | the held pointer moved past a few px; passed: the desk turns or moves the thing, and says no more of that press |
| `Release { touch }` | let go of, after `Press` |
| `Click { touch }` | after `Release`, if the pointer did not travel; passed: the next shape |
| `Wheel { touch, notches }` | positive away from the person; passed: its size |
| `Key { key }` | XKB keysym, while it is the focused object; passed: what the key does anywhere |

`Touch { spot, from, way }`: the named spot ("": none; while held, the one pressed on) and the ray from the eye
through the pointer in the thing's own frame, so that the app can tell where on a path of its own that is.

**The parts** (`thing.kind`: `Model`, `Picture`, `Copies`, `Soft`, `Drops`, `Lamp`, `Spot`, `Word`), all placed in the thing's own
frame: half sizes, x right, y down the plane towards the person, z up, 0 at its foot. North is therefore -y.

- `Model`: ten floats a vertex (place, normal, linear colour, `material(rough, glow)` = rough + 2 × eighths of
  glow) and `u32` indices, seen from both sides; at most 250,000 vertices and 750,000 indices. It replaces the
  desk's shape as the body; it is shaded by its own ground (from a height picture of it, 192 x 192), by every
  lamp and by what stands round it, and throws the sun's shadow.
- `Model.skin` and `Picture`: three numbers a vertex, `u`, `v` and a picture's number from 1 (0: none; a triangle
  takes its first vertex's). Up to 16 pictures a thing, 2048 a side, each with `colour` (sRGB RGBA) and, if it
  has one, `surface` (the way the face points and how rough). A picture takes the place of the vertex colour,
  which is what is seen with no room on the card; with `multiplies` it is multiplied with it (a grain for leaves,
  stone). Filtered with all smaller sizes and anisotropy; pictures repeat. A feed hands one over with
  `thing.kind.write_picture`, and the app finds it in `Known.pictures`.
- `Fittings`: a second, small `Model` (8,000 vertices, 24,000 indices) for what changes often: drawn and lit like
  the model, throwing its shadow and taken by the pointer, but what the desk works out once from the model's ground
  is of the model alone, so a new one costs little. Vertex colours only.
- `Surroundings.coat` (`Coat`) and `Model.coat`: how the surfaces are at a moment (snow, wet, season), set without
  a new model or copies. Each vertex says which two other colours it goes over to and where it moves, each by one of
  the coat's eight shares, and how what settles lies on it. A `Place` may name a share by which its tint goes over
  to another, each in its own time. Water gone over to its other colour is a face: frozen.
- `Copies`: up to 8 shapes (a `Model`, and a coarser `far` one if there is one) drawn at up to 20,000 places
  altogether: `Place { at, turn, size, tint }`. They are lit like the model, their normals taken as given, and
  with the model they shade each other by the desk's daylight. Small on screen they are drawn coarse, under a px
  or two not at all (by the herd's usual size, so group by size). They cost by the shapes, not by rebuilding
  them; the pointer passes through them; a thing without a model shows none.
- `Soft`: up to 48 ellipsoids with optical depth and colour (clouds, fog), merged into one another, with a lit and
  a dark side; they shade the model softly.
- `Drops`: up to 4 boxes of falling streaks or flakes, 2,000 in all, moved by a clock in the shader.
- `Lamp`: lamps of the desk like any other (at most eight at once, over all things), each with a glowing ball
  there if `ball` is not 0. One that is `alone` lights only its own thing's model (two at most) and nothing of the
  desk: for a light that belongs inside the model, such as a sun of its own.
- `Spot`: named ellipsoids or boxes the pointer takes (64), before the model they stand on.
- `Word`: text on a plane of the thing's (flat or standing), drawn from outlines; 512 letters in all. With `ink`
  it takes the desk's colour for text, so it reads by day and by night.

A version of 0 means no such part. A model the desk does not take (not tens, an index out of range, not a
number) is said on standard error and left out.

`values` are the app's settings' values in the order `About` lists them; the desk keeps them (with undo and the
person's file). The desk keeps each thing's `State` and hands it back.

**What a thing is set to** is `State.own`, eight numbers the desk reads nothing into. They start at 0, are kept
over a restart with the thing and are not taken back by undo. Each change is written to disk (after the drag, if
it is one), so they are for what a person or the app sets, not for what moves.

## A feed: what an app knows from outside

`known: Known { numbers, text, version }` is one for all things of the app: the last block its feed wrote, empty
with `version` 0 before the first. `version` rises with each block that says something else, so an app folds it
into the `Versions` of the parts that show it. The desk passes it by reference: thousands of numbers cost nothing.

`known.kept` (`Kept { numbers, indices }`) is what the app's `keep` made of the blocks: the app functions have no
memory of their own, so what takes milliseconds to make (the weather's land) is made there. The desk calls `keep`
before it asks a seen thing, once a block, with what was kept of the one before; an app that sees nothing changed
leaves it. A thing nobody sees costs nothing.

The feed is a function of the app's that runs in a process of its own, so it may wait as long as it likes, on a
network say; no code of the app's waits inside the desk. To write one:

1. `pub fn feed() needs { .. }` in the app's package. Loop: fetch, `thing.kind.write(numbers, text)`, sleep.
   End when `write` answers false. Give what you wait on a time limit of your own. Errors go to standard error
   (the desk's log); nothing else may go to standard output.
2. `feed: .Some(thing.kind.Feed { env: ["HOME", ..] })` in its `Kind`: the process has these variables and no
   others.
3. A line in `bundled_feed` (`../../desk/src/bundled.blood`) calling it by the app's word, and what it needs added
   to that function's `needs`. (A function kept in a value may need nothing in Blood, so it cannot be a field.)

A block holds up to 65,536 numbers (all finite) and 65,536 bytes of text (`thing/src/feed.blood` has its bytes).
The process runs while a thing of the app is on the plane, seen or not; it is ended with the last one and with the
desk. When it ends on its own or writes what is no block, it is started again after a growing wait, so it must not
assume it has run before. `OMAPLANE_SAMPLE`'s land has one (`../../desk/src/sample.blood`, `feed`).

The desk does for every such thing alike (`../../desk/src/things*.blood`, `thing_light.blood`, `brought*.blood`): place, picking,
dragging, turning and flinging by hand, lifting, minimising, groups, keeping, shadows, lamps, drawing. The shapes
are drawn by `../../engine/shaders/thing.wgsl`: `from` and `to` are 0 a cube with round edges, 1 a ball, 2 a ring.
What an app brings is drawn by `../../engine/shaders/model.wgsl`; `../../desk/src/sample.blood` is a made-up app with all
of it.

The apps that come with the desk are listed in `../../desk/src/bundled.blood`. Another is a package like this one, its
line there, and a `Dep` in the desk's `package.blood` (and a workspace member).

## Not there yet

To load an app while the desk runs, or run it as a process of its own:

- a wire form of these values and a socket, with the calls as messages and answers (the desk asks `look` each
  frame for each thing seen, so the state and look would be pushed by the app when they change, or cached);
- time: the app would be told when it is seen and run its own clock, or be sent `Step` each frame;
- finding and starting installed apps, and what to do with a thing whose app is not there (kept, shown as a tile);
- an app that keeps data of its own beyond `State.own`'s eight numbers (its feed may keep files), and word from
  a thing to its feed (what to fetch comes from the feed's environment and its own files);
- settings, actions and menu rows that arrive after the desk has built its tables.

## Check

    blood test cube.solid        # at the root: how it moves and changes, its settings and rows
    blood test desk.app          # at the root: the desk takes it, and a made-up second app, by the list alone
