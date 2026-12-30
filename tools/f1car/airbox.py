"""The roll hoop's air intake above the driver and the T-camera housing on top of it."""
import math


def build(car):
    n = car.level["ring"]
    cover = car.part("cover_paint")

    def oval(r, z, cy=0.895):
        return [(r * math.cos(2 * math.pi * i / n) * 1.05, cy + r * math.sin(2 * math.pi * i / n) * 0.92, z) for i in range(n)]

    # Painted lip rolling into the dark throat.
    cover.loft([oval(0.064, 0.503), oval(0.078, 0.486), oval(0.095, 0.500), oval(0.108, 0.57), oval(0.112, 0.70)], cap_start=False, cap_end=False)
    carbon = car.part("cover_carbon", bevel=0.003)
    carbon.loft([oval(0.064, 0.503), oval(0.052, 0.60), oval(0.045, 0.66)], cap_start=False, cap_end=False, flip=True)
    carbon.cap(oval(0.045, 0.66), True)
    if car.lv >= 3:
        return
    if car.lv < 2:
        carbon.box((0.0, 0.893, 0.56), (0.012, 0.096, 0.030))      # splitter in the mouth
    # T-camera: a mast, the body and two lenses on the cross bar.
    matte = car.part("cover_matte", bevel=0.004)
    matte.body([(0.66, 0, 0.012, 1.000, 1.030, 2.0, 2.0, 0), (0.71, 0, 0.040, 0.998, 1.046, 3.0, 3.0, 0),
                (0.82, 0, 0.032, 0.980, 1.034, 3.0, 3.0, 0)])
    for side in (-1.0, 1.0):
        matte.tube([(side * 0.020, 1.022, 0.74), (side * 0.108, 1.018, 0.745)], 0.017, 0.0065)
    if car.lv == 0:
        glass = car.part("cover_glass")
        for side in (-1.0, 1.0):
            glass.stud((side * 0.112, 1.018, 0.742), (side * 0.2, 0.0, -1.0), 0.008, 0.008)
