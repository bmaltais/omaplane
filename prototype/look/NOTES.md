# Look prototype (throwaway), 2026-12-27

Question: does the look of the path-traced film survive in real time, and at what GPU cost?
Answer: yes at level B while moving and level C at rest; level A does not. Open `index.html`.

Later the same day: the owner liked the look but wanted something between A and B, and found C's second of
sharpening annoying. Level **everyday** (key 4) is the answer to the first; key 7 to the second.

## Levels 4-7
- **4 everyday**: the same 3D geometry in one 4x MSAA pass straight into sRGB. Soft sun shadow, inner shadow of wells and
  contact occlusion are computed per pixel from the element shapes (grid of 1x1 cells saying which are near). No shadow
  maps, height map, depth of field, bounce or blur. Night: painted glow around orange parts and the screen.
  Penumbra is 1.5 times the 16 degree sun's; sky light raised 1.2 (day) / 1.08 (night) to sit level with the film.
- **5 soft flat**: a flat sheet painted from the same list, standard 1.2 colours, the same shadow shape thrown shorter and
  wider per element height. Lettering, ticks, rings and the screen are their own triangles laid flat.
- **6 pure flat**: the same, solid fills, grey 1.4 px outlines (between the standard's soft outline and high contrast).
- **7**: everyday on screen; 150 ms after the last change, level C accumulates **out of sight** (nothing is presented,
  about 1 s at 1080p) and fades in over 250 ms. Any key or click goes straight back. Stays everyday while the dial turns,
  a shot or the video plays. No depth of field.
- **X** toggles partial redraw (levels 4-6): only the screen rectangle of the objects that changed, with their shadows, is
  drawn into the kept target. Checked pixel-exact against a whole redraw after a dial turn (`look quick ... --damage`).
  Round knobs are not rotated (they look the same), so a dial turn is its notch.
- Code: `src/simple.rs`, `src/simple.wgsl`. **Element list**: `scene.py -- export` now also writes
  `out/dump/elements.json` (127 entries: card, well, slot, groove, fill, solid, ring, slab; footprint, radius, z0, z1, object).
  One list feeds 4, 5 and 6. What it cannot say: text, ticks, rings, the screen picture, reel holes and hubs (their meshes are
  used); the painted stripes (constants in the shader) and the wordmark; domes, dishes and bevels (a shape is a prism);
  more than one tilted slab; state (pressed is read from the key's height, on from the thumb's colour, which label
  belongs to a pressed key from its position); colour and material.

### Cost, RTX 3090 (`tools/bench_simple.py`, same method as bench.py; raw data `out/bench_simple.json`)
GPU ms median (p95), two warm runs agree within 0.02 ms unless two values are given:

| | everyday | soft flat | pure flat |
|---|---|---|---|
| mixer | 0.53 (0.54) | 0.25 (0.27) | 0.21 (0.22) |
| climate | 0.39 (0.41) | 0.15 (0.16) | 0.22 / 0.15 (0.51) |
| calc | 0.88-0.90 (0.95) | 0.36 (0.39) | 0.28 (0.36) |
| habitat | 0.49 (0.51) | 0.16 (0.20) | 0.21 / 0.15 (0.30) |
| dial turning, whole frame | 0.35 (0.57) | 0.15 (0.51) | 0.14 (0.14) |
| dial turning, partial | 0.09 (0.11) | 0.04 (0.05) | 0.03 (0.04) |
| 3840x2160, climate | 1.01 (1.26) | 0.51 (0.55) | 0.47 (0.49) |

Live window, headless sway, 60 Hz, board W and GPU util %. **Every one of these ran while the other demo was open** on the
card (desktop alone then read 38-70 W), so they are upper bounds. Compare A moving 169 W, B 335 W (recorded above).

| | everyday | soft flat | pure flat |
|---|---|---|---|
| moving shot | 64 W, 28 % | 47 W, 30 % | 53 W, 25 % |
| dial turning, partial / whole | 63 / 49 W | 49 / 52 W | 47 / 55 W |
| at rest (0 frames) | 38 W | 38 W | 36 W |

- Partial redraw saves 0.1-0.3 ms of GPU time a frame; in the window's watts the difference is lost in the noise.
- Window VRAM (1104 MiB) includes level C's buffers, which the live window always makes. Offscreen: 814 MiB, 1.6 GiB at 4K.
- The sheet was **not** simplified (1.29 M triangles, cut into tiles); it was not needed for the 2 ms target.
- The window numbers were taken before the last small shader edits; the everyday GPU times after them.

### Is it steady? (`look steady`, `out/steady.json`)
Same frame twice: 0 bytes differ, all levels. Panned 1 px in 20 steps, share of pixels going back and forth by more
than 16/255 (%):

| view | A | B | everyday | soft flat | pure flat |
|---|---|---|---|---|---|
| rest | 0.016 | 0.046 | 0.036 | 0.003 | 0.003 |
| calc | 0.106 | 0.259 | 0.177 | 0.003 | 0.003 |
| climate | 0.080 | 0.144 | 0.038 | 0.002 | 0.002 |
| mixer | 0.050 | 0.219 | 0.121 | 0.002 | 0.002 |

Everyday's wobble (map: `look steady --map DIR`) is on geometry edges, lettering and the steep walls of key slots; the
shadow areas are clean. Live, in headless sway: at key 4 two screenshots 3 s apart are identical and no frame is
presented; at key 7, 0.3 s after letting go of an orbit key the screen is byte-identical to key 4's.

### What is still wrong with 4-7
- Everyday: no coloured reflections or bounce (B's orange on key sides and grooves), no drop shadow under lettering, the
  area light casts no shadow, one height per shape. Steep slot walls turned to the sun show fine hatching and crawl a
  little when panned. A pressed key's orange label is faint at night.
- Soft flat: a fader knob's light halo pales the orange fill just above it. Tilted it reads as a printed sheet.
- Pure flat: an off switch is told by knob position only.
- Key 7's fade changes more than sharpness: a pressed key's orange label turns black (the film has none), the video's
  pink spill appears, keys turn glossier. Mean brightness matches within 4/255 by day, 3 by night. The GPU works for a
  second while nothing visibly happens.

### Not verified for 4-7
A real monitor and the owner's eyes; **any GPU but the 3090** (a per-pixel loop over elements is what to try on an
integrated one); the 4K window; shimmer at night; mouse orbit; text contrast ratios for 4-6; `./evidence.sh` as one
script. The videos in the page were copied from the sibling worktree.

## Two cheap savings in B (2026-12-27, later)
1. **The height map is only redrawn where geometry changed.** It depended on the camera in one way: its light read the
   sun shadow map, which is fitted to what the camera sees. It now reads its own 4096 px sun map over the whole board,
   drawn only with it. A camera move redraws nothing. When parts move, the rectangles they and their sun shadows cover
   are cleared and the geometry is drawn again; the depth test rejects everything outside them before it is shaded.
   Night, the video light, a new video frame or a moved screen still redraw all of it.
2. **Depth of field is off by default for B in the window** (key `F`, or `--dof`); its passes are skipped when off.
   Levels A and C keep theirs, including C's moving preview, which is drawn as B.

**How often a shot needs the map redrawn: every frame** (mixer, climate, calc, habitat). Faders, their fills and tape
reels move all the way through, 34-39 objects a frame, in 3-5 rectangles covering 6-11 % of the map. Only a camera move
with the parts standing (orbit, pan, zoom) needs none. With the video playing (`P`) every new video frame redraws all.

RTX 3090, 1920x1080 unless said, `look bench --cache`, mean of two warm runs of 3 s; after = both savings. **All taken
while the other demo and a model server were on the card.** Raw: `out/bench_b_savings.json`. `move:SHOT` is the camera
alone, `play:SHOT` what Space does (parts move, the video stands).

| GPU ms, median (p95) | before | after | of which height map |
|---|---|---|---|
| mixer, camera only | 15.7 (33) | 9.8 (17) | 3.7 → 0.0 |
| climate, camera only | 13.5 (22) | 7.2 (12) | 3.7 → 0.0 |
| calc, camera only | 17.9 (27) | 11.9 (20) | 3.6 → 0.0 |
| habitat, camera only | 12.0 (20) | 5.9 (10) | 3.7 → 0.0 |
| mixer, shot as filmed | 15.8 (24) | 10.5 (18) | 3.7 → 0.9 |
| climate, shot as filmed | 13.5 (22) | 8.2 (13) | 3.7 → 1.0 |
| calc, shot as filmed | 18.3 (27) | 13.0 (22) | 3.8 → 0.9 |
| habitat, shot as filmed | 12.1 (20) | 6.8 (11) | 3.7 → 0.9 |
| dial turning | 13.4 (22) | 7.6 (14) | 3.7 → 0.6 |
| 4K climate, camera only | 35.7 (53) | 23.9 (38) | 3.9 → 0.0 |
| 4K climate, as filmed | 36.7 (53) | 25.5 (27) | 3.9 → 1.1 |
| 4K dial turning | 36.6 (52) | 24.8 (39) | 3.9 → 0.6 |

Saving 1 alone (depth of field on): mixer 12.0, climate 9.8, calc 14.4, habitat 8.4 ms for the camera; dial 10.0.

Live window, headless sway 1080p, climate shot playing (Space), 61 frames/s in every case, two runs:

| | before | after | saving 1 alone (one run) |
|---|---|---|---|
| GPU util % | 82 | 51 | 64 |
| board W | 331-337 | 283 | 315 |

Idle between runs, demo open: about 40 W. The process holds 257 MiB more VRAM; the new map itself is 64 MiB (the rest is
presumably the allocator taking a new block).

### Checked
- `look identity DIR`: one renderer keeping its maps, walked through dial turns, the stop after them, pans, shot frames,
  a jump, video light off/on, a new video frame and switches from A and C; mixer, climate, calc, habitat, day and night,
  no depth of field. **0 of 176 pictures differ** from ones that redrew everything.
- Before against after (same harness on the old renderer): at most 11/255, under 0.3 % of pixels by more than 2/255,
  mostly in glossy reflections of the sheet. With the old camera-fitted matrix put back into the new code the stills are
  byte-identical to before, so the board-wide sun map is the whole difference.
- A, C, everyday, soft flat and pure flat stills: byte-identical to before.
- Live window (headless, `wtype`, `grim`): after the dial stops and after a shot stops the screen is byte-identical to
  the start; `F` turns depth of field on and off again.
- Found on the way and fixed: switching from A or C to B without moving reused that level's shadow maps (up to 218/255
  off). One clippy warning in `simple.rs`.

### Not verified
The owner's eyes and a real monitor; a pure camera move in the live window (only in `bench`); any other GPU; night in the
window; `tools/bench.py` as a whole (its B window runs now have no depth of field, its offscreen B runs still do).
Still pictures of B in `out/rt` and `index.html` were not regenerated.

### Bigger, not done
Visibility and blur (3.4 ms) and shading (2.5 ms) are now most of B: lowering them changes the picture. While parts move,
the height map still transforms the whole scene (1.57 M triangles, mostly the sheet) twice; cutting the sheet into tiles
and drawing only those under the rectangles would take part of the remaining 0.6-1.0 ms.

## Commands
- Live window (on your own desktop): `cargo run --release` in this folder. Keys are printed at start:
  `1/2/3` level A/B/C, `4/5/6/7` see below, `X` partial redraw, `N` day/night, `V` video light, `P` play video, `O` dial, `F` depth of field (B: off until asked), `R` resting view,
  `T` next shot, `Space` play shot, arrows pan, `A/D` orbit, `W/S` tilt, `Q/E` zoom.
  It needs the scene dump once: `blender -b -P scene.py -- export` (already there in this worktree).
  Run it inside the hidden compositor instead with `tools/headless.sh target/release/look live --seconds 10`.
- Regenerate all evidence offscreen (nothing appears on screen): `./evidence.sh`
  (Blender 5.3, ffmpeg, sway, python3 with numpy; a few minutes of Cycles plus about 12 minutes of measuring).

The pictures and videos in `out/` are not committed (about 165 MB, all regenerated by `evidence.sh`); the raw numbers
(`out/bench.json`, `out/contrast.json`) are.

## What was built
- `scene.py`: the film's scene; MIXER, CLIMATE, CALC, HABITAT and TAPE as in the film, TRAJECTORY replaced by
  SIGNAL (two text fields per the standard, one focused, and a tilted slab playing a procedural video).
  It renders the Cycles references (128 samples + OptiX denoise, Khronos PBR Neutral, no motion blur) and
  dumps the same scene as our own mesh format (`out/dump/`).
- The sheet: 4.57 M vertices / 9.14 M triangles in the film, rebuilt as an error-bounded quadtree with exact
  normals: 0.64 M / 1.29 M. Whole scene: 335 objects, 0.88 M vertices, 1.57 M triangles, 63 MB.
  Full mesh against rebuilt, both in Cycles, mean absolute difference per 8-bit channel: mixer 0.08,
  calc 0.36, resting view 0.08.
- `src/`: Bevy 0.20.1 as host (window, input, wgpu device); own passes in `shader.wgsl`. Bevy's PBR renderer
  is not used, so these numbers are not numbers for stock Bevy.

## Levels
- A: 4x MSAA forward, 4096 px PCF sun shadow, sky ambient, analytic area light.
- B: soft shadows (PCSS) for sun and area light; a top-down height map (2720x1680) marched for sky visibility
  and one bounce; separable blur; half-resolution depth of field.
- C: B while moving. Still: 256 samples jittered over pixel, lens, sun disc, area light and sky, one bounce ray
  through the height map; then nothing is drawn. With a video playing, the static light is accumulated once and
  the video light and picture are added in one pass per video frame.
- D (live path tracing): **not attempted** (time went into B and C). The device does expose ray query.

## Cost, RTX 3090
GPU time from timestamp queries, offscreen, uncapped, everything redrawn each frame, two warm runs (ms, median):

| 1920x1080 | A | B |
|---|---|---|
| mixer | 6.2 / 6.3 | 14.9 / 14.9 |
| climate | 4.6 / 4.6 | 12.5 / 12.6 |
| calc | 7.8 / 8.1 | 17.0 / 17.2 |
| habitat | 4.2 / 4.2 | 11.2 / 11.6 |
| dial turning | 4.7 / 4.7 | 13.2 / 12.8 |
| video light playing | 3.0 / 3.0 | 11.1 / 11.1 |

B p95 is 14–21 ms. C settles in 0.79–0.93 s (3.5 ms a sample); C video pass 0.55 ms.
At 3840x2160: A climate 14.4 / 14.5; B climate 34.0 / 34.4 (p95 47–52); B video 28; C settle 2.5 s;
C video pass 2.2 ms. B's passes at 1080p (climate): height map 3.7, visibility+blur 3.4, shading 2.5,
depth of field 2.3; at 4K visibility+blur 13, shading 8, depth of field 7.5.

Live window in a headless sway, vsync 60 Hz, whole board (desktop baseline: 35.5 W, 7–12 % util, 210 MHz, P8):

| case (1080p) | level | frames/s | util % | W |
|---|---|---|---|---|
| moving shot | A | 60 | 37 | 169 |
| moving shot | B | 60 | 80 | 335 |
| dial turning | A | 60 | 40 | 198 |
| dial turning | B and C | 60 | 75–77 | 336 |
| video playing (30 fps) | A | 30 | 27 | 151 |
| video playing | B | 30 | 39 | 216 |
| video playing | C | 30 | 34 | 52 |
| at rest | A, B, C | **0** | 8–11 | 36–38 |

At 4K: B moving holds only 30 fps at 100 % util, 343 W; C video 30 fps at 72 W; C rest 0 frames, 40 W.
VRAM of the process: 784 MiB at 1080p (790 with video), 2.1 GiB at 4K.

### How, and what disturbs the numbers
- `tools/bench.py` (all but the contrast); raw data in `out/bench.json`, with the GPU process list.
- The card is shared: a model server (about 9 GiB), two dictation workers, the desktop. None were touched.
  Baselines before, between and after agree within 1 W except the reading between the two parts (memory
  clock still high after the offscreen runs: 85 W mean), which is not used.
- Offscreen SM clocks were 1.55–1.9 GHz (boosted), so frame times are not idle-clock artefacts. Capped runs
  clock lower than the maximum where the driver sees slack, so util % is not a share of peak throughput.
- A's first resting reading was 120 W: the card was still in P2 from the case before. Re-measured after 15 s.
- "Video playing" B redraws the whole frame per video frame; "dial turning" redraws the whole frame too.
  There is **no damage tracking or partial redraw**; the dial numbers are the cost without it.
- Offscreen `--what video` and `dial` are uncached worst cases. These B numbers are from before the savings below.

## Text contrast (WCAG ratio from pixels, resting view; `tools/contrast.py`)
The video light raises the background by 1.6 % at most and moves no ratio by more than 0.5.

| label | day off → on (B) | night off → on (B) | film day off / on |
|---|---|---|---|
| CALLSIGN | 12.1 → 12.1–12.2 | 8.4 → 8.6–8.7 | 10.0 / 9.9 |
| typed text | 12.4 → 12.4–12.6 | 8.4 → 8.7–8.9 | 11.2 / 11.3 |
| helper "SHOWN TO DECK 3" | 2.6 → 2.6 | 3.4 → 3.5 | 2.8 / 2.7 |
| "NOW PLAYING" | 2.6 → 2.6 | 2.1 → 2.1 | 2.4 / 2.4 |

The helper and caption are far below 4.5:1 with the light off too, in the film as well: the film's thin,
small muted lettering is the cause, not the video light. "NOW PLAYING" lies behind the screen's plane, so it
receives no video light at all.

## The video light
- It is **exaggerated**: the screen displays at 1.0 and casts at 12x, in the film and in real time alike.
- Even so the spill is faint: a pink tint on the fields by day, very hard to see at night (surfaces reflect
  about 2 %). A screen lying flat at card height lights nothing coplanar; the slab is tilted 38 degrees.

## What still differs from the film (B and C)
- The side of the dial reflects less (weaker glossy band).
- The contact line under the dial is bright where the film is dark (thin gaps are below the method's reach).
- Narrow key slots and under fader knobs are a little flatter and brighter.
- Night: orange glossy reflections in thin grooves (habitat) mostly missing; flat surfaces slightly darker.
- Lettering drop shadows a little weaker; day label contrast is higher than the film's.
- No shadows from the video light in real time, no ambient occlusion under the slab, no video-light bounce in C.
- Depth of field is a half-resolution gather; strong blur is less smooth.
- **Level C around the tilted screen is worse than B** (visible in `comms` and the resting view, day): the ground
  under the slab and the slab's lower side face are clearly darker than the film, with a small wedge-shaped
  shading break at its lower corner. Likely the slab blocks sky light through the shadow map while its white
  underside gives nothing back (the height map cannot hold overhangs); the cause was not isolated.
- Mean absolute difference to Cycles, no depth of field (0–255), six views: day A 2.5–6.5, B 1.8–5.2,
  C 2.1–4.5; night A 3.4–10.3, B 2.3–6.7, C 1.1–5.2. This number barely separates A from B: judge by eye.
  A few constants (bounce gain 1.35, environment specular 1.15, under-overhang light 0.55) were tuned
  against these references, so the same scene flatters the result somewhat.

## Limits of the method that matter for the engine
- The height map only knows the top surface: overhangs (fader knobs) are special-cased, and it covers this
  flat board. Free-standing or stacked 3D objects would need something else.
- One scene, one board size, one GPU. Nothing was tried on an integrated or older GPU.

## Not verified
- Frame pacing and input latency on a real monitor (only a headless compositor).
- How the live window looks on the owner's monitor or with fractional scaling (scale is forced to 1).
- Mouse drag and wheel; orbit, tilt and zoom keys, `Space` (the other keys were driven with `wtype`).
- `./evidence.sh` as one script: its steps were run one by one, the script itself was only syntax-checked.
- Videos were checked by their frames, not played in a browser.
- The moving videos compare to no Cycles video (`scene.py -- video climate day 32` would render one).
