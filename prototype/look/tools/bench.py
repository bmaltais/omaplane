#!/usr/bin/env python3
"""Runs every measurement of the prototype and writes out/bench.json (a throwaway script).

GPU frame times come from timestamp queries in `look bench` (offscreen, uncapped). Utilisation, power and
clocks come from nvidia-smi: for the capped and resting cases the real window runs in a headless sway
(tools/headless.sh), so presentation is included and nothing reaches the screen. Other processes share
the GPU, so the idle desktop is sampled before and after.
"""
import json, os, statistics, subprocess, sys, threading, time, re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LOOK = ROOT / "target/release/look"
OUT = ROOT / "out/bench.json"
QUERY = "utilization.gpu,power.draw,clocks.sm,clocks.mem,memory.used,pstate"
KEYS = ["util", "power_w", "sm_mhz", "mem_mhz", "vram_total_mib"]


class Sampler:
    """nvidia-smi every 200 ms between start() and stop()."""

    def start(self):
        self.rows, self.states = [], []
        self.p = subprocess.Popen(["nvidia-smi", f"--query-gpu={QUERY}", "--format=csv,noheader,nounits", "-lms", "200"],
                                  stdout=subprocess.PIPE, text=True)
        self.t = threading.Thread(target=self._read)
        self.t.start()
        return self

    def _read(self):
        for line in self.p.stdout:
            f = [x.strip() for x in line.split(",")]
            if len(f) == 6:
                self.rows.append([float(x) for x in f[:5]])
                self.states.append(f[5])

    def stop(self):
        self.p.terminate()
        self.p.wait()
        self.t.join()
        r = {k: round(statistics.median(c), 1) for k, c in zip(KEYS, zip(*self.rows))}
        r["util_mean"] = round(statistics.mean(c[0] for c in self.rows), 1)
        r["power_w_mean"] = round(statistics.mean(c[1] for c in self.rows), 1)
        r["pstate"] = statistics.mode(self.states)
        return r


def vram_of_look():
    """Frame buffer MiB of the running `look` process (graphics processes show only in pmon)."""
    out = subprocess.run(["nvidia-smi", "pmon", "-c", "1", "-s", "m"], capture_output=True, text=True, timeout=30).stdout
    return sum(int(f[3]) for f in (l.split() for l in out.splitlines()) if len(f) >= 6 and f[5] == "look") or None


def idle(label, secs=12):
    s = Sampler().start()
    time.sleep(secs)
    r = s.stop()
    print(label, r, flush=True)
    return r


def offscreen(args):
    p = subprocess.Popen(["timeout", "180", str(LOOK), "bench", *args], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    s, smi, vram, result = None, None, None, None
    for line in p.stdout:
        if line.startswith("begin"):
            s = Sampler().start()
            time.sleep(0.4)
            vram = vram_of_look()  # while it runs: after "end" the process is already letting go
        elif line.startswith("end"):
            smi = s.stop()
        elif line.startswith("{"):
            result = json.loads(line)
    if p.wait() != 0 or result is None:
        sys.exit(f"bench {args} failed ({p.returncode})")
    r = {"args": " ".join(args), **result, "smi": smi, "vram_mib": vram}
    print(r["args"], {k: r.get(k) for k in ("gpu_ms_median", "gpu_ms_p95", "fps", "settle_ms", "vram_mib")}, smi.get("sm_mhz"), flush=True)
    return r


def window(args, settle=6.0, secs=12.0, res="1920x1080"):
    """The live window in a headless sway; sampled from `settle` to `settle + secs` seconds after launch."""
    cmd = ["timeout", "90", str(ROOT / "tools/headless.sh"), str(LOOK), "live", "--count", "--seconds", str(int(settle + secs + 3)), "--res", res, *args]
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, env={**os.environ, "LOOK_OUTPUT": res})
    counts = []

    def read():
        for line in p.stdout:
            m = re.search(r"presented (\d+) frames", line)
            if m:
                counts.append((time.monotonic(), int(m.group(1))))

    t = threading.Thread(target=read)
    start = time.monotonic()
    t.start()
    time.sleep(settle)
    s = Sampler().start()
    time.sleep(secs)
    vram = vram_of_look()
    smi = s.stop()
    if p.wait() != 0:
        sys.exit(f"window {args} failed ({p.returncode})")
    t.join()
    inside = [c for c in counts if start + settle - 1 <= c[0] <= start + settle + secs + 1]
    fps = round((inside[-1][1] - inside[0][1]) / (inside[-1][0] - inside[0][0]), 1) if len(inside) > 1 else None
    r = {"args": " ".join(args), "res": res, "fps": fps, "smi": smi, "vram_mib": vram}
    print(r, flush=True)
    return r


def main():
    d = {"when": time.strftime("%F %T"), "gpu_processes_before": subprocess.run(["nvidia-smi", "pmon", "-c", "1", "-s", "um"], capture_output=True, text=True).stdout}
    d["baseline_before"] = idle("baseline (prototype closed)")
    d["offscreen"] = []
    off = d["offscreen"].append
    for level in "AB":
        for shot in ("mixer", "climate", "calc", "habitat"):
            for run in (1, 2):
                off({"run": run, **offscreen(["--level", level, "--what", f"shot:{shot}", "--secs", "5"])})
        off(offscreen(["--level", level, "--what", "shot:climate", "--secs", "5", "--night"]))
        for what in ("dial", "video"):
            for run in (1, 2):
                off({"run": run, **offscreen(["--level", level, "--what", what, "--secs", "5"])})
    for run in (1, 2):
        off({"run": run, **offscreen(["--level", "C", "--what", "video", "--secs", "5"])})
        off({"run": run, **offscreen(["--level", "C", "--what", "settle"])})
    off(offscreen(["--level", "C", "--what", "settle", "--night"]))
    for run in (1, 2):
        for level, what in (("A", "shot:climate"), ("B", "shot:climate"), ("A", "video"), ("B", "video"), ("C", "video"), ("C", "settle")):
            off({"run": run, **offscreen(["--level", level, "--what", what, "--secs", "5", "--res", "3840x2160"])})
    d["baseline_sway"] = idle("baseline (before the windows)")
    d["window"] = []
    win = d["window"].append
    for level in "AB":
        win({"case": "shot moving", "level": level, **window(["--level", level, "--view", "climate", "--play-shot"])})
    for level in "ABC":
        win({"case": "dial turning", "level": level, **window(["--level", level, "--view", "climate", "--turn-dial"])})
        win({"case": "video playing", "level": level, **window(["--level", level, "--play-video"])})
        win({"case": "at rest", "level": level, **window(["--level", level], settle=8, secs=20)})
    for level, extra, case in (("B", ["--view", "climate", "--play-shot"], "shot moving"), ("C", ["--play-video"], "video playing"), ("C", [], "at rest")):
        win({"case": case, "level": level, **window(["--level", level, *extra], settle=8, res="3840x2160")})
    d["baseline_after"] = idle("baseline after")
    OUT.write_text(json.dumps(d, indent=1))


if __name__ == "__main__":
    main()
