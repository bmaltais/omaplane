"""The scenes the check looks at: the owner's cases, films of things moving, and random ones by seed.

A scene is desk arguments (windows without a client are `--window`), no code per kind: names follow the order
the windows and things are made in (slab.1, then thing.2, ...). Places are the plane's at the home view of a
1920x1080 window, where the console stands at about x 660..1260, y 319..774; app.move gives a window's picture's
corner (its slab reaches 16 px round it and 38 above).
"""
import random

# half the side of the square a thing keeps, in half sizes (object.blood: FOOT), and a new one's half size
FOOT, HALF = 1.7, 48
SHAPES = {"cube": 1, "ball": 2, "ring": 3}


class Scene:
    def __init__(self, name, *, night=False, tilt=0, shape=None, settings=(), mirror=False):
        self.name, self.args, self.film, self.render = name, [], [], True
        # what is mirrored in faces and glass is also pictured, the desk's and Cycles'
        self.mirror = mirror
        self.count = 0
        if night:
            self.args += ["--night"]
        if tilt:
            self.args += ["--tilt", str(tilt)]
        if shape:
            # paused: a new thing has the kept shape at once, not after turning into it
            self.args += ["--change", f"cube.shape={SHAPES[shape]}", "--change", "cube.paused=1"]
        for s in settings:
            self.args += ["--change", s]

    def do(self, line):
        self.args += ["--do", line]
        return self

    def window(self, w, h, x, y, lift=False):
        self.count += 1
        name = f"slab.{self.count}"
        self.args += ["--window", f"{w} {h}"]
        if lift:
            self.do(f"app.lift {name}")
        self.do(f"app.move {name} {x} {y}")
        return name

    def thing(self, cx, cy, size=None, turn=None):
        """A thing with its middle at cx cy."""
        self.count += 1
        name = f"thing.{self.count}"
        self.do("thing.start cube")
        half = HALF
        if size:
            half = size / 2
            self.do(f"thing.size {name} {size}")
        if turn:
            self.do(f"thing.turn {name} {turn[0]} {turn[1]}")
        self.do(f"app.move {name} {round(cx - FOOT * half)} {round(cy - FOOT * half)}")
        return name

    def console(self, x=None, y=None, lift=False):
        if lift:
            self.do("app.lift console")
        if x is not None:
            self.do(f"app.move console {x} {y}")
        return self

    def drag(self, name, x, y):
        self.film.append(f"drag {name} {round(x)} {round(y)}")
        return self

    def use(self, name):
        self.film.append(f"use {name}")
        return self


def owner():
    out = []

    def scene(name, **kw):
        s = Scene(name, **kw)
        out.append(s)
        return s

    for night in (False, True):
        t = "-night" if night else ""
        scene(f"window-on-console{t}", night=night).window(420, 260, 1000, 480, lift=True)
        # the console is lifted first: a lying window could not be put where it stands
        s = scene(f"console-on-window{t}", night=night).console(lift=True)
        s.window(700, 460, 260, 420)
        s.console(760, 380)
    # on a raised window: its picture is x 140..740, y 420..800
    spots = {"middle": (440, 610), "edge": (740, 610), "corner": (750, 410)}
    for shape in ("cube", "ball", "ring"):
        for spot, (x, y) in spots.items():
            s = scene(f"{shape}-{spot}", shape=shape, night=shape == "ball" and spot == "middle")
            s.window(600, 380, 140, 420, lift=True)
            s.thing(x, y)
    for night in (False, True):
        s = scene("two-cubes" + ("-night" if night else ""), night=night)
        s.window(600, 380, 60, 500)
        s.thing(1450, 520)
        s.thing(1590, 540)
    for rest, word in ((4, "thin"), (30, "thick")):
        s = scene(f"{word}-panels", settings=[f"panel.rest={rest}"])
        s.window(420, 260, 1000, 480, lift=True)
        s.window(360, 240, 140, 500)
        s.thing(1080, 600)
    for tilt, word in ((-18, "lean-back"), (18, "lean-on"), (0, "straight")):
        s = scene(word, tilt=tilt)
        s.window(420, 260, 1000, 480, lift=True)
        s.window(360, 240, 140, 500)
        s.thing(1080, 600)
        s.thing(500, 380)
    s = scene("cube-on-console")
    s.thing(960, 560)
    s = scene("cube-beside-console-night", night=True)
    s.thing(1360, 540)
    # a thing and a floating window beside the console's glass: what is mirrored in it, by night, leaning, by day
    for word, night, tilt in (("night", True, 0), ("lean", True, 25), ("day", False, 0)):
        s = scene(f"glass-{word}", night=night, tilt=tilt, settings=["cube.paused=1"], mirror=True)
        s.window(300, 220, 310, 520, lift=True)
        s.thing(1340, 600)
    # a window resting at a slant: its lower edge on the console's front, its middle, its back, over its side
    for name, x, y in (("front", 750, 440), ("middle", 750, 380), ("back", 750, 300), ("side", 1000, 420)):
        scene(f"slant-{name}").window(420, 260, x, y, lift=True)
    scene("slant-front-night", night=True).window(420, 260, 750, 440, lift=True)
    s = scene("slant-cube")
    s.window(420, 260, 750, 440, lift=True)
    s.thing(900, 560)
    s = scene("window-over-window")
    s.window(560, 380, 60, 420)
    s.window(420, 260, 360, 560, lift=True)
    return out


def films():
    """Moving: every frame is tested for one object in another, nothing is rendered."""
    out = []

    def film(name, **kw):
        s = Scene(name, **kw)
        s.render = False
        out.append(s)
        return s

    s = film("film-window-over-console")
    w = s.window(420, 260, 100, 500)
    s.drag(w, 760, 420).drag(w, 1400, 300).drag(w, 100, 500)
    s = film("film-window-lands-on-console")
    w = s.window(420, 260, 100, 500)
    s.drag(w, 900, 620)
    s = film("film-console-over-window")
    s.window(700, 460, 100, 420)
    s.drag("console", 300, 400).drag("console", 660, 319)
    s = film("film-cube-across")
    w = s.window(500, 320, 100, 500, lift=True)
    t = s.thing(1500, 300)
    s.drag(t, 1180, 540).drag(t, 700, 540).drag(t, 300, 600).drag(t, 1500, 300)
    s = film("film-cube-across-lying")
    w = s.window(500, 320, 100, 500)
    t = s.thing(1500, 650)
    s.drag(t, 300, 600).drag(t, 900, 200)
    s = film("film-window-with-rider")
    w = s.window(500, 320, 100, 500)
    s.thing(400, 640)
    s.drag(w, 800, 400).drag(w, 1350, 700)
    s = film("film-trade-of-places")
    a = s.window(500, 320, 120, 500)
    s.window(420, 280, 360, 580, lift=True)
    s.use(a)
    s = film("film-trade-with-cube")
    a = s.window(500, 320, 120, 500)
    b = s.window(420, 280, 360, 580, lift=True)
    s.thing(700, 700)
    s.use(a).use(b)
    s = film("film-trade-with-console").console(lift=True)
    s.window(700, 460, 260, 420)
    s.console(760, 380)
    s.use("slab.1").use("console")
    return out


def random_scene(seed):
    r = random.Random(seed)
    night = r.random() < 0.3
    tilt = r.choice([0, 0, 0, -18, 18])
    shape = r.choice(["cube", "cube", "ball", "ring"])
    settings = [f"panel.rest={r.choice([4, 30])}"] if r.random() < 0.2 else []
    s = Scene(f"random-{seed}", night=night, tilt=tilt, shape=shape, settings=settings)
    spots = []
    if r.random() < 0.2:
        s.console(r.randint(300, 1100), r.randint(300, 500), lift=r.random() < 0.6)
    for _ in range(r.randint(1, 3)):
        w, h = r.randint(240, 620), r.randint(160, 400)
        # mostly near the console, where they meet
        x, y = r.randint(120, 1700 - w), r.randint(180, 940 - h)
        s.window(w, h, x, y, lift=r.random() < 0.6)
        spots.append((x, y, w, h))
    for _ in range(r.randint(0, 3)):
        if spots and r.random() < 0.6:
            x, y, w, h = r.choice(spots)
        else:
            x, y, w, h = 660, 360, 600, 410
        # on a face, on its edge, or a little off it
        cx = r.choice([x, x + w, x + r.randint(0, w), x - 90, x + w + 90])
        cy = r.choice([y, y + h, y + r.randint(0, h)])
        size = r.choice([None, None, 60, 150])
        turn = (r.randint(-160, 160), r.randint(-160, 160))
        s.thing(min(max(cx, 130), 1780), min(max(cy, 150), 930), size=size, turn=turn)
    return s


def all_scenes(randoms, seed):
    return owner() + [random_scene(seed + i) for i in range(randoms)] + films()
