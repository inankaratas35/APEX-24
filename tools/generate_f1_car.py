"""APEX 24 open-wheel car generator for Blender.

Run:  blender --background --python tools/generate_f1_car.py
Writes assets/models/apex24_car.glb.  The game has its own procedural mesh and
does not need this file; the .glb is for editing or swapping in a custom body.
Game axes: +Y up, -Z forward.  Blender axes: +Z up, +Y forward.
"""
import math
import os

import bpy

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "apex24_car.glb")


def material(name, color, metallic=0.0, roughness=0.5, emission=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 6.0
    return mat


def mesh_object(name, verts, faces, mat, smooth=False, bevel=0.0):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    for poly in mesh.polygons:
        poly.use_smooth = smooth
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    bpy.context.collection.objects.link(obj)
    if bevel > 0.0:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
    return obj


def loft(name, sections, mat, segments=20):
    """sections: (y, half_width, bottom, top, exponent) superellipse rings."""
    verts, faces = [], []
    for y, hw, bottom, top, exp in sections:
        cz, hz = (top + bottom) / 2.0, (top - bottom) / 2.0
        for i in range(segments):
            a = 2.0 * math.pi * i / segments
            c, s = math.cos(a), math.sin(a)
            x = hw * math.copysign(abs(c) ** (2.0 / exp), c)
            z = cz + hz * math.copysign(abs(s) ** (2.0 / exp), s)
            verts.append((x, y, z))
    for r in range(len(sections) - 1):
        for i in range(segments):
            a = r * segments + i
            b = r * segments + (i + 1) % segments
            faces.append((a, b, b + segments, a + segments))
    faces.append(tuple(range(segments))[::-1])
    faces.append(tuple(range((len(sections) - 1) * segments, len(sections) * segments)))
    return mesh_object(name, verts, faces, mat, smooth=True)


def box(name, center, size, mat, pitch=0.0, bevel=0.01):
    cx, cy, cz = center
    hx, hy, hz = size[0] / 2.0, size[1] / 2.0, size[2] / 2.0
    pts = [(-hx, -hy, -hz), (hx, -hy, -hz), (hx, hy, -hz), (-hx, hy, -hz),
           (-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz)]
    c, s = math.cos(pitch), math.sin(pitch)
    verts = [(cx + x, cy + y * c - z * s, cz + y * s + z * c) for x, y, z in pts]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    return mesh_object(name, verts, faces, mat, bevel=bevel)


def tube(name, points, radius, mat):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = radius
    spline = curve.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for i, (x, y, z) in enumerate(points):
        spline.points[i].co = (x, y, z, 1.0)
    obj = bpy.data.objects.new(name, curve)
    obj.data.materials.append(mat)
    bpy.context.collection.objects.link(obj)
    return obj


def cylinder(name, center, radius, depth, mat, segments=32, bevel=0.0):
    bpy.ops.mesh.primitive_cylinder_add(vertices=segments, radius=radius, depth=depth,
                                        location=center, rotation=(0.0, math.pi / 2.0, 0.0))
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(mat)
    if bevel > 0.0:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 3
    return obj


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    paint = material("paint", (0.6, 0.02, 0.02), 0.55, 0.22)
    carbon = material("carbon", (0.02, 0.02, 0.022), 0.3, 0.38)
    rubber = material("rubber", (0.012, 0.012, 0.012), 0.0, 0.85)
    metal = material("rim", (0.45, 0.46, 0.5), 1.0, 0.3)
    helmet = material("helmet", (0.9, 0.8, 0.05), 0.3, 0.2)
    visor = material("visor", (0.01, 0.01, 0.02), 1.0, 0.05)
    led = material("rain_led", (0.3, 0.0, 0.0), 0.0, 0.4, emission=(1.0, 0.02, 0.01))

    loft("nose_monocoque", [(2.75, 0.07, 0.24, 0.34, 2.5), (2.2, 0.13, 0.22, 0.44, 2.5),
                            (1.4, 0.24, 0.18, 0.58, 3.0), (0.6, 0.36, 0.14, 0.66, 3.5),
                            (0.1, 0.38, 0.14, 0.68, 3.5)], paint)
    loft("engine_cover", [(-0.35, 0.34, 0.16, 0.66, 3.0), (-0.7, 0.24, 0.18, 0.98, 2.2),
                          (-1.3, 0.16, 0.22, 0.78, 2.2), (-2.05, 0.08, 0.28, 0.48, 2.0)], paint)
    for side in (-1.0, 1.0):
        pod = loft("sidepod", [(0.45, 0.20, 0.26, 0.55, 4.0), (0.1, 0.27, 0.22, 0.58, 3.5),
                               (-0.6, 0.24, 0.16, 0.50, 3.0), (-1.45, 0.10, 0.16, 0.34, 2.5)], paint)
        pod.location.x = side * 0.52
        box("front_endplate", (side * 0.96, 2.72, 0.22), (0.03, 0.55, 0.24), paint)
        box("rear_endplate", (side * 0.52, -2.28, 0.72), (0.03, 0.55, 0.62), paint)
        tube("halo_side", [(side * 0.34, -0.45, 0.72), (side * 0.33, 0.05, 0.93), (0.0, 0.62, 0.92)], 0.035, carbon)
        for y, hub_y in ((1.75, 1.80), (1.15, 1.80)):
            tube("wishbone_front", [(side * 0.2, y, 0.42), (side * 0.76, hub_y, 0.34)], 0.018, carbon)
        for y in (-1.25, -1.85):
            tube("wishbone_rear", [(side * 0.2, y, 0.42), (side * 0.72, -1.70, 0.34)], 0.022, carbon)
        for y, z_width in ((1.80, 0.34), (-1.70, 0.42)):
            cylinder("tyre", (side * 0.82, y, 0.34), 0.34, z_width, rubber, bevel=0.07)
            cylinder("rim", (side * (0.82 + z_width / 2.0 + 0.004), y, 0.34), 0.2, 0.012, metal)
            cylinder("hub", (side * (0.82 + z_width / 2.0 + 0.016), y, 0.34), 0.05, 0.02, carbon)
        tube("arm", [(side * 0.2, -0.3, 0.55), (side * 0.19, 0.08, 0.6), (side * 0.09, 0.3, 0.63)], 0.045, carbon)

    tube("halo_pillar", [(0.0, 0.62, 0.92), (0.0, 0.72, 0.62)], 0.032, carbon)
    box("floor", (0.0, -0.25, 0.12), (1.62, 3.0, 0.05), carbon)
    for i, (y, z, depth) in enumerate(((2.86, 0.13, 0.34), (2.66, 0.20, 0.24), (2.50, 0.27, 0.18))):
        box("front_wing_%d" % i, (0.0, y, z), (1.9, depth, 0.025), carbon if i == 0 else paint, pitch=-0.16 * i)
    box("rear_wing_main", (0.0, -2.24, 0.84), (1.02, 0.36, 0.04), carbon, pitch=-0.16)
    box("drs_flap", (0.0, -2.40, 0.98), (1.02, 0.2, 0.03), paint, pitch=-0.55)
    box("beam_wing", (0.0, -2.2, 0.48), (0.9, 0.18, 0.03), carbon, pitch=-0.2)
    box("rear_pylon", (0.0, -2.15, 0.62), (0.05, 0.18, 0.42), carbon)
    for i in range(-3, 4):
        box("diffuser_fin", (i * 0.2, -2.0, 0.17), (0.02, 0.5, 0.16), carbon, pitch=-0.25)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, radius=0.15, location=(0.0, -0.12, 0.74))
    head = bpy.context.active_object
    head.name = "driver_helmet"
    head.data.materials.append(helmet)
    box("visor", (0.0, 0.015, 0.755), (0.2, 0.04, 0.06), visor, bevel=0.015)
    box("rain_led", (0.0, -2.36, 0.36), (0.11, 0.04, 0.08), led)


def main():
    build()
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True)
    print("APEX24: wrote", OUT)


if __name__ == "__main__":
    main()
