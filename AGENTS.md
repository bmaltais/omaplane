# omaplane

A plan (the map below) and a working prototype in daily use by the owner. Issues live on GitHub (`gh`, repo `bmaltais/omaplane`).

## Code
- `desk` (the program), `space` (the objects on the plane, their places, groups, undo and the plane's file: a package of its own that uses `thing` and the engine's plain geometry, and nothing of `desk`), `engine` (the drawing: a package of its own that uses `thing` and nothing else of ours), `outside` (all that speaks to the compositor we run in; uses nothing of ours), `bus` (the session's bus: its wire, the players' client's talk and the host of other programs' signs; uses nothing of ours), `host`, `launch`, `apps/console` (the mixer, an app of its own), `apps/cube` (the glowing cube, an app of its own), `apps/weather` (the weather, an app of its own), `thing` (what such an app and the desk say to each other) and `reel` (a short film made with the engine alone): pure Blood; no C or Rust of ours. `looks` holds the set and material files. Read a folder's README.md and NOTES.md before changing it.
- The desk is being split into blocks, one package each; `engine`, `outside`, `space` and `bus` are apart. `desk/tools/blocks.txt` says which block each file of `desk/src` is in and who may use whom; a new file gets its line there. `desk/tools/blocks.sh` (a few seconds) fails when more uses cross a border than `blocks-kept.txt` has.
- `main` is what was released: its README is the public page and `install.sh` is run from it. Work goes to `dev`: branch off `origin/dev`, open the PR with `--base dev`, merge once the checks a change touches pass. README on `dev` tells of the next release. An urgent fix goes to `main` and is then merged into `dev`.
- Test little. A rule on plain data (places, order, sizes, undo, search, menus, camera, settings) is a unit test in Blood, `verify.property` when it must hold after any run of moves; a window script only for drawing, real apps, outside input, processes or card memory. Run only the `tools/PART.sh` a change touches, once, on the final code. `tools/check.sh` is for a wide change before a release.
- Windows in tests only through `desk/tools/headless.sh`, never on the real screen.
- A release, on the owner's go: a PR from `dev` to `main`, then a tag `vX.Y.Z` on `main` (README, "Making a release"). The repo is public: nothing private in code, issues or pictures.
- After a merge that the owner should have: `desk/tools/publish.sh` puts it where `start.sh` on their computers finds it.

## Wayfinding operations
- Map: the open issue labelled `wayfinder:map`. Tickets are its sub-issues, labelled `wayfinder:research|prototype|grilling|task`.
- Tickets: `gh api repos/bmaltais/omaplane/issues/<map>/sub_issues`
- Blockers: `gh api repos/bmaltais/omaplane/issues/<n>/dependencies/blocked_by`. A ticket is on the frontier when it is open, unassigned and every blocker is closed.
- Claim: `gh issue edit <n> --add-assignee @me` before any work.
- Resolve: comment the answer, close the issue, add one line to the map's "Decisions so far".
- Research findings live on `research/<name>` branches: pushed, never merged, no PR.

Use the words in `GLOSSARY.md`.
