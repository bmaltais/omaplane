"""Models and renders the Glass look's folders and pages as PNG beside this file.

    looks/icons/glass/render.sh                      (all of them, the signs first: make.py, rsvg-convert)
    blender -b --factory-startup -P looks/icons/glass/render.py -- SIGNS [OUT [SAMPLES [NAME...]]]

A page is a few sheets of paper with thickness and fibre, the first one's corner curling; a folder is two pieces of
card with paper between. All stand on one stage: one camera, one set of lamps, and no shadow behind: the desk casts it.
The canvas is the signs': 64 units square. Each folder is made again with few triangles and written as a mesh
(mesh.py), what is printed on it as shape.
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import mesh as meshes

given = sys.argv[sys.argv.index("--") + 1:]
SIGNS = Path(given[0])
OUT = Path(given[1]) if len(given) > 1 else Path(__file__).resolve().parent
SAMPLES = int(given[2]) if len(given) > 2 else 256
ONLY = given[3:]
SIDE = 256
PAGES = ["page"] + sorted(p.stem for p in SIGNS.glob("page-*.png"))
# the folders are written as meshes too (mesh.py), made again with few triangles
LOW = False

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def at(x, y, near=0.0):
    """The canvas's `x y` in the scene, `near` units before the ground behind."""
    return Vector((x - 32.0, -near, 32.0 - y))


def stuff(name, colour, rough, fibre=0.0, grain=1.0, sign=None, press=0.0, through=0.0):
    """Paper or card of `colour`: `fibre` is how rough its skin is, `sign` a picture printed on it, `press` how deep."""
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    nodes, links = made.node_tree.nodes, made.node_tree.links
    skin = nodes["Principled BSDF"]
    skin.inputs["Roughness"].default_value = rough
    skin.inputs["Specular IOR Level"].default_value = 0.3
    skin.inputs["Subsurface Weight"].default_value = through
    skin.inputs["Subsurface Radius"].default_value = (1.2, 1.0, 0.8)
    where = nodes.new("ShaderNodeTexCoord")
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = grain
    noise.inputs["Detail"].default_value = 6
    links.new(where.outputs["Object"], noise.inputs["Vector"])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = fibre
    bump.inputs["Distance"].default_value = 0.25
    links.new(noise.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], skin.inputs["Normal"])
    if sign is None:
        skin.inputs["Base Color"].default_value = (*colour, 1)
        return made
    print_ = nodes.new("ShaderNodeTexImage")
    print_.image = bpy.data.images.load(str(SIGNS / f"{sign}.png"))
    print_.extension = "CLIP"
    links.new(where.outputs["UV"], print_.inputs["Vector"])
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs["A"].default_value = (*colour, 1)
    links.new(print_.outputs["Alpha"], mix.inputs["Factor"])
    links.new(print_.outputs["Color"], mix.inputs["B"])
    links.new(mix.outputs["Result"], skin.inputs["Base Color"])
    if press:
        low = nodes.new("ShaderNodeBump")
        low.invert = True
        low.inputs["Strength"].default_value = 1.0
        low.inputs["Distance"].default_value = press
        links.new(print_.outputs["Alpha"], low.inputs["Height"])
        links.new(bump.outputs["Normal"], low.inputs["Normal"])
        links.new(low.outputs["Normal"], skin.inputs["Normal"])
    return made


def put(name, mesh, material):
    mesh.materials.append(material)
    made = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(made)
    return made


def sheet(left, top, wide, tall, near, material, curl=0.0, bend=0.0, thick=0.25):
    """A sheet of paper; `curl`: how far from its top right corner it rolls up, `bend`: how far its middle lifts."""
    across, down = (6, 8) if LOW else (132, 168)
    points, faces, uv = [], [], []
    slant = Vector((1.0, 0.0, 1.0)).normalized()
    round_ = 2.6
    begin = at(left + wide, top) - slant * curl
    for j in range(down + 1):
        for i in range(across + 1):
            u, v = i / across, j / down
            x, y = left + wide * u, top + tall * v
            p = at(x, y, near + bend * math.sin(math.pi * u) * (0.4 + 0.6 * v))
            uv.append((x / 64.0, 1.0 - y / 64.0))
            past = (Vector((p.x, 0, p.z)) - Vector((begin.x, 0, begin.z))).dot(slant)
            if curl and past > 0:
                turn = min(past / round_, math.radians(165))
                rest = past - turn * round_
                along = round_ * math.sin(turn) + rest * math.cos(turn)
                lift = round_ * (1 - math.cos(turn)) + rest * math.sin(turn)
                p = p + slant * (along - past) + Vector((0, -lift, 0))
            points.append(p)
    for j in range(down):
        for i in range(across):
            a = j * (across + 1) + i
            faces.append((a, a + across + 1, a + across + 2, a + 1))
    mesh = bpy.data.meshes.new("sheet")
    mesh.from_pydata(points, [], faces)
    layer = mesh.uv_layers.new()
    for loop in mesh.loops:
        layer.data[loop.index].uv = uv[loop.vertex_index]
    for face in mesh.polygons:
        face.use_smooth = True
    made = put("sheet", mesh, material)
    solid = made.modifiers.new("thick", "SOLIDIFY")
    solid.thickness = thick
    return made


def card(outline, near, thick, material, lean=0.0, foot=0.0):
    """A piece of card cut along `outline`, its edges rounded; it leans forward by `lean` degrees about the line `foot`."""
    line = bpy.data.curves.new("card", "CURVE")
    line.dimensions = "2D"
    line.fill_mode = "BOTH"
    line.extrude = thick / 2 - 0.28
    line.bevel_depth = 0.28
    line.bevel_resolution = 1 if LOW else 5
    spline = line.splines.new("POLY")
    spline.points.add(len(outline) - 1)
    for point, (x, y) in zip(spline.points, outline):
        point.co = (x - 32.0, foot - y, 0, 1)
    spline.use_cyclic_u = True
    made = bpy.data.objects.new("card", line)
    scene.collection.objects.link(made)
    bpy.context.view_layer.objects.active = made
    made.select_set(True)
    bpy.ops.object.convert(target="MESH")
    made = bpy.context.object
    made.select_set(False)
    layer = made.data.uv_layers.active or made.data.uv_layers.new()
    for loop in made.data.loops:
        p = made.data.vertices[loop.vertex_index].co
        layer.data[loop.index].uv = ((p.x + 32.0) / 64.0, 1.0 - (foot - p.y) / 64.0)
    made.data.materials.clear()
    made.data.materials.append(material)
    made.rotation_euler = (math.radians(90 + lean), 0, 0)
    made.location = (0, -near, 32.0 - foot)
    return made


def corner(x, y, r, start, steps=0):
    """A quarter of a circle about `x y`, from the angle `start`, clockwise as seen."""
    steps = steps or (4 if LOW else 10)
    return [(x + r * math.cos(math.radians(start + 90 * n / steps)), y + r * math.sin(math.radians(start + 90 * n / steps))) for n in range(steps + 1)]


def box(x, y, w, h, r):
    return corner(x + r, y + r, r, 180) + corner(x + w - r, y + r, r, 270) + corner(x + w - r, y + h - r, r, 0) + corner(x + r, y + h - r, r, 90)


def swing(a, b):
    """A soft step from `a` down to `b`, as the side of a tab."""
    steps = 5 if LOW else 14
    return [(a[0] + (b[0] - a[0]) * n / steps, a[1] + (b[1] - a[1]) * (0.5 - 0.5 * math.cos(math.pi * n / steps))) for n in range(steps + 1)]


def page(name):
    warm = name == "page-archive"
    paper = (0.80, 0.66, 0.40) if warm else (0.86, 0.87, 0.88)
    plain = stuff("plain", tuple(c * 0.94 for c in paper), 0.85, 0.25, 1.4)
    first = stuff("first", paper, 0.8, 0.3, 1.4, None if name == "page" else name, through=0.05)
    sheet(10.6, 5.4, 43.4, 55.2, 0.5, plain, bend=0.3)
    sheet(10.2, 4.7, 43.6, 55.4, 1.1, plain, bend=0.5)
    sheet(10.0, 4.0, 43.6, 55.6, 1.8, first, curl=9.5, bend=0.9)


def folder(name):
    deep = stuff("back", (0.045, 0.24, 0.50), 0.62, 0.35, 1.1)
    light = stuff("flap", (0.13, 0.46, 0.82), 0.55, 0.35, 1.1, None if name == "folder" or LOW else name, press=0.5)
    white = stuff("white", (0.86, 0.87, 0.88), 0.85, 0.25, 1.4)
    back = corner(6.5, 12.0, 4.0, 180) + swing((22.0, 8.0), (30.0, 13.0)) + corner(57.5, 17.0, 4.0, 270) + corner(57.5, 52.0, 4.0, 0) + corner(6.5, 52.0, 4.0, 90)
    card(back, 1.0, 1.4, deep)
    sheet(6.5, 14.6, 50.5, 38.0, 2.4, white, bend=0.3)
    sheet(7.6, 16.0, 49.5, 37.0, 3.1, white, bend=0.5)
    flap = card(box(2.5, 20.5, 59.0, 35.5, 4.4), 5.4, 1.5, light, lean=5.0, foot=56.0)
    # what is printed on the flap is shape in a mesh, which has no pictures
    if LOW and name == "folder-download":
        arrow(flap, 56.0, 0.8, stuff("arrow", (0.014, 0.14, 0.39), 0.55))


def arrow(flap, foot, over, material):
    """The arrow that drops into a tray (make.py), strokes of 3.2 lying `over` units before the flap's middle."""
    wide = 1.6
    points, faces = [], []
    for line in (((32, 27.5), (32, 40.5)), ((26, 35), (32, 41), (38, 35)), ((21, 42), (21, 47.5), (43, 47.5), (43, 42))):
        for a, b in zip(line, line[1:]):
            way = Vector((b[0] - a[0], b[1] - a[1])).normalized()
            side = Vector((-way.y, way.x))
            ring = []
            for end, turn in ((a, math.pi), (b, 0.0)):
                for n in range(5):
                    angle = turn - math.pi / 2 + math.pi * n / 4
                    at_ = Vector(end) + (way * math.cos(angle) + side * math.sin(angle)) * wide
                    ring.append(len(points))
                    points.append((at_.x - 32.0, foot - at_.y, over))
            faces.append(tuple(ring))
    made = put("arrow", bpy.data.meshes.new("arrow"), material)
    made.data.from_pydata(points, [], faces)
    made.data.materials.clear()
    made.data.materials.append(material)
    made.matrix_world = flap.matrix_world
    made.parent = flap
    made.matrix_world = flap.matrix_world


def lamp(where, size, power, colour=(1, 1, 1)):
    light = bpy.data.lights.new("lamp", "AREA")
    light.size, light.energy, light.color = size, power, colour
    made = bpy.data.objects.new("lamp", light)
    made.location = where
    made.rotation_euler = (-Vector(where)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(made)


def stage(wide):
    """The lamps and the camera, which sees `wide` units. No shadow falls on what is behind: that is the desk's to cast."""
    for one in list(bpy.data.objects):
        bpy.data.objects.remove(one)
    lamp((-24, -84, 84), 46, 96000)
    lamp((70, -90, 10), 50, 17000, (0.92, 0.96, 1.0))
    eye = bpy.data.cameras.new("eye")
    eye.type, eye.ortho_scale = "ORTHO", wide
    eye.clip_end = 1000
    seen = bpy.data.objects.new("eye", eye)
    seen.location = (0, -200, 0)
    seen.rotation_euler = (math.radians(90), 0, 0)
    scene.collection.objects.link(seen)
    scene.camera = seen


world = bpy.data.worlds.new("world")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.86, 0.92, 1.0, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.45
scene.world = world
scene.render.engine = "CYCLES"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = SIDE
scene.view_settings.view_transform = "Standard"
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
for name in ["folder", "folder-download"] + PAGES:
    if ONLY and name not in ONLY:
        continue
    stage(64.0)
    (page if name.startswith("page") else folder)(name)
    scene.render.filepath = str(OUT / f"{name}.png")
    bpy.ops.render.render(write_still=True)
    if not name.startswith("page"):
        LOW = True
        stage(64.0)
        folder(name)
        bpy.context.view_layer.update()
        meshes.write(OUT / f"{name}.mesh", [o for o in scene.collection.objects if o.type == "MESH"], Vector((0, 0, 0)), 64.0, math.radians(10))
        LOW = False
