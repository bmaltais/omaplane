#!/usr/bin/env python3
"""flat.py W H OUT: an app W x H that shows nothing (all transparent: its slab's top is seen through it), and on
SIGUSR1 white, and on the next nothing again. On SIGUSR2 it draws 300 whole white frames, one per frame callback,
and then writes "done" to OUT.frames."""
import mmap, os, signal, socket, struct, sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../host/tools"))
from wire import bind, connect, events, new, read, s, send

W, H, out = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
connect(os.environ["WAYLAND_DISPLAY"])
compositor, shm, wm = bind("wl_compositor", 4), bind("wl_shm", 1), bind("xdg_wm_base", 2)
size = W * H * 4
fd = os.memfd_create("flat")
os.ftruncate(fd, size * 2)
memory = mmap.mmap(fd, size * 2)
memory[size:] = b"\xff" * size
pool = new()
send(shm, 0, pool, size * 2, fd=fd)
clear, white = new(), new()
# argb8888
send(pool, 0, clear, 0, W, H, W * 4, 0)
send(pool, 0, white, size, W, H, W * 4, 0)

sf, xs, top = new(), new(), new()
send(compositor, 0, sf)
send(wm, 2, xs, sf)
send(xs, 1, top)
send(sf, 6)
for obj, op, body in events():
    if obj == xs:
        send(xs, 4, struct.unpack("I", body)[0])


def show(buf):
    send(sf, 1, buf, 0, 0)
    send(sf, 9, 0, 0, W, H)
    send(sf, 6)


shown, toggle, left, callback = clear, False, 0, 0
show(shown)


def on_toggle(*_):
    global toggle
    toggle = True


def on_frames(*_):
    global left
    left = 300


def frame():
    global callback
    callback = new()
    send(sf, 3, callback)
    show(white)


signal.signal(signal.SIGUSR1, on_toggle)
signal.signal(signal.SIGUSR2, on_frames)
s.settimeout(0.2)
try:
    while True:
        if toggle:
            toggle, shown = False, white if shown == clear else clear
            show(shown)
        if left and not callback:
            frame()
        try:
            heard = read()
        except socket.timeout:
            continue
        for obj, op, body in heard:
            if obj == wm and op == 0:
                send(wm, 3, struct.unpack("I", body)[0])
            elif obj == xs and op == 0:
                send(xs, 4, struct.unpack("I", body)[0])
            elif obj == top and op == 1:
                sys.exit(0)
            elif obj == callback:
                callback, left = 0, left - 1
                if left:
                    frame()
                else:
                    with open(f"{out}.frames", "w") as f:
                        f.write("done\n")
except (ConnectionError, BrokenPipeError):
    pass
