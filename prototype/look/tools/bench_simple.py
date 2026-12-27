#!/usr/bin/env python3
"""Levels 4-6, measured by the method of bench.py (its functions are used as they are). Each call stays near a minute:
    bench_simple.py shots|dial|4k|window|rest LEVEL        LEVEL: everyday softflat flat
Results are added to out/bench_simple.json. A run is marked when the owner's other demo was open meanwhile.
"""
import json, subprocess, sys, time
from pathlib import Path
import bench

OUT = bench.ROOT / "out/bench_simple.json"
KEY = {"everyday": "4", "softflat": "5", "flat": "6"}


def other_demo():
    pids = subprocess.run(["pgrep", "-x", "look"], capture_output=True, text=True).stdout.split()
    return any(not str(Path(f"/proc/{p}/cwd").resolve()).startswith(str(bench.ROOT)) for p in pids if Path(f"/proc/{p}").exists())


def vram_of_mine():
    out = subprocess.run(["nvidia-smi", "pmon", "-c", "1", "-s", "m"], capture_output=True, text=True, timeout=30).stdout
    mine = [l.split() for l in out.splitlines() if len(l.split()) >= 6 and l.split()[5] == "look"]
    return sum(int(f[3]) for f in mine if str(Path(f"/proc/{f[1]}/cwd").resolve()).startswith(str(bench.ROOT))) or None


bench.vram_of_look = vram_of_mine


def add(fn, **tags):
    before = other_demo()
    r = {**tags, **fn()}
    r["other_demo"] = before or other_demo()
    data = json.loads(OUT.read_text()) if OUT.exists() else []
    data.append(r)
    OUT.write_text(json.dumps(data, indent=1))
    if r["other_demo"]:
        print("  (the other demo was running)")


def main():
    what, level = sys.argv[1], sys.argv[2]
    off = lambda *a: bench.offscreen(["--level", level, "--secs", "5", *a])
    if what == "shots":
        for shot in ("mixer", "climate", "calc", "habitat"):
            for run in (1, 2):
                add(lambda: off("--what", f"shot:{shot}"), kind="shot", level=level, shot=shot, run=run)
    elif what == "dial":
        for run in (1, 2):
            add(lambda: off("--what", "dial"), kind="dial whole", level=level, run=run)
            add(lambda: off("--what", "dial", "--partial"), kind="dial partial", level=level, run=run)
    elif what == "4k":
        add(lambda: off("--what", "shot:climate", "--res", "3840x2160"), kind="4k climate", level=level)
    else:
        key = ["--key", KEY[level]]
        add(lambda: bench.idle("desktop", 6), kind="baseline", level=level)
        if what == "window":
            for case, extra in (("moving", ["--view", "climate", "--play-shot"]), ("dial partial", ["--view", "climate", "--turn-dial"]),
                                ("dial whole", ["--view", "climate", "--turn-dial", "--whole"])):
                add(lambda: bench.window([*key, *extra], settle=4, secs=8), kind=f"window {case}", level=level)
        else:
            add(lambda: bench.window(key, settle=8, secs=15), kind="window rest", level=level)


if __name__ == "__main__":
    main()
