"""The shark fin: a thin swept blade with a rounded leading edge."""
from .core import spline

# (z, bottom, top)
ROWS = [(0.98, 0.880, 0.940), (1.25, 0.760, 0.932), (1.55, 0.650, 0.916), (1.90, 0.520, 0.892), (2.12, 0.462, 0.780)]


def build(car):
    cover = car.part("cover_paint")
    fin = []
    for z, lo, hi in spline(ROWS, car.level["span"]):
        fin.append([(-0.006, lo, z), (0.006, lo, z), (0.0045, hi - 0.006, z), (0.0, hi, z), (-0.0045, hi - 0.006, z)])
    cover.loft(fin)
    if car.lv < 2:
        carbon = car.part("cover_carbon")
        carbon.tube([(0.0, 0.938, 0.99), (0.0, 0.926, 1.40), (0.0, 0.910, 1.62), (0.0, 0.892, 1.90)], 0.0075, 0.005)
