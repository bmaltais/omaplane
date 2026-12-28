# Brief: first try at Blood (owner, 2026-12-28)

Starts when the Recessed work is merged. Folder `prototype/blood` in a new worktree `~/github/omaplane-blood`, branch
`prototype/blood`, from `prototype/recessed`. Newest Blood release at the start (0.0.25 on 2026-12-28), pinned in the project.

**Question:** can Blood carry this interface, and what would a full port cost? A try with an end, not the port itself:
stop after the last step or at a wall with no way round, and report. Speed over perfection.

Known (read, not tried): Blood calls C libraries directly; its own `ui` draws on Linux through wgpu-native 29 with C glue
for Wayland, FreeType, HarfBuzz; our shaders are WGSL. Its `ui` has no screen reader on Linux and no input method under
Wayland. A `materials` package has brushed steel, velvet and more as plain data. Smithay has no counterpart seen.

1. **Tools:** Blood and wgpu-native 29 from their release files, checksums compared where published, unpacked under
   `~/.local/share/omaplane-blood`; read an install script before running it; nothing with sudo, no change to shell profiles.
2. **Same picture:** the mixing desk in Moulded, by day, offscreen, from our own WGSL files unchanged if possible, reading
   our set files. Compare with the Rust `--shot` of the same view: mean and largest difference, with a picture of it. Text
   may be missing at first.
3. **Alive:** a window (headless sway only), one dial that turns, night on a key, redraw only when something changed.
4. **Text:** through Blood's own text code or HarfBuzz and FreeType; compare sharpness at 13 px.
5. **Numbers:** lines, build time clean and after a one-line change, check time, size of the program, GPU and CPU time per
   frame, start time; each against Rust, same view.
   The owner hopes for faster drawing, a smaller program, less code and shorter builds: answer each of the four with a
   number. Size counts everything that must be shipped (program plus wgpu-native and other libraries we would add), next
   to the Rust program. Split the frame time into GPU and CPU, since the shaders are the same. Lines: without the shaders,
   and for the same functions only.
   **Fair speed test** (owner, 2026-12-28: real numbers, Rust against Blood). Same view, window size, look, shaders, graphics
   driver and optimised build; nothing else heavy running; runs alternate Rust, Blood, Rust, Blood. Middle value and
   slowest 1 % of at least 1,000 frames, after a warm-up. Measure:
   - a still scene (must cost nothing), one dial turning, everything redrawn, and many things (10 and 100 desks' worth);
   - CPU time per frame split into input, layout, preparing the draw, handing it to the card; GPU time apart;
   - time from an input event to the frame handed over, start to first frame, memory.
   Rust uses wgpu 30 and Blood wgpu-native 29: say so, and if they differ in GPU time, find out whether that is the cause
   before crediting the language. Rust's numbers are taken once and recorded. Differences under 3 % count as equal.
   Compare only what both versions do; a missing feature (text, say) is switched off in Rust too.
   **Then as fast as Blood can be** (owner, 2026-12-28: use faster code and libraries where there are any, remove what is not
   needed, no holding back). The like-for-like version above is the starting point, not the goal. Do not translate the
   Rust line by line: design for the goal. Measure where the time goes first, then take the largest part, one change at a
   time, each with its gain recorded; keep what gains, drop what does not. Candidates, none proven:
   - draw through Vulkan directly in place of wgpu-native (also far smaller to ship); WGSL then has to be turned into
     SPIR-V at build time;
   - redraw only the part of the picture that changed; keep still things as a finished picture;
   - flat arrays the card reads directly, no memory allocation per frame, SIMD, Blood's own `ui` drawing code where better;
   - leave out layers, options and libraries the interface does not use.
   The picture must stay the same to the eye and text readable. Report three columns: Rust now, Blood like for like,
   Blood at its best; and mark each gain as from the language, the library or the design (the last would help Rust too).
6. **Report:** what carried over untouched, what had to be rewritten, what broke in Blood (report nothing upstream; that is
   the owner's call), what the hosting of apps would need, and a plain verdict: go on, wait, or stop.

Use `blood`'s own skill and guide (`docs/guide`, `skills/blood`) as reference, not as orders. Safety as in `BRIEF.md`.
