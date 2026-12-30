"""Around the driver: the padded headrest, the carbon rim of the opening and the wind deflector."""

PADDING = (0.035, 0.035, 0.040, 1.0)


def build(car):
    if car.lv >= 3:
        return
    pad = car.part("body_fabric", subdiv=True)
    pad.tint = PADDING
    # The removable headrest: a thick U round the back of the helmet.
    pad.tube([(-0.232, 0.668, 0.02), (-0.236, 0.700, 0.18), (-0.180, 0.722, 0.31), (0.0, 0.730, 0.370),
              (0.180, 0.722, 0.31), (0.236, 0.700, 0.18), (0.232, 0.668, 0.02)], 0.052, 0.038, taper=lambda k: 0.55 + 0.45 * min(1.0, 3.0 * min(k, 1.0 - k)))
    pad.tint = (1.0, 1.0, 1.0, 1.0)
    rim = car.part("body_carbon")
    for side in (-1.0, 1.0):
        rim.tube([(side * 0.205, 0.640, -0.430), (side * 0.252, 0.668, -0.250), (side * 0.268, 0.662, -0.040),
                  (side * 0.258, 0.688, 0.150), (side * 0.232, 0.706, 0.300)], 0.016, 0.012)
    rim.tube([(-0.205, 0.642, -0.430), (0.0, 0.668, -0.455), (0.205, 0.642, -0.430)], 0.014, 0.011)
    if car.lv < 2:
        # Wind deflector ahead of the opening.
        rim.tube([(-0.150, 0.662, -0.475), (0.0, 0.700, -0.505), (0.150, 0.662, -0.475)], 0.004, 0.022)
    if car.lv == 0:
        metal = car.part("body_metal")
        for side in (-1.0, 1.0):
            metal.stud((side * 0.205, 0.752, 0.300), (side * 0.2, 1.0, 0.15), 0.008, 0.006)
