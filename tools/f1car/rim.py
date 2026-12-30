"""The 18-inch rim: barrel and lips, ten spokes, and the slotted aero cover over them."""
import math

from .core import RIM_R


def build(car):
    lv = car.lv
    if lv >= 3:
        return
    seg = car.level["wheel"]
    for kind, width in (("front", 0.34), ("rear", 0.44)):
        w = width * 0.5
        rim = car.part(kind + "_rim")
        bright, dark = (1.0, 1.0, 1.0, 1.0), (0.22, 0.22, 0.24, 1.0)
        rim.tint = dark
        # Inner lip, barrel, outer lip with its step.
        rim.revolve([(-w + 0.026, RIM_R), (-w + 0.016, RIM_R + 0.008), (-w + 0.040, RIM_R - 0.018), (w - 0.085, RIM_R - 0.026),
                     (w - 0.030, RIM_R - 0.018), (w - 0.016, RIM_R - 0.004), (w - 0.002, RIM_R + 0.010), (w + 0.006, RIM_R - 0.002),
                     (w - 0.006, RIM_R - 0.010), (w - 0.030, RIM_R - 0.012)], seg)
        # Hub.
        rim.revolve([(w - 0.085, 0.070), (w - 0.050, 0.060), (w - 0.026, 0.050), (w - 0.020, 0.040), (w - 0.020, 0.0)], max(seg // 3, 8))
        spokes = 10 if lv < 2 else 5
        for s in range(spokes):
            a = 2.0 * math.pi * s / spokes

            def at(x, r, da):
                return (x, r * math.cos(a + da), r * math.sin(a + da))

            rim.tube([at(w - 0.070, 0.052, 0.0), at(w - 0.052, 0.130, 0.07), at(w - 0.040, RIM_R - 0.022, 0.12)], 0.012, 0.0065,
                     samples=1 if lv else 4)
        # The cover: a shallow cone from the lip in to the centre, open in five curved slots.
        if lv < 2:
            rim.tint = bright
            rim.revolve([(w - 0.004, RIM_R - 0.006), (w + 0.009, RIM_R - 0.004), (w + 0.009, RIM_R - 0.016), (w - 0.004, RIM_R - 0.018)], seg)
            rim.tint = dark
        sectors = 5
        gap = math.radians(11.0)
        span = 2.0 * math.pi / sectors
        for k in range(sectors):
            start = k * span
            n = max(seg // sectors, 3)
            rim.revolve([(w + 0.000, RIM_R - 0.012), (w - 0.006, 0.178), (w - 0.010, 0.150)], n, start=start, sweep=span)
            rim.revolve([(w - 0.010, 0.150), (w - 0.016, 0.112), (w - 0.022, 0.094)], n, start=start + gap, sweep=span - gap)
            rim.revolve([(w - 0.022, 0.094), (w - 0.024, 0.066)], n, start=start, sweep=span)
            if lv < 2:
                rim.tint = bright
                rim.revolve([(w - 0.008, 0.156), (w - 0.006, 0.150), (w - 0.012, 0.146)], n, start=start + gap, sweep=span - gap)
                rim.tint = dark
