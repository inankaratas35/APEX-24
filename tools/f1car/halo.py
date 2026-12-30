"""The halo: one smooth hoop, the front pylon, its fairing skin and the mounting bolts."""

HOOP = [(0.255, 0.500, 0.490), (0.348, 0.735, 0.350), (0.352, 0.872, 0.115), (0.292, 0.918, -0.215), (0.165, 0.921, -0.450)]


def build(car):
    halo = car.part("halo")
    halo.tube([(-x, y, z) for x, y, z in HOOP] + [(0.0, 0.915, -0.550)] + HOOP[::-1], 0.028, 0.023,
              taper=lambda k: 1.0 + 0.30 * max(0.0, 1.0 - min(k, 1.0 - k) * 10.0))
    halo.tube([(0.0, 0.915, -0.545), (0.0, 0.830, -0.605), (0.0, 0.715, -0.655), (0.0, 0.615, -0.712)],
              0.014, 0.036, taper=lambda k: 1.0 + 0.7 * max(0.0, k - 0.70) * 3.0)
    if car.lv < 2:
        # Aerodynamic lip along the top of the hoop.
        halo.tube([(-x * 1.02, y + 0.026, z) for x, y, z in HOOP[2:]] + [(0.0, 0.942, -0.570)]
                  + [(x * 1.02, y + 0.026, z) for x, y, z in HOOP[2:]][::-1], 0.022, 0.0035)
    if car.lv == 0:
        metal = car.part("halo_metal")
        for side in (-1.0, 1.0):
            metal.stud((side * 0.268, 0.545, 0.475), (side, 0.6, 0.3), 0.012, 0.012)
            metal.stud((side * 0.300, 0.610, 0.430), (side, 0.6, 0.3), 0.012, 0.012)
            metal.stud((side * 0.028, 0.640, -0.722), (side * 0.3, 0.2, -1.0), 0.009, 0.010)
