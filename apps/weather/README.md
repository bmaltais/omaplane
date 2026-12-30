# weather

Your own land on the plane, with its weather (issue #85): a round cut of the real terrain round you, with water,
trees and houses, under the sky of any hour of the coming week. An app of its own, on the desk as **Weather** (the
search finds it, also by "forecast", "rain", "temperature"). It knows only `../../thing`. Version in `package.blood`.

## On the desk

**One turn is one day.** The rim is a clock with the shown hour's block at the front, nearest you, over the hour,
temperature, sky, wind, day and place flat on the desk: earlier hours to its left, later ones to its right, and as
time passes the ring slides to the left. The land stands still (one that turned made the owner dizzy), its south at the
far side at first, so that sun and moon go over it from left to right and light and shadows move; south of the equator
they go over the front. Untouched it plays the next 24 hours (90 s a turn), then starts
again at now.

To set the hour: drag the rim (what was taken stays under the pointer), drag the sun, click a block, wheel over the
land, or the left and right keys. The hours are one line from now to the last one known: the wheel, the keys and a
drag of the rim go on over midnight into the next days and back, and end at now. It plays on 4 s after the last
touch. A click on the land, or Space, holds and
plays. A drag of the land spins it, as a drag turns the cube; the hour stays, and
the desk keeps how it was left. Its outline or Shift and a drag move the thing; the wheel at its outline sizes it.

Settings (its menu and the search): °C or °F, km/h, mph or m/s, 12 or 24 hours (each "as the place has it" at
first), seconds a turn, plays by itself.

The land stands in its own light (`thing.kind.Surroundings`, `light.blood`): the sun of the hour where it truly is,
warm and low in the evening, the moon by night, sky and ground light by hour and cloud, haze by fog and rain, lit
windows and a village lamp after dusk. Trees, bushes, reeds and houses are copies of thirteen shapes,
each with its own size, height, turn and tint; lakes and sea are water. It is made as a model maker's diorama: rock with
ledges, strata and crevices where mountains are steep, scree and boulders under it, woods up to a ragged tree line;
a few large trees near the rim; a painted detail over the ground (furrows and hedges, tufts, gravel); a cut side of
earth with stones on a turned wooden base with a lip; in spring some trees blossom, in autumn leaves lie under them.
In winter the grass is olive to straw, the fields bare, and broad trees are boughs and twigs one sees through.

**The sky.** All clouds stay well above the highest ground. Up to about two thirds cover they are cauliflower heaps
with flat shaded bases that shade the land; from there to 86 % the dry ones give way to one layer with a flat base
and thickness, seen as a sky from low and thinning when looked down into, so that the land is seen from above. What
rains hangs under it, lower and ragged, with streaked curtains; a storm is leaden. The thin high cloud is not drawn.
Clouds are warm only in a mostly clear sky near sunrise and sunset. Fog is one layer with a soft top in the low
ground: tree tops, roofs and hills stand out, it ends softly where the ground rises into it and fades at the rim.
Sun and moon behind cloud are dimmed or hidden but stay as a pale disc, the handle to drag; under a closed sky the
ball itself is pale. A sun with cloud over any of it is one even, soft, pale disc: it has no phase (model.wgsl,
`veiled_ball`). At night the ball is the moon in its phase of that hour, lit from the right when waxing as
seen north of the equator (from the left south of it), however the land is spun or the view turned; while the moon
is down there is no ball, and the land has only the sky's little light.

**The hour in front** is read at every lean: its number lies on top of its block, and from 58° of lean on stands on
the block's front face instead (`thing.kind.State.lean`).

The land's turn is the thing's matrix (`State.own[0]`: how far a hand has spun it), the ring's is a turn of its fittings (`Look.swing`, its numbers words of the
fittings). The land is grown once (`Kind.keep`), and its model and copies are made once: snow,
wet, frost, seasons and leaves are a few values the card puts on them (`thing.kind.Coat`, `paint.blood`). An hour
step makes only the rim again (`Fittings`), about half a ms of the main loop.

**Stepped into** (double click, Enter) it is seen from low (68°), so that sun and clouds stand over the hills (lean
it on to 85°, or back to straight down), and its HUD says what the words before the land say, which are left out: the
temperature in large with sky, wind, feels like, time and place; play or stop (Space) and **Now**; the hours played
as a line of time, temperature as a line, rain (snow: paler) as bars, the shown hour marked, to drag or wheel to a
whole hour; °C or °F; and the week. D and A are the hour after and before, as the arrows.

**Another place.** Stepped in, **Places** (P) turns the diorama into the Earth, the same size on the same spot,
lit by the true sun of the shown moment, the towns' lights on its night side. Drag turns it. A click picks that spot:
it is that place's land again, with its weather, week and hours. **Home** (the Home key) goes back at once and is
there whenever another place is shown; the last five picked stay as keys over the globe. Typed letters name a town
(the largest first, Enter takes it); Backspace or **Land** closes. **Home weather** shows the own place's weather and
hours over the other land, and the reading says so. A sea place has a land of sea.

The wheel (or a touchpad's scroll) zooms towards what is under the pointer, up to 200 times (64 km across; a pixel
is then about 110 m at 1080p). The ball keeps its size: what faces the person grows on it as on a lens (`sin b =
m sin a`), so zoomed out it is the plain globe again. A drag moves by what is under the pointer. From 3 times every
town of the list has a dot and the largest in view are named; from about 37 times a ring under the pointer shows the
12 km a land would cover. A click takes a town whose dot is close by (170 km on the whole Earth, under 1 km at the
nearest), else the spot, rounded to 0.01 degree, named after a town within 0.6 degrees or by its coordinates.

The picture is the lowest zoom of the same EOxCloudless 2016 layer (16 tiles, z 2, fetched once). Nearer, sixteen
tiles of the zoom that fits (10 at most) are fetched once the view has rested 0.4 s, four at a time; the
newest 480 are kept (about 8 MB). Until all sixteen are there, and without network, the coarser picture stays. With
no picture at all the ball shows the coasts and ice of the repo's mask (a degree apart).

What is picked is the app's value for its feed (`choice.blood`), so it survives a restart. Home's feed goes on
beside the other place's, and each place's data is kept under its coordinates, so a place seen before is there at
once.

**The week** is a key a day at the top, today and the seven after it (as many as the forecast has): weekday, a sign
of the sky, high and low, and the water that falls, the day of the hour shown marked. A press shows that day at noon,
and it then plays that day's hours from midnight to midnight, the timeline spanning them; Today or Now lead back. A
day's sky is the most telling weather of its daylight (thunder over rain over snow over fog), else its mean cloud
(partly from 30 %, cloudy from 75 %). On the desk the words name the day, and the ring holds the shown hour's true
neighbours: after the first twelve hours it is those round the one in front, not the next 24. Left on the desk, a
picked day plays to its end once and it is now again, so that a glance there is never at an old choice. A picked day
is not kept over a restart.

## The files

| File (`src/`) | |
|---|---|
| `place.blood` | the place, from Omarchy's `weather.json` or `geo.omarchy.org`, rounded to 0.01 degree as it is read; which units a country gets |
| `hud.blood` | the panes when stepped into, and a hand on them |
| `ask.blood`, `live.blood` | the addresses; fetching with `curl` without ever waiting, what is kept in `~/.cache/omaplane/weather`, again every 15 minutes, later after each failure |
| `read.blood`, `forecast.blood` | strict JSON in; whatever a server sends is read or refused |
| `known.blood` | all that is known as plain values, written as one list of numbers and one short text |
| `hour.blood`, `sky.blood`, `words.blood` | the weather of any moment, eased between the hours; sun, moon and phase; the words |
| `ground.blood` | what really lies there: the map tiles, their classes and colours, whose they are |
| `heights.blood`, `land.blood`, `town.blood`, `paint.blood` | the land: shape, water, sides and base; roads and where houses and trees stand; what a moment makes of it |
| `flora.blood`, `picture.blood`, `light.blood` | the shapes of trees, houses and boulders as copies; the pictures (ground detail, cut earth, wood) and where each vertex lies in them; the light and air of a moment |
| `globe.blood`, `earth_data.blood` | the Earth: the lens, its ball and marks, towns and names, the tiles a view wants; coasts and towns as text, written by `tools/earth.py` |
| `app_globe.blood`, `choice.blood` | the app while it is the Earth; which place is shown, as told to the feed |
| `near.blood` | the finer tiles of what is looked at |
| `week.blood` | which hours are played (from now, or a picked day), where a hand's hour leads, the ring's first hour, a day in short |
| `rim.blood`, `sunpath.blood` | the ring of 24 hours; the sun's way over the model and back from a ray to its hour |
| `air.blood` | clouds, fog, rain and snow as lists |
| `app.blood` | the app (`thing.kind`): messages, settings, versions and parts, the words |
| `app_feed.blood` | its feed, a process of its own: `live` polled, a block written when something is new |
| `clock.blood` | the rules of the turn: hour to turn and back, the grabbed place, playing |
| `scene.blood` | every part from `Known`, a moment and the settings, for the check programs; the dragged sun |
| `check.blood` | the check program |

## The model

In the frame of a thing (`thing.kind`): half sizes, x east, **y down the plane, so north is -y**, z up, 0 at the
foot. Ten numbers a vertex: place, normal, colour (linear), and `rough + 2 * round(8 * glow)`. The land's edge is at
0.8, the rim between 0.85 and 0.995; 63,000 to 67,000 triangles for the land and the rim, the copies on top. The
base reaches 0.845. Noise, the pictures of earth and wood, the rain streak and a cloud's make are `thing.craft`'s,
shared with the desk's sample land. `Soft`, `Drops` and `Lamp` are the
desk's, field by field.

## The ground

The heights give the shape; **what lies on it** comes from two map pictures, so that the land is recognisably yours.
A 10 m pixel is far too coarse to lay over a land seen close (it looks like a blurred photo), so no picture is shown:
woods, water, houses and fields stand **where** the pictures have them, the ground's broad colour goes towards the
true one, and all detail stays ours.

The feed makes of them a grid of 192 by 192 cells (62 m), each a class (trees, scrub, grass, crop, built, bare, snow,
water, wetland, moss) and a colour: a third of a cell is enough for water and for houses, so that rivers and streets
stay. From it: trees where the trees are (smaller, so that the clearings show), no tree line or rock where something
grows, houses where it is built (at most 700) with the church in the densest part, no road where nothing is built,
water (also rivers and small lakes the heights do not show) on the ground there, ploughed patchwork on cropland with
each field in the colour of its middle, ice white the year round, and everywhere the colour seen, lifted and evened.
Seasons, snow and frost work as before. Roads are still made up.

**The land never waits for it**: without network, tiles or the service it is the made-up land; the true one takes
its place once, in one cut (the shape, base, sky and rim stay). Kept tiles are used at once from the next start.
The feed fetches them after a forecast, one at a time, at most 9 of each picture, once for a place; what is missing
it tries again with later forecasts, four rounds a run. A tile is kept only if it decodes to 256 by 256 (the
language's own decoder, at most 65536 pixels; curl takes at most 2 MB). The feed also paints the land's pictures
(it grows the land for that), so the desk's loop stands about 250 ms for a new land instead of about 510.

### Where it comes from, and on what terms

**EOxCloudless 2016** (colour), <https://cloudless.eox.at/license-non-commercial>:

> For the year 2016, EOxCloudless is licensed under the Creative Commons Attribution 4.0 International License.

> Feel free to use the provided service endpoints (WMTS or WMS) directly in your application. Just make sure to
> follow the license conditions which are the attribution requirements for the corresponding year and
> non-commercial usage (2018 - 2025).

The 2016 picture is CC BY 4.0 (the service's capabilities say the same of a 2017 layer); 2018 and later are
CC BY-NC-SA 4.0, so 2016 it is. Required credit: "EOxCloudless https://cloudless.eox.at by EOX IT Services GmbH (Contains modified Copernicus Sentinel data
2016 & 2017)". The service is offered without guarantee (<https://maps.eox.at>: "The demo service is provided as is
without any guarantee. Content and availability may change without notice"). The same page asks of an application
that uses its maps for "a link back to EOX::Maps as well as appropriate attribution", so the credit carries that link
too.

**ESA WorldCover 2021** (classes), <https://esa-worldcover.org/en/data-access>:

> The ESA WorldCover product is provided free of charge, without restriction of use. For the full license
> information see the Creative Commons Attribution 4.0 International License

with the credit "© ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) processed by ESA
WorldCover consortium". Its tiles come from Terrascope's map service (VITO), without a key,
<https://terrascope.be/en/terms-use>:

> You are allowed to use the Platform for any purpose, on the conditions that - It is legal - It has no adverse
> effects on others users - It does not degrade any of open services due to high load

**Natural Earth 5.1.2** (coasts, ice and towns of the globe: `ne_110m_land`, `ne_110m_glaciated_areas`,
`ne_50m_populated_places_simple`, cut down into `earth_data.blood`), <https://www.naturalearthdata.com/about/terms-of-use/>:

> All versions of Natural Earth raster + vector map data found on this website are in the public domain. You may use
> the maps in any manner, including modifying the content and design, electronic dissemination, and offset printing.

> No permission is needed to use Natural Earth. Crediting the authors is unnecessary.

Neither source of tiles says anything about keeping them; CC BY 4.0 allows copies. (EOX's tiles carry a week's HTTP cache
age; ours are kept until the cache is cleared, the pictures being of years long past.) Whenever the ground is
drawn after the pictures and the thing is stepped into, a small button names them in the bottom left corner, as on
maps; a press shows the whole credit in the reading pane.

The feed writes `Known.pack` behind four numbers (layout, time, what it waits for); the app reads it back. Nothing
is kept but `State` and the grown land: the same question, the same answer.

How it is made:

- **Water**: heights of 0.5 m and less are sea. A patch of at least 7 grid points level to 1 cm with almost no lower
  neighbour is a lake.
- **Height**: a range of `r` m stands `0.07 + 0.3 r / (r + 600)` half sizes tall, so flat country still has a
  shape and a mountain fits.
- **The same place, the same land**: everything strewn comes from the place's coordinates.
- **The moment** is values on the card (snow, wet, ice, season, leaves), worked out from the hour; what each
  vertex makes of them is made once with the model.

## What leaves the computer

The place rounded to 0.01 degree, to Open-Meteo (forecast and heights), and the user agent `omaplane-weather`. The
height grid's points are fixed steps round that rounded place. A place file with only a name sends the name to
Open-Meteo's geocoding. Without a place file `geo.omarchy.org` is asked, as Omarchy's own widget does.

For the ground, to `tiles.maps.eox.at` and `wmts.terrascope.be` over https: the zoom, column and row of the map
tiles that cover the 12 km round the rounded place (a tile is about 6 to 10 km wide), with the same user agent and
no header of ours besides.

A picked place is sent as the own one is, rounded to 0.01 degree. The globe asks `tiles.maps.eox.at` for the sixteen
tiles of zoom 2 once, and, when zoomed in, for the sixteen round the middle of the view: zoom, column and row, so
what is looked at is known to it to about a tile. Typing a name sends nothing.

## Known limits

- Going back from the Earth to the land holds one frame for about 75 ms (the land's pictures go to the card again);
  turning or zooming the Earth costs up to 15 ms of the main loop a frame, its ball being made anew.
- The Earth's names are those of 1251 towns, in Latin letters; only ASCII is typed against them. A town that is not
  among them is found by zooming.
- Two new places within a minute may meet Open-Meteo's limit of 600 coordinates a minute; the second is tried again.

- The heights are a grid of 24 by 24 over 12 km: Open-Meteo takes 600 coordinates a minute.
- A change of daylight saving within the eight days is not seen: the answer has one offset for all of them.
- The ground's picture is painted once for a land, about a third of a second, in the feed.
- The roads are made up, houses and trees stand in the right places but are our few shapes at a model maker's size,
  and a bay or a river narrower than some 100 m may hardly show. Without the map pictures everything on the land is
  made up.

## Check

    blood test weather               # at the root: no network
    desk/tools/sample.sh             # at the root: part "weather" drives it in a hidden window, no network
    blood build programs.weather.main -o build/check --release
    build/check time testdata
    python3 -I tools/earth.py DIR        # earth_data.blood again, from Natural Earth's GeoJSON in DIR
    build/check files DIR testdata SCENE [UNIX]  # a made-up place as the cache would hold it (DIR: a test's own)
    build/check fetch PLACEFILE CACHE   # fetches for real; use a public place (Zermatt: testdata is of it)

## Sounds

`src/sounds.blood` says what the hour sounds like, as `thing.kind.Sound` values the desk makes and plays (stepped
into the thing; "Sounds" in `../../desk/README.md`):

| heard | when |
|---|---|
| rain: hiss, drops, and a low pour when heavy | by mm/h |
| wind, gusting; a whistle from about 9 m/s | by speed and gusts, from 1.5 m/s |
| waves, from the side where the sea is | the land has points at sea level |
| thunder | a thunderstorm hour; the land flashes first, the further off the later the rumble |
| birds | light, before noon, 2 to 30 °C, dry, not windy |
| crickets | dark, from about 15 °C, dry |

Snow falling or lying makes wind and calls quieter. Listen without a desk: see `desk.wavs` in `../../desk/README.md`.

