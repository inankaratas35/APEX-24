"""The engine cover and its cooling gills."""
import math

SECTIONS = [(0.30, 0, 0.335, 0.160, 0.645, 3.0, 4.0, 0), (0.44, 0, 0.252, 0.170, 0.700, 2.8, 4.0, 0),
            (0.54, 0, 0.190, 0.175, 0.875, 2.3, 4.0, 0), (0.66, 0, 0.168, 0.180, 0.995, 2.1, 3.5, 0),
            (0.95, 0, 0.166, 0.200, 0.925, 2.1, 3.0, 0), (1.30, 0, 0.138, 0.220, 0.785, 2.2, 3.0, 0),
            (1.70, 0, 0.096, 0.250, 0.618, 2.2, 2.5, 0), (2.06, 0, 0.066, 0.285, 0.500, 2.0, 2.0, 0)]


def build(car):
    cover = car.part("cover_paint", subdiv=True)
    cover.body(SECTIONS, cap_start=True, cap_end=False)
    carbon = car.part("cover_carbon", bevel=0.003)
    # The open tail the hot air leaves by.
    carbon.body([(1.96, 0, 0.060, 0.292, 0.492, 2.0, 2.0, 0), (2.05, 0, 0.058, 0.290, 0.490, 2.0, 2.0, 0)], cap_start=True, cap_end=False, samples=1)
    if car.lv >= 2:
        return
    for side in (-1.0, 1.0):
        # Gills: angled slots, each with a lifted leading edge.
        for k in range(7 if car.lv == 0 else 3):
            z = 0.92 + k * 0.095
            x = 0.166 - max(0.0, z - 0.95) * 0.082
            y = 0.545 - max(0.0, z - 0.95) * 0.11
            carbon.box((side * (x + 0.001), y, z), (0.010, 0.080, 0.028), rot=(0.55, side * 0.085, 0))
            if car.lv == 0:
                cover.box((side * (x + 0.007), y + 0.012, z - 0.022), (0.007, 0.070, 0.010), rot=(0.55, side * 0.085, 0))
    if car.lv == 0:
        metal = car.part("cover_metal")
        for side in (-1.0, 1.0):
            for z, y, x in ((0.60, 0.42, 0.212), (0.86, 0.40, 0.178), (1.20, 0.40, 0.150), (1.58, 0.40, 0.114)):
                metal.stud((side * x, y, z), (side, 0.15, 0.0), 0.007, 0.004)
