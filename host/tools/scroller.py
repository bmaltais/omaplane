#!/usr/bin/env python3
"""scroller.py LOG [VERSION]: an app for the scroll check. Raw Wayland (wire.py), one window; binds wl_seat at VERSION
(5) and writes to LOG each pointer event that says something of scrolling, a line each: `axis AXIS LENGTH` (1/256 px),
`source N`, `stop AXIS`, `discrete AXIS N`, `frame`, `in`, `out`. A test tool: the host is Blood."""
import os
import struct
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wire
from wire import bind, connect, new, send

log_file = open(sys.argv[1], "a", buffering=1)


def log(line):
    log_file.write(line + "\n")


connect(os.environ.get("WAYLAND_DISPLAY", "omaplane-host"))
compositor, shm = bind("wl_compositor", 4), bind("wl_shm", 1)
wm, seat = bind("xdg_wm_base", 2), bind("wl_seat", int(sys.argv[2]) if len(sys.argv) > 2 else 5)
pointer, window, xdg, top = new(), new(), new(), new()
send(seat, 0, pointer)
send(compositor, 0, window)
send(wm, 2, xdg, window)
send(xdg, 1, top)
send(top, 2, "Scroller")
send(top, 3, "test-scroller")
send(window, 6)


def show(w=400, h=300):
    fd = os.memfd_create("scroller")
    os.ftruncate(fd, w * h * 4)
    os.pwrite(fd, struct.pack("I", 0xFF406080) * (w * h), 0)
    pool, buf = new(), new()
    send(shm, 0, pool, w * h * 4, fd=fd)
    send(pool, 0, buf, 0, w, h, w * 4, 0)
    send(window, 1, buf, 0, 0)
    send(window, 6)
    os.close(fd)


mapped = False
wire.s.settimeout(None)
while True:
    for obj, op, body in wire.read():
        if obj == xdg and op == 0:
            send(xdg, 4, struct.unpack("I", body)[0])
            if not mapped:
                mapped = True
                show()
                log("mapped")
        elif obj == top and op == 1:
            sys.exit()
        elif obj == pointer:
            if op == 0:
                log("in")
            elif op == 1:
                log("out")
            elif op == 4:
                _, axis, length = struct.unpack("IIi", body)
                log(f"axis {axis} {length}")
            elif op == 5:
                log("frame")
            elif op == 6:
                log(f"source {struct.unpack('I', body)[0]}")
            elif op == 7:
                log(f"stop {struct.unpack('II', body)[1]}")
            elif op == 8:
                axis, steps = struct.unpack("Ii", body)
                log(f"discrete {axis} {steps}")
