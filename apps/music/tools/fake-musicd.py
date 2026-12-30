#!/usr/bin/env python3
"""A player that makes no sound and speaks the socket's words, to try the front with.
What it was asked goes to FAKE_MUSICD_LOG, else to $HOME/fake-musicd.log."""
import math
import os
import selectors
import socket
import sys
import time

path = os.environ.get("OMAPLANE_MUSIC_SOCKET") or os.path.join(os.environ["XDG_RUNTIME_DIR"], "musicd.sock")
log = os.environ.get("FAKE_MUSICD_LOG") or os.path.join(os.environ.get("HOME", "/tmp"), "fake-musicd.log")

probe = socket.socket(socket.AF_UNIX)
try:
    probe.connect(path)
    sys.exit(0)
except OSError:
    pass
if os.path.exists(path):
    os.unlink(path)
server = socket.socket(socket.AF_UNIX)
server.bind(path)
os.chmod(path, 0o600)
server.listen()

names = ["Radio Paradise", "Jazz24", "FIP", "KEXP", "SomaFM Groove Salad", "Linn Classical", "Linn Jazz",
         "Mother Earth", "Radio Swiss Classic", "NTS 1", "WFMU", "Dublab", "Intense Radio", "JB Radio-2"]
stations = [(f"s{i}", f"{names[i % len(names)]}" + (f" {i // len(names) + 1}" if i >= len(names) else ""),
             ["Canada · Eclectic", "USA · Jazz", "France · Mixed", "UK · Classical"][i % 4],
             "24/96" if i % 5 == 0 else "") for i in range(40)]
state = {"how": "stopped", "id": "", "volume": 80, "since": 0.0}
fronts = {}
sel = selectors.DefaultSelector()
sel.register(server, selectors.EVENT_READ)


def note(text):
    if log:
        with open(log, "a") as f:
            f.write(text + "\n")


def send(conn, *lines):
    try:
        conn.sendall("".join(line + "\n" for line in lines).encode())
    except OSError:
        drop(conn)


def tell(*lines):
    for conn in list(fronts):
        send(conn, *lines)


def drop(conn):
    if conn in fronts:
        del fronts[conn]
        sel.unregister(conn)
        conn.close()


def state_line():
    return f"state\t{state['how']}\t{state['id']}\t"


def act(line):
    note(line)
    words = line.split("\t")
    if words[0] == "play" and len(words) > 2:
        state.update(how="connecting", id=words[2], since=time.monotonic())
        tell(state_line(), "track\t")
    elif words[0] == "stop":
        state["how"] = "stopped"
        tell(state_line())
    elif words[0] == "volume" and len(words) > 1:
        state["volume"] = int(words[1])
        tell(f"volume\t{state['volume']}")


note(f"started {os.getpid()}")
while True:
    for key, _ in sel.select(0.07):
        if key.fileobj is server:
            conn, _addr = server.accept()
            fronts[conn] = b""
            sel.register(conn, selectors.EVENT_READ)
            send(conn, "hello\t1", "source\tradio\tRadio", "can\tstop volume",
                 *[f"item\tradio\t{i}\t{t}\t{u}\t{q}" for i, t, u, q in stations],
                 f"items\tradio\t{len(stations)}", state_line(), f"volume\t{state['volume']}",
                 "track\tNina Simone - Sinnerman" if state["how"] == "playing" else "track\t")
            continue
        conn = key.fileobj
        data = conn.recv(4096)
        if not data:
            drop(conn)
            continue
        *lines, fronts[conn] = (fronts[conn] + data).split(b"\n")
        for line in lines:
            act(line.decode())
    now = time.monotonic()
    if state["how"] == "connecting" and now - state["since"] > 0.4:
        state["how"] = "playing"
        tell(state_line(), "track\tNina Simone - Sinnerman")
    if state["how"] == "playing":
        levels = (60 - i + 25 * math.sin(now * 5 + i * 0.55) + 14 * math.sin(now * 2.3 - i * 0.9) for i in range(32))
        tell("level\t" + "\t".join(str(int(max(0, min(100, v)))) for v in levels))
