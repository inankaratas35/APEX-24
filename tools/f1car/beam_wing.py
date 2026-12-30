"""The two small elements under the rear wing."""
import math

from .rear_wing import span_keys


def build(car):
    carbon = car.part("body_carbon")
    carbon.airfoil(span_keys(2.105, 0.548, 0.165, math.radians(13), 0.070, 0.508, 0.035))
    if car.lv < 2:
        carbon.airfoil(span_keys(2.245, 0.592, 0.095, math.radians(30), 0.070, 0.505, 0.030))
