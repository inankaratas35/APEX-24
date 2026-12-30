"""The steering wheel, about its own centre: x right, y up, +z towards the driver."""
from .core import spline


def build(car):
    if car.lv >= 3:
        return
    lv = car.lv
    helm = car.part("helm", bevel=0.006)
    half = spline([(-0.070, -0.066), (-0.112, -0.074), (-0.142, -0.060), (-0.152, -0.010), (-0.146, 0.052),
                   (-0.122, 0.070), (-0.098, 0.062), (-0.070, 0.064)], max(car.level["span"] - 1, 1))
    rim = half + [(-x, y) for x, y in reversed(half)]
    back = [(x, y, -0.016) for x, y in rim]
    face = [(x, y, 0.016) for x, y in rim]
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(rim, rim[1:] + rim[:1]))
    helm.loft([back, face], flip=area < 0.0)
    for side in (-1.0, 1.0):
        # The moulded grips and the gear and clutch paddles behind them.
        helm.tube([(side * 0.135, 0.048, 0.0), (side * 0.152, -0.005, 0.005), (side * 0.140, -0.058, 0.0)], 0.021)
        helm.box((side * 0.094, 0.006, -0.032), (0.056, 0.058, 0.006), rot=(0, side * 0.12, 0))
        helm.box((side * 0.088, -0.052, -0.034), (0.050, 0.030, 0.006), rot=(0, side * 0.12, 0))
    if lv >= 2:
        return
    screen = car.part("helm_screen", bevel=0.002)
    screen.box((0.0, -0.006, 0.0175), (0.104, 0.062, 0.004))
    buttons = car.part("helm_buttons")
    colors = [(0.9, 0.12, 0.1, 1), (0.1, 0.45, 0.95, 1), (0.15, 0.8, 0.25, 1), (0.95, 0.75, 0.05, 1),
              (0.9, 0.9, 0.92, 1), (0.95, 0.4, 0.05, 1)]
    spots = [(-0.090, 0.028), (-0.114, -0.002), (-0.084, -0.038), (0.090, 0.028), (0.114, -0.002), (0.084, -0.038)]
    for (x, y), color in zip(spots, colors):
        buttons.ellipsoid((x, y, 0.017), (0.0095, 0.0095, 0.008), 6, max(car.level["tube"], 6), color=color)
    for k, x in enumerate((-0.038, 0.0, 0.038)):
        # Rotary dials with a coloured pointer.
        buttons.tube([(x, -0.054, 0.014), (x, -0.054, 0.030)], 0.0125, color=(0.16, 0.16, 0.18, 1))
        buttons.box((x, -0.0475, 0.031), (0.0035, 0.012, 0.002), color=colors[k])
    helm.tube([(0.0, -0.004, -0.016), (0.0, -0.004, -0.085)], 0.022)      # column and quick release
