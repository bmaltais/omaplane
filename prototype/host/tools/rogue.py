#!/usr/bin/env python3
"""rogue.py CASE: a few lines of raw Wayland that break a rule. Exits 0 when the host ends this client (or,
for the cases that are allowed, goes on answering it). A test tool: the host is Blood."""
import array, mmap, os, socket, struct, sys

s = socket.socket(socket.AF_UNIX)
s.settimeout(3)
s.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ.get("OMAPLANE_SOCKET", "omaplane-host")))
last = 1


def new():
    global last
    last += 1
    return last


def send(obj, op, *args, fd=None):
    body = b""
    for a in args:
        if isinstance(a, str):
            t = a.encode() + b"\0"
            body += struct.pack("I", len(t)) + t + b"\0" * (-len(t) % 4)
        else:
            body += struct.pack("i", a)
    data = struct.pack("II", obj, (8 + len(body)) << 16 | op) + body
    extra = [(socket.SOL_SOCKET, socket.SCM_RIGHTS, array.array("i", [fd]))] if fd is not None else []
    s.sendmsg([data], extra)


def events():
    """Events up to the answer of a wl_display.sync; raises on a protocol error or a closed connection."""
    done = new()
    send(1, 0, done)
    buf, out = b"", []
    while True:
        while len(buf) >= 8:
            obj, word = struct.unpack_from("II", buf)
            size = word >> 16
            if len(buf) < size:
                break
            out.append((obj, word & 0xFFFF, buf[8:size]))
            if obj == 1 and word & 0xFFFF == 0:
                raise ConnectionError(buf[20:size].split(b"\0")[0].decode())
            buf = buf[size:]
            if out[-1][0] == done:
                return out
        more = s.recv(65536)
        if not more:
            raise ConnectionError("closed")
        buf += more


registry = new()
send(1, 1, registry)
globals_ = {}
for obj, op, body in events():
    if obj == registry:
        name, n = struct.unpack_from("II", body)
        globals_[body[8 : 7 + n].decode()] = name


def bind(interface, version):
    i = new()
    send(registry, 0, globals_[interface], interface, version, i)
    return i


compositor, shm, wm = bind("wl_compositor", 4), bind("wl_shm", 1), bind("xdg_wm_base", 2)


def surface():
    i = new()
    send(compositor, 0, i)
    return i


def buffer(w, h, stride):
    fd = os.memfd_create("rogue")
    os.ftruncate(fd, max(stride * h, 4096))
    pool, buf = new(), new()
    send(shm, 0, pool, max(stride * h, 4096), fd=fd)
    send(pool, 0, buf, 0, w, h, stride, 1)
    return buf, fd


def window():
    sf, xs, top = surface(), new(), new()
    send(wm, 2, xs, sf)
    send(xs, 1, top)
    send(sf, 6)
    for obj, op, body in events():
        if obj == xs:
            send(xs, 4, struct.unpack("I", body)[0])
    return sf


case = sys.argv[1]
allowed = case == "destroyed-buffer"
try:
    if case == "stride":
        sf = window()
        buf, _ = buffer(1000, 10, 1000)
        send(sf, 1, buf, 0, 0)
        send(sf, 6)
    elif case == "huge":
        sf = window()
        buf, _ = buffer(9000, 2, 36000)
        send(sf, 1, buf, 0, 0)
        send(sf, 6)
    elif case == "shrunk-pool":
        sf = window()
        buf, fd = buffer(64, 64, 256)
        os.ftruncate(fd, 0)
        send(sf, 1, buf, 0, 0)
        send(sf, 6)
    elif case == "loop":
        sub = bind("wl_subcompositor", 1)
        a, b = surface(), surface()
        send(sub, 1, new(), b, a)
        send(sub, 1, new(), a, b)
    elif case == "wrong-object":
        region = new()
        send(compositor, 1, region)
        send(wm, 2, new(), region)
    elif case == "garbage":
        s.sendall(os.urandom(256))
    elif case == "destroyed-buffer":
        sf = window()
        buf, _ = buffer(64, 64, 256)
        send(sf, 1, buf, 0, 0)
        send(buf, 0)
        send(sf, 6)
    events()
    events()
except (ConnectionError, BrokenPipeError, socket.timeout) as e:
    print(f"{case}: ended: {e}")
    sys.exit(1 if allowed or isinstance(e, socket.timeout) else 0)
print(f"{case}: still connected")
sys.exit(0 if allowed else 1)
