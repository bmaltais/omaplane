# Prior art: 3D desktops, canvas window managers, zoomable interfaces

Research for [issue 4](https://github.com/bmaltais/omaplane/issues/4). Checked 2026-12-27.

## Summary

No controlled study found here shows that 3D layout beats flat 2D for finding things. People often like 3D more; one study found performance got worse as depth gained freedom. Perspective in a still view made no difference to memory. Zooming works, but users get lost in empty space, make more errors comparing things than with side-by-side windows, and benefit from short animations and extra cues. The daily-usable systems today (niri, PaperWM) are flat, keyboard-friendly and never move or resize what you are working on. The older 3D desktops mostly ended or stalled; I found no maker's account of why, so causes are largely unknown. For omaplane: keep work flat at exactly 100%, use tilt only while moving, provide instant jumps and a way home, keep places stable, and test layers against one plane rather than assume.

Markers: **Source** = what the link says. **Inference** = my reading, not proven.

## 1. 3D desktops

### Project Looking Glass (Sun)
- Source: began as a spare-time project by Hideya Kawahara ([Linux Magazine](https://www.linux-magazine.com/Issues/2007/79/Looking-Glass), [eWeek](https://www.eweek.com/servers/looking-glass-is-closer-to-reality/)); Java 3D, running ordinary X11 windows in 3D; 1.0 released ([OSNews](https://www.osnews.com/story/16781/Project_Looking_Glass_1_0_Released)).
- Status: inactive since late 2006, last release 1.0.1 (January 2007) ([Wikipedia](https://en.wikipedia.org/wiki/Project_Looking_Glass), secondary). Wikipedia blames Sun's finances; no maker's statement found.
- Inference: the cause is unproven. Nothing found shows users rejected it, or that they wanted it.

### Task Gallery (Microsoft Research, 2000): the closest study to omaplane
[Paper](https://www.microsoft.com/en-us/research/wp-content/uploads/2000/01/taskgallery-submitted.pdf), [page](https://www.microsoft.com/en-us/research/?p=145458). Tasks hang in a 3D gallery; it hosts unmodified Windows apps.
- Source: work happens in a close-up "stage" view; you back away to see other tasks; switching is a 1-second camera animation.
- Source: they avoided users getting lost by keeping the space simple (a linear hallway); users in their studies did not become disoriented.
- Source: selected windows move closer "for greater legibility"; two participants said tasks on the floor and ceiling were harder to read in the last version.
- Source: a three-step animation for creating a task, added after testing, greatly improved it.
- Source: restoring hosted apps' state after restart was an unsolved problem.
- Limits: small studies by the makers, 1024x768, not compared with a normal desktop.

### BumpTop (2006 to 2010)
- Source: a physics desktop of piles. The [CHI 2006 paper](https://www.dgp.toronto.edu/papers/aagarawala_CHI2006.pdf) evaluated it with 6 people: learnable and liked, but some gestures misfired, smooth transitions could hide that an action had happened, they sometimes turned physics off, and piles do not scale to many items. No comparison with a normal desktop.
- Source: Google bought it in 2010 and it stopped being sold ([Engadget](https://www.engadget.com/2010/05/02/bumptop-acquired-by-google/)); source released, unmaintained ([repo](https://github.com/bumptop/BumpTop)).
- Inference: it ended by acquisition, which says nothing either way about whether the design would have lasted. It organised files, not running apps.

### Compiz (cube, wobbly windows)
- Source: Compiz and the fork Beryl merged back in 2007; GNOME 3 (2011) used its own compositor, so Compiz could not run with GNOME Shell; Ubuntu's Unity was a Compiz plugin until Ubuntu moved on after 16.04 ([Wikipedia](https://en.wikipedia.org/wiki/Compiz), secondary). A 2009 [LWN article](https://lwn.net/Articles/313710/) reports on the project's state.
- Status: still maintained at low volume. The 0.8 series had its last core commit in August 2025 ([compiz-core](https://gitlab.com/compiz/compiz-core)) and its last plugin commit in October 2026 ([plugins](https://gitlab.com/compiz/compiz-plugins-main)). The 0.9 series was not checked.
- Inference: it lost its place mainly because the big desktops stopped hosting it. "People tired of the effects" is a popular explanation with no evidence found.

## 2. VR/XR desktops (headsets are out of scope; the text and input lessons carry)

| Project | Active | Source says |
|---|---|---|
| [xrdesktop](https://gitlab.freedesktop.org/xrdesktop/xrdesktop) (Collabora, Valve-funded, [2019](https://www.collabora.com/news-and-blog/news-and-events/moving-the-linux-desktop-to-another-reality.html)) | Stalled: last release 0.16.0 Nov 2022, a few commits since, last Jan 2026 | Mirrors existing windows into VR and synthesises mouse and keyboard; full 3D mode had performance problems, so overlay mode was the default. Later added a standalone compositor ([wxrd](https://www.gamingonlinux.com/2021/12/collabora-announce-wxrd-a-standalone-wayland-compositor-for-xrdesktop)). |
| [SimulaVR](https://github.com/SimulaVR/Simula) (since 2017) | Active (Dec 2026) | Text quality is the common objection to VR desktops; they apply a filter and built [optics](https://simulavr.com/blog/ppd-optics/) to get more pixels per degree. Focus moved to their own hardware. |
| [Stardust XR](https://github.com/StardustXR/server) (since 2022) | Active (Dec 2026) | 2D apps and 3D objects in one space. |
| [Safespaces](https://github.com/letoram/safespaces) on [Arcan](https://github.com/letoram/arcan) | Safespaces quiet since March 2023; Arcan committed to in July 2026 | Calls itself highly experimental; warns of eye strain. |

Inference: these stayed niche at least partly because they need headsets. That does not apply to omaplane. Their shared lesson is that hosted text loses quality when it goes through a 3D projection, and that input to hosted 2D apps must be mapped back and synthesised.

## 3. Scrolling and canvas window managers

### niri (since 2023) and PaperWM (since 2017): both active
- Source: windows sit in columns on an endless horizontal strip, workspaces stack vertically, and a new window never resizes existing ones ([niri README](https://github.com/niri-wm/niri); release 26.04, commits Dec 2026). [PaperWM](https://github.com/paperwm/PaperWM) is the same idea on GNOME (release v51, Oct 2026).
- Source, niri's [design principles](https://github.com/niri-wm/niri/blob/main/docs/wiki/Development:-Design-Principles.md): the focused window never moves on its own; actions apply immediately and input goes to the target without waiting for the animation; eye candy costs nothing when off and must not cause excessive rendering; be careful with invisible state.
- Source: it has a zoomed-out [Overview](https://github.com/niri-wm/niri/blob/main/docs/wiki/Overview.md) and basic [screen reader support](https://github.com/niri-wm/niri/blob/main/docs/wiki/Accessibility.md).
- Inference: this is the strongest sign that a larger-than-screen layout works daily. But it is one-dimensional with no free zoom, so it does not show that a 2D zoomable plane does.

### 2D canvas compositors: a recent wave, too young to judge
- [driftwm](https://github.com/malbiruk/driftwm) (since Feb 2026, active, about 2,000 stars): the screen is a camera over an endless canvas. It offers: go to next window by direction, last window, "see all" that returns on the same key, "home", bookmarks, snapping groups, suspend and restore ([navigation](https://github.com/malbiruk/driftwm/blob/main/docs/navigation.md)). Zoom stops at 100% by default, with a detent there even when zooming further is enabled ([canvas](https://github.com/malbiruk/driftwm/blob/main/docs/canvas.md)). Self-described as experimental.
- [Phantomat](https://github.com/kaolti/phantomat) (since Sept 2026), a canvas on Hyprland: type to find a window and fly to it, minimap, grid, restore positions. It has an open [bug](https://github.com/kaolti/phantomat/issues/21) where a visible window is throttled on the canvas.
- Others found: [Infinidesk](https://github.com/m31-galaxy/Infinidesk), [canvaswm](https://github.com/Fanaperana/canvaswm), [TideWM](https://github.com/Fi3w0/TideWM).
- Inference: independent designs converge on the same aids (jump by direction or name, home, overview, remembered places). That suggests they are needed; it is not a study. Phantomat is worth a look before building, as it overlaps the plane part of omaplane.

## 4. Zoomable interfaces

- **Pad / Pad++** ([paper](https://doi.org/10.1145/192426.192435), 1994): a zooming alternative to windows and icons; its predecessor Pad introduced semantic zoom (objects drawn differently at different scales) ([review](https://www.microsoft.com/en-us/research/wp-content/uploads/2008/01/cockburn-ComputingSurveys09.pdf) §4.2). Succeeded by the toolkits Jazz and Piccolo.
- **Raskin's ZoomWorld / Archy**: all documents on one zoomable plane. Development slowed sharply after Raskin's death in 2005 ([Wikipedia](https://en.wikipedia.org/wiki/Archy_(software)), [Raskin Center](https://www.raskincenter.org/rchi/aboutarchy/introduction)). Inference: it ended before it could be judged in daily use.
- **Desert fog** ([Jul and Furnas 1998](https://doi.org/10.1145/288392.288578)): a view with nothing in it to steer by. Their answer is cues showing where zooming will find something; another is to make empty regions unreachable ([review](https://www.microsoft.com/en-us/research/wp-content/uploads/2008/01/cockburn-ComputingSurveys09.pdf) §4.2).

## 5. Controlled studies

| Study | Result |
|---|---|
| [Robertson et al. 1998, Data Mountain](https://www.microsoft.com/en-us/research/?p=145460) | A tilted 3D plane beat Internet Explorer's Favorites for retrieving pages. It compared against a list, not a flat spatial layout, so it does not show 3D helped. |
| [Cockburn and McKenzie 2001](https://www.cs.kent.edu/~jmaletic/cs63903/papers/Cockburn01.pdf) | Data Mountain 3D vs the same in 2D: 2D faster, not significantly; users significantly preferred 3D. |
| [Cockburn and McKenzie 2002](https://doi.org/10.1145/503376.503413) | Physical and virtual: performance got worse as freedom to use the third dimension grew; rated more cluttered. |
| [Cockburn 2004](https://www.cosc.canterbury.ac.nz/andrew.cockburn/2d3d.html) (abstract read through OpenAlex) | Re-ran the best pro-3D result (Tavanti and Lind 2001) with confounds controlled: perspective in static, one-eyed displays did not affect spatial memory. Distinctive, meaningful items were remembered better. |
| [Larson et al. 2000, Text in 3D](https://www.microsoft.com/en-us/research/?p=158014) (abstract only) | Text rotated about a vertical axis: with good rendering, even small text can be turned substantially before reading slows. |
| [Bederson and Boltman 1999](https://doi.org/10.1109/infvis.1999.801854) | Animated view changes improved users' reconstruction of the space, with no time penalty. |
| [Hornbæk, Bederson, Plaisant 2002](https://hjemmesider.diku.dk/~kash/papers/TOCHI2002_hornbaek.pdf) | Zoomable maps: 80% preferred having an overview window, yet they were faster without it on one map (the one with several levels of detail); switching between views cost time. Same task correctness. |
| [Plumlee and Ware 2006](https://doi.org/10.1145/1165734.1165736) | Comparing patterns: zooming gave much higher error rates than multiple windows once there was more to hold than visual working memory takes. |

The [2008 review](https://www.microsoft.com/en-us/research/wp-content/uploads/2008/01/cockburn-ComputingSurveys09.pdf) puts useful zoom animations at 0.3 to 1.0 s, depending on distance, and notes that users often cannot find or reverse hidden zoom gestures.

No controlled study was found on a 2D or 3D **window manager** used over weeks, on long-term spatial memory for running apps, or on motion sickness from camera flights on a flat monitor. For motion, the accessibility standard [WCAG 2.3.3](https://w3.org/WAI/WCAG21/Understanding/animation-from-interactions) says non-essential interaction animation, parallax included, can cause dizziness and nausea and should be possible to turn off.

## 6. Lessons by topic

- **Navigation:** direct jumps and a way back matter more than free flight (inference from §3; Task Gallery users coped in a deliberately simple space).
- **Tilt:** no evidence that perspective aids memory; mild yaw need not hurt reading much. So tilt is cheap for overview and risky only for reading and clicking.
- **Text:** text is a recurring concern where 3D systems host real text (Task Gallery, SimulaVR), at steep angles and low pixel density. Inference: scaling an app's picture to anything but 1:1 softens it.
- **Getting lost:** empty space and unstable positions are the danger.
- **Motion discomfort:** evidence for flat screens is thin; make motion optional.
- **Real apps:** hosting works (Looking Glass, Task Gallery, every Wayland compositor here); the hard parts are input mapping, frame pacing and restoring state.

## 7. Rules for this project

| # | Rule | Mark | Evidence |
|---|---|---|---|
| 1 | Resting view is straight-on, still, at exactly 100% and on whole pixels; zoom snaps to 100%. | follow | driftwm detent; Task Gallery legibility; Cockburn 2004 (nothing is lost by dropping perspective at rest). Pixel alignment is engineering inference. |
| 2 | Depth and tilt never carry information or place: the layout is 2D. | follow | Cockburn and McKenzie 2001, 2002; Cockburn 2004. |
| 3 | Do not take "users like it" as proof; measure time and errors. | follow | 2001 (preferred 3D, not faster); Hornbæk 2002 (preferred overview, slower on one map). |
| 4 | Nothing moves or resizes on its own; positions persist across restarts. | follow | niri principles; spatial memory is the reason to have a plane (Data Mountain). |
| 5 | Every place is reachable by keyboard in one action (direction, last, by name, home), with no flight needed. | follow | driftwm, Phantomat, niri. Convergent practice, not a study. |
| 6 | Never leave the user in an empty view: limit panning and zoom-out to the content, or show where things are; "fit all" is one key and the same key returns. | follow | Jul and Furnas 1998; review §4.2; driftwm. |
| 7 | Animate view changes briefly (about 0.3 s, up to 1 s for long trips); input goes to the target at once; an off switch and reduced motion jump instead. | follow | Bederson and Boltman 1999; review §4.3; niri; WCAG 2.3.3. |
| 8 | At rest, draw nothing that did not change; effects cost nothing when off. | follow | niri principles. |
| 9 | Work that compares two things happens side by side at 100%, not by zooming between them. | follow | Plumlee and Ware 2006; Task Gallery side-by-side view. |
| 10 | Keep the space's shape simple; add distinctive landmarks and keep hosted apps recognisable when small (title, icon). | test | Task Gallery; Cockburn 2004 (distinctive items); no plane-specific study. |
| 11 | Semantic zoom: far out, show names and icons instead of shrunken text. | test | Hornbæk 2002 (levels of detail, one map); Pad. |
| 12 | A small tilt while moving is harmless to reading; find the angle where it stops being so. | test | Larson 2000 (yaw only, abstract only, old displays). |
| 13 | A minimap helps orientation; make it optional. | test | Hornbæk 2002 is mixed. |
| 14 | Flying and tilting cause no discomfort in daily use at the chosen speeds. | test | Only general guidance (WCAG). |
| 15 | One plane versus layers: prototype both. Start with one plane plus named places; add layers only if people lose things on it. | test | Weak either way. Layers: niri's stacked workspaces, Task Gallery's rooms. Cost of layers: invisible state (niri's warning) and a third axis (2002, which studied free depth, not discrete layers). |
| 16 | Restore hosted apps after restart as "slot kept, app relaunched", and say that app state is not restored. | test | Task Gallery (unsolved); driftwm suspend and restore. |

For the navigation prototype: time "go back to app X" with 10 to 20 apps, after a day away, for one plane and for layers, by keyboard jump, overview and free pan; count wrong arrivals; and read a paragraph at several tilt angles.

## Confidence and gaps

- Fairly high: rules 1 to 9. Low: why any of the older projects ended.
- Not verified: full text of Cockburn 2002 and 2004, Larson, Pad++, Jul and Furnas, Bederson and Boltman, Plumlee and Ware (abstracts only); Hornbæk (abstract and introduction); Wikipedia used for Looking Glass, Compiz and Archy history; the Looking Glass, LWN, Engadget and some project links were seen through search results rather than read in full; star counts and dates are from the GitHub and GitLab APIs on the check date; no program was run.
