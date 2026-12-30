#!/usr/bin/env python3
"""stamp.py N [shm]: a window on the card (or in shared memory) that commits N pictures, one a frame callback,
each with the time of its commit (CLOCK_MONOTONIC, ns) as the title, `sent T`: a desk with --times says how long it took to have it. A test
tool."""
import os, sys, time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import card
from wire import bind, connect, events, new, send

connect(os.environ.get("OMAPLANE_SOCKET") or os.environ["WAYLAND_DISPLAY"])
compositor, wm = bind("wl_compositor", 4), bind("xdg_wm_base", 2)
pictures = []
if sys.argv[2:] == ["shm"]:
    memory, size = bind("wl_shm", 1), 320 * 200 * 4
    window = card.Window(compositor, wm)
    for colour in (0x0000FF, 0x00FF00):
        fd, pool, buffer = os.memfd_create("stamp"), new(), new()
        os.ftruncate(fd, size)
        os.pwrite(fd, colour.to_bytes(4, "little") * (320 * 200), 0)
        send(memory, 0, pool, size, fd=fd)
        send(pool, 0, buffer, 0, 320, 200, 1280, 1)
        os.close(fd)
        pictures.append(buffer)
else:
    dmabuf = bind("zwp_linux_dmabuf_v1", 3)
    offered = card.modifiers(dmabuf)
    gl = card.Gl()
    window = card.Window(compositor, wm)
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
