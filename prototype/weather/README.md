# weather

Your own land on the plane, with its weather (issue #85): a round cut of the real terrain round you, with water,
trees and houses, under the sky of any hour of the next day. An app of its own, on the desk as **Weather** (the
search finds it, also by "forecast", "rain", "temperature"). It knows only `../thing`. Version in `package.blood`.

## On the desk

**One turn is one day.** The rim is a clock with the shown hour's block at the front, nearest you, over the hour,
temperature, sky, wind, day and place flat on the desk: earlier hours to its left, later ones to its right, and as
time passes the ring slides to the left. The land stands still (one that turned made the owner dizzy), its south at the
far side at first, so that sun and moon go over it from left to right and light and shadows move; south of the equator
they go over the front. Untouched it plays the next 24 hours (90 s a turn), then starts
again at now.

To set the hour: drag the rim (what was taken stays under the pointer), drag the sun, click a block, wheel over the
land, or the left and right keys. It plays on 4 s after the last touch. A click on the land, or Space, holds and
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
ball itself is pale. At night the ball is the moon in its phase of that hour, lit from the right when waxing as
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
temperature in large with sky, wind, feels like, time and place; play or stop (Space); the next 24 hours as a line of
time, temperature as a line, rain (snow: paler) as bars, the shown hour marked, to drag or wheel to a whole hour; and
°C or °F. D and A are the hour after and before, as the arrows.

## The files

| File (`src/`) | |
|---|---|
| `place.blood` | the place, from Omarchy's `weather.json` or `geo.omarchy.org`, rounded to 0.01 degree as it is read; which units a country gets |
| `hud.blood` | the panes when stepped into, and a hand on them |
| `ask.blood`, `live.blood` | the addresses; fetching with `curl` without ever waiting, what is kept in `~/.cache/omaplane/weather`, again every 15 minutes, later after each failure |
| `read.blood`, `forecast.blood` | strict JSON in; whatever a server sends is read or refused |
| `known.blood` | all that is known as plain values, written as one list of numbers and one short text |
| `hour.blood`, `sky.blood`, `words.blood` | the weather of any moment, eased between the hours; sun, moon and phase; the words |
| `heights.blood`, `land.blood`, `town.blood`, `paint.blood` | the land: shape, water, sides and base; roads and where houses and trees stand; what a moment makes of it |
| `flora.blood`, `picture.blood`, `light.blood` | the shapes of trees, houses and boulders as copies; the pictures (ground detail, cut earth, wood) and where each vertex lies in them; the light and air of a moment |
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

## Known limits

- The heights are a grid of 24 by 24 over 12 km: Open-Meteo takes 600 coordinates a minute.
- A change of daylight saving within the eight days is not seen: the answer has one offset for all of them.
- The ground's picture is painted once for a land, about a quarter of a second in a release build.
- The land has no rivers, and its village and roads are made up. Its colours are made up too (satellite pictures
  are not fetched yet).

## Check

    blood test weather               # in prototype/: no network
    blood/tools/sample.sh            # in prototype/: part "weather" drives it in a hidden window, no network
    blood build weather.check.main -o build/check --release
    build/check time testdata
    build/check files DIR testdata SCENE [UNIX]  # a made-up place as the cache would hold it (DIR: a test's own)
    build/check fetch PLACEFILE CACHE   # fetches for real; use a public place (Zermatt: testdata is of it)

## Sounds

`src/sounds.blood` says what the hour sounds like, as `thing.kind.Sound` values the desk makes and plays (stepped
into the thing; "Sounds" in `../blood/README.md`):

| heard | when |
|---|---|
| rain: hiss, drops, and a low pour when heavy | by mm/h |
| wind, gusting; a whistle from about 9 m/s | by speed and gusts, from 1.5 m/s |
| waves, from the side where the sea is | the land has points at sea level |
| thunder | a thunderstorm hour; the land flashes first, the further off the later the rumble |
| birds | light, before noon, 2 to 30 °C, dry, not windy |
| crickets | dark, from about 15 °C, dry |

Snow falling or lying makes wind and calls quieter. Listen without a desk: see `desk.wavs` in `../blood/README.md`.

