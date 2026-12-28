#!/usr/bin/env python3
"""asker.py LOG [maximized]: an app that asks by itself for what only the app can ask, for the window checks.
Raw Wayland (../../host/tools/wire.py). What happens to it is written to LOG, a line each.

Keys, by the name the keymap gives them (each is logged): m maximize, u put back, f full screen, g leave full
screen; c, n, h set its pointer: its own picture, the text shape by name, hidden; d the default shape by name.
A button pressed in its top 24 px asks to be moved, in its right bottom 24 px to be resized by that corner, in
its left 24 px by its left edge. With `maximized` it asks for that before its first picture."""
import mmap
import os
import re
import struct
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "host", "tools"))
import wire
from wire import bind, connect, new, send

log = open(sys.argv[1], "a", buffering=1)
connect(os.environ["WAYLAND_DISPLAY"])
wire.s.settimeout(None)

compositor, shm = bind("wl_compositor", 4), bind("wl_shm", 1)
wm, seat = bind("xdg_wm_base", 2), bind("wl_seat", 5)
shapes = bind("wp_cursor_shape_manager_v1", 1) if "wp_cursor_shape_manager_v1" in wire.globals_ else 0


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


def show(target, buf, w, h):
    send(target, 1, buf, 0, 0)
    send(target, 2, 0, 0, w, h)
    send(target, 6)


window, xdg, top = surface(), new(), new()
send(wm, 2, xdg, window)
send(xdg, 1, top)
send(top, 2, "Asker")
send(top, 3, "test-asker")
if "maximized" in sys.argv[2:]:
    send(top, 9)
send(window, 6)

pointer, keyboard, device = new(), new(), 0
send(seat, 0, pointer)
send(seat, 1, keyboard)
if shapes:
    device = new()
    send(shapes, 1, device, pointer)

cursor = surface()
cursor_buf = picture(24, 24, 0xFFFF00FF)

width, height, asked_w, asked_h = 480, 320, 0, 0
x = y = 0.0
entered = 0
drawn = None
names = {}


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
    return chr(value) if 0x20 < value < 0x7F else {0xFF08: "BackSpace"}.get(value, sym)


try:
    while True:
        for obj, op, body in wire.read():
            words = struct.unpack(f"{len(body) // 4}I", body[: len(body) // 4 * 4])
            signed = struct.unpack(f"{len(body) // 4}i", body[: len(body) // 4 * 4])
            if obj == wm and op == 0:
                send(wm, 3, signed[0])
            elif obj == top and op == 0:
                asked_w, asked_h = signed[0], signed[1]
                states = ",".join(str(v) for v in words[3 : 3 + words[2] // 4])
                log.write(f"configure {asked_w}x{asked_h} states={states}\n")
            elif obj == top and op == 1:
                log.write("close\n")
                sys.exit(0)
            elif obj == xdg and op == 0:
                send(xdg, 4, signed[0])
                width, height = asked_w or width, asked_h or height
                if drawn != (width, height):
                    drawn = (width, height)
                    show(window, picture(width, height, 0xFF305070), width, height)
                else:
                    send(window, 6)
            elif obj == pointer and op in (0, 2):
                if op == 0:
                    entered = words[0]
                at = 2 if op == 0 else 1
                x, y = signed[at] / 256, signed[at + 1] / 256
                if op == 0:
                    log.write(f"enter {x:.0f} {y:.0f}\n")
            elif obj == pointer and op == 3 and words[3] == 1:
                serial = signed[0]
                log.write(f"press {x:.0f} {y:.0f}\n")
                if y < 24:
                    send(top, 5, seat, serial)
                    log.write("asked move\n")
                elif x >= width - 24 and y >= height - 24:
                    send(top, 6, seat, serial, 10)
                    log.write("asked resize 10\n")
                elif x < 24:
                    send(top, 6, seat, serial, 4)
                    log.write("asked resize 4\n")
            elif obj == keyboard and op == 0:
                names = keymap(wire.fds.pop(0), words[1])
            elif obj == keyboard and op == 3 and words[3] == 1:
                key = names.get(words[2], str(words[2]))
                log.write(f"key {key}\n")
                if key == "m":
                    send(top, 9)
                elif key == "u":
                    send(top, 10)
                elif key == "f":
                    send(top, 11, 0)
                elif key == "g":
                    send(top, 12)
                elif key == "c":
                    show(cursor, cursor_buf, 24, 24)
                    send(pointer, 0, entered, cursor, 4, 6)
                    log.write("set own pointer\n")
                elif key == "h":
                    send(pointer, 0, entered, 0, 0, 0)
                    log.write("hid pointer\n")
                elif key in ("n", "d") and device:
                    send(device, 1, entered, 9 if key == "n" else 1)
                    log.write("named pointer\n")
except (ConnectionError, BrokenPipeError) as e:
    log.write(f"ended: {e}\n")
