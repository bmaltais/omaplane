"""One scene of `check scenes` as a picture, to judge the land before the desk can draw it.

    blender -b --factory-startup -P render.py -- SCENE.json OUT.png [DEGREES]

DEGREES: how high the eye is above the desk (40 as made; the desk itself looks almost straight down).

The model's y runs towards the person (south); Blender's runs north, so y changes sign here."""
import json
import math
import sys

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
scene_file, out = args[:2]
# degrees the eye is above the desk
elevation_degrees = float(args[2]) if len(args) > 2 else 40.0
with open(scene_file) as f:
    data = json.load(f)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def turned(p):
    return (p[0], -p[1], p[2])


def attribute_material():
    mat = bpy.data.materials.new("model")

    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes["Principled BSDF"]

    def attr(name, socket):
        n = nodes.new("ShaderNodeAttribute")
        n.attribute_name = name
        links.new(n.outputs[socket], bsdf.inputs[{"col": "Base Color", "rough": "Roughness", "glow": "Emission Strength"}[name]])
        return n

    col = attr("col", "Color")
    links.new(col.outputs["Color"], bsdf.inputs["Emission Color"])
    attr("rough", "Fac")
    attr("glow", "Fac")
    bsdf.inputs["Specular IOR Level"].default_value = 0.35
    return mat


MODEL = attribute_material()


def add_model(name, verts, indices):
    n = len(verts) // 10
    points = [turned(verts[i * 10:i * 10 + 3]) for i in range(n)]
    normals = [Vector(turned(verts[i * 10 + 3:i * 10 + 6])) for i in range(n)]
    faces = []
    for i in range(0, len(indices), 3):
        a, b, c = indices[i:i + 3]
        # the desk takes either way round; Blender wants them to go round the way the normals look
        face = (Vector(points[b]) - Vector(points[a])).cross(Vector(points[c]) - Vector(points[a]))
        faces.append((a, b, c) if face.dot(normals[a] + normals[b] + normals[c]) >= 0 else (a, c, b))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    colour, rough, glow = [], [], []
    for i in range(n):
        v = verts[i * 10:i * 10 + 10]
        colour += (v[6], v[7], v[8], 1.0)
        step = int(v[9] // 2.0)
        rough.append(v[9] - 2.0 * step)
        glow.append(step / 8.0)
    # each made and filled at once: making another moves them in memory
    mesh.attributes.new("col", "FLOAT_COLOR", "POINT").data.foreach_set("color", colour)
    mesh.attributes.new("rough", "FLOAT", "POINT").data.foreach_set("value", rough)
    mesh.attributes.new("glow", "FLOAT", "POINT").data.foreach_set("value", glow)
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.normals_split_custom_set_from_vertices(normals)
    mesh.materials.append(MODEL)
    ob = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(ob)
    return ob


add_model("model", data["vertices"], data["indices"])


def plain(name, colour, rough=0.9, emission=0.0):
    mat = bpy.data.materials.new(name)

    b = mat.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*colour, 1.0)
    b.inputs["Roughness"].default_value = rough
    if emission:
        b.inputs["Emission Color"].default_value = (*colour, 1.0)
        b.inputs["Emission Strength"].default_value = emission
    return mat


bx, by, bz, lr, lg, lb, strength, room, daylight, ball_radius = data["lamp"]
# the lamp stands at the ball; from there it shines on the middle of the land
lx, ly, lz = bx, by, bz - 0.2

# the desk under the model
bpy.ops.mesh.primitive_plane_add(size=12, location=(0, 0, -0.002))
bpy.context.object.data.materials.append(plain("desk", (0.16, 0.17, 0.19), 0.85))

# soft bodies: fog and clouds, thinning to nothing at their edges
soft = data["soft"]
for i in range(len(soft) // 10):
    x, y, z, rx, ry, rz, density, r, g, b = soft[i * 10:i * 10 + 10]
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, location=turned((x, y, z)))
    ob = bpy.context.object
    ob.scale = (rx, ry, rz)
    mat = bpy.data.materials.new(f"soft{i}")

    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    nodes.remove(nodes["Principled BSDF"])
    coord = nodes.new("ShaderNodeTexCoord")
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 2.2
    noise.inputs["Detail"].default_value = 3.0
    links.new(coord.outputs["Object"], noise.inputs["Vector"])
    length = nodes.new("ShaderNodeVectorMath")
    length.operation = "LENGTH"
    links.new(coord.outputs["Object"], length.inputs[0])
    wobble = nodes.new("ShaderNodeMath")
    wobble.operation = "MULTIPLY_ADD"
    links.new(noise.outputs["Fac"], wobble.inputs[0])
    wobble.inputs[1].default_value = 1.1
    links.new(length.outputs["Value"], wobble.inputs[2])
    edge = nodes.new("ShaderNodeMapRange")
    edge.interpolation_type = "SMOOTHSTEP"
    links.new(wobble.outputs[0], edge.inputs["Value"])
    edge.inputs["From Min"].default_value = 1.45
    edge.inputs["From Max"].default_value = 0.95
    edge.inputs["To Min"].default_value = 0.0
    edge.inputs["To Max"].default_value = density * 1.6 / (2.0 * rz + 0.5 * rx)
    vol = nodes.new("ShaderNodeVolumePrincipled")
    vol.inputs["Color"].default_value = (min(r * 1.1, 1), min(g * 1.1, 1), min(b * 1.1, 1), 1)
    links.new(edge.outputs["Result"], vol.inputs["Density"])
    vol.inputs["Emission Color"].default_value = (r, g, b, 1)
    glow = nodes.new("ShaderNodeMath")
    glow.operation = "MULTIPLY"
    links.new(edge.outputs["Result"], glow.inputs[0])
    glow.inputs[1].default_value = 0.06 + 0.22 * daylight
    links.new(glow.outputs[0], vol.inputs["Emission Strength"])
    links.new(vol.outputs["Volume"], nodes["Material Output"].inputs["Volume"])
    ob.data.materials.append(mat)

# drops and flakes
drops = data["drops"]
if drops:
    points, faces, colour = [], [], None
    for i in range(len(drops) // 11):
        x, y, z, fx, fy, fz, length, size, r, g, b = drops[i * 11:i * 11 + 11]
        colour = (r, g, b)
        p = Vector(turned((x, y, z)))
        along = Vector(turned((fx, fy, fz))).normalized() * max(length, size)
        side = along.orthogonal().normalized() * size * 0.5
        other = along.normalized().cross(side)
        k = len(points)
        points += [p - side, p + other, p + side, p - other, p + along]
        points += [p]
        faces += [(k, k + 1, k + 4), (k + 1, k + 2, k + 4), (k + 2, k + 3, k + 4), (k + 3, k, k + 4),
                  (k + 1, k, k + 5), (k + 2, k + 1, k + 5), (k + 3, k + 2, k + 5), (k, k + 3, k + 5)]
    mesh = bpy.data.meshes.new("drops")
    mesh.from_pydata(points, [], faces)
    ob = bpy.data.objects.new("drops", mesh)
    scene.collection.objects.link(ob)
    mesh.materials.append(plain("drop", colour, 0.3, 0.12 + 0.4 * daylight))

# the sun or the moon on its path
night = daylight < 0.5
bpy.ops.mesh.primitive_uv_sphere_add(radius=ball_radius, location=turned((bx, by, bz)), segments=32, ring_count=16)
ball = bpy.context.object
ball.data.materials.append(plain("ball", (0.6, 0.7, 0.95) if night else (1.0, 0.72, 0.32), 0.5, 2.0 if night else 3.0))
ball.visible_shadow = False

sun = bpy.data.lights.new("sun", "SUN")
sun.color = (lr, lg, lb)
sun.energy = 4.2 * strength
sun.angle = math.radians(3.0)
ob = bpy.data.objects.new("sun", sun)
ob.rotation_euler = Vector(turned((lx, ly, lz))).to_track_quat("Z", "Y").to_euler()
scene.collection.objects.link(ob)

# the room's own light, turned down at night
fill = bpy.data.lights.new("fill", "SUN")
fill.color = (0.75, 0.82, 1.0)
fill.energy = 0.55 * room
fill.angle = math.radians(60)
ob = bpy.data.objects.new("fill", fill)
ob.rotation_euler = (math.radians(35), math.radians(-30), 0)
scene.collection.objects.link(ob)

world = bpy.data.worlds.new("sky")
scene.world = world

bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.42, 0.52, 0.72, 1) if not night else (0.07, 0.10, 0.2, 1)
bg.inputs["Strength"].default_value = 0.85 * room if not night else 0.9

cam = bpy.data.cameras.new("cam")
cam.lens = 80
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
target = Vector((0, 0, 0.22))
elevation = math.radians(elevation_degrees)
# from high up the whole round must fit the height of the picture
away = 5.0 if elevation_degrees < 60 else 6.4
camera.location = target + Vector((0, -math.cos(elevation), math.sin(elevation))) * away
camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()

scene.render.engine = "CYCLES"
prefs = bpy.context.preferences.addons["cycles"].preferences
for kind in ("OPTIX", "CUDA"):
    try:
        prefs.compute_device_type = kind
        prefs.get_devices()
        if any(d.type == kind for d in prefs.devices):
            for d in prefs.devices:
                d.use = d.type == kind
            scene.cycles.device = "GPU"
            break
    except TypeError:
        pass
scene.cycles.samples = 48
scene.cycles.use_denoising = True
scene.cycles.volume_bounces = 2
scene.render.resolution_x = 1200
scene.render.resolution_y = 900
scene.view_settings.view_transform = "Standard"
scene.render.filepath = out
bpy.ops.render.render(write_still=True)
