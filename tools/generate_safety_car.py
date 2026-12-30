"""APEX 24 Safety Car: an original two-seat coupe with a light bar.

Run:  blender --background --factory-startup --python tools/generate_safety_car.py

Writes assets/models/safety/safety_car.glb.  The wheels are not in it: the game borrows the
racing car's.  Object names end in the material the game gives them.
"""
import math
import os
import sys

import bpy

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
sys.dont_write_bytecode = True

from f1car.core import Car        # noqa: E402

OUT = os.path.join(os.path.dirname(TOOLS), "assets", "models", "safety")
AXLES = (-1.38, 1.34)      # front and rear, metres
TRACK = 0.82


def build(car):
    body = car.part("sc_shell")
    # (z, x, half width, bottom, top, top squareness, bottom squareness, undercut)
    body.body([(-2.36, 0, 0.46, 0.26, 0.44, 3.0, 3.0, 0), (-2.24, 0, 0.66, 0.20, 0.56, 3.2, 4.0, 0),
               (-1.85, 0, 0.72, 0.18, 0.68, 3.4, 5.0, 0), (-1.20, 0, 0.70, 0.18, 0.76, 3.0, 5.0, 0),
               (-0.55, 0, 0.82, 0.18, 0.84, 3.2, 5.0, 0), (0.30, 0, 0.88, 0.18, 0.82, 3.4, 5.0, 0),
               (0.90, 0, 0.76, 0.19, 0.86, 3.0, 5.0, 0), (1.60, 0, 0.72, 0.22, 0.88, 3.2, 4.0, 0),
               (2.10, 0, 0.76, 0.30, 0.86, 3.6, 4.0, 0), (2.30, 0, 0.66, 0.40, 0.78, 3.0, 3.0, 0)])
    glass = car.part("sc_glass")
    glass.body([(-0.72, 0, 0.56, 0.74, 0.84, 2.6, 4.0, 0), (-0.30, 0, 0.60, 0.74, 1.08, 2.6, 4.0, 0),
                (0.10, 0, 0.60, 0.74, 1.22, 2.6, 4.0, 0), (0.60, 0, 0.58, 0.74, 1.22, 2.6, 4.0, 0),
                (1.05, 0, 0.52, 0.76, 1.08, 2.6, 4.0, 0), (1.45, 0, 0.44, 0.78, 0.90, 2.6, 4.0, 0)])
    roof = car.part("sc_shell")
    roof.body([(0.02, 0, 0.42, 1.17, 1.235, 3.0, 2.0, 0), (0.20, 0, 0.50, 1.19, 1.255, 3.0, 2.0, 0),
               (0.55, 0, 0.49, 1.19, 1.255, 3.0, 2.0, 0), (0.80, 0, 0.40, 1.14, 1.205, 3.0, 2.0, 0)])
    trim = car.part("sc_trim")
    for side in (-1.0, 1.0):
        # Pillars, side skirts, mirrors.
        trim.tube([(side * 0.55, 0.84, -0.66), (side * 0.52, 1.10, -0.22), (side * 0.47, 1.23, 0.10)], 0.028, 0.028)
        trim.tube([(side * 0.56, 0.84, 1.20), (side * 0.50, 1.10, 0.95), (side * 0.45, 1.22, 0.66)], 0.055, 0.035)
        trim.tube([(side * 0.80, 0.22, -0.95), (side * 0.90, 0.21, 0.0), (side * 0.80, 0.23, 0.90)], 0.07, 0.055)
        trim.tube([(side * 0.62, 0.88, -0.52), (side * 0.90, 0.95, -0.46)], 0.018, 0.018)
        car.part("sc_shell").ellipsoid((side * 0.96, 0.97, -0.45), (0.11, 0.062, 0.075), 10, 16)
        # Arches over the wheels.
        for z in AXLES:
            arch = car.part("sc_shell")
            x0, x1 = side * 0.62, side * 0.99
            if side < 0.0:
                x0, x1 = x1, x0
            arch.revolve([(x0, 0.375), (x0, 0.445), (x1 - 0.05, 0.455), (x1, 0.425), (x1 - 0.01, 0.385), (x0, 0.375)],
                         28, cy=0.34, cz=z, start=-1.62, sweep=3.24)
            car.part("sc_trim").box((side * 0.66, 0.36, z), (0.10, 0.44, 0.80))      # the dark well
    # Splitter, diffuser, rear wing.
    trim.plate([(-0.80, -2.42), (-0.86, -1.95), (0.86, -1.95), (0.80, -2.42)], 0.13, 0.17)
    trim.plate([(-0.66, 1.85), (-0.72, 2.40), (0.72, 2.40), (0.66, 1.85)], 0.24, 0.30)
    for side in (-1.0, 1.0):
        trim.box((side * 0.42, 0.97, 2.02), (0.03, 0.26, 0.14))
        trim.box((side * 0.82, 1.10, 2.08), (0.02, 0.16, 0.34))
    trim.airfoil([(-0.82, 1.93, 1.10, 0.30, math.radians(9), 0.10), (0.0, 1.93, 1.11, 0.30, math.radians(9), 0.10),
                  (0.82, 1.93, 1.10, 0.30, math.radians(9), 0.10)])
    # Intakes, grille, lamps.
    dark = car.part("sc_dark")
    dark.box((0.0, 0.34, -2.335), (0.62, 0.14, 0.06))
    for side in (-1.0, 1.0):
        dark.box((side * 0.56, 0.32, -2.27), (0.20, 0.10, 0.08), rot=(0.0, side * 0.35, 0.0))
        dark.box((side * 0.877, 0.50, 0.55), (0.03, 0.20, 0.34))
        car.part("sc_headlight").ellipsoid((side * 0.50, 0.55, -2.20), (0.14, 0.045, 0.07), 8, 16)
        car.part("sc_taillight").box((side * 0.44, 0.69, 2.305), (0.30, 0.05, 0.03))
    for side in (-1.0, 1.0):
        dark.tube([(side * 0.34, 0.30, 2.24), (side * 0.34, 0.30, 2.42)], 0.065, 0.055)
    # The light bar: a dark base and an amber lamp at each end, green between them.
    trim.box((0.0, 1.285, 0.34), (0.98, 0.05, 0.20))
    for side, tag in ((-1.0, "l"), (1.0, "r")):
        car.part("sc_lamp_%s" % tag).ellipsoid((side * 0.34, 1.325, 0.34), (0.16, 0.055, 0.085), 8, 20, lat=(0.0, 90.0))
    car.part("sc_lamp_green").ellipsoid((0.0, 1.318, 0.34), (0.10, 0.040, 0.075), 8, 16, lat=(0.0, 90.0))


def main():
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    car = Car(0)
    build(car)
    objects = [part.build(bpy.context.scene.collection) for part in car.parts.values() if part.faces]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    known = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    wanted = {"filepath": os.path.join(OUT, "safety_car.glb"), "export_format": "GLB", "use_selection": True,
              "export_apply": True, "export_yup": True, "export_normals": True, "export_materials": "NONE",
              "export_animations": False}
    bpy.ops.export_scene.gltf(**{k: v for k, v in wanted.items() if k in known})
    print("safety car:", " ".join(sorted(o.name for o in objects)))


main()
