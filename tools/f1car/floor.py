"""The floor: the shaped plate, front fences, edge wing, plank and skid blocks."""
from .core import spline

OUTLINE = [(-0.20, -1.22), (-0.36, -1.14), (-0.55, -0.98), (-0.70, -0.80), (-0.785, -0.52), (-0.80, -0.05),
           (-0.79, 0.45), (-0.75, 0.90), (-0.66, 1.22), (-0.52, 1.46), (-0.44, 1.62)]


def build(car):
    lv = car.lv
    carbon = car.part("body_carbon", bevel=0.004)
    left = spline(OUTLINE, car.level["span"])
    carbon.plate(left + [(-x, z) for x, z in reversed(left)], 0.096, 0.122)
    carbon.box((0, 0.079, -0.20), (0.30, 0.030, 3.10))      # the plank
    for side in (-1.0, 1.0):
        carbon.tube([(side * 0.778, 0.150, -0.50), (side * 0.808, 0.172, 0.05), (side * 0.797, 0.178, 0.55),
                     (side * 0.730, 0.148, 1.05)], 0.0065, 0.026)
        if lv < 3:
            for k in range(3):
                z = -1.02 + k * 0.13
                carbon.tube([(side * (0.34 + k * 0.10), 0.122, z), (side * (0.40 + k * 0.11), 0.240 - k * 0.02, z + 0.16),
                             (side * (0.48 + k * 0.12), 0.216 - k * 0.02, z + 0.36)], 0.0032, 0.034)
        if lv >= 2:
            continue
        # Stays that brace the floor edge, and the winglets along it.
        for z in (-0.20, 0.30, 0.80):
            x = 0.778 if z < 0.6 else 0.745
            carbon.tube([(side * (x - 0.06), 0.120, z), (side * x, 0.165, z + 0.01)], 0.004, 0.012)
        for k in range(3 if lv == 0 else 1):
            carbon.box((side * (0.775 - 0.02 * k), 0.140, 0.90 + 0.11 * k), (0.008, 0.050, 0.075), rot=(0, side * 0.25, 0))
    if lv == 0:
        metal = car.part("body_metal", bevel=0.002)
        for z in (-1.45, -0.55, 0.45, 1.15):
            metal.box((0.0, 0.0625, z), (0.11, 0.006, 0.09))      # titanium skid blocks
        for side in (-1.0, 1.0):
            for x, z in ((0.55, -0.90), (0.74, -0.30), (0.74, 0.35), (0.68, 0.90), (0.48, 1.38)):
                metal.stud((side * x, 0.123, z), (0.0, 1.0, 0.0), 0.007, 0.003)
