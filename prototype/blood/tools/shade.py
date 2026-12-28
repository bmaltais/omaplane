#!/usr/bin/env python3
"""shade.py LINE WIN SLAB.png WHITE.png SHADOWS TOL: holds the shadow on a white app picture against the shadow
on the slab's own top, pixel by pixel. SLAB shows the top through a transparent picture, WHITE the same view with
the picture white; LINE is the program's "apps:" line, which says where window WIN's corners are seen. SHADOWS is
"Shadows on apps" in percent. Expected: white dimmed, in linear light, by that share of what the top is dimmed
(within TOL of 255), and exactly white 24 px and more from anything that dims the top."""
import re, subprocess, sys

line, win, slab, white = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4]
strength, tol = float(sys.argv[5]) / 100, int(sys.argv[6])
found = re.search(rf"\| {win} \d+x\d+ at \S+ menus \d+ seen (\S+) (\S+) (\S+) (\S+)", line)
quad = [tuple(map(float, found[i].split(","))) for i in range(1, 5)]
width, height = map(int, subprocess.check_output(["magick", "identify", "-format", "%w %h", slab]).split())
read = lambda f: subprocess.check_output(["magick", f, "-alpha", "off", "-depth", "8", "rgb:-"])
top, app = read(slab), read(white)


def inside(y):
    """The columns of row y that lie 2 px or more within the window as it is seen."""
    lo, hi = 0.0, float(width)
    for (ax, ay), (bx, by) in zip(quad, quad[1:] + quad[:1]):
        ex, ey = bx - ax, by - ay
        long = (ex * ex + ey * ey) ** 0.5
        # the distance to the right of this edge: (ex * (y - ay) - ey * (x - ax)) / long >= 2
        rest = ex * (y + 0.5 - ay) + ey * ax - 2 * long
        if ey > 1e-9:
            hi = min(hi, rest / ey - 0.5)
        elif ey < -1e-9:
            lo = max(lo, rest / ey - 0.5)
        elif rest < 0:
            return range(0)
    return range(max(int(lo + 0.999), 0), min(int(hi) + 1, width))


rows = {y: inside(y) for y in range(height)}
pixel = lambda data, x, y: data[(y * width + x) * 3 : (y * width + x) * 3 + 3]
counts = {}
for y, xs in rows.items():
    for x in xs:
        p = pixel(top, x, y)
        counts[p] = counts.get(p, 0) + 1
flat = max(counts, key=counts.get)  # the top in plain light
lin = lambda v: v / 3294.6 if v <= 10 else ((v / 255 + 0.055) / 1.055) ** 2.4
srgb = lambda c: c * 12.92 * 255 if c <= 0.0031308 else (1.055 * c ** (1 / 2.4) - 0.055) * 255
want = [[srgb(1 - strength + strength * min(lin(s) / lin(f), 1)) for s in range(256)] for f in flat]

# squares of 24 px that hold a pixel of the top dimmed by more than its own grain (dither, 1 of 255)
CELL = 24
near = {(x // CELL, y // CELL) for y, xs in rows.items() for x in xs if max(flat[i] - pixel(top, x, y)[i] for i in range(3)) >= 2}
near = {(x + i, y + j) for x, y in near for i in (-1, 0, 1) for j in (-1, 0, 1)}

n = dimmed = outside = touched = 0
worst, least = 0.0, 255
for y, xs in rows.items():
    for x in xs:
        s, a = pixel(top, x, y), pixel(app, x, y)
        n += 1
        worst = max(worst, max(abs(a[i] - want[i][s[i]]) for i in range(3)))
        least = min(least, min(a))
        if max(flat[i] - s[i] for i in range(3)) >= 3:
            dimmed += 1
        if (x // CELL, y // CELL) not in near:
            outside += 1
            touched += a != b"\xff\xff\xff"
print(f"{n} px of picture, {dimmed} in the top's shadow, {outside} outside it ({touched} of those not the app's); "
      f"top {tuple(flat)}, darkest app pixel {least}, largest difference from the top's shadow {worst:.1f}")
ok = worst <= tol and touched == 0 and dimmed >= 2000 and outside >= 2000 and (least < 250) == (strength > 0)
sys.exit(0 if ok else 1)
