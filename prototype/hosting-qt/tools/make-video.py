#!/usr/bin/env python3
# Writes a 720p60 lossless video whose frames carry the same counter markers as counter.html (twice the size).
import subprocess, sys
W, H, FPS, SECONDS = 1280, 720, 60, 100
out = sys.argv[1]
ff = subprocess.Popen(['ffmpeg', '-loglevel', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24',
                       '-s', f'{W}x{H}', '-r', str(FPS), '-i', '-', '-c:v', 'libx264rgb', '-preset', 'ultrafast',
                       '-qp', '0', out], stdin=subprocess.PIPE)
pos = [(20, 20), (716, 20), (372, 348), (20, 676), (716, 676)]
grey = bytes((90, 100, 110)) * W
for n in range(FPS * SECONDS):
    cells = b''.join(bytes([255 if ((n if i < 16 else ~n) >> (i % 16)) & 1 else 0]) * 48 for i in range(32))
    marker = bytes((255, 0, 255)) * 24 + cells + bytes((0, 255, 255)) * 24  # cyan end: decodable when scaled
    rows = [grey] * H
    bar = (n * 8) % (W - 40)
    moving = grey[:bar * 3] + b'\xdc' * 120 + grey[(bar + 40) * 3:]
    for y in range(100, 300):
        rows[y] = moving
    for x, y in pos:
        for yy in range(y, y + 24):
            rows[yy] = rows[yy][:x * 3] + marker + rows[yy][x * 3 + len(marker):]
    ff.stdin.write(b''.join(rows))
ff.stdin.close()
ff.wait()
