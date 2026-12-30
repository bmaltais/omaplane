#!/usr/bin/env python3
"""clipper.py LOG FIFO [tiny|control]: an app for the clipboard checks. Raw Wayland (wire.py), one window. It does
what FIFO says, a line each, and writes what happens to it to LOG, a line each. A test tool: the host is Blood.
With `tiny` its window is one pixel, as a helper's is; with `control` it has no window and reads, sets and watches
both selections through wlr's data-control.

Commands (BOARD is `clipboard` or `primary`):
  copy BOARD TYPE=SPEC...  offers these types; SPEC is text, `@FILE` for its bytes, or `never` (no answer)
  paste BOARD TYPE         asks for TYPE of the offer: logs `got BOARD TYPE LENGTH SHA1`, or `no offer`
  old BOARD TYPE           the same from the offer before this one
  serial BOARD N           copies with serial N
  drop BOARD               destroys its own source
  many BOARD N             N copies one after another, each source destroying the last
  hostile                  types too long and too many
  drag [ACTIONS TEXT]      starts a drag of TEXT with the last serial (no ACTIONS: of nothing much, copy)
  take ACTIONS PREFERRED   from now on accepts text/plain of a drag, and on a drop reads it and says `finish`
  twice BOARD              sets its source a second time, which data-control forbids
  front TOKEN              asks for the front (xdg-activation) with TOKEN, `@FILE` for the one in it: logs `asked`
  quit

Logged: `keys on`, `keys off`, `offer BOARD TYPES` (or `offer BOARD none`), `cancelled BOARD`, `send BOARD TYPE`,
`serial` and `closed`; of the pointer `pointer in`, `pointer out`, `press`, `release`; of a drag `dnd enter|leave|drop`,
`performed`, `finished` and `action N` (the source's)."""
import hashlib
import os
import select
import struct
import sys
import threading

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wire
from wire import bind, connect, new, send

log_file = open(sys.argv[1], "a", buffering=1)
lock = threading.Lock()


def log(line):
    with lock:
        log_file.write(line + "\n")


connect(os.environ.get("WAYLAND_DISPLAY", "omaplane-host"))
compositor, shm = bind("wl_compositor", 4), bind("wl_shm", 1)
wm, seat = bind("xdg_wm_base", 2), bind("wl_seat", 5)

MODE = sys.argv[3] if len(sys.argv) > 3 else ""
# The two selections, and data-control's face of them, differ only in their opcodes.
BOARDS = {}
kinds = {}  # object -> (what, board)


class Board:
    def __init__(self, name, manager, set_selection, receive, send_event, selection_event, destroy_source, destroy_offer):
        self.name, self.manager = name, manager
        self.set_selection, self.receive, self.send_event = set_selection, receive, send_event
        self.selection_event, self.destroy_source, self.destroy_offer = selection_event, destroy_source, destroy_offer
        self.source, self.data = 0, {}
        self.offer, self.before = 0, 0
        self.device = new()
        send(manager, 1, self.device, seat)
        kinds[self.device] = ("device", self)


offers = {}  # offer object -> (board, types)
if MODE == "control":
    control = bind("zwlr_data_control_manager_v1", 2)
    BOARDS["clipboard"] = Board("clipboard", control, 0, 0, 0, 1, 1, 1)
    BOARDS["primary"] = Board("primary", control, 2, 0, 0, 3, 1, 1)
else:
    BOARDS["clipboard"] = Board("clipboard", bind("wl_data_device_manager", 3), 1, 1, 1, 5, 1, 2)
    if "zwp_primary_selection_device_manager_v1" in wire.globals_:
        BOARDS["primary"] = Board("primary", bind("zwp_primary_selection_device_manager_v1", 1), 0, 0, 0, 1, 1, 1)
    else:
        log("no primary")

keyboard, pointer = new(), new()
send(seat, 1, keyboard)
send(seat, 0, pointer)

window = xdg = top = 0
if MODE != "control":
    window, xdg, top = new(), new(), new()
    send(compositor, 0, window)
    send(wm, 2, xdg, window)
    send(xdg, 1, top)
    send(top, 2, "Clipper")
    send(top, 3, "test-clipper")
    send(window, 6)

serial = 0
mapped = False
wish = None  # (actions, preferred) for a drag that comes by
dragged = 0  # the offer of the drag that is over this app


def show():
    w, h = (1, 1) if MODE == "tiny" else (160, 100)
    fd = os.memfd_create("clipper")
    os.ftruncate(fd, w * h * 4)
    os.pwrite(fd, struct.pack("I", 0xFF406080) * (w * h), 0)
    pool, buf = new(), new()
    send(shm, 0, pool, w * h * 4, fd=fd)
    send(pool, 0, buf, 0, w, h, w * 4, 0)
    send(window, 1, buf, 0, 0)
    send(window, 6)
    os.close(fd)


def text(body, at=0):
    n = struct.unpack_from("I", body, at)[0]
    return body[at + 4 : at + 3 + n].decode()


def write(fd, data):
    try:
        with os.fdopen(fd, "wb") as out:
            out.write(data)
    except OSError:
        pass


unanswered = []  # descriptors of `never`, kept open


def answer(board, kind, fd):
    log(f"send {board.name} {kind}")
    data = board.data.get(kind)
    if data is None:
        os.close(fd)
    elif data == "never":
        unanswered.append(fd)
    else:
        threading.Thread(target=write, args=(fd, data), daemon=True).start()


def handle(obj, op, body):
    global serial, mapped, dragged
    if obj == xdg and op == 0:
        send(xdg, 4, struct.unpack("I", body)[0])
        if not mapped:
            mapped = True
            show()
    elif obj == keyboard:
        if op == 0:
            os.close(wire.fds.pop(0))
        elif op == 1:
            serial = struct.unpack_from("I", body)[0]
            log("keys on")
        elif op == 2:
            log("keys off")
        elif op == 3:
            serial = struct.unpack_from("I", body)[0]
    elif obj == pointer and op == 0:
        log("pointer in")
    elif obj == pointer and op == 1:
        log("pointer out")
    elif obj == pointer and op == 3:
        serial = struct.unpack_from("I", body)[0]
        log("press" if struct.unpack_from("4I", body)[3] else "release")
    elif obj in kinds:
        what, board = kinds[obj]
        if what == "device" and op == 0:
            made = struct.unpack("I", body)[0]
            offers[made] = (board, [])
            kinds[made] = ("offer", board)
        elif what == "device" and op == board.selection_event:
            made = struct.unpack("I", body)[0]
            # the one before the last is done with
            if board.before:
                send(board.before, board.destroy_offer)
                offers.pop(board.before, None)
            board.before, board.offer = board.offer, made
            log(f"offer {board.name} {','.join(offers[made][1]) if made else 'none'}")
        elif what == "device" and MODE != "control" and board.name == "clipboard" and op in (1, 2, 4):
            if op == 1:
                entered, dragged = struct.unpack_from("I", body)[0], struct.unpack_from("I", body, 16)[0]
                log("dnd enter")
                if wish and dragged:
                    send(dragged, 0, entered, "text/plain")
                    send(dragged, 4, *wish)
            elif op == 2:
                log("dnd leave")
            else:
                log("dnd drop")
                receive(board, dragged, "text/plain", lambda offer=dragged: send(offer, 3))
        elif what == "offer" and op == 0 and obj in offers:
            offers[obj][1].append(text(body))
        elif what == "source" and op == board.send_event:
            answer(board, text(body), wire.fds.pop(0))
        elif what == "source" and op == board.send_event + 1:
            log(f"cancelled {board.name}")
        elif what == "source" and op in (3, 4):
            log("performed" if op == 3 else "finished")
        elif what == "source" and op == 5:
            log(f"action {struct.unpack('I', body)[0]}")


def source(board, data):
    """A new source that offers `data`, and the one before it gone."""
    made = new()
    send(board.manager, 0, made)
    kinds[made] = ("source", board)
    for kind in data:
        send(made, 0, kind)
    return made


def copy(board, data, at):
    before, board.source, board.data = board.source, source(board, data), data
    set_source(board, at)
    if before:
        send(before, board.destroy_source)


def set_source(board, at):
    """data-control asks for no serial."""
    send(board.device, board.set_selection, board.source, *([] if MODE == "control" else [at]))


def receive(board, offer, kind, then=None):
    if not offer:
        log(f"got {board.name} {kind} no offer")
        return
    r, w = os.pipe()
    send(offer, board.receive, kind, fd=w)
    os.close(w)
    log(f"pasting {board.name} {kind}")

    def read():
        with os.fdopen(r, "rb") as pipe:
            data = pipe.read()
        log(f"got {board.name} {kind} {len(data)} {hashlib.sha1(data).hexdigest()}")
        if then:
            then()

    threading.Thread(target=read, daemon=True).start()


def spec(value):
    if value == "never":
        return value
    if value.startswith("@"):
        with open(value[1:], "rb") as f:
            return f.read()
    return value.encode()


def command(words):
    global wish
    what, args = words[0], words[1:]
    if what == "copy":
        copy(BOARDS[args[0]], {k: spec(v) for k, v in (a.rsplit("=", 1) for a in args[1:])}, serial)
    elif what in ("paste", "old"):
        board = BOARDS[args[0]]
        receive(board, board.offer if what == "paste" else board.before, args[1])
    elif what == "serial":
        copy(BOARDS[args[0]], {"text/plain": b"refused"}, int(args[1]))
        log("serial")
    elif what == "drop":
        board = BOARDS[args[0]]
        send(board.source, board.destroy_source)
        board.source = 0
    elif what == "many":
        board = BOARDS[args[0]]
        for i in range(int(args[1])):
            copy(board, {"text/plain": b"one of many"}, serial)
    elif what == "hostile":
        kinds_ = ["long/" + "x" * 3000, "text/plain"] + [f"many/{i}" for i in range(400)]
        board = BOARDS["clipboard"]
        copy(board, {k: b"hostile" for k in kinds_}, serial)
    elif what == "twice":
        set_source(BOARDS[args[0]], serial)
    elif what == "front":
        activation = bind("xdg_activation_v1", 1)
        send(activation, 2, spec(args[0]).decode().strip(), window)
        log("asked")
    elif what == "take":
        wish = (int(args[0]), int(args[1]))
    elif what == "drag":
        board = BOARDS["clipboard"]
        board.data = {"text/plain": args[1].encode() if args else b"dragged"}
        made = source(board, board.data)
        if args:
            send(made, 2, int(args[0]))
        icon = new()
        send(compositor, 0, icon)
        send(board.device, 0, made, window, icon, serial)


fifo = os.open(sys.argv[2], os.O_RDWR | os.O_NONBLOCK)
typed = b""
wire.s.settimeout(None)
try:
    while True:
        ready, _, _ = select.select([wire.s, fifo], [], [])
        if fifo in ready:
            typed += os.read(fifo, 4096)
            while b"\n" in typed:
                line, typed = typed.split(b"\n", 1)
                words = line.decode().split(" ")
                if words[0] == "quit":
                    sys.exit(0)
                command(words)
        if wire.s in ready:
            for event in wire.read():
                handle(*event)
except ConnectionError as why:
    log(f"closed {why}")
