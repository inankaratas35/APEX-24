"""Aerials and sensors: blade antennas, the timing pod and the camera pimples on the nose."""


def build(car):
    if car.lv >= 2:
        return
    carbon = car.part("body_carbon")
    for z, h in ((-1.20, 0.052), (-0.86, 0.040)):
        top = 0.597 if z < -1.0 else 0.636
        carbon.tube([(0.0, top, z), (0.0, top + h, z + 0.028)], 0.003, 0.012)
    matte = car.part("body_matte", bevel=0.004)
    matte.box((0.0, 0.648, -0.62), (0.050, 0.022, 0.085))      # timing transponder dome
    for side in (-1.0, 1.0):
        matte.body([(-1.38, side * 0.196, 0.010, 0.505, 0.522, 2.0, 2.0, 0), (-1.32, side * 0.212, 0.020, 0.500, 0.532, 2.4, 2.4, 0),
                    (-1.22, side * 0.222, 0.014, 0.502, 0.526, 2.4, 2.4, 0)])      # nose camera pods
    if car.lv == 0:
        metal = car.part("body_metal")
        metal.tube([(0.035, 0.665, -0.52), (0.035, 0.760, -0.50)], 0.0025)
        for x in (-0.12, 0.12):
            metal.stud((x, 0.632, -0.86), (x, 1.0, 0.0), 0.008, 0.004)
