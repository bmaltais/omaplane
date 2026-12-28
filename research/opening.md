# Ways of opening a group of controls

Research for [issue 22](https://github.com/bmaltais/omaplane/issues/22), 2026-12-28. Feeds #21 (settings app) and #16 (connections).

Sources: **read** means the page or paper was opened; **summary** means only a search engine's summary of the linked page was seen, so check it before relying on it. **Judgement** marks my own reasoning. Nothing was prototyped.

## The finding that changes the first guess

A hatch that "stays leaning" cannot also uncover what is under it, when seen from above (judgement, plain geometry). A lid of depth H leaning at angle θ still covers H × cos θ of the floor: 94% at 20 degrees (our default lean), 71% at 45, 50% at 60. Perspective makes it a little worse, since the raised edge is nearer the camera. To clear the inside, the lid must stand upright (then its controls cannot be seen) or fall back past upright (then it needs as much room as a drawer, and shows its underside).

So on a top-down plane, anything that uncovers must move **sideways**, **swap in the same place**, or move **the camera**. Depth buys no room. The plane does have one spare place: the air, since apps may float over each other (#10).

## Serious candidates

### 1. Spill (mixing consoles)

On Yamaha CL consoles, "DCA Roll-out" puts all the channels of a group onto a bank of faders; pressing the group's select key again exits ([CL5 manual page](https://manualslib.com/manual/1277274/Yamaha-Cl5.html?page=71), read). Allen & Heath SQ calls it spill and swaps the fader strips for the group's members ([support article](https://support.allen-heath.com/hc/en-gb/articles/4402945922833-SQ-Working-with-DCA-and-Mute-Groups), summary).

- **Movement (in 3D, judgement):** the sibling controls sink; the group's parts rise into their places. The group's face stays put, marked as open.
- **Visible:** the face and the app's outline. The siblings whose places are borrowed are hidden. Neighbouring apps untouched.
- **Room:** none. If there are more members than places, it needs paging (on the CL the extra channels are simply out of reach, per the same manuals, summary).
- **Nests:** yes, as a stack with a path of names. Consoles stop at one level (judgement; no source found either way).
- **From above:** completely. **Back:** the same key, or Esc.
- **Draw:** easy.

### 2. Unfold in place (track stacks, instrument racks)

Logic's Track Stacks open with a disclosure triangle to show the subtracks under one main strip ([Apple guide](https://support.apple.com/en-asia/guide/logicpro/lgcp9bc4b63d/10.6/mac), summary). Ableton Racks show or hide their devices beside the macro knobs, can be nested, and keep the hierarchy clear by detaching the end bracket round the contents ([Live manual](https://www.ableton.com/en/live-manual/12/instrument-drum-and-effect-racks/), read). Reason's Combinator has a button that shows its devices under its front panel ([manual](https://docs.reasonstudios.com/reason12/the-combinator), read).

- **Movement:** the parts slide out from beside the face; later siblings shift along; end brackets enclose the parts. Physical cousins: gatefold pages, extending tables.
- **Visible:** face, parts and siblings all at once. Neighbouring apps do not move; if the app cannot grow without hitting one, it has to float.
- **Room:** grows with the number of parts, and with every open level.
- **Nests:** yes, brackets inside brackets; width runs out first.
- **From above:** completely. **Back:** press the face or a bracket.
- **Draw:** easy.

### 3. Cantilever tray (tackle and sewing boxes)

Lifting the lid swings the trays up and back on parallel links, so they **stay level** while they move and when open ([patent US 2124071](https://patents.google.com/patent/US2124071), read).

- **Movement:** the face rises and travels sideways; one or more trays follow it up, ending as a staircase of level trays beside each other, over an open well.
- **Visible:** everything, only if each tray clears the one below; real boxes stack them partly over each other, so ours must spread further. The open set floats and may cover neighbours.
- **Room:** the area of all trays side by side, but in the air, so nothing on the plane moves.
- **Nests:** tiers give two or three levels. Deeper is unclear.
- **From above:** yes; level trays at different heights are told apart by shadow. **Back:** press the face; the trays fold down.
- **Draw:** easy.
- **Judgement:** this keeps what was liked about the hatch (the face swings up and stays in reach) without any lean, and obeys the rules on long text and leaning surfaces. It does need floating to apply to a part of an app, which #10 decided only for apps. It also works for a group that sits on a leaning surface, where a hatch would break "no lean on a lean" (#6).

### 4. Drawer (card catalogues, tool chests, secretary desks)

- **Movement:** a level tray slides out from under one edge of the face.
- **Visible:** face and contents together; whatever the drawer slides over is hidden.
- **Room:** the drawer's full size, from free space or floating above neighbours.
- **Nests:** poorly. A drawer out of a drawer wanders across the plane (judgement).
- **From above:** yes. **Back:** push it shut. **Draw:** easy.
- **Sources:** no usability study of drawer or lid containers found. A [patent](https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/6121971) describes clickable drawers for task groups (summary); it proves nothing about use.

### 5. Going in (node editors, zooming interfaces)

Blender enters a node group and shows the path as breadcrumbs at the top left ([manual](https://docs.blender.org/manual/en/4.4/interface/controls/nodes/groups.html), summary). ComfyUI subgraphs open by double-click, can be nested, show a navigation bar for the levels and leave with Esc; chosen widgets can be edited on the outer node without going in ([docs](https://docs.comfy.org/interface/features/subgraph), read).

- **Movement:** the face opens and the camera travels down to the inside, built smaller within the group's footprint.
- **Visible:** only the inside, and a rim of the parent. Face and siblings leave the screen.
- **Room:** none. **Nests:** to any depth, the same at each level.
- **From above:** yes, at rest. **Back:** Esc, breadcrumb, or zoom out.
- **Draw:** moderate (camera, scale, sharp text at each level).

### 6. Turn in place (rotating dashboard, flipping rack)

Bentley's Rotating Display is a three-sided unit in the dashboard that turns to show a screen, three gauges or plain veneer ([Bentley release](https://www.bentleymedia.com/en/newsitem/1536), summary). Reason flips the whole rack to its back panels and cables with the Tab key ([menu reference](https://docs.propellerheads.se/reason9/MenuAndDialogReference.54.5.html), summary).

- **Movement:** the face turns about a middle axis; another side arrives in the same place.
- **Visible:** neighbours untouched; the face is gone, so its controls must be repeated on the new side.
- **Room:** none, but the inside must fit the footprint.
- **Nests:** badly; one cannot tell which of two or three sides of which level one is on.
- **From above:** yes, once settled. **Back:** turn again. **Draw:** easy.
- **Suits:** a fixed second view, above all connections (#16), more than "open the group".

## Other ideas looked at

| Idea | Verdict and why |
|---|---|
| Hatch, leaning | Rejected: hides most of the inside (above). |
| Tambour (roll-top desk) | Slats glued to canvas run in side rails ([patent US 7475954](https://patents.google.com/patent/US7475954), summary). Uncovers only its own footprint; needs a slat curve. A nice movement for a lid, not a new way of nesting. |
| Iris | Overlapping blades turned by a ring ([patent US 993431](https://patents.google.com/patent/US993431), summary). Round opening, many moving parts, face vanishes. Rejected. |
| Glass window, cutaway, magic lens | See inside without opening. [Toolglass and Magic Lenses](https://www.billbuxton.com/tgml93.html) reveal hidden information through a movable see-through sheet (summary). Not a way to operate the parts, but **worth trying on the closed face**: a small window that shows something inside was changed, or peeks at it. |
| Exploded view | Software can separate a model's parts to expose chosen ones ([Li et al. 2008](https://grail.cs.washington.edu/projects/exview3D/exview3D-SIG08.pdf), summary). Upward separation is invisible to us; sideways it is just "unfold". |
| Volvelle, carousel, lazy Susan | A turning disc showing part of its content at a time ([history](https://drc.usask.ca/projects/archbook/volvelles.php), summary). Hides most parts and tilts text round a circle. Rejected for groups; might suit one long list of choices. |
| Nesting dolls | The parent disappears: going in, without the context. Rejected. |
| Puzzle box, secret panel | Hidden on purpose; the opposite of what we need. Rejected. |
| Flower, seed pod, radial petals | Grows in every direction, collides with siblings, rotates labels. Rejected. |
| Rolodex, flip cards, split-flap | One card at a time; flipping is slow to search. Rejected. |
| Guarded switch, breaker door | Protects one control or a small set; useful for dangerous settings, not for nesting. |
| Modular synth, flight deck, CommandMaps | **No opening at all**: everything exposed in fixed places. Not a candidate, but the one to beat. |

## What the studies say

- **Depth costs.** A web-menu experiment (menus of 2, 3 and 4 levels) found that less depth improved speed and search efficiency, and that menus expanding in place did *worse* than page-by-page menus in the deeper hierarchies ([Zaphiris, Shneiderman and Norman 2002](https://www.cs.umd.edu/users/ben/papers/Zaphiris2002Expandable.pdf), read). These were long text lists, not control panels, so it is a warning for candidate 2, not a verdict.
- **Two levels is common advice.** Nielsen Norman Group says designs beyond two levels "typically have low usability because users often get lost", and that everything used often must be up front ([article](https://www.nngroup.com/articles/progressive-disclosure/), read). It is practitioner advice that cites no study for the number.
- **Flat and stable pays off for practised users.** CommandMaps show all commands in fixed places; novices were no slower, experienced users were faster than with menus or the Ribbon ([Scarr et al. 2012](https://hci.cs.umanitoba.ca/publications/details/improving-command-selection-with-commandmaps), summary; paper not read).
- **Going in hurts comparison.** Zooming gave much higher error rates than several windows when comparing patterns ([Plumlee and Ware 2006](https://vislab-ccom.unh.edu/pdfs/PlumleeWareZoom.pdf), read abstract). For us: matching two channels in different groups by zooming in and out would be poor (judgement).
- **Overviews are liked, not always faster.** 80% preferred a zooming map with an overview; they were faster without it on one of two maps, where zoom levels themselves gave cues ([Hornbæk, Bederson and Plaisant 2002](https://courses.ischool.berkeley.edu/i247/s04/resources/p362-hornbaek.pdf), read abstract).
- **Animation helps orientation, not clearly speed.** It helped people rebuild a layout with no time penalty ([Bederson and Boltman](https://www.cs.umd.edu/projects/hcil/jazz/learn/papers/CS-TR-3964.pdf), read abstract). A review found no evidence that animation improves task time ([Cockburn, Karlson and Bederson](https://www.microsoft.com/en-us/research/wp-content/uploads/2008/01/cockburn-ComputingSurveys09.pdf), read in part), and [Tversky et al. 2002](https://faculty.washington.edu/aragon/classes/hcde411/w13/readings/Tversky_AnimationFacilitate_IJHCS02.pdf) warn that animations are often too complex or fast, but may help real-time reorientation (read abstract).

I found **no study comparing physical metaphors** (drawer, lid, zoom, spill) for nested controls, and no measured user reaction to node groups or to flipping racks.

## Rules every form needs (judgement)

- The closed face shows that something inside was changed.
- One way back everywhere: Esc closes one level; a path of names shows where you are.
- A control that is both on the face and inside: ComfyUI shows a copy on the outer node; Ableton shows the inner parameter as disabled once a macro drives it (both read). For a face that only *exposes* a control, show both, live and linked.
- Search opens whatever is closed and goes to the control.
- Treat depth as free in the description of an app, but design the settings so that daily controls are at most two steps down.

## Comparison

| Way | Face stays | Siblings stay | Extra room | Nesting | Compare across groups | Reads from above | Draw | Fits the rules |
|---|---|---|---|---|---|---|---|---|
| Spill | yes | borrowed places hidden | none | stack | no | full | easy | yes |
| Unfold in place | yes | yes, shifted | grows | yes, width-limited | yes | full | easy | yes; floats if blocked |
| Cantilever tray | yes, moved | covered by the float | in the air | 2 to 3 tiers | two sets open | full | easy | yes; needs floating groups |
| Drawer | yes | some covered | drawer size | poor | partly | full | easy | yes |
| Going in | no | no | none | any depth | poor | full | moderate | yes |
| Turn in place | no | yes | none | poor | no | full | easy | yes |
| Hatch, leaning | yes | yes | none | poor | no | inside mostly covered | easy | no lean on a lean |

## Shortlist to prototype on one mixer strip

Give the strip a face (volume dial, mute, meter) and two levels inside: tone and sends, and one send's own settings.

1. **Unfold in place.** Why: everything stays visible, mixers and racks already work this way, and it is the cheapest to build. Biggest risk: width; two open levels push the strip into its neighbours, and the menu study warns about deep expansion. Suits: ordered chains and short lists of parts (a channel's processing).
2. **Spill.** Why: no room at all, controls land where the hand already is, proven on consoles. Biggest risk: mistaking a spilled control for the one that was there; the open state must be unmistakable. Suits: groups whose members look alike (a drum group's channels, per-role settings).
3. **Cantilever tray.** Why: the best use of 3D here; level trays, no neighbours moved, the owner's "opening a thing" kept. Biggest risk: a float that hides the very strips one is balancing against, plus a long movement if it is slow. Suits: a mixed handful of controls opened briefly (a plug-in's detail).
4. **Going in.** Why: the only one with unlimited depth, and the camera and per-thing scale already exist (#10). Biggest risk: losing the other strips while adjusting one, which is what mixing needs. Suits: deep, self-contained things (settings categories, a whole instrument).

Compare all four with a **flat strip that shows everything**. If none beats it for daily use, the flat one wins.

**Kept for another job:** turn in place, for connections (#16). Drawer only if the tray feels too elaborate; it is the plainer version of the same idea. A glass window on the closed face is worth a side trial.

**Rejected:** the leaning hatch (covers the inside); iris and tambour (only the footprint, more drawing work); pop-up books, telescopes and upward exploded views (height is invisible); nesting dolls (loses the parent); petals, carousel, card file (hide or scatter the parts); puzzle box (hides on purpose).
