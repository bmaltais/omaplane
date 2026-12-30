# console

The mixer of what runs on the plane (issue #38). An app of its own (owner, 2026-12-28: apps are separate, omaplane
covers the desktop and what apps need); linked into the desk's binary until there is an interface between
processes. Version in `package.blood`.

## Columns (`console.mix`)

Speakers and Microphone are always there; an app on the plane gets a column when it first makes sound, named as on
its title bar, and loses it when it ends (or the sound system does). The computer's two stand in the middle and
never move; an app's column goes to the side with fewer, the left one first. Where a side has no room (a window is
there) it takes the other, and with none the column silent longest gives way; while all are sounding, the newcomer
waits. An app between two sounds keeps its column and what was set on it. Volume above 100 % shows as 100.

## Sound (`console.sound`)

What plays, the computer's output and input: name, process, volume, mute, level. PulseAudio's native protocol
over its socket, in Blood (PipeWire answers it too): no library, no thread, one descriptor. The sound system is
the truth; nothing is kept here. No drawing is known here, so a remote app's three values can come the same way.

| Call | |
|---|---|
| `open() -> Sound` | without a sound system: no sources, `fd` is -1 |
| `fd() -> i32` | wait on it; when readable, `read` |
| `read() -> Changed` | never waits; says whether sources or only levels changed |
| `sources() -> Vec<Source>` | output, input, then every stream |
| `set_volume(what, id, percent)`, `set_mute(what, id, on)` | answered later through `read` |
| `meter(on)` | read levels (30 a second, peaks) while it is on |

Levels are read only of what sounds: a paused stream has no meter, the output's only while something plays, and
the input's only while another program records, so that a meter never turns the microphone on.

Once the server is gone there are no sources; the desk dials again every 2 s.

Our own meters are marked (`omaplane.meter`) and do not count as "another program records": two desks would else
hold each other's microphone open.

`play(server, title, app, rate)` (`play.blood`) is the other way: a stream of our own, two channels of floats,
marked with the app's number (`omaplane.app`), which `sources()` gives back as `Source.app`. The desk plays its
apps' sounds through it (`../../desk/src/ambient.blood`). `server()` reads where the sound system is, for a thread
that may not read the environment.

## Players (`console.player`)

The three transport keys work the media player used last: the one that plays (of several, the one begun last), else
the one that started or stopped last, as seen since the console was opened; before any has, a paused one. MPRIS on the
session bus, spoken in D-Bus's own protocol in Blood (`dbus.blood`): `ListNames`, `NameOwnerChanged`, `GetAll` and
`PropertiesChanged` of the players, `Previous`, `PlayPause`, `Next` (`Play` for one that cannot pause). The address
is `DBUS_SESSION_BUS_ADDRESS` (`unix:path=` or `unix:abstract=`; the latter needs libc's `socket` and `connect`, as
the standard library has only paths). One descriptor, nothing waits. Nothing of a track is read, so none is shown
or logged. Messages over 4 MiB are passed over unread. The bus is tried once each time the console is opened.

| Call | |
|---|---|
| `connect()`, `close()`, `fd()` | as the sound's; `fd` is -1 without a bus |
| `read() -> bool` | never waits; true when the keys show something else |
| `keys() -> Keys` | which of the three can be done, and whether something plays |
| `press(Key)` | asks the chosen player; `flush` sends it |

## The interface to the desk

Plain values only; no callbacks, no pointers into the desk, so that it can become a protocol.

- `elements()`: what there is, each with a role, the column's word (`speakers`, `microphone`, a number), name, value,
  state, the face it sits on (level panel, leaning one, floor) and its place. `width()` with them.
- `take(Message)`: the apps on the plane and which of them each sounding process belongs to (the desk's knowledge),
  the room left and right, a volume, a mute, a transport key.
- `fd`, `player_fd`, `read`, `flush`, `meter(on)`: the desk waits on the descriptors and says when levels are wanted.
  `keys()`: what the transport keys can do.

The desk's side is `../../desk/src/desk.blood` (elements to parts) and `sounding.blood` (the rest). The actions
`sound.volume` and `sound.mute` are in the desk's table. `shut()`: the console is closed, so the sound system and
the bus are let go of and only the computer's two columns are left.

## The console as an app

It is selected, moved, lifted, closed, found and remembered as an app of the plane: `../../desk/src/console_app.blood`,
which this package knows nothing of. That file is written for this one app. An interface for apps that bring their
own scene, as this one does, would need:

- **Scene:** elements with a role, a name, a value and a state, each on a named face, and the faces' shapes (here:
  a level panel and one leaning from it). A role the desk does not know would need a way to bring its own solid.
- **Solid:** its outline, and how high its top is as built (`desk.place.Solid`), so that others clear it.
- **Place and size:** where it stands, how wide it is, which way it may grow, and whether it floats.
- **Events back:** a key pressed, a dial turned to a value; never raw pointer positions.
- **Menu rows and actions:** named calls with typed arguments, so that the menu, the search and `--do` share them.
- **Undo:** its values as plain states that can be set again, and which of them a hand changed.
- **Its own work:** one descriptor for the desk's loop to wait on, and `read`, `flush` and "are you seen".

## Check

    tools/sound.sh            # about 10 s: the module against a private PipeWire with null devices (bwrap hides /dev/snd)
    tools/player.sh           # about 2 s: the keys' client against a private dbus-daemon and made-up players
    blood test                # both protocols' words, the columns, which player
    ../../desk/tools/sound.sh   # about 20 s: the console in the desk, against a server of its own

`build/probe list | volume WHAT ID PERCENT | mute WHAT ID on|off | watch MS | player ORDERS MS` uses the sound
system and the bus of the environment it is run in: the real ones outside the checks.
