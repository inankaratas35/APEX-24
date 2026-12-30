"""The 18-inch tyre: bead, bulging sidewall, rounded shoulder and a very slightly crowned
tread.  Sidewall stripe and lettering are drawn by the game's tyre shader at these radii."""
from .core import RIM_R, WHEEL_R, spline


def build(car):
    lv = car.lv
    for kind, width in (("front", 0.34), ("rear", 0.44)):
        w = width * 0.5
        half = [(-w + 0.028, RIM_R), (-w + 0.008, RIM_R + 0.004), (-w - 0.004, RIM_R + 0.020), (-w - 0.012, 0.278),
                (-w - 0.010, 0.300), (-w + 0.002, 0.320), (-w + 0.018, 0.3315), (-w + 0.040, 0.3375), (-w + 0.075, WHEEL_R - 0.0008),
                (-w * 0.35, WHEEL_R)]
        profile = half + [(-x, r) for x, r in reversed(half)]
        tyre = car.part(kind + "_tyre")
        tyre.revolve(spline(profile, car.level["profile"]) if lv < 2 else profile[::3] + [profile[-1]], car.level["wheel"])
        if lv == 0:
            # Raised bead rings on both sidewalls.
            for x, sign in ((-w - 0.0095, -1.0), (w + 0.0095, 1.0)):
                tyre.revolve([(x, 0.262), (x + sign * 0.0035, 0.265), (x, 0.268)] if sign > 0 else [(x, 0.268), (x - 0.0035, 0.265), (x, 0.262)],
                             car.level["wheel"])
