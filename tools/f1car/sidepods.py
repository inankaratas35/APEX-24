"""Sidepods in three team shapes: a rolled inlet lip, a dark duct with the radiator behind
it, an undercut flank and, on some, cooling louvres."""
import math

from .core import spline, superellipse

# (z, x from the centre line, half width, bottom, top, e_top, e_bottom, undercut)
SHAPES = [
    # downwash: high inlet, deep undercut, the top running down to the floor
    [(-0.50, 0.565, 0.236, 0.330, 0.570, 3.6, 4.0, 0.04), (-0.34, 0.575, 0.258, 0.294, 0.592, 3.4, 3.6, 0.30),
     (-0.05, 0.565, 0.268, 0.264, 0.588, 3.0, 3.2, 0.44), (0.42, 0.505, 0.260, 0.208, 0.512, 2.8, 3.0, 0.34),
     (0.92, 0.395, 0.185, 0.168, 0.386, 2.6, 3.0, 0.16), (1.40, 0.292, 0.095, 0.160, 0.296, 2.4, 3.0, 0.02),
     (1.66, 0.245, 0.036, 0.170, 0.250, 2.2, 2.5, 0)],
    # slim: narrow and tall, hugging the engine
    [(-0.50, 0.475, 0.130, 0.270, 0.590, 3.4, 3.4, 0.02), (-0.34, 0.482, 0.146, 0.246, 0.606, 3.2, 3.2, 0.16),
     (-0.05, 0.470, 0.158, 0.232, 0.598, 2.8, 3.0, 0.24), (0.42, 0.425, 0.152, 0.206, 0.552, 2.6, 3.0, 0.18),
     (0.92, 0.350, 0.118, 0.178, 0.466, 2.4, 3.0, 0.08), (1.40, 0.272, 0.078, 0.170, 0.368, 2.4, 3.0, 0.02),
     (1.66, 0.238, 0.034, 0.180, 0.288, 2.2, 2.5, 0)],
    # wide: a square shoulder and a letterbox inlet
    [(-0.50, 0.590, 0.252, 0.368, 0.540, 5.0, 5.0, 0.02), (-0.34, 0.598, 0.272, 0.328, 0.566, 4.6, 4.6, 0.14),
     (-0.05, 0.590, 0.282, 0.288, 0.576, 4.2, 4.0, 0.26), (0.42, 0.540, 0.278, 0.226, 0.556, 3.6, 3.4, 0.28),
     (0.92, 0.430, 0.206, 0.180, 0.470, 3.0, 3.0, 0.14), (1.40, 0.300, 0.104, 0.170, 0.360, 2.6, 3.0, 0.02),
     (1.66, 0.248, 0.038, 0.180, 0.282, 2.2, 2.5, 0)],
]


def build(car):
    lv, ring = car.lv, car.level["ring"]
    for v, shape in enumerate(SHAPES):
        for side, tag in ((-1.0, "l"), (1.0, "r")):
            keys = [(z, side * x, hw, bottom, top, et, eb, uc) for z, x, hw, bottom, top, et, eb, uc in shape]
            paint = car.part("pod_%s_paint" % tag, variant=v, subdiv=True)

            def ring_at(scale, z, key=keys[0]):
                _z, x, hw, bottom, top, et, eb, uc = key
                cy, hy = (bottom + top) * 0.5, (top - bottom) * 0.5
                return [(px, py, z) for px, py in superellipse(x, hw * scale, cy - hy * scale, cy + hy * scale, et, eb, ring, uc, side)]

            body = []
            for k in spline(keys, car.level["span"]):
                z, x, hw, bottom, top, et, eb, uc = k
                body.append([(px, py, z) for px, py in superellipse(x, hw, bottom, top, et, eb, ring, uc, side)])
            # The lip rolls from inside the mouth round to the outer skin.
            paint.loft([ring_at(0.84, -0.496), ring_at(0.93, -0.524)] + body, cap_start=False)
            carbon = car.part("pod_%s_carbon" % tag, variant=v, bevel=0.003)
            carbon.loft([ring_at(0.84, -0.496), ring_at(0.74, -0.40), ring_at(0.66, -0.30)], cap_start=False, flip=True)
            carbon.cap(ring_at(0.66, -0.30), True)
            if lv >= 2:
                continue
            _z, x, hw, bottom, top = keys[0][:5]
            height = (top - bottom) * 0.66
            metal = car.part("pod_%s_metal" % tag, variant=v)
            # The radiator face: thin horizontal fins and two tie bars.
            fins = 9 if lv == 0 else 3
            for k in range(fins):
                y = bottom + (top - bottom) * 0.17 + height * (k + 0.5) / fins
                metal.box((x, y, -0.335), (hw * 1.24, 0.0035, 0.018))
            for dx in (-0.35, 0.35):
                metal.box((x + dx * hw, (bottom + top) * 0.5, -0.33), (0.006, height, 0.012))
            # Vanes on the pod's shoulder.
            at = keys[1]
            for k in range(3):
                z = -0.16 + 0.10 * k
                carbon.tube([(side * (abs(at[1]) - at[2] * 0.20 + 0.01 * k), at[4] - 0.012, z - 0.02),
                             (side * (abs(at[1]) + at[2] * 0.42), at[4] - 0.022 - 0.006 * k, z + 0.06)], 0.012, 0.004)
            if v == 2 or v == 0:
                slots = 6 if v == 2 else 4
                for k in range(slots):
                    z = 0.34 + k * 0.085
                    a = min(range(len(keys)), key=lambda i: abs(keys[i][0] - z))
                    top_here = keys[3][4] + (keys[4][4] - keys[3][4]) * max(0.0, (z - keys[3][0]) / (keys[4][0] - keys[3][0]))
                    carbon.box((side * (abs(keys[a][1]) + 0.01 - 0.012 * k), min(top_here, keys[2][4]) - 0.006, z), (0.17 - 0.012 * k, 0.008, 0.030),
                               rot=(math.radians(-16), side * 0.14, 0))
