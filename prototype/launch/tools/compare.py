#!/usr/bin/env python3
"""Compares `build/launch --list` with GLib's own reading of this machine's apps (read only).

Every ID and name GLib would show, actions included, must be listed with the same name and nothing else,
in each locale tried. Differences that are meant are printed with their reason and allowed.
"""
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
LAUNCH = os.path.join(HERE, "..", "build", "launch")
GIO = """
import json, gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio
out = {}
for a in Gio.AppInfo.get_all():
    if not a.should_show():
        continue
    out[a.get_id()] = a.get_name()
    for action in a.list_actions():
        out[a.get_id() + ":" + action] = a.get_action_name(action)
print(json.dumps(out))
"""


def environment(locale):
    env = {k: v for k, v in os.environ.items() if k not in ("DISPLAY", "WAYLAND_DISPLAY", "XAUTHORITY", "LANGUAGE")}
    env.update(LC_ALL=locale, LAUNCH_HIDES="")
    return env


def main():
    try:
        import gi  # noqa: F401
    except ImportError:
        print("compare: skipped, python-gobject is not installed")
        return 0
    bad = 0
    for locale in ("en_US.UTF-8", "fr_CA.UTF-8", "de_DE.UTF-8"):
        env = environment(locale)
        theirs = json.loads(subprocess.run([sys.executable, "-I", "-c", GIO], env=env, check=True,
                                           capture_output=True, text=True, timeout=30).stdout)
        listed = subprocess.run([LAUNCH, "--list"], env=env, check=True, capture_output=True, text=True, timeout=30)
        ours = dict(line.split("\t", 1) for line in listed.stdout.splitlines())
        missing = sorted(set(theirs) - set(ours))
        extra = sorted(set(ours) - set(theirs))
        named = sorted(i for i in set(ours) & set(theirs) if ours[i] != theirs[i])
        print(f"compare {locale}: GLib {len(theirs)}, ours {len(ours)}, "
              f"missing {len(missing)}, extra {len(extra)}, other name {len(named)}")
        for i in missing:
            print(f"  missing {i} ({theirs[i]})")
        for i in extra:
            print(f"  extra {i} ({ours[i]})")
        for i in named:
            print(f"  name {i}: GLib {theirs[i]!r}, ours {ours[i]!r}")
        bad += len(missing) + len(extra) + len(named)
    if bad:
        skipped = subprocess.run([LAUNCH, "--skipped"], env=environment("en_US.UTF-8"), capture_output=True,
                                 text=True, timeout=30).stdout
        for i in missing:
            for line in skipped.splitlines():
                if line.split("\t")[0].endswith("/" + i.split(":")[0]):
                    print("  skipped:", line)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
