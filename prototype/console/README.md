# console

The mixer of what runs on the plane (issue #38). An app of its own (owner, 2026-12-28: apps are separate, omaplane
covers the desktop and what apps need); linked into the desk's binary until there is an interface between
processes. Version in `package.blood`.

So far only its sound module is here. The columns the desk draws are still the desk's demo ones
(`../blood/src/desk.blood`); nothing depends on this package yet.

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

Once the server is gone there are no sources; nothing reconnects yet.

## The interface to the desk (to be built)

Only values that could be sent as a message; no callbacks, no pointers into the desk.

- The console describes: its size, and its elements (role, name, state, value, text, icon file, the face they sit
  on: the level panel, the leaning one, the tray's floor).
- The desk gives it: the input on its elements (press, set a value), the apps on the plane (a key, name, icon) and
  which of them each process it asks about belongs to. Matching processes to apps is the desktop's knowledge
  (`launch.of_start`, `launch.mark_of`, parents).
- It offers actions (`sound.mute`, `sound.volume`, `app.close`), which the desk adds to its table.
- It says when to draw again: elements changed, or only levels (the desk paces those). Being linked in, it also
  hands the desk its descriptors to wait on.

## Check

    tools/sound.sh    # about 10 s: the module against a private PipeWire with null devices (bwrap hides /dev/snd)
    blood test        # the protocol's words

`build/probe list | volume WHAT ID PERCENT | mute WHAT ID on|off | watch MS` uses the sound system of the
environment it is run in: the real one outside the check.
