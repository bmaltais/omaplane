#!/usr/bin/env python3
"""rogue.py CASE: a few lines of raw Wayland that break a rule. Exits 0 when the host ends this client (or,
for the cases that are allowed, goes on answering it). A test tool: the host is Blood."""
import os, socket, struct, sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wire import bind, connect, events, new, s, send

connect(os.environ.get("OMAPLANE_SOCKET", "omaplane-host"))
compositor, shm, wm = bind("wl_compositor", 4), bind("wl_shm", 1), bind("xdg_wm_base", 2)


def surface():
    i = new()
    send(compositor, 0, i)
    return i


def buffer(w, h, stride):
    fd = os.memfd_create("rogue")
    os.ftruncate(fd, max(stride * h, 4096))
    pool, buf = new(), new()
    send(shm, 0, pool, max(stride * h, 4096), fd=fd)
    send(pool, 0, buf, 0, w, h, stride, 1)
    return buf, fd


def window():
    sf, xs, top = surface(), new(), new()
    send(wm, 2, xs, sf)
    send(xs, 1, top)
    send(sf, 6)
    for obj, op, body in events():
        if obj == xs:
            send(xs, 4, struct.unpack("I", body)[0])
    return sf


case = sys.argv[1]
allowed = case == "destroyed-buffer"
try:
    if case == "stride":
        sf = window()
        buf, _ = buffer(1000, 10, 1000)
        send(sf, 1, buf, 0, 0)
        send(sf, 6)
    elif case == "huge":
        sf = window()
        buf, _ = buffer(9000, 2, 36000)
        send(sf, 1, buf, 0, 0)
        send(sf, 6)
    elif case == "shrunk-pool":
        sf = window()
        buf, fd = buffer(64, 64, 256)
        os.ftruncate(fd, 0)
        send(sf, 1, buf, 0, 0)
        send(sf, 6)
    elif case == "loop":
        sub = bind("wl_subcompositor", 1)
        a, b = surface(), surface()
        send(sub, 1, new(), b, a)
        send(sub, 1, new(), a, b)
    elif case == "wrong-object":
        region = new()
        send(compositor, 1, region)
        send(wm, 2, new(), region)
    elif case == "garbage":
        # a message that says it is longer than any may be; all random bytes would now and then only begin one
        # the host then rightly waits for
        s.sendall(struct.pack("II", 1, 0xFFFF0000) + os.urandom(248))
    elif case == "destroyed-buffer":
        sf = window()
        buf, _ = buffer(64, 64, 256)
        send(sf, 1, buf, 0, 0)
        send(buf, 0)
        send(sf, 6)
    elif case.startswith("view-"):
        viewporter = bind("wp_viewporter", 1)
        sf = window()
        view = new()
        send(viewporter, 1, view, sf)
        buf, _ = buffer(64, 64, 256)
        send(sf, 1, buf, 0, 0)
        if case == "view-twice":
            send(viewporter, 1, new(), sf)
        elif case == "view-outside":
            send(view, 1, 0, 0, 65 * 256, 64 * 256)
        elif case == "view-size":
            send(view, 1, 0, 0, 10 * 256 + 128, 10 * 256)
        elif case == "view-negative":
            send(view, 2, -5, 10)
        elif case == "view-gone":
            send(sf, 0)
            send(view, 2, 10, 10)
        send(sf, 6)
    events()
    events()
except (ConnectionError, BrokenPipeError, socket.timeout) as e:
    print(f"{case}: ended: {e}")
    sys.exit(1 if allowed or isinstance(e, socket.timeout) else 0)
print(f"{case}: still connected")
sys.exit(0 if allowed else 1)
