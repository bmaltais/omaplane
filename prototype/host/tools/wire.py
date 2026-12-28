"""The few lines of raw Wayland that the test clients share. A test tool."""
import array, mmap, os, socket, struct

s = socket.socket(socket.AF_UNIX)
globals_ = {}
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
            body += struct.pack("I", a & 0xFFFFFFFF)
    data = struct.pack("II", obj, (8 + len(body)) << 16 | op) + body
    extra = [(socket.SOL_SOCKET, socket.SCM_RIGHTS, array.array("i", [fd]))] if fd is not None else []
    try:
        s.sendmsg([data], extra)
    except BrokenPipeError:
        pass  # the server ended us already: the next read says why


pending = b""
# files that came with events (a keymap), oldest first
fds = []


def read():
    """The next events (object, opcode, body), waiting for at least one; raises on a protocol error or a closed
    connection, and socket.timeout when nothing comes."""
    global pending
    out = []
    while True:
        while len(pending) >= 8:
            obj, word = struct.unpack_from("II", pending)
            size = word >> 16
            if len(pending) < size:
                break
            out.append((obj, word & 0xFFFF, pending[8:size]))
            if obj == 1 and word & 0xFFFF == 0:
                code, n = struct.unpack_from("II", pending, 12)
                raise Refused(code, pending[20 : 19 + n].decode())
            pending = pending[size:]
        if out:
            return out
        more, extra, _, _ = s.recvmsg(65536, socket.CMSG_SPACE(64))
        for level, kind, data in extra:
            if level == socket.SOL_SOCKET and kind == socket.SCM_RIGHTS:
                fds.extend(array.array("i", data[: len(data) // 4 * 4]))
        if not more:
            raise ConnectionError("closed")
        pending += more


def events():
    """Events up to the answer of a wl_display.sync."""
    done = new()
    send(1, 0, done)
    out = []
    while True:
        batch = read()
        out += batch
        # with what came after the answer: it would be lost otherwise
        if any(obj == done for obj, _, _ in batch):
            return out


registry = 0


class Refused(ConnectionError):
    """A protocol error from the server: its code and message."""

    def __init__(self, code, why):
        super().__init__(why)
        self.code = code


def reset():
    """Forgets the connection, for the next one."""
    global s, last, pending, registry
    s.close()
    s, last, pending, registry = socket.socket(socket.AF_UNIX), 1, b"", 0
    globals_.clear()


def connect(name):
    """Connects to the socket `name` under XDG_RUNTIME_DIR and hears which globals there are."""
    global registry
    s.settimeout(3)
    s.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], name))
    registry = new()
    send(1, 1, registry)
    for obj, op, body in events():
        if obj == registry:
            name_, n = struct.unpack_from("II", body)
            globals_[body[8 : 7 + n].decode()] = name_


def bind(interface, version):
    i = new()
    send(registry, 0, globals_[interface], interface, version, i)
    return i
