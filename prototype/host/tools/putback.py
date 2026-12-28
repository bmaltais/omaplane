#!/usr/bin/env python3
"""putback.py LOG: an app on the card that fills the view, then is put back while a commit it made before is
still being drawn. That commit reaches the server's surface after the app has acknowledged the new size, and is
not its answer: it was made before. A test tool.
Says in LOG `applied` once that commit is shown (the app still large), waits for LOG.go, commits its small
picture and says `done`."""
import os, struct, sys, time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import card
from wire import bind, connect, events, new, send

W, H = 320, 200
log = sys.argv[1]
connect(os.environ.get("OMAPLANE_SOCKET") or os.environ["WAYLAND_DISPLAY"])
compositor, wm, dmabuf = bind("wl_compositor", 4), bind("xdg_wm_base", 2), bind("zwp_linux_dmabuf_v1", 3)
offered = card.modifiers(dmabuf)
gl = card.Gl()
window = card.Window(compositor, wm)
manager = bind("wp_linux_drm_syncobj_manager_v1", 1)
sync = new()
send(manager, 1, sync, window.surface)
acquire, release = card.Timeline(manager), card.Timeline(manager)
seen, asked, size, point = set(), [], (0, 0), [0, 0]


def say(*words):
    with open(log, "a") as out:
        print(*words, file=out)


def hear():
    """Events taken in; a configure is noted, not yet acknowledged."""
    global size
    for obj, op, body in events():
        seen.add(obj)
        if obj == window.top and op == 0:
            size = struct.unpack("ii", body[:8])
        elif obj == window.xdg and op == 0:
            asked.append((struct.unpack("I", body[:4])[0], size))


def wait_for(what, holds, seconds=20.0):
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        hear()
        found = holds()
        if found:
            return found
        time.sleep(0.02)
    say("FAILED:", what)
    sys.exit(1)


def picture(w, h, colour):
    b = card.Buffer(gl, w, h, offered)
    b.fill(*colour)
    return card.wl_buffer(dmabuf, b), b


def commit(buffer, drawn=True):
    """Commits it; with `drawn` false its point is signalled later (the number returned)."""
    point[0] += 1
    point[1] += 1
    done = window.commit(buffer, sync, (acquire, point[0]), (release, point[1]))
    if drawn:
        acquire.signal(point[0])
    return done, point[0]


def acked(configure):
    send(window.xdg, 4, configure[0])


small, large, keep = picture(W, H, (0, 0, 1)), None, []
done, _ = commit(small[0])
wait_for("the first picture was not shown", lambda: done in seen)
time.sleep(0.5)

# it asks to fill the view and does, with a picture of that size
send(window.top, 9)
full = wait_for("never asked to fill the view", lambda: next((a for a in asked if a[1][0] > 1000), None))
acked(full)
large = picture(*full[1], (0, 1, 0))
done, _ = commit(large[0])
wait_for("the large picture was not shown", lambda: done in seen)
time.sleep(0.8)

# a commit whose drawing is not done, and then the request to be put back
later = picture(*full[1], (0, 1, 0))
waiting, wait_point = commit(later[0], drawn=False)
send(window.top, 10)
back = wait_for("never asked to be put back", lambda: next((a for a in asked if a[0] > full[0] and a[1][0] < 1000), None))
acked(back)
hear()
acquire.signal(wait_point)
wait_for("the commit set aside was not shown", lambda: waiting in seen)
time.sleep(0.5)
say("applied")
wait_for("never told to go on", lambda: os.path.exists(log + ".go"))
done, _ = commit(small[0])
wait_for("the small picture was not shown", lambda: done in seen)
say("done")
while True:
    hear()
    time.sleep(0.1)
