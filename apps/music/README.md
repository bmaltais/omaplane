# music

The front of a radio player that runs as a program of its own (`musicd`), as a thing on the plane. Its feed
(`src/app_feed.blood`) is the client of the player's socket, `$OMAPLANE_MUSIC_SOCKET`, else
`$XDG_RUNTIME_DIR/musicd.sock`. When nobody answers it starts `$OMAPLANE_MUSICD`, else `musicd` from the PATH, in
a session of its own, so that playing goes on when the thing or the desk is closed.

A click plays a station, the key stops and starts, the wheel scrolls the list (over the slider it sets the
volume), typing narrows the list.

To try it in a window of the desktop you are in, cut off from any omaplane that runs there:

    OMAPLANE_MUSICD=/path/to/musicd desk/tools/try-music.sh

`tools/fake-musicd.py` is a player that makes no sound, for trying the front.
