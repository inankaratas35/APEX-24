"""Panel joints, hatches and fasteners on a subdivided high-poly copy, baked with ambient
occlusion into one texture: R,G tangent-space normal, B occlusion.  Each team shape is
baked with only its own nose, pods and wing tips in the scene, so shapes do not shade
each other."""
import os

import bpy
import numpy as np

from .core import ATLAS


def panel_material(name):
    """The high-poly surface: shut lines, hatches and screws, as a bump the bake picks up."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes["Principled BSDF"]
    geo = nodes.new("ShaderNodeNewGeometry")
    sep = nodes.new("ShaderNodeSeparateXYZ")
    links.new(geo.outputs["Position"], sep.inputs[0])

    def op(kind, a, b=None):
        n = nodes.new("ShaderNodeMath")
        n.operation = kind
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                links.new(v, n.inputs[i])
        return n.outputs[0]

    x = op("ABSOLUTE", sep.outputs["X"])          # game x, mirrored
    y = sep.outputs["Z"]                            # game y (height)
    z = op("MULTIPLY", sep.outputs["Y"], -1.0)      # game z

    def near(v, at, width=0.0042):
        d = op("ABSOLUTE", op("SUBTRACT", v, at))
        return op("MAXIMUM", op("SUBTRACT", 1.0, op("DIVIDE", d, width)), 0.0)

    def inside(v, lo, hi):
        return op("MULTIPLY", op("GREATER_THAN", v, lo), op("LESS_THAN", v, hi))

    def hatch(x0, x1, z0, z1, y0):
        edge = op("MAXIMUM", op("MULTIPLY", op("MAXIMUM", near(z, z0), near(z, z1)), inside(x, x0 - 0.004, x1 + 0.004)),
                  op("MULTIPLY", op("MAXIMUM", near(x, x0), near(x, x1)), inside(z, z0 - 0.004, z1 + 0.004)))
        return op("MULTIPLY", edge, op("GREATER_THAN", y, y0))

    lines = [near(z, -1.45, 0.0055), near(z, -2.45), near(z, -0.92), near(z, 0.34), near(z, 1.62),
             op("MULTIPLY", near(y, 0.415), inside(z, -0.30, 1.30)),
             op("MULTIPLY", near(y, 0.300), inside(z, -1.45, -0.55)),
             hatch(0.0, 0.11, -2.05, -1.62, 0.34), hatch(0.0, 0.17, -0.86, -0.50, 0.5),
             hatch(0.43, 0.70, 0.02, 0.62, 0.40), hatch(0.0, 0.10, 0.90, 1.55, 0.55),
             hatch(0.10, 0.30, -1.30, -1.02, 0.40),
             # Seams down the middle of the nose and round the endplates.
             op("MULTIPLY", near(x, 0.0, 0.0035), inside(z, -2.80, -2.06)),
             op("MULTIPLY", near(y, 0.190), op("GREATER_THAN", x, 0.93))]
    screws = []

    def screw(sx, sz, lo=0.3, radius=0.0095):
        dx = op("SUBTRACT", x, sx)
        dz = op("SUBTRACT", z, sz)
        d = op("SQRT", op("ADD", op("MULTIPLY", dx, dx), op("MULTIPLY", dz, dz)))
        # A countersunk head: a ring with a flat centre.
        ring = op("MAXIMUM", op("SUBTRACT", 1.0, op("DIVIDE", op("ABSOLUTE", op("SUBTRACT", d, radius * 0.62)), radius * 0.4)), 0.0)
        screws.append(op("MULTIPLY", ring, op("GREATER_THAN", y, lo)))

    for sx, sz in ((0.075, -2.02), (0.075, -1.66), (0.135, -0.82), (0.135, -0.54), (0.47, 0.06), (0.66, 0.06),
                   (0.47, 0.58), (0.66, 0.58), (0.065, 0.95), (0.065, 1.50), (0.20, -1.42), (0.20, -1.48),
                   (0.11, -1.00), (0.28, -1.00), (0.11, -1.28), (0.28, -1.28)):
        screw(sx, sz)
    for sz in (-2.90, -2.72, -2.54, -2.40):
        screw(0.975, sz, 0.09, 0.008)
    height = None
    for line in lines + screws:
        height = line if height is None else op("MAXIMUM", height, line)
    bump = nodes.new("ShaderNodeBump")
    bump.invert = True
    bump.inputs["Strength"].default_value = 1.0
    bump.inputs["Distance"].default_value = 0.003
    links.new(height, bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def evaluated_copy(obj, collection, name, extra_subdiv=0):
    """The object with its modifiers applied, optionally subdivided further."""
    if extra_subdiv:
        mod = obj.modifiers.new("fine", "SUBSURF")
        mod.subdivision_type = "SIMPLE"
        mod.levels = mod.render_levels = extra_subdiv
        mod.uv_smooth = "NONE"
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    if extra_subdiv:
        obj.modifiers.remove(obj.modifiers["fine"])
    copy = bpy.data.objects.new(name, mesh)
    copy.location = obj.location
    collection.objects.link(copy)
    return copy


def _device():
    """The graphics card when there is one that can bake, which is many times quicker."""
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA", "HIP"):
        try:
            prefs.compute_device_type = kind
        except TypeError:
            continue
        prefs.get_devices()
        cards = [d for d in prefs.devices if d.type == kind]
        if cards:
            for device in prefs.devices:
                device.use = device.type == kind
            print("baking on", ", ".join(d.name for d in cards))
            return "GPU"
    return "CPU"


def bake(objects, variants, out_dir):
    """`variants` maps an object to its team-shape number, -1 for parts every team has."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = _device()
    scene.cycles.samples = 16
    if scene.world is None:
        scene.world = bpy.data.worlds.new("world")
    scene.world.light_settings.distance = 0.35

    normal = bpy.data.images.new("bake_normal", ATLAS, ATLAS, alpha=True)
    ao = bpy.data.images.new("bake_ao", ATLAS, ATLAS, alpha=True)
    for img, fill in ((normal, (0.5, 0.5, 1.0, 1.0)), (ao, (1.0, 1.0, 1.0, 1.0))):
        img.colorspace_settings.name = "Non-Color"
        img.pixels.foreach_set(np.tile(np.array(fill, dtype=np.float32), ATLAS * ATLAS))

    low_mat = bpy.data.materials.new("low")
    low_mat.use_nodes = True
    target = low_mat.node_tree.nodes.new("ShaderNodeTexImage")
    low_mat.node_tree.nodes.active = target
    high_mat = panel_material("panels")
    work = bpy.data.collections.new("bake")
    scene.collection.children.link(work)

    for o in scene.objects:
        o.hide_render = True
    # The ground shades the underside.
    ground = bpy.data.meshes.new("ground")
    ground.from_pydata([(-3, -4, 0), (3, -4, 0), (3, 4, 0), (-3, 4, 0)], [], [(0, 1, 2, 3)])
    floor = bpy.data.objects.new("ground", ground)
    work.objects.link(floor)

    lows, highs = {}, {}
    for o in objects:
        low = evaluated_copy(o, work, o.name + "_low")
        low.data.materials.clear()
        low.data.materials.append(low_mat)
        lows[o.name] = low
        if o.get("baked"):
            high = evaluated_copy(o, work, o.name + "_high", 2)
            high.data.materials.clear()
            high.data.materials.append(high_mat)
            high.hide_render = True
            highs[o.name] = high

    def select(active, others=()):
        bpy.ops.object.select_all(action="DESELECT")
        for o in others:
            o.select_set(True)
        active.select_set(True)
        bpy.context.view_layer.objects.active = active

    shapes = sorted(set(variants.values()) - {-1}) or [0]
    for shape in shapes:
        names = [o.name for o in objects if o.name in highs and (variants[o.name] == shape or (variants[o.name] == -1 and shape == shapes[0]))]
        target.image = ao
        floor.hide_render = False
        for o in objects:
            lows[o.name].hide_render = variants[o.name] not in (-1, shape)
        for name in names:
            select(lows[name])
            bpy.ops.object.bake(type="AO", use_clear=False, margin=6)
        target.image = normal
        for low in lows.values():
            low.hide_render = True
        floor.hide_render = True
        for name in names:
            highs[name].hide_render = False
            lows[name].hide_render = False
            select(lows[name], [highs[name]])
            bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=0.0009, max_ray_distance=0.0022,
                                use_clear=False, margin=6, normal_space="TANGENT")
            highs[name].hide_render = True
            lows[name].hide_render = True
        print("shape %d baked: %d objects" % (shape, len(names)))

    n = np.empty(ATLAS * ATLAS * 4, dtype=np.float32)
    a = np.empty(ATLAS * ATLAS * 4, dtype=np.float32)
    normal.pixels.foreach_get(n)
    ao.pixels.foreach_get(a)
    out = np.ones(ATLAS * ATLAS * 4, dtype=np.float32)
    out[0::4] = n[0::4]
    out[1::4] = n[1::4]
    out[2::4] = a[0::4]
    packed = bpy.data.images.new("car_maps", ATLAS, ATLAS, alpha=False)
    packed.colorspace_settings.name = "Non-Color"
    packed.pixels.foreach_set(out)
    packed.filepath_raw = os.path.join(out_dir, "car_maps.png")
    packed.file_format = "PNG"
    packed.save()

    for o in list(work.objects):
        bpy.data.objects.remove(o)
    bpy.data.collections.remove(work)
    for o in scene.objects:
        o.hide_render = False
