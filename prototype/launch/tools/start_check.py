#!/usr/bin/env python3
"""Starts `tools/probe.py` through `build/launch`, from made-up desktop files in a folder of its own, and
checks the arguments, the environment, the descriptors, the session, and that no zombie stays.

Nothing of this machine can be started: the data folders and the state folder are the check's own.
"""
import json
import os
import select
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
LAUNCH = os.path.join(HERE, "..", "build", "launch")
PROBE = os.path.join(HERE, "probe.py")

ENTRY = """[Desktop Entry]
Type=Application
Name=Probe Program
Name[fr]=Sonde
Icon=probe
Path={root}/work dir
Exec="{python}" "{probe}" "two words" "\\\\$HOME" "\\\\\\\\" ";|&*?~<>()#'" %i %c %k 100%% %U "" $(x) `y`
Actions=second;
[Desktop Action second]
Name=Second Way
Exec="{python}" "{probe}" --second
"""
TERMINAL = """[Desktop Entry]
Type=Application
Name=In A Terminal
Terminal=true
Exec="{python}" "{probe}" inner
"""


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)


def check(what, ok, shown=""):
    print(f"start: {'ok  ' if ok else 'FAIL'} {what}{'' if ok else ': ' + repr(shown)}")
    if not ok:
        check.failed += 1


check.failed = 0


def run(root, env, args, leaked):
    """Starts one entry with `--stay`, and looks at the process table while the launcher is still alive."""
    out = os.path.join(root, "report.json")
    if os.path.exists(out):
        os.remove(out)
    launcher = subprocess.Popen([LAUNCH, "--wayland", "plane-7", "--stay", "3000"] + args, env=env,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, pass_fds=leaked)
    lines, deadline = b"", time.monotonic() + 10
    while b"\nended\t" not in lines and time.monotonic() < deadline:
        if select.select([launcher.stdout], [], [], 0.1)[0]:
            chunk = os.read(launcher.stdout.fileno(), 4096)
            if not chunk:
                break
            lines += chunk
    words = [line.split("\t") for line in lines.decode().splitlines()]
    pid = int(words[0][1]) if words and words[0][0] == "started" else 0
    ended = next((w for w in words if w[0] == "ended"), None)
    alive = launcher.poll() is None
    gone = pid > 0 and not os.path.exists(f"/proc/{pid}")
    check(f"{args[1]}: started, and ended with its code 7", ended == ["ended", str(pid), "code 7", "signal 0"],
          (lines, ended))
    check(f"{args[1]}: collected while the launcher runs on (no zombie)", alive and gone, (alive, gone))
    launcher.kill()
    launcher.wait(timeout=5)
    with open(out) as f:
        report = json.load(f)
    check(f"{args[1]}: the process ID given is the program's", report["pid"] == pid, (report["pid"], pid))
    check(f"{args[1]}: a session of its own", report["session"] == pid, report["session"])
    check(f"{args[1]}: a child of the launcher", report["parent"] == launcher.pid, report["parent"])
    return report


def main():
    build = os.path.join(HERE, "..", "build")
    root = tempfile.mkdtemp(prefix="start-", dir=build)
    try:
        apps = os.path.join(root, "data", "applications")
        fill = {"root": root, "python": sys.executable, "probe": PROBE}
        write(os.path.join(apps, "org.test.Probe.desktop"), ENTRY.format(**fill))
        write(os.path.join(apps, "term.desktop"), TERMINAL.format(**fill))
        write(os.path.join(root, "data", "icons", "hicolor", "index.theme"),
              "[Icon Theme]\nName=h\nComment=h\nDirectories=48x48/apps\n[48x48/apps]\nSize=48\n")
        write(os.path.join(root, "data", "icons", "hicolor", "48x48", "apps", "probe.png"), "x")
        os.makedirs(os.path.join(root, "work dir"))
        env = {
            "PATH": os.environ["PATH"], "HOME": root, "LANG": "en_US.UTF-8",
            "XDG_DATA_HOME": os.path.join(root, "data"), "XDG_DATA_DIRS": os.path.join(root, "none"),
            "XDG_STATE_HOME": os.path.join(root, "state"), "LAUNCH_HIDES": "",
            "LAUNCH_TERMINAL": f"{sys.executable} {PROBE} --terminal -e",
            "PROBE_OUT": os.path.join(root, "report.json"), "KEPT": "a=b c",
            "DISPLAY": ":99", "WAYLAND_DISPLAY": "ours", "WAYLAND_SOCKET": "5",
            "XDG_ACTIVATION_TOKEN": "t", "DESKTOP_STARTUP_ID": "s",
        }
        listed = subprocess.run([LAUNCH, "--list"], env=env, capture_output=True, text=True, timeout=10).stdout
        check("only the made-up entries are there",
              sorted(line.split("\t")[0] for line in listed.splitlines())
              == ["org.test.Probe.desktop", "org.test.Probe.desktop:second", "term.desktop"], listed)

        # descriptors the launcher holds, without close-on-exec, as a C library might leave them
        held = [os.open(PROBE, os.O_RDONLY) for _ in range(3)]
        for fd in held:
            os.set_inheritable(fd, True)
        report = run(root, env, ["--start", "org.test.Probe", "--query", "pro"], held)
        for fd in held:
            os.close(fd)
        desktop = os.path.join(apps, "org.test.Probe.desktop")
        want = ["two words", "$HOME", "\\", ";|&*?~<>()#'", "--icon", "probe", "Probe Program", desktop, "100%",
                "", "$(x)", "`y`"]
        check("the arguments, by the specification and through no shell", report["argv"] == want, report["argv"])
        got = report["env"]
        check("WAYLAND_DISPLAY is the given one", got.get("WAYLAND_DISPLAY") == "plane-7", got.get("WAYLAND_DISPLAY"))
        left = [n for n in ("DISPLAY", "WAYLAND_SOCKET", "XDG_ACTIVATION_TOKEN", "DESKTOP_STARTUP_ID") if n in got]
        check("DISPLAY and the other names of our display are gone", not left, left)
        check("the rest of the environment is kept", got.get("KEPT") == "a=b c" and got.get("HOME") == root, got)
        check("Path is the working directory", report["cwd"] == os.path.join(root, "work dir"), report["cwd"])
        check("only the three standard streams, on /dev/null",
              report["fds"] == {"0": "/dev/null", "1": "/dev/null", "2": "/dev/null"}, report["fds"])
        check("no signal blocked", report["blocked"] == 0, report["blocked"])

        state = os.path.join(root, "state", "omaplane", "launch-history")
        with open(state) as f:
            history = f.read()
        check("the start is remembered in XDG_STATE_HOME",
              "used\t1000\t" in history and "pick\tpro\torg.test.Probe.desktop" in history, history)
        check("nothing else is left beside the history", os.listdir(os.path.dirname(state)) == ["launch-history"],
              os.listdir(os.path.dirname(state)))

        report = run(root, env, ["--start", "org.test.Probe:second"], [])
        check("an action starts its own command line", report["argv"] == ["--second"], report["argv"])
        report = run(root, env, ["--start", "term"], [])
        check("Terminal=true runs through the terminal setting",
              report["argv"] == ["--terminal", "-e", sys.executable, PROBE, "inner"], report["argv"])
        check("without Path, in the home folder", report["cwd"] == root, report["cwd"])

        shown = subprocess.run([LAUNCH, "--wayland", "plane-7", "--show", "org.test.Probe"], env=env,
                               capture_output=True, text=True, timeout=10).stdout
        icon = os.path.join(root, "data", "icons", "hicolor", "48x48", "apps", "probe.png")
        check("--show names the arguments and the icon file",
              "arg\ttwo words\n" in shown and f"icon\t{icon}\n" in shown, shown)
    finally:
        shutil.rmtree(root)
    return 1 if check.failed else 0


if __name__ == "__main__":
    sys.exit(main())
