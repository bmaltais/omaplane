# weather

Your own land on the plane, with its weather (issue #85): a round cut of the real terrain round you, with water,
trees and houses, under the sky of any hour of the next day. An app of its own, on the desk as **Weather** (the
search finds it, also by "forecast", "rain", "temperature"). It knows only `../thing`. Version in `package.blood`.

## On the desk

**One turn is one day.** The rim is a clock: land and rim turn together so that the shown hour's block is at the
far side under the sun, the hours running from left to right (in the southern half of the world, at the front), with
the hour, temperature, sky, wind, day and place flat on the desk before it. Untouched it plays the next
24 hours (90 s a turn), then starts again at now; sun and moon go over the land.

To set the hour: drag the rim (what was taken stays under the pointer), drag the sun, click a block, wheel over the
land, or the left and right keys. It plays on 4 s after the last touch. A click on the land, or Space, holds and
plays. A drag of the land moves the thing; the wheel over its ring sizes it.

Settings (its menu and the search): °C or °F, km/h, mph or m/s, 12 or 24 hours (each "as the place has it" at
first), seconds a turn, plays by itself.

The land stands in its own light (`thing.kind.Surroundings`, `light.blood`): the sun of the hour where it truly is,
warm and low in the evening, the moon by night, sky and ground light by hour and cloud, haze by fog and rain, lit
windows and a village lamp after dusk. Single clouds shade it. Trees, bushes and houses are copies of eight shapes,
each with its own size, height, turn and tint; lakes and sea are water. Over the land's triangles lies a small grain.

A turn is the thing's matrix. The land is grown once (`Kind.keep`) and the model made again only when a step of
the weather or the hour shows. That still costs the desk's main loop some 15 ms (p99); the slowest frames seen
while playing took 47 ms (which change causes them is not measured). Not yet cut.

## The files

| File (`src/`) | |
|---|---|
| `place.blood` | the place, from Omarchy's `weather.json` or `geo.omarchy.org`, rounded to 0.01 degree as it is read; which units a country gets |
| `ask.blood`, `live.blood` | the addresses; fetching with `curl` without ever waiting, what is kept in `~/.cache/omaplane/weather`, again every 15 minutes, later after each failure |
| `read.blood`, `forecast.blood` | strict JSON in; whatever a server sends is read or refused |
| `known.blood` | all that is known as plain values, written as one list of numbers and one short text |
| `hour.blood`, `sky.blood`, `words.blood` | the weather of any moment, eased between the hours; sun, moon and phase; the words |
| `heights.blood`, `land.blood`, `town.blood`, `paint.blood` | the land: shape, water, sides and base; roads and where houses and trees stand; the colours of a moment |
| `flora.blood`, `grain.blood`, `light.blood` | the shapes of trees and houses as copies; the ground's grain; the light and air of a moment |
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
0.8, the rim between 0.85 and 0.995; 31,000 to 33,000 triangles for the land, the rim and the copies on top. `Soft`, `Drops` and `Lamp` are the
desk's, field by field.

The feed writes `Known.pack` behind four numbers (layout, time, what it waits for); the app reads it back. Nothing
is kept but `State` and the grown land: the same question, the same answer.

How it is made:

- **Water**: heights of 0.5 m and less are sea. A patch of at least 7 grid points level to 1 cm with almost no lower
  neighbour is a lake.
- **Height**: a range of `r` m stands `0.07 + 0.3 r / (r + 600)` half sizes tall, so flat country still has a
  shape and a mountain fits.
- **The same place, the same land**: everything strewn comes from the place's coordinates.
- **The moment** changes colours only (snow, wet, season), so a grown land is kept and painted again; the copies'
  shapes are made again for snow, wet and leaves.

## What leaves the computer

The place rounded to 0.01 degree, to Open-Meteo (forecast and heights), and the user agent `omaplane-weather`. The
height grid's points are fixed steps round that rounded place. A place file with only a name sends the name to
Open-Meteo's geocoding. Without a place file `geo.omarchy.org` is asked, as Omarchy's own widget does.

## Known limits

- The heights are a grid of 24 by 24 over 12 km: Open-Meteo takes 600 coordinates a minute.
- A change of daylight saving within the eight days is not seen: the answer has one offset for all of them.
- The land has no rivers, and its village and roads are made up. Its colours are made up too (satellite pictures
  are not fetched yet).

## Check

    blood test weather               # in prototype/: no network
    blood/tools/sample.sh            # in prototype/: part "weather" drives it in a hidden window, no network
    tools/pictures.sh [SCENE...]     # here: made-up weather over three lands, rendered by Blender in build/pictures
    blood build weather.check.main -o build/check --release
    build/check time testdata
    build/check files DIR testdata SCENE   # a made-up place as the cache would hold it (DIR: a test's own)
    build/check fetch PLACEFILE CACHE   # fetches for real; use a public place (Zermatt: testdata is of it)
