"""One object in another, and objects that rest on nothing: the meshes as drawn, tested against each other."""
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

# px: less than this is two faces touching
TOUCH = 2.0
# between two samples of a large face
STEP = 6.0
UP, DOWN = Vector((0, 0, 1)), Vector((0, 0, -1))


def capped(mesh):
    """The mesh with its underside closed (a slab is drawn without one): the hull of its lowest corners."""
    v, t = mesh.v, mesh.t
    low = v[:, 2].min()
    base = np.unique(np.round(v[v[:, 2] < low + 0.5][:, :2], 2), axis=0)
    if len(base) < 3:
        return v, t

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    hull = []
    for points in (base, base[::-1]):
        half = []
        for p in points:
            while len(half) >= 2 and cross(half[-2], half[-1], p) <= 0:
                half.pop()
            half.append(p)
        hull += half[:-1]
    n = len(v)
    cap = np.array([(p[0], p[1], low) for p in hull])
    fan = [(n, n + i + 1, n + i) for i in range(1, len(hull) - 1)]
    return np.concatenate([v, cap]), np.concatenate([t, np.array(fan, int)])


class Solid:
    def __init__(self, name, mesh):
        self.name = name
        v, t = capped(mesh)
        self.v, self.t = v, t
        self.lo, self.hi = v.min(0), v.max(0)
        self.tree = BVHTree.FromPolygons(v.tolist(), t.tolist())

    def samples(self, lo, hi):
        """Corners, and points over the faces no farther apart than STEP, within the box."""
        tri = self.v[self.t]
        tri = tri[np.all((tri.max(1) > lo) & (tri.min(1) < hi), axis=1)]
        if not len(tri):
            return np.empty((0, 3))
        # each face from the corner opposite its longest side, so that a sliver is not sampled as a square
        side = np.linalg.norm(np.roll(tri, -1, axis=1) - np.roll(tri, -2, axis=1), axis=2)
        first = side.argmax(1)
        order = (first[:, None] + np.arange(3)) % 3
        tri = tri[np.arange(len(tri))[:, None], order]
        u, w = tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
        nu = np.clip(np.ceil(np.linalg.norm(u, axis=1) / STEP), 1, 120).astype(int)
        nw = np.clip(np.ceil(np.linalg.norm(w, axis=1) / STEP), 1, 120).astype(int)
        out = [tri.reshape(-1, 3), tri.mean(axis=1)]
        for n, m in set(zip(nu.tolist(), nw.tolist())):
            if n == 1 and m == 1:
                continue
            pick = (nu == n) & (nw == m)
            i, j = np.meshgrid(np.linspace(0, 1, n + 1), np.linspace(0, 1, m + 1))
            keep = i + j <= 1.0001
            out.append((tri[pick, 0][:, None] + i[keep][None, :, None] * u[pick][:, None]
                        + j[keep][None, :, None] * w[pick][:, None]).reshape(-1, 3))
        pts = np.concatenate(out)
        pts = pts[np.all((pts > lo) & (pts < hi), axis=1)]
        # one a cell of the plane is enough
        _, at = np.unique(np.round(pts / (STEP / 2)).astype(int), axis=0, return_index=True)
        return pts[at]

    def holds(self, p):
        """Whether the point is inside: the solid is both over and under it."""
        return (self.tree.ray_cast(p, UP)[0] is not None) and (self.tree.ray_cast(p, DOWN)[0] is not None)


def depth(a, b):
    """How deep some point of `a` is inside `b`, and where."""
    most, where = 0.0, None
    for p in a.samples(b.lo + TOUCH, b.hi - TOUCH):
        v = Vector(p)
        near = b.tree.find_nearest(v)
        if near[3] > most and b.holds(v):
            most, where = near[3], [round(float(x)) for x in p]
    return most, where


def intrusions(solids, pairs):
    """[(a, b, depth, where)] of the named pairs that are one in the other."""
    out = []
    for a, b in pairs:
        x, y = solids[a], solids[b]
        if np.any(x.lo > y.hi - TOUCH) or np.any(y.lo > x.hi - TOUCH):
            continue
        # no face crosses a face, and neither is in the other: apart
        if not x.tree.overlap(y.tree) and not x.holds(Vector(y.v[0])) and not y.holds(Vector(x.v[0])):
            continue
        d, where = max(depth(x, y), depth(y, x), key=lambda r: r[0])
        if d > TOUCH and where:
            out.append((a, b, round(float(d), 1), where))
    return out


def support(name, solids, ground, bottom=None):
    """What is under the object: (the least gap below it, whether its middle is over what it touches). With `bottom`
    it floats, its foot at that height however it is turned: the gap is then from there down to the highest surface
    under any of it."""
    me = solids[name]
    low = me.v[me.v[:, 2] < me.lo[2] + 0.5]
    xs = np.linspace(me.lo[0] + 1, me.hi[0] - 1, 25)
    ys = np.linspace(me.lo[1] + 1, me.hi[1] - 1, 25)
    others = [s for n, s in solids.items() if n != name]
    gap, touching, highest = 1e9, [], ground
    mine = [(x, y) for x in xs for y in ys] + [(p[0], p[1]) for p in low[::max(len(low) // 100, 1)]]
    for x, y in mine:
        up = me.tree.ray_cast(Vector((x, y, me.lo[2] - 5)), UP)[0]
        if up is None:
            continue
        under = ground
        for s in others:
            hit = s.tree.ray_cast(Vector((x, y, up.z + 0.6)), DOWN)[0]
            if hit is not None:
                under = max(under, hit.z)
        highest = max(highest, under)
        g = up.z - under
        gap = min(gap, g)
        if g < 2.0:
            touching.append((x, y))
    middle = (me.lo[:2] + me.hi[:2]) / 2
    held = False
    if touching:
        t = np.array(touching)
        # the middle lies between what it touches, or it would tip
        held = all((t[:, k].min() - 2 <= middle[k] <= t[:, k].max() + 2) for k in (0, 1))
    if bottom is not None:
        gap = bottom - highest
    return float(round(float(gap), 1)), held
