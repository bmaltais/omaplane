"""A window that asks for attention (xdg-activation), for check.sh: at once with no token; when it gets the keys
with a token it asks for then; when it loses them with a token asked for while it has none; when it gets them
again with the first one, already used. A test tool."""
import os
import struct
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wire
from wire import bind, connect, new, send

connect("omaplane-host")
wire.s.settimeout(None)
compositor, shm = bind("wl_compositor", 6), bind("wl_shm", 1)
wm, seat = bind("xdg_wm_base", 2), bind("wl_seat", 5)
activation = bind("xdg_activation_v1", 1)

window, xdg, top, keyboard = new(), new(), new(), new()
send(compositor, 0, window)
send(wm, 2, xdg, window)
send(xdg, 1, top)
send(window, 6)
send(seat, 1, keyboard)


def picture():
    size = 32 * 32 * 4
    fd = os.memfd_create("activate")
    os.ftruncate(fd, size)
    pool, buf = new(), new()
    send(shm, 0, pool, size, fd=fd)
    send(pool, 0, buf, 0, 32, 32, 128, 0)
    os.close(fd)
    send(window, 1, buf, 0, 0)
    send(window, 6)


def ask():
    """A token of our own, as set_surface and commit get it."""
    token = new()
    send(activation, 1, token)
    send(token, 2, window)
    send(token, 3)
    return token


drawn = False
token = None
keys, used = False, None
try:
    while True:
        for obj, op, body in wire.read():
            if obj == wm and op == 0:
                send(wm, 3, struct.unpack("I", body)[0])
            elif obj == xdg and op == 0:
                send(xdg, 4, struct.unpack("I", body)[0])
                if not drawn:
                    drawn = True
                    picture()
                    send(activation, 2, "", window)
            elif obj == keyboard and op == 0:
                os.close(wire.fds.pop(0))
            elif obj == keyboard and op in (1, 2):
                keys = op == 1
                if keys and used:
                    send(activation, 2, used, window)
                else:
                    token = ask()
            elif obj == token and op == 0:
                length = struct.unpack_from("I", body)[0]
                name = body[4 : 3 + length].decode()
                if keys:
                    used = name
                send(activation, 2, name, window)
except ConnectionError as e:
    print("ended:", e)
