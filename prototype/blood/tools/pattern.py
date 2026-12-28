#!/usr/bin/env python3
"""pattern.py OUT: an app of random pixels (so that any filtering shows), with a menu that reaches past its
window's right edge. Writes its pixels to OUT.window and OUT.menu (rgb, one byte each). On SIGUSR1 it draws
1000 frames, a small square each, one per frame callback, and then writes "done" to OUT.frames."""
import mmap, os, random, signal, socket, struct, sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../host/tools"))
from wire import bind, connect, events, new, read, s, send

W, H, MW, MH = 320, 200, 90, 120
out = sys.argv[1]
rng = random.Random(7)


def picture(w, h, name):
    fd = os.memfd_create("pattern")
    os.ftruncate(fd, w * h * 4)
    mem = mmap.mmap(fd, w * h * 4)
    rgb = rng.randbytes(w * h * 3)
    with open(f"{out}.{name}", "wb") as f:
        f.write(rgb)
    bgrx = bytearray(w * h * 4)
    bgrx[0::4], bgrx[1::4], bgrx[2::4] = rgb[2::3], rgb[1::3], rgb[0::3]
    mem[:] = bytes(bgrx)
    pool, buf = new(), new()
    send(shm, 0, pool, w * h * 4, fd=fd)
    send(pool, 0, buf, 0, w, h, w * 4, 1)
    return buf, mem


def configured(xs):
    """Commits the bare surface's role and answers its first configure."""
    for obj, op, body in events():
        if obj == xs:
            send(xs, 4, struct.unpack("I", body)[0])


def show(sf, buf, w, h):
    send(sf, 1, buf, 0, 0)
    send(sf, 9, 0, 0, w, h)
    send(sf, 6)


connect(os.environ["WAYLAND_DISPLAY"])
compositor, shm, wm = bind("wl_compositor", 4), bind("wl_shm", 1), bind("xdg_wm_base", 2)

sf, xs, top = new(), new(), new()
send(compositor, 0, sf)
send(wm, 2, xs, sf)
send(xs, 1, top)
send(sf, 6)
configured(xs)
window, memory = picture(W, H, "window")
show(sf, window, W, H)

positioner, menu, mxs, popup = new(), new(), new(), new()
send(wm, 1, positioner)
send(positioner, 1, MW, MH)
send(positioner, 2, W - 30, 20, 1, 1)
send(positioner, 3, 5)
send(positioner, 4, 8)
send(compositor, 0, menu)
send(wm, 2, mxs, menu)
send(mxs, 2, popup, xs, positioner)
send(menu, 6)
configured(mxs)
picked, _ = picture(MW, MH, "menu")
show(menu, picked, MW, MH)

wanted = False


def want(*_):
    global wanted
    wanted = True


signal.signal(signal.SIGUSR1, want)
s.settimeout(0.2)
left, callback, step = 0, 0, 0


def frame():
    """A new square of 40 x 40 and the request to be told when the next may be drawn."""
    global callback, step
    step += 1
    x, y = step * 7 % (W - 40), step * 3 % (H - 40)
    colour = bytes((step % 256, 90, 160, 255)) * 40
    for row in range(y, y + 40):
        memory[(row * W + x) * 4 : (row * W + x + 40) * 4] = colour
    callback = new()
    send(sf, 3, callback)
    send(sf, 1, window, 0, 0)
    send(sf, 9, x, y, 40, 40)
    send(sf, 6)


try:
    while True:
        if wanted:
            wanted, left = False, 1000
            frame()
        try:
            heard = read()
        except socket.timeout:
            continue
        for obj, op, body in heard:
            if obj == wm and op == 0:
                send(wm, 3, struct.unpack("I", body)[0])
            elif obj in (xs, mxs) and op == 0:
                send(obj, 4, struct.unpack("I", body)[0])
            elif obj == top and op == 1:
                sys.exit(0)
            elif obj == callback and left:
                left -= 1
                if left:
                    frame()
                else:
                    with open(f"{out}.frames", "w") as f:
                        f.write("done\n")
except (ConnectionError, BrokenPipeError):
    pass
