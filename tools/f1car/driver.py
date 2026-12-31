"""The driver: the helmet and the gloves that are part of the car model, and the shapes of
the body that tools/generate_driver.py turns into the skinned suit.

The gloves belong to the steering wheel, so the hands can never leave it.  The arms are one
surface with the torso, bound to a skeleton the game poses to reach those gloves."""
import math

from mathutils import Vector

# The same numbers as scripts/car/car_visual.gd; tools/model_test.gd holds them together.
SHOULDER = (0.185, 0.590, 0.235)          # mirrored for the left arm
WRIST = (0.150, -0.034, 0.085)            # where the glove ends, in the wheel's own frame
HELM_AT, HELM_TILT = (0.0, 0.68, -0.31), -0.25
UPPER_ARM, FORE_ARM = 0.32, 0.31
BIND_POLE = (1.6, -1.0, 0.0)              # elbows well out while the mesh is built
HEAD_SIZE = (0.122, 0.131, 0.141)

GLOVE = (0.075, 0.075, 0.090, 1.0)
STITCH = (0.42, 0.43, 0.47, 1.0)
STRAP = (0.17, 0.17, 0.20, 1.0)


# ---------------------------------------------------------------- body

def wrist_at(side):
    """The wrist in car coordinates with the wheel straight."""
    x, y, z = WRIST
    c, s = math.cos(HELM_TILT), math.sin(HELM_TILT)
    return Vector((side * x, HELM_AT[1] + y * c - z * s, HELM_AT[2] + y * s + z * c))


def arm_joints(side, pole=BIND_POLE):
    """Shoulder, elbow and wrist by two-bone reach, the elbow towards `pole`."""
    shoulder = Vector((side * SHOULDER[0], SHOULDER[1], SHOULDER[2]))
    wrist = wrist_at(side)
    reach = wrist - shoulder
    d = min(reach.length, UPPER_ARM + FORE_ARM - 0.001)
    way = reach.normalized()
    along = (UPPER_ARM ** 2 - FORE_ARM ** 2 + d * d) / (2.0 * d)
    out = math.sqrt(max(UPPER_ARM ** 2 - along * along, 0.0))
    bend = Vector((side * pole[0], pole[1], pole[2]))
    bend = (bend - way * bend.dot(way)).normalized()
    return shoulder, shoulder + way * along + bend * out, shoulder + way * d


# Torso sections up the reclined spine: (point, half width, half depth).
SPINE = [((0.0, 0.215, 0.030), 0.150, 0.095), ((0.0, 0.265, 0.095), 0.162, 0.112), ((0.0, 0.345, 0.150), 0.142, 0.100),
         ((0.0, 0.440, 0.195), 0.165, 0.112), ((0.0, 0.525, 0.228), 0.190, 0.118), ((0.0, 0.585, 0.240), 0.190, 0.100),
         ((0.0, 0.625, 0.235), 0.120, 0.072), ((0.0, 0.662, 0.220), 0.052, 0.050)]


def limbs():
    """Every round part of the body as (path, radii): radii are (across, deep) at each point."""
    out = [([p for p, _, _ in SPINE], [(w, d) for _, w, d in SPINE])]
    for side in (-1.0, 1.0):
        shoulder, elbow, wrist = arm_joints(side)
        upper = elbow - shoulder
        fore = wrist - elbow
        out.append(([(side * 0.040, 0.615, 0.232), (side * 0.125, 0.610, 0.236), tuple(shoulder + Vector((0.0, -0.006, 0.0)))],
                    [(0.052, 0.052), (0.062, 0.060), (0.062, 0.062)]))
        out.append(([tuple(shoulder), tuple(shoulder + upper * 0.35), tuple(shoulder + upper * 0.70), tuple(elbow)],
                    [(0.064, 0.064), (0.053, 0.055), (0.044, 0.045), (0.045, 0.045)]))
        out.append(([tuple(elbow), tuple(elbow + fore * 0.28), tuple(elbow + fore * 0.68), tuple(wrist), tuple(wrist + fore.normalized() * 0.012)],
                    [(0.045, 0.045), (0.047, 0.044), (0.036, 0.034), (0.029, 0.028), (0.026, 0.025)]))
        # Thighs running forward under the wheel, out of sight past the knees.
        out.append(([(side * 0.085, 0.230, 0.040), (side * 0.100, 0.270, -0.160), (side * 0.108, 0.335, -0.350), (side * 0.100, 0.305, -0.480)],
                    [(0.088, 0.088), (0.072, 0.072), (0.058, 0.060), (0.050, 0.050)]))
    return out


# ---------------------------------------------------------------- helmet and gloves

def _shell(d):
    """The crown of a full-face helmet: chin bar forward, a swelling at the back, flat sides."""
    x, y, z = d
    chin = max(0.0, -z) * min(1.0, max(0.0, -y - 0.05) * 2.2)
    rear = max(0.0, z) * max(0.0, 1.0 - abs(y - 0.22) * 2.4)
    crown = max(0.0, y - 0.72)
    under = max(0.0, -y - 0.55)
    return 1.0 + 0.17 * chin + 0.085 * rear - 0.07 * crown - 0.20 * under - 0.055 * x * x


def _head_point(lat, lon, k=1.0):
    la, lo = math.radians(lat), math.radians(lon)
    d = (math.cos(la) * math.sin(lo), math.sin(la), -math.cos(la) * math.cos(lo))
    r = _shell(d) * k
    return (d[0] * HEAD_SIZE[0] * r, d[1] * HEAD_SIZE[1] * r, d[2] * HEAD_SIZE[2] * r)


# The window the visor sits in, degrees: a squared oval.
WINDOW_LAT, WINDOW_HIGH, WINDOW_WIDE = 4.0, 19.0, 82.0


def _in_window(lat, lon):
    lon = (lon + 180.0) % 360.0 - 180.0
    return (abs(lon) / WINDOW_WIDE) ** 6 + (abs(lat - WINDOW_LAT) / WINDOW_HIGH) ** 4 < 1.0


def _window_edge(k, scale=1.0):
    ring = []
    for i in range(k + 1):
        a = 2.0 * math.pi * i / k
        c, s = math.cos(a), math.sin(a)
        ring.append(_head_point(WINDOW_LAT + WINDOW_HIGH * scale * math.copysign(abs(s) ** 0.5, s),
                                WINDOW_WIDE * scale * math.copysign(abs(c) ** (1.0 / 3.0), c), 1.006))
    return ring


def helmet(car):
    """About its own centre."""
    lv = car.lv
    if lv >= 3:
        car.part("helmet").ellipsoid((0, 0, 0), (0.122, 0.132, 0.142), 5, 8)
        return
    rows, cols = (52, 96) if lv == 0 else ((12, 22) if lv == 1 else (7, 12))
    low = -60.0
    shell, visor = car.part("helmet"), car.part("helmet_visor")
    grid = []
    for r in range(rows + 1):
        lat = low + (90.0 - low) * r / rows
        grid.append([(lat, 360.0 * c / cols) for c in range(cols)])
    ids = [[shell.vert(_head_point(lat, lon)) for lat, lon in row] for row in grid]
    inner = [[visor.vert(_head_point(lat, lon, 0.984)) for lat, lon in row] for row in grid]
    for r in range(rows):
        for c in range(cols):
            d = (c + 1) % cols
            lat = (grid[r][c][0] + grid[r + 1][c][0]) * 0.5
            lon = 360.0 * (c + 0.5) / cols
            uv = [(c / cols, r / rows), (c / cols, (r + 1) / rows), ((c + 1) / cols, (r + 1) / rows), ((c + 1) / cols, r / rows)]
            if _in_window(lat, lon):
                visor.face([inner[r][c], inner[r + 1][c], inner[r + 1][d], inner[r][d]], uv)
            else:
                shell.face([ids[r][c], ids[r + 1][c], ids[r + 1][d], ids[r][d]], uv)
    # The neck opening, closed in the dark.
    visor.face([visor.vert(_head_point(low, 360.0 * c / cols, 0.97)) for c in range(cols)], [(0.5, 0.5)] * cols)
    if lv >= 2:
        for k in range(4):
            car.part("helmet_trim_%d" % k).ellipsoid((0, 0, 0), tuple(s * 1.012 for s in HEAD_SIZE), 2, 8, lat=(34.0, 52.0), lon=(0.0, 360.0), shape=_shell)
        return
    # The rubber seal round the window and the padded edge of the neck.
    visor.tube(_window_edge(56 if lv == 0 else 20), 0.0042, samples=1, sides=8 if lv == 0 else 4)
    visor.tube([_head_point(low + 1.0, 360.0 * i / 24, 1.0) for i in range(25)], 0.008, samples=1, sides=8 if lv == 0 else 4)
    for side in (-1.0, 1.0):
        pivot = _head_point(3.0, side * (WINDOW_WIDE + 5.0), 1.0)
        out = (pivot[0] / HEAD_SIZE[0] ** 2, pivot[1] / HEAD_SIZE[1] ** 2, pivot[2] / HEAD_SIZE[2] ** 2)
        visor.stud(pivot, out, 0.017, 0.010)
        shell.stud(tuple(p * 1.03 for p in pivot), out, 0.008, 0.008)
    # Vent slots in the chin bar and on the crown, the intake scoop and the rear spoiler lip.
    for lon in (-17.0, 0.0, 17.0):
        visor.tube([_head_point(-31.0, lon - 5.0, 1.008), _head_point(-31.5, lon, 1.012), _head_point(-31.0, lon + 5.0, 1.008)], 0.0034, 0.0026)
    for side in (-1.0, 1.0):
        visor.tube([_head_point(62.0, side * 24.0, 1.006), _head_point(69.0, side * 31.0, 1.006), _head_point(75.0, side * 42.0, 1.006)], 0.0045, 0.0022)
        visor.tube([_head_point(-12.0, side * 122.0, 1.006), _head_point(-20.0, side * 134.0, 1.008)], 0.0055, 0.0026)
    shell.tube([_head_point(50.0, 0.0, 1.0), _head_point(62.0, 0.0, 1.05), _head_point(75.0, 0.0, 1.015)], 0.020, 0.009,
               taper=lambda k: 0.45 + 0.55 * math.sin(math.pi * (0.15 + 0.7 * k)))
    visor.tube([_head_point(49.0, -5.0, 1.022), _head_point(50.0, 0.0, 1.032), _head_point(49.0, 5.0, 1.022)], 0.0035, 0.004)
    shell.tube([_head_point(22.0, lon, 1.028 if abs(lon - 180.0) < 20.0 else 1.012) for lon in (128.0, 148.0, 165.0, 180.0, 195.0, 212.0, 232.0)],
               0.012, 0.0045)
    # Four patterns in the second colour: crest, double band, side flashes, twin fins.
    # Every one also carries the chin flash and the strip along the top of the visor.
    seg = 72 if lv == 0 else 14

    def patch(part, lat, lon, rows_, cols_, k=1.008):
        part.ellipsoid((0, 0, 0), tuple(s * k for s in HEAD_SIZE), rows_, cols_, lat=lat, lon=lon, shape=_shell)

    for k in range(4):
        trim = car.part("helmet_trim_%d" % k)
        patch(trim, (-47.0, -37.0), (-62.0, 62.0), 3, max(seg // 3, 6))
        patch(trim, (WINDOW_LAT + WINDOW_HIGH + 2.0, WINDOW_LAT + WINDOW_HIGH + 9.0), (-66.0, 66.0), 3, max(seg // 3, 6), 1.010)
    trim = car.part("helmet_trim_0")
    patch(trim, (62.0, 90.0), (-13.0, 13.0), 10 if lv == 0 else 3, 8 if lv == 0 else 3, 1.011)
    patch(trim, (-18.0, 90.0), (167.0, 193.0), 24 if lv == 0 else 6, 8 if lv == 0 else 3, 1.011)
    trim = car.part("helmet_trim_1")
    for lat in (38.0, 56.0):
        patch(trim, (lat, lat + 9.0), (0.0, 360.0), 3, seg, 1.010)
    trim = car.part("helmet_trim_2")
    for lon in (68.0, 252.0):
        patch(trim, (26.0, 58.0), (lon, lon + 40.0), 10 if lv == 0 else 3, 14 if lv == 0 else 4, 1.012)
        patch(trim, (-30.0, -16.0), (lon + 30.0, lon + 64.0), 5 if lv == 0 else 2, 12 if lv == 0 else 4, 1.012)
    trim = car.part("helmet_trim_3")
    for side in (-1.0, 1.0):
        trim.tube([_head_point(46.0, side * 30.0, 1.0), _head_point(70.0, side * 62.0, 1.05), _head_point(52.0, side * 140.0, 1.0)], 0.008, 0.016)


def gloves(car):
    """In the wheel's own frame, closed round its grips."""
    if car.lv >= 2:
        return
    fine = car.lv == 0
    glove = car.part("helm_gloves")
    sides = 12 if fine else 5
    for side in (-1.0, 1.0):
        def at(x, y, z):
            return (side * x, y, z)

        def finger(path, thick, tip):
            glove.tube(path, thick, color=GLOVE, taper=lambda k: 1.0 - (1.0 - tip) * k, sides=sides, samples=4 if fine else 1)
            end, before = Vector(path[-1]), Vector(path[-2])
            glove.ellipsoid(tuple(end), (thick * tip,) * 3, 5, sides, color=GLOVE)
            return end, before

        glove.tint = GLOVE
        # The palm, from the wrist to the knuckles, behind the grip.
        glove.tube([at(0.150, -0.033, 0.058), at(0.156, -0.022, 0.040), at(0.166, -0.008, 0.024), at(0.170, -0.004, 0.010)],
                   0.022, 0.040, samples=3 if fine else 1, sides=sides + 4 if fine else sides,
                   taper=lambda k: 0.86 + 0.20 * math.sin(math.pi * min(k * 1.3, 1.0)))
        for i, (y, reach) in enumerate(((0.024, 1.0), (0.004, 1.03), (-0.016, 1.0), (-0.035, 0.88))):
            thick = 0.0105 if i < 3 else 0.0093
            glove.ellipsoid(at(0.170, y, 0.010), (0.0122, 0.0108, 0.0122), 6, sides, color=GLOVE)
            path = [at(0.169, y, 0.012), at(0.171, y, -0.010), at(0.159, y - 0.002, -0.028 * reach),
                    at(0.139, y - 0.003, -0.029 * reach), at(0.126, y - 0.003, -0.019 * reach)]
            finger(path, thick, 0.82)
            if fine:
                # The seam down the back of the finger.
                glove.tube([at(0.1795, y, 0.012), at(0.1815, y, -0.011), at(0.165, y - 0.002, -0.0372 * reach),
                            at(0.139, y - 0.003, -0.0388 * reach)], 0.0009, color=STITCH, sides=4, samples=4)
        glove.ellipsoid(at(0.146, 0.018, 0.034), (0.017, 0.022, 0.015), 6, sides, color=GLOVE)
        finger([at(0.148, 0.012, 0.038), at(0.133, 0.038, 0.031), at(0.116, 0.044, 0.024), at(0.101, 0.038, 0.021)], 0.0128, 0.78)
        # Gauntlet cuff over the end of the sleeve, with its strap and piping.
        glove.tube([at(0.151, -0.029, 0.046), at(0.150, -0.034, 0.080), at(0.150, -0.037, 0.112)], 0.030, color=GLOVE, sides=sides + 4,
                   taper=lambda k: 0.93 + 0.19 * k, samples=3 if fine else 1)
        if fine:
            for z, k, color in ((0.066, 1.02, STRAP), (0.074, 1.05, STRAP), (0.112, 1.13, STITCH)):
                ring = [(side * 0.150 + math.cos(a) * 0.030 * k, -0.033 - (z - 0.046) * 0.11 + math.sin(a) * 0.030 * k, z)
                        for a in (2.0 * math.pi * j / 20 for j in range(21))]
                glove.tube(ring, 0.0028 if color == STRAP else 0.0016, color=color, sides=6, samples=1)
            glove.tube([at(0.170, -0.008, 0.038), at(0.178, -0.006, 0.020), at(0.181, -0.004, 0.006)], 0.0009, color=STITCH, sides=4, samples=4)
        glove.tint = (1.0, 1.0, 1.0, 1.0)


def build(car):
    gloves(car)
    helmet(car)
