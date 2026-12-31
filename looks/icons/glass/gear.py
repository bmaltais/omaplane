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

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import studio
from studio import cut

TEETH = 10
TILT, YAW = math.radians(14), math.radians(-13)

OUT = studio.begin(((1, 1, 1), 1.0))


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
    return studio.arc(0, 0, r, begin, end, steps)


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
    round_, soft = (20, 0) if low else (120, 3)
    whole = lambda r: arc(r, 0, 2 * math.pi, round_)[:-1]
    bore = arc(4.3, 0, 2 * math.pi, 6)[::-1][:-1]
    body = cut([teeth(1 if low else 6), *openings(1 if low else 6)], -6.0, 2.0, 1.1, steel, soft, YAW)
    ring = cut([whole(22.0), whole(18.9)[::-1]], 1.0, 3.5, 0.7, bright, soft, YAW)
    hub = cut([whole(10.0), bore], 0.0, 5.6, 0.9, dark, soft, YAW)
    collar = cut([whole(6.8), bore], 4.0, 6.6, 0.5, bright, soft, YAW)
    return [body, ring, hub, collar]


studio.lamp((-50, -60, 60), 30, 60000)
studio.lamp((70, -40, -5), 24, 22000, (0.86, 0.92, 1.0))
studio.lamp((10, -30, 75), 60, 20000)
studio.lamp((-60, -10, -40), 30, 9000, (1.0, 0.94, 0.86))
# what the steel mirrors: a bright sky, a darker floor, a band of light along the horizon
world = bpy.context.scene.world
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

studio.shoot(OUT, "settings", gear, 62.0, TILT)
