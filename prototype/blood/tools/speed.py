"""Rust against Blood: the same desk, the same turns of a dial. See speed.sh.

Offscreen, alternating: every frame's input, building, handing over (processor, ns) and pass (card, ns).
In a hidden sway: start to first frame, memory, and what runs at rest.
"""
import json
import os
import resource
import shutil
import statistics
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VALUES = os.path.join(HERE, "..", "values")
RUST = os.path.join(VALUES, "target", "release", "values-proto")
BLOOD = os.path.join(HERE, "build", "desk")
FIRST = os.environ["SPEED_FIRST"]
TICK = os.sysconf("SC_CLK_TCK")
QUICK = os.environ.get("SPEED_QUICK") == "1"
ROUNDS = 1 if QUICK else int(os.environ.get("SPEED_ROUNDS", "2"))
# scene: frames measured a round, warm-up
SCENES = {"one": (500, 60), "desks10": (500, 30), "desks100": (60, 5)}
# in the order run: (side, case as the program takes it, scene, row in the table)
# blood-first: the first port (like for like); blood: as it is now
RUNS = [
    ("rust", "dial", "one", "dial"), ("blood-first", "dial", "one", "dial"), ("blood", "dial", "one", "dial"),
    ("blood-first", "all", "one", "all"), ("blood", "all", "one", "all"),
    ("rust", "desks10", "desks10", "all10"), ("blood-first", "desks10", "desks10", "all10"), ("blood", "desks10", "desks10", "all10"),
    ("rust-kept", "desks10", "desks10", "all10"), ("blood-first", "dials10", "desks10", "dial10"), ("blood", "dials10", "desks10", "dial10"),
    ("rust", "desks100", "desks100", "all100"), ("blood-first", "desks100", "desks100", "all100"), ("blood", "desks100", "desks100", "all100"),
    ("rust-kept", "desks100", "desks100", "all100"), ("blood-first", "dials100", "desks100", "dial100"), ("blood", "dials100", "desks100", "dial100"),
]
# the Rust has one way only (it rebuilds the page), so its dial run is also the like-for-like "all"
RUST_AS = {"dial": "dial", "all": "dial", "all10": "all10", "dial10": "all10", "all100": "all100", "dial100": "all100"}
# rust-kept: the same Rust, told (glibc) not to give the heap back between frames. It builds a new page every
# frame, and by default may free and fault in the same megabytes each time.
KEPT = {"MALLOC_MMAP_THRESHOLD_": "1073741824", "MALLOC_TRIM_THRESHOLD_": "2147483647"}


def rust_args(tmp):
    return [RUST, "--presets", os.path.join(tmp, "none"), "--view", "desk", "--set", "1", "--no-tuner"]


def command(side, case, frames, warm, times, shot, tmp):
    spec = f"{case},{frames},{warm},{times}"
    if side.startswith("rust"):
        return rust_args(tmp) + ["--speed", spec] + (["--shot", shot] if shot else [])
    return [FIRST if side == "blood-first" else BLOOD, "--values", VALUES, "--speed", spec] + (["--shot", shot] if shot else [])


def cpu_busy():
    """Ticks all processors have been busy."""
    with open("/proc/stat") as f:
        v = [int(x) for x in f.readline().split()[1:9]]
    return sum(v) - v[3] - v[4]


def busy_cores(seconds=0.4):
    a = cpu_busy()
    time.sleep(seconds)
    return (cpu_busy() - a) / TICK / seconds


def smi(query):
    out = subprocess.run(["nvidia-smi", f"--query-gpu={query}", "--format=csv,noheader,nounits"], capture_output=True, text=True, timeout=10).stdout
    return [x.strip() for x in out.splitlines()[0].split(",")]


def load():
    util, mem, clock = smi("utilization.gpu,memory.used,clocks.gr")
    return {"cores": round(busy_cores(), 2), "gpu": int(util), "gpu_mem": int(mem), "clock": int(clock), "load1": os.getloadavg()[0]}


class Clocks(threading.Thread):
    """The card's clock while a run is on."""

    def __init__(self):
        super().__init__(daemon=True)
        self.seen, self.stop = [], threading.Event()

    def run(self):
        while not self.stop.wait(0.25):
            self.seen.append(int(smi("clocks.gr")[0]))


def quiet(l):
    return l["cores"] <= 1.5 and l["gpu"] <= 25


def run_one(cmd, env):
    """Runs a measurement; returns (seconds, cores others kept busy during it, median card clock, stderr)."""
    clocks = Clocks()
    before, t0 = cpu_busy(), time.monotonic()
    used = resource.getrusage(resource.RUSAGE_CHILDREN)
    clocks.start()
    p = subprocess.run(cmd, capture_output=True, text=True, timeout=300, env={**os.environ, **env})
    clocks.stop.set()
    clocks.join()
    seconds = time.monotonic() - t0
    after = resource.getrusage(resource.RUSAGE_CHILDREN)
    ours = after.ru_utime + after.ru_stime - used.ru_utime - used.ru_stime
    others = max((cpu_busy() - before) / TICK - ours, 0) / seconds
    if p.returncode:
        sys.exit(f"failed ({p.returncode}): {' '.join(cmd)}\n{p.stdout}{p.stderr}")
    return seconds, others, statistics.median(clocks.seen or [0]), p.stderr


def pick(v, q):
    v = sorted(v)
    return v[min(len(v) - 1, int(round((len(v) - 1) * q)))]


def read_times(path):
    """A frame a line: input, building, handing over, card; ns."""
    with open(path) as f:
        return [tuple(int(x) for x in line.split()) for line in f if line.strip()]


def stats(frames):
    cols = {
        "input": [f[0] for f in frames], "build": [f[1] for f in frames], "hand": [f[2] for f in frames],
        "cpu": [f[0] + f[1] + f[2] for f in frames], "card": [f[3] for f in frames],
    }
    return {k: (pick(v, 0.5) / 1000, pick(v, 0.99) / 1000) for k, v in cols.items()}


def differ(a, b):
    """Largest difference of two pictures (of 255) and how many pixels are more than 2 apart."""
    out = subprocess.run(
        ["magick", a, b, "-compose", "difference", "-composite", "-alpha", "off", "-separate", "-evaluate-sequence", "max",
         "-format", "%[fx:round(maxima*255)] ", "-write", "info:", "-threshold", "0.9%", "-format", "%[fx:round(mean*w*h)]", "info:"],
        capture_output=True, text=True, timeout=120, check=True).stdout.split()
    return int(out[0]), int(out[1])


def measure(out, tmp, say):
    frames, loads, shots, disturbed = {}, [], {}, 0
    for r in range(ROUNDS):
        for side, case, scene, row in RUNS:
            n, warm = SCENES[scene]
            if QUICK:
                n, warm = 20, 5
            times = os.path.join(out, f"{side}-{case}-{r}.txt")
            shot = os.path.join(out, f"{side}-{case}.png") if r == 0 else None
            for attempt in range(3):
                before = load()
                waited = 0
                while not quiet(before) and waited < 6:
                    time.sleep(2)
                    waited += 2
                    before = load()
                seconds, others, clock, err = run_one(command(side, case, n, warm, times, shot, tmp), KEPT if side == "rust-kept" else {})
                if others <= 1.5 and before["gpu"] <= 25:
                    break
            noisy = others > 1.5 or before["gpu"] > 25
            disturbed += noisy
            loads.append({"round": r, "side": side, "case": case, "before": before, "others_cores": round(others, 2), "card_clock": clock, "seconds": round(seconds, 2), "tries": attempt + 1, "disturbed": noisy})
            got = read_times(times)
            frames.setdefault((side, row), []).extend(got)
            frames.setdefault((side, row, r), []).extend(got)
            if shot:
                shots[(side, case)] = (shot, err.strip().splitlines()[-1])
            say(f"  round {r + 1} {side:11} {case:8} {seconds:5.1f} s  before: {before['cores']:.1f} cores busy, card {before['gpu']}% {before['gpu_mem']} MiB; during: {others:.1f} cores by others, card {clock:.0f} MHz{'  DISTURBED' if noisy else ''}")
    return frames, loads, shots, disturbed


def table(frames, say):
    say("\nPer frame, microseconds: middle value / slowest 1 %. Processor = input + building + handing to the card.")
    say(f"{'case':8} {'side':11} {'frames':>6} {'input':>12} {'building':>17} {'handing over':>17} {'processor':>17} {'card':>15}")
    rows = {}
    for row in ["dial", "all", "dial10", "all10", "dial100", "all100"]:
        for side in ["rust", "rust-kept", "blood-first", "blood"]:
            key = (side, row if side.startswith("blood") else RUST_AS[row])
            if key not in frames:
                continue
            got = frames[key]
            s = stats(got)
            rows[(row, side)] = s
            cell = lambda k, w: f"{f'{s[k][0]:.0f} / {s[k][1]:.0f}':>{w}}"
            say(f"{row:8} {side:11} {len(got):6} {cell('input', 12)} {cell('build', 17)} {cell('hand', 17)} {cell('cpu', 17)} {cell('card', 15)}")
    say("  dial: one dial turning, each as it is built (Rust rebuilds the page; Blood only the layer with the dial's marks).")
    say("  all: the same turn with everything rebuilt and sent in both (the Rust row is the same run). 10, 100: desks on screen.")
    say("  input to frame handed over = the processor column (the input is the handler, from a pointer position).")
    say("  rust-kept: the same Rust with glibc told to keep its heap between frames (two environment variables).")
    say("  blood-first: the first port, a translation (commit f6e8365); blood: as it is now.")
    say("\nRust / Blood, processor and card (middle values; over 1 means Blood is quicker); then each round's processor middle, to show the spread:")
    for row in ["dial", "all", "dial10", "all10", "dial100", "all100"]:
        a = rows[(row, "rust")]
        spread = []
        for side, key in [("rust", RUST_AS[row]), ("blood-first", row), ("blood", row)]:
            spread.append(side + " " + " ".join(f"{stats(frames[(side, key, r)])['cpu'][0]:.0f}" for r in range(ROUNDS)))
        ratios = [f"{side}: {a['cpu'][0] / rows[(row, side)]['cpu'][0]:6.2f}x, card {a['card'][0] / rows[(row, side)]['card'][0]:5.2f}x" for side in ["blood-first", "blood"]]
        say(f"  {row:8} {'   '.join(ratios)}   ({'; '.join(spread)})")
    return rows


def pictures(shots, say):
    say("\nPictures of one still state, Rust against Blood (largest difference of 255, pixels more than 2 apart):")
    pairs = [("dial", "dial"), ("dial", "all"), ("desks10", "desks10"), ("desks10", "dials10"), ("desks100", "desks100"), ("desks100", "dials100")]
    with ThreadPoolExecutor(len(pairs)) as pool:
        got = list(pool.map(lambda p: differ(shots[("rust", p[0])][0], shots[("blood", p[1])][0]), pairs))
    for (rust_case, case), (largest, apart) in zip(pairs, got):
        what_a, what_b = shots[("rust", rust_case)][1], shots[("blood", case)][1]
        same = what_a.split(": ", 1)[1] == what_b.split(": ", 1)[1]
        say(f"  {case:8} largest {largest:3}, apart {apart:4}; counts {'equal' if same else 'DIFFER'}: {what_b.split(': ', 1)[1]}" + ("" if same else f" / rust {what_a}"))


# ---- in a window, inside the hidden sway ----

def proc(pid):
    with open(f"/proc/{pid}/stat") as f:
        v = f.read().rsplit(")", 1)[1].split()
    ticks = int(v[11]) + int(v[12])
    mem = {}
    for name in ["status", "smaps_rollup"]:
        with open(f"/proc/{pid}/{name}") as f:
            for line in f:
                k, _, rest = line.partition(":")
                if k in ("VmRSS", "VmHWM", "Pss", "Private_Dirty", "Private_Clean"):
                    mem[k] = int(rest.split()[0]) / 1024
    return ticks, mem


def card_memory(pid):
    out = subprocess.run(["nvidia-smi", "pmon", "-c", "1", "-s", "m"], capture_output=True, text=True, timeout=10).stdout
    for line in out.splitlines():
        v = line.split()
        if len(v) > 3 and v[1] == str(pid):
            return int(v[3])
    return 0


def window_run(cmd, rest):
    """Starts a window: seconds to its first frame; with `rest`, memory and what it does when left alone."""
    lines = []
    t0 = time.monotonic()
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    watchdog = threading.Timer(30, p.kill)
    watchdog.start()
    try:
        first = None
        for line in p.stdout:
            if line.startswith("first frame presented") or line.strip() == "frame 1":
                first = time.monotonic() - t0
                break
        if first is None:
            sys.exit(f"no first frame: {' '.join(cmd)}")
        reader = threading.Thread(target=lambda: lines.extend(p.stdout), daemon=True)
        reader.start()
        got = {"first_ms": first * 1000}
        if rest:
            time.sleep(1.2)
            ticks, _ = proc(p.pid)
            seen = len(lines)
            time.sleep(3.2)
            after, mem = proc(p.pid)
            new = lines[seen:]
            counts = [int(x.split()[1]) for x in lines if x.startswith("frames ")]
            drawn = sum(x.startswith("frame ") for x in new)
            if len(counts) > 3:
                drawn = counts[-1] - counts[-4]
            got.update(rest_frames=drawn, rest_ticks=after - ticks, card_mib=card_memory(p.pid), **mem)
        return got
    finally:
        watchdog.cancel()
        p.kill()
        p.wait()


def windows(out):
    tmp = tempfile.mkdtemp()
    sides = {
        "rust": rust_args(tmp) + ["--no-text", "--stats"],
        "rust_with_text": rust_args(tmp) + ["--stats"],
        "blood-first": [FIRST, "--values", VALUES],
        "blood": [BLOOD, "--values", VALUES],
    }
    got = {k: [] for k in sides}
    try:
        for i in range(2 if QUICK else 5):
            for side, cmd in sides.items():
                got[side].append(window_run(cmd, rest=i == 0))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    with open(out, "w") as f:
        json.dump(got, f)


def window_table(path, say):
    with open(path) as f:
        got = json.load(f)
    say("\nIn a window (hidden sway): start to first frame on screen, memory and 3 s left alone.")
    for side, runs in got.items():
        firsts = sorted(r["first_ms"] for r in runs)
        r = runs[0]
        say(f"  {side:15} first frame {statistics.median(firsts):5.0f} ms (of {len(firsts)}: {firsts[0]:.0f} to {firsts[-1]:.0f})   "
            f"RSS {r['VmRSS']:4.0f} MiB, PSS {r['Pss']:4.0f}, private {r['Private_Dirty'] + r['Private_Clean']:4.0f}, card {r['card_mib']} MiB   "
            f"at rest: {r['rest_frames']} frames, {r['rest_ticks']} CPU ticks")


def main():
    if len(sys.argv) > 2 and sys.argv[1] == "--window":
        windows(sys.argv[2])
        return
    out = os.path.join(HERE, "build", "speed", time.strftime("%Y%m%d-%H%M%S"))
    os.makedirs(out)
    tmp = tempfile.mkdtemp()
    report = open(os.path.join(out, "report.txt"), "w")

    def say(line):
        print(line, flush=True)
        report.write(line + "\n")

    started = time.monotonic()
    try:
        clock, driver, name = smi("clocks.gr,driver_version,name")
        say(f"{time.strftime('%Y-%m-%d %H:%M')}  {name}, driver {driver}; load {os.getloadavg()[0]:.1f}; "
            f"Rust with wgpu 30, Blood with wgpu-native 29; 1920x1080, 4x MSAA, Moulded by day, no lettering")
        say("Runs, alternating:")
        frames, loads, shots, disturbed = measure(out, tmp, say)
        rows = table(frames, say)
        clocks = {side: {s: statistics.median(x["card_clock"] for x in loads if x["side"] == side and x["case"].endswith(s)) for s in ["desks10", "desks100"]} for side in ["rust", "blood-first", "blood"]}
        say("Card clock during the runs, MHz (the card slows in the gaps a slow processor leaves, and then draws slower): "
            + "; ".join(f"{side} " + ", ".join(f"{k} {v:.0f}" for k, v in c.items()) for side, c in clocks.items()))
        pictures(shots, say)
        window = os.path.join(out, "window.json")
        before = load()
        subprocess.run([os.path.join(HERE, "tools", "headless.sh"), "python3", "-I", os.path.abspath(__file__), "--window", window], check=True, timeout=300)
        window_table(window, say)
        with open(os.path.join(out, "data.json"), "w") as f:
            json.dump({"loads": loads, "rows": {f"{a} {b}": v for (a, b), v in rows.items()}, "before_windows": before}, f, indent=1)
        cores = [x["others_cores"] for x in loads]
        say(f"\nOthers on the machine during the runs: {min(cores):.1f} to {max(cores):.1f} cores busy (of 12 threads), before the windows {before['cores']:.1f}. "
            f"{disturbed} of {len(loads)} runs disturbed" + (": the figures are PROVISIONAL." if disturbed else "."))
        say(f"{time.monotonic() - started:.0f} s. In {out}")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


main()
