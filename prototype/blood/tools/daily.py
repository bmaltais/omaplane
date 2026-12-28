#!/usr/bin/env python3
"""daily.py PART OUT: one part of tools/daily.sh, inside a hidden session (tools/headless.sh).
  sight  test windows: callbacks only in sight (a menu counts), keys reach a window out of sight
  video  mpv with a 1080p60 film beside a terminal: straight, leaning, moving, out of sight and back
  web    Chromium: the film in a page, a long page scrolled, input to picture, typing, a menu, out of sight
It prints what it measured; the bounds that fail it are wide, for a shared machine. A test tool."""
import glob, os, re, subprocess, sys, threading, time

sys.dont_write_bytecode = True
part, out = sys.argv[1], sys.argv[2]
here = os.path.dirname(os.path.abspath(__file__))
os.chdir(os.path.dirname(here))
# in the session's own folder, gone with it: a browser's profile holds symbolic links, which a Blood package
# (build/ is inside one) may not
home = os.environ["XDG_RUNTIME_DIR"] + "/home"
os.makedirs(home, exist_ok=True)
os.environ.update(HOME=home, XDG_CONFIG_HOME=f"{home}/.config", XDG_CACHE_HOME=f"{home}/.cache")
failed = []
lines = []  # (when, what the desk said)
desk = pointer = None


def say(*words):
    print(f"{part}:", *words, flush=True)


def check(ok, what):
    if not ok:
        failed.append(what)
        say("FAILED:", what)


def start(*apps, do=()):
    global desk, pointer
    args = ["build/desk", "--stats", "--times"]
    for a in apps:
        args += ["--app", a]
    for d in do:
        args += ["--do", d]
    desk = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")

    def read():
        for line in desk.stdout:
            lines.append((time.monotonic(), line.rstrip("\n")))

    threading.Thread(target=read, daemon=True).start()
    pointer = subprocess.Popen([f"{out}/pointer"], stdin=subprocess.PIPE, text=True)


def point(*commands):
    for c in commands:
        pointer.stdin.write(c + "\n")
        pointer.stdin.flush()
        time.sleep(0.04)


def keys(*args):
    # after the new keyboard has been taken in
    subprocess.run(["wtype", "-s", "150", *args], check=True, timeout=10)


def shot(name):
    subprocess.run(["grim", f"{out}/{part}-{name}.png"], check=True, timeout=10)


def wait(what, ready, seconds=30):
    end = time.monotonic() + seconds
    while not ready():
        if time.monotonic() > end or desk.poll() is not None:
            tail = [line[:200] for _, line in lines if line.startswith(("apps:", "plane:"))][-2:]
            shot("failed")
            raise SystemExit(f"{part}: FAILED: waited for {what}: {tail}")
        time.sleep(0.05)


def last(start_of_line):
    for _, line in reversed(lines):
        if line.startswith(start_of_line):
            return line
    return ""


def app_frames(since):
    return [(t, line) for t, line in lines if t >= since and line.startswith("app frame:")]


def used():
    """Processor seconds so far of the desk and of everything it started."""
    stats = {}
    for d in glob.glob("/proc/[0-9]*"):
        try:
            with open(d + "/stat") as f:
                fields = f.read().rsplit(") ", 1)[1].split()
        except OSError:
            continue
        stats[int(d[6:])] = (int(fields[1]), (int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK"))

    def under(pid):
        while pid in stats and pid > 1:
            pid = stats[pid][0]
            if pid == desk.pid:
                return True
        return False

    return stats[desk.pid][1], sum(c for pid, (_, c) in stats.items() if under(pid))


def measure(name, seconds, during=None):
    """New pictures of apps a second while `during` runs; says it with processor use and our card time."""
    a, before = time.monotonic(), used()
    during(seconds) if during else time.sleep(seconds)
    b, after = time.monotonic(), used()
    frames = app_frames(a)
    card = sorted(int(re.search(r"card (\d+) us", line).group(1)) for _, line in frames) or [0]
    sent = sum(int(re.search(r"(\d+) bytes", line).group(1)) for _, line in frames)
    rate = len(frames) / (b - a)
    say(f"{name}: {rate:.0f} new app pictures/s; processor desk {100 * (after[0] - before[0]) / (b - a):.0f} %, "
        f"apps {100 * (after[1] - before[1]) / (b - a):.0f} %; our card time {card[len(card) // 2]} us a frame; "
        f"{sent} bytes copied")
    return rate


def latency(name, act, before=None, times=6, lead=0.0):
    """From an input to the next new picture of an app, ms (to the frame handed to the screen)."""
    got = []
    for i in range(times):
        time.sleep(0.4)
        if before:
            before(i)
        t0 = time.monotonic() + lead
        act(i)
        while time.monotonic() < t0 + 1.0:
            after = [t for t, _ in app_frames(t0)]
            if after:
                got.append(1000 * (after[0] - t0))
                break
            time.sleep(0.001)
    got.sort()
    check(len(got) == times, f"{name}: a picture after {len(got)} of {times} inputs")
    if got:
        say(f"{name}: to picture {got[len(got) // 2]:.0f} ms (middle), {got[-1]:.0f} ms (worst)")


def pan(key, steps):
    keys(*["-M", "ctrl", "-k", key, "-m", "ctrl", "-s", "20"] * steps)


def menus():
    found = re.findall(r"menus (\d+)", last("apps:"))
    return sum(int(n) for n in found)


def sight():
    logs = [f"{out}/sight-{n}.log" for n in ("near", "menu", "far")]
    for path in logs:
        open(path, "w").close()
    start(*[f"python3 -I {here}/sight.py {mode} {path}" for mode, path in zip(("plain", "menu", "plain"), logs)],
          do=["app.move slab.1 1400 200", "app.move slab.2 3000 500", "app.move slab.3 3000 100", "view.set 960 540"])

    def count(i, word="frame"):
        with open(logs[i]) as f:
            return sum(line.startswith(word) for line in f)

    def over(seconds=1.0):
        a = [count(i) for i in range(3)]
        time.sleep(seconds)
        return [count(i) - n for i, n in enumerate(a)]

    wait("the near window drawing", lambda: count(0) > 5 and count(1) > 5)
    time.sleep(1.0)
    near, menu, far = over()
    say(f"callbacks a second: in the window {near}, outside with a menu inside {menu}, outside {far}")
    check(near > 20 and menu > 20 and far == 0, "callbacks by what is in sight")
    # the keys to the near window, then zoom in about a far point until it is gone
    point("to 1500 275", "down", "up")
    time.sleep(0.5)
    point("to 5 1000", *["wheel 1"] * 14)
    time.sleep(1.5)
    near = over()[0]
    typed = count(0, "key")
    keys("-k", "a")
    time.sleep(0.5)
    say(f"the same window out of sight: {near} callbacks a second, keys heard {count(0, 'key') - typed}")
    check(near == 0 and count(0, "key") > typed, "out of sight: no callbacks, keys reach it")
    point(*["wheel -1"] * 14)
    time.sleep(1.0)
    shot("back")
    near = over()[0]
    say(f"back in sight: {near} callbacks a second")
    check(near > 20, "callbacks go on")


def video():
    counts = f"{out}/video-counts.txt"
    open(counts, "w").close()
    start("foot -W 80x28",
          f"{here}/ours.sh mpv --no-config --vo=gpu-next --gpu-context=waylandvk --ao=null --hwdec=auto-safe "
          f"--loop-file=inf --autofit=960x540 --script={here}/counts.lua --script-opts=counts={counts} {out}/v.mp4",
          do=["app.move slab.1 2080 290", "app.move slab.2 2880 270", "view.set 3000 540"])

    def now():
        with open(counts) as f:
            found = f.read().split("\n")[:-1]
        return dict(kv.split("=") for kv in found[-1].split()) if found else {}

    def film(name, seconds, during=None, least=30):
        a = now()
        rate = measure(name, seconds, during)
        b = now()
        say(f"{name}: mpv at {a['t']} then {b['t']} s of the film; dropped {int(b['drop']) - int(a['drop'])}, "
            f"decoder {int(b['dec']) - int(a['dec'])}, late {int(b['late']) - int(a['late'])} ({b['hwdec']})")
        check(a["t"] != b["t"], f"{name}: the film does not go on")
        check(rate >= least if least else rate < 0.5, f"{name}: {rate:.0f} pictures a second")

    wait("mpv playing", lambda: float(now().get("t", -1)) >= 1.0)
    time.sleep(0.5)
    film("straight", 2)
    shot("straight")
    keys("-k", "space")
    time.sleep(0.8)
    film("leaning", 2)
    shot("leaning")
    keys("-k", "space")
    time.sleep(0.8)

    def move(seconds):
        steps = ["o", "e", "r", "l", "r", "e", "i", "k"]
        end, n = time.monotonic() + seconds, 0
        while time.monotonic() < end:
            keys("-k", steps[n % len(steps)])
            n += 1
            if n == 2:
                shot("moving")

    film("moving", 2, move)
    keys("-k", "Escape")
    pan("Right", 65)
    time.sleep(1.0)
    film("out of sight", 2, least=0)
    pan("Left", 65)
    time.sleep(0.3)
    shot("back")
    film("back", 2)


def web():
    start(f"{here}/ours.sh /usr/sbin/chromium --ozone-platform=wayland --user-data-dir={home}/profile "
          "--no-first-run --no-default-browser-check --password-store=basic --mute-audio "
          "--disable-background-networking --disable-component-update --disable-sync --proxy-server=127.0.0.1:9 "
          "--autoplay-policy=no-user-gesture-required --window-size=1280,900 "
          "--enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoDecodeLinuxZeroCopyGL "
          f"file://{out}/page.html",
          do=["app.move slab.1 2160 100", "view.set 2520 560"])

    def title():
        found = re.search(r"title=(.*?) - Chromium", last("plane:"))
        return found.group(1) if found else ""

    def quality():
        return dict(kv.split("=") for kv in title().split() if "=" in kv)

    wait("the video in the page", lambda: int(quality().get("frames", 0)) > 60)
    a, t = quality(), time.monotonic()
    rate = measure("video in a page", 3)
    time.sleep(1.0)
    b = quality()
    say(f"video in a page: {int(b['frames']) - int(a['frames'])} frames in {time.monotonic() - t:.1f} s, "
        f"{int(b['drop']) - int(a['drop'])} dropped by Chromium, page {b['fps']} frames/s")
    check(rate >= 25, f"the video in the page: {rate:.0f} pictures a second")
    shot("video")
    point("to 980 600", "down", "up")
    keys("-k", "F2")
    wait("the video gone", lambda: title() == "quiet")
    time.sleep(0.5)

    def scroll(seconds):
        end, n = time.monotonic() + seconds, 0
        while time.monotonic() < end:
            point("wheel %d" % (-1 if n // 25 % 2 == 0 else 1))
            n += 1

    check(measure("scrolling", 2.5, scroll) >= 25, "scrolling")
    time.sleep(0.8)
    latency("wheel notch", lambda i: point("wheel %d" % (-1 if i % 2 == 0 else 1)))
    point("to 790 188", "down", "up")
    time.sleep(0.5)
    # wtype waits 150 ms for its keyboard to be taken in, which is not ours
    latency("key", lambda i: keys("-k", "a"), lead=0.15)
    # the title ends with "aaaaaand": six a's are the latency samples above, then what is typed here
    # not starting with a space: wtype numbers its keys as they come, and the first is Escape's number
    keys("-d", "20", "nd quick brown fox")
    wait("the typed text", lambda: title() == "typed=aaaaaand_quick_brown_fox", 10)
    say("typed:", title()[6:])
    shot("typed")
    point("to 1015 184", "down", "up")
    wait("the menu", lambda: menus() == 1, 10)
    time.sleep(0.4)
    shot("menu")
    keys("-k", "Escape")
    wait("the menu gone", lambda: menus() == 0, 10)
    say("a menu opens on the slab and closes")
    # out of sight by zooming about a far point: the keys stay with it
    point("to 790 188", "down", "up", "to 5 1000", *["wheel 1"] * 14)
    time.sleep(1.5)
    check(measure("out of sight", 2) < 0.5, "pictures out of sight")
    keys("zz")
    wait("keys out of sight", lambda: "zz" in title(), 10)
    say("keys typed out of sight arrive")
    point(*["wheel -1"] * 14)
    time.sleep(0.5)
    shot("back")


try:
    {"sight": sight, "video": video, "web": web}[part]()
    complaints = [line for _, line in lines if re.search(r"VUID-|SYNC-|Validation (Error|Warning)", line)]
    check(not complaints, f"validation messages: {complaints[:2]}")
    check(desk.poll() is None, "the desk ended")
finally:
    if pointer:
        pointer.kill()
    if desk:
        desk.terminate()
        try:
            desk.wait(10)
        except subprocess.TimeoutExpired:
            desk.kill()
    with open(f"{out}/{part}-desk.log", "w") as f:
        f.write("\n".join(line for _, line in lines))
if not failed:
    say("ok")
sys.exit(1 if failed else 0)
