"""A made-up station list and two made-up stations, for tools/radio-app.sh: `TONE_FILE LOG_FILE PORT_FILE`.
Every path asked for goes into the log; the port it listens on (this computer only) into the port file."""

import http.server
import json
import sys

TONE = open(sys.argv[1], "rb").read()
# FLAC in Ogg, as BitDial's stations send: a chain of two streams with their titles, and a fuller sound for pictures
FLAC = open(sys.argv[1] + ".ogg", "rb").read()
NOISE = open(sys.argv[1] + ".noise.ogg", "rb").read()


def label(name, path, said):
    return f"#EXTINF:-1,{name} [{said}]\nhttp://radio.test/{path}\n"


PLAYLIST = "#EXTM3U\n" + "".join([
    label("Made-up Tone FLAC", "flac.ogg", "Nowhere | Jazz/Swing | FLAC 24-bit / 96 kHz"),
    label("The Noise Hour", "noise.ogg", "Elsewhere | Ambient | FLAC 16-bit / 48 kHz"),
    label("Nobody Here", "gone", "Nowhere | Rock | FLAC 16-bit / 44.1 kHz"),
] + [label(f"{a} {b}", f"flac.ogg?{a}", f"{c} | {g} | FLAC {d}-bit / 48 kHz") for a, b, c, g, d in [
    ("Atlantis", "Classical", "Atlantis", "Classical", 24), ("Bright", "Harbour Radio", "Elsewhere", "Pop/Rock", 16),
    ("Cedar", "Valley Folk", "Nowhere", "World/Folk", 16), ("Deep", "Space Ambient", "Elsewhere", "Ambient/Chill", 24),
    ("Evening", "Strings", "Atlantis", "Classical", 16), ("Foghorn", "Blues", "Nowhere", "Blues", 16),
    ("Glass", "Garden", "Elsewhere", "Chill", 24), ("Hollow", "Oak Rock", "Nowhere", "Rock", 16),
    ("Iron", "Bridge Dance", "Atlantis", "Dance/House", 16), ("Juniper", "Jazz", "Elsewhere", "Jazz", 16),
    ("Kite", "Hill Eclectic", "Nowhere", "Eclectic", 24), ("Lantern", "Lounge", "Atlantis", "Lounge", 16),
    ("Meadow", "Oldies", "Nowhere", "Oldies", 16), ("Northern", "Lights FM", "Elsewhere", "Electronic", 24),
    ("Orchard", "Pop", "Nowhere", "Pop", 16), ("Paper", "Moon Radio", "Atlantis", "Soundtrack", 16),
    ("Quarry", "Metal", "Elsewhere", "Metal", 16), ("River", "Mouth Reggae", "Nowhere", "Reggae", 16)]])
LOG = sys.argv[2]
EVERY = 8192


def station(n, name, path, country):
    return {"stationuuid": f"made-up-{n}", "name": name, "url_resolved": f"http://radio.test/{path}", "country": country,
            "codec": "MP3", "bitrate": 64, "hls": 0, "tags": "made up"}


STATIONS = [station(1, "Made-up Jazz", "tone.mp3", "Nowhere"), station(2, "Titles on the Air", "icy", "Elsewhere"),
            station(3, "Nobody Here", "gone", "Nowhere"), station(4, "Classics of No One", "tone.mp3", "Atlantis"),
            station(5, "The Quiet Hour", "tone.mp3", "Elsewhere")]


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def head(self, kind, more=()):
        self.send_response(200)
        self.send_header("Content-Type", kind)
        for name, value in more:
            self.send_header(name, value)
        self.end_headers()

    def do_GET(self):
        with open(LOG, "a") as log:
            log.write(self.path + "\n")
        try:
            if self.path == "/playlists/Lossless-Radio.m3u":
                self.head("audio/x-mpegurl")
                self.wfile.write(PLAYLIST.encode())
            elif self.path.split("?")[0] == "/flac.ogg":
                self.head("application/ogg")
                self.wfile.write(FLAC)
            elif self.path == "/noise.ogg":
                self.head("application/ogg")
                self.wfile.write(NOISE)
            elif self.path.startswith("/json/stations/search"):
                self.head("application/json")
                self.wfile.write(json.dumps(STATIONS).encode())
            elif self.path.startswith("/json/url/"):
                self.head("application/json")
                self.wfile.write(b"{}")
            elif self.path == "/tone.mp3":
                self.head("audio/mpeg")
                self.wfile.write(TONE)
            elif self.path == "/icy" and self.headers.get("Icy-MetaData") == "1":
                self.head("audio/mpeg", [("icy-metaint", str(EVERY))])
                words = b"StreamTitle='A Made-up Song';"
                words += b"\0" * (16 - len(words) % 16)
                for at in range(0, len(TONE), EVERY):
                    self.wfile.write(TONE[at:at + EVERY] + bytes([len(words) // 16]) + words)
            else:
                self.send_error(404)
        except (BrokenPipeError, ConnectionResetError):
            pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
server.daemon_threads = True
with open(sys.argv[3], "w") as out:
    out.write(str(server.server_address[1]))
server.serve_forever()
