"""Mirrors: a painted shell with a turn-down lip, the glass towards the driver, two stalks."""


def build(car):
    if car.lv >= 3:
        return
    for side, tag in ((-1.0, "l"), (1.0, "r")):
        mx = side * 0.560
        shell = car.part("pod_%s_mirror_paint" % tag, subdiv=True)
        shell.body([(-0.492, mx, 0.028, 0.728, 0.754, 2.0, 2.0, 0), (-0.468, mx, 0.072, 0.705, 0.776, 2.6, 2.6, 0),
                    (-0.432, mx, 0.092, 0.696, 0.784, 3.6, 3.6, 0), (-0.392, mx, 0.090, 0.698, 0.783, 4.2, 4.2, 0)], cap_end=False)
        stalk = car.part("pod_%s_mirror_carbon" % tag, bevel=0.003)
        # Back plate behind the glass, so nothing is seen through the shell.
        stalk.box((mx, 0.7405, -0.398), (0.168, 0.074, 0.006))
        stalk.tube([(side * 0.330, 0.648, -0.34), (side * 0.430, 0.706, -0.41), (side * 0.505, 0.724, -0.430)], 0.024, 0.007)
        stalk.tube([(side * 0.705, 0.560, -0.40), (side * 0.625, 0.660, -0.43), (side * 0.590, 0.704, -0.43)], 0.020, 0.005)
        glass = car.part("pod_%s_glass" % tag, bevel=0.002)
        glass.box((mx, 0.741, -0.3925), (0.152, 0.060, 0.004))
