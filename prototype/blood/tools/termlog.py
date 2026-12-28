#!/usr/bin/env python3
"""termlog.py FILE: asks the terminal for mouse reports (presses, drags, the wheel) and appends every byte it
is sent to FILE. Ctrl+D ends it. A test tool."""
import os, sys, tty

with open(sys.argv[1], "ab", buffering=0) as out:
    tty.setraw(0)
    os.write(1, b"\x1b[?1002h\x1b[?1006hlogging\r\n")
    out.write(b"")
    while True:
        data = os.read(0, 4096)
        if not data or b"\x04" in data:
            break
        out.write(data)
