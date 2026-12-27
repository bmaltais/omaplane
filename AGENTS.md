# omaplane

Planning stage: decisions, not code. Issues live on GitHub (`gh`, repo `bmaltais/omaplane`).

## Wayfinding operations
- Map: the open issue labelled `wayfinder:map`. Tickets are its sub-issues, labelled `wayfinder:research|prototype|grilling|task`.
- Tickets: `gh api repos/bmaltais/omaplane/issues/<map>/sub_issues`
- Blockers: `gh api repos/bmaltais/omaplane/issues/<n>/dependencies/blocked_by`. A ticket is on the frontier when it is open, unassigned and every blocker is closed.
- Claim: `gh issue edit <n> --add-assignee @me` before any work.
- Resolve: comment the answer, close the issue, add one line to the map's "Decisions so far".
- Research findings live on `research/<name>` branches: pushed, never merged, no PR.

Use the words in `GLOSSARY.md`.
