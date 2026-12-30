# The engine

The drawing engine of omaplane, a Blood package of its own: a scene in, a picture out, straight on Vulkan. Its users are
the desk and `../still`, a program that draws one picture with the engine alone.

**It takes** the page's lists (`src/lists.blood`: elements, surfaces, covers, ink), a mesh (`src/mesh.blood`), the
block of numbers the shaders read (`src/palette.blood` says the places), a camera (`src/geom.blood`), text
(`src/font.blood`), the pictures of apps and icons, what a thing's app brings (`thing`'s models, `src/own.blood`)
and, to draw in a window, the handles of a Wayland surface.

**It gives** that picture on a window's swapchain or read back as pixels, how long the card took, and the parts a
caller needs beside it: where a ray meets the plane or a model, text shaped and measured, pictures to I420.

## Drawing with it

`../still/src/main.blood` is the whole of it. Under `provide { std.Unsafe }` and then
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
let _ = sc.send(g, mut ty, mut told, engine.scene.New {}, .Everyday, light.light, in_view, block, false, [], [])
let _ = engine.ffi.Gpu.draw(g, red, green, blue)    // behind everything
engine.ffi.Gpu.read(g, mut rgba)                    // offscreen: the pixels
engine.ffi.Gpu.close(g)
```

Further pictures: change the scene or `sc.view`, pack the block again, and say in `New` what is new. `Gpu.add`,
`choose` and `remove` draw to more targets. What only the desk uses (`Front`, `Shows`, `Things`, `Imports`)
stands beside this; `Graphics` provides them all.

**It may depend on** `thing`, Blood's own `image` and `abi`, and the C libraries `package.blood` names (Vulkan,
HarfBuzz, FreeType, fontconfig, librsvg, cairo). Nothing else of omaplane: `../desk/tools/blocks.sh` fails on any
other use, its tests' too.

## Build

The WGSL of `shaders/` goes into the program as SPIR-V: `tools/shaders.sh` writes `src/spv.blood` (not in git),
so run it before `blood check` or `blood test`; `../desk/tools/build.sh` does. The tests run with the desk's
(`blood test` covers the workspace).

## Layout

| File | What |
|---|---|
| `src/anim.blood` | movement between states |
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
| `tools/shaders.sh` | the WGSL of `shaders/` to SPIR-V inside the program |
| `src/gpu_models.blood`, `gpu_things.blood`, `gpu_copies.blood`, `gpu_dress.blood` | things and what their apps bring, on the card |
| `src/brought_send.blood`, `own.blood`, `shaders/model.wgsl` | what a thing's app brings: packed for the card, and what the ray meets of it |
| `src/sun.blood`, `shaders/sun.wgsl`, `cast.wgsl` | the one shadow from the sun: the room each object has in its picture |
| `src/gpu_movie.blood`, `shaders/movie.wgsl` | the Movie drawing: bounced light over a map of the plane |
| `src/gpu_outline.blood`, `shaders/mark.wgsl` | the outline round what is marked |
| `src/gpu_badges.blood`, `icon_load.blood` | icons: files to pictures by size; drawn on the title bars |
| `src/lists.blood`, `palette.blood` | what the card draws and its tiles; the places in the uniform block |
| `src/yuv.blood` | pictures to I420 and back |
