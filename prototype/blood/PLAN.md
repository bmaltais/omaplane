# Blood: do what the Rust prototype does (owner, 2026-12-28)

Owner: "don't over improve blood for speed, we can always do that later. Let's keep building it so it can do what the
current rust can do." Speed work stops after the first table; ideas are kept in `prototype/blood/NOTES.md`.

Branch `prototype/blood`, one step per agent, each ending in something to run and a picture comparison with the Rust:
1. **Text:** shaping, sharp small text, numbers that change; then the desk is complete.
2. **The four looks, day and night, accents, materials** (glass, velvet), read from the same set files.
3. **Movement:** presses, pointing, settling, reduced motion; keyboard control of the desk; lean and zoom.
4. **The board and the other parts** (switch, slider, field...), so that every role exists.
5. **Settings:** the one table, search, undo, presets, the panel, cards on the things, the sun of light.
6. **Menus and settings mode,** in their final form.
7. **The same checks:** check.sh and --measure against both programs, so that "the same" is proven and not claimed.

Order: what is visible soonest and what others need first. The Rust stays the reference; what is new and not yet settled there
(menus, settings mode) is ported last, once, not chased. **Decided (owner, 2026-12-28): once the sun
menu and the settings mode are done in Rust, no new features there; everything new is built only in Blood,** starting with the
brushed metal dials. Bugs in the Rust that would make a wrong reference are still fixed.
Walls that would change the plan: text not as sharp as today, a compiler bug with no way round, hosting apps (#25).

**Browser** (owner asked, 2026-12-28; read, not tried): Blood builds WebAssembly and has `ui.web`; our shaders are WGSL, which
browsers take through WebGPU, and use 8 storage buffers, just the number WebGPU guarantees. So keep: only what WebGPU has in the
shaders, no ninth storage buffer in a stage, and window, input, files and text behind their own narrow calls, since C
glue does not carry over. The native apps and the plane could run there; hosting Linux apps could not, except as a
video stream from a computer. A small try (the desk in a page) fits after text and looks.

**C code** (owner asked why, 2026-12-28; they want everything in Blood in the end). **The window is Blood now** (NOTES.md). Left:
`gpu_wgpu.c` (525 lines, wgpu-native; to be written straight on Vulkan) and the test tool `tools/pointer.c` with its protocol files. It was the quick way, as in Blood's own
`ui`; both libraries have C interfaces full of nested structures and callbacks. Rules from now on: no logic of ours in C, no
new C file where Blood can call the library itself (text: call HarfBuzz and FreeType, or whatever is chosen, from Blood),
the two files grow only by what a step needs. **Now, beside the text work (owner, 2026-12-28: "we need to try to get to pure blood code for our own code"),** in
worktree `~/github/omaplane-blood-pure`, branch `prototype/blood-pure`: rewrite both in Blood (`extern service`, `@c_fn` for the
callbacks), one at a time, same picture and same speed; keep C only where Blood cannot do it, and say what and why.
