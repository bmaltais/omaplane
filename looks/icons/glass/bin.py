"""Models and renders the Glass look's bin, empty and full, as PNG beside this file.

    blender -b --factory-startup -P looks/icons/glass/bin.py [-- OUT [SAMPLES]]

Made from nothing for omaplane, under the repository's licence: a pail of thin frosted plastic with fine ribs and
a rolled lip, seen a little from above, and crumpled paper in it. Seen from the front as a dock shows it.
"""
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Vector, noise

given = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = Path(given[0]) if given else Path(__file__).resolve().parent
SAMPLES = int(given[1]) if len(given) > 1 else 256
SIDE = 256
TALL, FOOT, MOUTH = 2.3, 0.80, 1.06
AROUND, RIBS = 360, 60

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def stuff(name, colour, rough, through=0.0, alpha=1.0):
    """A plain material; `through`: how much light passes, `alpha`: how solid it is."""
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    node = made.node_tree.nodes["Principled BSDF"]
    node.inputs["Base Color"].default_value = (*colour, 1)
    node.inputs["Roughness"].default_value = rough
    node.inputs["Transmission Weight"].default_value = through
    node.inputs["IOR"].default_value = 1.2
    node.inputs["Alpha"].default_value = alpha
    return made


def shape(name, points, faces, material, smooth=True):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    for face in mesh.polygons:
        face.use_smooth = smooth
    mesh.materials.append(material)
    made = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(made)
    return made


def turned(name, line, material, ribs=0.0):
    """The profile `line` of (radius, height) turned round the upright axis; `ribs`: how deep they are."""
    points, faces = [], []
    for radius, height in line:
        # no ribs at the foot and under the lip
        near = min(1.0, max(0.0, (height - 0.16) / 0.1), max(0.0, (TALL - 0.22 - height) / 0.1))
        for k in range(AROUND):
            turn = 2 * math.pi * k / AROUND
            r = radius + ribs * near * math.cos(RIBS * turn)
            points.append((r * math.cos(turn), r * math.sin(turn), height))
    for row in range(len(line) - 1):
        for k in range(AROUND):
            n = (k + 1) % AROUND
            faces.append((row * AROUND + k, row * AROUND + n, (row + 1) * AROUND + n, (row + 1) * AROUND + k))
    return shape(name, points, faces, material)


def ball(where, size, seed, material):
    """A crumpled sheet: a ball whose skin is folded sharply."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=1, location=where)
    made = bpy.context.object
    shift = Vector((seed * 7.3, seed * 3.1, seed * 5.7))
    for point in made.data.vertices:
        way = point.co.normalized()
        # flat faces meeting at sharp edges, as a sheet pressed in the hand has
        cells = noise.voronoi(way * 1.5 + shift)[0]
        point.co = way * size * (0.80 + 0.42 * (cells[1] - cells[0]) + 0.10 * noise.noise(way * 4.0 + shift))
    made.data.materials.append(material)
    return made


frost = stuff("frost", (0.86, 0.91, 0.96), 0.30, 0.5, 0.55)
lip = stuff("lip", (0.93, 0.95, 0.98), 0.22)
foot = stuff("foot", (0.80, 0.85, 0.91), 0.4, 0.2, 0.92)
paper = stuff("paper", (0.80, 0.80, 0.79), 0.9)

steps = 40
wall = [(FOOT + (MOUTH - FOOT) * n / steps, TALL * n / steps) for n in range(steps + 1)]
turned("wall", wall, frost, 0.016)
turned("foot", [(0.0, 0.03), (FOOT - 0.06, 0.03), (FOOT, 0.05), (FOOT + 0.01, 0.1)], foot)
roll = [(MOUTH + 0.045 * math.cos(a), TALL + 0.05 * math.sin(a)) for a in [2 * math.pi * n / 24 for n in range(25)]]
turned("lip", roll, lip)

random.seed(4)
rubbish = []
for layer, (height, ring, count) in enumerate([(0.50, 0.30, 4), (1.06, 0.36, 4), (1.62, 0.41, 4), (2.08, 0.43, 4), (2.30, 0.05, 1)]):
    for n in range(count):
        turn = 2 * math.pi * (n + 0.5 * layer) / count + random.uniform(-0.2, 0.2)
        at = (ring * math.cos(turn), ring * math.sin(turn), height + random.uniform(-0.05, 0.08))
        rubbish.append(ball(at, random.uniform(0.43, 0.49), len(rubbish) + 1, paper))


def lamp(name, where, size, power, aim=(0, 0, 1.2)):
    light = bpy.data.lights.new(name, "AREA")
    light.size, light.energy = size, power
    made = bpy.data.objects.new(name, light)
    made.location = where
    made.rotation_euler = (Vector(aim) - Vector(where)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(made)


lamp("above", (-1.5, -3.0, 6.0), 2.2, 230)
lamp("left", (-5.0, -2.5, 2.0), 2.0, 60)
lamp("right", (5.0, -1.0, 2.5), 1.5, 50)
world = bpy.data.worlds.new("world")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.80, 0.87, 0.95, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.42
scene.world = world

eye = bpy.data.cameras.new("eye")
eye.type, eye.ortho_scale = "ORTHO", 3.02
seen = bpy.data.objects.new("eye", eye)
tilt = math.radians(20)
seen.location = (0, -10 * math.cos(tilt), 1.27 + 10 * math.sin(tilt))
seen.rotation_euler = (math.radians(90) - tilt, 0, 0)
scene.collection.objects.link(seen)
scene.camera = seen

scene.render.engine = "CYCLES"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.cycles.transparent_max_bounces = 24
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = SIDE
scene.view_settings.view_transform = "Standard"
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
for name, full in (("bin-empty", False), ("bin-full", True)):
    for one in rubbish:
        one.hide_render = not full
    scene.render.filepath = str(OUT / f"{name}.png")
    bpy.ops.render.render(write_still=True)
