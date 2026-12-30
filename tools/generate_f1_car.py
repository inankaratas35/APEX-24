"""APEX 24 open-wheel car, modelled in Blender from code.

Run:  blender --background --factory-startup --python tools/generate_f1_car.py
      (add `-- --no-bake` to rebuild the meshes only, while shaping a part)

Writes assets/models/car/car_{0,1,2,3}.glb (player, near, mid, far) and
assets/models/car/car_maps.png.  The parts themselves are in tools/f1car/, one module
each; object names are the mesh keys the game asks for.
"""
import os
import sys

import bpy

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
sys.dont_write_bytecode = True

from f1car import PARTS                                     # noqa: E402
from f1car.bake import bake                                  # noqa: E402
from f1car.core import ATLAS_MAP, LEVELS, SHAPED, Car        # noqa: E402

OUT = os.path.join(os.path.dirname(TOOLS), "assets", "models", "car")


def build_car(lv):
    car = Car(lv)
    for module in PARTS:
        module.build(car)
    return car.parts


def export(lv, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    known = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    wanted = {"filepath": os.path.join(OUT, "car_%d.glb" % lv), "export_format": "GLB", "use_selection": True,
              "export_apply": True, "export_yup": True, "export_texcoords": True, "export_normals": True,
              "export_tangents": False, "export_materials": "NONE", "export_vertex_color": "ACTIVE",
              "export_active_vertex_color_when_no_material": True, "export_animations": False, "export_skins": False,
              "export_morph": False}
    bpy.ops.export_scene.gltf(**{k: v for k, v in wanted.items() if k in known})


def triangles(objects):
    """One car of the first shape: two of each wheel part and arm, one helmet pattern."""
    graph = bpy.context.evaluated_depsgraph_get()
    total, counts = 0, {}
    for o in objects:
        mesh = o.evaluated_get(graph).to_mesh()
        mesh.calc_loop_triangles()
        counts[o.name] = len(mesh.loop_triangles)
        o.evaluated_get(graph).to_mesh_clear()
    for name, count in counts.items():
        times = 2 if name.startswith(("front_", "rear_", "arm_")) else 1
        if name.startswith("helmet_trim") and not name.endswith("_0"):
            times = 0
        head, _, tail = name.rpartition("_v")
        if head and tail.isdigit() and int(tail) != 0:
            times = 0
        total += count * times
    return total, counts


def main():
    os.makedirs(OUT, exist_ok=True)
    skip_bake = "--no-bake" in sys.argv
    # Level 0 decides where everything sits in the texture, so it is laid out first.
    build_car(0)
    ATLAS_MAP.pack()
    for lv in range(len(LEVELS)):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        parts = build_car(lv)
        collection = bpy.context.scene.collection
        objects, variants = [], {}
        for name, p in parts.items():
            if not p.faces:
                continue
            obj = p.build(collection)
            obj["baked"] = bool(p.baked)
            objects.append(obj)
            variants[obj.name] = p.variant
        total, counts = triangles(objects)
        print("level %d: %d triangles a car, %d objects" % (lv, total, len(objects)))
        if lv == 0:
            print("  ", " ".join("%s=%d" % kv for kv in sorted(counts.items(), key=lambda kv: -kv[1])))
            if not skip_bake:
                bake(objects, variants, OUT)
        export(lv, objects)
    print("written to", OUT)


main()
