"""A made-up station list and two made-up stations, for tools/radio-app.sh: `TONE_FILE LOG_FILE PORT_FILE`.
Every path asked for goes into the log; the port it listens on (this computer only) into the port file."""

import http.server
import json
import sys

TONE = open(sys.argv[1], "rb").read()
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
            if self.path.startswith("/json/stations/search"):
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
