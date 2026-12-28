#!/usr/bin/env python3
"""seen.py LINE WIN U V: where on the screen the point U V of window WIN (from its corner, in its pixels) is,
from the program's "apps:" line, which says where the view sees the window's four corners."""
import re, sys

line, win, u, v = sys.argv[1], int(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4])
found = re.search(rf"\| {win} (\d+)x(\d+) at \S+ menus \d+ seen (\S+) (\S+) (\S+) (\S+)", line)
w, h = int(found[1]), int(found[2])
to = [tuple(map(float, found[i].split(","))) for i in range(3, 7)]
# the projective map that takes the rectangle's corners to where they are seen
rows = []
for (x, y), (X, Y) in zip(((0, 0), (w, 0), (w, h), (0, h)), to):
    rows.append([x, y, 1, 0, 0, 0, -X * x, -X * y, X])
    rows.append([0, 0, 0, x, y, 1, -Y * x, -Y * y, Y])
for c in range(8):
    pivot = max(range(c, 8), key=lambda r: abs(rows[r][c]))
    rows[c], rows[pivot] = rows[pivot], rows[c]
    rows[c] = [a / rows[c][c] for a in rows[c]]
    for r in range(8):
        if r != c:
            rows[r] = [a - rows[r][c] * b for a, b in zip(rows[r], rows[c])]
m = [rows[i][8] for i in range(8)]
d = m[6] * u + m[7] * v + 1
print(round((m[0] * u + m[1] * v + m[2]) / d), round((m[3] * u + m[4] * v + m[5]) / d))
