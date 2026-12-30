# launch: the installed apps, found as one types, and started

In Blood 0.0.25, no C of ours, no display. `../blood/tools/setup.sh` installs the compiler.

    tools/check.sh       # build, tests, check, lint, a start of tools/probe.py, this machine's apps (read only)
    build/launch --find TEXT | --list | --show ID | --start ID | --skipped | --time    [--wayland NAME]

`--start` starts a real app on the display named (`WAYLAND_DISPLAY` if not named).

## Order

1. The text is matched to the start of a word of the name (or initials: `vsc`, `lw`), then of the generic
   name, keywords and command, then the middle of a word, then with one typing slip; accents are ignored.
2. Apps started often and lately are lifted (half as much after two weeks), enough to pass a somewhat better
   match never used, never enough for a mid-word or slip match to pass the start of a word of a name.
3. What was started the last time exactly these letters were typed goes first.

Ties: the shorter name, the alphabet, then the entry whose ID is the name.

## Calls for the display (`src/launch.blood`, namespace `launch`)

Needs at `main`: `provide { std.os.Libc } { provide { launch.Posix } { .. } }` under `std.sys.Host`, and the
`ffi` symbols of `package.blood`.

| Call | When |
|---|---|
| `settings_from(std.sys.Env.vars())`, then set `wayland` (ours), `terminal`, `output` (a log) | at start |
| `Launcher.open(move s)` | at start (about 5 ms) |
| `l.refresh() -> bool` | each time the search opens (0.3 ms when nothing changed); places in `apps` move when true |
| `l.find(text, most, now) -> Vec<Hit>` | each keystroke; `""` lists by use. `l.apps[hit.app]`: `name`, `app_name` (actions), `generic`, `comment` |
| `l.icon(i, size, scale) -> str` | a PNG or SVG path, or `""` |
| `l.start(i, text, now) -> Started` | Enter. `fails NotStarted { why }`; `forgotten` says why the history was not written |
| `l.chose(id, text, counted, now) -> str` | what else was picked for the letters (`setting:...`, an open app); `counted`: a use of it |
| `plain_key(names, generic, words)`, `fit` | to match what is no application the same way |
| `stand_in()` | first in `main`, of a program that calls `l.stand_ins()`: run under a stand-in's name it is that |
| `l.stand_ins()`, `l.keeping(on)`, `l.adopt()`, `mark_of(pid)`, `marked(mark)` | starts that stay inside (`src/inside.blood`) |
| `l.keep_shells()`, `l.bring_back(n)`, `l.placed(pid, x y w h)`, `l.end_shell(pid)`, `l.tidy(pid)` | terminals keep their shells in tmux (`src/keep.blood`); not called: they do not |
| `l.reap() -> Vec<Ended>` | when a `Started.fd` polls readable (or any turn): no zombie, and the exit code |
| `l.owner_of(pid) -> str` | a new window's client PID to the entry ID; `""`: compare `wm_class` |

`now` is seconds since 1970. Show `generic` or the ID beside names that occur twice (Files, Microsoft Edge).

## Settings from the environment

The XDG variables, `LC_ALL`/`LC_MESSAGES`/`LANG`, `PATH`; `LAUNCH_TERMINAL` (else `xdg-terminal-exec -e`,
else `$TERMINAL -e`), `LAUNCH_ICON_THEME` (else GTK 3's settings.ini, else Adwaita), `LAUNCH_HIDES` (else
Omarchy's `default/omarchy/launcher.hides`; empty: none). History: `$XDG_STATE_HOME/omaplane/launch-history`.
