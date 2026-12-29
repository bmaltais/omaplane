#!/usr/bin/env python3
"""daily.py PART OUT: one part of tools/daily.sh, inside a hidden session (tools/headless.sh).
  sight  test windows: callbacks only in sight (a menu counts), keys reach a window out of sight
  video  mpv with a 1080p60 film beside a terminal: straight, leaning, moving, out of sight and back
  web    Chromium: the film in a page, a long page scrolled, input to picture, typing, a menu, out of sight,
         filling the view and back
  cover  mpv under the search, beside the glowing cube, then filling a leaning view under the lying pointer
  close  mpv and vkcube filled and put back, covered and uncovered, gone to by the search from out of view,
         closed by the title bar and out of view
  covered  an app ends under the large one, which then closes
  readme   ./start.sh, then Chromium by the search, and it and mpv by the command line, as the README says
It prints what it measured; the bounds that fail it are wide, for a shared machine. A test tool."""
import glob, os, re, shutil, subprocess, sys, threading, time

sys.dont_write_bytecode = True
part, out = sys.argv[1], sys.argv[2]
here = os.path.dirname(os.path.abspath(__file__))
os.chdir(os.path.dirname(here))
# in the session's own folder, gone with it: a browser's profile holds symbolic links, which a Blood package
# (build/ is inside one) may not
# start.sh builds, which wants the packages it has (nothing is fetched)
os.environ.setdefault("BLOOD_PKG_CACHE", os.path.expanduser("~/.cache/blood/v1/pkgs"))
home = os.environ["XDG_RUNTIME_DIR"] + "/home"
os.makedirs(home, exist_ok=True)
# the compiler stays where it is when HOME moves
os.environ.setdefault("OMAPLANE_BLOOD", os.path.expanduser("~/.local/share/omaplane-blood"))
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


def start(*apps, do=(), program="build/desk"):
    global desk, pointer
    args = [program, "--demo-sound", "--stats", "--times"]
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


def stop():
    if pointer:
        pointer.kill()
    if desk:
        desk.terminate()
        try:
            desk.wait(10)
        except subprocess.TimeoutExpired:
            desk.kill()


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


# no page of the web is reached, and nothing is heard
OFFLINE = ("--no-first-run --no-default-browser-check --password-store=basic --mute-audio "
           "--disable-background-networking --disable-component-update --disable-sync --proxy-server=127.0.0.1:9")


def web():
    start(f"{here}/ours.sh /usr/sbin/chromium --ozone-platform=wayland --user-data-dir={home}/profile {OFFLINE} "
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
    filled_and_back("chromium", 1, 20)
    time.sleep(0.5)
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


def on_line(app):
    """The app's slab as the last `apps:` line has it: size, place and where its corners are seen; or None."""
    found = re.search(rf"\| {app} (\d+)x(\d+) at (-?\d+),(-?\d+) menus \d+ seen((?: -?[\d.]+,-?[\d.]+){{4}})",
                      last("apps:"))
    if not found:
        return None
    w, h, x, y = (int(n) for n in found.groups()[:4])
    corners = [tuple(float(n) for n in c.split(",")) for c in found.group(5).split()]
    return {"size": (w, h), "place": (x, y), "corners": corners}


def click(x, y):
    point(f"to {x:.0f} {y:.0f}", "down", "up")


def large():
    found = re.search(r" large=slab\.(\d+)", last("plane:"))
    return int(found.group(1)) if found else 0


def fill(app):
    """Its bar's key that fills the view: left of the close key, at the right end (straight, zoom 1)."""
    x, y = on_line(app)["corners"][1]
    click(x - 38, y - 20)
    wait(f"slab.{app} large", lambda: large() == app and on_line(app)["size"] == (1888, 1026), 15)


def put_back(app, was):
    time.sleep(0.6)  # the flight there
    click(1866, 18)
    wait(f"slab.{app} back", lambda: large() == 0 and on_line(app) and on_line(app)["size"] == was["size"], 15)
    time.sleep(0.6)


def filled_and_back(name, app, least):
    """Fills the view and puts back: the app's picture gets each size, the slab its place."""
    was = on_line(app)
    fill(app)
    time.sleep(1.0)
    shot(f"{name}-large")
    if least:
        rate = measure(f"{name} filling the view", 1.5)
        check(rate >= least, f"{name} filling the view: {rate:.0f} pictures a second")
    put_back(app, was)
    now = on_line(app)
    check(now["place"] == was["place"], f"{name} put back at {now['place']}, was {was['place']}")
    say(f"{name}: {was['size']} to 1888x1026 and back to its place")


def processes():
    """The programs started under the desk and still there, as their command lines."""
    found = {}
    for d in glob.glob("/proc/[0-9]*"):
        try:
            with open(d + "/stat") as f:
                parent = int(f.read().rsplit(") ", 1)[1].split()[1])
            with open(d + "/cmdline", "rb") as f:
                found[int(d[6:])] = (parent, f.read())
        except OSError:
            continue

    def under(pid):
        while pid in found:
            pid = found[pid][0]
            if pid == desk.pid:
                return True
        return False

    return {pid: line for pid, (_, line) in found.items() if under(pid)}


def running(word):
    return [pid for pid, line in processes().items() if word in line]


def search(words):
    """The search, also while an app has the keys, and its first row taken."""
    keys("-M", "logo", "-k", "space", "-m", "logo")
    wait("the search", lambda: last("front:").startswith("front: shown true"), 10)
    keys("-d", "20", words)
    time.sleep(0.3)
    row = next((line for _, line in reversed(lines) if line.startswith("search: ") and ", chosen " in line), "")
    keys("-k", "Return")
    wait("the search gone", lambda: last("front:").startswith("front: shown false"), 10)
    return row


def things_frames(since):
    return sum(1 for t, line in lines if t >= since and line.startswith("thing frame:"))


def film_app(counts, extra="", size="960x540"):
    return (f"{here}/ours.sh mpv --no-config --vo=gpu-next --gpu-context=waylandvk --ao=null --hwdec=auto-safe "
            f"--cursor-autohide=no "
            f"--loop-file=inf --autofit={size} --script={here}/counts.lua --script-opts=counts={counts} {extra} "
            f"{out}/v.mp4")


def readme():
    """The README's advice as it is written. Only what `mpv` and `chromium` are on this PATH is ours: the player
    on our socket with a named output and no sound, the browser without network in a scratch profile."""
    bin_, apps = f"{home}/bin", f"{home}/.local/share/applications"
    for folder in (bin_, apps, f"{home}/no-data", f"{home}/.config"):
        os.makedirs(folder, exist_ok=True)
    # read by the system's own chromium script too, should a start ever pass the one below by
    with open(f"{home}/.config/chromium-flags.conf", "w") as f:
        f.write("\n".join(OFFLINE.split()) + "\n")
    for name, line in (("mpv", "/usr/sbin/mpv --vo=gpu-next --gpu-context=waylandvk --ao=null"),
                       ("chromium", f"/usr/sbin/chromium {OFFLINE} --user-data-dir={home}/.config/chromium")):
        with open(f"{bin_}/{name}", "w") as f:
            f.write(f'#!/usr/bin/env bash\nexport XDG_DATA_DIRS=/usr/local/share:/usr/share\n'
                    f'exec {here}/ours.sh {line} "$@"\n')
        os.chmod(f"{bin_}/{name}", 0o755)
        shutil.copy(f"/usr/share/applications/{name}.desktop", apps)
    # only these two are installed, as far as the search can see; the card's driver is still found
    for kind in ("vulkan", "icons"):
        os.symlink(f"/usr/share/{kind}", f"{home}/no-data/{kind}")
    os.environ.update(PATH=f"{bin_}:{os.environ['PATH']}", XDG_DATA_DIRS=f"{home}/no-data")

    def opened(app_id, name):
        wait(f"{name}'s window", lambda: re.search(rf"running at=\S+ size=\d+x\d+ app_id={app_id} ", last("plane:")), 30)
        time.sleep(1.5)

    start(program="./start.sh")
    wait("the desk", lambda: last("socket "), 40)
    time.sleep(0.5)
    # (mpv has no row on Omarchy, whose launcher hides it: the README starts it by command line)
    row = search("chromium")
    opened("chromium", "chromium")
    say(f"Super+Space, 'chromium', Enter: {row.split(' | ')[0][8:]}: a window on a slab")
    shot("searched")
    stop()
    # by the command line, a film and a browser of its own
    lines.clear()
    start(f"mpv {out}/v.mp4", "chromium --user-data-dir=$HOME/.local/state/omaplane/chromium", program="./start.sh")
    wait("the desk", lambda: last("socket "), 40)
    opened("mpv", "mpv")
    opened("chromium", "chromium")
    rate = measure("started by the command line", 2)
    check(rate >= 25, f"the film: {rate:.0f} pictures a second")
    check(os.path.isdir(f"{home}/.local/state/omaplane/chromium/Default"), "the browser's own profile")
    shot("command-line")


def cover():
    counts = f"{out}/cover-counts.txt"
    open(counts, "w").close()
    start("foot -W 80x28", film_app(counts),
          do=["app.move slab.1 2080 290", "app.move slab.2 2880 270", "view.set 3000 540"])

    def film_at():
        with open(counts) as f:
            found = f.read().split("\n")[:-1]
        return float(dict(kv.split("=") for kv in found[-1].split()).get("t", -1)) if found else -1

    def film(name, seconds=2, least=45):
        a = film_at()
        rate = measure(name, seconds)
        check(film_at() != a, f"{name}: the film does not go on")
        check(rate >= least, f"{name}: {rate:.0f} pictures a second")

    wait("mpv playing", lambda: film_at() >= 1.0 and on_line(2))
    time.sleep(0.5)
    film("beside a terminal")
    keys("-k", "slash")
    wait("the search", lambda: last("front:").startswith("front: shown true"), 10)
    time.sleep(0.5)
    film("under the search")
    shot("search")
    keys("-k", "Escape")
    wait("the search gone", lambda: last("front:").startswith("front: shown false"), 10)
    time.sleep(0.5)
    # the glowing cube beside the film: both keep their pace
    search("glowing cube")
    wait("the cube", lambda: "title=Glowing cube" in last("plane:"), 10)
    time.sleep(1.0)
    a = time.monotonic()
    film("beside the glowing cube", 3)
    turns = things_frames(a) / (time.monotonic() - a)
    cost = sorted(int(re.search(r"card (\d+) us", line).group(1)) for t, line in lines
                  if t >= a and line.startswith("thing frame:")) or [0]
    say(f"the cube: {turns:.0f} frames a second, our card time {cost[len(cost) // 2]} us a frame")
    check(turns >= 40, f"the cube beside a film: {turns:.0f} frames a second")
    shot("cube")
    # large, leaning, the pointer lying on it
    fill(2)
    time.sleep(1.0)
    film("filling the view")
    keys("-M", "ctrl", "-k", "Escape", "-m", "ctrl", "-s", "100", "-k", "space")
    time.sleep(0.8)
    point("to 900 560", "to 960 500")
    wait("the pointer lying", lambda: last("pointer:").startswith("pointer: lying"), 10)
    check(large() == 2, "leaning put the large app back")
    film("large, leaning, pointed at")
    check(last("pointer:").startswith("pointer: lying") and "nothing" not in last("pointer:"), last("pointer:"))
    shot("leaning")
    for i in range(20):
        point(f"to {700 + 25 * i} {450 + 8 * i}")
    film("large, leaning, after the pointer moved", 1)


def close():
    counts = f"{out}/close-counts.txt"
    open(counts, "w").close()
    # the cube lies wholly inside the terminal's window when that fills the view
    start("foot -W 80x28", film_app(counts, "--pause --start=3", "640x360"), "vkcube --wsi wayland --width 300 --height 300",
          do=["app.move slab.1 1400 290", "app.move slab.2 3000 290", "app.move slab.3 2200 290", "view.set 2200 600"])

    def pictures_on(app):
        """Colours in the middle of the app's slab: a film's picture has many, nothing has one."""
        c = on_line(app)["corners"]
        x, y = (c[0][0] + c[2][0]) / 2, (c[0][1] + c[2][1]) / 2
        subprocess.run(["grim", "-g", f"{x - 100:.0f},{y - 60:.0f} 200x120", f"{out}/close-part.png"], check=True, timeout=10)
        return int(subprocess.run(["magick", f"{out}/close-part.png", "-format", "%k", "info:"], capture_output=True,
                                  text=True, timeout=10).stdout)

    wait("the three", lambda: on_line(1) and on_line(2) and on_line(3) and on_line(2)["size"] == (640, 360), 30)
    time.sleep(1.5)
    for name, app, least in (("mpv", 2, 0), ("vkcube", 3, 30)):
        search(name)
        time.sleep(0.8)
        filled_and_back(name, app, least)
    check(measure("vkcube in view", 1) >= 30, "vkcube in view")
    # wholly under an app that fills the view it is out of sight, and wakes when uncovered
    search("foot")
    time.sleep(0.8)
    was = on_line(1)
    fill(1)
    time.sleep(1.0)
    under = measure("under the large terminal", 1.5)
    check(under < 1, f"an app under the large one still draws: {under:.0f} pictures a second")
    put_back(1, was)
    awake = measure("uncovered", 1)
    check(awake >= 30, f"the uncovered app does not wake: {awake:.0f} pictures a second")
    # the search goes to an app out of view: its picture is there at once
    keys("-M", "ctrl", "-k", "Escape", "-m", "ctrl")
    pan("Right", 65)
    time.sleep(1.0)
    check(measure("all out of view", 1) < 1, "out of view they still draw")
    row = search("mpv")
    say("the search's row:", row[:120])
    there = time.monotonic()
    wait("the view on it", lambda: on_line(2) and on_line(2)["corners"][0][0] >= 0 and on_line(2)["corners"][2][0] <= 1920, 10)
    colours = pictures_on(2)
    say(f"gone to the film out of view: {colours} colours in its slab {1000 * (time.monotonic() - there):.0f} ms after the view began to show it")
    check(colours > 50, f"the film's picture is not there: {colours} colours")
    shot("gone-to")
    search("vkcube")
    a = time.monotonic()
    wait("vkcube drawing again", lambda: len(app_frames(a + 0.3)) > 5, 5)
    # closed from its title bar
    time.sleep(0.6)
    x, y = on_line(3)["corners"][1]
    click(x - 12, y - 20)
    wait("vkcube closed", lambda: not on_line(3) and not running(b"vkcube"), 10)
    say("closed by its title bar, a picture on the card")
    shot("closed")
    # closed while out of view: the keys stay with it, the search closes it
    search("mpv")
    time.sleep(0.8)
    point("to 5 1000", *["wheel 1"] * 14)
    time.sleep(1.5)
    check(not (on_line(2)["corners"][0][0] < 1920 and on_line(2)["corners"][1][0] > 0 and
               on_line(2)["corners"][0][1] < 1080 and on_line(2)["corners"][2][1] > 0), "the film is still in view")
    search("close this")
    wait("mpv closed out of view", lambda: not on_line(2) and not running(b"v.mp4"), 10)
    say("closed out of view")


def close_covered():
    start("foot -W 80x28", "vkcube --wsi wayland",
          do=["app.move slab.1 2080 290", "app.move slab.2 2880 270", "view.set 3000 540"])
    wait("both", lambda: on_line(1) and on_line(2), 30)
    time.sleep(1.5)
    was = on_line(1)
    fill(1)
    time.sleep(1.0)
    # it ends while covered
    for pid in running(b"vkcube"):
        os.kill(pid, 15)
    wait("the covered app gone", lambda: not on_line(2), 10)
    check(large() == 1, "the large app was put back by another's end")
    time.sleep(0.5)
    # and the large one, covering nothing now, closes from its bar
    click(1892, 18)
    wait("the large one closed", lambda: not on_line(1) and large() == 0, 10)
    time.sleep(0.8)
    shot("after")
    say("an app ends while covered; the large one closes from its bar")


try:
    {"sight": sight, "video": video, "web": web, "cover": cover, "close": close, "covered": close_covered, "readme": readme}[part]()
    complaints = [line for _, line in lines if re.search(r"VUID-|SYNC-|Validation (Error|Warning)", line)]
    check(not complaints, f"validation messages: {complaints[:2]}")
    check(desk.poll() is None, "the desk ended")
finally:
    stop()
    with open(f"{out}/{part}-desk.log", "w") as f:
        f.write("\n".join(line for _, line in lines))
if not failed:
    say("ok")
sys.exit(1 if failed else 0)
