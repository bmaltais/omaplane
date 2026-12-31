"""Writes a model's shape as a mesh the desk throws its shade from (engine/src/figure.blood reads it): data alone.

The file, little-endian: `OMSH`, u32 1, u32 the number of triangles, then three corners a triangle, 8 bytes each:
i16 x y z s (of 32767; x y z are two sides of the icon). x is right and y down from the middle of the picture, as
its camera sees it, so that the shape lies under the picture; z is how far the thing stands off what its back
rests on, as it stands upright (the camera's lean is left out). s is how solid it is.
"""
import math
import struct

import bpy
from mathutils import Vector


def write(path, objects, centre, wide, tilt):
    """`objects` as a camera `tilt` radians above them sees them, the picture `wide` units about `centre`."""
    up = Vector((0.0, math.sin(tilt), math.cos(tilt)))
    seen = bpy.context.evaluated_depsgraph_get()
    seen.update()
    corners = []
    for one in objects:
        solid = one.evaluated_get(seen)
        mesh = solid.to_mesh()
        world = one.matrix_world
        mesh.calc_loop_triangles()
        for tri in mesh.loop_triangles:
            node = mesh.materials[tri.material_index].node_tree.nodes["Principled BSDF"]
            solidity = node.inputs["Alpha"].default_value
            for index in tri.vertices:
                point = (world @ mesh.vertices[index].co - centre) / wide
                corners.append((point.x, -point.dot(up), -point.y, solidity))
        solid.to_mesh_clear()
    back = min(c[2] for c in corners)
    out = bytearray(struct.pack("<4sII", b"OMSH", 1, len(corners) // 3))
    for x, y, z, solidity in corners:
        out += struct.pack("<4h", *(round(c / 2 * 32767) for c in (x, y, z - back)), round(solidity * 32767))
    path.write_bytes(bytes(out))
    print(f"{path.name}: {len(corners) // 3} triangles, {len(out)} bytes")
