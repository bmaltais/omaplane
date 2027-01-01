#!/usr/bin/env python3
"""The watcher and a few made-up programs with a sign, for tools/tray.sh: the raw bus protocol, on the check's own
bus only. What is asked of them is written to LOG, one line each; FIFO takes commands: watch, unwatch, add NAME,
remove NAME, status NAME STATUS.   tray_standin.py SOCKET FIFO LOG ICONS NAME..."""
import os
import select
import socket
import struct
import sys

WATCHER = "org.kde.StatusNotifierWatcher"
ITEM = "org.kde.StatusNotifierItem"
MENU = "com.canonical.dbusmenu"
DAEMON = "org.freedesktop.DBus"
PROPS = "org.freedesktop.DBus.Properties"
ALIGN = {"y": 1, "b": 4, "n": 2, "q": 2, "i": 4, "u": 4, "s": 4, "o": 4, "g": 1, "v": 1, "a": 4, "(": 8, "{": 8}


def single(sig, at):
    """The end of the one complete type that starts at sig[at]."""
    if sig[at] == "a":
        return single(sig, at + 1)
    if sig[at] in "({":
        deep = 0
        while True:
            deep += sig[at] in "({"
            deep -= sig[at] in ")}"
            at += 1
            if not deep:
                return at
    return at + 1


def types(sig):
    at = 0
    while at < len(sig):
        end = single(sig, at)
        yield sig[at:end]
        at = end


def write(out, sig, value):
    out += b"\0" * (-len(out) % ALIGN[sig[0]])
    if sig in "ybnqiu":
        out += struct.pack("<" + {"y": "B", "b": "I", "n": "h", "q": "H", "i": "i", "u": "I"}[sig], value)
    elif sig in "so":
        raw = value.encode()
        out += struct.pack("<I", len(raw)) + raw + b"\0"
    elif sig == "g":
        out += bytes([len(value)]) + value.encode() + b"\0"
    elif sig == "v":
        write(out, "g", value[0])
        write(out, value[0], value[1])
    elif sig[0] == "a":
        length = len(out)
        out += b"\0\0\0\0"
        out += b"\0" * (-len(out) % ALIGN[sig[1]])
        start = len(out)
        if sig[1] == "y":
            out += value
        else:
            for item in value.items() if isinstance(value, dict) else value:
                write(out, sig[1:], item)
        struct.pack_into("<I", out, length, len(out) - start)
    else:
        for part, item in zip(types(sig[1:-1]), value):
            write(out, part, item)


def read(data, at, sig):
    at += -at % ALIGN[sig[0]]
    if sig in "ybnqiu":
        code = {"y": "B", "b": "I", "n": "h", "q": "H", "i": "i", "u": "I"}[sig]
        return struct.unpack_from("<" + code, data, at)[0], at + struct.calcsize(code)
    if sig in "so":
        n = struct.unpack_from("<I", data, at)[0]
        return data[at + 4:at + 4 + n].decode(), at + 5 + n
    if sig == "g":
        n = data[at]
        return data[at + 1:at + 1 + n].decode(), at + 2 + n
    if sig == "v":
        inner, at = read(data, at, "g")
        return read(data, at, inner)
    if sig[0] == "a":
        n, at = read(data, at, "u")
        at += -at % ALIGN[sig[1]]
        end, out = at + n, []
        while at < end:
            item, at = read(data, at, sig[1:])
            out.append(item)
        return out, at
    out = []
    for part in types(sig[1:-1]):
        item, at = read(data, at, part)
        out.append(item)
    return out, at


def pixmap(side, rgb):
    """A disc of one colour with a light middle, as `a r g b`."""
    out, mid = bytearray(), (side - 1) / 2
    for y in range(side):
        for x in range(side):
            d = ((x - mid) ** 2 + (y - mid) ** 2) ** 0.5
            a = int(255 * min(max(side / 2 - d, 0), 1))
            out += bytes([a]) + bytes((240, 240, 240) if d < side / 6 else rgb)
    return [[side, side, bytes(out)]]


class Bus:
    def __init__(self, path):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.connect(path)
        self.sock.sendall(b"\0AUTH EXTERNAL " + str(os.getuid()).encode().hex().encode() + b"\r\n")
        assert self.sock.recv(200).startswith(b"OK")
        self.sock.sendall(b"BEGIN\r\n")
        self.got, self.serial = b"", 0

    def send(self, kind, fields, sig="", values=()):
        self.serial += 1
        body = bytearray()
        for part, value in zip(types(sig), values):
            write(body, part, value)
        if sig:
            fields = fields + [(8, ("g", sig))]
        head = bytearray()
        for part, value in zip("yyyyuu", (ord("l"), kind, 1 if kind != 1 else 0, 1, len(body), self.serial)):
            write(head, part, value)
        write(head, "a(yv)", fields)
        head += b"\0" * (-len(head) % 8)
        self.sock.sendall(head + body)

    def call(self, dest, path, interface, member, sig="", values=()):
        self.send(1, [(1, ("o", path)), (2, ("s", interface)), (3, ("s", member)), (6, ("s", dest))], sig, values)

    def reply(self, to, sig="", values=()):
        self.send(2, [(5, ("u", to["serial"])), (6, ("s", to["sender"]))], sig, values)

    def refuse(self, to, name="org.freedesktop.DBus.Error.UnknownMethod"):
        self.send(3, [(4, ("s", name)), (5, ("u", to["serial"])), (6, ("s", to["sender"]))])

    def signal(self, path, interface, member, sig="", values=()):
        self.send(4, [(1, ("o", path)), (2, ("s", interface)), (3, ("s", member))], sig, values)

    def messages(self):
        chunk = self.sock.recv(65536)
        if not chunk:
            sys.exit(0)
        self.got += chunk
        while len(self.got) >= 16:
            body_len, serial, fields_len = struct.unpack_from("<III", self.got, 4)
            start = 16 + fields_len + (-fields_len % 8)
            if len(self.got) < start + body_len:
                return
            data, self.got = self.got[:start + body_len], self.got[start + body_len:]
            message = {"kind": data[1], "serial": serial, "sender": "", "path": "", "interface": "", "member": "", "sig": ""}
            for code, value in read(data, 12, "a(yv)")[0]:
                message[{1: "path", 2: "interface", 3: "member", 7: "sender", 8: "sig"}.get(code, "other")] = value
            values, at = [], 0
            for part in types(message["sig"]):
                value, at = read(data[start:], at, part)
                values.append(value)
            message["values"] = values
            yield message


def row(ident, label="", children=(), **props):
    out = {"label": ("s", label)} if label else {}
    for key, value in props.items():
        out[key.replace("_", "-")] = ("b" if isinstance(value, bool) else "i" if isinstance(value, int) else "s", value)
    return [ident, out, [("(ia{sv}av)", child) for child in children]]


CHAT_MENU = row(0, children=[
    row(1, "_Open chat"),
    row(2, type="separator"),
    row(3, "Do not disturb", toggle_type="checkmark", toggle_state=1),
    row(4, "Offline", enabled=False),
    row(5, "Status", [row(6, "Away"), row(7, "Busy")], children_display="submenu"),
    row(9, "Hidden", visible=False),
    row(8, "Quit"),
])


def items(icons):
    named = lambda name: {"IconName": ("s", name), "IconThemePath": ("s", icons)}
    return {
        # a named icon out of its own folder, and a menu with a submenu
        "chat": {"Status": ("s", "Active"), "Title": ("s", "Chat"), **named("stand-chat"), "Menu": ("o", "/menu/chat")},
        # pixels only, and no menu
        "sync": {"Status": ("s", "Active"), "Title": ("s", "Sync"), "IconPixmap": ("a(iiay)", pixmap(32, (32, 150, 90))),
                 "ToolTip": ("(sa(iiay)ss)", ["", [], "Sync: up to date", ""])},
        # nothing but its menu
        "vpn": {"Status": ("s", "Active"), "Title": ("s", "VPN"), **named("stand-vpn"), "Menu": ("o", "/menu/vpn"),
                "ItemIsMenu": ("b", True)},
        # passive, and its picture is a pipe nobody writes
        "quiet": {"Status": ("s", "Passive"), "Title": ("s", "Quiet"), "IconName": ("s", icons + "/pipe.png")},
        # answers for its properties and nothing else
        "mute": {"Status": ("s", "Active"), "Title": ("s", "Mute"), "IconName": ("s", icons + "/stand-mute.svg"), "Menu": ("o", "/menu/mute")},
        # never answers at all
        "stuck": {},
        # nonsense: a picture too large, a name that climbs out, a title without end
        "junk": {"Status": ("s", "Whatever"), "Title": ("s", "junk\x01 " * 4000), "IconName": ("s", "../../junk"),
                 "IconPixmap": ("a(iiay)", [[4096, 4096, b"\0" * 16], [-1, 2, b""]]), "Menu": ("o", "/menu/junk")},
    }


def main():
    path, fifo, log_path, icons, *first = sys.argv[1:]
    bus, log = Bus(path), open(log_path, "a", buffering=1)
    known, there, watching = items(icons), [], False
    bus.call(DAEMON, "/org/freedesktop/DBus", DAEMON, "Hello")
    pipe = os.open(fifo, os.O_RDWR | os.O_NONBLOCK)
    id_of = lambda name: "/StatusNotifierItem/" + name
    me = [""]

    def command(words):
        nonlocal watching
        if words[0] == "watch":
            watching = True
            bus.call(DAEMON, "/org/freedesktop/DBus", DAEMON, "RequestName", "su", (WATCHER, 4))
        elif words[0] == "unwatch":
            watching = False
            bus.call(DAEMON, "/org/freedesktop/DBus", DAEMON, "ReleaseName", "s", (WATCHER,))
        elif words[0] == "add":
            there.append(words[1])
            if watching:
                bus.signal("/StatusNotifierWatcher", WATCHER, "StatusNotifierItemRegistered", "s", (me[0] + id_of(words[1]),))
        elif words[0] == "remove":
            there.remove(words[1])
            bus.signal("/StatusNotifierWatcher", WATCHER, "StatusNotifierItemUnregistered", "s", (me[0] + id_of(words[1]),))
        elif words[0] == "status":
            known[words[1]]["Status"] = ("s", words[2])
            bus.signal(id_of(words[1]), ITEM, "NewStatus", "s", (words[2],))
        log.write("did " + " ".join(words) + "\n")

    def answer(m):
        name = m["path"].rsplit("/", 1)[-1]
        member = m["member"]
        if m["path"] == "/StatusNotifierWatcher":
            if member == "RegisterStatusNotifierHost":
                log.write("host registered\n")
            elif member == "Get":
                bus.reply(m, "v", (("as", [me[0] + id_of(n) for n in there]),))
        elif name not in known:
            bus.refuse(m)
        elif member == "GetAll":
            log.write("GetAll %s\n" % name)
            if name != "stuck":
                bus.reply(m, "a{sv}", (known[name],))
        elif member in ("Activate", "SecondaryActivate", "ContextMenu"):
            log.write("%s %s %d %d\n" % (member, name, *m["values"]))
            if name != "mute":
                bus.reply(m)
        elif member == "AboutToShow":
            log.write("AboutToShow %s %d\n" % (name, m["values"][0]))
        elif member == "GetLayout":
            log.write("GetLayout %s\n" % name)
            if name == "chat":
                bus.reply(m, "u(ia{sv}av)", (1, CHAT_MENU))
            elif name == "vpn":
                bus.reply(m, "u(ia{sv}av)", (1, row(0, children=[row(11, "Connect"), row(12, "Disconnect", enabled=False)])))
            elif name == "junk":
                # a menu of separators and rows without words: nothing to show
                bus.reply(m, "u(ia{sv}av)", (1, row(0, children=[row(1, type="separator"), row(2), row(3, type="separator")])))
        elif member == "Event":
            log.write("Event %s %d %s\n" % (name, m["values"][0], m["values"][1]))

    waiting = b""
    while True:
        ready = select.select([bus.sock, pipe] if me[0] else [bus.sock], [], [])[0]
        if bus.sock in ready:
            for m in bus.messages():
                if m["kind"] == 1:
                    answer(m)
                elif m["kind"] == 2 and not me[0] and m["sig"] == "s":
                    me[0] = m["values"][0]
                    there.extend(first)
                    log.write("up\n")
        if pipe in ready:
            waiting += os.read(pipe, 4096)
            while b"\n" in waiting:
                line, waiting = waiting.split(b"\n", 1)
                command(line.decode().split())


if __name__ == "__main__":
    main()
