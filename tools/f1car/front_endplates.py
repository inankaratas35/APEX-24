"""Front wing tips in four team shapes: thin curved endplates on a carbon footplate."""
from .core import spline

# Rows along the car: (z, bottom, top, x, outward flare at the foot, roll of the top edge inboard)
SHAPES = [
    # classic: a rounded upright
    [(-2.965, 0.090, 0.128, 0.966, 0.004, 0.000), (-2.89, 0.076, 0.228, 0.970, 0.016, 0.004), (-2.76, 0.074, 0.326, 0.976, 0.024, 0.008),
     (-2.58, 0.078, 0.366, 0.972, 0.022, 0.010), (-2.42, 0.094, 0.360, 0.960, 0.012, 0.008), (-2.34, 0.150, 0.298, 0.952, 0.004, 0.002)],
    # blade: low and swept, rising to the back
    [(-2.955, 0.088, 0.112, 0.962, 0.006, 0.000), (-2.87, 0.074, 0.150, 0.968, 0.026, 0.000), (-2.70, 0.072, 0.190, 0.974, 0.034, 0.000),
     (-2.52, 0.076, 0.246, 0.972, 0.030, 0.002), (-2.38, 0.090, 0.320, 0.958, 0.018, 0.004), (-2.31, 0.180, 0.322, 0.950, 0.006, 0.002)],
    # tall: a square shoulder
    [(-2.968, 0.092, 0.205, 0.964, 0.004, 0.000), (-2.93, 0.078, 0.362, 0.970, 0.010, 0.002), (-2.80, 0.074, 0.398, 0.976, 0.016, 0.004),
     (-2.56, 0.078, 0.402, 0.974, 0.016, 0.004), (-2.42, 0.092, 0.396, 0.964, 0.010, 0.002), (-2.36, 0.160, 0.356, 0.956, 0.004, 0.000)],
    # rolled: the top edge turns in over the flaps
    [(-2.962, 0.090, 0.130, 0.968, 0.004, 0.004), (-2.88, 0.076, 0.200, 0.974, 0.014, 0.024), (-2.74, 0.074, 0.262, 0.980, 0.022, 0.052),
     (-2.56, 0.078, 0.310, 0.978, 0.018, 0.066), (-2.42, 0.094, 0.338, 0.966, 0.010, 0.048), (-2.33, 0.160, 0.318, 0.954, 0.004, 0.012)],
]


def build(car):
    steps = max(car.level["ring"] // 4, 3)
    for v, keys in enumerate(SHAPES):
        for side, tag in ((-1.0, "l"), (1.0, "r")):
            paint = car.part("fw_%s_plate_paint" % tag, variant=v)
            sections = []
            for z, lo, hi, x, flare, roll in spline(keys, car.level["span"]):
                row = []
                for i in range(steps + 1):
                    t = i / steps
                    out = x + flare * (1.0 - t) ** 2 - roll * max(0.0, t - 0.6) ** 2 / 0.16
                    row.append((side * (out + 0.005), lo + (hi - lo) * t, z))
                sections.append(row)
            paint.shell(sections, 0.010)
            carbon = car.part("fw_%s_plate_carbon" % tag, variant=v, bevel=0.0018)
            # The footplate, turned out at its outer edge.
            foot = [(side * (x + flare - 0.110), z) for z, _lo, _hi, x, flare, _r in keys]
            foot += [(side * (x + flare + 0.022), z) for z, _lo, _hi, x, flare, _r in reversed(keys)]
            carbon.plate(foot, 0.070, 0.078)
            if car.lv < 2:
                # The strake along the outside.
                carbon.tube([(side * (keys[1][3] + keys[1][4] + 0.012), 0.150, keys[1][0]), (side * (keys[3][3] + 0.022), 0.172, keys[3][0]),
                             (side * (keys[4][3] + 0.020), 0.196, keys[4][0])], 0.0045, 0.012)
            if car.lv == 0:
                metal = car.part("fw_%s_plate_metal" % tag, variant=v)
                for k in (1, 2, 4):
                    z, lo, hi, x, flare, _roll = keys[k]
                    metal.stud((side * (x + flare * 0.55 + 0.006), lo + (hi - lo) * 0.22, z + 0.02), (side, 0.0, 0.0), 0.0055, 0.004)
