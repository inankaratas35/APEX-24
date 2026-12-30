"""The titanium tailpipe with its two wastegate pipes and heat shield."""


def build(car):
    lv = car.lv
    if lv >= 3:
        return
    metal = car.part("body_metal")
    sides = car.level["tube"]

    def pipe(x, y, z0, z1, r):
        def ring(radius, z):
            import math
            return [(x + radius * math.cos(2 * math.pi * i / sides), y + radius * math.sin(2 * math.pi * i / sides), z) for i in range(sides)]
        # Outer wall, the lip, then the inside seen from behind.
        metal.loft([ring(r, z0), ring(r, z1 - 0.012), ring(r * 1.06, z1), ring(r * 0.86, z1), ring(r * 0.84, z1 - 0.09)], cap_start=False, cap_end=False)
        car.part("body_carbon").cap(ring(r * 0.84, z1 - 0.09), False)

    pipe(0.0, 0.462, 1.98, 2.455, 0.056)
    if lv < 2:
        for side in (-1.0, 1.0):
            pipe(side * 0.082, 0.486, 2.02, 2.425, 0.018)
        metal.tube([(-0.11, 0.405, 2.20), (0.0, 0.385, 2.20), (0.11, 0.405, 2.20)], 0.004, 0.055)      # heat shield
