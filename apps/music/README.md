# music

The front of a radio player that runs as a program of its own (`musicd`), as a thing on the plane. Its feed
(`src/app_feed.blood`) is the client of the player's socket, `$OMAPLANE_MUSIC_SOCKET`, else
`$XDG_RUNTIME_DIR/musicd.sock`. When nobody answers it starts `$OMAPLANE_MUSICD`, else `musicd` from the PATH, in
a session of its own, so that playing goes on when the thing or the desk is closed.

On the left the spectrum of what plays, the station, previous, play or stop, next, and the volume; on the right
the search and the stations. A click plays a station, the wheel scrolls the list (over the slider it sets the
volume), the scroll bar is dragged, typing narrows the list, Return plays the first shown, Space plays or stops.

The player sends what it measures (`level`, 32 numbers); the feed eases them (`src/spectrum.blood`) and writes a
block at most 30 times a second while something moves. Only the fittings change then: the slab and the words stay.

To try it in a window of the desktop you are in, cut off from any omaplane that runs there:

    OMAPLANE_MUSICD=/path/to/musicd desk/tools/try-music.sh

`tools/fake-musicd.py` is a player that makes no sound, for trying the front.
