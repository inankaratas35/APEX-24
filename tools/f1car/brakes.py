"""Carbon disc (two faces joined by vanes, on a titanium bell) and the six-piston caliper."""
import math


def build(car):
    lv = car.lv
    if lv >= 3:
        return
    for kind, width in (("front", 0.34), ("rear", 0.44)):
        w = width * 0.5
        seg = max(car.level["wheel"] // 2, 12)
        disc = car.part(kind + "_disc")
        x0, x1 = w - 0.142, w - 0.108
        for a, b in ((x0, x0 + 0.010), (x1 - 0.010, x1)):
            disc.revolve([(a, 0.104), (a, 0.172), (b, 0.172), (b, 0.104), (a, 0.104)], seg)
        if lv == 0:
            for k in range(48):
                a = 2.0 * math.pi * k / 48
                disc.box(((x0 + x1) * 0.5, 0.152 * math.cos(a), 0.152 * math.sin(a)), (x1 - x0 - 0.018, 0.040, 0.0045), rot=(a, 0, 0),
                         color=(0.45, 0.45, 0.45, 1))
            for k in range(36):
                a = 2.0 * math.pi * k / 36
                disc.box((x1 + 0.0012, (0.152 + 0.010 * (k % 2)) * math.cos(a), (0.152 + 0.010 * (k % 2)) * math.sin(a)), (0.0025, 0.009, 0.009),
                         rot=(a, 0, 0), color=(0.12, 0.12, 0.12, 1))
        disc.revolve([(x1, 0.104), (x1 + 0.016, 0.085), (x1 + 0.022, 0.050), (x1 + 0.022, 0.030)], seg, color=(0.8, 0.8, 0.85, 1))
        caliper = car.part(kind + "_caliper", bevel=0.007)
        rings = []
        steps = 12 if lv == 0 else 3
        for i in range(steps + 1):
            a = math.radians(48.0 + 84.0 * i / steps)
            swell = 0.010 * math.sin(math.pi * i / steps)
            rings.append([(x, r * math.cos(a), r * math.sin(a)) for x, r in
                          ((x0 - 0.016, 0.120), (x1 + 0.012, 0.120), (x1 + 0.012, 0.184 + swell), (x0 - 0.016, 0.184 + swell))])
        caliper.loft(rings, flip=True)
        if lv == 0:
            for i in range(3):
                a = math.radians(62.0 + 28.0 * i)
                caliper.stud((x1 + 0.014, 0.156 * math.cos(a), 0.156 * math.sin(a)), (1.0, 0.0, 0.0), 0.017, 0.010)
