"""Models and renders the Glass look's settings gear as PNG beside this file, and writes its mesh.

    blender -b --factory-startup -P looks/icons/glass/gear.py [-- OUT [SAMPLES]]

Made from nothing for omaplane, under the repository's licence: a gear turned from stainless steel, its face brushed
round, five openings between its spokes, a hub of darker steel with a bore. Seen a little from above and from the
side, as it would stand on the dock.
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
TEETH = 10
TILT, YAW = math.radians(14), math.radians(-13)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def metal(name, colour, rough, brushed=0.0, grain=0.0):
    """A metal; `brushed`: how far its highlights are drawn round the axis, `grain`: how deep its turned rings are."""
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    nodes, links = made.node_tree.nodes, made.node_tree.links
    skin = nodes["Principled BSDF"]
    skin.inputs["Base Color"].default_value = (*colour, 1)
    skin.inputs["Metallic"].default_value = 1.0
    skin.inputs["Roughness"].default_value = rough
    if brushed:
        skin.inputs["Anisotropic"].default_value = brushed
        way = nodes.new("ShaderNodeTangent")
        way.direction_type, way.axis = "RADIAL", "Z"
        links.new(way.outputs["Tangent"], skin.inputs["Tangent"])
    if grain:
        where = nodes.new("ShaderNodeTexCoord")
        rings = nodes.new("ShaderNodeTexWave")
        rings.wave_type, rings.rings_direction = "RINGS", "Z"
        rings.inputs["Scale"].default_value = 0.42
        rings.inputs["Distortion"].default_value = 0.6
        links.new(where.outputs["Object"], rings.inputs["Vector"])
        bump = nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = grain
        bump.inputs["Distance"].default_value = 0.2
        links.new(rings.outputs["Fac"], bump.inputs["Height"])
        links.new(bump.outputs["Normal"], skin.inputs["Normal"])
    return made


def arc(r, begin, end, steps):
    return [(r * math.cos(begin + (end - begin) * n / steps), r * math.sin(begin + (end - begin) * n / steps)) for n in range(steps + 1)]


def cut(outlines, back, front, bevel, material, low):
    """A plate between the depths `back` and `front` (towards the eye), cut along the first of `outlines` with the
    others as openings, every edge broken by `bevel`."""
    line = bpy.data.curves.new("plate", "CURVE")
    line.dimensions = "2D"
    line.fill_mode = "BOTH"
    line.extrude = (front - back) / 2 - bevel
    line.bevel_depth = bevel
    line.bevel_resolution = 0 if low else 3
    line.offset = -bevel
    for outline in outlines:
        spline = line.splines.new("POLY")
        spline.points.add(len(outline) - 1)
        for point, (x, y) in zip(spline.points, outline):
            point.co = (x, y, 0, 1)
        spline.use_cyclic_u = True
    made = bpy.data.objects.new("plate", line)
    scene.collection.objects.link(made)
    bpy.context.view_layer.objects.active = made
    made.select_set(True)
    bpy.ops.object.convert(target="MESH")
    made = bpy.context.object
    made.select_set(False)
    made.data.materials.clear()
    made.data.materials.append(material)
    for point in made.data.vertices:
        point.co.z += (front + back) / 2
    made.rotation_euler = (math.radians(90), 0, YAW)
    return made


def teeth(steps):
    """The outline of the toothed rim: flanks that narrow to the tip, a rounded root between."""
    out = []
    pitch = 2 * math.pi / TEETH
    for n in range(TEETH):
        mid = math.pi / 2 + n * pitch
        out += arc(29.4, mid - 0.17 * pitch, mid + 0.17 * pitch, steps)
        out += arc(23.6, mid + 0.34 * pitch, mid + 0.66 * pitch, steps)
    return out


def openings(steps):
    """Five openings between the spokes, their corners round."""
    out = []
    for n in range(5):
        mid = -math.pi / 2 + n * 2 * math.pi / 5
        far, near, r = 17.8, 11.4, 1.7
        half_far, half_near = math.radians(27), math.radians(20)
        points = arc(far, mid - half_far, mid + half_far, steps * 3) + arc(near, mid + half_near, mid - half_near, steps * 2)
        # soften the four corners by drawing each point towards its neighbours
        for _ in range(0 if steps < 3 else 3):
            points = [((a[0] + 2 * b[0] + c[0]) / 4, (a[1] + 2 * b[1] + c[1]) / 4)
                      for a, b, c in zip(points[-1:] + points[:-1], points, points[1:] + points[:1])]
        out.append(points[::-1])
    return out


def gear(low):
    steel = metal("steel", (0.50, 0.52, 0.56), 0.28, 0.75, 0.025)
    bright = metal("bright", (0.82, 0.83, 0.86), 0.18, 0.5)
    dark = metal("dark", (0.07, 0.10, 0.15), 0.26, 0.7)
    round_ = 20 if low else 120
    body = cut([teeth(1 if low else 6), *openings(1 if low else 6)], -6.0, 2.0, 1.1, steel, low)
    ring = cut([arc(22.0, 0, 2 * math.pi, round_)[:-1], arc(18.9, 0, 2 * math.pi, round_)[::-1][:-1]], 1.0, 3.5, 0.7, bright, low)
    hub = cut([arc(10.0, 0, 2 * math.pi, round_)[:-1], arc(4.3, 0, 2 * math.pi, 6 if low else 6)[::-1][:-1]], 0.0, 5.6, 0.9, dark, low)
    collar = cut([arc(6.8, 0, 2 * math.pi, round_)[:-1], arc(4.3, 0, 2 * math.pi, 6)[::-1][:-1]], 4.0, 6.6, 0.5, bright, low)
    return [body, ring, hub, collar]


def lamp(where, size, power, colour=(1, 1, 1)):
    light = bpy.data.lights.new("lamp", "AREA")
    light.size, light.energy, light.color = size, power, colour
    made = bpy.data.objects.new("lamp", light)
    made.location = where
    made.rotation_euler = (-Vector(where)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(made)


lamp((-50, -60, 60), 30, 60000)
lamp((70, -40, -5), 24, 22000, (0.86, 0.92, 1.0))
lamp((10, -30, 75), 60, 20000)
lamp((-60, -10, -40), 30, 9000, (1.0, 0.94, 0.86))
# what the steel mirrors: a bright sky, a darker floor, a band of light along the horizon
world = bpy.data.worlds.new("world")
world.use_nodes = True
nodes, links = world.node_tree.nodes, world.node_tree.links
where = nodes.new("ShaderNodeTexCoord")
apart = nodes.new("ShaderNodeSeparateXYZ")
links.new(where.outputs["Generated"], apart.inputs[0])
half = nodes.new("ShaderNodeMapRange")
half.inputs["From Min"].default_value, half.inputs["From Max"].default_value = -1.0, 1.0
links.new(apart.outputs["Z"], half.inputs["Value"])
ramp = nodes.new("ShaderNodeValToRGB")
stops = ramp.color_ramp.elements
stops[0].position, stops[0].color = 0.0, (0.10, 0.09, 0.09, 1)
stops[1].position, stops[1].color = 1.0, (0.62, 0.70, 0.82, 1)
for at, colour in ((0.40, (0.16, 0.16, 0.18, 1)), (0.52, (1.0, 1.0, 1.0, 1)), (0.66, (0.30, 0.33, 0.38, 1)), (0.82, (0.95, 0.97, 1.0, 1))):
    stops.new(at).color = colour
links.new(half.outputs["Result"], ramp.inputs["Fac"])
links.new(ramp.outputs["Color"], nodes["Background"].inputs[0])
nodes["Background"].inputs[1].default_value = 0.95
scene.world = world

eye = bpy.data.cameras.new("eye")
eye.type, eye.ortho_scale = "ORTHO", 62.0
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

whole = gear(False)
scene.render.filepath = str(OUT / "settings.png")
bpy.ops.render.render(write_still=True)
for one in whole:
    bpy.data.objects.remove(one)
whole = gear(True)
bpy.context.view_layer.update()
meshes.write(OUT / "settings.mesh", whole, Vector((0, 0, 0)), 62.0, TILT)
