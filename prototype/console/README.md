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

## The interface to the desk

Plain values only; no callbacks, no pointers into the desk, so that it can become a protocol.

- `elements()`: what there is, each with a role, the column's word (`speakers`, `microphone`, a number), name, value,
  state, the face it sits on (level panel, leaning one, floor) and its place. `width()` with them.
- `take(Message)`: the apps on the plane and which of them each sounding process belongs to (the desk's knowledge),
  the room left and right, a volume, a mute.
- `fd`, `read`, `flush`, `meter(on)`: the desk waits on the descriptor and says when levels are wanted.

The desk's side is `../blood/src/desk.blood` (elements to parts) and `sounding.blood` (the rest). The actions
`sound.volume` and `sound.mute` are in the desk's table.

## Check

    tools/sound.sh            # about 10 s: the module against a private PipeWire with null devices (bwrap hides /dev/snd)
    blood test                # the protocol's words and the columns
    ../blood/tools/sound.sh   # about 20 s: the console in the desk, against a server of its own

`build/probe list | volume WHAT ID PERCENT | mute WHAT ID on|off | watch MS` uses the sound system of the
environment it is run in: the real one outside the check.
