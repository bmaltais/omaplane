#!/usr/bin/env python3
"""late.py MODE LOG: an app on the card that finishes its drawing late on purpose. A test tool.
  late    a blue picture; then a second whose buffer is red when committed and green, and its point signalled,
          only when the file LOG.go is there. Says what it sees of the server in LOG.
  never   a blue picture, then a red one whose point never comes, and more commits behind it
  plain   without sync objects: the server waits for the buffer's own fence"""
import os, sys, time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import card
from wire import bind, connect, events, new, send

W, H = 320, 200
mode = sys.argv[1]
connect(os.environ.get("OMAPLANE_SOCKET") or os.environ["WAYLAND_DISPLAY"])
compositor, wm, dmabuf = bind("wl_compositor", 4), bind("xdg_wm_base", 2), bind("zwp_linux_dmabuf_v1", 3)
offered = card.modifiers(dmabuf)
gl = card.Gl()
window = card.Window(compositor, wm)
a, b = card.Buffer(gl, W, H, offered), card.Buffer(gl, W, H, offered)
wa, wb = card.wl_buffer(dmabuf, a), card.wl_buffer(dmabuf, b)
seen = set()


def say(*words):
    with open(sys.argv[2], "a") as log:
        print(mode + ":", *words, file=log)


def hear():
    seen.update(obj for obj, op, body in events())


def wait_for(what, holds, seconds=5.0):
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        hear()
        if holds():
            return
        time.sleep(0.02)
    say("FAILED:", what)
    sys.exit(1)


a.fill(0, 0, 1)
if mode == "plain":
    first = window.commit(wa)
    wait_for("the picture was not shown", lambda: first in seen)
    say("shown")
else:
    manager = bind("wp_linux_drm_syncobj_manager_v1", 1)
    sync = new()
    send(manager, 1, sync, window.surface)
    acquire, release_a, release_b = card.Timeline(manager), card.Timeline(manager), card.Timeline(manager)
    acquire.signal(1)
    first = window.commit(wa, sync, (acquire, 1), (release_a, 1))
    wait_for("the first picture was not shown", lambda: first in seen)
    say("shown")
    b.fill(1, 0, 0)  # half drawn
    second = window.commit(wb, sync, (acquire, 2), (release_b, 1))
    if mode == "never":
        for _ in range(5):
            window.commit(wb, sync, (acquire, 2), (release_b, 1))
    end = time.monotonic() + 0.5
    while time.monotonic() < end:
        hear()
        time.sleep(0.02)
    if second in seen:
        say("FAILED: the app was told to go on before its picture was drawn")
        sys.exit(1)
    if release_a.signalled() != 0:
        say("FAILED: the shown buffer was given back")
        sys.exit(1)
    say("waiting")
    if mode == "late":
        wait_for("never told to go on", lambda: os.path.exists(sys.argv[2] + ".go"), 20.0)
        b.fill(0, 1, 0)
        acquire.signal(2)
        wait_for("the second picture was not shown", lambda: second in seen)
        wait_for("the first buffer was not given back", lambda: release_a.signalled() == 1)
        if release_b.signalled() != 0:
            say("FAILED: the shown buffer was given back")
            sys.exit(1)
        say("done")
while True:
    hear()
    time.sleep(0.1)
