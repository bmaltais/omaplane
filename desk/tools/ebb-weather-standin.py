"""A made-up weather service, for tools/ebb-weather.sh: `LOG_FILE PORT_FILE`. It rains at the made-up places.
Every path asked for goes into the log; the port it listens on (this computer only) into the port file."""

import http.server
import json
import sys

LOG = sys.argv[1]
PLACES = {"results": [{"name": "Somewhere", "latitude": 10.5049, "longitude": -20.0512, "admin1": "A Region", "country": "Nowhere"},
                      {"name": "Elsewhere", "latitude": -5.0, "longitude": 100.0, "country": "Nowhere"}]}
NOW = {"current": {"interval": 900, "temperature_2m": 7.4, "weather_code": 63, "cloud_cover": 100, "precipitation": 0.6,
                   "wind_speed_10m": 36.0, "wind_direction_10m": 95}}


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        with open(LOG, "a") as log:
            log.write(self.path + "\n")
        body = PLACES if self.path.startswith("/v1/search?") else NOW if self.path.startswith("/v1/forecast?") else None
        if body is None:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(body).encode())


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
server.daemon_threads = True
with open(sys.argv[2], "w") as out:
    out.write(str(server.server_address[1]))
server.serve_forever()
