# The engine

The drawing engine of omaplane, a Blood package of its own: a scene in, a picture out, straight on Vulkan. The
desk is its one user today.

**It takes** the page's lists (`src/lists.blood`: elements, surfaces, covers, ink), a mesh (`src/mesh.blood`), the
block of numbers the shaders read (`src/palette.blood` says the places), a camera (`src/geom.blood`), text
(`src/font.blood`), the pictures of apps and icons, what a thing's app brings (`thing`'s models, `src/own.blood`)
and, to draw in a window, the handles of a Wayland surface.

**It gives** that picture on a window's swapchain or read back as pixels, how long the card took, and the parts a
caller needs beside it: where a ray meets the plane or a model, text shaped and measured, pictures to I420.

It has no plain way in of its own yet: the desk calls its `Gpu`, `Front`, `Shows`, `Things` and `Imports`
services (`src/gpu.blood`'s `Graphics` provides them all).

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
