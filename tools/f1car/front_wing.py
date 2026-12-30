"""The four-element front wing, a half per side, with its flap adjusters and slot braces."""
import math

# (z leading edge inboard, z outboard, y inboard, y outboard, chord in, chord out, angle in, angle out, thickness, inner end)
MAIN = (-2.875, -2.780, 0.110, 0.126, 0.292, 0.250, 1.0, 7.0, 0.050, 0.080)
FLAPS = [
    (-2.672, -2.566, 0.152, 0.190, 0.182, 0.168, 11.0, 19.0, 0.060, 0.100),
    (-2.548, -2.448, 0.200, 0.250, 0.140, 0.136, 21.0, 31.0, 0.062, 0.130),
    (-2.452, -2.352, 0.250, 0.310, 0.106, 0.112, 32.0, 42.0, 0.064, 0.165),
]


def element(mesh, side, spec, **kw):
    z0, z1, y0, y1, c0, c1, a0, a1, thick, inner = spec
    keys = []
    for t, sweep in ((0.0, 0.0), (0.30, 0.16), (0.60, 0.40), (0.82, 0.70), (0.95, 0.92), (1.0, 1.0)):
        x = side * (inner + (0.966 - inner) * t)
        keys.append((x, z0 + (z1 - z0) * sweep, y0 + (y1 - y0) * sweep ** 1.6, c0 + (c1 - c0) * t,
                     math.radians(a0 + (a1 - a0) * t), thick))
    mesh.airfoil(keys, **kw)


def build(car):
    lv = car.lv
    for side, tag in ((-1.0, "l"), (1.0, "r")):
        element(car.part("fw_%s_carbon" % tag), side, MAIN)
        # Bare carbon underneath, the team's colour only on the upper flap, as they are built.
        for k, flap in enumerate(FLAPS):
            if k == 1 and lv >= 2:
                continue
            element(car.part("fw_%s_%s" % (tag, "paint" if k == len(FLAPS) - 1 else "carbon")), side, flap)
        if lv >= 2:
            continue
        # Small spacers that hold the slot gaps open.
        carbon = car.part("fw_%s_carbon" % tag)
        for y, z in ((0.172, -2.545), (0.228, -2.445)):
            carbon.tube([(side * 0.52, y - 0.012, z - 0.022), (side * 0.52, y + 0.012, z + 0.010)], 0.0022, 0.006)
        if lv == 0:
            metal = car.part("fw_%s_metal" % tag, bevel=0.002)
            # Flap angle adjuster and its screws.
            metal.box((side * 0.22, 0.268, -2.425), (0.030, 0.010, 0.050), rot=(math.radians(30), 0, 0))
            for x in (0.34, 0.66, 0.90):
                metal.stud((side * x, 0.196, -2.62), (0.0, 1.0, -0.35), 0.006, 0.004)
