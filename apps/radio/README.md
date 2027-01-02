# Radio

Internet radio, as an app of one file (`../../desk/README.md`, The internet and sound). Make it:
`../../desk/tools/pack-app.sh ../apps/radio` from `desk/`, and put `Radio.omaplane` in `~/Applications`.

The first time it asks to use the internet and play sound. Search by name, country and kind, press a station to hear
it, and the star keeps it under **Favourites**. The desk needs `ffmpeg`.

The stations are from [Radio Browser](https://www.radio-browser.info), a free public list kept by volunteers. It is
asked only while the app is open, after the yes, and a station that is played is counted there, as the list asks of
players.

Not yet: stations sent in pieces (HLS) are left out of the list; no logos.
