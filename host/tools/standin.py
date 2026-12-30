#!/usr/bin/env python3
"""standin.py MODE LOG [SECONDS]: what a desk says to `desk --host`, without a desk (apart_words.blood). A test
tool.
  greet      connects and says in LOG when the host has said hello
  read SECONDS  says hello and reads every picture it is told of, twice, taking its time, before it says it has:
             one that changes under the reading, or is of two colours, fails. LOG says `read N pictures of K
             colours` at the end
  keep SECONDS  says it will read its files again, for SECONDS: none may change. Then lets them go: one must
  drop APPLOG  says nothing is read until the app's log says `destroyed`, then that it is: the file must have been
             red until then, and be green after (shm.py drop). LOG says `window` when it has the window"""
import array, glob, mmap, os, random, select, socket, struct, sys, time

MAGIC, VERSION = 0x31464D4F, 4
mode, log = sys.argv[1], sys.argv[2]


def say(*words):
    with open(log, "a") as out:
        print(*words, file=out)


host = socket.socket(socket.AF_UNIX, socket.SOCK_SEQPACKET)
# the one host there is without a desk; it may not have seen yet that its last one is gone
for _ in range(200):
    waits = glob.glob(os.path.join(os.environ["XDG_RUNTIME_DIR"], "omaplane/host-*"))
    if waits:
        break
    time.sleep(0.01)
host.connect(waits[0])


def receive():
    data, extra, _, _ = host.recvmsg(65536, socket.CMSG_SPACE(64))
    fds = array.array("i")
    for level, kind, body in extra:
        if level == socket.SOL_SOCKET and kind == socket.SCM_RIGHTS:
            fds.frombytes(body[: len(body) // 4 * 4])
    assert data, "the host closed the link"
    return data, list(fds)


hello, _ = receive()
assert hello[0] == 1, "no hello"
say("greeted")
if mode == "greet":
    sys.exit(0)

node = b"/dev/dri/renderD128"
host.send(struct.pack("<BIIQI", 2, MAGIC, VERSION, os.stat(node).st_rdev, len(node)) + node + struct.pack("<I", 0))
files, heard, pictures, colours = {}, 0, 0, set()


def got(keep=()):
    host.send(struct.pack("<BQI", 7, heard, len(keep)) + b"".join(struct.pack("<Q", k) for k in keep))


if mode == "keep":
    wait = float(sys.argv[3])
    held, start, kept = {}, None, True
    until = time.monotonic() + wait * 2 + 3
    while time.monotonic() < until:
        if select.select([host], [], [], 0.05)[0]:
            data, fds = receive()
            heard += 1
            if data[0] == 10:
                ident, w, h = struct.unpack_from("<QII", data, 1)
                files[ident] = mmap.mmap(fds[0], w * h * 4, prot=mmap.PROT_READ)
            for fd in fds:
                os.close(fd)
            got(tuple(files) if kept else ())
        if files and start is None:
            start = time.monotonic()
            held = {k: m[:] for k, m in files.items()}
        if start is not None:
            changed = any(files[k][:] != held[k] for k in held)
            if kept and changed:
                say("FAILED: a file the desk still wants was written")
                sys.exit(1)
            if kept and time.monotonic() - start > wait:
                kept = False
                got()
            elif not kept and changed:
                say("kept, then written")
                sys.exit(0)
    say("FAILED: never written after it was let go")
    sys.exit(1)

if mode == "drop":
    red, green = b"\x00\x00\xff\xff", b"\x00\xff\x00\xff"
    until, told, seen = time.monotonic() + 8, False, False
    while time.monotonic() < until:
        if select.select([host], [], [], 0.05)[0]:
            data, fds = receive()
            heard += 1
            if data[0] == 10:
                ident, w, h = struct.unpack_from("<QII", data, 1)
                files[ident] = mmap.mmap(fds[0], w * h * 4, prot=mmap.PROT_READ)
            for fd in fds:
                os.close(fd)
            if data[0] == 5 and files and not seen:
                seen = True
                say("window")
            if told:
                got()
        if not files:
            continue
        (m,) = files.values()
        if not told:
            if seen and m[:] != red * (len(m) // 4):
                say("FAILED: written before it was read")
                sys.exit(1)
            if os.path.exists(sys.argv[3]) and "destroyed" in open(sys.argv[3]).read():
                time.sleep(0.2)
                told = True
                got()
        elif m[:] == green * (len(m) // 4):
            say("the destroyed buffer's picture was shown")
            sys.exit(0)
    say("FAILED: the destroyed buffer's picture was lost")
    sys.exit(1)

until = time.monotonic() + float(sys.argv[3])
while time.monotonic() < until:
    if not select.select([host], [], [], 0.1)[0]:
        continue
    read = []
    while select.select([host], [], [], 0)[0]:
        data, fds = receive()
        heard += 1
        if data[0] == 10:
            ident, w, h = struct.unpack_from("<QII", data, 1)
            assert os.fstat(fds[0]).st_size >= w * h * 4
            files[ident] = mmap.mmap(fds[0], w * h * 4, prot=mmap.PROT_READ)
            os.close(fds[0])
        elif data[0] == 4:
            gone = files.pop(struct.unpack_from("<Q", data, 1)[0], None)
            if gone:
                gone.close()
        elif data[0] == 5:
            for i in range(struct.unpack_from("<I", data, 5)[0]):
                ident = struct.unpack_from("<Q", data, 9 + i * 32 + 8)[0]
                if ident in files:
                    read.append(ident)
        else:
            for fd in fds:
                os.close(fd)
    for ident in read:
        if ident not in files:
            continue
        first = files[ident][:]
        # long enough for the app to commit again
        time.sleep(random.uniform(0.001, 0.004))
        if files[ident][:] != first:
            say("FAILED: a picture was written while it was read")
            sys.exit(1)
        if first != first[:4] * (len(first) // 4):
            say("FAILED: a half picture")
            sys.exit(1)
        pictures += 1
        colours.add(first[:4])
    got()
say("read", pictures, "pictures of", len(colours), "colours")
