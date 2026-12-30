"""The diffuser: a rising tunnel with strakes and a lip along its trailing edge."""
import math

from .core import spline


def build(car):
    diffuser = car.part("floor_carbon", bevel=0.003)
    n = max(car.level["ring"] // 2, 4)
    rings = []
    for z, half, y, arch in spline([(1.55, 0.44, 0.108, 0.006), (1.80, 0.48, 0.135, 0.030), (2.02, 0.52, 0.200, 0.055), (2.26, 0.54, 0.305, 0.070)],
                                   car.level["span"]):
        top = [(half * (2.0 * i / n - 1.0), y + 0.012 + arch * math.sin(math.pi * i / n), z) for i in range(n + 1)]
        bottom = [(x, yy - 0.020, z) for x, yy, z in top]
        rings.append(bottom + top[::-1])
    diffuser.loft(rings)
    for k in (-3, -2, -1, 1, 2, 3) if car.lv < 3 else (-2, 2):
        x = k * 0.158
        diffuser.tube([(x, 0.11, 1.66), (x * 1.04, 0.125, 1.90), (x * 1.09, 0.185, 2.10), (x * 1.13, 0.285, 2.27)], 0.005, 0.046)
    if car.lv < 2:
        diffuser.tube([(-0.54, 0.318, 2.262), (-0.27, 0.368, 2.262), (0.0, 0.388, 2.262), (0.27, 0.368, 2.262), (0.54, 0.318, 2.262)], 0.004, 0.012)
