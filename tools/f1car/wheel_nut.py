"""The single centre-lock nut: a hex flange, the drive collar and the retaining pin."""
import math


def build(car):
    lv = car.lv
    if lv >= 3:
        return
    for kind, width in (("front", 0.34), ("rear", 0.44)):
        w = width * 0.5
        nut = car.part(kind + "_nut", bevel=0.003)
        nut.revolve([(w - 0.022, 0.050), (w - 0.006, 0.048), (w - 0.002, 0.040)], 6)
        nut.revolve([(w - 0.002, 0.040), (w + 0.010, 0.034), (w + 0.012, 0.026), (w - 0.006, 0.022), (w - 0.006, 0.0)], max(car.level["wheel"] // 4, 6))
        if lv == 0:
            for k in range(6):
                a = 2.0 * math.pi * k / 6
                nut.box((w - 0.001, 0.0425 * math.cos(a), 0.0425 * math.sin(a)), (0.008, 0.010, 0.010), rot=(a, 0, 0))
            nut.stud((w + 0.004, 0.0, 0.0), (1.0, 0.0, 0.0), 0.009, 0.010, color=(0.3, 0.3, 0.3, 1))
