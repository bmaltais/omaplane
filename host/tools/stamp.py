#!/usr/bin/env python3
"""stamp.py N: a window on the card that commits N pictures, one a frame callback, each with the time of its
commit (CLOCK_MONOTONIC, ns) as the title, `sent T`: a desk with --times says how long it took to have it. A test
tool."""
import os, sys, time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import card
from wire import bind, connect, events, send

connect(os.environ.get("OMAPLANE_SOCKET") or os.environ["WAYLAND_DISPLAY"])
compositor, wm, dmabuf = bind("wl_compositor", 4), bind("xdg_wm_base", 2), bind("zwp_linux_dmabuf_v1", 3)
offered = card.modifiers(dmabuf)
gl = card.Gl()
window = card.Window(compositor, wm)
pictures = []
for colour in ((0, 0, 1), (0, 1, 0)):
    buffer = card.Buffer(gl, 320, 200, offered)
    buffer.fill(*colour)
    pictures.append(card.wl_buffer(dmabuf, buffer))
for n in range(int(sys.argv[1])):
    send(window.top, 2, f"sent {time.monotonic_ns()}")
    done = window.commit(pictures[n % 2])
    until = time.monotonic() + 5
    while not any(obj == done for obj, op, body in events()):
        assert time.monotonic() < until, "no frame callback"
        time.sleep(0.001)
