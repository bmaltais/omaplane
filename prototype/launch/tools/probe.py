#!/usr/bin/env python3
"""The harmless program the start check launches: writes down what it was given, then ends with code 7."""
import json
import os
import sys
import time


def link(fd):
    try:
        return os.readlink(f"/proc/self/fd/{fd}")
    except OSError:
        return None  # the descriptor that listed the folder


with open("/proc/self/status") as status:
    blocked = next(line.split()[1] for line in status if line.startswith("SigBlk:"))
fds = {fd: link(fd) for fd in sorted(int(n) for n in os.listdir("/proc/self/fd"))}
report = {
    "argv": sys.argv[1:],
    "env": dict(os.environ),
    "cwd": os.getcwd(),
    "pid": os.getpid(),
    "session": os.getsid(0),
    "parent": os.getppid(),
    "fds": {fd: to for fd, to in fds.items() if to is not None},
    "blocked": int(blocked, 16),
}
out = os.environ["PROBE_OUT"]
with open(out + ".new", "w") as f:
    json.dump(report, f)
os.rename(out + ".new", out)
time.sleep(0.3)
sys.exit(7)
