#!/usr/bin/env python3
"""rogue_card.py MODE LOG: an app on the card that breaks the rules, against a server that takes dmabufs. A test
tool.
  rules   every case below on a connection of its own: the server refuses it or ends only that client, with the
          protocol's code, and takes the next connection
  refuse  two apps with a window that end: one for a broken rule (once LOG.go is there), one for a buffer the card
          refuses
  churn   300 pictures, each a new wl_buffer with explicit sync, the old one destroyed: LOG says `warm` after
          the first 100, then it waits for the file LOG.go and says `churned` when all were shown"""
import os, sys, time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import card
import wire
from wire import bind, events, new, send

W, H = 320, 200
mode, log = sys.argv[1], sys.argv[2]
SOCKET = os.environ.get("OMAPLANE_SOCKET") or os.environ["WAYLAND_DISPLAY"]
ARGB8888, NV12 = 0x34325241, 0x3231564E

# zwp_linux_buffer_params_v1's errors, and wp_linux_drm_syncobj's
ALREADY_USED, PLANE_IDX, PLANE_SET, INCOMPLETE, FORMAT, DIMENSIONS, BOUNDS, BUFFER = range(8)
SURFACE_EXISTS, TIMELINE, NO_SURFACE, UNSUPPORTED, NO_BUFFER, NO_ACQUIRE, NO_RELEASE, CLASH = 0, 1, 1, 2, 3, 4, 5, 6


def say(*words):
    with open(log, "a") as out:
        print(*words, file=out)


class App:
    """A connection with the card's objects bound."""

    def __init__(self):
        wire.reset()
        wire.connect(SOCKET)
        self.compositor, self.wm = bind("wl_compositor", 4), bind("xdg_wm_base", 2)
        self.dmabuf = bind("zwp_linux_dmabuf_v1", 3)
        self.offered = card.modifiers(self.dmabuf)

    def buffer(self, w=W, h=H):
        return card.Buffer(gl, w, h, self.offered)

    def params(self):
        p = new()
        send(self.dmabuf, 1, p)
        return p

    def add(self, p, fd, plane=0, offset=0, stride=W * 4, modifier=None):
        m = self.offered[0] if modifier is None else modifier
        send(p, 1, plane, offset, stride, m >> 32, m, fd=fd)

    def immed(self, p, w=W, h=H, fourcc=card.XRGB8888, flags=0):
        i = new()
        send(p, 3, i, w, h, fourcc, flags)
        return i

    def of(self, b, **said):
        """A params object with the plane of `b`, or with what is said in its place."""
        p = self.params()
        given = dict(stride=b.stride, modifier=b.modifier)
        given.update(said)
        self.add(p, given.pop("fd", b.fd), **given)
        return p

    def manager(self):
        return bind("wp_linux_drm_syncobj_manager_v1", 1)


def made(app, b, **said):
    """create_immed with the plane of `b` and what is said in its place: w h fourcc flags go to the create."""
    create = {k: said.pop(k) for k in ("w", "h", "fourcc", "flags") if k in said}
    create.setdefault("w", b.w)
    create.setdefault("h", b.h)
    return app.immed(app.of(b, **said), **create)


def sized(**said):
    return lambda app: made(app, app.buffer(), **said)


def plane_twice(app):
    b = app.buffer()
    app.add(app.of(b), b.fd, stride=b.stride, modifier=b.modifier)


def plane_gap(app):
    b = app.buffer()
    app.immed(app.of(b, plane=1))


def two_planes(app):
    b = app.buffer()
    p = app.of(b)
    app.add(p, b.fd, plane=1, stride=b.stride, modifier=b.modifier)
    app.immed(p)


def used_twice(app):
    p = app.of(app.buffer())
    app.immed(p)
    app.immed(p)


def used_then_added(app):
    b = app.buffer()
    p = app.of(b)
    app.immed(p)
    app.add(p, b.fd, plane=1)


def not_a_dmabuf(app):
    fd = os.memfd_create("rogue")
    os.ftruncate(fd, W * 4 * H)
    app.immed(app.of(app.buffer(), fd=fd))
    os.close(fd)


def timeline_of_nothing(app):
    fd = os.memfd_create("rogue")
    send(app.manager(), 2, new(), fd=fd)
    os.close(fd)


def synced(acquire=None, release=None, attach=True, shm=False, twice=False):
    """A commit of a surface with a sync object that carries what is said: each point is (timeline, value),
    timeline 0 or 1."""

    def case(app):
        manager = app.manager()
        window = card.Window(app.compositor, app.wm)
        sync = new()
        send(manager, 1, sync, window.surface)
        if twice:
            send(manager, 1, new(), window.surface)
            return
        lines = [card.Timeline(manager), card.Timeline(manager)]
        if acquire:
            send(sync, 1, lines[acquire[0]].id, 0, acquire[1])
        if release:
            send(sync, 2, lines[release[0]].id, 0, release[1])
        if shm:
            memory = bind("wl_shm", 1)
            fd, pool, buf = os.memfd_create("rogue"), new(), new()
            os.ftruncate(fd, 64 * 64 * 4)
            send(memory, 0, pool, 64 * 64 * 4, fd=fd)
            send(pool, 0, buf, 0, 64, 64, 256, 1)
            send(window.surface, 1, buf, 0, 0)
        elif attach:
            send(window.surface, 1, made(app, app.buffer()), 0, 0)
        send(window.surface, 6)

    return case


def hoard(app):
    """Params that are never finished, one plane each: the server stops at its cap, not at its own limit."""
    b = app.buffer(16, 16)
    for n in range(2000):
        app.of(b)
        try:
            events()
        except wire.Refused:
            say("hoard: stopped after", n, "planes")
            assert n == 256, f"cap at {n}"
            raise
    say("hoard: never stopped")


# a case and the code it ends with
ENDS = [
    ("no width", sized(w=0), DIMENSIONS),
    ("huge width", sized(w=100000), DIMENSIONS),
    ("negative height", sized(h=0xFFFFFFFF), DIMENSIONS),
    ("plane 4", sized(plane=4), PLANE_IDX),
    ("plane twice", plane_twice, PLANE_SET),
    ("plane 1 alone", plane_gap, INCOMPLETE),
    ("no planes", lambda app: app.immed(app.params()), INCOMPLETE),
    ("two planes", two_planes, INCOMPLETE),
    ("modifier not offered", sized(modifier=0x0100000000000009), FORMAT),
    ("fourcc not offered", sized(fourcc=NV12), FORMAT),
    ("offset past the end", sized(offset=1 << 30), BOUNDS),
    ("stride too short", sized(stride=4), BOUNDS),
    ("stride huge", sized(stride=1 << 21), BOUNDS),
    ("taller than the memory", sized(h=8192), BOUNDS),
    ("wider than the stride", sized(w=W * 2), BOUNDS),
    ("params used twice", used_twice, ALREADY_USED),
    ("plane after use", used_then_added, ALREADY_USED),
    ("not a dmabuf", not_a_dmabuf, BUFFER),
    ("a timeline that is none", timeline_of_nothing, TIMELINE),
    ("two sync objects", synced(twice=True), SURFACE_EXISTS),
    ("points without a buffer", synced(acquire=(0, 1), release=(1, 1), attach=False), NO_BUFFER),
    ("no acquire point", synced(release=(1, 1)), NO_ACQUIRE),
    ("no release point", synced(acquire=(0, 1)), NO_RELEASE),
    ("release before acquire", synced(acquire=(0, 2), release=(0, 1)), CLASH),
    ("points on shared memory", synced(acquire=(0, 1), release=(1, 1), shm=True), UNSUPPORTED),
    ("hoarded descriptors", hoard, BUFFER),
]


def ends(name, case, code):
    app = App()
    try:
        case(app)
        events()
    except wire.Refused as e:
        assert e.code == code, f"{name}: code {e.code} ({e}), not {code}"
        say(f"ok {name}: ended, {e}")
        return
    raise AssertionError(f"{name}: the server let it go on")


def refused():
    """`create` with what cannot be a buffer: `failed`, and the client stays."""
    for name, flags, memfd in (("create of no dmabuf", 0, True), ("create interlaced", 2, False)):
        app = App()
        b = app.buffer()
        fd = os.memfd_create("rogue") if memfd else b.fd
        if memfd:
            os.ftruncate(fd, W * 4 * H)
        p = app.of(b, fd=fd)
        send(p, 2, W, H, card.XRGB8888, flags)
        got = [op for obj, op, _ in events() if obj == p]
        assert got == [1], f"{name}: events {got}"
        say(f"ok {name}: failed, the client goes on")


def shows(name, b_said, size=(W, H)):
    """A buffer the server cannot check by its numbers, shown: the card refuses it (the client ends) or it is
    drawn; either way nothing else suffers."""
    app = App()
    window = card.Window(app.compositor, app.wm)
    b = app.buffer(*size)
    try:
        buf = made(app, b, **b_said(app, b))
        done = window.commit(buf)
        until = time.monotonic() + 5
        while not any(obj == done for obj, _, _ in events()):
            assert time.monotonic() < until, f"{name}: never shown nor refused"
            time.sleep(0.02)
        say(f"ok {name}: taken and drawn")
    except wire.Refused as e:
        say(f"ok {name}: ended, {e}")


def other_layout(app, b):
    others = [m for m in app.offered if m != b.modifier]
    return dict(modifier=others[-1]) if others else {}


def rules():
    for name, case, code in ENDS:
        ends(name, case, code)
    refused()
    shows("another layout than the memory's", other_layout)
    shows("another stride", lambda app, b: dict(stride=b.stride + 64, h=b.h // 2))
    shows("as many rows as the bytes hold", lambda app, b: dict(h=os.lseek(b.fd, 0, 2) // b.stride))
    shows("a wide buffer of one row", lambda app, b: dict(w=8192, h=1, stride=32768))
    # a buffer destroyed while it is shown stays drawn until it is replaced
    app = App()
    window = card.Window(app.compositor, app.wm)
    buf = made(app, app.buffer())
    window.commit(buf)
    send(buf, 0)
    events()
    say("ok a buffer destroyed while shown: goes on")
    say("done")


def refuse():
    """Two apps with a window that end badly: one breaks a rule once the file LOG.go is there; then one hands over
    a tall narrow picture that fills its memory by its numbers, and not as the card lays it out."""
    app = App()
    window = card.Window(app.compositor, app.wm)
    done = window.commit(made(app, app.buffer()))
    while not any(obj == done for obj, _, _ in events()):
        time.sleep(0.02)
    say("shown")
    while not os.path.exists(sys.argv[2] + ".go"):
        time.sleep(0.05)
    try:
        send(window.surface, 8, 0)  # set_buffer_scale 0
        events()
        raise AssertionError("the server let it go on")
    except wire.Refused as e:
        say(f"ok a broken rule: ended, {e}")
    shows("a narrow picture that needs more than its memory", lambda app, b: dict(w=4, stride=16, h=os.lseek(b.fd, 0, 2) // 16), (1, 1))
    say("done")


def churn():
    app = App()
    manager = app.manager()
    window = card.Window(app.compositor, app.wm)
    sync = new()
    send(manager, 1, sync, window.surface)
    acquire, release = card.Timeline(manager), card.Timeline(manager)
    pair = [app.buffer(), app.buffer()]
    pair[0].fill(0, 0, 1)
    pair[1].fill(0, 1, 0)
    last = 0

    def picture(n):
        nonlocal last
        buf = made(app, pair[n % 2])
        acquire.signal(n + 1)
        done = window.commit(buf, sync, (acquire, n + 1), (release, n + 1))
        if last:
            send(last, 0)
        last = buf
        until = time.monotonic() + 5
        while not any(obj == done for obj, _, _ in events()):
            assert time.monotonic() < until, f"picture {n} never shown"
            time.sleep(0.002)

    for n in range(100):
        picture(n)
    say("warm")
    while not os.path.exists(log + ".go"):
        events()
        time.sleep(0.05)
    for n in range(100, 300):
        picture(n)
    # every picture but the one shown was given back
    until = time.monotonic() + 5
    while release.signalled() < 299:
        assert time.monotonic() < until, f"given back only up to {release.signalled()}"
        time.sleep(0.02)
    say("churned")


def greedy():
    """Holds nearly all one app may, and stays: several of these at once must leave room for the others."""
    app = App()
    b = app.buffer(16, 16)
    for _ in range(250):
        app.of(b)
        events()
    say("holding")


def good():
    """An app that asks for one buffer, after the greedy ones."""
    shows("a good app beside the greedy ones", lambda app, b: {})
    say("done")


gl = card.Gl()
try:
    {"rules": rules, "refuse": refuse, "churn": churn, "greedy": greedy, "good": good}[mode]()
except Exception as e:
    say("FAILED:", repr(e))
    sys.exit(1)
while True:
    events()
    time.sleep(0.1)
