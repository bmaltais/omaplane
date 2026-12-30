# The space

The objects on omaplane's plane, a Blood package of its own: where each is, how high, what rides on what, groups, undo
and the plane's file. It knows nothing of apps, views or the card: what the program above knows of an object it puts
into it (a card, a height, a stud). Of our own it depends on `thing` and on the engine's plain geometry
(`engine.geom`); the compiler refuses it the desk, and `../desk/tools/blocks.sh` the rest of the engine. A function
of the program that is called as a method (`sp.name()`) has to be here: Blood finds a method only in its type's own
package.

The desk keeps one as `Plane.space`.

| File | What |
|---|---|
| `src/space.blood` | the space: the objects and all that is true of them whatever apps there are, with the history, the glides and where each screen looked |
| `src/object.blood`, `on_the_plane.blood` | the rules of what is on the plane, one object for all (heights, room, riders); the stored list, what each object says of itself (its card), and what is done to any of them (take, move, let go, lift, place, close) |
| `src/skyline.blood` | where one that lies over others comes to rest |
| `src/lift.blood`, `float.blood` | lifting and dropping; floating ones: the trade of places and the stop at a neighbour |
| `src/place.blood`, `park.blood` | free space; minimising: the tile, the way back, the shrinking and growing |
| `src/groups.blood` | groups: the tray object, its members, what a drop and a new window do to them |
| `src/history.blood`, `trail.blood` | what a step of the one history is; the way back of a view |
| `src/plane_file.blood` | the plane's file: what the space writes of the objects and reads back |

`blood test space` from the repository's root. The file's round trip with every kind of line is a test of the desk
(`../desk/src/plane_tests.blood`), which makes the objects the file names.
