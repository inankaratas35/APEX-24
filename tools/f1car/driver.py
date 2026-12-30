"""The driver: suit, belts, HANS collar, helmet with visor, gloves and two-part arms.

The arms are separate meshes a metre long along -z; the game stretches each between the
shoulder, the elbow and the hand, so the hands stay on the wheel as it turns."""

# The fabric is dyed the team's colour by the game; these are multiplied into it.
SUIT = (0.55, 0.55, 0.55, 1.0)
BELT = (0.020, 0.020, 0.024, 1.0)


def torso(car):
    suit = car.part("body_fabric", subdiv=True)
    suit.tint = SUIT
    suit.body([(0.04, 0, 0.170, 0.280, 0.575, 2.5, 2.5, 0), (0.18, 0, 0.212, 0.285, 0.630, 2.4, 2.5, 0),
               (0.30, 0, 0.222, 0.290, 0.655, 2.4, 2.5, 0), (0.42, 0, 0.196, 0.290, 0.660, 2.5, 2.5, 0)])
    for side in (-1.0, 1.0):
        suit.ellipsoid((side * 0.180, 0.585, 0.24), (0.072, 0.066, 0.085), 8, 14)
    suit.tint = (1.0, 1.0, 1.0, 1.0)
    if car.lv >= 2:
        return
    belts = car.part("body_fabric")
    belts.tint = BELT
    for side in (-1.0, 1.0):
        # Shoulder straps over the HANS legs down to the buckle.
        belts.tube([(side * 0.088, 0.668, 0.285), (side * 0.092, 0.652, 0.140), (side * 0.070, 0.610, 0.070), (side * 0.028, 0.580, 0.040)],
                   0.023, 0.005, samples=4)
        belts.tube([(side * 0.200, 0.500, 0.060), (side * 0.120, 0.580, 0.048), (side * 0.030, 0.582, 0.038)], 0.008, 0.024, samples=4)
    belts.tint = (1.0, 1.0, 1.0, 1.0)
    if car.lv == 0:
        metal = car.part("body_metal", bevel=0.003)
        metal.stud((0.0, 0.584, 0.036), (0.0, 0.35, -1.0), 0.030, 0.018)
        metal.stud((0.0, 0.595, 0.022), (0.0, 0.35, -1.0), 0.012, 0.010)


def hans(car):
    if car.lv >= 2:
        return
    carbon = car.part("body_carbon")
    carbon.tube([(-0.098, 0.664, 0.155), (-0.104, 0.690, 0.270), (-0.070, 0.712, 0.322), (0.0, 0.716, 0.335),
                 (0.070, 0.712, 0.322), (0.104, 0.690, 0.270), (0.098, 0.664, 0.155)], 0.024, 0.010)


def helmet(car):
    """About its own centre."""
    lv = car.lv
    if lv >= 3:
        car.part("helmet").ellipsoid((0, 0, 0), (0.122, 0.132, 0.142), 5, 8)
        return
    rows, cols = (40, 72) if lv == 0 else ((8, 16) if lv == 1 else (6, 12))

    def shell(d):
        chin = max(0.0, -d[2]) * max(0.0, -d[1])
        back = max(0.0, d[2]) * max(0.0, 1.0 - abs(d[1] - 0.20) * 2.6)
        crown = max(0.0, d[1] - 0.6)
        return 1.0 + 0.19 * chin + 0.09 * back - 0.06 * crown - 0.13 * max(0.0, -d[1] - 0.55) - 0.05 * d[0] * d[0]

    size = (0.122, 0.131, 0.141)

    def over(k):
        return tuple(s * k for s in size)

    skin = car.part("helmet", subdiv=False)
    skin.ellipsoid((0, 0, 0), size, rows, cols, shape=shell)
    visor = car.part("helmet_visor")
    visor.ellipsoid((0, 0, 0), over(1.020), max(rows // 3, 2), max(cols // 2, 6), lat=(-12.0, 19.0), lon=(-84.0, 84.0), shape=shell)
    # The dark neck roll the shell sits on, and the sun strip over the visor.
    visor.ellipsoid((0, 0, 0), over(1.012), 3, cols, lat=(-62.0, -44.0), shape=shell)
    visor.ellipsoid((0, 0, 0), over(1.026), 2, max(cols // 2, 6), lat=(19.0, 26.0), lon=(-62.0, 62.0), shape=shell)
    if lv < 2:
        # Visor pivots, the chin vent, the crown intake and the rear spoiler lip.
        for side in (-1.0, 1.0):
            visor.stud((side * 0.122, 0.004, -0.028), (side, 0.0, -0.1), 0.015, 0.008)
        visor.tube([(-0.040, -0.074, -0.138), (0.0, -0.070, -0.149), (0.040, -0.074, -0.138)], 0.006, 0.0045)
        skin.tube([(-0.088, 0.040, 0.112), (-0.048, 0.046, 0.144), (0.0, 0.048, 0.154), (0.048, 0.046, 0.144), (0.088, 0.040, 0.112)],
                  0.016, 0.0055)
    if lv >= 2:
        return
    # Four patterns in the second colour: crest, double band, side flashes, twin fins.
    # Every one also carries the chin flash.
    for k in range(4):
        trim = car.part("helmet_trim_%d" % k)
        trim.ellipsoid((0, 0, 0), over(1.010), 4, max(cols // 3, 6), lat=(-42.0, -16.0), lon=(-58.0, 58.0), shape=shell)
    trim = car.part("helmet_trim_0")
    trim.ellipsoid((0, 0, 0), over(1.012), rows, 3, lat=(30.0, 90.0), lon=(-14.0, 14.0), shape=shell)
    trim.ellipsoid((0, 0, 0), over(1.012), rows, 3, lat=(-20.0, 90.0), lon=(166.0, 194.0), shape=shell)
    trim = car.part("helmet_trim_1")
    for lat in (30.0, 50.0):
        trim.ellipsoid((0, 0, 0), over(1.012), 2, cols, lat=(lat, lat + 11.0), shape=shell)
    trim = car.part("helmet_trim_2")
    for lon in (70.0, 254.0):
        trim.ellipsoid((0, 0, 0), over(1.014), rows // 2, 8, lat=(22.0, 62.0), lon=(lon, lon + 36.0), shape=shell)
    trim = car.part("helmet_trim_3")
    for side in (-1.0, 1.0):
        trim.tube([(side * 0.052, 0.116, -0.050), (side * 0.066, 0.132, 0.028), (side * 0.068, 0.106, 0.108)], 0.008, 0.019)


def gloves(car):
    if car.lv >= 2:
        return
    glove = car.part("helm_gloves", subdiv=True)
    for side in (-1.0, 1.0):
        rows, cols = max(car.level["tube"] // 2, 4), car.level["tube"]
        glove.ellipsoid((side * 0.148, -0.006, 0.014), (0.032, 0.046, 0.036), rows, cols)
        # Four fingers wrapped round the grip and the thumb over the top.
        for k in range(4):
            y = 0.026 - k * 0.021
            glove.tube([(side * 0.163, y, 0.020), (side * 0.168, y, -0.008), (side * 0.146, y, -0.026), (side * 0.124, y, -0.018)], 0.0098, samples=3)
        glove.tube([(side * 0.140, 0.030, 0.032), (side * 0.118, 0.044, 0.022), (side * 0.098, 0.036, 0.006)], 0.0125)
        glove.tube([(side * 0.148, -0.030, 0.030), (side * 0.146, -0.048, 0.056)], 0.027)      # cuff


def arms(car):
    if car.lv >= 2:
        return
    for key, thick, thin in (("arm_upper", 0.056, 0.042), ("arm_fore", 0.042, 0.029)):
        arm = car.part(key, subdiv=True)
        arm.tint = SUIT
        arm.tube([(0, 0, 0.0), (0, 0, -0.22), (0, 0, -0.55), (0, 0, -0.85), (0, 0, -1.0)], thick,
                 taper=lambda k: 1.0 - (1.0 - thin / thick) * k + 0.10 * max(0.0, 1.0 - abs(k - 0.25) * 5.0), samples=3)
        arm.tint = (1.0, 1.0, 1.0, 1.0)


def build(car):
    if car.lv < 3:
        torso(car)
        hans(car)
        gloves(car)
        arms(car)
    helmet(car)
