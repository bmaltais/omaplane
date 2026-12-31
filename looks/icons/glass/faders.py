"""Models and renders the Glass look's console icon as PNG beside this file, and writes its mesh.

    blender -b --factory-startup -P looks/icons/glass/faders.py [-- OUT [SAMPLES]]

Made from nothing for omaplane, under the repository's licence: a mixing desk in small, a thick panel of graphite
with three slots and in each a knob of turned aluminium, at its own place.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import studio
from studio import cut, linear, rrect

import bpy

TILT = math.radians(12)
# each fader's place across the panel, its knob's height on it, and the colour of its mark
FADERS = ((-15.0, -7.0, "#ff8a2a"), (0.0, 10.0, "#2f9bff"), (15.0, -1.0, "#3fd07a"))

OUT = studio.begin(((0.86, 0.91, 1.0), 0.6))


def stuff(name, colour, rough, metal=0.0, glow=0.0):
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    skin = made.node_tree.nodes["Principled BSDF"]
    skin.inputs["Base Color"].default_value = (*linear(colour), 1)
    skin.inputs["Roughness"].default_value = rough
    skin.inputs["Metallic"].default_value = metal
    skin.inputs["Emission Color"].default_value = (*linear(colour), 1)
    skin.inputs["Emission Strength"].default_value = glow
    return made


def faders(low):
    steps, soft = (2, 0) if low else (14, 6)
    panel = stuff("graphite", "#3b414c", 0.42, 0.55)
    slot = stuff("slot", "#05070a", 0.6)
    mark = stuff("mark", "#aab2c0", 0.4)
    knob = stuff("aluminium", "#e4e7ec", 0.24, 0.9)
    made = [cut([rrect(-28, -28, 56, 56, 13, steps)], -4.0, 3.0, 2.0, panel, 0 if low else 6)]
    for x, at, colour in FADERS:
        if not low:
            made.append(cut([rrect(x - 2.0, -20, 4.0, 40, 1.9, steps)], 2.6, 3.4, 0.3, slot, 2))
            # the fader's scale
            for y in range(-18, 20, 6):
                made.append(cut([rrect(x + 3.6, y - 0.45, 2.6, 0.9, 0.4, 3)], 2.6, 3.3, 0.2, mark, 1))
        made.append(cut([rrect(x - 6.8, at - 6.0, 13.6, 12.0, 3.4, steps)], 4.0, 11.0, 1.8, knob, soft))
        made.append(cut([rrect(x - 5.2, at - 1.7, 10.4, 3.4, 1.5, steps)], 10.4, 11.5, 0.3, stuff("line", colour, 0.3, glow=0.35), 1 if low else 3))
    return made


studio.lamp((-46, -60, 70), 22, 80000)
studio.lamp((70, -60, -10), 40, 18000, (0.88, 0.93, 1.0))
studio.lamp((0, -20, 80), 60, 14000)
studio.shoot(OUT, "console", faders, 61.0, TILT)
