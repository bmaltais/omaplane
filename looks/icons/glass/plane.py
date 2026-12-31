"""Models and renders omaplane's own icon for the Glass look as PNG beside this file, and writes its mesh.

    blender -b --factory-startup -P looks/icons/glass/plane.py [-- OUT [SAMPLES]]

The design of omaplane's icon (desk/tools/package/omaplane.svg) as things: a thick pearl tile, and over it a plane
folded from orange paper, its creases sharp, casting its shadow on the tile. omaplane's own, under the repository's
licence.
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent.parent)]
sys.dont_write_bytecode = True
import card
import mesh as meshes

given = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = Path(given[0]) if given else Path(__file__).resolve().parent
SAMPLES = int(given[1]) if len(given) > 1 else 192
SIDE = 256
TILT = math.radians(12)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def linear(colour):
    """The light's own numbers for the screen's colour `#rrggbb`."""
    parts = [int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in parts)


def stuff(name, colour, rough, fibre=0.0, grain=2.4, coat=0.0):
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    nodes, links = made.node_tree.nodes, made.node_tree.links
    skin = nodes["Principled BSDF"]
    skin.inputs["Base Color"].default_value = (*linear(colour), 1)
    skin.inputs["Roughness"].default_value = rough
    skin.inputs["Specular IOR Level"].default_value = 0.25
    skin.inputs["Coat Weight"].default_value = coat
    if fibre:
        where = nodes.new("ShaderNodeTexCoord")
        noise = nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = grain
        noise.inputs["Detail"].default_value = 5
        links.new(where.outputs["Object"], noise.inputs["Vector"])
        bump = nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = fibre
        bump.inputs["Distance"].default_value = 0.3
        links.new(noise.outputs["Fac"], bump.inputs["Height"])
        links.new(bump.outputs["Normal"], skin.inputs["Normal"])
    return made


def at(x, y, near):
    """A point of the icon's own drawing (128 units square) `near` units (of 64) before the ground behind."""
    return Vector((x / 2 - 32.0, -near, 32.0 - y / 2))


def tile(low):
    """The rounded square of 112 by 112 of the drawing, thick, its edges rounded."""
    steps = 3 if low else 16
    x, y, w, r = 8.0, 7.0, 112.0, 28.0
    outline = []
    for cx, cy, start in ((x + r, y + r, 180), (x + w - r, y + r, 270), (x + w - r, y + w - r, 0), (x + r, y + w - r, 90)):
        outline += [(cx + r * math.cos(math.radians(start + 90 * n / steps)), cy + r * math.sin(math.radians(start + 90 * n / steps))) for n in range(steps + 1)]
    line = bpy.data.curves.new("tile", "CURVE")
    line.dimensions, line.fill_mode = "2D", "BOTH"
    bevel = 2.2
    line.extrude, line.bevel_depth, line.offset = 3.5 - bevel, bevel, -bevel
    line.bevel_resolution = 1 if low else 8
    spline = line.splines.new("POLY")
    spline.points.add(len(outline) - 1)
    for point, (px, py) in zip(spline.points, outline):
        point.co = (px / 2 - 32.0, 32.0 - py / 2, 0, 1)
    spline.use_cyclic_u = True
    made = bpy.data.objects.new("tile", line)
    scene.collection.objects.link(made)
    bpy.context.view_layer.objects.active = made
    made.select_set(True)
    bpy.ops.object.convert(target="MESH")
    made = bpy.context.object
    made.select_set(False)
    made.data.materials.clear()
    made.data.materials.append(stuff("pearl", "#e9ecf2", 0.38, coat=0.3))
    made.rotation_euler = (math.radians(90), 0, 0)
    made.location = (0, -3.5, 0)
    return made


def wing(name, corners, material, low):
    """A three-cornered leaf of paper, its two faces flat so that the creases stay sharp."""
    steps = 1 if low else 40
    a, b, c = corners
    points, index, faces = [], {}, []
    for i in range(steps + 1):
        for j in range(steps + 1 - i):
            u, v = i / steps, j / steps
            index[i, j] = len(points)
            # a little belly between the creases, as paper has
            belly = 0.0 if low else 9.0 * u * v * (1 - u - v)
            points.append(a + (b - a) * u + (c - a) * v + Vector((0, -belly, 0)))
    for i in range(steps):
        for j in range(steps - i):
            faces.append((index[i, j], index[i + 1, j], index[i, j + 1]))
            if i + j < steps - 1:
                faces.append((index[i + 1, j], index[i + 1, j + 1], index[i, j + 1]))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    for face in mesh.polygons:
        face.use_smooth = True
    mesh.materials.append(material)
    made = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(made)
    solid = made.modifiers.new("thick", "SOLIDIFY")
    solid.thickness, solid.offset = 0.45, 0
    return made


def plane(low):
    """The drawing's four corners, each as far before the tile as the fold lifts it."""
    tail = at(23.0, 55.0, 24.0)
    nose = at(105.0, 24.0, 19.0)
    fold = at(61.0, 69.0, 11.0)
    foot = at(83.0, 97.0, 22.0)
    light = stuff("wing", "#fb7a2c", 0.62, 0.55)
    deep = stuff("keel", "#d24a0e", 0.66, 0.55)
    under = stuff("under", "#ffb27c", 0.7, 0.55)
    crease = at(50.0, 76.0, 9.0)
    return [wing("wing", (tail, nose, fold), light, low), wing("keel", (fold, nose, foot), deep, low),
            wing("fin", (crease, nose, fold), under, low)]


def lamp(where, size, power, colour=(1, 1, 1)):
    light = bpy.data.lights.new("lamp", "AREA")
    light.size, light.energy, light.color = size, power, colour
    made = bpy.data.objects.new("lamp", light)
    made.location = where
    made.rotation_euler = (-Vector(where)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(made)


lamp((-46, -70, 66), 18, 96000)
lamp((70, -80, 0), 60, 16000, (0.90, 0.95, 1.0))
world = bpy.data.worlds.new("world")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.86, 0.91, 1.0, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.45
scene.world = world

eye = bpy.data.cameras.new("eye")
eye.type, eye.ortho_scale = "ORTHO", 61.0
eye.clip_end = 1000
seen = bpy.data.objects.new("eye", eye)
seen.location = (0, -200 * math.cos(TILT), 200 * math.sin(TILT))
seen.rotation_euler = (math.radians(90) - TILT, 0, 0)
scene.collection.objects.link(seen)
scene.camera = seen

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

whole = [tile(False), *plane(False)]
scene.render.filepath = str(OUT / "omaplane.png")
bpy.ops.render.render(write_still=True)
for one in whole:
    bpy.data.objects.remove(one)
whole = [tile(True), *plane(True)]
bpy.context.view_layer.update()
meshes.write(OUT / "omaplane.mesh", whole, Vector((0, 0, 0)), 61.0, TILT)
