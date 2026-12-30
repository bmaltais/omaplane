#!/usr/bin/env python3
"""view.py MODE: a window whose picture (64x64, a colour a quarter: red green over blue white) is cropped and
sized by viewporter. A test tool.
  crop   the green quarter, stretched over 200x100
  part   the blue quarter at its own size
  grown  all of it over 128x128
  card   as crop, from a picture on the card (needs a server that takes them)
  flip   as card, the buffer's first row the bottom one (y_invert)
  two FILE  as crop, and a second such window of its own while FILE is there"""
import os, struct, sys, time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wire import bind, connect, events, new, send

connect(os.environ.get("OMAPLANE_SOCKET") or os.environ["WAYLAND_DISPLAY"])
compositor, shm, wm = bind("wl_compositor", 4), bind("wl_shm", 1), bind("xdg_wm_base", 2)
viewporter = bind("wp_viewporter", 1)
surface, xdg, top, viewport = new(), new(), new(), new()
send(compositor, 0, surface)
send(wm, 2, xdg, surface)
send(xdg, 1, top)
send(viewporter, 1, viewport, surface)
send(surface, 6)
for obj, op, body in events():
    if obj == xdg:
        send(xdg, 4, struct.unpack("I", body[:4])[0])

mode = sys.argv[1]


def on_the_card(flags):
    """The same four quarters in a buffer of the card."""
    import ctypes as C
    import card

    dmabuf = bind("zwp_linux_dmabuf_v1", 3)
    offered = card.modifiers(dmabuf)
    gl = card.Gl()
    b = card.Buffer(gl, 64, 64, offered)
    scissor = card.fn(card.gl, "glScissor", None, C.c_int, C.c_int, C.c_int, C.c_int)
    card.fn(card.gl, "glEnable", None, C.c_uint)(0x0C11)
    # the first row of the buffer is GL's row 0
    for x, y, colour in ((0, 0, (1, 0, 0)), (32, 0, (0, 1, 0)), (0, 32, (0, 0, 1)), (32, 32, (1, 1, 1))):
        scissor(x, y, 32, 32)
        b.fill(*colour)
    return card.wl_buffer(dmabuf, b, flags=flags)


# b g r x
red, green, blue, white = (bytes((0, 0, 255, 0)), bytes((0, 255, 0, 0)), bytes((255, 0, 0, 0)), bytes((255,) * 4))
fd = os.memfd_create("view")
os.write(fd, (red * 32 + green * 32) * 32 + (blue * 32 + white * 32) * 32)
pool, buf = new(), new()
send(shm, 0, pool, 64 * 64 * 4, fd=fd)
send(pool, 0, buf, 0, 64, 64, 256, 1)

if mode in ("card", "flip"):
    buf = on_the_card(int(mode == "flip"))
if mode != "grown":
    x, y = {"part": (0, 32), "flip": (32, 32)}.get(mode, (32, 0))
    send(viewport, 1, x * 256, y * 256, 32 * 256, 32 * 256)
if mode != "part":
    send(viewport, 2, *((128, 128) if mode == "grown" else (200, 100)))
send(surface, 1, buf, 0, 0)
send(surface, 6)
more = None
while True:
    there = mode == "two" and os.path.exists(sys.argv[2])
    if there and more is None:
        more = surface2, xdg2, top2, viewport2 = new(), new(), new(), new()
        send(compositor, 0, surface2)
        send(wm, 2, xdg2, surface2)
        send(xdg2, 1, top2)
        send(viewporter, 1, viewport2, surface2)
        send(viewport2, 1, 32 * 256, 0, 32 * 256, 32 * 256)
        send(viewport2, 2, 200, 100)
        send(surface2, 6)
    elif not there and more is not None:
        for part in (top2, xdg2, viewport2, surface2):
            send(part, 0)
        more = None
    for obj, op, body in events():
        if more is not None and obj == xdg2:
            send(xdg2, 4, struct.unpack("I", body[:4])[0])
            send(surface2, 1, buf, 0, 0)
            send(surface2, 6)
    time.sleep(0.1)
