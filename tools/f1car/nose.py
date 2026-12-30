"""The nose, in four team shapes, with the pylons and the middle of the front wing under it."""
import math

# (z, cx, half width, bottom, top, e_top, e_bottom, undercut), tip first.
TAIL = (-1.45, 0, 0.232, 0.176, 0.572, 2.8, 4.0, 0)
SHAPES = [
    # needle: long, low and fine
    [(-2.94, 0, 0.016, 0.222, 0.244, 2.0, 2.0, 0), (-2.88, 0, 0.044, 0.207, 0.268, 2.2, 2.4, 0), (-2.66, 0, 0.066, 0.205, 0.314, 2.3, 2.8, 0),
     (-2.32, 0, 0.098, 0.206, 0.392, 2.4, 3.0, 0), (-1.90, 0, 0.158, 0.196, 0.500, 2.6, 3.4, 0), TAIL],
    # broad: a wide flat tip
    [(-2.86, 0, 0.082, 0.212, 0.232, 3.6, 3.6, 0), (-2.80, 0, 0.122, 0.197, 0.262, 3.8, 3.8, 0), (-2.60, 0, 0.122, 0.196, 0.312, 3.2, 3.6, 0),
     (-2.30, 0, 0.138, 0.204, 0.402, 3.0, 3.4, 0), (-1.90, 0, 0.180, 0.196, 0.506, 2.8, 3.6, 0), TAIL],
    # drooped: the tip comes down onto the wing
    [(-2.90, 0, 0.040, 0.124, 0.146, 2.2, 3.0, 0), (-2.82, 0, 0.070, 0.114, 0.188, 2.4, 3.2, 0), (-2.62, 0, 0.082, 0.146, 0.272, 2.4, 3.0, 0),
     (-2.32, 0, 0.108, 0.180, 0.378, 2.5, 3.0, 0), (-1.90, 0, 0.162, 0.190, 0.492, 2.6, 3.4, 0), TAIL],
    # high and short, with a thumb tip
    [(-2.76, 0, 0.022, 0.336, 0.362, 2.0, 2.0, 0), (-2.70, 0, 0.055, 0.314, 0.384, 2.2, 2.2, 0), (-2.54, 0, 0.074, 0.284, 0.404, 2.3, 2.6, 0),
     (-2.26, 0, 0.108, 0.246, 0.442, 2.5, 3.0, 0), (-1.90, 0, 0.166, 0.206, 0.506, 2.7, 3.4, 0), TAIL],
]
# Where each shape's pylons leave the nose: (z at the top, y at the top, half spread).
PYLONS = [(-2.64, 0.245, 0.052), (-2.62, 0.235, 0.080), None, (-2.56, 0.300, 0.058)]


def build(car):
    for v, keys in enumerate(SHAPES):
        paint = car.part("nose_paint", variant=v, subdiv=True)
        paint.body(keys, cap_end=False)
        carbon = car.part("nose_carbon", variant=v, bevel=0.0025)
        top = PYLONS[v]
        for side in (-1.0, 1.0):
            if top is not None:
                z, y, spread = top
                carbon.tube([(side * spread, y + 0.02, z), (side * (spread + 0.010), 0.19, z - 0.09), (side * (spread + 0.018), 0.118, z - 0.17)],
                            0.0075, 0.038)
            elif car.lv < 3:
                # No pylons: two small fences where the tip meets the wing.
                carbon.tube([(side * 0.060, 0.135, -2.86), (side * 0.066, 0.130, -2.66)], 0.004, 0.020)
        # The neutral middle of the main plane.
        carbon.airfoil([(x, -2.875, 0.110, 0.292, math.radians(1.0), 0.050) for x in (-0.085, 0.085)], samples=1)
        if car.lv == 0:
            # Air data probe on the tip and the mounting screws of the crash structure.
            metal = car.part("nose_metal", variant=v)
            tip = keys[0]
            y = (tip[3] + tip[4]) * 0.5
            metal.tube([(0.0, y + 0.004, tip[0] + 0.02), (0.0, y + 0.006, tip[0] - 0.045)], 0.0035)
            for z, x in ((-1.56, 0.19), (-1.72, 0.165)):
                for side in (-1.0, 1.0):
                    metal.stud((side * x, 0.43, z), (side, 0.55, 0.0), 0.006, 0.006)
