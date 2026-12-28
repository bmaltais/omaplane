# Blood: do what the Rust prototype does (owner, 2026-12-28)

Owner: "don't over improve blood for speed, we can always do that later. Let's keep building it so it can do what the
current rust can do." Speed work stops after the first table; ideas are kept in `prototype/blood/NOTES.md`.

Branch `prototype/blood`, one step per agent, each ending in something to run and a picture comparison with the Rust:
1. **Text:** shaping, sharp small text, numbers that change; then the desk is complete. *Done.*
2. **The four looks, day and night, accents, materials** (glass, velvet), read from the same set files. *Done.*
3. **Movement:** presses, pointing, settling, reduced motion; keyboard control of the desk; lean and zoom. *Done.*
4. **The board and the other parts** (switch, slider, field...), so that every role exists. *Done.*
5. **Settings:** the one table, search, undo, presets, the panel, cards on the things, the sun of light.
   *Done: the table, search, undo, presets (`prototype/blood-settings`).*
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

**C code** (owner asked why, 2026-12-28; they want everything in Blood in the end). Today about 760 lines by hand: `gpu_wgpu.c` (525,
wgpu-native) and `window_wayland.c` (196, libwayland), plus generated protocol files. It was the quick way, as in Blood's own
`ui`; both libraries have C interfaces full of nested structures and callbacks. Rules from now on: no logic of ours in C, no
new C file where Blood can call the library itself (text: call HarfBuzz and FreeType, or whatever is chosen, from Blood),
the two files grow only by what a step needs. **Now, beside the text work (owner, 2026-12-28: "we need to try to get to pure blood code for our own code"),** in
worktree `~/github/omaplane-blood-pure`, branch `prototype/blood-pure`: rewrite both in Blood (`extern service`, `@c_fn` for the
callbacks), one at a time, same picture and same speed; keep C only where Blood cannot do it, and say what and why.

**Graphics card: Vulkan straight from Blood, not wgpu** (agent's decision, 2026-12-28, about 75 %; cheap to undo, the wgpu
file stays in git). Why: wgpu-native 29 cannot import another app's picture (dmabuf), so hosting apps would force the change
later; rewriting the wgpu calls in Blood first would be thrown away; it also removes the largest library we ship and fits
"pure Blood" and "as fast as Blood can be". Price: we own swapchain, memory and synchronisation (700 to 900 lines, estimate),
and WGSL is turned into SPIR-V at build time (naga, the same compiler, so the picture should stay equal). WGSL stays the
source, for a browser version. Same boundary as `c/gpu.h`. Starts when the window part is back.
**Hosting apps** (research/blood-hosting.md on branch `research/blood-hosting`, about 60 % sure): a separate Rust process with
Smithay passes the apps' pictures and input over a socket; Blood draws. Could later be replaced by our own server in Blood
on libwayland-server (5,000 to 8,000 lines, estimate). Smallest try: one Chromium picture into a Blood program.
