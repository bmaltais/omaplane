"""Runs the scenes: the desk writes each one, Cycles renders it, and what differs, sinks in or hangs is listed.
Run by tools/blender/compare.sh, inside Blender."""
import argparse
import json
import os
import re
import subprocess
import sys
import time

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
# no caches beside the sources
sys.dont_write_bytecode = True
import geometry
import render
import scenes
import solids

ROOT = os.path.dirname(os.path.dirname(HERE))
W, H = render.W, render.H
# a pass is told apart where it differs by this (of 1), over this many pixels of the small picture
LIMIT = {"sun": 0.3, "lamps": 0.3, "light": 0.11}
LEAST = 150


def blur(a, r=3):
    """The mean over a square 2r+1 wide: edges of another softness are not told apart."""
    n = 2 * r + 1
    p = np.pad(a, ((r + 1, r), (r + 1, r)), mode="edge").astype(np.float64).cumsum(0).cumsum(1)
    return (p[n:, n:] - p[:-n, n:] - p[n:, :-n] + p[:-n, :-n]) / (n * n)


def grow(mask, r):
    return blur(mask.astype(float), r) > 1e-9


def edges(ids):
    out = np.zeros(ids.shape, bool)
    out[1:, :] |= ids[1:, :] != ids[:-1, :]
    out[:, 1:] |= ids[:, 1:] != ids[:, :-1]
    return out


def regions(where):
    """The connected parts of a mask: lists of (y, x)."""
    left = set(zip(*(c.tolist() for c in np.nonzero(where))))
    out = []
    while left:
        part = [left.pop()]
        for y, x in part:
            for n in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
                if n in left:
                    left.remove(n)
                    part.append(n)
        if len(part) >= LEAST:
            out.append(part)
    return out


def told(kind, mine, theirs, valid, ids, names):
    """Where the two differ: each part with its size, which way, where and on what."""
    d = blur(np.where(valid, mine - theirs, 0.0))
    out = []
    for sign, word in ((-1, "darker"), (1, "lighter")):
        for part in regions((sign * d > LIMIT[kind]) & valid):
            ys, xs = np.array([p[0] for p in part]), np.array([p[1] for p in part])
            on = np.bincount(ids[ys, xs]).argmax()
            mean = float(np.abs(d[ys, xs]).mean())
            out.append({"kind": kind, "ours": word, "area": len(part), "mean": round(mean, 2),
                        "score": round(len(part) * mean), "on": names.get(int(on), str(on)),
                        "box": [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())]})
    return out


def ours(path):
    """The desk's picture at Cycles' size."""
    a = render.load(path)
    return (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) / 4


def desk(s, out, more=(), name=None):
    env = {k: v for k, v in os.environ.items() if k not in ("DISPLAY", "WAYLAND_DISPLAY", "XAUTHORITY")}
    env["XDG_STATE_HOME"] = os.path.join(out, "state")
    name = name or s.name
    args = [os.path.join(ROOT, "build", "desk"), "--demo-sound", *s.args, *more,
            "--scene", os.path.join(out, name + ".json"), "--shot", os.path.join(out, name + ".png")]
    for f in s.film:
        args += ["--film", f]
    got = subprocess.run(args, cwd=ROOT, env=env, capture_output=True, text=True, timeout=120, check=False)
    if got.returncode:
        raise RuntimeError(f"{s.name}: desk ended {got.returncode}: {got.stderr}")
    with open(os.path.join(out, name + ".json")) as f:
        return json.load(f), [line for line in got.stderr.splitlines() if line.startswith("desk:")]


def frame_solids(frame, meshes, before):
    """The frame's objects and things as closed solids, the ground left out."""
    out = {}
    for name, mesh in meshes.items():
        if name == "canvas":
            continue
        old = before.get(name)
        out[name] = old[1] if old and old[0] is mesh else solids.Solid(name, geometry.cut_faces(mesh, frame["holes"]))
    for t in frame["things"]:
        out[t["name"]] = solids.Solid(t["name"], geometry.thing_mesh(t))
    return out


def moving(data):
    """Every frame of a film tested: the worst of each pair in each step, and the frame where it is deepest."""
    worst, before, raw = {}, {}, {}
    deepest = (0.0, None, None)
    for n, frame in enumerate(data["frames"]):
        new = geometry.meshes(frame, raw)
        changed = {o["name"] for o in frame["objects"] if "move" not in o or any(abs(x) > 0.01 for x in o["move"])}
        for name in new:
            if name not in changed:
                new[name] = raw[name]
        raw = new
        now = frame_solids(frame, raw, before)
        names = list(now)
        for a, b, d, where in solids.intrusions(now, [(a, b) for i, a in enumerate(names) for b in names[i + 1:]]):
            key = (frame["step"], a, b)
            got = worst.setdefault(key, {"step": frame["step"], "a": a, "b": b, "depth": 0, "frames": 0, "first": n})
            got["frames"] += 1
            if d > got["depth"]:
                got.update(depth=d, frame=n, at=where)
            if d > deepest[0]:
                deepest = (d, frame, dict(raw))
        before = {name: (raw.get(name), now[name]) for name in now}
    return list(worst.values()), deepest[1:]


def glance(data, frame, raw, path):
    """One frame of a film in Cycles, to see what goes through what (no pictures or lamps: they are at rest's)."""
    at_ = dict(data, frames=[frame], pictures=[], lamps=[])
    meshes = {n: geometry.cut_faces(m, frame["holes"]) for n, m in raw.items()}
    things = {t["name"]: (geometry.thing_mesh(t), t) for t in frame["things"]}
    render.World(at_, meshes, things).render(path, sun=True, fill=True, sky=True)


def resting(data):
    """The frame at rest: one in another, and what rests on nothing."""
    frame = data["frames"][0]
    meshes = geometry.meshes(frame, {})
    now = frame_solids(frame, meshes, {})
    names = list(now)
    pairs = [(a, b) for i, a in enumerate(names) for b in names[i + 1:]]
    out = {"in": [{"a": a, "b": b, "depth": d, "at": w} for a, b, d, w in solids.intrusions(now, pairs)], "rest": []}
    ground = meshes["canvas"].v[:, 2].max()
    about = {o["name"]: o for o in frame["objects"] + frame["things"]}
    for name in now:
        o = about[name]
        gap, held = solids.support(name, now, ground, o["at"][2] - o["half"] if o.get("stands") else None)
        # a thing floats 38 over what it stands on; a lifted window hovers
        want = 38.0 if o.get("stands") else 0.0
        if o.get("lifted") and not o.get("stands"):
            continue
        slack = 12.0 if o.get("stands") else 2.0
        if abs(gap - want) > slack or (not held and not o.get("stands")):
            out["rest"].append({"name": name, "gap": gap, "want": want, "middle_held": held,
                                "floats": o.get("floats", False)})
    return out


def picture(s, data, out):
    """Renders the scene's passes and tells where the desk's differ."""
    base = os.path.join(out, s.name)
    frame = data["frames"][0]
    raw = geometry.meshes(frame, {})
    meshes = {n: geometry.cut_faces(m, frame["holes"]) for n, m in raw.items()}
    things = {t["name"]: (geometry.thing_mesh(t), t) for t in frame["things"]}
    world = render.World(data, meshes, things)
    names = {o["group"]: o["name"] for o in frame["objects"]}
    names[64] = "a thing"
    ids = world.mask(base + ".c-mask.exr")
    mine = np.rint(render.load(base + ".mask.png")[0::2, 0::2, 0] * 255 / 3).astype(int)
    mine = np.minimum(mine, 64)
    white = render.material("white", (0.8, 0.8, 0.8))
    solid = ours(base + ".solid.png")
    all_ = world.render(base + ".cycles.png", sun=True, fill=True, sky=True, lamps=True)
    seen, under, open_ = world.sun_seen(base, white)
    thing = (ids == 64) | (mine == 64)
    edge = grow(edges(ids) | edges(mine), 2)
    out_ = []
    # what is seen where the other sees something else
    wrong = (ids != mine) & ~edge
    for part in regions(wrong):
        ys, xs = np.array([p[0] for p in part]), np.array([p[1] for p in part])
        a, b = np.bincount(mine[ys, xs]).argmax(), np.bincount(ids[ys, xs]).argmax()
        out_.append({"kind": "object", "ours": f"{names.get(int(a), a)} where Cycles has {names.get(int(b), b)}",
                     "area": len(part), "mean": 1.0, "score": len(part), "on": names.get(int(a), str(a)),
                     "box": [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())]})
    clean = ~edge & ~thing & (ids == mine)
    # how much of the sun comes, where a face is turned to it
    valid = clean & (open_ > 0.05)
    sun_mine = ours(base + ".sun.png")[..., 0]
    out_ += told("sun", sun_mine, seen, valid, ids, names)
    write(base + ".c-sun.png", np.where(valid, seen, 0.5))
    lamp_mine = ours(base + ".lamps.png")
    if data["lamps"]:
        lit = world.render(base + ".c-lamps.exr", lamps=True, override=white, samples=48)[..., :3].max(-1)
        open_l = world.render(base + ".c-lamps-open.exr", lamps=True, override=white, casts=lambda o: False,
                              samples=16)[..., :3].max(-1)
        reach = clean & (lamp_mine[..., 0] > 0.03) & (blur(open_l) > 0.02)
        vis_l = np.clip(blur(lit, 2) / np.maximum(blur(open_l, 2), 1e-4), 0, 1)
        out_ += told("lamps", lamp_mine[..., 1], vis_l, reach, ids, names)
        write(base + ".c-lamps.png", np.where(reach, vis_l, 0.5))
        write(base + ".o-lamps.png", np.where(reach, lamp_mine[..., 1], 0.5))
    # all together, by brightness; a thing's own glow is a look of its own
    halo = np.zeros((H, W), bool)
    view = data["view"]
    yy, xx = np.mgrid[0:H, 0:W]
    for t in frame["things"]:
        p = np.array(t["at"]) - np.array(view["centre"])
        # seen larger the nearer the eye; the small picture is half the desk's
        near = view["eye"] / (view["eye"] - p @ np.array(view["back"]) * view["zoom"]) * view["zoom"] / 2
        x, y = W / 2 + p @ np.array(view["right"]) * near, H / 2 + p @ np.array(view["down"]) * near
        halo |= (xx - x) ** 2 + (yy - y) ** 2 < (1.8 * t["half"] * near) ** 2
    weights = np.array([0.2126, 0.7152, 0.0722])
    out_ += told("light", solid @ weights, all_ @ weights, clean & ~halo & ~grow(under < 0.97, 24), ids, names)
    return out_


def mirrors(s, data, out):
    """The glass scenes' pairs: what each mirrors alone (four times as bright, to be seen) and Cycles' picture
    with its mirrors in."""
    base = os.path.join(out, s.name)
    frame = data["frames"][0]
    meshes = {n: geometry.cut_faces(m, frame["holes"]) for n, m in geometry.meshes(frame, {}).items()}
    things = {t["name"]: (geometry.thing_mesh(t), t) for t in frame["things"]}
    theirs = render.World(data, meshes, things).mirrored(base + ".c-mirror.exr", data)
    desk(s, out, ["--change", "light.reflect=0"], s.name + ".still")
    mine = render.linear(render.load(base + ".png")) - render.linear(render.load(base + ".still.png"))
    colour(base + ".mirror.png", srgb(4 * mine))
    colour(base + ".c-mirror.png", srgb(4 * theirs))
    cycles = render.linear(render.load(base + ".cycles.png"))
    colour(base + ".cycles-mirror.png", srgb(cycles + theirs[0:H, 0:W]))


def srgb(a):
    a = np.clip(a, 0, 1)
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - 0.055)


def colour(path, a):
    """A colour picture (0 to 1), rows from the top."""
    h, w = a.shape[:2]
    img = render.bpy.data.images.new("out", w, h, alpha=True)
    px = np.ones((h, w, 4), np.float32)
    px[..., :3] = a[::-1]
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw, img.file_format = path, "PNG"
    img.save()
    render.bpy.data.images.remove(img)


def write(path, a):
    """A grey picture (0 to 1), rows from the top."""
    h, w = a.shape
    img = render.bpy.data.images.new("out", w, h, alpha=True)
    px = np.ones((h, w, 4), np.float32)
    px[..., :3] = a[::-1, :, None]
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw, img.file_format = path, "PNG"
    img.save()
    render.bpy.data.images.remove(img)


def crops(out, name, r, label, to):
    """One row of the montage: the desk, Cycles and, for a pass, the two passes."""
    x0, y0, x1, y1 = r["box"]
    w, h = max(x1 - x0 + 60, 240), max(y1 - y0 + 60, 180)
    w, h = max(w, h * 4 // 3), max(h, w * 3 // 4)
    w, h = min(w, W), min(h, H)
    x = min(max((x0 + x1 - w) // 2, 0), W - w)
    y = min(max((y0 + y1 - h) // 2, 0), H - h)
    pics = [(f"{name}.png", "desk"), (f"{name}.cycles.png", "Cycles")]
    if r["kind"] == "sun":
        pics += [(f"{name}.sun.png", "desk: sun alone"), (f"{name}.c-sun.png", "Cycles: sun alone")]
    elif r["kind"] == "lamps":
        pics += [(f"{name}.o-lamps.png", "desk: lamps unblocked"), (f"{name}.c-lamps.png", "Cycles: lamps unblocked")]
    elif r["kind"] == "object":
        pics += [(f"{name}.mask.png", "desk: which object")]
    args = ["magick"]
    for file, word in pics:
        level = ["-level", "0,30%"] if "mask" in file else []
        args += ["(", os.path.join(out, file), "-resize", f"{W}x{H}!", "-gravity", "northwest", "-crop", f"{w}x{h}+{x}+{y}", "+repage", *level,
                 "-resize", "400x300", "-background", "#202020", "-gravity", "center", "-extent", "400x300",
                 "-gravity", "southwest", "-fill", "white", "-undercolor", "#000000a0", "-pointsize", "14",
                 "-annotate", "+4+4", word, ")"]
    args += ["+append", "-background", "#000000", "-gravity", "northwest", "-splice", "0x24", "-fill", "#ffd040",
             "-pointsize", "16", "-annotate", "+6+3", label, to]
    subprocess.run(args, check=True, timeout=60)


def sunk(out, report, to):
    """One row a pair that goes through one another on the way: the deepest film frame of each, in Cycles."""
    worst = {}
    for name, got in report.items():
        for i in got.get("in", []):
            key = (re.sub(r"\..*", "", i["a"]), re.sub(r"\..*", "", i["b"]))
            if "step" in i and i["depth"] > worst.get(key, (0, None))[0]:
                worst[key] = (i["depth"], name, i)
    rows = []
    for depth, name, i in sorted(worst.values(), key=lambda w: -w[0]):
        rows.append(to(len(rows)))
        label = f"{len(rows)}. {name}: {i['b']} through {i['a']}, {depth} px deep, {i['frames']} frames of '{i['step']}' (Cycles)"
        subprocess.run(["magick", os.path.join(out, name + ".worst.png"), "-resize", "800x450", "-background",
                        "#000000", "-gravity", "west", "-extent", "1600x450", "-gravity", "northwest", "-splice",
                        "0x24", "-fill", "#ffd040", "-pointsize", "16", "-annotate", "+6+3", label, rows[-1]],
                       check=True, timeout=60)
    return rows


def montage(out, report, most=16):
    """The worst first, one row each; the causes (pass, which way, on what kind) take turns."""
    causes = {}
    found = [(name, r) for name, got in report.items() for r in got.get("differs", [])]
    rows = sunk(out, report, lambda n: os.path.join(out, f"row{n:02}.png"))
    most -= len(rows)
    for name, r in sorted(found, key=lambda f: -f[1]["score"]):
        key = (r["kind"], r["ours"] if r["kind"] != "object" else "", re.sub(r"[.-].*", "", r["on"]))
        mine = causes.setdefault(key, {})
        mine.setdefault(re.sub(r"-night$", "", name), (name, r))
    turns = [list(c.values()) for c in causes.values()]
    picked = [turn[i] for i in range(most) for turn in turns if i < len(turn)][:most]
    for name, r in sorted(picked, key=lambda f: -f[1]["score"]):
        to = os.path.join(out, f"row{len(rows):02}.png")
        what = r["ours"] if r["kind"] == "object" else f"desk {r['ours']} ({r['kind']})"
        crops(out, name, r, f"{len(rows) + 1}. {name}: {what} on {r['on']}, {r['area']} px, by {r['mean']}", to)
        rows.append(to)
    if rows:
        subprocess.run(["magick", *rows, "-append", os.path.join(out, "montage.png")], check=True, timeout=120)
        for f in rows:
            os.remove(f)


def main():
    ap = argparse.ArgumentParser(prog="tools/blender/compare.sh")
    ap.add_argument("--out", default=os.path.join(ROOT, "build", "ref"))
    ap.add_argument("--random", type=int, default=30, help="random scenes (default 30)")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--only", default="", help="scenes whose name matches this")
    a = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    out = os.path.abspath(a.out)
    os.makedirs(out, exist_ok=True)
    report, t0 = {}, time.time()
    for s in scenes.all_scenes(a.random, a.seed):
        if not re.search(a.only, s.name):
            continue
        t = time.time()
        data, said = desk(s, out)
        got = {"args": s.args, "film": s.film, "desk": said}
        if s.render:
            got["differs"] = picture(s, data, out)
            got.update(resting(data))
            if s.mirror:
                mirrors(s, data, out)
        else:
            got["in"], (frame, raw) = moving(data)
            if frame:
                glance(data, frame, raw, os.path.join(out, s.name + ".worst.png"))
        got["seconds"] = round(time.time() - t, 1)
        report[s.name] = got
        worst = max((d["depth"] for d in got.get("in", [])), default=0)
        print(f"SCENE {s.name}: {len(got.get('differs', []))} differ, {len(got.get('in', []))} in one another"
              f" (deepest {worst}), {len(got.get('rest', []))} at rest wrong, {got['seconds']} s", flush=True)
    with open(os.path.join(out, "found.json"), "w") as f:
        json.dump(report, f, indent=1)
    montage(out, report)
    print(f"SCENE all: {len(report)} scenes in {time.time() - t0:.0f} s; {out}/found.json, {out}/montage.png")


main()
