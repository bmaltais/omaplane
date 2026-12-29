"""A scene file in Cycles: the same solids, camera, sun, fill, sky and lamps as the desk's shaders have them,
calibrated so that a level face in plain light shows its own colour (common.wgsl: `lit`)."""
import math

import bpy
import geometry
import numpy as np
from mathutils import Matrix, Vector

W, H = 960, 540
# px of the plane to Blender's unit
S = 0.01
# lamp.wgsl
LAMP_SIZE = 44.0
# sun.blood: a thing's shadow keeps its shape (chosen), so it is drawn with a smaller sun here as well
THING_SOFT = 0.22


def linear(c):
    c = np.asarray(c, float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def at(p):
    return Vector((p[0] * S, -p[1] * S, p[2] * S))


def way(d):
    return Vector((d[0], -d[1], d[2])).normalized()


class Look:
    """The numbers of the card's uniform block (palette.blood: `globals`), by vector."""

    def __init__(self, g):
        v = np.array(g, float).reshape(-1, 4)
        self.night = v[0][2] > 0.5
        self.sun, self.penumbra = v[2][:3], v[2][3]
        self.sun_e, self.fill, self.fill_e = v[3][:3], v[4][:3], v[5][:3]
        self.sky = v[6][:3]
        self.ambient = v[8][0]
        self.palette = v[18:, :3]


def reset(device="OPTIX"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = device
    prefs.get_devices()
    for d in prefs.devices:
        d.use = d.type == device
    sc.cycles.device = "GPU"
    sc.render.resolution_x, sc.render.resolution_y = W, H
    sc.render.use_persistent_data = False
    sc.render.dither_intensity = 0.0
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.max_bounces = 1
    sc.cycles.diffuse_bounces = 0
    sc.cycles.glossy_bounces = 0
    sc.cycles.transparent_max_bounces = 2
    sc.cycles.sample_clamp_indirect = 0
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.display_settings.display_device = "sRGB"


def material(name, colour, emit=0.0):
    """A face of linear colour `colour`; `emit`: the share that is its own light. No mirror layer: in the desk a
    level face shows its own colour and only what a slope mirrors more is added (common.wgsl: `lit`), so one
    here would make every face lighter than the desk's, the night canvas by 15 of 255."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nodes, link = m.node_tree.nodes, m.node_tree.links.new
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    face = nodes.new("ShaderNodeBsdfDiffuse")
    face.inputs["Color"].default_value = (*colour, 1)
    if emit > 0:
        light = nodes.new("ShaderNodeEmission")
        light.inputs["Color"].default_value = (*colour, 1)
        mix = nodes.new("ShaderNodeMixShader")
        mix.inputs["Fac"].default_value = emit
        link(face.outputs[0], mix.inputs[1])
        link(light.outputs[0], mix.inputs[2])
        face = mix
    link(face.outputs[0], out.inputs["Surface"])
    return m


def add(name, mesh, mats, index, pass_index):
    """A Blender object of a geometry.Mesh, each triangle of the material `mats[index[i]]`."""
    data = bpy.data.meshes.new(name)
    v = mesh.v * np.array([S, -S, S])
    # the y axis turned about winds the other way
    data.from_pydata(v.tolist(), [], mesh.t[:, ::-1].tolist())
    for m in mats:
        data.materials.append(m)
    if len(index):
        data.polygons.foreach_set("material_index", np.asarray(index, np.int32))
    data.polygons.foreach_set("use_smooth", np.ones(len(data.polygons), bool))
    data.set_sharp_from_angle(angle=math.radians(50))
    obj = bpy.data.objects.new(name, data)
    obj.pass_index = pass_index
    bpy.context.scene.collection.objects.link(obj)
    return obj


class World:
    def __init__(self, scene, meshes, things):
        """`meshes`: {name: cut geometry.Mesh}, `things`: {name: (mesh, the file's entry)}."""
        reset()
        self.look = look = Look(scene["globals"])
        sc = bpy.context.scene
        frame = scene["frames"][0]
        self.objects, self.things = [], {}
        groups = {o["name"]: o["group"] for o in frame["objects"]}
        for name, mesh in meshes.items():
            keys = [int(k) & 63 for k in mesh.k]
            tokens = sorted(set(keys))
            mats = [material(f"t{token}", linear(look.palette[token])) for token in tokens]
            self.objects.append(add(name, mesh, mats, [tokens.index(k) for k in keys], groups[name]))
        for name, (mesh, thing) in things.items():
            glow = thing["glow"] * (1.0 if look.night else 0.86)
            body = material(f"body-{name}", linear_mix(thing["colour"]), min(0.55 * glow, 1.0))
            obj = add(name, mesh, [body], np.zeros(len(mesh.t)), 64)
            # it glows by itself; its light on the rest is its lamp's
            obj.visible_diffuse = obj.visible_glossy = False
            self.objects.append(obj)
            self.things[name] = obj
        for p in scene["pictures"]:
            quad = bpy.data.meshes.new(p["name"] + "-picture")
            # just over the slab's top
            quad.from_pydata([at(c) for c in p["corners"]], [],
                             [(0, 1, 2, 3)])
            quad.materials.append(material(p["name"] + "-picture", linear(p["colour"]), scene["glow"]))
            obj = bpy.data.objects.new(p["name"] + "-picture", quad)
            obj.pass_index = groups.get(p["name"], 0)
            sc.collection.objects.link(obj)
            self.objects.append(obj)
        self.camera(scene["view"])
        self.lights(scene)

    def camera(self, view):
        cam = bpy.data.cameras.new("eye")
        # the desk's own eye: the window's width spans the angle the plane has at `eye` px of the screen
        cam.sensor_fit = "HORIZONTAL"
        cam.angle = 2 * math.atan(view["w"] / (2 * view["eye"]))
        cam.clip_start, cam.clip_end = 1.0, 500.0
        obj = bpy.data.objects.new("eye", cam)
        right, down, back = way(view["right"]), way(view["down"]), way(view["back"])
        m = Matrix((right, -down, back)).transposed().to_4x4()
        m.translation = at(view["centre"]) + back * (view["eye"] / view["zoom"] * S)
        obj.matrix_world = m
        bpy.context.scene.collection.objects.link(obj)
        bpy.context.scene.camera = obj

    def sun_lamp(self, name, towards, irradiance, angle, shadows):
        light = bpy.data.lights.new(name, "SUN")
        top = max(irradiance.max(), 1e-6)
        light.energy, light.color = float(top), [float(c / top) for c in irradiance]
        light.angle = angle
        light.use_shadow = shadows
        obj = bpy.data.objects.new(name, light)
        obj.rotation_mode = "QUATERNION"
        obj.rotation_quaternion = way(towards).to_track_quat("Z", "Y")
        bpy.context.scene.collection.objects.link(obj)
        return obj

    def lights(self, scene):
        k = self.look
        level = k.sun_e * k.sun[2] + k.fill_e * k.fill[2] + k.sky * math.pi * k.ambient
        # the disc's radius: the penumbra's half width per unit of height, between along and across the sun
        angle = self.angle = 2 * math.atan(k.penumbra * k.sun[2])
        self.sun = self.sun_lamp("sun", k.sun, math.pi * k.sun_e / level, angle, True)
        self.fill = self.sun_lamp("fill", k.fill, math.pi * k.fill_e / level, angle, False)
        world = bpy.data.worlds.new("sky")
        bpy.context.scene.world = world
        world.use_nodes = True
        self.sky = world.node_tree.nodes["Background"]
        self.sky.inputs["Color"].default_value = (*(k.sky * math.pi * k.ambient / level), 1)
        self.lamps, self.colours = [], []
        things = scene["frames"][0]["things"]
        gain = 2.2 if k.night else 0.5
        for i, l in enumerate(scene["lamps"]):
            x, y, z, reach, r, g, b, strength = l
            light = bpy.data.lights.new(f"lamp{i}", "POINT")
            light.energy = 4 * math.pi ** 2 * gain
            light.color = (r, g, b)
            self.colours.append((r, g, b))
            light.shadow_soft_size = LAMP_SIZE * S
            falloff(light, strength, reach * S)
            obj = bpy.data.objects.new(f"lamp{i}", light)
            obj.location = at((x, y, z))
            bpy.context.scene.collection.objects.link(obj)
            # its own thing does not stand in its way
            own = [n for n, t in ((t["name"], t) for t in things) if math.dist(t["at"], (x, y, z)) < 1]
            if own:
                blockers = bpy.data.collections.new(f"lamp{i}-blockers")
                for o in self.objects:
                    if o.name not in own:
                        blockers.objects.link(o)
                obj.light_linking.blocker_collection = blockers
            self.lamps.append(obj)

    def sun_seen(self, base, white):
        """How much of the sun comes (0 to 1) and how much the things leave of it, and where any can."""
        things = set(self.things.values())
        open_ = self.render(base + ".c-sun-open.exr", sun=True, override=white, casts=lambda o: False,
                            samples=4)[..., 0]

        def share(path, casts):
            got = self.render(path, sun=True, override=white, casts=casts)[..., 0]
            return np.clip(got / np.maximum(open_, 1e-4), 0, 1)

        seen = share(base + ".c-sun.exr", lambda o: o not in things)
        under = np.ones_like(seen)
        if things:
            self.sun.data.angle = 2 * math.atan(math.tan(self.angle / 2) * THING_SOFT)
            under = share(base + ".c-sun-things.exr", lambda o: o in things)
            self.sun.data.angle = self.angle
        return seen * under, under, open_

    def render(self, path, *, sun=False, fill=False, sky=False, lamps=False, casts=None, override=None,
               samples=24, raw=False):
        sc = bpy.context.scene
        self.sun.hide_render, self.fill.hide_render = not sun, not fill
        self.sky.inputs["Strength"].default_value = 1.0 if sky else 0.0
        for l, colour in zip(self.lamps, self.colours):
            l.hide_render = not lamps
            # where what stands before the lamps is looked for, white ones: every lamp then counts the same in
            # every channel, as the desk's pass counts them
            l.data.color = (1, 1, 1) if override else colour
        for o in self.objects:
            o.visible_shadow = casts is None or casts(o)
        bpy.context.view_layer.material_override = override
        sc.cycles.samples = samples
        sc.cycles.use_denoising = not raw
        sc.cycles.denoiser = "OPTIX"
        sc.cycles.filter_width = 0.01 if raw else 1.5
        f = sc.render.image_settings
        if path.endswith(".exr"):
            f.file_format, f.color_depth, f.color_mode = "OPEN_EXR", "32", "RGB"
        else:
            f.file_format, f.color_depth, f.color_mode = "PNG", "8", "RGB"
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        return load(path)

    def mirrored(self, path, scene):
        """What Cycles mirrors and nothing else: every face a black one that shines by its roughness, the covers
        a pane of two faces, the lamps balls of LAMP_SIZE as bright as their colour, the app pictures emitting
        as they do. Linear light."""
        g = np.array(scene["globals"], float).reshape(-1, 4)
        f0, rough, spread = g[8][2], g[7][0], math.sqrt(0.5 * g[9][1])
        sc = bpy.context.scene
        face, pane = shiny("mirror", f0, rough), shiny("mirror-pane", 2 * f0, spread)
        kept = {o: list(o.data.materials) for o in self.objects}
        for o, mats in kept.items():
            picture = o.name.endswith("-picture")
            for i, m in enumerate(mats):
                o.data.materials[i] = unseen(m) if picture else face
        covers = [add(f"cover{i}", geometry.cover_mesh(c), [pane], np.zeros(0), 0) for i, c in enumerate(scene["covers"])]
        for l, data in zip(self.lamps, scene["lamps"]):
            kept[l] = (l.data.energy, l.data.use_nodes)
            l.data.use_nodes = False
            l.data.energy = 4 * math.pi ** 2 * (LAMP_SIZE * S) ** 2 * min(data[7] / 1.5, 1.0)
        bounces = sc.cycles.max_bounces, sc.cycles.glossy_bounces
        sc.cycles.max_bounces, sc.cycles.glossy_bounces = 2, 1
        got = self.render(path, lamps=True, samples=128)
        sc.cycles.max_bounces, sc.cycles.glossy_bounces = bounces
        for o in covers:
            bpy.data.objects.remove(o)
        for o, was in kept.items():
            if o in self.lamps:
                o.data.energy, o.data.use_nodes = was
            else:
                for i, m in enumerate(was):
                    o.data.materials[i] = m
        return got

    def mask(self, path):
        """Each pixel's object: its pass index."""
        m = bpy.data.materials.get("index") or bpy.data.materials.new("index")
        m.use_nodes = True
        nodes, link = m.node_tree.nodes, m.node_tree.links.new
        nodes.clear()
        out, emit, info = nodes.new("ShaderNodeOutputMaterial"), nodes.new("ShaderNodeEmission"), \
            nodes.new("ShaderNodeObjectInfo")
        link(info.outputs["Object Index"], emit.inputs["Strength"])
        link(emit.outputs[0], out.inputs["Surface"])
        emit.inputs["Color"].default_value = (1, 1, 1, 1)
        return np.rint(self.render(path, override=m, samples=1, raw=True)[..., 0]).astype(int)


def shiny(name, f0, rough):
    """A black face that mirrors `f0` of what is head on."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0, 0, 0, 1)
    bsdf.inputs["Roughness"].default_value = float(rough)
    bsdf.inputs["IOR"].default_value = float((1 + math.sqrt(f0)) / (1 - math.sqrt(f0)))
    return m


def unseen(m):
    """A copy of `m` that the eye sees black and a mirror sees as it is: an app's screen."""
    m = m.copy()
    nodes, link = m.node_tree.nodes, m.node_tree.links.new
    out = next(n for n in nodes if n.type == "OUTPUT_MATERIAL")
    was = out.inputs["Surface"].links[0].from_socket
    path, mix, black = nodes.new("ShaderNodeLightPath"), nodes.new("ShaderNodeMixShader"), \
        nodes.new("ShaderNodeBsdfDiffuse")
    black.inputs["Color"].default_value = (0, 0, 0, 1)
    link(path.outputs["Is Camera Ray"], mix.inputs["Fac"])
    link(was, mix.inputs[1])
    link(black.outputs[0], mix.inputs[2])
    link(mix.outputs[0], out.inputs["Surface"])
    return m


def linear_mix(colour):
    """thing.wgsl's albedo of a body, from its linear light colour."""
    return np.asarray(colour) * 0.75 * 0.3 + 0.5 * 0.25 * 0.3


def falloff(light, strength, reach):
    """lamp.wgsl's strength by distance, in place of the inverse square (which the node takes back out)."""
    light.use_nodes = True
    tree = light.node_tree
    nodes, link = tree.nodes, tree.links.new
    emit = next(n for n in nodes if n.type == "EMISSION")
    path = nodes.new("ShaderNodeLightPath")

    def math_(op, a, b=None):
        n = nodes.new("ShaderNodeMath")
        n.operation = op
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, float):
                n.inputs[i].default_value = v
            else:
                link(v, n.inputs[i])
        return n.outputs[0]

    d = path.outputs["Ray Length"]
    x = math_("DIVIDE", d, float(reach))
    x2 = math_("MINIMUM", math_("MULTIPLY", x, x), 1.0)
    left = math_("SUBTRACT", 1.0, x2)
    k = math_("DIVIDE", math_("MULTIPLY", math_("MULTIPLY", left, left), float(strength)),
              math_("ADD", 1.0, math_("MULTIPLY", x2, 5.0)))
    link(math_("MULTIPLY", k, math_("MULTIPLY", d, d)), emit.inputs["Strength"])


def load(path):
    """The picture's pixels, rows from the top, as they are in the file."""
    img = bpy.data.images.load(path, check_existing=False)
    img.colorspace_settings.name = "Non-Color"
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    return px.reshape(h, w, 4)[::-1, :, :3]
