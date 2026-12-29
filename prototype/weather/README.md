# weather

Your own land on the plane, with its weather (issue #85): a round cut of the real terrain round you, with water,
trees and houses, under the sky of any hour of the next days. An app of its own; this package is all of it but the
join to the desk. It knows nothing of the desk. Version in `package.blood`.

## The files

| File (`src/`) | |
|---|---|
| `place.blood` | the place, from Omarchy's `weather.json` or `geo.omarchy.org`, rounded to 0.01 degree as it is read; which units a country gets |
| `ask.blood`, `live.blood` | the addresses; fetching with `curl` without ever waiting, what is kept in `~/.cache/omaplane/weather`, again every 15 minutes, later after each failure |
| `read.blood`, `forecast.blood` | strict JSON in; whatever a server sends is read or refused |
| `known.blood` | all that is known as plain values, written as one list of numbers and one short text |
| `hour.blood`, `sky.blood`, `words.blood` | the weather of any moment, eased between the hours; sun, moon and phase; the words |
| `heights.blood`, `land.blood`, `town.blood`, `paint.blood` | the land: shape, water, sides and base; village, roads and trees; the colours of a moment |
| `rim.blood`, `sunpath.blood` | the ring of 24 hours; the sun's way over the model and back from a ray to its hour |
| `air.blood` | clouds, fog, rain and snow as lists |
| `scene.blood` | what the desk asks: every part from `Known`, the moment shown and the settings |
| `check.blood` | the check program |

## The model

In the frame of a thing (`thing.kind`): half sizes, x east, **y down the plane, so north is -y**, z up, 0 at the
foot. Ten numbers a vertex: place, normal, colour (linear), and `rough + 2 * round(8 * glow)`. The land's edge is at
0.8, the rim between 0.85 and 0.995; 35,000 to 42,000 triangles with the rim. `Soft`, `Drops` and `Lamp` are the
desk's, field by field.

The desk keeps a `Known` (from `weather.live`) and asks `weather.scene`: `model` (or once `land` and then
`model_on` for each moment), `soft`, `drops`, `lamps`, `room`, `headline`, `sun_path`, `dragged_sun`, `picked`.
Nothing is kept by these: the same question, the same answer.

How it is made:

- **Water**: heights of 0.5 m and less are sea. A patch of at least 7 grid points level to 1 cm with almost no lower
  neighbour is a lake.
- **Height**: a range of `r` m stands `0.07 + 0.3 r / (r + 600)` half sizes tall, so flat country still has a
  shape and a mountain fits.
- **The same place, the same land**: everything strewn comes from the place's coordinates.
- **The moment** changes colours only (snow, wet, season, lamps), so a grown land is kept and painted again.

## What leaves the computer

The place rounded to 0.01 degree, to Open-Meteo (forecast and heights), and the user agent `omaplane-weather`. The
height grid's points are fixed steps round that rounded place. A place file with only a name sends the name to
Open-Meteo's geocoding. Without a place file `geo.omarchy.org` is asked, as Omarchy's own widget does.

## Known limits

- The heights are a grid of 24 by 24 over 12 km: Open-Meteo takes 600 coordinates a minute.
- A change of daylight saving within the eight days is not seen: the answer has one offset for all of them.
- The land has no rivers, and its village and roads are made up.

## Check

    blood test weather               # in prototype/: no network
    tools/pictures.sh [SCENE...]     # here: made-up weather over three lands, rendered by Blender in build/pictures
    blood build weather.check.main -o build/check --release
    build/check time testdata
    build/check fetch PLACEFILE CACHE   # fetches for real; use a public place (Zermatt: testdata is of it)
