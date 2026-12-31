"""What the models of single icons (gear.py, plane.py, faders.py) share: a scene on the card, a plate cut along an
outline, a lamp, and the camera that renders the picture and says how the mesh is seen."""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import card
import mesh as meshes

SIDE = 256


def begin(world):
    """An empty scene under a plain sky of `world` = (colour, strength); what the command line says: OUT, SAMPLES."""
    given = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    sky = bpy.data.worlds.new("world")
    sky.use_nodes = True
    sky.node_tree.nodes["Background"].inputs[0].default_value = (*world[0], 1)
    sky.node_tree.nodes["Background"].inputs[1].default_value = world[1]
    scene.world = sky
    scene.render.engine = "CYCLES"
    scene.cycles.samples = int(given[1]) if len(given) > 1 else 192
    scene.cycles.use_denoising = True
    card.use(scene)
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = SIDE
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.compression = 100
    return Path(given[0]) if given else Path(__file__).resolve().parent


def linear(colour):
    """The light's own numbers for the screen's colour `#rrggbb`."""
    parts = [int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in parts)


def arc(x, y, r, begin_, end, steps):
    """An arc about `x y` (y up) from the angle `begin_` to `end`, in radians."""
    return [(x + r * math.cos(begin_ + (end - begin_) * n / steps), y + r * math.sin(begin_ + (end - begin_) * n / steps)) for n in range(steps + 1)]


def rrect(left, bottom, wide, tall, r, steps):
    q = math.pi / 2
    return (arc(left + wide - r, bottom + tall - r, r, 0, q, steps) + arc(left + r, bottom + tall - r, r, q, 2 * q, steps)
            + arc(left + r, bottom + r, r, 2 * q, 3 * q, steps) + arc(left + wide - r, bottom + r, r, 3 * q, 4 * q, steps))


def cut(outlines, back, front, bevel, material, segments, yaw=0.0):
    """A plate between the depths `back` and `front` (towards the eye), cut along the first of `outlines` (x, y up,
    from the picture's middle) with the others as openings, every edge broken by `bevel` in `segments` steps."""
    line = bpy.data.curves.new("plate", "CURVE")
    line.dimensions, line.fill_mode = "2D", "BOTH"
    line.extrude = max(0.0, (front - back) / 2 - bevel)
    line.bevel_depth, line.offset = bevel, -bevel
    line.bevel_resolution = segments
    for outline in outlines:
        spline = line.splines.new("POLY")
        spline.points.add(len(outline) - 1)
        for point, (x, y) in zip(spline.points, outline):
            point.co = (x, y, 0, 1)
        spline.use_cyclic_u = True
    made = bpy.data.objects.new("plate", line)
    bpy.context.scene.collection.objects.link(made)
    bpy.context.view_layer.objects.active = made
    made.select_set(True)
    bpy.ops.object.convert(target="MESH")
    made = bpy.context.object
    made.select_set(False)
    made.data.materials.clear()
    made.data.materials.append(material)
    for point in made.data.vertices:
        point.co.z += (front + back) / 2
    made.rotation_euler = (math.radians(90), 0, yaw)
    return made


def lamp(where, size, power, colour=(1, 1, 1)):
    light = bpy.data.lights.new("lamp", "AREA")
    light.size, light.energy, light.color = size, power, colour
    made = bpy.data.objects.new("lamp", light)
    made.location = where
    made.rotation_euler = (-Vector(where)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(made)


def shoot(out, name, model, wide, tilt):
    """The camera `tilt` radians above, `wide` units across: renders `model(False)` as `name.png`, then writes
    `model(True)`, made with few triangles, as `name.mesh`."""
    scene = bpy.context.scene
    eye = bpy.data.cameras.new("eye")
    eye.type, eye.ortho_scale = "ORTHO", wide
    eye.clip_end = 1000
    seen = bpy.data.objects.new("eye", eye)
    seen.location = (0, -200 * math.cos(tilt), 200 * math.sin(tilt))
    seen.rotation_euler = (math.radians(90) - tilt, 0, 0)
    scene.collection.objects.link(seen)
    scene.camera = seen
    whole = model(False)
    scene.render.filepath = str(out / f"{name}.png")
    bpy.ops.render.render(write_still=True)
    for one in whole:
        bpy.data.objects.remove(one)
    whole = model(True)
    bpy.context.view_layer.update()
    meshes.write(out / f"{name}.mesh", whole, Vector((0, 0, 0)), wide, tilt)
