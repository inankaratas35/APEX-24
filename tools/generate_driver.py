"""The seated driver: one skinned surface of torso, thighs and arms with its wrinkles baked
from a dense copy, the harness, HANS and collar fitted onto it, and a skeleton for the arms.

Run:  blender --background --factory-startup --python tools/generate_driver.py

Writes assets/models/driver/driver_{0,1}.glb (player, everyone else) and driver_maps.png
(R,G tangent-space normal, B occlusion and seams, A which of the three colours)."""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
sys.dont_write_bytecode = True

from f1car import driver as body                              # noqa: E402
from f1car.bake import _device                                # noqa: E402
from f1car.core import B                                      # noqa: E402

OUT = os.path.join(os.path.dirname(TOOLS), "assets", "models", "driver")
SIZE = 2048
BOUNDS = 1.5                 # positions are baked as (p + BOUNDS) / (2 * BOUNDS)


def G(v):
    """Blender's coordinates back to the game's."""
    return Vector((v[0], v[2], -v[1]))


def smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def segment(p, a, b):
    """Distance from p to the segment ab and how far along it the closest point is (0..1)."""
    ab = b - a
    t = min(max((p - a).dot(ab) / ab.length_squared, 0.0), 1.0)
    return (p - (a + ab * t)).length, t


def link(name, verts, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([B(v) for v in verts], [], faces)
    mesh.validate()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def activate(obj, others=()):
    bpy.ops.object.select_all(action="DESELECT")
    for o in others:
        o.select_set(True)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def apply(obj, kind, **values):
    mod = obj.modifiers.new(kind.lower(), kind)
    for key, value in values.items():
        setattr(mod, key, value)
    activate(obj)
    bpy.ops.object.modifier_apply(modifier=mod.name)


# ---------------------------------------------------------------- the dense suit

def loft(verts, faces, path, radii, sides=28):
    """A closed rounded tube: `radii` are (across, deep) at each point of `path`."""
    pts = [Vector(p) for p in path]
    rings = []
    ways = [(pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized() for i in range(len(pts))]

    def ring(at, way, rx, ry):
        across = way.cross(Vector((0, 0, 1)))
        if across.length < 0.3:
            across = way.cross(Vector((0, 1, 0)))
        across.normalize()
        if across.x < 0.0:
            across = -across
        deep = way.cross(across).normalized()
        return [at + across * (math.cos(a) * rx) + deep * (math.sin(a) * ry) for a in (2.0 * math.pi * j / sides for j in range(sides))]

    # Domed ends.
    for k in (0.35, 0.75):
        rx, ry = radii[0]
        rings.append(ring(pts[0] - ways[0] * min(rx, ry) * 0.55 * (1.0 - k), ways[0], rx * math.sqrt(k), ry * math.sqrt(k)))
    for p, way, (rx, ry) in zip(pts, ways, radii):
        rings.append(ring(p, way, rx, ry))
    for k in (0.75, 0.35):
        rx, ry = radii[-1]
        rings.append(ring(pts[-1] + ways[-1] * min(rx, ry) * 0.55 * (1.0 - k), ways[-1], rx * math.sqrt(k), ry * math.sqrt(k)))
    base = len(verts)
    for r in rings:
        verts.extend(tuple(p) for p in r)
    for r in range(len(rings) - 1):
        for j in range(sides):
            a, b = base + r * sides + j, base + r * sides + (j + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    faces.append(tuple(base + j for j in range(sides))[::-1])
    faces.append(tuple(base + (len(rings) - 1) * sides + j for j in range(sides)))


ARMS = {side: body.arm_joints(side) for side in (-1.0, 1.0)}


def wrinkles(p, n):
    """Height of the folds at p: the creases heavy fire-proof cloth makes."""
    side = -1.0 if p.x < 0.0 else 1.0
    shoulder, elbow, wrist = ARMS[side]
    lumps = noise.noise(p * 18.0) * 0.0022 + noise.noise(p * 47.0) * 0.0008
    out = lumps
    # Bunched in the crook of the elbow, stretched smooth over its point.
    upper = (elbow - shoulder).normalized()
    fore = (wrist - elbow).normalized()
    crook = (fore - upper).normalized()
    near = (p - elbow).length
    if near < 0.13:
        along = (p - elbow).dot(upper) if (p - elbow).dot(upper) < 0.0 else (p - elbow).dot(fore)
        fold = math.sin(along * 2.0 * math.pi / 0.030 + noise.noise(p * 30.0) * 2.4)
        out += fold * 0.0050 * math.exp(-(along / 0.048) ** 2) * smooth(-0.3, 0.8, n.dot(crook))
    # Radiating from the armpit, down the side and along the sleeve.
    pit = Vector((side * 0.165, 0.530, 0.215))
    d = (p - pit).length
    if d < 0.13:
        way = p - pit
        angle = math.atan2(way.y, way.x * side + way.z * 0.6)
        out += math.sin(angle * 9.0 + noise.noise(p * 24.0) * 2.0) * 0.0040 * smooth(0.13, 0.05, d) * smooth(0.012, 0.04, d)
    # Over the shoulder, where the sleeve is set in.
    d = (p - (shoulder + Vector((0.0, 0.035, 0.0)))).length
    if d < 0.11:
        out += math.sin((p - shoulder).dot(upper) * 2.0 * math.pi / 0.034 + noise.noise(p * 22.0) * 2.0) * 0.0024 * smooth(0.11, 0.04, d)
    # Sitting folds across the stomach, above the belt.
    if abs(p.y - 0.385) < 0.09 and abs(p.x) < 0.18 and n.z < 0.2:
        out += math.sin(p.y * 2.0 * math.pi / 0.031 + noise.noise(p * 16.0) * 3.0) * 0.0042 * math.exp(-((p.y - 0.385) / 0.042) ** 2)
    # A loose turn of cloth above the wrist.
    s = (wrist - p).dot(fore)
    if 0.0 < s < 0.09 and near > 0.05:
        out += math.sin(s * 2.0 * math.pi / 0.026 + noise.noise(p * 34.0) * 2.0) * 0.0022 * smooth(0.09, 0.03, s)
    return out


def suit_high():
    verts, faces = [], []
    for path, radii in body.limbs():
        loft(verts, faces, path, radii)
    obj = link("suit_high", verts, faces)
    apply(obj, "REMESH", mode="VOXEL", voxel_size=0.0042)
    apply(obj, "SMOOTH", factor=0.55, iterations=14)
    mesh = obj.data
    mesh.update()
    moved = []
    for v, n in zip(mesh.vertices, [vn.vector.copy() for vn in mesh.vertex_normals]):
        p, normal = G(v.co), G(n)
        moved.append(Vector(B(p + normal * wrinkles(p, normal))))
    for v, co in zip(mesh.vertices, moved):
        v.co = co
    mesh.update()
    for poly in mesh.polygons:
        poly.use_smooth = True
    return obj


# ---------------------------------------------------------------- the maps

def decimated(source, name, triangles):
    mesh = source.data.copy()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    mesh.calc_loop_triangles()
    apply(obj, "DECIMATE", ratio=min(triangles / max(len(mesh.loop_triangles), 1), 1.0))
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def unwrap(obj):
    activate(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.006)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake_maps(low, high):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = _device()
    scene.world = bpy.data.worlds.new("world")
    scene.world.light_settings.distance = 0.09

    def image(name, fill):
        img = bpy.data.images.new(name, SIZE, SIZE, alpha=True, float_buffer=True)
        img.colorspace_settings.name = "Non-Color"
        img.pixels.foreach_set(np.tile(np.array(fill, dtype=np.float32), SIZE * SIZE))
        return img

    mat = bpy.data.materials.new("low")
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    target = nodes.new("ShaderNodeTexImage")
    low.data.materials.clear()
    low.data.materials.append(mat)

    normal = image("n", (0.5, 0.5, 1.0, 1.0))
    occlusion = image("ao", (1.0, 1.0, 1.0, 1.0))
    place = image("pos", (0.0, 0.0, 0.0, 0.0))

    target.image = normal
    nodes.active = target
    activate(low, [high])
    bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=0.010, max_ray_distance=0.024,
                        margin=8, normal_space="TANGENT")
    target.image = occlusion
    scene.cycles.samples = 48
    bpy.ops.object.bake(type="AO", use_selected_to_active=True, cage_extrusion=0.010, max_ray_distance=0.024, margin=8)
    # Where every texel is, so that seams and colour panels can be drawn by distance.
    scene.cycles.samples = 1
    high.hide_render = True
    geo = nodes.new("ShaderNodeNewGeometry")
    shift = nodes.new("ShaderNodeVectorMath")
    shift.operation = "MULTIPLY_ADD"
    shift.inputs[1].default_value = (0.5 / BOUNDS,) * 3
    shift.inputs[2].default_value = (0.5,) * 3
    glow = nodes.new("ShaderNodeEmission")
    links.new(geo.outputs["Position"], shift.inputs[0])
    links.new(shift.outputs[0], glow.inputs["Color"])
    output = next(n for n in nodes if n.type == "OUTPUT_MATERIAL")
    links.new(glow.outputs[0], output.inputs["Surface"])
    target.image = place
    nodes.active = target
    activate(low)
    bpy.ops.object.bake(type="EMIT", margin=8)

    def pixels(img):
        out = np.empty(SIZE * SIZE * 4, dtype=np.float32)
        img.pixels.foreach_get(out)
        return out.reshape(-1, 4)

    n, ao, pos = pixels(normal), pixels(occlusion), pixels(place)
    # Blender (x, y, z) back to the game's (x, z, -y).
    b = pos[:, :3] * (2.0 * BOUNDS) - BOUNDS
    game = np.stack([b[:, 0], b[:, 2], -b[:, 1]], axis=1)
    seams, region = paint(game)
    out = np.ones((SIZE * SIZE, 4), dtype=np.float32)
    out[:, 0:2] = n[:, 0:2]
    out[:, 2] = np.clip(0.25 + 0.75 * ao[:, 0], 0.0, 1.0) * seams
    out[:, 3] = region
    packed = bpy.data.images.new("driver_maps", SIZE, SIZE, alpha=True)
    packed.colorspace_settings.name = "Non-Color"
    packed.alpha_mode = "CHANNEL_PACKED"
    packed.pixels.foreach_set(out.reshape(-1))
    packed.filepath_raw = os.path.join(OUT, "driver_maps.png")
    packed.file_format = "PNG"
    packed.save()


def along_line(points, line):
    """For every point, its distance to the polyline and how far along the line that is."""
    best = np.full(len(points), 1e9, dtype=np.float32)
    run = np.zeros(len(points), dtype=np.float32)
    start = 0.0
    for a, b in zip(line, line[1:]):
        a, b = np.array(a, dtype=np.float32), np.array(b, dtype=np.float32)
        ab = b - a
        length = float(np.linalg.norm(ab))
        t = np.clip(((points - a) @ ab) / (length * length), 0.0, 1.0)
        d = np.linalg.norm(points - (a + t[:, None] * ab), axis=1)
        closer = d < best
        best = np.where(closer, d, best)
        run = np.where(closer, start + t * length, run)
        start += length
    return best, run


def paint(points):
    """Seams (as darkening) and the colour of each texel: 0 team, 0.5 second, 1 accent."""
    shade = np.ones(len(points), dtype=np.float32)
    region = np.zeros(len(points), dtype=np.float32)

    def seam(line, width=0.0024, stitched=True):
        nonlocal shade
        d, run = along_line(points, line)
        shade = np.where(d < width, shade * 0.45, shade)
        if stitched:
            beside = (np.abs(d - width - 0.0035) < 0.0011) & (np.mod(run, 0.011) < 0.0065)
            shade = np.where(beside, shade * 0.66, shade)

    def band(line, width, value, only=None):
        nonlocal region
        d, _ = along_line(points, line)
        here = d < width
        if only is not None:
            here &= only
        region = np.where(here, value, region)

    for side in (-1.0, 1.0):
        shoulder, elbow, wrist = ARMS[side]
        upper, fore = elbow - shoulder, wrist - elbow
        out = Vector((side, 0.25, 0.0)).normalized()
        top = Vector((0.0, 1.0, 0.25)).normalized()
        arm = [shoulder + out * 0.063, shoulder + upper * 0.5 + out * 0.05, elbow + out * 0.047, elbow + fore * 0.5 + out * 0.042, wrist + out * 0.028]
        # A stripe down the outside of each sleeve, edged, and the seam under it.
        band([tuple(v) for v in arm], 0.020, 0.5)
        for offset in (-0.022, 0.022):
            seam([tuple(v + top * offset) for v in arm], 0.0020, False)
        band([tuple(v + top * 0.027) for v in arm], 0.0048, 1.0)
        under = [shoulder - out * 0.02 - top * 0.06, elbow - top * 0.046, wrist - top * 0.028]
        seam([tuple(v) for v in under])
        # The sleeve is set in with a ring of stitching.
        axis = upper.normalized()
        u = axis.cross(Vector((0, 0, 1))).normalized()
        v = axis.cross(u)
        ring = [shoulder + axis * 0.035 + (u * math.cos(a) + v * math.sin(a)) * 0.062 for a in (2.0 * math.pi * i / 24 for i in range(25))]
        seam([tuple(p) for p in ring], 0.0022)
        # Side panel from the armpit to the hip, and its seams.
        flank = [(side * 0.175, 0.53, 0.19), (side * 0.155, 0.44, 0.165), (side * 0.140, 0.34, 0.12), (side * 0.155, 0.26, 0.07)]
        band(flank, 0.050, 0.5)
        for offset in (-0.052, 0.052):
            seam([(x, y, z + offset) for x, y, z in flank])
        # Shoulder yoke.
        seam([(side * 0.052, 0.665, 0.215), (side * 0.105, 0.672, 0.232), (side * 0.175, 0.645, 0.240)])
    seam([(-0.17, 0.57, 0.14), (0.0, 0.585, 0.11), (0.17, 0.57, 0.14)])
    return shade, region


# ---------------------------------------------------------------- fitted pieces

def surface(tree, p):
    """The nearest point of the suit and its outward normal."""
    at, normal, _, _ = tree.find_nearest(Vector(B(p)))
    return G(at), G(normal)


def walk(tree, guide, step=0.008):
    """The guide points resampled and laid onto the suit."""
    pts = [Vector(p) for p in guide]
    dense = [pts[0]]
    for a, b in zip(pts, pts[1:]):
        count = max(int((b - a).length / step), 1)
        dense.extend(a.lerp(b, (i + 1) / count) for i in range(count))
    laid = [surface(tree, p) for p in dense]
    # Smooth the normals and the path so that a strap does not follow every wrinkle.
    for _ in range(3):
        laid = [(laid[i][0], laid[i][1]) if i in (0, len(laid) - 1) else
                (laid[i - 1][0] * 0.25 + laid[i][0] * 0.5 + laid[i + 1][0] * 0.25,
                 (laid[i - 1][1] + laid[i][1] * 2.0 + laid[i + 1][1]).normalized()) for i in range(len(laid))]
    return laid


def ribbon(parts, key, laid, width, thick, lift):
    """A flat band along a laid path, standing `lift` off the suit."""
    verts, faces = parts.setdefault(key, ([], []))
    base = len(verts)
    for i, (at, normal) in enumerate(laid):
        way = (laid[min(i + 1, len(laid) - 1)][0] - laid[max(i - 1, 0)][0]).normalized()
        across = way.cross(normal).normalized()
        inner = at + normal * lift
        outer = at + normal * (lift + thick)
        for q in (inner - across * width * 0.5, inner + across * width * 0.5, outer + across * width * 0.46, outer - across * width * 0.46):
            verts.append(tuple(q))
    for i in range(len(laid) - 1):
        for k in range(4):
            a, b = base + i * 4 + k, base + i * 4 + (k + 1) % 4
            faces.append((a, a + 4, b + 4, b))
    faces.append((base, base + 1, base + 2, base + 3))
    end = base + (len(laid) - 1) * 4
    faces.append((end + 3, end + 2, end + 1, end))


def ring_tube(parts, key, centre, axis, radius, across, deep, segments=36, sides=10):
    verts, faces = parts.setdefault(key, ([], []))
    base = len(verts)
    centre, axis = Vector(centre), Vector(axis).normalized()
    u = axis.cross(Vector((0, 0, 1))).normalized()
    v = axis.cross(u).normalized()
    for i in range(segments):
        a = 2.0 * math.pi * i / segments
        out = u * math.cos(a) + v * math.sin(a)
        for j in range(sides):
            t = 2.0 * math.pi * j / sides
            verts.append(tuple(centre + out * (radius + math.cos(t) * across) + axis * (math.sin(t) * deep)))
    for i in range(segments):
        for j in range(sides):
            a, b = base + i * sides + j, base + i * sides + (j + 1) % sides
            c, d = base + ((i + 1) % segments) * sides + j, base + ((i + 1) % segments) * sides + (j + 1) % sides
            faces.append((a, b, d, c))


def disc(parts, key, at, normal, radius, height, sides=20):
    verts, faces = parts.setdefault(key, ([], []))
    base = len(verts)
    n = Vector(normal).normalized()
    u = n.cross(Vector((1, 0, 0))).normalized()
    v = n.cross(u)
    for h, r in ((0.0, radius), (height * 0.7, radius * 0.96), (height, radius * 0.7)):
        for j in range(sides):
            a = 2.0 * math.pi * j / sides
            verts.append(tuple(Vector(at) + n * h + (u * math.cos(a) + v * math.sin(a)) * r))
    for r in range(2):
        for j in range(sides):
            a, b = base + r * sides + j, base + r * sides + (j + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    faces.append(tuple(base + 2 * sides + j for j in range(sides)))


def fittings(tree, level):
    """Everything worn over the suit, by material: {key: (verts, faces)}."""
    parts = {}
    step = 0.008 if level == 0 else 0.03
    buckle_at, buckle_n = surface(tree, (0.0, 0.415, 0.035))
    for side in (-1.0, 1.0):
        shoulder_strap = [(side * 0.082, 0.650, 0.320), (side * 0.092, 0.690, 0.235), (side * 0.086, 0.640, 0.140),
                          (side * 0.064, 0.560, 0.095), (side * 0.040, 0.485, 0.070), (side * 0.014, 0.428, 0.040)]
        ribbon(parts, "dark", walk(tree, shoulder_strap, step), 0.046, 0.005, 0.013)
        lap = [(side * 0.185, 0.300, 0.110), (side * 0.140, 0.345, 0.050), (side * 0.075, 0.385, 0.030), (side * 0.022, 0.408, 0.028)]
        ribbon(parts, "dark", walk(tree, lap, step), 0.046, 0.005, 0.012)
        crotch = [(side * 0.016, 0.398, 0.030), (side * 0.035, 0.330, 0.010), (side * 0.055, 0.265, -0.060)]
        ribbon(parts, "dark", walk(tree, crotch, step), 0.030, 0.004, 0.011)
        # The HANS yoke: down the chest under the straps, over the shoulders, round the neck.
        hans = [(side * 0.078, 0.545, 0.080), (side * 0.090, 0.620, 0.125), (side * 0.104, 0.685, 0.215), (side * 0.085, 0.690, 0.300),
                (side * 0.045, 0.680, 0.320), (0.0, 0.678, 0.325)]
        ribbon(parts, "hans", walk(tree, hans, step), 0.040, 0.011, 0.003)
        ribbon(parts, "trim", walk(tree, [(side * 0.100, 0.668, 0.262), (side * 0.140, 0.668, 0.250), (side * 0.195, 0.648, 0.240)], step), 0.040, 0.004, 0.003)
        if level == 0:
            # Tethers from the collar to the helmet, and the strap adjusters.
            verts, faces = parts.setdefault("dark", ([], []))
            loft(verts, faces, [(side * 0.062, 0.688, 0.305), (side * 0.092, 0.715, 0.245), (side * 0.108, 0.732, 0.190)], [(0.008, 0.0025)] * 3, 6)
            at, n = surface(tree, (side * 0.052, 0.525, 0.075))
            disc(parts, "metal", at + n * 0.018, n, 0.015, 0.006, 8)
    front = walk(tree, [(0.0, 0.625, 0.150), (0.0, 0.550, 0.095), (0.0, 0.460, 0.055), (0.0, 0.345, 0.020)], step)
    ribbon(parts, "dark", front, 0.030, 0.004, 0.002)
    waist = [(-0.170, 0.335, 0.190), (-0.160, 0.332, 0.085), (-0.085, 0.330, 0.020), (0.0, 0.330, 0.005),
             (0.085, 0.330, 0.020), (0.160, 0.332, 0.085), (0.170, 0.335, 0.190)]
    ribbon(parts, "trim", walk(tree, waist, step), 0.042, 0.005, 0.004)
    disc(parts, "metal", buckle_at + buckle_n * 0.014, buckle_n, 0.038, 0.013)
    disc(parts, "dark", buckle_at + buckle_n * 0.026, buckle_n, 0.015, 0.007, 12)
    # Stand-up collar and the fire-proof balaclava up into the helmet.
    lean = (0.0, 0.93, 0.36)
    ring_tube(parts, "trim", (0.0, 0.652, 0.220), lean, 0.060, 0.008, 0.017, 36 if level == 0 else 14, 10 if level == 0 else 5)
    verts, faces = parts.setdefault("dark", ([], []))
    loft(verts, faces, [(0.0, 0.645, 0.222), (0.0, 0.690, 0.205), (0.0, 0.730, 0.185)], [(0.055, 0.055), (0.052, 0.052), (0.058, 0.060)],
         24 if level == 0 else 10)
    return parts


# ---------------------------------------------------------------- skeleton

def weights(p):
    """Which bones move the point p: the torso stays, the sleeves swing."""
    side = -1.0 if p.x < 0.0 else 1.0
    shoulder, elbow, wrist = ARMS[side]
    d_upper, t_upper = segment(p, shoulder, elbow)
    d_fore, t_fore = segment(p, elbow, wrist)
    d_arm = min(d_upper - (0.064 - 0.020 * t_upper), d_fore - (0.047 - 0.019 * t_fore))
    d_torso = 1e9
    for (a, wa, da), (b, wb, db) in zip(body.SPINE, body.SPINE[1:]):
        d, t = segment(p, Vector(a), Vector(b))
        d_torso = min(d_torso, d - (wa + (wb - wa) * t) * 0.93)
    arm = smooth(-0.045, 0.045, d_torso - d_arm)
    # Only cloth that is actually round an arm moves with it: not the thighs below.
    arm *= smooth(0.075, 0.030, d_arm)
    # Near the joint the cloth gives way gradually.
    reach = (p - shoulder).dot((elbow - shoulder).normalized())
    arm *= smooth(-0.045, 0.085, reach)
    if arm <= 0.001:
        return {"root": 1.0}
    # Upper arm or forearm by which side of the joint's bisecting plane: continuous all round.
    joint = ((elbow - shoulder).normalized() + (wrist - elbow).normalized()).normalized()
    low = smooth(-0.062, 0.062, (p - elbow).dot(joint))
    tag = "l" if side < 0.0 else "r"
    out = {"root": 1.0 - arm, "upper_" + tag: arm * (1.0 - low), "fore_" + tag: arm * low}
    return {k: v for k, v in out.items() if v > 0.001}


def skeleton():
    data = bpy.data.armatures.new("rig")
    rig = bpy.data.objects.new("rig", data)
    bpy.context.scene.collection.objects.link(rig)
    activate(rig)
    bpy.ops.object.mode_set(mode="EDIT")

    def bone(name, head, tail, parent=None):
        b = data.edit_bones.new(name)
        b.head, b.tail = B(head), B(tail)
        b.parent = parent
        return b

    root = bone("root", (0, 0, 0), (0, 0.1, 0))
    for side, tag in ((-1.0, "l"), (1.0, "r")):
        shoulder, elbow, wrist = ARMS[side]
        bone("upper_" + tag, shoulder, elbow, root)
        bone("fore_" + tag, elbow, wrist, root)
        bone("hand_" + tag, wrist, wrist + (wrist - elbow).normalized() * 0.05, root)
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def bind(obj, rig):
    groups = {name: obj.vertex_groups.new(name=name) for name in ("root", "upper_l", "fore_l", "upper_r", "fore_r")}
    for v in obj.data.vertices:
        for name, w in weights(G(v.co)).items():
            groups[name].add([v.index], w, "REPLACE")
    obj.parent = rig
    obj.modifiers.new("rig", "ARMATURE").object = rig


def export(name, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    known = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    wanted = {"filepath": os.path.join(OUT, name), "export_format": "GLB", "use_selection": True, "export_apply": False,
              "export_yup": True, "export_texcoords": True, "export_normals": True, "export_tangents": False,
              "export_materials": "NONE", "export_animations": False, "export_skins": True, "export_morph": False,
              "export_all_influences": False, "export_def_bones": False}
    bpy.ops.export_scene.gltf(**{k: v for k, v in wanted.items() if k in known})


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    high = suit_high()
    high.data.calc_loop_triangles()
    print("dense suit: %d triangles" % len(high.data.loop_triangles))
    tree = BVHTree.FromObject(high, bpy.context.evaluated_depsgraph_get())
    near = decimated(high, "suit", 9000)
    unwrap(near)
    bake_maps(near, high)
    far = decimated(near, "suit_far", 1900)
    near.data.materials.clear()
    far.data.materials.clear()
    bpy.data.objects.remove(high)
    rig = skeleton()

    for level, suit in enumerate((near, far)):
        suit.name = "suit"
        suit.data.name = "suit"
        made = [suit]
        for key, (verts, faces) in fittings(tree, level).items():
            if level == 1 and key == "metal":
                continue
            obj = link(key, verts, faces)
            activate(obj)
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.mesh.normals_make_consistent(inside=False)
            bpy.ops.object.mode_set(mode="OBJECT")
            made.append(obj)
        total = 0
        for obj in made:
            bind(obj, rig)
            obj.data.calc_loop_triangles()
            total += len(obj.data.loop_triangles)
        print("level %d: %d triangles in %s" % (level, total, ", ".join(o.name for o in made)))
        export("driver_%d.glb" % level, made + [rig])
        for obj in made:
            data = obj.data
            bpy.data.objects.remove(obj)
            bpy.data.meshes.remove(data)
    print("written to", OUT)


main()
