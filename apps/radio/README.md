# Radio

Internet radio, as an app of one file (`../../desk/README.md`, The internet and sound). Make it:
`../../desk/tools/pack-app.sh ../apps/radio` from `desk/`, and put `Radio.omaplane` in `~/Applications`.

The first time it asks to use the internet and play sound. The desk needs `ffmpeg`.

- **BitDial** (the first tab): the lossless (FLAC) stations of [BitDial](https://bitdial.nl), in its order and by its
  names, with country, genre and quality; **All**, **24-bit** and **Hi-Res** (96 kHz and up), and a field that
  narrows the list by any word of those. **Favourites** (the star) and **Recently Played** stand first. The list is
  fetched once each time the app is opened.
- **Search**: by name, country and kind in [Radio Browser](https://www.radio-browser.info), a free public list kept
  by volunteers. It is asked only when this tab is used, and a station that is played is counted there, as the list
  asks of players.
- **What plays** stands beside the list, or along the foot of a narrow window: the station, the song's title when the
  stream sends one, the sound's bars, play and stop, the favourite and the volume. The bars move only while the
  window is seen, and stand still with reduced motion.

BitDial's stations are FLAC, nearly all in Ogg, a few bare; the desk plays both. One that does not answer says why.

Thanks to [BitDial](https://bitdial.nl) for the list, and to [Vamplifier](https://github.com/jackspiering/vamplifier)
by Jack Spiering (MIT), which plays it in a terminal and showed how its labels read. No code of it is here.

Not yet: stations sent in pieces (HLS) are left out of the search; no logos.
