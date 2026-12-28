# Hands and input devices

Research for [issue 24](https://github.com/bmaltais/omaplane/issues/24), feeding [issue 23](https://github.com/bmaltais/omaplane/issues/23). Written 2026-12-28. Findings and what they suggest; no decisions.

**Marks:** **M** measured, **P** practice (what tools, vendors or standards do), **J** my judgement. Numbers like [3] point to the source list, which says whether each was read or only seen as a search summary.

## Answer in short

- With one hand on each device, the usual split is sound: the other hand holds a mode or steers the view, the mouse hand does the fine work (M for two hands in general [1][2][3]; J for this design).
- Holding a key is a good way to hand the mouse to the plane: held modes cause fewer mode errors than switched ones (M [4]).
- Holding the mouse button and moving is the weakest mouse action: slower, about three times the errors of pointing (M [5]), and possibly more wrist load (M, borderline [6]). Every drag should have another way.
- **Left Alt holds up for a right-handed mouse with letter keys. It does not work for arrows in that posture, clashes with some apps, and fails a left-hand mouse.** No study measured a thumb holding Alt.
- A left-hand mouse needs its own set; no right-side key is as good a holder.

## Tables per set-up

### Mouse in right hand, left hand on keyboard

| Need | Use | Mark |
|---|---|---|
| Frequent | Wheel, left click; letter keys near the resting left hand | P, J |
| Precise | Mouse pointing, no button held | M [5] |
| Held | One key under the left thumb (Alt) or little finger (Shift, Ctrl); one at a time | P, J |
| Rare | Named commands, find by name, on-screen menu or dock | P |
| Avoid | Long drags [5][6]; two held keys plus a button; keys on the right half (arrows, Enter, IJKL) as part of the frequent set | M, J |

### Mouse in left hand, right hand on keyboard

| Need | Use | Mark |
|---|---|---|
| Frequent | Wheel, click; keys near the right home row (IJKL) or the arrows | J |
| Precise | Mouse pointing | M [5] |
| Held | A right-side modifier or a mouse button (see "Left hand on the mouse") | J |
| Rare | As above | P |
| Avoid | Anything that needs left Alt or left-half letters | J |

### Both hands on the keyboard

| Need | Use | Mark |
|---|---|---|
| Frequent | Modifier with one hand, letter or arrow with the other | P |
| Precise | Steps with a fixed size (move, zoom levels, jump to place); free positioning is poor on keys | J |
| Held | A held arrow for continuous motion, with a step alternative | J |
| Rare | Type a name | P |
| Avoid | Chords of three or more keys [7]; same-hand stretches; holds with no tap alternative [8] | P, J |

### Mouse alone

| Need | Use | Mark |
|---|---|---|
| Frequent | Wheel over ground, click on dock or ground | P |
| Precise | Point and click | M [5] |
| Held | Middle or side button, only if the app loses nothing important | J |
| Rare | Context or radial menu [9] | M (weak) |
| Avoid | Actions that exist only as a drag [10]; double click as the only route | P |

### Touchpad

| Need | Use | Mark |
|---|---|---|
| Frequent | Two-finger scroll and pinch over ground; tap | P |
| Precise | Pointing, generally a weaker pointer than a mouse [11] | P (old) |
| Held | Left Alt with a finger on the pad: libinput keeps the pad on while Alt is down [12] | P |
| Rare | Multi-finger swipes (the desktop may claim them) | J |
| Avoid | Press-and-drag over long distances; offer drag lock or a key [12] | J |

### Touch screen

| Need | Use | Mark |
|---|---|---|
| Frequent | Tap, one-finger pan on ground, pinch to zoom | P |
| Precise | Zoom in first, then tap; targets about 9 mm or more [13] | M (phone thumb, summary) |
| Held | A second finger or an on-screen toggle | J |
| Rare | Large dock or menu buttons near the bottom edge | J |
| Avoid | Hover; tiny targets; results drawn under the hand [14]; long work with a raised arm [15][16] | M, P |

### VR controllers and hands

| Need | Use | Mark |
|---|---|---|
| Frequent | Arms low and close to the body [16] | P |
| Precise | Ray or thumbstick steps; not bare mid-air pointing for long | J |
| Held | Controller grip or trigger, with a toggle option [8] | P, J |
| Avoid | Hands above heart level, long reaches, timed actions [16]; large tilts or motion the user did not start | P, J |

## Test of the current choice: hold left Alt, then drag or wheel

The choice (issue 2): without the key the mouse belongs to the app over an app; with it, drag slides and wheel zooms. Over bare ground no key is needed. Keyboard actions use left Alt with letters and arrows.

**For**

- A mode you keep by muscle effort is noticed. In two experiments a held foot pedal gave fewer mode errors than a keyboard toggle or a latching pedal (M [4]). It was a foot and text editing, so applying it to a thumb is J.
- A button held by the non-dominant hand was the fastest of five mode-switching methods (M, pen input [17]).
- The thumb moves more independently than the middle and ring fingers (M [18]), so with the thumb on Alt the other fingers can still press letters (J).
- It fits Guiard's model: one hand sets the frame, the other works inside it (model [1]; fit is J).
- On Linux touchpads, Alt does not trigger disable-while-typing (P, vendor doc [12]).
- No key is needed over ground, so much navigation needs no hold (J).

**Against**

- **Arrows.** Left Alt plus the arrow cluster cannot be done by the left hand. With the mouse in the right hand, arrows mean letting go of the mouse (J, from the layout). Letters are needed for the one-hand posture; arrows suit both-hands use.
- **Thumb folded under.** On a standard staggered keyboard, a thumb on left Alt sits under the palm. Z and X are likely cramped; S D F W E R comfortable (J; unmeasured). Split and thumb-key keyboards differ.
- **App clashes.** Blender's "emulate 3 button mouse" uses Alt + left drag, and the manual lists functions that already compete for it (P [19]). Blender's default keymap also uses Alt + wheel to step frames (P [20]). Both would be lost while the plane takes Alt. Blender itself offers Super as the other modifier [19], but Hyprland already uses Super here.
- **Alt tapped alone** opens menus or access-key hints in many toolkits (P; Microsoft's guidance [21], Linux apps not checked). If the app sees Alt press and release after a plane action, a menu may flash. Worth testing in the prototype.
- **Two holds at once.** Alt + drag is a thumb hold plus a button hold while moving. Dragging alone raised carpal tunnel pressure to 33 mmHg against 28 for pointing (p = 0.06) and both were above a resting hand (M, 14 people [6]). The added cost of the thumb is unknown.
- **Access.** Guidance asks for ways without long holds or dragging (P [8][10]). Sticky keys [22] may not cover the plane's mouse actions, so a lock or click route would help. A lock gives up some mode-error benefit [4], so it needs a clear sign on screen (J).

**Other holders, not tested by anyone I found:** a thumb side button on the mouse (frees the keyboard hand, but puts two holds on one hand, and many mice lack it); Caps Lock or Space (Space is a typing key; its use as a pan hold in drawing tools works because those tools know whether text has focus) (J).

## Left hand on the mouse

About 10.6% of people are left-handed (M [23]); how many mouse with the left hand I did not find. Left-handers who learned the mouse on the right are served by the right-handed set [24]. Some right-handers also mouse on the left: with a full-size keyboard it reduced shoulder and wrist angles, but after a month was still slower (M, 27 people, not all converted [25]).

With the mouse on the left, left Alt is under the wrong hand. Right-side candidates:

| Key or button | Problem | Mark |
|---|---|---|
| Right Alt | Hyprland takes it here; on many layouts it is AltGr, needed for typing | P |
| Right Super | Taken by the desktop | P |
| Right Ctrl | Little-finger or palm-edge reach; some new laptops replace it with the Copilot key [26] | P, J |
| Right Shift | Large, but many apps use Shift + drag and Shift + wheel | J |
| Mouse side button | Many shaped mice are right-handed only | J |

So a left-handed set would need: a configurable holder (probably right Ctrl or right Shift, or a mouse button), mirrored letters under the right hand, arrows kept, left and right mouse buttons swapped by the system, and all on-screen hints showing the chosen keys (J). Test it on a real laptop keyboard.

## Evidence

### Two hands

- Guiard: most skilled manual work gives the hands different roles, joined like a chain, the right hand moving relative to what the left provides (theory [1]).
- Two hands are not automatically better. In a draw-and-pick-colour task, a method where the left hand placed a see-through tool and the right hand clicked through it took 2.43 s against 2.89 s one-handed; two independent cursors took 2.96 s with more sequence errors (M, 12 right-handers [2]).
- In 3D, the non-dominant hand driving the camera made target selection 20% faster, and people preferred it; a docking task improved only with practice (M, right-handers, a second continuous device, not a held key [3]).

### The mouse hand

- Mouse pointing 4.5 bits/s with 3.5% errors; dragging 4.0 bits/s with 10.8% (M, 12 people, 1991 [5]).
- The non-preferred hand was about 17% slower overall, about 27% with a mouse, with similar error rates (M, 1993, little practice [27]). With experience the gap in one study was about 180 ms (M [24]).
- Fingers are not always finer than the wrist: index finger about 3.0 bits/s, wrist and forearm 4.1, thumb and index together 4.5 (M [28]).
- Mouse-heavy tasks kept shoulder and wrist more constrained than typing (M, 30 people [29]). The authors of [6] advise less prolonged dragging and changing tasks.
- A wheel beat an isometric stick for short scrolls and lost on long ones; acceleration helped the wheel (M, summary [30]). Suggests wheel zoom suits small steps, and long travel wants a jump (J).
- Middle and side buttons: I found no measurement of speed, accuracy or strain.

### The keyboard hand

- Thumb, index and little finger move most independently; middle and ring least; the dominant hand was no better (M, 10 right-handers [18]). Independence is not strength or comfort.
- People often do not move from menus to shortcuts, even when shortcuts are faster (M, summary [31]). Chorded multi-modifier shortcuts are described as uncomfortable and error-prone (summary [7]). So show the keys where the action is (J).
- Layouts: binding by letter moves the shape of the set on AZERTY or Dvorak. Hyprland by default binds by the symbol of the first layout [32] and also allows key codes [33]. For a set chosen by hand position, physical key codes keep the shape; labels must then show the local letter (J).

### Menus, touch, air

- Radial "marking menus": marks were 3.5 times faster than using the menu, in a field study of only two users (M, weak, summary [9]).
- Hand, pen and forearm can cover up to 47% of a 12-inch screen (M [14]).
- Raised-arm input tires ("gorilla arm"); models exist to estimate it (M, [15]).
- Target floors: 24 CSS px on the web (P [10]), 44 pt at Apple (P [34]), 15 mm phone and 24 mm tablet for touch games (P [8]).
- Touch Bar: Apple stopped selling it in 2023 and I found no controlled study (summary [35]). Little reason to design for it (J).

### What good tools do

- CAD: middle button to pan or orbit, plus Shift or Ctrl held by the other hand, wheel to zoom; presets to imitate rival programs (P [36]).
- Blender: offers substitutes for the middle button and numpad, because hardware differs (P [19]).
- Games: remapping, toggles instead of holds (P [8]).
- Mixing desks were not researched. I found no evidence that any of these layouts was tested against another.

## Weak or missing evidence

- No measurement of one-hand key reach while the other hand mouses, or of a thumb holding Alt. Every "comfortable key" claim here is judgement. A short trial with the prototype would be worth more than more reading.
- Key sources are old (1987 to 2004), small, mostly right-handed.
- ISO 9241-410 and -411 (input device design and test) are paid; not read, so nothing here rests on them.
- Nothing found on VR controllers for long desktop work.
- One-handed and limited-hand use: guidance only, no user data.

## Sources

"Read" = I read the page or paper (perhaps through a tool that condenses it). "Abstract" = only the abstract. "Summary" = only a search summary.

1. Guiard 1987, [Asymmetric division of labor](https://doi.org/10.1080/00222895.1987.10735426). Abstract.
2. Kabbash, Buxton, Sellen 1994, [Two-handed input in a compound task](https://www.billbuxton.com/2hCHI94.html). Read.
3. Balakrishnan, Kurtenbach 1999, [Bimanual camera control](https://www.dgp.toronto.edu/~ravin/papers/chi99_2hands.pdf). Read in part.
4. Sellen, Kurtenbach, Buxton 1992, [Preventing mode errors](https://billbuxton.com/ModeErrors.html). Read.
5. MacKenzie, Sellen, Buxton 1991, [Pointing and dragging](https://billbuxton.com/fitts91.html). Read.
6. Keir, Bach, Rempel 1999, [Mouse and carpal tunnel pressure](https://doi.org/10.1080/001401399184992). Abstract.
7. Zheng, Vogel 2016, [Finger-aware shortcuts](https://doi.org/10.1145/2858036.2858355). Summary.
8. [Xbox Accessibility Guideline 107](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/107). Read (archived copy).
9. Kurtenbach, Buxton 1994, [Marking menus](https://billbuxton.com/MMUserLearn.html). Summary.
10. WCAG 2.2: [Dragging movements](https://www.w3.org/WAI/WCAG22/Understanding/dragging-movements.html) (read), [Target size](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html) (summary).
11. MacKenzie, Oniszczak 1998, [Touchpad selection](https://www.yorku.ca/mack/CHI98.html). Read in part: its "Touchpads vs. Mice" section takes the mouse to be the better pointer and asks why.
12. libinput: [disable-while-typing](https://wayland.freedesktop.org/libinput/doc/latest/palm-detection.html), [tap and drag lock](https://wayland.freedesktop.org/libinput/doc/latest/tapping.html). Read.
13. Parhi, Karlson, Bederson 2006, [Thumb target size](https://www.microsoft.com/en-us/research/?p=155150). Summary.
14. Vogel and others 2009, [Hand occlusion with pen input](https://www.dgp.toronto.edu/~ravin/papers/chi2009_occlusion.pdf). Abstract.
15. Jang and others 2017, [Arm fatigue in mid-air](https://doi.org/10.1145/3025453.3025523). Abstract.
16. Meta, [Hands best practices](https://developers.meta.com/horizon/design/hands-best-practices/). Read.
17. Li and others 2005, [Mode switching with pens](https://www.microsoft.com/en-us/research/publication/experimental-analysis-mode-switching-techniques-pen-based-user-interfaces/). Abstract.
18. Häger-Ross, Schieber 2000, [Finger independence](https://doi.org/10.1523/jneurosci.20-22-08542.2000). Abstract.
19. Blender manual source, [Input preferences](https://projects.blender.org/blender/blender-manual/src/branch/main/manual/editors/preferences/input.rst). Read.
20. Blender [default keymap source](https://github.com/blender/blender/blob/main/scripts/presets/keyconfig/keymap_data/blender_default.py) (`screen.frame_offset`). Read.
21. Microsoft, [Access keys](https://learn.microsoft.com/nb-no/windows/apps/develop/input/access-keys). Summary.
22. GNOME help, [Sticky keys](https://sources.debian.org/src/gnome-user-docs/49.1-1/gnome-help/C/a11y-stickykeys.page). Summary.
23. Papadatou-Pastou and others 2020, [Handedness meta-analysis](https://research-repository.st-andrews.ac.uk/handle/10023/19889). Summary.
24. Peters, Ivanoff 1999, [Mouse performance asymmetries](https://doi.org/10.1080/00222899909601894). Abstract.
25. Delisle and others 2004, [Left versus right mouse](https://doi.org/10.1016/j.apergo.2003.10.001). Abstract.
26. Microsoft, [Copilot key updates](https://support.microsoft.com/en-us/accessibility/windows/copilot/understand-updates-to-the-copilot-key-on-windows-devices). Read.
27. Kabbash, MacKenzie, Buxton 1993, [Preferred and non-preferred hands](https://billbuxton.com/LHfitts.html). Read.
28. Balakrishnan, MacKenzie 1997, [Fingers, wrist, forearm](https://www.dgp.toronto.edu/~ravin/papers/chi97_limb_study.pdf). Read in part.
29. Dennerlein, Johnson 2006, [Computer tasks and risk factors](https://doi.org/10.1080/00140130500321845). Abstract.
30. Hinckley and others 2002, [Scrolling techniques](https://www.microsoft.com/en-us/research/publication/quantitative-analysis-of-scrolling-techniques/). Summary.
31. Lane and others 2005, [Hidden costs of GUIs](https://dblp.uni-trier.de/rec/journals/ijhci/LaneNPS05.html). Summary.
32. Hyprland wiki, [Keyboard layouts](https://wiki.hypr.land/configuring/core/binds/keyboard-layouts/). Read.
33. Hyprland wiki, [Binds, version 0.54](https://wiki.hypr.land/0.54.0/configuring/Binds/). Summary.
34. Apple, [Design tips](https://developer.apple.com/design/tips). Summary.
35. MacRumors, [Touch Bar discontinued](https://www.macrumors.com/2023/10/31/touch-bar-discontinued/). Summary.
36. Autodesk, [Fusion navigation preferences](https://www.autodesk.com/products/fusion-360/blog/understanding-navigation-and-preferences-in-autodesk-fusion/). Summary.
