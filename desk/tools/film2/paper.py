#!/usr/bin/env python3
"""The loop's opening and end: the icon as solid things, the paper plane's flight and the printed words that turn.
  paper.py OUT   writes OUT/paper.prop (desk/README.md, "A thing from a file") and OUT/paper.film."""
import math, os, sys

PRE, LONG, HZ = 6.0, 11.0, 30          # pre-roll and clip, s; keys a second
START = 5.0                            # when the thing is put on the plane, the windows already placed
S = 3.2                                # px for one unit of the icon
GROUND = (0xe3, 0xe7, 0xed)           # the desk's own, by day
TOP = 14.0                             # the tiles' upper faces, px over the desk
ICON_AT = (0.0, -150.0)                # the icon's middle (64, 62) from the window's middle
TILE, LIP, UNDER = (0xe8, 0xeb, 0xf1), (0xaa, 0xb3, 0xc2), (0xb9, 0xc1, 0xce)
ORANGE, KEEL, INK = (0xf4, 0x62, 0x1f), (0xcf, 0x4a, 0x10), (0x25, 0x2a, 0x37)
NOSE, FOLD, LEFT, RIGHT = (99.8, 28.4), (61.2, 69.6), (28.2, 55.9), (80.5, 91.6)

def clamp(x, a=0.0, b=1.0): return max(a, min(b, x))
def smooth(x):
    x = clamp(x); return x * x * x * (x * (x * 6 - 15) + 10)
def settle(x, over=0.9):
    """In and out, a little past the end and back."""
    x = clamp(x); e = smooth(x)
    return e + over * 0.09 * math.sin(math.pi * clamp((x - 0.55) / 0.45)) * (1 if x < 1 else 0)
def dim(c, f): return tuple(int(round(v * f)) for v in c)

def depth(T):
    """How deep things are at T: nothing while it says "It only looks flat." (no edge, no shade, no shadow), grown
    with the lean and the lift, gone again as the words turn back."""
    return smooth((T - 2.1) / 1.2) * (1 - smooth((T - 9.95) / 0.95))

class Part:
    def __init__(s): s.v, s.t, s.words, s.keys = [], [], [], []
    def vert(s, p, c, c2=None):
        s.v.append((*p, *c, *(c2 or c))); return len(s.v) - 1
    def fan(s, pts, c, c2=None):
        i = [s.vert(p, c, c2) for p in pts]
        for k in range(1, len(i) - 1): s.t.append((i[0], i[k], i[k + 1]))
    def walls(s, a, b, c, c2=None):
        for k in range(len(a)):
            n = (k + 1) % len(a); s.fan([a[k], a[n], b[n], b[k]], c, c2)

parts = []
def part():
    parts.append(Part()); return parts[-1]

def model(u, z):
    """A point of the icon (units) in the thing's px."""
    return (ICON_AT[0] + (u[0] - 64) * S, ICON_AT[1] + (u[1] - 62) * S, z)

def rounded_rect(x0, y0, x1, y1, r, n=10):
    out = []
    for cx, cy, a in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        for k in range(n + 1):
            t = math.radians(a + 90 * k / n); out.append((cx + r * math.cos(t), cy + r * math.sin(t)))
    return out

def stroked(tri, r=2.0, n=8):
    """A triangle drawn with a round-joined stroke of width 2r, as the icon's polygons are."""
    cx = sum(p[0] for p in tri) / 3; cy = sum(p[1] for p in tri) / 3
    pts = sorted(tri, key=lambda p: math.atan2(p[1] - cy, p[0] - cx))
    out = []
    for i, p in enumerate(pts):
        a, b = pts[i - 1], pts[(i + 1) % 3]
        n0 = math.atan2(-(p[0] - a[0]), p[1] - a[1]); n1 = math.atan2(-(b[0] - p[0]), b[1] - p[1])
        d = (n1 - n0) % (2 * math.pi)
        for k in range(n + 1):
            t = n0 + d * k / n; out.append((p[0] + r * math.cos(t), p[1] + r * math.sin(t)))
    return out

# ---- matrices: three rows of four ----
IDENT = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0]
ZERO = [0] * 12
def affine(cols, pivot, to):
    """p -> to + M (p - pivot), M given by its columns."""
    out = []
    for r in range(3):
        row = [cols[c][r] for c in range(3)]
        out += row + [to[r] - sum(row[c] * pivot[c] for c in range(3))]
    return out

# ---- the icon's tile ----
tile = part()
top = [(*model(p, TOP)[:2], TOP) for p in rounded_rect(8, 6, 120, 118, 28)]
tile.fan(top, TILE)
tile.keys.append((0.0, IDENT, 0.0))
edge = part()
foot = [(x, y, 2.0) for x, y, _ in top]
under = [(x, y, TOP - 0.3) for x, y, _ in top]
edge.fan(foot, LIP, GROUND); edge.walls(under, foot, LIP, GROUND)
def edge_at(T):
    k = 6 * S / (TOP - 2.3) * depth(T)
    return [1, 0, 0, 0, 0, 1, -k, k * (TOP - 0.3), 0, 0, 1, 0], 1 - depth(T)

# ---- the paper plane ----
PIVOT_U = (74.7, 55.2)
PIVOT = model(PIVOT_U, 16.0)
_d = (NOSE[0] - FOLD[0], NOSE[1] - FOLD[1]); _n = math.hypot(*_d)
F0 = (_d[0] / _n, _d[1] / _n, 0.0)          # the way it points at rest
L0 = (F0[1], -F0[0], 0.0)                   # towards its left wing

shadow_a, shadow_b = part(), part()
wing_b, keel, wing_a = part(), part(), part()
for sh, tri in ((shadow_a, (LEFT, NOSE, FOLD)), (shadow_b, (NOSE, RIGHT, FOLD))):
    sh.fan([model(p, 16.0) for p in stroked(tri)], UNDER, TILE)
for w, tri, c, z in ((wing_a, (LEFT, NOSE, FOLD), ORANGE, 17.2), (wing_b, (NOSE, RIGHT, FOLD), KEEL, 16.4)):
    line = stroked(tri)
    up = [model(p, z) for p in line]; down = [model(p, z - 1.8) for p in line]
    w.fan(down, dim(c, 0.8), dim(c, 0.8)); w.walls(up, down, dim(c, 0.72), dim(c, 0.72)); w.fan(up, c, dim(c, 0.8))
tail = model(FOLD, 16.0); nose = model((97.0, 31.4), 16.0)
low = (tail[0] + 0.2 * (nose[0] - tail[0]), tail[1] + 0.2 * (nose[1] - tail[1]), 16.0 - 34.0)
keel.fan([nose, tail, low], dim(KEEL, 0.86))

# the way it flies, from where it lies: out along its nose, round over the desk, in from behind its tail
LOOP = [(0, 0), (110, -118), (480, -330), (470, -450), (40, -500), (-520, -390), (-790, -90), (-600, 300), (-270, 270), (-100, 108)]
def spline(pts, per=300):
    out = []
    n = len(pts)
    for i in range(n):
        p = [pts[(i + k - 1) % n] for k in range(4)]
        t = [0.0]
        for a, b in zip(p, p[1:]): t.append(t[-1] + math.hypot(b[0] - a[0], b[1] - a[1]) ** 0.5)
        for j in range(per):
            u = t[1] + (t[2] - t[1]) * j / per
            def mix(a, b, ta, tb): return tuple(a[c] + (b[c] - a[c]) * (u - ta) / (tb - ta) for c in (0, 1))
            a1, a2, a3 = (mix(p[k], p[k + 1], t[k], t[k + 1]) for k in range(3))
            b1, b2 = mix(a1, a2, t[0], t[2]), mix(a2, a3, t[1], t[3])
            out.append(mix(b1, b2, t[1], t[2]))
    out.append(out[0])
    return out
path = spline(LOOP)
lengths = [0.0]
for a, b in zip(path, path[1:]): lengths.append(lengths[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
def at_length(s):
    s = clamp(s, 0, lengths[-1]); lo, hi = 0, len(lengths) - 1
    while hi - lo > 1:
        m = (lo + hi) // 2
        lo, hi = (m, hi) if lengths[m] <= s else (lo, m)
    e = (s - lengths[lo]) / max(lengths[hi] - lengths[lo], 1e-9)
    return tuple(path[lo][c] + (path[hi][c] - path[lo][c]) * e for c in (0, 1))

GO, LAND, DT = 2.3, 7.1, 1.0 / 240
def speed(u): return smooth(u / 0.24) ** 0.8 * smooth((1 - u) / 0.34) * (1 + 0.28 * math.sin(2 * math.pi * u - 1.2))
N = int(round((LAND - GO) / DT))
gone = [0.0]
for i in range(N): gone.append(gone[-1] + speed((i + 0.5) / N))
gone = [g / gone[-1] * lengths[-1] for g in gone]
def high(u):
    """Up, over, and down to 30 px over the tile, where it levels out; the last bit it settles."""
    down = 0.14 + 0.86 * smooth((0.88 - u) / 0.3) if u <= 0.88 else 0.14 * (1 - smooth((u - 0.88) / 0.12))
    return 215.0 * smooth(u / 0.27) * down

heading, turning, climbing = [], [], []
last = math.atan2(F0[1], F0[0])
for i in range(N + 1):
    s = gone[i]; L = lengths[-1]
    a, b = at_length((s - 8) % L), at_length((s + 8) % L)
    h = math.atan2(b[1] - a[1], b[0] - a[0])
    while h - last > math.pi: h -= 2 * math.pi
    while h - last < -math.pi: h += 2 * math.pi
    heading.append(h); last = h
for i in range(N + 1):
    i0, i1 = max(i - 1, 0), min(i + 1, N)
    v = (gone[i1] - gone[i0]) / ((i1 - i0) * DT)
    w = -(heading[i1] - heading[i0]) / ((i1 - i0) * DT)
    turning.append(clamp(math.atan(v * w / 1000.0), -0.62, 0.62))
    rise = high(i1 / N) - high(i0 / N); run = max(gone[i1] - gone[i0], 0.4)
    climbing.append(clamp(math.atan(rise / run) * 0.8, -0.42, 0.42))
for i in range(N + 1):
    u = i / N; w = smooth((u - 0.55) / 0.2)
    climbing[i] = (1 - w) * climbing[i] + w * 0.22 * smooth((0.985 - u) / 0.14)
def soft(v, i, r=40):
    w = v[max(i - r, 0):i + r + 1]; return sum(w) / len(w)

raised = [0.0] * (N + 1)                # filled below, from the attitude at every step
def body(T):
    """Where the plane is at T: its axes, its pivot, the wings' fold, its height and how far from home."""
    if T <= GO or T >= LAND:
        # it leans on the tile before it goes, and settles after it has landed
        press = -2.2 * math.sin(math.pi * clamp((T - 1.95) / 0.35)) + 1.5 * math.sin(math.pi * clamp((T - LAND) / 0.3))
        return F0, L0, (0, 0, 1), (PIVOT[0] - F0[0] * press * 1.5, PIVOT[1] - F0[1] * press * 1.5, PIVOT[2]), 0.0, 0.0, 1.0
    i = min(int(round((T - GO) / DT)), N); u = i / N
    h = high(u); air = smooth(h / 90.0)
    p = at_length(gone[i]); psi = soft(heading, i, 12); gam = soft(climbing, i) * smooth(u / 0.06) * smooth((1 - u) / 0.015); phi = soft(turning, i) * air
    fh = (math.cos(psi), math.sin(psi), 0.0); lv = (fh[1], -fh[0], 0.0)
    f = (fh[0] * math.cos(gam), fh[1] * math.cos(gam), math.sin(gam))
    n = (-fh[0] * math.sin(gam), -fh[1] * math.sin(gam), math.cos(gam))
    l = tuple(lv[c] * math.cos(phi) - n[c] * math.sin(phi) for c in range(3))
    n = tuple(n[c] * math.cos(phi) + lv[c] * math.sin(phi) for c in range(3))
    at = (PIVOT[0] + p[0], PIVOT[1] + p[1], PIVOT[2] + h + raised[i])
    return f, l, n, at, math.radians(27) * air, h, 1.0 + 0.4 * smooth(h / 215.0)

LIGHT = (-0.35, -0.45, 0.82); LIGHT = tuple(v / math.sqrt(sum(x * x for x in LIGHT)) for v in LIGHT)
def plane_at(T):
    f, l, n, at, fold, h, grow = body(T)
    def cols(along, left, up):
        """The matrix that takes the rest's F0, L0 and up to these."""
        return [tuple(grow * (along[r] * F0[c] + left[r] * L0[c] + up[r] * (1 if c == 2 else 0)) for r in range(3)) for c in range(3)]
    out = {}
    for name, side in (("a", 1), ("b", -1)):
        co, si = math.cos(fold), math.sin(fold)
        left = tuple(l[r] * co + side * n[r] * si for r in range(3))
        up = tuple(n[r] * co - side * l[r] * si for r in range(3))
        shade = 1 + 0.75 * (sum(up[c] * LIGHT[c] for c in range(3)) - LIGHT[2])
        out[name] = (affine(cols(f, left, up), PIVOT, at), clamp((1 - shade) / 0.55, -0.15, 1.0))
    part_up = fold / math.radians(27)
    out["keel"] = (affine(cols(f, l, tuple(v * part_up for v in n)), PIVOT, at), 0.0) if part_up > 0.01 else (ZERO, 0.0)
    # the shadow under the plane on its tile: the icon's grey shape, which goes as the plane does
    far = math.hypot(at[0] - PIVOT[0], at[1] - PIVOT[1])
    stay = 1 - smooth(max(h / 55.0, far / 45.0))
    for name in ("a", "b"):
        m = list(out[name][0])
        m[7] += 6 * S * depth(T) + h * 0.25
        m[8:12] = [0, 0, 0, TOP + 0.5]
        if stay <= 0.001: m = ZERO
        out["shadow_" + name] = (m, 1 - stay * depth(T))
    return out

def plane_points(mats):
    """Every part of the plane as moved by `mats` (wing_a, wing_b, keel), its faces sampled all over."""
    for p, m in zip((wing_a, wing_b, keel), mats):
        if not any(m): continue
        v = [tuple(m[4 * r] * q[0] + m[4 * r + 1] * q[1] + m[4 * r + 2] * q[2] + m[4 * r + 3] for r in range(3)) for q in p.v]
        for t in p.t:
            a, b, c = v[t[0]], v[t[1]], v[t[2]]
            for i in range(7):
                for j in range(7 - i):
                    yield tuple(a[k] + (b[k] - a[k]) * i / 6 + (c[k] - a[k]) * j / 6 for k in range(3))

def raise_by():
    """How far the plane's pivot has to go up at each step for its lowest corner to clear where it rests."""
    low = []
    for i in range(N + 1):
        at = plane_at(GO + i * DT)
        pivot = body(GO + i * DT)[3][2]
        least = min(q[2] for m in (at["a"][0], at["b"][0], at["keel"][0]) if any(m)
                    for p in (wing_a, wing_b, keel) if (m is at["keel"][0]) == (p is keel) and (p is keel or (m is at["a"][0]) == (p is wing_a))
                    for q in [tuple(m[4 * r] * v[0] + m[4 * r + 1] * v[1] + m[4 * r + 2] * v[2] + m[4 * r + 3] for r in range(3)) for v in p.v])
        low.append(max(0.0, (pivot - least) - (PIVOT[2] - 14.6)))
    # the largest nearby, then evened: never less than is needed, and without a jerk
    most = [max(low[max(i - 24, 0):i + 25]) for i in range(N + 1)]
    return [soft(most, i, 24) for i in range(N + 1)]
raised[:] = raise_by()

# ---- the words' tiles ----
def flip(cy, theta, grow):
    """A line's turn about its long axis, drawn flat: it closes to nothing and opens again with its other side, so
    that no letter ever stands on edge to smear into strokes. `grow`: of its size."""
    return affine([(grow, 0, 0), (0, math.cos(theta) * grow, 0), (0, 0, 1)], (0, cy, 0), (0, cy, 0))

SIDE = (0x8b, 0x93, 0xa6)              # the letters' thickness
def row(cy, tall, theta_at, grow_at):
    def word(text, size, weight, face, when):
        """`face`: 1 the upper face as it starts, -1 the other; `when`: whether it is written there at T."""
        z = TOP + 0.7
        def word_at(T, deep):
            th, g = theta_at(T), grow_at(T)
            if not when(T) or g < 0.35 or face * math.cos(th) < 0.06: return ZERO, 0.0
            if deep and (depth(T) < 0.04 or abs(math.sin(th)) > 0.25): return ZERO, 0.0
            return flip(cy, th, g), 0.0
        # its thickness: the same letters under it, which show as the view leans. First, as words are painted in order
        sides = part()
        for k in range(5, 0, -1):
            sides.words.append((0.0, cy, z - 1.5 * k, 1, 0, 0, 0, -face, 0, size, *SIDE, weight, text))
        animated.append((sides, lambda T: word_at(T, True)))
        p = part()
        p.words.append((0.0, cy, z, 1, 0, 0, 0, -face, 0, size, *INK, weight, text))
        animated.append((p, lambda T: word_at(T, False)))
    return word

animated = []
A1, A2, A3 = 2.05, 6.75, 10.15           # when the first tile turns, and how long it takes
TURN = 0.75
def first_theta(T): return math.pi * sum(settle((T - a) / TURN) for a in (A1, A2, A3))
word = row(150.0, 112.0, first_theta, lambda T: 1.0)
word("It only looks flat.", 60, 700, 1, lambda T: T < 4.5)
word("Flat is just a point of view.", 56, 700, -1, lambda T: T < 8.5)
word("omaplane", 86, 700, 1, lambda T: T >= 4.5)
word("It only looks flat.", 60, 700, -1, lambda T: T >= 8.5)

def late(cy, tall, text, size, weight, come, leave):
    def theta(T): return -math.pi / 2 * (1 - settle((T - come) / TURN)) + math.pi / 2 * smooth((T - leave) / TURN)
    def grow(T): return smooth((T - come) / 0.5) * (1 - smooth((T - leave - 0.2) / 0.55))
    row(cy, tall, theta, grow)(text, size, weight, 1, lambda T: True)
late(264.0, 72.0, "Your desktop has another side.", 38, 600, 7.15, 10.15)
late(349.0, 54.0, "Made for Omarchy. Written in Blood.", 29, 500, 7.35, 10.08)

# ---- keys ----
times = [i / HZ for i in range(int(LONG * HZ) + 1)]
frames = [plane_at(T) for T in times]
for p, name in ((shadow_a, "shadow_a"), (shadow_b, "shadow_b"), (wing_b, "b"), (keel, "keel"), (wing_a, "a")):
    p.keys = [(T, *frames[i][name]) for i, T in enumerate(times)]
for p, fn in animated + [(edge, edge_at)]: p.keys = [(T, *fn(T)) for T in times]
tile.keys = [(T, IDENT, 0.0) for T in times]
# name, what the window's corner is on the plane, its size
WINDOWS = [("list", (-560, 60), (450, 440)), ("tides", (1945, 40), (540, 430)), ("garden", (1180, -430), (600, 370)), ("letters", (190, -430), (620, 360))]
def shown(part_, T):
    """The part's matrix at T, as the desk goes between its keys."""
    i = min(int(T * HZ), len(part_.keys) - 2)
    (t0, a, _), (t1, b, _) = part_.keys[i], part_.keys[i + 1]
    e = clamp((T - t0) / (t1 - t0))
    # as the desk: nothing goes evenly to or from a part that is not there
    if not any(a) or not any(b): e = 0.0 if e < 1 else 1.0
    return [x + (y - x) * e for x, y in zip(a, b)]

def inside(p, poly):
    hit = False
    for a, b in zip(poly, poly[1:] + poly[:1]):
        if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < a[0] + (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]): hit = not hit
    return hit

def box(x0, y0, x1, y1): return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]

def clearance():
    """The least the plane is ever over each thing under it, px, looked at 240 times a second. None may be under."""
    least = {}
    for n in range(int((GO - 0.6) * 240), int((LAND + 0.6) * 240)):
        T = n / 240
        under = [("tile", [(x, y) for x, y, _ in top], TOP)]
        for name, cy, half, wide, up in (("words", 150.0, 45.0, 450.0, 0.0), ("line", 264.0, 26.0, 330.0, 0.0), ("credit", 349.0, 20.0, 300.0, 0.0)):
            under.append((name, box(-wide, cy - half, wide, cy + half), TOP + 0.7 + up))
        under += [("window " + name, box(x - 960, y - 540, x - 960 + w, y - 540 + h), 60.0) for name, (x, y), (w, h) in WINDOWS]
        for q in plane_points([shown(p, T) for p in (wing_a, wing_b, keel)]):
            for name, poly, z in under:
                if inside(q, poly):
                    over = q[2] - z
                    if over < least.get(name, (1e9, 0))[0]: least[name] = (over, T)
    for name, (over, T) in sorted(least.items()):
        print(f"clearance over {name}: {over:.2f} px at {T:.3f} s")
        assert over >= 0.2, f"the plane goes into the {name} at {T:.3f} s ({over:.2f} px)"

clearance()

# what has no depth lies on the desk, in the same order one over another
for p in parts:
    keys = []
    for T, m, mix in p.keys:
        # a part that is not there stays all noughts, or the desk would not know it for one
        d = depth(T) if any(m) else 1.0
        k = 0.025 + 0.975 * d
        keys.append((T, list(m[:8]) + [m[8] * k, m[9] * k, m[10] * k, m[11] * k + 0.4 * (1 - d)], mix))
    p.keys = keys

def num(x):
    s = f"{x:.4f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s

def same(a, b): return all(abs(x - y) < 1e-4 for x, y in zip(a[1], b[1])) and abs(a[2] - b[2]) < 1e-4

out = sys.argv[1]
os.makedirs(out, exist_ok=True)
nums, texts = [960, len(parts)], []
for p in parts:
    keys = [k for i, k in enumerate(p.keys) if i == 0 or i == len(p.keys) - 1 or not (same(p.keys[i - 1], k) and same(k, p.keys[i + 1]))]
    nums += [len(p.v), len(p.t), len(p.words), len(keys)]
    for v in p.v: nums += v
    for t in p.t: nums += t
    for w in p.words:
        nums += w[:14]; texts.append(w[14])
    for T, m, mix in keys: nums += [T + PRE - START if T > 0 else 0, *m, mix]
assert len(nums) <= 65536, f"{len(nums)} numbers: the desk takes 65536"
with open(os.path.join(out, "paper.prop"), "w") as f:
    f.write(" ".join(num(x) for x in nums) + "\n" + "\n".join(texts) + "\n")

# ---- the film's script: the desk, its windows, the camera ----
here = os.path.dirname(os.path.abspath(__file__))
lines = ["0 app.close console", "0.2 hide", f"{START} thing.start prop"]
# real windows at their everyday size: three of the shipped pictures, and a terminal
walls = os.path.abspath(os.path.join(here, "../../../looks/wallpapers"))
SHOWN = {"list": "mirror-peak", "tides": "rose-coast", "garden": "amber-shore"}
for k, (name, at, size) in enumerate(WINDOWS):
    t = 0.3 + 0.3 * k
    if name in SHOWN:
        lines.append(f"{t:.2f} app.start mpv --wayland-app-id={name} --no-config --no-osc --no-terminal --image-display-duration=inf "
                     f"--keepaspect-window=no --panscan=1.0 --autofit={size[0]}x{size[1]} {walls}/{SHOWN[name]}.jpg")
    else:
        lines.append(f"{t:.2f} app.start foot --app-id={name} --font=monospace:size=11 --window-size-pixels={size[0]}x{size[1]} sh {here}/term.sh {name}")
# the film stands until all four windows are on the plane
lines.append("2.80 wait " + " ".join(w[0] for w in WINDOWS))
lines += [f"{2.9 + 0.1 * k:.2f} app.move {name} {at[0]} {at[1]}" for k, (name, at, _) in enumerate(WINDOWS)]
CAMERA = [(0.0, "960 540 1 0 0"), (2.05, "960 540 1 0 0"), (3.75, "890 300 0.8 37 -12"), (5.35, "1040 320 0.8 40 9"), (7.35, "960 540 1 0 0"), (11.0, "960 540 1 0 0")]
# the windows are looked at once, so that they have drawn themselves before they are wanted
lines.append("4.00 cut camera 960 380 0.52 0 0")
lines.append(f"{START - 0.2:.2f} cut camera 960 540 1 0 0")
lines += [f"{PRE + t:.3f} camera {v}" for t, v in CAMERA]
for t, v in ((0.0, os.environ.get("SHUTTER", "0.5")),): lines.append(f"{t} shutter {v}")
lines.sort(key=lambda l: float(l.split()[0]))
with open(os.path.join(out, "paper.film"), "w") as f: f.write("\n".join(lines) + "\n")
print(f"{len(nums)} numbers, {len(parts)} parts")
