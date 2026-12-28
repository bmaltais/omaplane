#!/usr/bin/env python3
# compare.py A.ppm B.ppm X Y W H : how the same rectangle of two captures differs, pixel by pixel.
import sys

def load(path):
    with open(path, 'rb') as f:
        assert f.readline() == b'P6\n'
        w, h = map(int, f.readline().split())
        f.readline()
        return w, h, f.read()

a, b = load(sys.argv[1]), load(sys.argv[2])
x, y, w, h = map(int, sys.argv[3:7])
differ = big = worst = 0
box = [10**9, 10**9, -1, -1]
for row in range(y, y + h):
    s, e = (row * a[0] + x) * 3, (row * a[0] + x + w) * 3
    ra, rb = a[2][s:e], b[2][s:e]
    if ra == rb:
        continue
    for i in range(0, len(ra), 3):
        d = max(abs(ra[i + c] - rb[i + c]) for c in range(3))
        if d:
            differ += 1
            big += d > 8
            worst = max(worst, d)
            px = x + i // 3
            box = [min(box[0], px), min(box[1], row), max(box[2], px), max(box[3], row)]
print(f'compared {w}x{h} at {x},{y}: differ={differ} ({100 * differ / (w * h):.3f}%) over8={big} worst={worst}'
      + (f' inside x{box[0]}..{box[2]} y{box[1]}..{box[3]}' if differ else ''))
