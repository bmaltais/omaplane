# omaplane

<p align="center">
  <picture>
    <img alt="Two minutes of omaplane in use: apps opened from the search on an empty desk, the mixing console by day and night, a terminal thrown across the desk, a glowing cube, the looks, the weather from inside and a web page" src="docs/hero.avif" width="100%" />
  </picture>
</p>

*The real app, recorded live, not a render. Written in [Blood](https://github.com/anomalyco/blood). [The film with its music](https://github.com/bmaltais/omaplane/releases/download/v0.1.0/omaplane-film.webm) (WebM, 42 MB).*

Working name. A real-time UI engine that draws interface elements as lit 3D objects made of a material, on an infinite plane seen through a movable camera. It runs as one window on Hyprland, holds native apps made for the engine, and hosts ordinary Linux apps on slabs.

**Status: a working prototype, in daily trial.** It draws the plane, hosts Wayland apps (terminals, browsers, video) and things such as the glowing cube, finds and starts apps, and undoes what was done. The plan is the issue labelled `wayfinder:map`; its sub-issues are the open decisions. Terms are in [GLOSSARY.md](GLOSSARY.md).

## Run it

Made for [Omarchy](https://omarchy.org) (Arch Linux, Hyprland), with a Vulkan 1.3 card. Other systems are not supported.

**Install:** download `omaplane-VERSION-1-x86_64.pkg.tar.zst` from the [latest release](https://github.com/bmaltais/omaplane/releases/latest), then

```sh
sudo pacman -U ~/Downloads/omaplane-*-x86_64.pkg.tar.zst
```

pacman adds the libraries that are missing, and omaplane is in the app menu (or type `omaplane`). The mixing console, the weather and the glowing cube are part of it; the weather needs the internet and no account. A new version installs the same way; `sudo pacman -R omaplane` removes it.

**From source** (what the machine needs is in [desk/README.md](desk/README.md)):

```sh
desk/start.sh        # sets up the compiler the first time, builds, opens the window
```

`/` searches apps and actions, a right click opens a menu, `Q` closes. "Drawing" in the search switches to the movie
drawing, where strong colours light what is round them.

It is early: things change and break.

## Several screens

omaplane opens one window. For one on each screen, type "screens" (or "monitors") in the search and set **Screens** to
All; One closes the others again. It takes effect at once and is kept. `--screens all` or `--screens one` on the
command line says it for one run only.

- **Shared:** there is one plane. The apps and what stands on it, the groups, the look, day or night, the settings,
  the HUD's components and their places, the sound, and undo.
- **Each screen's own:** where it looks (position, zoom, lean, turn), the way back, the search and menus, an app
  maximised or stepped into, and full screen (`F`). Keys go where the keyboard is. A view moved is undone only on
  its own screen, and each screen's view is there again after a restart or when the screen is plugged back in.
- Closing one window closes that screen's view; the screen gets one again when it is plugged back in or the setting
  is turned to One and then All.

## Recording the screen

Type "record" in the search, or press `Alt+Shift+R`: what the screen with the keyboard shows is saved to a video
file in your videos folder, with the pointer and what the computer plays (never the microphone), until you do the
same again or click the red dot by the clock. It needs `ffmpeg`; no screen recorder.

**Record from here** (in the search) leaves a camera where the view is and films from it while you go on: fly off,
use your apps, search. The film shows the plane and what is on it, with the pointer where it points at the plane,
not the clock, dock, menus or search. It stops the same way. Its size is the setting *Film size, recording from
here*: that of your window, 1080p or 4K. An app far from that camera looks as soft in the film as it was drawn for
you. A 4K film has 30 pictures a second, the others up to 60. Recording this way draws the plane twice: with 4K and
the Movie drawing, or with three screens, your own view may drop a few pictures a second.

## What is where

| Folder | |
|---|---|
| `desk` | the program: the plane, its look, windows, things, search, menus, undo. Written in [Blood](https://github.com/anomalyco/blood) |
| `engine` | the drawing: a scene in, a picture out, the shaders; a library of the program ([engine/README.md](engine/README.md)) |
| `outside` | what speaks to the compositor the program runs in ([outside/README.md](outside/README.md)) |
| `host` | the Wayland server for the apps on it, a library of the program |
| `launch` | finds and starts installed apps, and keeps terminals' shells |
| `apps` | the apps that come with it: the mixing console, the weather, the glowing cube |
| `thing` | what such an app and the program say to each other |
| `looks` | the looks and materials, read at run time |

Earlier trials (light, text, navigation, menus, materials, hosting) stay on their `prototype/...` branches. The finished Rust version, once the reference for the look, is in git history and the tag `v0.1.0`.

## Making a release

Push a tag `vX.Y.Z` on `main`: `.github/workflows/release.yml` builds in an Arch container, runs the unit tests and makes the release with the package. `desk/tools/package.sh VERSION` makes the same package here.

## Credits

Text is drawn with a port of Eric Lengyel's [Slug](https://github.com/EricLengyel/Slug) shaders (MIT). The weather's land is from EOxCloudless 2016 and ESA WorldCover 2021; terms and credits are in [apps/weather/README.md](apps/weather/README.md).

## Licence

[MIT](LICENSE). The Slug port keeps its own notice, in `engine/shaders/slug.wgsl`.
