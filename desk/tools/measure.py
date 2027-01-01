"""tools/measure.sh's session and table.

The scene: the console (made-up sound), the cube, the weather of a made-up place, two terminals that only sleep;
the view leant by 20 degrees, so that the desk draws the pointer and says each picture's times. The camera moves
by a drag of the bare plane on the first screen: 240 px to the right and back, again and again, until there are
PICTURES pictures. With three views the other two stand, and draw what moves in the scene.

The pictures counted are those of the drag in which the weather and the cube have moved on (`thing frame:`, at
some 60 a second); with three views, of the first view drawn each time, which is the one dragged unless it was
still waiting. A picture's processor time is from before it is built to after it is handed to the card
(`--times`, without `--stats`, whose lines would be in the time); its card time is between the card's own two
time stamps. The card changes its own clock with the load, so the clock in the middle of the drag is beside it.

Then, in a session of its own for each number of views, a window dragged and keys typed (`hands`).

    measure.py one OUT RUN DRAWING VIEWS    inside tools/headless.sh
    measure.py hands OUT RUN VIEWS          inside tools/headless.sh
    measure.py table OUT
"""
import json
import os
import pathlib
import signal
import statistics
import subprocess
import sys
import threading
import time

PICTURES = 320  # the first ones, as the drag begins, are dropped
DROPPED = 10
GRAB = (150, 150)  # bare plane on the first screen
BAR = (1450, 308)  # the bar of the window right of the console, wherever the third terminal comes to stand


def lines_of(process, into):
    for line in process.stdout:
        into.append((time.monotonic(), line.rstrip("\n")))


def desk(out, args, env):
    said = []
    started = time.monotonic()
    process = subprocess.Popen(["build/desk", *args], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=env)
    threading.Thread(target=lines_of, args=(process, said), daemon=True).start()
    return process, said, started


def end(process):
    """The desk, and what it started, each the leader of a group of its own."""
    kids = subprocess.run(["pgrep", "-P", str(process.pid)], capture_output=True, text=True).stdout.split()
    process.kill()
    process.wait()
    for kid in kids:
        try:
            os.killpg(int(kid), signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            pass
    subprocess.run(["tools/end-shells.sh"], check=False, capture_output=True)


def wait_for(what, process, said, test, seconds):
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        for when, line in list(said):
            if test(line):
                return when
        if process.poll() is not None:
            break
        time.sleep(0.01)
    sys.exit(f"measure: {what}: {[line for _, line in said[-8:]]}")


def card_mib(pid):
    text = subprocess.run(["nvidia-smi", "-q", "-d", "PIDS"], capture_output=True, text=True).stdout
    mine = False
    for line in text.splitlines():
        key, _, value = (part.strip() for part in line.partition(":"))
        if key == "Process ID":
            mine = value == str(pid)
        elif mine and key == "Used GPU Memory":
            return int(value.split()[0])
    return None


def card_clock():
    text = subprocess.run(["nvidia-smi", "--query-gpu=clocks.gr", "--format=csv,noheader,nounits"], capture_output=True, text=True).stdout
    return int(text.split()[0]) if text.strip() else None


def one(out, run, drawing, views):
    here = pathlib.Path(os.environ["OMAPLANE_HEADLESS"])
    env = dict(os.environ, HOME=f"{out}/home", XDG_CACHE_HOME=f"{out}/cache",
               OMAPLANE_WEATHER="1",
               OMAPLANE_WEATHER_NOW=(pathlib.Path(out) / "now").read_text().strip(),
               https_proxy="http://127.0.0.1:9", HTTPS_PROXY="http://127.0.0.1:9", ALL_PROXY="http://127.0.0.1:9")
    for _ in range(int(views) - 1):
        subprocess.run(["swaymsg", "-s", str(next(here.glob("sway-ipc.*"))), "-q", "create_output"], check=True)
    args = ["--demo-sound", "--change", f"app.drawing={['Everyday', 'Movie'].index(drawing)}",
            "--change", f"app.screens={int(int(views) > 1)}"]
    for do in ["thing.start cube", "thing.start weather", "app.start foot sleep 600", "app.start foot sleep 600", "lean 20"]:
        args += ["--do", do]

    # the start, with --stats, which says each picture; in the first run, one before it
    # fills the driver's cache of shaders
    for n in range(2 if run == "1" else 1):
        process, said, started = desk(out, ["--stats", *args], dict(env, XDG_STATE_HOME=str(here / f"state-start-{n}")))
        first = wait_for("no first picture", process, said, lambda line: line.startswith("frame "), 15)
        time.sleep(0.3)
        end(process)

    pointer = subprocess.Popen([f"{out}/pointer"], stdin=subprocess.PIPE, text=True)
    process, said, _ = desk(out, ["--times", *args], dict(env, XDG_STATE_HOME=str(here / "state")))

    def point(line):
        pointer.stdin.write(line + "\n")
        pointer.stdin.flush()

    def pictures(since):
        return [line for _, line in said[since:] if line.startswith("thing frame:")]

    try:
        # the two terminals' pictures and the weather's feed, then a moment for them to settle
        for what, sign, count in (("no terminals", "app frame:", 2), ("no weather", "desk: feed weather: started", 1)):
            wait_for(what, process, said, lambda _: sum(line.startswith(sign) for _, line in list(said)) >= count, 10)
        time.sleep(1.5)
        # the pointer's range is all the screens side by side
        x, y, wide = GRAB[0] // int(views), GRAB[1], 240 // int(views)
        point(f"to {x} {y}")
        time.sleep(0.3)
        subprocess.run(["grim", "-o", "HEADLESS-1", f"{out}/scene-{drawing}-{views}.png"], check=False, timeout=10)
        # more stretches than are needed: the pointer is ended when there are enough pictures
        point("down")
        mark = len(said)
        for _ in range(100):
            point(f"sweep {x} {y} {wide}")
            point(f"to {x} {y}")
        until = time.monotonic() + 20
        clock = None
        while len(pictures(mark)) < PICTURES and time.monotonic() < until:
            if clock is None and len(pictures(mark)) > PICTURES // 2:
                clock = card_clock()
            time.sleep(0.05)
        found = pictures(mark)[DROPPED:PICTURES]
        if len(found) < 300:
            sys.exit(f"measure: only {len(found)} pictures: {[line for _, line in said[-8:]]}")
        status = dict(line.split(":", 1) for line in pathlib.Path(f"/proc/{process.pid}/status").read_text().splitlines())
        result = {
            "processor": [int(line.split("processor ")[1].split()[0]) for line in found],
            "card": [int(line.split("card ")[1].split()[0]) for line in found],
            "clock": clock,
            "memory": int(status["VmRSS"].split()[0]) // 1024,
            "card_memory": card_mib(process.pid),
            "start": round((first - started) * 1000),
        }
    finally:
        pathlib.Path(f"{out}/{drawing}-{views}-{run}.log").write_text("\n".join(line for _, line in said) + "\n")
        pointer.kill()
        end(process)
    pathlib.Path(f"{out}/{drawing}-{views}-{run}.json").write_text(json.dumps(result))


def hands(out, run, views):
    """A window dragged by its bar to and fro, then keys typed into it at some 17 a second: the console and three
    terminals that only sleep, nothing turning. Of each view the pictures a second and their processor time, and of
    the whole desk the share of one core."""
    here = pathlib.Path(os.environ["OMAPLANE_HEADLESS"])
    env = dict(os.environ, HOME=f"{out}/home", XDG_CACHE_HOME=f"{out}/cache", XDG_STATE_HOME=str(here / "state"))
    for _ in range(int(views) - 1):
        subprocess.run(["swaymsg", "-s", str(next(here.glob("sway-ipc.*"))), "-q", "create_output"], check=True)
    # leant as in the other rows, so that the desk draws the pointer
    args = ["--times", "--demo-sound", "--change", f"app.screens={int(int(views) > 1)}", "--do", "lean 20"]
    args += ["--do", "app.start foot sleep 600"] * 3
    pointer = subprocess.Popen([f"{out}/pointer"], stdin=subprocess.PIPE, text=True)
    process, said, _ = desk(out, args, env)

    def point(line):
        pointer.stdin.write(line + "\n")
        pointer.stdin.flush()

    def core_seconds():
        fields = pathlib.Path(f"/proc/{process.pid}/stat").read_text().rsplit(")", 1)[1].split()
        return (int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK")

    def stretch(do):
        since, used, start = len(said), core_seconds(), time.monotonic()
        do()
        took, used = time.monotonic() - start, core_seconds() - used
        by_view = {}
        for _, line in list(said)[since:]:
            if line.startswith("picture:"):
                by_view.setdefault(line.split("window ")[1], []).append(int(line.split("processor ")[1].split()[0]))
        return {"seconds": took, "core": 100 * used / took, "views": [by_view[n] for n in sorted(by_view, key=int)]}

    def drag():
        x, y, wide = BAR[0] // int(views), BAR[1], 240 // int(views)
        point(f"to {x} {y}")
        point("down")
        # the pointer's step is as many pixels as there are screens: so many more to and fros
        for _ in range(3 * int(views)):
            point(f"sweep {x} {y} {wide}")
            point(f"to {x} {y}")
        # the pointer ends when it has done all of this
        point("sleep 1")
        time.sleep(3.2)
        point("up")

    def keys():
        subprocess.run(["wtype", "-d", "58", "the quick brown fox jumps over the lazy dog " + "and on " * 2], check=True, timeout=20)

    try:
        wait_for("no terminals", process, said, lambda line: line.startswith("app frame:"), 10)
        time.sleep(2.5)
        subprocess.run(["grim", "-o", "HEADLESS-1", f"{out}/hands-{views}.png"], check=False, timeout=10)
        result = {"dragged": stretch(drag)}
        time.sleep(0.7)
        result["typing"] = stretch(keys)
    finally:
        pathlib.Path(f"{out}/hands-{views}-{run}.log").write_text("\n".join(line for _, line in said) + "\n")
        pointer.kill()
        end(process)
    pathlib.Path(f"{out}/hands-{views}-{run}.json").write_text(json.dumps(result))


def hands_table(out):
    print("\n| row, views | run | pictures/s of each view | processor us a picture, median of each | processor ms a second in all views | desk, % of a core |")
    print("|---|---|---|---|---|---|")
    for row, name in (("dragged", "window dragged"), ("typing", "typing")):
        for views in (1, 3):
            for run in (1, 2):
                r = json.loads(pathlib.Path(f"{out}/hands-{views}-{run}.json").read_text())[row]
                rate = " ".join(f"{len(v) / r['seconds']:.0f}" for v in r["views"])
                median = " ".join(f"{statistics.median(v):.0f}" for v in r["views"])
                total = sum(sum(v) for v in r["views"]) / 1000 / r["seconds"]
                print(f"| {name}, {views} | {run} | {rate} | {median} | {total:.0f} | {r['core']:.0f} |")


def middle_and_95th(values):
    return statistics.median(values), statistics.quantiles(values, n=20)[-1]


def table(out):
    print("| Drawing, views | run | pictures | processor us, median / 95th | card us, median / 95th "
          "| card MHz | memory MiB | card MiB | start ms |")
    print("|---|---|---|---|---|---|---|---|---|")
    apart = {}
    for drawing in ("Everyday", "Movie"):
        for views in (1, 3):
            for run in (1, 2):
                r = json.loads(pathlib.Path(f"{out}/{drawing}-{views}-{run}.json").read_text())
                (p, p95), (c, c95) = middle_and_95th(r["processor"]), middle_and_95th(r["card"])
                print(f"| {drawing}, {views} | {run} | {len(r['card'])} | {p:.0f} / {p95:.0f} | {c:.0f} / {c95:.0f} "
                      f"| {r['clock']} | {r['memory']} | {r['card_memory']} | {r['start']} |")
                for name, v in (("processor median", p), ("processor 95th", p95), ("card median", c),
                                ("card 95th", c95), ("memory", r["memory"]), ("card memory", r["card_memory"]),
                                ("start", r["start"])):
                    apart.setdefault((drawing, views, name), []).append(v)
    worst = {}
    for (_, _, name), (a, b) in apart.items():
        worst[name] = max(worst.get(name, 0), abs(a - b) / max(a, b) * 100)
    print("\nThe two runs differ by at most: " + ", ".join(f"{n} {v:.0f} %" for n, v in worst.items()) + ".")
    size = pathlib.Path("build/desk").stat().st_size
    build = int(pathlib.Path(f"{out}/clean-build-ms").read_text())
    print(f"Binary {size / 1e6:.2f} MB. Clean build (shaders and Blood) {build / 1000:.1f} s.")


if __name__ == "__main__":
    if sys.argv[1] == "one":
        one(*sys.argv[2:])
    elif sys.argv[1] == "hands":
        hands(*sys.argv[2:])
    else:
        table(sys.argv[2])
        hands_table(sys.argv[2])
