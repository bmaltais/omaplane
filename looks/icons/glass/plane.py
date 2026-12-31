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

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import studio
from studio import linear

TILT = math.radians(12)

OUT = studio.begin(((0.86, 0.91, 1.0), 0.45))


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
    outline = studio.rrect(4.0 - 32.0, 32.0 - 59.5, 56.0, 56.0, 14.0, 3 if low else 16)
    return studio.cut([outline], -3.5, 3.5, 2.2, stuff("pearl", "#e9ecf2", 0.38, coat=0.3), 1 if low else 8)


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
    bpy.context.scene.collection.objects.link(made)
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


studio.lamp((-46, -70, 66), 18, 96000)
studio.lamp((70, -80, 0), 60, 16000, (0.90, 0.95, 1.0))
studio.shoot(OUT, "omaplane", lambda low: [tile(low), *plane(low)], 61.0, TILT)
