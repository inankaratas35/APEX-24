"""Brake ducts, in the wheel's frame (+x outboard, the right-hand wheel): the drum inside
the rim, the forward scoop and its turning vanes.  They steer with the wheel but do not spin."""
import math

from .core import RIM_R


def build(car):
    lv = car.lv
    if lv >= 3:
        return
    for kind, width in (("front", 0.34), ("rear", 0.44)):
        w = width * 0.5
        duct = car.part(kind + "_duct", bevel=0.004)
        seg = max(car.level["wheel"] // 3, 8)
        inner = -w - 0.035
        duct.revolve([(inner, 0.080), (inner, 0.176), (inner + 0.012, 0.194), (w - 0.200, 0.196), (w - 0.188, 0.180)], seg)
        duct.revolve([(inner, 0.0), (inner, 0.080)], seg)
        # The scoop, mouth forward (-z).
        duct.body([(-0.205, inner + 0.006, 0.026, -0.070, 0.090, 4.0, 4.0, 0), (-0.130, inner + 0.010, 0.030, -0.085, 0.105, 4.0, 4.0, 0),
                   (-0.030, inner + 0.012, 0.022, -0.090, 0.095, 3.0, 3.0, 0)], cap_start=False, samples=2 if lv == 0 else 1)
        duct.body([(-0.190, inner + 0.006, 0.020, -0.060, 0.080, 4.0, 4.0, 0), (-0.206, inner + 0.006, 0.024, -0.068, 0.088, 4.0, 4.0, 0)],
                  cap_end=False, samples=1)
        if lv < 2:
            for k in range(3):
                a = math.radians(-50.0 + 50.0 * k)
                duct.box((inner - 0.012, (RIM_R - 0.075) * math.cos(a + math.pi), (RIM_R - 0.075) * math.sin(a + math.pi)),
                         (0.022, 0.008, 0.070), rot=(a, 0, 0))
