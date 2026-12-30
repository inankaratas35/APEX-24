"""The survival cell: monocoque skin, cockpit walls, bulkheads and what hides under them."""


def build(car):
    paint = car.part("body_paint", subdiv=True)
    paint.body([(-1.45, 0, 0.232, 0.176, 0.572, 2.8, 4.0, 0), (-1.05, 0, 0.292, 0.150, 0.618, 3.0, 4.5, 0),
                (-0.70, 0, 0.345, 0.140, 0.655, 3.2, 4.5, 0), (-0.45, 0, 0.372, 0.140, 0.672, 3.2, 4.5, 0),
                (-0.39, 0, 0.368, 0.142, 0.655, 3.0, 4.5, 0)], cap_start=False)
    for side in (-1.0, 1.0):
        # Cockpit walls, rising into the headrest shoulders.
        paint.body([(-0.54, side * 0.262, 0.072, 0.160, 0.618, 2.6, 4.0, 0), (-0.38, side * 0.291, 0.078, 0.146, 0.655, 2.6, 4.0, 0),
                    (-0.05, side * 0.318, 0.084, 0.150, 0.640, 2.6, 4.0, 0), (0.22, side * 0.318, 0.090, 0.150, 0.672, 2.4, 4.0, 0),
                    (0.44, side * 0.262, 0.092, 0.160, 0.700, 2.4, 4.0, 0), (0.62, side * 0.150, 0.070, 0.175, 0.660, 2.4, 3.0, 0)])
    carbon = car.part("body_carbon", bevel=0.006)
    carbon.box((0, 0.375, -0.405), (0.46, 0.42, 0.03))
    carbon.box((0, 0.165, 0.08), (0.56, 0.05, 0.92))
    carbon.box((0, 0.40, 0.50), (0.42, 0.44, 0.04), rot=(-0.25, 0, 0))
    # Engine block, gearbox and the rear crash structure under the cover.
    carbon.body([(0.55, 0, 0.19, 0.14, 0.52, 3.0, 3.0, 0), (1.20, 0, 0.14, 0.17, 0.46, 3.0, 3.0, 0),
                 (1.95, 0, 0.11, 0.22, 0.45, 3.0, 3.0, 0), (2.36, 0, 0.055, 0.30, 0.42, 2.5, 2.5, 0)])
