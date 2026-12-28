"""Attaches to a kept shell as a terminal over ssh would (a pty of another size), types the line, prints what is
seen. For tools/keeper.sh."""
import fcntl
import os
import pty
import select
import struct
import sys
import termios
import time

sock, line = sys.argv[1], sys.argv[2]
pid, fd = pty.fork()
if pid == 0:
    os.environ["TERM"] = "xterm-256color"
    os.execvp("tmux", ["tmux", "-S", sock, "attach"])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 30, 90, 0, 0))


def read(seconds):
    seen = b""
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        if select.select([fd], [], [], 0.05)[0]:
            try:
                more = os.read(fd, 65536)
            except OSError:
                break
            if not more:
                break
            seen += more
    return seen


read(0.5)
os.write(fd, line.encode() + b"\r")
sys.stdout.buffer.write(read(1.0))
# the pty closed is a connection lost: the shell stays
os.close(fd)
os.waitpid(pid, 0)
