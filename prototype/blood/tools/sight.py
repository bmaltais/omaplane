#!/usr/bin/env python3
"""sight.py MODE LOG: a window that draws again on every frame callback and says in LOG what it is told: "frame"
for a callback, "key CODE". MODE "menu" also has a popup 1500 px to the left of its window. A test tool."""
import os, struct, sys, time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../host/tools"))
from wire import bind, connect, events, new, send

mode, log = sys.argv[1], open(sys.argv[2], "w", buffering=1)
connect(os.environ["WAYLAND_DISPLAY"])
compositor, shm, wm = bind("wl_compositor", 4), bind("wl_shm", 1), bind("xdg_wm_base", 2)
seat = bind("wl_seat", 5)
keyboard = new()
send(seat, 1, keyboard)


def picture(w, h, colour):
    fd = os.memfd_create("sight")
    os.write(fd, colour * (w * h))
    pool, buf = new(), new()
    send(shm, 0, pool, w * h * 4, fd=fd)
    send(pool, 0, buf, 0, w, h, w * 4, 1)
    os.close(fd)
    return buf


surface, xdg, top = new(), new(), new()
send(compositor, 0, surface)
send(wm, 2, xdg, surface)
send(xdg, 1, top)
send(surface, 6)
# b g r x
colours = [picture(200, 150, bytes((255, 0, 255, 0))), picture(200, 150, bytes((255, 255, 0, 0)))]
popup_surface = popup_xdg = callback = None
n = 0


def draw():
    global callback, n
    callback = new()
    send(surface, 1, colours[n % 2], 0, 0)
    send(surface, 2, 0, 0, 200, 150)
    send(surface, 3, callback)
    send(surface, 6)
    n += 1


while True:
    for obj, op, body in events():
        if obj == xdg:
            send(xdg, 4, struct.unpack("I", body[:4])[0])
            if callback is None:
                draw()
                if mode == "menu":
                    positioner, popup_surface, popup_xdg, popup = new(), new(), new(), new()
                    send(wm, 1, positioner)
                    send(positioner, 1, 100, 100)
                    send(positioner, 2, 0, 0, 1, 1)
                    send(positioner, 6, -1500, 75)
                    send(compositor, 0, popup_surface)
                    send(wm, 2, popup_xdg, popup_surface)
                    send(popup_xdg, 2, popup, xdg, positioner)
                    send(popup_surface, 6)
        elif obj == popup_xdg:
            send(popup_xdg, 4, struct.unpack("I", body[:4])[0])
            send(popup_surface, 1, picture(100, 100, bytes((0, 255, 255, 0))), 0, 0)
            send(popup_surface, 6)
        elif obj == callback:
            print("frame", file=log)
            draw()
        elif obj == keyboard and op == 3:
            _, _, code, state = struct.unpack("IIII", body[:16])
            if state == 1:
                print("key", code, file=log)
    time.sleep(0.002)
