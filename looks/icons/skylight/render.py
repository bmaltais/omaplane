"""Models and renders the Skylight look's icons as PNG beside this file.

    looks/icons/skylight/render.sh                              (all of them; needs Blender and rsvg-convert)
    blender -b --factory-startup -P looks/icons/skylight/render.py -- [OUT [SAMPLES [NAME...]]]

Made from nothing for omaplane, under the repository's licence: rounded layers one over another, clean colours that
run from light at the top, seen straight on (the bin a little from above), each layer shading the one under it.
Nothing is shaded behind an icon. The canvas is 64 units square; a sign printed on a layer is an SVG of that canvas.
"""
import math
import random
import subprocess
import sys
import tempfile
from pathlib import Path

import bpy
from mathutils import Vector, noise

sys.path[:0] = [str(Path(__file__).resolve().parent.parent)]
sys.dont_write_bytecode = True
import card

given = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = Path(given[0]) if given else Path(__file__).resolve().parent
SAMPLES = int(given[1]) if len(given) > 1 else 128
ONLY = given[2:]
SIDE = 256

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
SIGNS = Path(tempfile.mkdtemp())


def linear(colour):
    """The light's own numbers for the screen's colour `#rrggbb`."""
    parts = [int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in parts)


def sign(name, body):
    """The SVG `body` on the canvas, as a picture to print."""
    svg = SIGNS / f"{name}.svg"
    svg.write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 64 64">{body}</svg>')
    subprocess.run(["rsvg-convert", str(svg), "-o", str(SIGNS / f"{name}.png")], check=True)
    return name


def paint(top, bottom, high, low, printed=None, rough=0.42):
    """A skin whose colour runs from `top` at the canvas's height `high` to `bottom` at `low`; `printed`: a sign on it."""
    made = bpy.data.materials.new("paint")
    made.use_nodes = True
    nodes, links = made.node_tree.nodes, made.node_tree.links
    skin = nodes["Principled BSDF"]
    skin.inputs["Roughness"].default_value = rough
    skin.inputs["Specular IOR Level"].default_value = 0.22
    where = nodes.new("ShaderNodeNewGeometry")
    apart = nodes.new("ShaderNodeSeparateXYZ")
    links.new(where.outputs["Position"], apart.inputs[0])
    share = nodes.new("ShaderNodeMapRange")
    share.inputs["From Min"].default_value, share.inputs["From Max"].default_value = 32.0 - low, 32.0 - high
    links.new(apart.outputs["Z"], share.inputs["Value"])
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs["A"].default_value = (*linear(bottom), 1)
    mix.inputs["B"].default_value = (*linear(top), 1)
    links.new(share.outputs["Result"], mix.inputs["Factor"])
    colour = mix.outputs["Result"]
    if printed:
        uv = nodes.new("ShaderNodeTexCoord")
        picture = nodes.new("ShaderNodeTexImage")
        picture.image = bpy.data.images.load(str(SIGNS / f"{printed}.png"))
        picture.extension = "CLIP"
        links.new(uv.outputs["UV"], picture.inputs["Vector"])
        over = nodes.new("ShaderNodeMix")
        over.data_type = "RGBA"
        links.new(colour, over.inputs["A"])
        links.new(picture.outputs["Color"], over.inputs["B"])
        links.new(picture.outputs["Alpha"], over.inputs["Factor"])
        colour = over.outputs["Result"]
    links.new(colour, skin.inputs["Base Color"])
    return made


def arc(x, y, r, start, sweep=90, steps=10):
    """An arc about the canvas's `x y` from the angle `start`, clockwise as seen."""
    return [(x + r * math.cos(math.radians(start + sweep * n / steps)), y + r * math.sin(math.radians(start + sweep * n / steps))) for n in range(steps + 1)]


def rrect(x, y, w, h, r):
    return arc(x + r, y + r, r, 180) + arc(x + w - r, y + r, r, 270) + arc(x + w - r, y + h - r, r, 0) + arc(x + r, y + h - r, r, 90)


def circle(x, y, r, steps=64):
    return arc(x, y, r, 0, 360, steps)[:-1]


def layer(outlines, near, thick, material, bevel=0.7):
    """A layer cut along the first of `outlines`, the others openings, `near` units before the ground, edges round."""
    line = bpy.data.curves.new("layer", "CURVE")
    line.dimensions, line.fill_mode = "2D", "BOTH"
    bevel = min(bevel, thick / 2 - 0.01)
    line.extrude, line.bevel_depth, line.offset = thick / 2 - bevel, bevel, -bevel
    line.bevel_resolution = 5
    for outline in outlines:
        spline = line.splines.new("POLY")
        spline.points.add(len(outline) - 1)
        for point, (x, y) in zip(spline.points, outline):
            point.co = (x - 32.0, 32.0 - y, 0, 1)
        spline.use_cyclic_u = True
    made = bpy.data.objects.new("layer", line)
    scene.collection.objects.link(made)
    bpy.context.view_layer.objects.active = made
    made.select_set(True)
    bpy.ops.object.convert(target="MESH")
    made = bpy.context.object
    made.select_set(False)
    uvs = made.data.uv_layers.active or made.data.uv_layers.new()
    for loop in made.data.loops:
        p = made.data.vertices[loop.vertex_index].co
        uvs.data[loop.index].uv = ((p.x + 32.0) / 64.0, (p.y + 32.0) / 64.0)
    made.data.materials.clear()
    made.data.materials.append(material)
    made.rotation_euler = (math.radians(90), 0, 0)
    made.location = (0, -(near + thick / 2), 0)
    return made


# ---- the folders

def stroke(d, width=3.0, fill="none", colour="#ffffff"):
    return f'<path d="{d}" fill="{fill}" stroke="{colour}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>'


# the signs of the folders with a meaning, white on a badge as Downloads' arrow is
BADGES = {
    "user-desktop": stroke("M37.5 39 H52.5 V49 H37.5 Z M45 49 V53 M41 53 H49", 2.4),
    "folder-documents": stroke("M40 36.5 H47 L50.5 40 V53.5 H40 Z M43 44 H47.5 M43 48.5 H47.5", 2.4),
    "folder-pictures": stroke("M37 51 L42.5 43.5 L46 48 L48.5 45.5 L53 51 Z M49 39.5 h.2", 2.6),
    "folder-music": stroke("M42.5 50 V39 L50.5 37.5 V48 M42.5 50 a2.6 2.2 0 1 1 -.1 -.1 M50.5 48 a2.6 2.2 0 1 1 -.1 -.1", 2.4),
    "folder-videos": stroke("M41 38.5 L52 45 L41 51.5 Z", 2.6),
}


def folder(download=False, badge=None):
    back = paint("#e3a21c", "#c67f06", 8, 56)
    tab = arc(10, 13, 5, 180) + [(23.0, 8.0), (26.0, 9.2), (31.0, 14.5), (33.0, 15.5)] + arc(54, 20.5, 5, 270) + arc(54, 50, 5, 0) + arc(10, 50, 5, 90)
    layer([tab], 0.0, 3.0, back, 0.9)
    layer([rrect(9, 18.5, 46, 24, 2.5)], 3.2, 1.2, paint("#ffffff", "#dfe6f0", 18, 34), 0.4)
    layer([rrect(5, 23.5, 54, 33, 5.5)], 6.0, 3.2, paint("#ffdd6e", "#f4b11d", 23, 57), 1.2)
    if download:
        layer([circle(45, 45, 12.5)], 10.0, 2.6, paint("#46a9f5", "#0a6cc9", 33, 57), 1.0)
        arrow = [(42.6, 37.5), (47.4, 37.5), (47.4, 45.2), (52.0, 45.2), (45.0, 52.8), (38.0, 45.2), (42.6, 45.2)]
        layer([arrow], 12.8, 1.2, paint("#ffffff", "#eef3fa", 37, 53), 0.4)
    if badge:
        layer([circle(45, 45, 12.5)], 10.0, 2.6, paint("#46a9f5", "#0a6cc9", 33, 57, sign(badge, BADGES[badge])), 1.0)


# ---- the pages

def lines(rows, x, colour, high=3.0):
    return "".join(f'<rect x="{x}" y="{y}" width="{w}" height="{high}" rx="{high / 2}" fill="{colour}"/>' for y, w in rows)



# kind: the plate's two colours and the white sign on it, inside the plate of 38 by 25 from 6 30
KINDS = {
    "document": ("#4c9ef0", "#1c66c4", lines([(35, 26), (41, 26), (47, 17)], 12, "#ffffff", 3.4)),
    "pdf": ("#ee6a60", "#c42f2a", stroke("M11 49 V36 H14.5 Q19 36 19 40 Q19 44 14.5 44 H11 M22.5 36 V49 H26 Q31.5 49 31.5 42.5 Q31.5 36 26 36 Z M35.5 49 V36 H40.5 M35.5 42.4 H39.5", 2.9)),
    "picture": ("#47c2e8", "#1486b8", '<circle cx="33" cy="37" r="3.8" fill="#fff"/>' + stroke("M10.5 50 L20 38.5 L27.5 47 L31.5 43.5 L39.5 50 Z", 2.0, "#ffffff")),
    "sound": ("#b070ea", "#7436bd", stroke("M20.5 47 V36.5 L33 34 V44.5", 3.0) + '<ellipse cx="17.4" cy="47.4" rx="4.8" ry="3.7" fill="#fff"/><ellipse cx="29.9" cy="44.9" rx="4.8" ry="3.7" fill="#fff"/>'),
    "film": ("#7d72ee", "#453ab8", stroke("M20 35.5 L33.5 42.5 L20 49.5 Z", 3.2, "#ffffff")),
    "archive": ("#e8ab3c", "#b4731a", "".join(f'<rect x="{21.2 if i % 2 else 25.2}" y="{31.6 + i * 3}" width="4" height="2.6" rx="0.6" fill="#fff"/>' for i in range(5)) + '<rect x="21" y="46.6" width="8.4" height="6.6" rx="2.2" fill="#fff"/>'),
    "code": ("#35b7a3", "#147d70", stroke("M17 36 L10.5 42.5 L17 49 M33 36 L39.5 42.5 L33 49 M28 34.5 L22 50.5", 3.4)),
    "web": ("#3fa0f2", "#1260b8", stroke("M25 33 A9.5 9.5 0 1 1 24.99 33 Z M15.5 42.5 H34.5 M25 33 C19.5 37 19.5 48 25 52 M25 33 C30.5 37 30.5 48 25 52", 2.3)),
    "table": ("#45b46a", "#1c7c41", stroke("M12 34.5 H38 V50.5 H12 Z M12 40 H38 M12 45.5 H38 M21 34.5 V50.5", 2.3)),
    "slides": ("#f59a45", "#cc5f14", lines([], 0, "") + "".join(f'<rect x="{x}" y="{y}" width="5.6" height="{50 - y}" rx="1.4" fill="#fff"/>' for x, y in ((13, 42), (22, 34.5), (31, 38.5)))),
    "font": ("#8796ac", "#55647b", stroke("M10.5 49.5 L17.5 34.5 L24.5 49.5 M13.5 44.5 H21.5 M29.5 40.5 Q38 37.5 38 44 V49.5 M38 44 Q29 43 29 47 Q29.5 50.5 34 49.5 Q37 48.8 38 46.5", 3.1)),
}


def page(kind):
    printed = None
    if kind == "text":
        printed = sign("lines", lines([(17, 17), (24, 28), (31, 24), (38, 28), (45, 21), (52, 26)], 18, "#8493a8", 3.2))
    # a grey plate a little larger under the white one gives the page its edge on a pale ground
    def outline(grow):
        return (arc(14.5, 8, 3.5 + grow, 180) + [(40.0 + grow * 0.4, 4.5 - grow)] + [(52.5 + grow, 17.0 - grow * 0.4)]
                + arc(49, 56, 3.5 + grow, 0) + arc(14.5, 56, 3.5 + grow, 90))
    layer([outline(1.0)], 0.0, 1.0, paint("#b4bfcf", "#8c99ae", 4, 60), 0.3)
    layer([outline(0.0)], 1.0, 1.8, paint("#ffffff", "#e4eaf3", 4, 60, printed), 0.6)
    layer([[(40.0, 4.8), (52.3, 17.1), (43.5, 17.1), (40.6, 15.8), (40.0, 13.5)]], 3.0, 1.2, paint("#dfe6f0", "#b9c5d8", 5, 17), 0.4)
    if kind in KINDS:
        top, bottom, body = KINDS[kind]
        layer([rrect(6, 30, 38, 25, 5)], 5.0, 2.4, paint(top, bottom, 30, 55, sign(kind, body)), 0.9)


# ---- the bin

def turned(line, material, around=96):
    """The profile `line` of (radius, height) turned round the upright axis."""
    points, faces = [], []
    for radius, height in line:
        for k in range(around):
            turn = 2 * math.pi * k / around
            points.append((radius * math.cos(turn), radius * math.sin(turn), height))
    for row in range(len(line) - 1):
        for k in range(around):
            n = (k + 1) % around
            faces.append((row * around + k, row * around + n, (row + 1) * around + n, (row + 1) * around + k))
    mesh = bpy.data.meshes.new("turned")
    mesh.from_pydata(points, [], faces)
    for face in mesh.polygons:
        face.use_smooth = True
    mesh.materials.append(material)
    made = bpy.data.objects.new("turned", mesh)
    scene.collection.objects.link(made)
    return made


def ball(where, size, seed, material):
    """A crumpled sheet."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=1, location=where)
    made = bpy.context.object
    shift = Vector((seed * 7.3, seed * 3.1, seed * 5.7))
    for point in made.data.vertices:
        way = point.co.normalized()
        cells = noise.voronoi(way * 1.5 + shift)[0]
        point.co = way * size * (0.82 + 0.38 * (cells[1] - cells[0]) + 0.10 * noise.noise(way * 4.0 + shift))
    made.data.materials.append(material)
    return made


def pail(full):
    """A pail in canvas units, its mouth at the height 11 and its foot at -24, a band of blue under the lip."""
    foot, mouth, low, high = 17.0, 22.5, -26.0, 13.0

    def wide(z):
        return foot + (mouth - foot) * (z - low) / (high - low)
    body = paint("#f3f6fb", "#b7c3d6", 18, 58, rough=0.35)
    inner = paint("#8b99b0", "#6c7a92", 14, 58, rough=0.6)
    band = paint("#46a9f5", "#1272d0", 22, 34, rough=0.3)
    turned([(0.0, low), (foot - 2.5, low), (foot - 0.6, low + 0.7), (foot + 0.1, low + 2.5), (wide(high), high)], body)
    turned([(wide(high) - 1.4, high), (foot - 1.4, low + 2.5), (0.0, low + 2.5)], inner)
    turned([(wide(z) + 0.45, z) for z in (0.0, 0.5, 6.0, 6.5)], band)
    turned([(mouth - 0.4 + 1.9 * math.cos(a), high + 1.9 * math.sin(a)) for a in [2 * math.pi * n / 24 for n in range(25)]], paint("#ffffff", "#d3dcea", 16, 22, rough=0.25))
    for n in range(12):
        turn = 2 * math.pi * n / 12 + math.pi / 12
        for_line = bpy.data.curves.new("rib", "CURVE")
        for_line.dimensions, for_line.bevel_depth, for_line.use_fill_caps = "3D", 0.8, True
        spline = for_line.splines.new("POLY")
        spline.points.add(1)
        for point, z in zip(spline.points, (low + 5.0, -3.5)):
            point.co = (wide(z) * math.cos(turn), wide(z) * math.sin(turn), z, 1)
        rib = bpy.data.objects.new("rib", for_line)
        scene.collection.objects.link(rib)
        for_line.materials.append(paint("#cdd7e6", "#9fadc4", 34, 58))
    if not full:
        return
    random.seed(7)
    white = paint("#ffffff", "#dbe3ef", 0, 30, rough=0.8)
    blue = paint("#bfe0fc", "#8cc4f4", 0, 30, rough=0.8)
    heap = [(-9, -4, 15, 9.6), (9, -5, 14, 9.2), (0, 6, 19, 10.5), (-1, -9, 11, 8.6), (13, 7, 15, 7.6), (-14, 7, 14, 7.4), (3, -1, 24, 7.6)]
    for n, (x, y, z, size) in enumerate(heap):
        ball((x, y, z), size, n + 1, blue if n in (1, 4) else white)


# ---- the rest

def gear():
    teeth = []
    for n in range(8):
        mid = -90 + n * 45
        teeth += arc(32, 32, 28.0, mid - 10, 20, 6) + arc(32, 32, 21.0, mid + 17, 11, 4)
    for _ in range(3):
        teeth = [((a[0] + 2 * b[0] + c[0]) / 4, (a[1] + 2 * b[1] + c[1]) / 4) for a, b, c in zip(teeth[-1:] + teeth[:-1], teeth, teeth[1:] + teeth[:1])]
    layer([teeth, circle(32, 32, 9.0)], 0.0, 5.0, paint("#c3cede", "#66758d", 4, 60, rough=0.34), 1.6)
    layer([circle(32, 32, 15.5), circle(32, 32, 7.5)], 6.0, 3.0, paint("#52b2f8", "#0a65c0", 17, 47, rough=0.3), 1.3)


def task_view():
    # greys, so that the group on the taskbar has one blue sign, Start's: a dark window behind, a light one before
    layer([rrect(4, 7, 40, 36, 7)], 0.0, 3.0, paint("#45454a", "#232327", 7, 43), 1.0)
    layer([rrect(19, 20, 41, 38, 7)], 6.0, 3.4, paint("#d4d6da", "#aeb1b8", 20, 58), 1.2)
    layer([rrect(23, 30, 33, 24, 3.5)], 9.6, 0.8, paint("#fafafa", "#e2e3e6", 30, 54), 0.3)


def plane():
    layer([[(58.0, 6.0), (43.0, 58.0), (27.0, 39.5)]], 0.0, 3.0, paint("#0a69b8", "#004a86", 8, 56), 0.9)
    layer([[(27.0, 39.5), (58.0, 6.0), (30.0, 52.0)]], 3.0, 1.6, paint("#7cc4fb", "#3f9be6", 20, 52), 0.5)
    layer([[(3.0, 27.0), (58.0, 6.0), (27.0, 39.5)]], 5.5, 3.0, paint("#34a1f2", "#0070cc", 8, 40), 0.9)


def models():
    pin = paint("#c2ccdb", "#8b99ae", 3, 61)
    for at in (19.5, 32.0, 44.5):
        for x, y, w, h in ((at - 2.6, 3, 5.2, 12), (at - 2.6, 49, 5.2, 12), (3, at - 2.6, 12, 5.2), (49, at - 2.6, 12, 5.2)):
            layer([rrect(x, y, w, h, 1.8)], 0.0, 2.0, pin, 0.6)
    layer([rrect(9, 9, 46, 46, 11)], 2.0, 4.0, paint("#47b0f6", "#5a37c8", 9, 55, rough=0.3), 1.6)
    white = paint("#ffffff", "#e8edfb", 19, 45)
    letter_a = [(14.5, 45.0), (23.2, 19.0), (30.8, 19.0), (39.5, 45.0), (32.6, 45.0), (31.2, 40.0), (22.8, 40.0), (21.4, 45.0)]
    layer([letter_a, [(24.5, 34.2), (29.5, 34.2), (27.0, 25.8)]], 6.6, 2.0, white, 0.5)
    layer([rrect(42.5, 19.0, 7.0, 26.0, 1.4)], 6.6, 2.0, white, 0.5)


def console():
    layer([rrect(5, 5, 54, 54, 12)], 0.0, 4.0, paint("#5b6b86", "#2f3a50", 5, 59, rough=0.35), 1.6)
    knob = paint("#ffffff", "#dbe4f2", 14, 52, rough=0.3)
    for x, at in ((17.0, 41.0), (32.0, 22.0), (47.0, 33.0)):
        layer([rrect(x - 2.2, 13, 4.4, 38, 2.2)], 4.0, 0.8, paint("#1c2435", "#1c2435", 13, 51), 0.3)
        layer([rrect(x - 2.2, at, 4.4, 51 - at, 2.2)], 4.6, 0.8, paint("#52b2f8", "#1a7fd8", 13, 51), 0.3)
        layer([rrect(x - 6.5, at - 5.0, 13.0, 10.0, 3.6)], 6.0, 4.0, knob, 1.5)


ICONS = {"folder": folder, "folder-download": lambda: folder(True)}
ICONS |= {k: (lambda k=k: folder(badge=k)) for k in BADGES}
ICONS |= {("page" if k == "page" else f"page-{k}"): (lambda k=k: page(k)) for k in ["page", "text", *KINDS]}
ICONS |= {"bin-empty": lambda: pail(False), "bin-full": lambda: pail(True), "settings": gear, "task-view": task_view,
          "start": plane, "models": models, "console": console}


def stage(tilt):
    """The camera, `tilt` radians above, the sun over the left shoulder and a white sky: a face turned to the eye
    keeps its own colour, and each layer shades what lies under it."""
    for one in list(bpy.data.objects):
        bpy.data.objects.remove(one)
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy, sun.angle = 1.75, math.radians(38)
    lit = bpy.data.objects.new("sun", sun)
    lit.rotation_euler = Vector((0.40, 0.72, -0.57)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(lit)
    eye = bpy.data.cameras.new("eye")
    eye.type, eye.ortho_scale = "ORTHO", 62.0
    eye.clip_end = 1000
    seen = bpy.data.objects.new("eye", eye)
    seen.location = (0, -200 * math.cos(tilt), 200 * math.sin(tilt))
    seen.rotation_euler = (math.radians(90) - tilt, 0, 0)
    scene.collection.objects.link(seen)
    scene.camera = seen


world = bpy.data.worlds.new("world")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.62
scene.world = world
scene.render.engine = "CYCLES"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
card.use(scene)
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = SIDE
scene.view_settings.view_transform = "Standard"
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.image_settings.compression = 100
for name, make in ICONS.items():
    if ONLY and name not in ONLY:
        continue
    stage(math.radians(22) if name.startswith("bin-") else 0.0)
    make()
    scene.render.filepath = str(OUT / f"{name}.png")
    bpy.ops.render.render(write_still=True)
