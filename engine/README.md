# The engine

The drawing engine of omaplane, a Blood package of its own: a scene in, a picture or a film out, straight on Vulkan. Its
users are the desk and `../reel`, a program that films one scene with the engine alone.

**It takes** the page's lists (`src/lists.blood`: elements, surfaces, covers, ink), a mesh (`src/mesh.blood`), the
block of numbers the shaders read (`src/palette.blood` says the places), a camera (`src/geom.blood`), text
(`src/font.blood`), the pictures of apps and icons, what a thing's app brings (`thing`'s models, `src/own.blood`)
and, to draw in a window, the handles of a Wayland surface.

**It gives** that picture on a window's swapchain or read back as pixels, how long the card took, and the parts a
caller needs beside it: where a ray meets the plane or a model, text shaped and measured, pictures to I420,
drawings blended into one picture and a writer of films (`src/film.blood`).

## Drawing with it

`../reel/src/main.blood` is the whole of it. Under `provide { std.Unsafe }` and then
`provide { engine.ffi.Graphics, engine.ffi.Hb, engine.ffi.Ft, engine.ffi.Fc }`:

```
let g = engine.ffi.Gpu.open(0, 0, W, H, 0)          // no window, no front layer; 0: no card
let ty = engine.text.Type.new()
let sc = engine.scene.Scene.new()
sc.view = engine.geom.View { tilt: 34.0, turn: -8.0, zoom: 1.0, pan_x: 0.0, pan_y: 0.0, eye: engine.geom.EYE }
sc.mix = 1.0                                        // text from outlines, for a view that leans
sc.start(w, h)
let ground = sc.ground(engine.geom.rect(-1500.0, -1500.0, 4300.0, 3700.0), 14.0)
let group = sc.group()                              // what stands in a group throws a shadow
let plate = sc.slab(engine.scene.Face { obj: group, ..ground }, r, 36.0, 0.0, 14.0, 5.0, engine.palette.RAISED, 0)
let _ = sc.label(mut ty, plate.on(), "words", 40.0, 600, false, x, y, engine.palette.INK)
let light = engine.light.Shading {}                 // `paint` the colour tokens used, set materials
let block: Vec<f32> = []
light.block(mut block, w, h, sc.view, sc.sheets.len())
let told = engine.scene.Told {}                     // per target: what it was last told
let _ = sc.send(g, mut ty, mut told, light.light, block, engine.scene.How {})
let _ = engine.ffi.Gpu.draw(g, red, green, blue)    // behind everything
engine.ffi.Gpu.read(g, mut rgba)                    // offscreen: the pixels
engine.ffi.Gpu.close(g)
```

`How {}` is all of it new, the everyday drawing and tiles for what the window sees; name `new`, `drawing`
(`.Movie`), `in_view` or `covered` where that does not do. Things the sun also sees go in `sc.bodies` and
`sc.body_boxes`. Further pictures: change the scene or `sc.view`, pack the block again, and say in `How.new` what
is new (or nothing: all of it goes again). `Gpu.add`, `choose` and `remove` draw to more targets. What only the
desk uses (`Front`, `Shows`, `Things`, `Imports`) stands beside this; `Graphics` provides them all.

## Saving a film

Also provide `engine.film.Pipes`; `ffmpeg` is what writes. The loop and the world's movement are the caller's.

```
let out = engine.film.film("a.mp4", w, h, 60)       // h264, bt709, crf 14; w and h even. `still` for one picture
if !out.is_open() { /* ffmpeg did not start */ }
let blend = engine.film.Blend {}
for each picture:
    blend.start(rgba.len())
    for i in 0..n:
        let tap = engine.film.drawing(i, n)         // in the pixel, on the lens, in the shutter's time
        // move the world to (picture + shutter * tap.moment) / 60 s, and the camera: `view`
        sc.view = engine.film.tapped(view, tap, w, h, lens, engine.film.depth(sc.w, sc.h, view, sharp_point))
        // block, send, draw, read(mut rgba) as above
        blend.add(rgba)
    blend.mean(mut rgba)                            // the mean in linear light
    if !out.put(rgba) { /* ffmpeg takes no more */ }
if !out.close() { /* ffmpeg failed */ }
```

The writer takes any pictures of one size, drawn or not: blending is not needed to record.

**It may depend on** `thing`, Blood's own `image` and `abi`, and the C libraries `package.blood` names (Vulkan,
HarfBuzz, FreeType, fontconfig, librsvg, cairo). Nothing else of omaplane: `../desk/tools/blocks.sh` fails on any
other use, its tests' too.

## Recording a window while it is used

`engine.ffi.Takes` (provided by `Graphics`) copies the chosen target's picture (a window's, or an offscreen
one's, for a film from a camera of its own) into one of three buffers as it is
drawn (`open`, `arm` before a `draw`, `arrived` afterwards, `close`) and never waits for the card; `mark` draws
plain rectangles after the copy, seen on the screen and not in the picture taken. `engine.record.writer`, run in a
thread of its own, takes orders over a channel and writes an mp4 by ffmpeg: each picture with the time it came (a
still one costs next to nothing when `Again` is sent a few times a second), the pointer laid on it, the sound of a
PulseAudio source beside it. Also provide `engine.record.Tape` and `engine.record.Programs`: the caller starts and
ends ffmpeg, and no wait for it is without end. `../desk/src/record.blood` is the one user.

## Build

The WGSL of `shaders/` goes into the program as SPIR-V: `tools/shaders.sh` writes `src/spv.blood` (not in git),
so run it before `blood check` or `blood test`; `../desk/tools/build.sh` does. The tests run with the desk's
(`blood test` covers the workspace).

## Layout

| File | What |
|---|---|
| `src/anim.blood` | movement between states |
| `src/film.blood` | drawings blended into one picture, and the writer: ffmpeg by a pipe |
| `src/record.blood` | a film made while the program goes on: the writer's thread |
| `src/gpu_take.blood` | the window's picture read back without waiting, and the mark that is not in it |
| `src/scene.blood` | what the card draws: faces, dents, bodies, plates, and the tiles |
| `src/words.blood` | painted shapes and text on those faces |
| `src/light.blood` | light and materials as plain numbers, and the shaders' block from them |
| `src/send.blood` | a changed scene to the card, only what is new |
| `src/gpu_dmabuf.blood` | apps' pictures straight from the graphics card: import and drop |
| `shaders/common.wgsl` | Blood's own copy of the Rust version's lighting, which asks the sun's picture |
| `src/gpu_apps.blood`, `shaders/app.wgsl` | app pictures on the card: texel for pixel at rest, mip levels else; the shadow on them |
| `src/geom.blood`, `mesh.blood` | camera and sheets; rounded profiles swept into vertices |
| `src/font.blood`, `atlas.blood`, `curves.blood` | faces and shaping; small level text as bitmaps; leaning text as outlines |
| `src/clib.blood` | HarfBuzz, FreeType and fontconfig, called directly |
| `src/gpu.blood`, `vk.blood` | the only way to the graphics card: the `Gpu` calls, straight on Vulkan |
| `src/gpu_target.blood` | what of it is one window's (`Target`): made and dropped while the card goes on |
| `src/gpu_tests.blood` | the Vulkan structures against the headers |
| `src/gpu_front.blood`, `shaders/front.wgsl` | the front layer on the card: over a kept picture of the plane, shadow, icons |
| `src/gpu_glass.blood`, `shaders/glass.wgsl` | see-through panes on the front layer: the plane under them softened, and the pane drawn |
| `tools/shaders.sh` | the WGSL of `shaders/` to SPIR-V inside the program |
| `src/gpu_models.blood`, `gpu_things.blood`, `gpu_copies.blood`, `gpu_dress.blood` | things and what their apps bring, on the card |
| `src/brought_send.blood`, `own.blood`, `shaders/model.wgsl` | what a thing's app brings: packed for the card, and what the ray meets of it |
| `src/sun.blood`, `shaders/sun.wgsl`, `cast.wgsl` | the one shadow from the sun: the room each object has in its picture |
| `src/gpu_movie.blood`, `shaders/movie.wgsl` | the Movie drawing: bounced light over a map of the plane; a face mirrors what stands beside it by its material's roughness, in full up to 0.6, not at all from 0.85 |
| `src/gpu_outline.blood`, `shaders/mark.wgsl` | the outline round what is marked |
| `src/gpu_badges.blood`, `icon_load.blood` | icons: files to pictures by size; drawn on the title bars |
| `src/wallpaper.blood`, `gpu_wallpaper.blood`, `shaders/wallpaper.wgsl` | the ground's wallpaper: a picture's fit and reading, its place on the card, and the wash or picture drawn |
| `src/skin.blood`, `gpu_skin.blood`, `shaders/skin.wgsl` | a material's pictures: made into two layers, their stacks on the card, and drawn repeating with their relief |
| `src/lists.blood`, `palette.blood` | what the card draws and its tiles; the places in the uniform block |
| `src/yuv.blood` | pictures to I420 and back |
