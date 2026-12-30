"""Wishbones, push and pull rods, track rods and uprights, one object set per corner so
each can follow its own wheel."""
from .core import FRONT_Z, REAR_Z


def build(car):
    for side, tag in ((-1.0, "l"), (1.0, "r")):
        front = car.part("susp_f%s_carbon" % tag, bevel=0.003)
        for z in (FRONT_Z - 0.28, FRONT_Z + 0.30):
            front.tube([(side * 0.17, 0.455, z), (side * 0.640, 0.440, FRONT_Z)], 0.030, 0.0075)
            front.tube([(side * 0.15, 0.225, z), (side * 0.640, 0.232, FRONT_Z)], 0.030, 0.0075)
        front.tube([(side * 0.60, 0.248, FRONT_Z - 0.01), (side * 0.19, 0.525, FRONT_Z + 0.02)], 0.015, 0.011)
        front.tube([(side * 0.20, 0.34, FRONT_Z - 0.16), (side * 0.63, 0.33, FRONT_Z - 0.11)], 0.018, 0.0065)
        rear = car.part("susp_r%s_carbon" % tag, bevel=0.003)
        for z in (REAR_Z - 0.40, REAR_Z + 0.22):
            rear.tube([(side * 0.14, 0.445, z), (side * 0.565, 0.425, REAR_Z)], 0.034, 0.0085)
            rear.tube([(side * 0.14, 0.225, z), (side * 0.565, 0.240, REAR_Z)], 0.034, 0.0085)
        rear.tube([(side * 0.54, 0.255, REAR_Z), (side * 0.17, 0.50, REAR_Z - 0.08)], 0.017, 0.012)
        rear.tube([(side * 0.12, 0.34, REAR_Z), (side * 0.58, 0.34, REAR_Z)], 0.021, 0.021)      # drive shaft
        if car.lv >= 2:
            continue
        for corner, z, x in (("f", FRONT_Z, 0.642), ("r", REAR_Z, 0.566)):
            metal = car.part("susp_%s%s_metal" % (corner, tag), bevel=0.006)
            metal.box((side * x, 0.335, z), (0.036, 0.255, 0.075))      # upright
            for y in (0.232, 0.438):
                metal.stud((side * (x - 0.012), y, z), (0.0, 0.0, 1.0), 0.016, 0.070)
            # Wheel tether anchor and brake line.
            line = car.part("susp_%s%s_carbon" % (corner, tag))
            line.tube([(side * 0.19, 0.41, z + 0.05), (side * 0.42, 0.385, z + 0.06), (side * (x - 0.02), 0.40, z + 0.02)], 0.0055)
