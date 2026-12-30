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

**From source** (what the machine needs is in [prototype/blood/README.md](prototype/blood/README.md)):

```sh
prototype/blood/start.sh        # sets up the compiler the first time, builds, opens the window
```

`/` searches apps and actions, a right click opens a menu, `Q` closes. "Drawing" in the search switches to the movie
drawing, where strong colours light what is round them.

It is early: things change and break.

## What is where

| Folder | |
|---|---|
| `prototype/blood` | the program: the plane, its look, windows, things, search, menus, undo. Written in [Blood](https://github.com/anomalyco/blood) |
| `prototype/host` | the Wayland server for the apps on it, a library of the program |
| `prototype/launch` | finds and starts installed apps, and keeps terminals' shells |
| `prototype/values` | the finished Rust version, frozen: the reference for the look; its shaders and looks are still used |

Earlier trials (light, text, navigation, menus, materials, hosting) stay on their `prototype/...` branches.

## Making a release

Push a tag `vX.Y.Z` on `main`: `.github/workflows/release.yml` builds in an Arch container, runs the unit tests and makes the release with the package. `prototype/blood/tools/package.sh VERSION` makes the same package here.

## Credits

Text is drawn with a port of Eric Lengyel's [Slug](https://github.com/EricLengyel/Slug) shaders (MIT). The weather's land is from EOxCloudless 2016 and ESA WorldCover 2021; terms and credits are in [prototype/weather/README.md](prototype/weather/README.md).

## Licence

[MIT](LICENSE). The Slug port keeps its own notice, in `prototype/values/src/slug.wgsl`.
