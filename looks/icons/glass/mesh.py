"""Writes a model as a mesh the desk draws itself (engine/src/figure.blood reads it): data alone, no program.

The file, little-endian: `OMSH`, u32 1, u32 the number of triangles, then three corners a triangle, 16 bytes each:
i16 x y z 0 (of 32767, which is two sides of the icon), i8 nx ny nz 0 (of 127), u8 r g b a (sRGB; alpha below 255:
see-through). x is right, y down and z towards the viewer, from the middle of the picture; the lowest point lies at
z = 0, where it rests. The solid triangles come first, then the see-through ones from the back to the front.
"""
import math
import struct

import bpy
from mathutils import Vector


def srgb(c):
    return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def write(path, objects, centre, wide, tilt):
    """`objects` as a camera `tilt` radians above them sees them, the picture `wide` units about `centre`."""
    up = Vector((0.0, math.sin(tilt), math.cos(tilt)))
    near = Vector((0.0, -math.cos(tilt), math.sin(tilt)))

    def turned(v):
        return (v.x, -v.dot(up), v.dot(near))

    seen = bpy.context.evaluated_depsgraph_get()
    seen.update()
    triangles = []
    for one in objects:
        solid = one.evaluated_get(seen)
        mesh = solid.to_mesh()
        world = one.matrix_world
        round_ = world.to_3x3()
        mesh.calc_loop_triangles()
        for tri in mesh.loop_triangles:
            node = mesh.materials[tri.material_index].node_tree.nodes["Principled BSDF"]
            colour = node.inputs["Base Color"].default_value
            rgba = [round(255 * min(1.0, srgb(colour[i]))) for i in range(3)] + [round(255 * node.inputs["Alpha"].default_value)]
            corners = []
            for k in range(3):
                point = turned((world @ mesh.vertices[tri.vertices[k]].co - centre) / wide)
                normal = turned((round_ @ Vector(tri.split_normals[k])).normalized())
                corners.append((point, normal))
            triangles.append((corners, rgba))
        solid.to_mesh_clear()
    low = min(p[2] for corners, _ in triangles for p, _ in corners)
    triangles.sort(key=lambda t: (t[1][3] < 255, sum(p[2] for p, _ in t[0]) if t[1][3] < 255 else 0))
    out = bytearray(struct.pack("<4sII", b"OMSH", 1, len(triangles)))
    for corners, rgba in triangles:
        for point, normal in corners:
            at = (point[0], point[1], point[2] - low)
            out += struct.pack("<4h4b4B", *(round(c / 2 * 32767) for c in at), 0, *(round(c * 127) for c in normal), 0, *rgba)
    path.write_bytes(bytes(out))
    print(f"{path.name}: {len(triangles)} triangles, {len(out)} bytes")
