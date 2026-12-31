#!/usr/bin/env python3
"""The film's radio station: our own music (tools/film2/music.py, as FLAC, which the player takes) as a stream on
this computer alone, with a made-up station and track name.   serve.py FILE.flac PORT"""
import socketserver
import sys
import time

DATA = open(sys.argv[1], "rb").read()
# the file is 150 s long, more than a scene
RATE, META = len(DATA) // 150, 16000


class Stream(socketserver.BaseRequestHandler):
    def handle(self):
        self.request.recv(4096)
        head = "HTTP/1.1 200 OK\r\nContent-Type: audio/flac\r\nConnection: close\r\nicy-name: Paper Plane Radio\r\n"
        meta = b"StreamTitle='The Paper Kites - Low Tide';"
        meta += b"\0" * (-len(meta) % 16)
        block = bytes([len(meta) // 16]) + meta
        try:
            self.request.sendall((head + f"icy-metaint: {META}\r\n\r\n").encode())
            at, sent, start = 0, 0, time.monotonic()
            while True:
                # two seconds ahead, so that a player's buffer fills at once
                while sent < (time.monotonic() - start + 2.0) * RATE:
                    part = (DATA * 2)[at:at + META]
                    self.request.sendall(part + block)
                    at, sent = (at + META) % len(DATA), sent + META
                time.sleep(0.1)
        except OSError:
            pass


socketserver.ThreadingTCPServer.allow_reuse_address = True
socketserver.ThreadingTCPServer.daemon_threads = True
socketserver.ThreadingTCPServer(("0.0.0.0", int(sys.argv[2])), Stream).serve_forever()
