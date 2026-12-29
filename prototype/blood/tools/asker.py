#!/usr/bin/env python3
"""asker.py LOG [APP_ID]: a plain window of one colour that says what reaches it, for the window checks. Raw Wayland
(../../host/tools/wire.py). Presses, keys and the whole scale it is asked to draw at are written to LOG, a line
each; it draws at that scale. c and h set its pointer: its own picture, hidden. It can ask for attention
(xdg-activation): t gets a token for itself and writes it to LOG; SIGUSR1 asks with the token in LOG.ask, or with
none. LOG starts with its process and the token it was started with."""
import mmap
import os
import re
import signal
import struct
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "host", "tools"))
import wire
from wire import bind, connect, new, send

log = open(sys.argv[1], "a", buffering=1)
log.write(f"pid {os.getpid()} {os.environ.get('XDG_ACTIVATION_TOKEN', '')}\n")
connect(os.environ["WAYLAND_DISPLAY"])
wire.s.settimeout(None)

compositor, shm = bind("wl_compositor", 6), bind("wl_shm", 1)
wm, seat = bind("xdg_wm_base", 2), bind("wl_seat", 5)
activation = bind("xdg_activation_v1", 1)


def surface():
    i = new()
    send(compositor, 0, i)
    return i


def picture(w, h, pixel):
    """A buffer of one colour, ARGB with alpha multiplied in."""
    size = w * h * 4
    fd = os.memfd_create("asker")
    os.ftruncate(fd, size)
    with mmap.mmap(fd, size) as m:
        m.write(struct.pack("I", pixel) * (w * h))
    pool, buf = new(), new()
    send(shm, 0, pool, size, fd=fd)
    send(pool, 0, buf, 0, w, h, w * 4, 0)
    send(pool, 1)
    os.close(fd)
    return buf


def paint():
    """The window's picture, as many pixels to a unit as was asked."""
    send(window, 8, scale)
    show(window, picture(width * scale, height * scale, 0xFF305070), width, height)


def show(target, buf, w, h):
    send(target, 1, buf, 0, 0)
    send(target, 2, 0, 0, w, h)
    send(target, 6)


window, xdg, top = surface(), new(), new()
send(wm, 2, xdg, window)
send(xdg, 1, top)
send(top, 2, "Asker")
send(top, 3, sys.argv[2] if len(sys.argv) > 2 else "test-asker")
send(window, 6)

pointer, keyboard = new(), new()
send(seat, 0, pointer)
send(seat, 1, keyboard)

cursor = surface()
cursor_buf = picture(24, 24, 0xFFFF00FF)

width, height, asked_w, asked_h, scale = 480, 320, 0, 0, 1
x = y = 0.0
entered = 0
drawn = None
names = {}
token = None


def ask(*_):
    try:
        with open(sys.argv[1] + ".ask") as f:
            given = f.read().strip()
    except OSError:
        given = ""
    send(activation, 2, given, window)


signal.signal(signal.SIGUSR1, ask)


def keymap(fd, size):
    """Which keysym each key code types, from xkb's text."""
    with mmap.mmap(fd, size, mmap.MAP_PRIVATE, mmap.PROT_READ) as m:
        text = m.read().rstrip(b"\0").decode()
    os.close(fd)
    codes = {name: int(code) - 8 for name, code in re.findall(r"<(\w+)>\s*=\s*(\d+);", text)}
    found = re.findall(r"key\s+<(\w+)>\s*\{(?:[^\[\}]|\[Group\d\])*\[\s*([^,\s\]]+)", text)
    return {codes[name]: named(sym) for name, sym in found if name in codes}


def named(sym):
    """A keysym's letter or name; xkb writes some as numbers."""
    if not sym.startswith("0x"):
        return sym
    value = int(sym, 16)
    return chr(value) if 0x20 < value < 0x7F else sym


try:
    while True:
        for obj, op, body in wire.read():
            words = struct.unpack(f"{len(body) // 4}I", body[: len(body) // 4 * 4])
            signed = struct.unpack(f"{len(body) // 4}i", body[: len(body) // 4 * 4])
            if obj == wm and op == 0:
                send(wm, 3, signed[0])
            elif obj == top and op == 0:
                asked_w, asked_h = signed[0], signed[1]
            elif obj == top and op == 1:
                sys.exit(0)
            elif obj == xdg and op == 0:
                send(xdg, 4, signed[0])
                width, height = asked_w or width, asked_h or height
                if drawn != (width, height):
                    drawn = (width, height)
                    paint()
                else:
                    send(window, 6)
            elif obj == window and op == 2 and signed[0] != scale:
                scale = signed[0]
                log.write(f"scale {scale}\n")
                if drawn:
                    paint()
            elif obj == pointer and op in (0, 2):
                if op == 0:
                    entered = words[0]
                at = 2 if op == 0 else 1
                x, y = signed[at] / 256, signed[at + 1] / 256
            elif obj == pointer and op == 3 and words[3] == 1:
                log.write(f"press {x:.0f} {y:.0f}\n")
            elif obj == token and op == 0:
                log.write(f"token {body[4:3 + words[0]].decode()}\n")
            elif obj == keyboard and op == 0:
                names = keymap(wire.fds.pop(0), words[1])
            elif obj == keyboard and op == 3 and words[3] == 1:
                key = names.get(words[2], str(words[2]))
                log.write(f"key {key}\n")
                if key == "t":
                    token = new()
                    send(activation, 1, token)
                    send(token, 2, window)
                    send(token, 3)
                elif key == "c":
                    show(cursor, cursor_buf, 24, 24)
                    send(pointer, 0, entered, cursor, 4, 6)
                elif key == "h":
                    send(pointer, 0, entered, 0, 0, 0)
except (ConnectionError, BrokenPipeError) as e:
    log.write(f"ended: {e}\n")
