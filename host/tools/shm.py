#!/usr/bin/env python3
"""shm.py MODE LOG [ARG]: an app whose pictures are in shared memory, against a host in a process of its own. A
test tool.
  flood SECONDS  whole pictures of one colour each, the next as soon as a buffer is free: never a frame callback.
                 LOG says `committed N` at the end, and the app stays
  drop FILE      red, then, once FILE says `window`, green in a buffer that is destroyed at once, and stays: LOG says
                 `destroyed`
  resize         300 pictures, each of a new size: LOG says `warm` after the first 100, then it waits for the file
                 LOG.go and says `resized` when all were shown, and stays
  subs           a red window in shared memory with a synchronised subsurface in its middle, step by step, each when
                 the file LOG.N is there: blue; green committed to the child alone, then the window; yellow from the
                 card likewise; blue likewise; green in a buffer destroyed before the window's commit. LOG says
                 `showed N`
  swap           a card picture and a shared memory one by turns, each when the file LOG.N is there: red on the
                 card, green, blue on the card, yellow"""
import mmap, os, sys, time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import card
from wire import bind, connect, events, new, send

W, H = 400, 300
RED, GREEN, BLUE, YELLOW = (b"\x00\x00\xff\xff", b"\x00\xff\x00\xff", b"\xff\x00\x00\xff", b"\x00\xff\xff\xff")
mode, log = sys.argv[1], sys.argv[2]


def say(*words):
    with open(log, "a") as out:
        print(*words, file=out)


connect(os.environ.get("OMAPLANE_SOCKET") or os.environ["WAYLAND_DISPLAY"])
compositor, wm, shm = bind("wl_compositor", 4), bind("xdg_wm_base", 2), bind("wl_shm", 1)
# what was heard of: released buffers, frames done
heard = set()


def hear():
    heard.update(obj for obj, op, body in events())


def wait_for(holds, seconds=5.0):
    until = time.monotonic() + seconds
    while not holds():
        assert time.monotonic() < until, "no answer"
        time.sleep(0.0005)
        hear()


class Picture:
    def __init__(self, w=W, h=H):
        self.size, fd = w * h * 4, os.memfd_create("shm")
        os.ftruncate(fd, self.size)
        self.memory = mmap.mmap(fd, self.size)
        pool, self.id = new(), new()
        send(shm, 0, pool, self.size, fd=fd)
        send(pool, 0, self.id, 0, w, h, w * 4, 1)
        send(pool, 1)
        os.close(fd)

    def fill(self, colour):
        self.memory[:] = colour * (self.size // 4)

    def destroy(self):
        send(self.id, 0)
        self.memory.close()


window = card.Window(compositor, wm)


def shown(buffer):
    done = window.commit(buffer)
    wait_for(lambda: done in heard)


def stay():
    while True:
        time.sleep(0.05)
        hear()


if mode == "flood":
    pictures = [Picture() for _ in range(3)]
    free, used, n = list(pictures), {}, 0
    until = time.monotonic() + float(sys.argv[3])
    colours = (RED, GREEN, BLUE, YELLOW)
    while time.monotonic() < until:
        if not free:
            wait_for(lambda: any(b in heard for b in used))
            for b in [b for b in used if b in heard]:
                heard.discard(b)
                free.append(used.pop(b))
        p = free.pop(0)
        p.fill(colours[n % 4])
        send(window.surface, 1, p.id, 0, 0)
        send(window.surface, 9, 0, 0, W, H)
        send(window.surface, 6)
        used[p.id] = p
        n += 1
    say("committed", n)
    stay()
elif mode == "drop":
    def commit(p):
        send(window.surface, 1, p.id, 0, 0)
        send(window.surface, 9, 0, 0, W, H)
        send(window.surface, 6)
        hear()

    first, second = Picture(), Picture()
    first.fill(RED)
    second.fill(GREEN)
    commit(first)
    wait_for(lambda: os.path.exists(sys.argv[3]) and "window" in open(sys.argv[3]).read(), 10)
    commit(second)
    second.destroy()
    hear()
    say("destroyed")
    stay()
elif mode == "resize":
    last = None
    for n in range(300):
        p = Picture(200 + n % 150 * 2, 160 + n % 70 * 2)
        p.fill(GREEN)
        shown(p.id)
        if last:
            last.destroy()
        last = p
        if n == 99:
            say("warm")
            wait_for(lambda: os.path.exists(log + ".go"), 30)
    say("resized")
    stay()
elif mode == "subs":
    subcompositor = bind("wl_subcompositor", 1)
    child, place = new(), new()
    send(compositor, 0, child)
    send(subcompositor, 1, place, child, window.surface)
    send(place, 1, 150, 100)
    dmabuf = bind("zwp_linux_dmabuf_v1", 3)
    offered = card.modifiers(dmabuf)
    gl = card.Gl()
    buffer = card.Buffer(gl, 100, 100, offered)
    buffer.fill(1, 1, 0)
    yellow = card.wl_buffer(dmabuf, buffer)
    parent = Picture()
    parent.fill(RED)

    def on_child(buffer):
        send(child, 1, buffer, 0, 0)
        send(child, 9, 0, 0, 100, 100)
        send(child, 6)

    def on_window():
        done = new()
        send(window.surface, 3, done)
        send(window.surface, 6)
        wait_for(lambda: done in heard)

    def small(colour):
        p = Picture(100, 100)
        p.fill(colour)
        return p

    def last():
        p = small(GREEN)
        on_child(p.id)
        p.destroy()

    def first():
        on_child(small(BLUE).id)
        shown(parent.id)

    steps = (first, lambda: on_child(small(GREEN).id), on_window, lambda: on_child(yellow), on_window,
             lambda: on_child(small(BLUE).id), on_window, last, on_window)
    for n, step in enumerate(steps):
        wait_for(lambda: os.path.exists(f"{log}.{n}"), 30)
        step()
        hear()
        say("showed", n)
    stay()
elif mode == "swap":
    dmabuf = bind("zwp_linux_dmabuf_v1", 3)
    offered = card.modifiers(dmabuf)
    gl = card.Gl()

    def on_card(r, g, b):
        buffer = card.Buffer(gl, W, H, offered)
        buffer.fill(r, g, b)
        return card.wl_buffer(dmabuf, buffer)

    green, yellow = Picture(), Picture()
    green.fill(GREEN)
    yellow.fill(YELLOW)
    for n, buffer in enumerate((on_card(1, 0, 0), green.id, on_card(0, 0, 1), yellow.id)):
        wait_for(lambda: os.path.exists(f"{log}.{n}"), 30)
        shown(buffer)
        say("showed", n)
    stay()
