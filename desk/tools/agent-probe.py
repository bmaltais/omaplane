#!/usr/bin/env python3
"""What the shell client never sends, to the desk's agent socket (tools/agent-link.sh): prints one line a check.

    agent-probe.py SOCKET
"""

import socket
import sys
import time


def dial(path):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(8)
    s.connect(path)
    return s


def line(s):
    got = b""
    while not got.endswith(b"\n"):
        more = s.recv(65536)
        if not more:
            return ""
        got += more
    return got.decode()


def closed(s, send):
    """Whether the desk ends the connection on `send`."""
    try:
        s.sendall(send)
        return line(s) == ""
    except (BrokenPipeError, ConnectionResetError):
        return True


def main(path):
    hello = b'{"id":7,"ask":"hello"}\n'
    for word, sent in (
        ("not-json", b"not json\n"),
        ("not-object", b"[1]\n"),
        ("not-utf8", b'{"id":1,"ask":"\xff"}\n'),
        ("too-long", b"x" * 70000),
        ("deep", b"[" * 60000 + b"\n"),
    ):
        print(word, "closed" if closed(dial(path), sent) else "OPEN", flush=True)

    # four stay, a fifth is turned away
    four = [dial(path) for _ in range(4)]
    for s in four:
        s.sendall(hello)
        line(s)
    print("fifth", "closed" if closed(dial(path), hello) else "OPEN", flush=True)
    for s in four:
        s.close()
    time.sleep(0.3)

    # a line in two halves, and two lines in one
    s = dial(path)
    s.sendall(hello[:9])
    time.sleep(0.2)
    s.sendall(hello[9:] + hello)
    two = line(s)
    while two.count("\n") < 2:
        two += line(s)
    print("split", "answered" if two.count('"id":7,"done":true') == 2 else "WRONG", flush=True)
    s.close()

    # one that asks for much and reads nothing is dropped, and the desk goes on
    deaf = dial(path)
    deaf.settimeout(2)
    try:
        for _ in range(4000):
            deaf.sendall(b'{"id":1,"ask":"actions"}\n')
    except (BrokenPipeError, ConnectionResetError, TimeoutError):
        pass
    s = dial(path)
    s.sendall(hello)
    print("beside-deaf", "answered" if '"done":true' in line(s) else "WRONG", flush=True)
    s.close()
    # the desk gives such a one ten seconds at most
    time.sleep(12)
    got = 0
    try:
        while True:
            more = deaf.recv(1 << 20)
            if not more:
                break
            got += len(more)
        print("deaf", "dropped")
    except ConnectionResetError:
        print("deaf", "dropped")
    except TimeoutError:
        print("deaf", "KEPT", got)


if __name__ == "__main__":
    main(sys.argv[1])
