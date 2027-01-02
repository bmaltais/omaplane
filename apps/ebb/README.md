# Ebb

Soft colours that drift behind your work: a wallpaper as an app of one file (`../../desk/README.md`, An app's
wallpaper). Make it: `../../desk/tools/pack-app.sh ../apps/ebb` from `desk/`, and put `Ebb.omaplane` in
`~/Applications`.

It plays in its own window until **Use as wallpaper** is pressed: the live picture across the head with the name on
it, then the choices in four groups, which scroll when the window is low, and the keys at the foot.

- **Colour**: nine palettes, and up to twelve of one's own, each made by the spark key and listed under **My
  palettes**; **Blend** goes slowly from one palette to the next (40 s each); **Follow the day** has the colours
  bright at noon, warm near sunrise and sunset, deep at night. **Place** says whose sun: one of eleven big cities, or
  none (sunrise at 6, sunset at 18).
- **Sky**: **Weather** is **By hand** (as at first) or **Real** (below). By hand: just the colours, clear, a few clouds, overcast or haze; what falls (rain on the glass, snow, wet snow,
  ice pellets, petals, leaves of maple, oak, birch, ginkgo and willow, dust and pollen) and how much; thunder with
  rain; the wind, and which way it blows. The wind moves the clouds and what falls.
  The clouds (`src/clouds.blood`) are noise of several octaves, warped and drawn out along the wind, lit from one
  side with the hour's colours (gold at their edges while the sun is low) over the palette. Under them the colours
  are worked out at every other pixel across, so a covered sky costs no more than the plain banks of before did
  (about 16.6 M of the runner's fuel a picture of 240 by 135; a clear one 12.9 M).
- **Motion**: speed, and Rest & drift (still for 30 s, drifting for 30 s).
- **Shape**: grain, 2 to 8 pools, and a small clock at the bottom left of the wallpaper.

All of it is chosen by hand or worked out on this computer, and nothing goes online, unless **Real** weather is turned
on. The sky, wind and what falls are one small record (`Air` in `src/lib.blood`), which real weather fills too.

## Real weather

Turning **Weather** to **Real** asks first whether Ebb may use the internet (never when Ebb opens); "Don't allow"
leaves it by hand and says so, and **Take Back Network** in the app's menu ends it. Type a place's name, press `Enter`
or **Find**, and choose one of the places found. Cloud, fog, rain, snow, thunder, and the wind and its side then follow
that place, and with **Follow the day** so does the sun. The first answer shows at once, later changes come over
minutes; what was chosen by hand is kept for when Real is turned off. Leaves, petals and dust, which no forecast speaks
of, are still chosen by hand (**On dry days**) and fall in the real wind while it is dry. The degrees are °C or °F.

- **Source**: [Weather data by Open-Meteo.com](https://open-meteo.com/) (forecast and geocoding, no key), licensed
  [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); Ebb makes a sky of the values. Their free service is for
  **non-commercial use** only, at most some thousands of requests a day ([terms](https://open-meteo.com/en/terms)):
  whoever uses Ebb commercially must not turn this on.
- **What goes out**: the chosen place's coordinates rounded to two decimals (about a kilometre), and, while looking for
  a place, the name typed. Nothing else of the person, but the server sees the address the request comes from, as with
  any request. Not before Real is chosen and allowed.
- **How often**: every 30 minutes at the most, none while paused or while the wallpaper is covered. Only one of the two
  fetches: the wallpaper while Ebb is the wallpaper (also with the window closed), else the open window.
- **Age**: an answer is used for 3 hours; after that, or offline, the sky is calm and Ebb says `No weather since HH:MM`.

Turn on **Show in Menu Bar** (Skylight: **Show on the taskbar**) in its menu for a sign in the bar: palettes, next
palette, pause, shuffle, speed and a key to the window, also with the window closed while it is the wallpaper.

The app's menu (the top bar in Glass; the sign of three lines in the title bar in Skylight) has the rest:

- **Save Picture**: the wallpaper as it is at that moment, as a PNG 1920 across, in the shape of a wide (16:9),
  16:10 or 3:2 screen, to a place chosen in omaplane's own chooser. An app is not told the screen's shape, so it is
  chosen here. What falls and the clock are the desk's and are not in the picture.
- **Delete “Own mix 3”**: the palette of one's own that is in use; a shipped one takes its place, and **Put Back**
  returns it.
- **Reset Settings**: every setting as at first, one's own palettes kept; **Undo Reset** brings them back. Both ways
  back last as long as the window is open.
- **About Ebb**.

Pause (also Space) and shuffle are at the foot. Pause holds the colours, clouds and what falls where they are. It draws a picture of 240 by 135 on the processor, which the desk
lays over every screen. The grain is not in it, as it would be stretched into blotches: Ebb says how much it wants
(`grain` in its answer) and the desk lays it by the screen's own pixels, fine and nearly grey, and new
24 times a second, as on film; Pause stops it too. `looks/` has
its three faces.

A saved picture is the same formula at the larger size, rounded up or down by chance so that it has no bands. One
call's fuel is not enough for it, so its upper half is worked out when saving is chosen, the lower half when the
place is, and the file is packed after that. With grain the file is not packed (about 6 MB, else about 2 MB).

The sun's times are by NOAA's solar formulas (Spencer, 1971, for the sun's place), good to some minutes. How a leaf
falls, fluttering or tumbling by its shape, follows Andersen, Pesavento and Wang (2005).

The idea is from Drift for the Mac (driftwallpaper.com); no code or artwork of it. The formula is from the
`omarchy-drift` plugin.
