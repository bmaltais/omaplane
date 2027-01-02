<h1 align="center">
  <img src="desk/tools/package/omaplane.svg" alt="" width="128" height="128" /><br />
  omaplane
</h1>

<p align="center">
  <a href="https://blood.so/project/bmaltais--omaplane/?utm_source=github&amp;utm_medium=badge"><img src="https://blood.so/badges/anomalyco--blood-watch.svg" alt="Listed on blood.so" /></a>
</p>

<p align="center">
  <picture>
    <img alt="A minute and a half of omaplane: the paper plane lifts off a flat page, the Skylight look with a window held while the desk leans, the change to the Glass look, other wallpapers, then the 3D desk with its music, mixing console and storm" src="docs/hero.avif" width="100%" />
  </picture>
</p>

*The real desk, recorded live; the opening and the end are drawn by omaplane too. Written in [Blood](https://github.com/anomalyco/blood).*

omaplane is a 3D desktop environment for people who use [Omarchy](https://omarchy.org): a graphical application that
holds your everyday Linux apps, a dock, a search and small tools on one endless desk you fly over. AI agents can use it
too, [in words and with you in charge](#a-desktop-for-people-and-ai-agents). Written wholly in Blood, drawn with Vulkan.

Under it is a real-time UI engine that draws interface elements as lit 3D objects made of a material, on an infinite plane seen through a movable camera. It runs as one window on Hyprland, holds native apps made for the engine, and hosts ordinary Linux apps on slabs.

**Status: a working prototype, in daily trial.** It draws the plane, hosts Wayland apps (terminals, browsers, video) and things such as the glowing cube, finds and starts apps, and undoes what was done. The plan is the issue labelled `wayfinder:map`; its sub-issues are the open decisions. Terms are in [GLOSSARY.md](GLOSSARY.md).

## A desktop for people and AI agents

Many AI agents work a desktop by taking a picture of it, guessing where to click, and taking another picture. omaplane
tells them in words instead. An agent asks what is on the screen and gets a few short lines; it presses a thing by its
name; it waits for what it expects rather than for a few seconds.

```sh
omaplane steps 'press notes.txt' 'key F2' 'type ideas' 'key Enter' 'wait ideas'
```

That renames a file on the desktop, and says so if anything on the way was not as expected. Measured while building
omaplane with it, against the first version of the same connection:

| A task for an agent | First version | Now |
|---|---|---|
| open Files, rename a file, undo it | 10 calls, 12,838 bytes, a picture | **1 call, 127 bytes** |
| find a setting and change it | 7 calls, 41,398 bytes | **1 call, 173 bytes** |
| change the look, check the bar, change back | 8 calls, 3,567 bytes, 2 pictures | **1 call, 502 bytes** |

Fewer words to read means a faster agent, a smaller bill, and work that a small model on your own computer may manage.

**You stay in charge:**

- It is **off** until you turn it on: **Let agents connect** in the search. It is off again after every restart,
  unless you turn on *Let agents connect when omaplane starts* in the settings.
- A **violet dot** shows while it is on. Press it and every agent is out.
- What you turn on there is the **safe** set: an agent can arrange windows, change the look and open installed apps. It
  reads the names and titles of your windows, and cannot type, click, take pictures, touch files or close anything.
- Typing and clicking need omaplane to be started with `--agents all`. Even then, while a password or a pairing code is
  asked for, an agent can only press Escape.

**It is open to any of them.** The connection is a command and lines of JSON on your own computer: no account, no cloud
and no particular AI. omaplane is itself built and tested by an agent this way. [How to use it](desk/README.md#agents).

**Inside other programs** (with `--agents all`): asked about one window, omaplane tells what is in it through the Linux
accessibility bus, and presses and types there. Tried on a small test window each of GTK 4, GTK 3 and Qt 6, and on a
test page in Chrome, which tells its parts only when started with `--force-renderer-accessibility`. A terminal whose
shell omaplane keeps tells its screen in words (tried with Foot and Ghostty).

**What it cannot do yet:** see inside a program that tells accessibility nothing, except by a picture; fill a field of
Chrome by its name (the agent presses it and types); say which field has the keys when it types into another program,
so a password field there is protected only when it is named. Everyday apps have not been tried one by one. The
connection came with v0.6.0.

## Install

For [Omarchy](https://omarchy.org) (Arch Linux, Hyprland) and a graphics card with Vulkan 1.3. Paste one line in a
terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/bmaltais/omaplane/main/install.sh | bash
```

**No `sudo`, no system files:** omaplane is installed for you alone, in your home folder. The line fetches the newest
release, checks it, puts it there and hands [Omarchy's keys](#omarchys-keys) to omaplane while it has the focus. Then
start **omaplane** from the app menu, or type `omaplane`.

The same line again **updates** it, and so does [**Update** in omaplane's settings](#update-from-omaplane).

**Uninstall:**

```sh
curl -fsSL https://raw.githubusercontent.com/bmaltais/omaplane/main/install.sh | bash -s remove
```

**Something wrong?** This finds the usual troubles and mends what it can:

```sh
curl -fsSL https://raw.githubusercontent.com/bmaltais/omaplane/main/install.sh | bash -s doctor
```

Removing gives Omarchy's keys back and ends *Start at login*; your settings stay, and it says where they are.

**Rather not pipe a script into your shell?** Good habit. [Install by hand](#install-by-hand) has every step the script
takes, [Build it](#build-it) compiles it from source, and [Security and trust](#security-and-trust) says what you are
trusting.

The mixing console, the weather and the glowing cube are part of it; the weather needs the internet and no account.
Music (internet radio) is there too, but its player, `musicd`, is not in the package yet.

### Update from omaplane

In Settings, on the page for updates (Glass: **General**, **Software Update**; Skylight: **System update**), or by
typing `omaplane` in the search:

- the version that runs, **Check now**, and what it found;
- **What is new** opens that release's page in the browser;
- **Update**, there when a newer release is, runs the `install.sh` that came with your copy (never one fetched from
  the net) in a terminal: the download's checksum is checked, and your keys, your settings and *Start at login* stay
  as they are. A pacman package: pacman asks for your password there. Then omaplane offers to restart, and your apps
  stay open.

**Look for new versions once a day** is a switch there, **off as shipped**. With it on, omaplane says once that a
newer release is out. It never installs by itself. A copy you built from source says so and offers no update.

## Install by hand

The same as the script, one step at a time, with nothing hidden and no `sudo`. Paste the steps in one terminal, one after
the other.

**1. Download omaplane and its checksum.** The newest version is on the
[releases page](https://github.com/bmaltais/omaplane/releases/latest); put its number in the second line.

```sh
cd "$(mktemp -d)"
v=0.6.0
curl -fLO https://github.com/bmaltais/omaplane/releases/download/v$v/omaplane-$v-1-x86_64.pkg.tar.zst
curl -fLO https://github.com/bmaltais/omaplane/releases/download/v$v/omaplane-$v-1-x86_64.pkg.tar.zst.sha256
```

**2. Check that it came whole.** It must say `OK`.

```sh
sha256sum -c omaplane-$v-1-x86_64.pkg.tar.zst.sha256
```

**3. Look inside.** One program, its looks (settings, pictures, fonts), the keys' file, its version, the installer
that **Update** runs and the licences.

```sh
bsdtar -tf omaplane-$v-1-x86_64.pkg.tar.zst
```

**4. Put it in your home folder.** Nothing runs yet; these are plain copies.

```sh
app=~/.local/share/omaplane-app
mkdir -p $app/program
bsdtar -xf omaplane-$v-1-x86_64.pkg.tar.zst usr
cp -R usr/lib/omaplane/looks usr/share/omaplane/hypr usr/share/licenses $app/
rm -r usr/lib/omaplane/looks
cp -R --remove-destination usr/lib/omaplane/. $app/program/
```

**5. Start it.** That is all it needs:

```sh
cd ~/.local/share/omaplane-app/program && ./omaplane
```

**6. Omarchy's keys, if you want them in omaplane.** Add this line at the end of `~/.config/hypr/bindings.lua`. The file
it loads is [short and readable](desk/hypr/omaplane.lua).

```lua
pcall(dofile, os.getenv("HOME") .. "/.local/share/omaplane-app/hypr/omaplane.lua")
```

**To update,** do steps 1 to 4 with the new number, or press [**Update**](#update-from-omaplane), which then also
gives you the app menu entry and the `omaplane` command. **To remove it,** turn *Start at login* off if you had turned it on,
delete that line from `bindings.lua`, turn *Open links here*
off if you had turned it on ([what it puts where](#links-from-outside)), then:

```sh
rm -r ~/.local/share/omaplane-app
```

Your settings and what omaplane remembers are in `~/.config/omaplane`, `~/.local/state/omaplane`,
`~/.local/share/omaplane` and `~/.cache/omaplane`. Delete those folders too if you want nothing left.

**Rather have it as a system package?** The download is one: `sudo pacman -U omaplane-$v-1-x86_64.pkg.tar.zst` installs it
for everybody on the computer, `sudo pacman -R omaplane` removes it. Use one way or the other, not both. The one-line
install updates and removes the package too, if that is what you have.

## Omarchy stays as it is

omaplane is an app, not a replacement: **it starts only when you start it**, and Omarchy is there underneath, unchanged.

| You want to | Do |
|---|---|
| **go back to Omarchy** | press `Q` with no app in use, or `/`, type `quit`, Enter. Your apps can stay open for the next time |
| **look at Omarchy and keep omaplane open** | go to another workspace, `Super+2`; `Super+1` (or the one it is on) comes back |

### Open it by itself when you log in

**Off as installed.** To turn it on, or off again, inside omaplane:

1. Press `/` and type `login`.
2. Choose **Start at login** with Enter. That is the switch: On or Off.

It is in the settings too. In Skylight (like Windows): **Settings**, **Apps**, **Start at login**.

![Skylight's settings on the page Apps: the first row, Start at login, is outlined and its switch is off](docs/looks/skylight-login.webp)

In Glass (like macOS): **Settings**, **Movement**, **Start at login**.

![Glass's settings on the page Movement: the row Start at login is outlined and its switch is off](docs/looks/glass-login.webp)

With it on, omaplane covers Omarchy when you log in; quit it and Omarchy is there until the next login. To turn it off
without opening omaplane:

```sh
curl -fsSL https://raw.githubusercontent.com/bmaltais/omaplane/main/install.sh | bash -s no-login
```

### If it stops answering

`Super+2` still takes you to another workspace; `pkill -x omaplane` in a terminal there
ends it, with the apps that are in it.

## First steps

`/` searches apps and actions, a right click opens a menu, `Q` quits. "Drawing" in the search switches to the movie
drawing, where strong colours light what is round them.

With app windows open, quitting asks first, whether by `Q`, the search, the menu or closing the window.
**Keep them running** (Enter) leaves the apps running and the next start shows their windows where they were.
**Close them** ends them; the shell in a terminal is kept, and comes back at the next start. `Esc` stays. Apps from
another computer, and a thing's own player, end with omaplane either way.

**Reopen apps** (a setting, on): after a restart of the computer, a power cut or **Close them**, the next start opens
the apps that were open, each window where and as it was.

**Text Editor** finds with `Ctrl+F` and replaces with `Ctrl+H` (`Ctrl+Alt+F` too, as Glass shows it): every place marked
and counted, match case, whole words, and Replace All as one step of Undo.

### Files and the apps

**Files** is a file manager of omaplane's own: like Finder in Glass, like File Explorer in Skylight. It has tabs, a
preview pane, grouping, colour tags, folders you pin, search, zip files and drives, and takes back what it did with
`Ctrl+Z`. Your default file manager stays what it was.

These apps come along, each in one file (`Name.omaplane`): **Calculator, Text Editor, Terminal, Paint, Markdown,
Radio, Characters** and **Ebb**, a living wallpaper. Type a name in the search. An app somebody gives you goes into
`~/Applications`; your own copy of one that came along goes before it there.

Such an app runs closed off from your files and the internet. If it needs more, omaplane asks you the first time, says
what for, and lets you take the yes back in the app's menu. [Make your own](desk/README.md).

It is early: things change and break.

## Looks

The first start asks how your desktop should look:

| **Moulded** | **Glass** | **Skylight** |
|---|---|---|
| ![A 3D desk seen at an angle: two thick windows and a dock](looks/pictures/moulded.png) | ![A flat desktop with a top bar, two windows, icons on the right and a dock](looks/pictures/glass.png) | ![A flat desktop with two windows, icons on the left and a taskbar](looks/pictures/skylight.png) |
| a 3D desk you can move around | flat, like macOS | flat, like Windows |

You can change it any time, in one step:

| You want | Press `/`, type | Pick with Enter |
|---|---|---|
| a desktop like macOS: top bar, dock, clear glass | `mac` | **Look: Glass** |
| a desktop like Windows: taskbar, start menu, snapped windows | `windows` | **Look: Skylight** |
| the 3D desk again | `look` | **Look: Moulded** (the first one), **Low** or **Recessed** |

The desk changes at once, your apps stay open, and the choice is kept. `Esc` closes the search. With the mouse: on
the 3D desk, right click an empty place, then **Look**; in Glass, **Look** is in Settings under *Appearance*, in Skylight
under *Personalisation*. **Choose a look** in the search shows the pictures again.

A look changes everything: materials, windows, dock or taskbar, menus, the settings window, and whether the desk is
flat. If it stays flat in a 3D look, or 3D in a flat one, type `flat` in the search and set **Flat desktop** to *As the
look*.

What you change in one look stays in that look, and **Restore** in Settings brings a look back as it came. With no app
in use, the keys `1` to `6` turn a part of the look on and off: see-through, shadows, raised, round corners, flat
desktop, movement.

Even a flat look is the 3D desk seen from straight above: type `flat` in the search and set **Flat desktop** to *Off*,
and you can lean it over and go on working in it.

**Glass:** the settings, and the same desktop leaned over.

![Glass: a notes window, a terminal and the settings window over a colourful wallpaper, a dock below](docs/looks/glass-settings.webp)
![Glass leaned over: the two windows are thick slabs that cast shadows on the wallpaper](docs/looks/glass-leaned.webp)

**Skylight:** the Start menu and the settings.

![Skylight: the Start menu with pinned apps and all apps by letter, over two windows and a taskbar](docs/looks/skylight-start.webp)
![Skylight: the settings window on its Personalisation page, over a notes window and a terminal](docs/looks/skylight-settings.webp)

In both you can have several desktops, work with the files on the desktop, and reach everything in Omarchy's own menu
(`Super+Space` on its desktop) from the search and the settings. They are not exact copies, and both are still being
worked on.

**Weather on the wallpaper (a first trial, not in Settings).** Rain on the glass, snow, and the slow lift of the
light in a thunderstorm can be drawn over any wallpaper, under the windows. Drops that touch run together, heavy
ones slide down, pushed by the wind too, and leave a wet trail that breaks into beads. It is off, and nothing is
fetched: start the program with `OMAPLANE_SKY=rain`, `snow`, `wetsnow`, `pellets`, `petals`, or `KIND:AMOUNT:WIND:thunder`
with the numbers from 0 to 1 (`rain:1:0.3:thunder`). Only what moves asks for pictures (20 a second while a drop
slides, 24 while snow falls, 4 while all drops stand), none under a maximised window, and none with reduced motion, where
the picture stands.

## Omarchy's keys

While omaplane has the focus, the keys below act on what is in it; everywhere else they do what they always did. The
install line turns this on.

**To turn it off, or on again,** inside omaplane:

1. Press `/` and type `super`.
2. Choose **Super keys in omaplane** with Enter. That is the switch: On or Off.

It is in the settings too, next to **Start at login**.

Or from a terminal, without opening omaplane. Off:

```sh
curl -fsSL https://raw.githubusercontent.com/bmaltais/omaplane/main/install.sh | bash -s no-keys
```

On:

```sh
curl -fsSL https://raw.githubusercontent.com/bmaltais/omaplane/main/install.sh | bash -s keys
```

All work at once, with no restart. They add or take away one line in `~/.config/hypr/bindings.lua` and touch nothing
else; the switch first keeps a copy of the file beside it, as `bindings.lua.omaplane-bak`. Without that line Hyprland
takes these keys first: `Super+Enter` opens a terminal over omaplane instead of in it, and `Super+W` closes omaplane.

| Keys | In omaplane |
|---|---|
| `Super+Space` | the search |
| `Super+Enter` | a new terminal |
| `Super+Shift+Enter` or `B`, `F`, `N` | the browser, the file manager, the editor |
| `Super+W` or `Q`, `F`, `M` | close, maximise, minimise the app in use |
| `Super+arrows` | go to the nearest app that way |
| `Super+C`, `Super+V` | copy and paste, in terminals too |

If you gave one of these keys another job yourself, say so first, or it gets Omarchy's back
([how](desk/README.md#omarchys-window-and-app-keys)). Workspaces, volume, lock, screenshots and Omarchy's menus stay
Omarchy's.

## Links from outside

A terminal multiplexer or another server that was started on Omarchy's desktop stays there, even when you look at it
inside omaplane: a link opened from such a shell would open the browser behind omaplane. With **Open links here while
omaplane is in front** on, it opens in omaplane instead. The same goes for the file manager, the editor, web apps and
new terminals. While you are on Omarchy's desktop nothing changes.

The one-line install turns this on. If you installed omaplane before it had this, turn it on once: press `/`, type
`links` and choose the switch. `no-keys` and `keys` above turn it off and on together with the keys.

It is one short script ([read it](desk/hypr/open-inside.sh)), put in `~/.local/bin` under five names:
`omarchy-launch-browser`, `omarchy-launch-webapp`, `omarchy-launch-files`, `omarchy-launch-editor` and
`xdg-terminal-exec`. A file of yours under one of these names is left as it is. To take the script out by hand:

```sh
cd ~/.local/bin && grep -sl '^# omaplane-stand-in:' omarchy-launch-browser omarchy-launch-webapp omarchy-launch-files omarchy-launch-editor xdg-terminal-exec | xargs -r rm
```

It works where `~/.local/bin` comes before Omarchy's own folder on the shell's `PATH`:
`command -v omarchy-launch-browser` should name `~/.local/bin` (the doctor above checks this). Not reached: a program
named by its full path, and one of which a copy already runs outside.

## Security and trust

omaplane shows your apps and passes your keys to them, so it is fair to ask what it can do and who made it.

**Who made it.** It is a young, one-person project. Much of the code is written with an AI, Claude, and the commits say
so. There are automated tests, and riskier changes get a separate review, also by an AI. **No outside expert has audited
it.** If your computer needs that, wait, or read the code first.

**What it can do**

- It runs as you, never as root, and nothing about it needs `sudo`: not installing, updating, running or removing. (Only
  the compiler and libraries to build it yourself come through pacman.)
- It is in your home folder, so another program that runs as you could change it, as it could your shell's settings.
  Installed as a [system package](#install-by-hand), only root can.
- Every key you type in an app inside omaplane passes through it, passwords too, as with any desktop. It does not record
  them.
- It lets an AI agent see or steer the desktop [only if you turn that on](#a-desktop-for-people-and-ai-agents). What an
  agent reads goes wherever that agent sends it, so choose one you trust.
- It is not a sandbox for ordinary programs. One you open in it can do what the same program can do in Omarchy.
- An app of one file (`.omaplane`) is different: it runs in a box of its own, without your files, the internet or
  sound, and gets through omaplane only what you said yes to. A terminal is the exception by its nature: what you type
  there runs as you. That box has had no outside audit either.
- Apps in it cannot read each other's keys or take pictures of each other's windows through omaplane. They **can** read
  the clipboard at any time, because clipboard tools like `wl-paste` need that.

**What goes online.** There is no account, no telemetry and no automatic update: omaplane installs nothing by itself.

| What | When | Where |
|---|---|---|
| the weather | while the weather app runs | your place, rounded to about 1 km, goes to `open-meteo.com`; land pictures come from `maps.eox.at` and `terrascope.be`. If Omarchy does not know your place, `geo.omarchy.org` guesses it from your internet address |
| music | when you play a station | that station, through `musicd` |
| Radio | after your yes to the app, while you use it | the lists of `bitdial.nl` and `radio-browser.info`, and the station you play |
| Ebb's weather | only if you choose *Real* in it and say yes | the name of the place you look for, then its position rounded to about 1 km, to `open-meteo.com`, every 30 minutes at most |
| other apps of one file | after your yes, which names what is asked for | as the question says |
| apps of another computer | when you set one up | that computer, through your own `ssh` |
| updates, AI models and their usage | when you open those pages | Omarchy's own commands, which go online themselves |
| a newer release of omaplane | when you press **Check now**, or once a day if you turn that on (off as shipped) | one request to `github.com` for the newest release's number, with nothing about you in it; **Update** downloads the release from there |

The apps you open go online as they always do.

**What it keeps,** on your computer only: your settings, where your windows were, which apps were open (with their
command lines), which you start often, the last 100 files you opened from Files, and what you said yes to. They are in the folders [named above](#install-by-hand).

**How a release is made.** GitHub builds the package from the tagged source, with
[this recipe](.github/workflows/release.yml), not on somebody's own computer; each run's log is public under
[Actions](https://github.com/bmaltais/omaplane/actions). Two limits to know:

- The checksum shows that the download came whole. It is stored beside the package, so it does **not** prove who made it.
- The package has no signature that pacman checks.

From v0.4.0 on, a release also comes with GitHub's signed proof that it was built from this source by that recipe. With
`gh` signed in to any GitHub account, this checks a package you downloaded (v0.3.0 and older have none, so it fails there):

```sh
gh attestation verify omaplane-*.pkg.tar.zst --repo bmaltais/omaplane --signer-workflow bmaltais/omaplane/.github/workflows/release.yml
```

**How much to trust, from most convenient to most careful**

| Way | You trust |
|---|---|
| the one-line install | this repository as it is today, and GitHub |
| [by hand](#install-by-hand) | one release, which you can look into first |
| [build it](#build-it) from source you have read | the source, and the [Blood compiler](https://github.com/anomalyco/blood), which is fetched ready-made |

**Found a security problem?** Please [report it privately](https://github.com/bmaltais/omaplane/security/advisories/new)
rather than in a public issue. Only the maintainer sees it, and you need nothing but a GitHub account.

## Build it

Compile omaplane yourself in three steps. No step but the first needs `sudo`.

**1. What it needs from Arch**

```sh
sudo pacman -S --needed git base-devel clang rust libarchive wayland wayland-protocols libxkbcommon libdrm vulkan-headers vulkan-icd-loader harfbuzz freetype2 fontconfig librsvg cairo glib2 adwaita-fonts
```

**2. Fetch it, build it and open it**

```sh
git clone --depth 1 https://github.com/bmaltais/omaplane.git ~/omaplane && ~/omaplane/desk/start.sh
```

The first time this also fetches the Blood compiler, checked, into `~/.local/share/omaplane-blood`. After that,
`~/omaplane/desk/start.sh` alone builds what changed and opens the desk.

That is the newest release. **To try what comes next** before it is released, take the `dev` branch in a folder of its
own. Things in it change and break more often:

```sh
git clone --depth 1 -b dev https://github.com/bmaltais/omaplane.git ~/omaplane-dev && ~/omaplane-dev/desk/start.sh
```

`git -C ~/omaplane-dev pull` fetches what is new in it.

**3. Omarchy's keys**, if you want them in omaplane: the switch **Super keys in omaplane** in its settings, or

```sh
~/omaplane/install.sh keys
```

**Update and open:**

```sh
git -C ~/omaplane pull && ~/omaplane/desk/start.sh
```

**Only build,** open nothing (the program is `~/omaplane/desk/build/desk`):

```sh
~/omaplane/desk/tools/build.sh
```

**Run the tests:**

```sh
cd ~/omaplane/desk && ~/.local/share/omaplane-blood/blood/blood test --release
```

**Install your build** in your home folder, in the app menu like a release:

```sh
cd ~/omaplane && desk/tools/package.sh 0.0.1 && ./install.sh file desk/build/omaplane-0.0.1-1-x86_64.pkg.tar.zst
```

**Remove** the copy, the compiler and what they kept (`~/omaplane/install.sh remove` first, if you installed your build):

```sh
~/omaplane/install.sh no-keys; rm -rf ~/omaplane ~/.local/share/omaplane-blood ~/.cache/blood
```

What the window checks need besides is in [desk/README.md](desk/README.md#repeat).

**Where the code starts:** [`desk/src/main.blood`](desk/src/main.blood) (`desk.app.main`) reads the options and opens
the desk; [`desk/src/live.blood`](desk/src/live.blood) is its loop. The other programs' entry points are in
[`programs/src`](programs/src), one for each part tried by itself.

**A small example:** [`reel`](reel/src) draws one scene with the engine alone, without a desk or a window. Its
[`scene.blood`](reel/src/scene.blood) builds the scene, and this saves a picture of it (it needs `ffmpeg`):

```sh
blood=~/.local/share/omaplane-blood/blood/blood
$blood build reel.app.main -o desk/build/reel
desk/build/reel scene.png --at 2     # or scene.mp4 for the whole film
```

How to draw with the engine in a program of your own is in [engine/README.md](engine/README.md#drawing-with-it).

## Several screens

omaplane opens on every screen. For one alone, type "screens" (or "monitors") in the search and set **Screens** to
One; All opens the others again. It takes effect at once and is kept. `--screens all` or `--screens one` on the
command line says it for one run only.

- **Shared:** there is one plane. The apps and what stands on it, the groups, the look, day or night, the settings,
  the HUD's components and their places, the sound, and undo.
- **Each screen's own:** where it looks (position, zoom, lean, turn), the way back, the search and menus, an app
  maximised or stepped into, and full screen (`F`). Keys go where the keyboard is. A view moved is undone only on
  its own screen, and each screen's view is there again after a restart or when the screen is plugged back in.
- Closing one window closes that screen's view; the screen gets one again when it is plugged back in or the setting
  is turned to One and then All.

**To spare the processor and graphics card**, Settings › Displays has **Most pictures a second**: As the screen, 60,
30 or 24, for all screens and for each one alone. A screen joined by USB can have 24 while the main one keeps 60.
What does not move is not drawn again, whatever is chosen.

If omaplane crashes, it starts again by itself with its apps ([more](desk/README.md#after-a-fault)). With **Start at
login** on ([how](#open-it-by-itself-when-you-log-in)), **Quit** leaves you in Omarchy underneath until the next
login ([more](desk/README.md#start-at-login)).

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
| `kit` | the looks: sets, materials, presets, colours, the tab and its glass; a library of the program ([kit/README.md](kit/README.md)) |
| `space` | the objects on the plane: places, groups, undo and the plane's file; a library of the program ([space/README.md](space/README.md)) |
| `engine` | the drawing: a scene in, a picture out, the shaders; a library of the program ([engine/README.md](engine/README.md)) |
| `outside` | what speaks to the compositor the program runs in ([outside/README.md](outside/README.md)) |
| `host` | the Wayland server for the apps on it, a library of the program |
| `launch` | finds and starts installed apps, and keeps terminals' shells |
| `apps` | the apps that come with it: the mixing console, the weather, music, the glowing cube, and the apps of one file |
| `thing` | what such an app and the program say to each other |
| `programs` | small programs that try one part by itself |
| `reel` | an example: a film of one scene, with the engine alone |
| `looks` | the looks and materials, read at run time |

Earlier trials (light, text, navigation, menus, materials, hosting) stay on their `prototype/...` branches. The finished Rust version, once the reference for the look, is in git history and the tag `v0.1.0`.

## Making a release

`main` is the newest release, `dev` what the next one will be. Merge `dev` into `main`, then push a tag `vX.Y.Z` on `main`: `.github/workflows/release.yml` builds in an Arch container, runs the unit tests and makes the release with the package. `desk/tools/package.sh VERSION` makes the same package here.

## Credits

The Skylight look of the terminal (`apps/terminal/looks/skylight.toml`): colour schemes, padding, cursor, size in cells,
letters' size, rows kept and keys are those of [Windows Terminal](https://github.com/microsoft/terminal) (Copyright (c)
Microsoft Corporation, MIT licence, its notice in the file). No name, logo, icon or font of it is used.

The wallpaper app Ebb (`apps/ebb`): the idea is from Drift for the Mac ([driftwallpaper.com](https://driftwallpaper.com/));
no code or artwork of it. Its formula is from the `omarchy-drift` plugin.

The text engine of the text editor (`text/`: its buffer, undo and redo, caret and word moves, finding, typing and
row widths) is taken from [Scarlet](https://github.com/parthchilwerwar/Scarlet) by parthchilwerwar, under the MIT
licence (the notice in [text/LICENSE](text/LICENSE), where each file comes from in [text/README.md](text/README.md)).
`desk/tools/upstream.sh` says what is new in code taken from others, and merges it in.

PDF documents are read by the engine of [sanguina](https://github.com/rafadc/sanguina) by Rafa de Castro, under the
MIT licence (the notice in [pdf/LICENSE](pdf/LICENSE), what it holds of others' in
[pdf/THIRD-PARTY-NOTICES.md](pdf/THIRD-PARTY-NOTICES.md), what was taken and changed in [pdf/README.md](pdf/README.md)).
The finding of words is its reader's.

The terminal's screen (`vt`) and shell (`pty`) are [Blood](https://github.com/anomalyco/blood)'s own packages, by
anomalyco, under the MIT licence. The compiler carries them (`source: .Blood` in [term/package.blood](term/package.blood));
no copy lies here.

Many of the calculator's tests of behaviour follow the cases of the tests of
[Microsoft's calculator](https://github.com/microsoft/calculator), and its converters' choice of units and rounding
follow that project's tables (MIT; the notice stands in `apps/calculator/src/LICENSE-microsoft-calculator.txt`). None
of its code is in omaplane.

The picture with objects over it that Paint ([apps/paint](apps/paint/README.md)) draws with (`apps/paint/shot/`: pen,
shapes, arrows and text as objects) is taken from [Bloodshot](https://github.com/eduardozf/bloodshot) by eduardozf,
under the MIT licence (the notice in [apps/paint/shot/LICENSE](apps/paint/shot/LICENSE), also in the packed app; what
was taken in [apps/paint/shot/README.md](apps/paint/shot/README.md)). Paint's letters are
[Selawik](https://github.com/microsoft/Selawik) (SIL OFL, [apps/paint/licenses](apps/paint/licenses)).

Radio ([apps/radio](apps/radio/README.md)) has its stations from [Radio Browser](https://www.radio-browser.info), a
free public list kept by volunteers.

The document engine of Writer ([apps/writer](apps/writer/README.md): reading and writing `.docx`, and PDF out) is
taken from [Blood-Office](https://github.com/saboorsarem/Blood-Office) by Saboor Sarem, under the MIT licence (the
notice in [apps/writer/office/LICENSE](apps/writer/office/LICENSE)).

Text is drawn with a port of Eric Lengyel's [Slug](https://github.com/EricLengyel/Slug) shaders (MIT). The weather's land is from EOxCloudless 2016 and ESA WorldCover 2021; terms and credits are in [apps/weather/README.md](apps/weather/README.md).

The icons of the Glass and Skylight looks (`looks/icons/glass`, `looks/icons/skylight`) are omaplane's own models and drawings, under the licence below; the scripts beside them make them again.

The Skylight look's icons of actions, settings, toolbars, menus and quick settings are Microsoft's [Fluent System Icons](https://github.com/microsoft/fluentui-system-icons) (MIT; the notice and what is taken in [looks/icons/fluent](looks/icons/fluent/README.md)), and the sizes, colours and motion of its controls are WinUI's, from [microsoft-ui-xaml](https://github.com/microsoft/microsoft-ui-xaml) (MIT). omaplane is not a Microsoft product and shows no Microsoft logo.

## Licence

[MIT](LICENSE). The Slug port keeps its own notice, in `engine/shaders/slug.wgsl`.
