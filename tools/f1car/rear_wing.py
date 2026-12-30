"""The rear wing: main plane, thin curved endplates with louvres, the swan-neck pylon,
the DRS flap (built about its hinge) with its actuator pod and push link."""
import math

from .core import spline

# Endplate outline along the car: (z, bottom, top)
PLATE = [(2.015, 0.640, 0.700), (2.040, 0.520, 0.925), (2.11, 0.445, 1.005), (2.24, 0.425, 1.048),
         (2.38, 0.440, 1.068), (2.49, 0.520, 1.060), (2.525, 0.640, 0.995)]


def span_keys(zf, y, chord, angle, thick, half=0.522, droop=0.022):
    return [(x * half, zf, y - droop * (1.0 - x * x), chord, angle, thick) for x in (-1.0, -0.66, -0.33, 0.0, 0.33, 0.66, 1.0)]


def build(car):
    lv = car.lv
    carbon = car.part("rw_carbon")
    carbon.airfoil(span_keys(2.055, 0.862, 0.265, math.radians(11), 0.080))
    paint = car.part("rw_paint")
    steps = max(car.level["ring"] // 3, 3)
    for side in (-1.0, 1.0):
        sections = []
        for z, lo, hi in spline(PLATE, car.level["span"]):
            row = []
            for i in range(steps + 1):
                t = i / steps
                # The lower half waists inwards under the main plane.
                x = 0.536 - 0.028 * max(0.0, 0.45 - t) / 0.45
                row.append((side * x, lo + (hi - lo) * t, z))
            sections.append(row)
        paint.shell(sections, 0.011)
        if lv < 2:
            for k in range(4):
                carbon.box((side * 0.536, 0.985 - 0.028 * k, 2.20 + 0.045 * k), (0.004, 0.008, 0.090), rot=(0.30, 0, 0))
    # Swan neck: up from the gearbox and over to hang the main plane from above.
    carbon.tube([(0.0, 0.405, 2.075), (0.0, 0.640, 2.030), (0.0, 0.860, 2.035), (0.0, 0.905, 2.105), (0.0, 0.872, 2.170)], 0.011, 0.030)
    if lv < 3:
        metal = car.part("rw_metal", bevel=0.004)
        metal.body([(2.130, 0, 0.012, 0.884, 0.906, 2.0, 2.0, 0), (2.175, 0, 0.028, 0.878, 0.920, 2.4, 2.4, 0),
                    (2.245, 0, 0.020, 0.884, 0.912, 2.4, 2.4, 0)])      # DRS actuator pod
        if lv == 0:
            for side in (-1.0, 1.0):
                for z, y in ((2.12, 0.50), (2.44, 0.56), (2.44, 1.00)):
                    metal.stud((side * 0.537, y, z), (side, 0.0, 0.0), 0.0065, 0.004)

    # The flap: leading edge at the hinge.
    flap = car.part("flap_paint")
    flap.airfoil(span_keys(0.0, 0.0, 0.205, 0.0, 0.075, 0.518, 0.012))
    if lv < 2:
        flap_carbon = car.part("flap_carbon")
        flap_carbon.tube([(-0.517, 0.016, 0.205), (0.0, 0.004, 0.205), (0.517, 0.016, 0.205)], 0.003, 0.008)      # gurney
        link = car.part("drs_link")
        link.tube([(0, 0, 0.0), (0, 0, -1.0)], 0.007, 0.007)
