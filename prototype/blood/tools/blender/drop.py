"""By hand, not a check: a window of a scene file dropped level as a rigid body onto the rest of it, and the angle
it comes to rest at beside the desk's.

    blender -b --factory-startup --python tools/blender/drop.py -- SCENE.json [slab.1]
"""
import json
import math
import sys

import bpy
from mathutils import Vector

# px to Blender's metres: its solver is made for bodies of about a metre
SCALE = 0.01
THICK = 10.0


def body(obj, kind, shape):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.rigidbody.object_add(type=kind)
    obj.select_set(False)
    b = obj.rigid_body
    b.collision_shape, b.friction, b.restitution = shape, 0.9, 0.0
    b.use_margin, b.collision_margin = True, 0.002


def main():
    path, name = (sys.argv[sys.argv.index("--") + 1:] + ["slab.1"])[:2]
    with open(path) as f:
        frame = json.load(f)["frames"][0]
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    scene = bpy.context.scene
    bpy.ops.rigidbody.world_add()
    world = scene.rigidbody_world
    world.substeps_per_frame, world.solver_iterations = 40, 40
    top, ours = 0.0, None
    for o in frame["objects"]:
        if o["name"] == name:
            ours = o
            continue
        # the plane's y grows towards the viewer
        v = [(o["v"][i] * SCALE, -o["v"][i + 1] * SCALE, o["v"][i + 2] * SCALE) for i in range(0, len(o["v"]), 3)]
        t = [tuple(o["t"][i:i + 3]) for i in range(0, len(o["t"]), 3)]
        mesh = bpy.data.meshes.new(o["name"])
        mesh.from_pydata(v, [], t)
        obj = bpy.data.objects.new(o["name"], mesh)
        scene.collection.objects.link(obj)
        body(obj, "PASSIVE", "MESH")
        if o["name"] != "canvas":
            top = max(top, max(p[2] for p in v))
    x, y, w, h = ours["rect"]
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    window = bpy.context.active_object
    window.scale = (w * SCALE, h * SCALE, THICK * SCALE)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    window.location = ((x + w / 2) * SCALE, -(y + h / 2) * SCALE, top + 0.3)
    body(window, "ACTIVE", "BOX")
    window.rigid_body.linear_damping = window.rigid_body.angular_damping = 0.5
    scene.frame_end = world.point_cache.frame_end = 400
    for k in range(1, 401):
        scene.frame_set(k)
    m = window.matrix_world
    deep = (m.to_3x3() @ Vector((0, 1, 0))).normalized()
    wide = (m.to_3x3() @ Vector((1, 0, 0))).normalized()
    at = m.translation / SCALE
    print(f"DROP {path}: tip {math.degrees(math.asin(deep.z)):.1f} deg (desk {math.degrees(ours['tip']):.1f}), "
          f"roll {math.degrees(math.asin(wide.z)):.1f}, middle moved {at.x - x - w / 2:.0f},{-at.y - y - h / 2:.0f} px")


main()
