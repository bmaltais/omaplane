# omaplane

Working name. A real-time UI engine that draws interface elements as lit 3D objects made of a material, on an infinite plane seen through a movable camera. It runs as one window on Hyprland, holds native apps made for the engine, and hosts ordinary Linux apps on slabs.

**Status: a working prototype, in daily trial.** It draws the plane, hosts Wayland apps (terminals, browsers, video) and things such as the glowing cube, finds and starts apps, and undoes what was done. The plan is the issue labelled `wayfinder:map`; its sub-issues are the open decisions. Terms are in [GLOSSARY.md](GLOSSARY.md).

## Run it

Linux with a Wayland session and a Vulkan 1.3 card; what the machine needs is in [prototype/blood/README.md](prototype/blood/README.md).

```sh
prototype/blood/start.sh        # sets up the compiler the first time, builds, opens the window
```

`/` searches apps and actions, a right click opens a menu, `Q` closes.

## What is where

| Folder | |
|---|---|
| `prototype/blood` | the program: the plane, its look, windows, things, search, menus, undo. Written in [Blood](https://github.com/anomalyco/blood) |
| `prototype/host` | the Wayland server for the apps on it, a library of the program |
| `prototype/launch` | finds and starts installed apps, and keeps terminals' shells |
| `prototype/values` | the finished Rust version, frozen: the reference for the look; its shaders and looks are still used |

Earlier trials (light, text, navigation, menus, materials, hosting) stay on their `prototype/...` branches.
