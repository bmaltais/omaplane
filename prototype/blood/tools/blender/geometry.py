"""The desk's scene file as solids: faces cut where things are sunk into them, things as their shapes, the world
in the desk's own units (x right, y down, z to the viewer; px)."""
import math

import numpy as np
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt


def turn(v, a):
    """geom.blood's `turn`: a sheet at angle `a` to the world."""
    c, s = math.cos(a), math.sin(a)
    x, y, z = v[..., 0], v[..., 1], v[..., 2]
    return np.stack([x, y * c + z * s, z * c - y * s], axis=-1)


class Mesh:
    """Corners (n, 3), triangles (m, 3) and each triangle's tag (colour, cut, material)."""

    def __init__(self, v, t, k):
        self.v, self.t, self.k = v, t, k

    def moved(self, by):
        return Mesh(self.v + np.asarray(by), self.t, self.k)


def meshes(frame, before):
    """The frame's objects by name; `before` is the frame before's (for what only moved)."""
    out = {}
    for o in frame["objects"]:
        if "move" in o:
            out[o["name"]] = before[o["name"]].moved(o["move"])
        else:
            out[o["name"]] = Mesh(np.array(o["v"], float).reshape(-1, 3), np.array(o["t"], int).reshape(-1, 3),
                                  np.array(o["k"], int))
    return out


def rounded(cx, cy, hw, hh, r, n=8):
    r = max(min(r, hw, hh), 0.01)
    out = []
    for c, (sx, sy) in enumerate(((1, -1), (1, 1), (-1, 1), (-1, -1))):
        for i in range(n + 1):
            a = math.radians(c * 90 - 90 + i * 90 / n)
            out.append((cx + sx * (hw - r) + r * math.cos(a), cy + sy * (hh - r) + r * math.sin(a)))
    return out


def cover_mesh(cover, n=10):
    """A glass cover (ref.blood: `say_covers`) as ink.wgsl's `glass` turns its normal: flat in the middle, its
    rim curving down to the edge over `band` by `dome`."""
    ox, oy, oz, angle, z, cx, cy, hw, hh, corner, band, dome = cover
    v, t = [], []
    for i in range(n + 1):
        d = band * i / n
        ring = rounded(cx, cy, hw - d, hh - d, max(max(corner, band) - d, 0.0))
        v += [(x, y, z + dome * (1 - (1 - i / n) ** 2)) for x, y in ring]
        k = len(ring)
        if i:
            a, b = (i - 1) * k, i * k
            for j in range(k):
                t += [(a + j, a + (j + 1) % k, b + (j + 1) % k), (a + j, b + (j + 1) % k, b + j)]
    middle = len(v)
    v.append((cx, cy, z + dome))
    t += [(n * k + j, n * k + (j + 1) % k, middle) for j in range(k)]
    world = turn(np.array(v), angle) + np.array([ox, oy, oz])
    return Mesh(world, np.array(t), np.zeros(len(t), int))


def inside_rounded(p, h):
    cx, cy, hw, hh, r = h
    qx, qy = abs(p[0] - cx) - hw + r, abs(p[1] - cy) - hh + r
    return math.hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - r < 0


def point(points, p):
    """The corner's number in `points` ({place: number}), added if new."""
    return points.setdefault((round(float(p[0]), 2), round(float(p[1]), 2)), len(points))


def cut_faces(mesh, holes):
    """The faces marked as cut (common.wgsl: tag + 64) with their holes really cut, as the shader leaves them."""
    cut = (mesh.k & 64) != 0
    if not cut.any() or not holes:
        return mesh
    frames = {}
    for h in holes:
        ox, oy, oz, angle, cx, cy, hw, hh, radius, grow, level = h
        frames.setdefault((ox, oy, oz, angle), {}).setdefault(level, []).append(
            (cx, cy, hw + grow, hh + grow, radius + grow))
    verts, tris, tags = [mesh.v], [], []
    used = np.zeros(len(mesh.t), bool)
    extra = len(mesh.v)
    for (ox, oy, oz, angle), levels in frames.items():
        local = turn(mesh.v - np.array([ox, oy, oz]), -angle)
        for level, cuts in levels.items():
            flat = np.all(np.abs(local[mesh.t][:, :, 2] - level) <= 0.2, axis=1)
            chosen = np.nonzero(cut & flat & ~used)[0]
            if not len(chosen):
                continue
            face = local[mesh.t[chosen]][:, :, :2]
            lo, hi = face.reshape(-1, 2).min(0), face.reshape(-1, 2).max(0)
            here = [h for h in cuts if h[0] + h[2] > lo[0] and h[0] - h[2] < hi[0]
                    and h[1] + h[3] > lo[1] and h[1] - h[3] < hi[1]]
            if not here:
                continue
            used[chosen] = True
            # each corner once, by where it is
            points, count = {}, {}

            for tri in face:
                ids = [point(points, p) for p in tri]
                for a, b in ((0, 1), (1, 2), (2, 0)):
                    e = tuple(sorted((ids[a], ids[b])))
                    if e[0] != e[1]:
                        count[e] = count.get(e, 0) + 1
            edges = [e for e, n in count.items() if n == 1]
            for h in here:
                ring = [point(points, p) for p in rounded(*h)]
                edges += [(ring[i - 1], ring[i]) for i in range(len(ring)) if ring[i - 1] != ring[i]]
            got = delaunay_2d_cdt([Vector(key) for key in points], edges, [], 0, 1e-4)
            new = np.array([[p.x, p.y] for p in got[0]])
            if not len(got[2]):
                continue
            idx = np.array(got[2])
            mid = new[idx].mean(axis=1)
            # inside the face it was, and in no hole
            a, b, c = face[:, 0], face[:, 1], face[:, 2]

            def side(p, q, m):
                return (q[:, 0] - p[:, 0]) * (m[1] - p[:, 1]) - (q[:, 1] - p[:, 1]) * (m[0] - p[:, 0])

            keep = []
            for i, m in enumerate(mid):
                s1, s2, s3 = side(a, b, m), side(b, c, m), side(c, a, m)
                within = (((s1 >= 0) & (s2 >= 0) & (s3 >= 0)) | ((s1 <= 0) & (s2 <= 0) & (s3 <= 0))).any()
                if within and not any(inside_rounded(m, h) for h in here):
                    keep.append(i)
            world = turn(np.column_stack([new, np.full(len(new), level)]), angle) + np.array([ox, oy, oz])
            verts.append(world)
            for i in keep:
                tri = idx[i]
                # wound as the face was: to the viewer
                p, q, r = new[tri]
                if (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0]) < 0:
                    tri = tri[::-1]
                tris.append(tri + extra)
                tags.append(mesh.k[chosen[0]])
            extra += len(new)
    t = np.concatenate([mesh.t[~used], np.array(tris, int).reshape(-1, 3)])
    k = np.concatenate([mesh.k[~used], np.array(tags, int)])
    return Mesh(np.concatenate(verts), t, k)


def thing_mesh(thing, n=24):
    """A thing's body (shaders/thing.wgsl's `form`; a change of shape half way is taken as its end)."""
    s, kind = thing["half"], thing["to"]
    v, t = [], []

    def grid(points, rows, cols):
        first = len(v)
        v.extend(points)
        for i in range(rows - 1):
            for j in range(cols - 1):
                a = first + i * cols + j
                t.append((a, a + 1, a + cols + 1))
                t.append((a, a + cols + 1, a + cols))

    if kind == 0:
        round_, half = 0.22 * s, 0.74 * s
        core = half - round_
        steps = np.linspace(-half, half, n + 1)
        for axis in range(3):
            for sign in (-1, 1):
                pts = []
                for a in steps:
                    for b in (steps if sign > 0 else steps[::-1]):
                        q = np.zeros(3)
                        q[axis], q[(axis + 1) % 3], q[(axis + 2) % 3] = sign * half, a, b
                        c = np.clip(q, -core, core)
                        pts.append(c + round_ * (q - c) / np.linalg.norm(q - c))
                grid(pts, n + 1, n + 1)
    else:
        u = np.linspace(0, 2 * math.pi, 2 * n + 1)
        if kind == 1:
            w = np.linspace(-math.pi / 2, math.pi / 2, n + 1)
            pts = [0.94 * s * np.array([math.cos(b) * math.cos(a), math.cos(b) * math.sin(a), math.sin(b)])
                   for b in w for a in u]
        else:
            w = np.linspace(0, 2 * math.pi, n + 1)
            pts = [np.array([(0.72 * s + 0.34 * s * math.cos(b)) * math.cos(a),
                             (0.72 * s + 0.34 * s * math.cos(b)) * math.sin(a), 0.34 * s * math.sin(b)])
                   for b in w for a in u]
        grid(pts, n + 1, 2 * n + 1)
    rows = np.array(thing["rows"]).reshape(3, 3)
    world = np.array(v) @ rows + np.array(thing["at"])
    return Mesh(world, np.array(t), np.zeros(len(t), int))
