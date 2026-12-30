"""Turns the centrelines of bacinger/f1-circuits (MIT, see THIRD_PARTY.md) into data/circuits.gd.

    git clone --depth 1 https://github.com/bacinger/f1-circuits <dir>
    python tools/import_circuits.py <dir> [--report]

Each line is projected to metres (x east, z south), smoothed, scaled to the official length
and given a hand-made height profile: the source has no elevation or road width.
"""
import json
import math
import os
import sys

# Distances along the lap are metres from the start line, in the racing direction.
#   source   file in circuits/       reverse  the file runs against the racing direction
#   start    metres along the file's own order (after reversing) where the start line is
#   height   (distance, metres) keyframes, closed round the lap
CIRCUITS = {
    # Ste Devote, the climb past the casino, down to the hairpin and the harbour.
    "monte_azur": {"source": "mc-1929", "start": 2420.0, "height": [
        (0, 7), (215, 8), (480, 28), (700, 42), (880, 44), (1000, 40), (1140, 31), (1270, 21),
        (1380, 12), (1520, 5), (1900, 4), (2150, 3), (2700, 3), (3000, 5)]},
    "schwarzwald": {"source": "de-1932", "height": [(0, 4), (900, 6), (2070, 3), (2900, 7), (3800, 6)]},
    "al_sahra": {"source": "bh-2002", "height": [(0, 6), (550, 4), (1350, 14), (2070, 6), (2560, 11), (3600, 4), (4750, 8)]},
    # Climbs through the esses, dips under the back straight (2320 m), bridge over it (4690 m).
    "kyoto": {"source": "jp-1962", "height": [
        (0, 14), (550, 8), (1500, 18), (2050, 9), (2320, 4), (2660, 9), (2950, 13), (3650, 12),
        (4300, 10), (4560, 11), (4690, 12), (4820, 11), (5200, 14)]},
    "alps": {"source": "at-1969", "height": [
        (0, 4), (310, 14), (800, 32), (1250, 48), (1700, 40), (2040, 35), (2520, 22), (2850, 19),
        (3600, 11), (3850, 6), (4100, 3)]},
    "strada": {"source": "it-1922", "height": [(0, 4), (1000, 5), (2200, 10), (2600, 12), (3700, 4), (4900, 6)]},
    "neo_tokyo": {"source": "sg-2008", "reverse": True, "height": [(0, 3), (1600, 5), (2900, 3), (4000, 6)]},
    # The steep climb into turn one, then the fall into the esses.
    "canyon": {"source": "us-2012", "height": [
        (0, 3), (60, 6), (300, 32), (380, 32), (650, 22), (1000, 16), (2000, 9), (2500, 6),
        (3600, 4), (4400, 9), (5000, 8), (5350, 3)]},
    "moorland": {"source": "gb-1948", "start": 3180.0, "height": [(0, 6), (900, 10), (2000, 5), (3000, 11), (4400, 4)]},
    # Downhill through the S, the slow infield, then the long climb back up to the line.
    "serra": {"source": "br-1940", "height": [
        (0, 34), (260, 30), (470, 18), (640, 14), (1350, 6), (1550, 8), (2000, 20), (2400, 13),
        (2700, 6), (2900, 4), (3200, 6), (3350, 9), (3750, 21), (4050, 30)]},
}

FINE = 1.0          # metres between the working samples
SMOOTH = 4.0        # metres, sigma of the corner rounding
MIN_RADIUS = 9.0    # nothing on a real circuit is tighter than the Monaco hairpin


def load(repo, name):
    with open(os.path.join(repo, "circuits", name + ".geojson"), encoding="utf-8") as handle:
        feature = json.load(handle)["features"][0]
    coords = feature["geometry"]["coordinates"]
    lat0 = sum(c[1] for c in coords) / len(coords)
    points = [(lon * 111320.0 * math.cos(math.radians(lat0)), -lat * 110540.0) for lon, lat in coords]
    if math.dist(points[0], points[-1]) < 1.0:
        points.pop()
    centre = (sum(p[0] for p in points) / len(points), sum(p[1] for p in points) / len(points))
    return [(p[0] - centre[0], p[1] - centre[1]) for p in points], float(feature["properties"]["length"])


def lerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def guard_straights(points):
    """Extra points near both ends of every long side, so the spline cannot bow a straight."""
    out = []
    for k, a in enumerate(points):
        b = points[(k + 1) % len(points)]
        length = math.dist(a, b)
        out.append(a)
        marks = [m for m in (14.0, 34.0) if length > 2.0 * m + 8.0]
        out += [lerp(a, b, m / length) for m in marks]
        out += [lerp(a, b, 1.0 - m / length) for m in reversed(marks)]
    return out


def spline(points):
    """Centripetal Catmull-Rom through every point: no loops or overshoot on uneven spacing."""
    n = len(points)
    out = []
    for k in range(n):
        p0, p1, p2, p3 = (points[(k + j - 1) % n] for j in range(4))
        t1 = math.sqrt(max(math.dist(p0, p1), 1e-3))
        t2 = t1 + math.sqrt(max(math.dist(p1, p2), 1e-3))
        t3 = t2 + math.sqrt(max(math.dist(p2, p3), 1e-3))
        steps = max(int(math.dist(p1, p2) / FINE), 1)
        for s in range(steps):
            t = t1 + (t2 - t1) * s / steps
            a1 = lerp(p0, p1, t / t1)
            a2 = lerp(p1, p2, (t - t1) / (t2 - t1))
            a3 = lerp(p2, p3, (t - t2) / (t3 - t2))
            b1 = lerp(a1, a2, t / t2)
            b2 = lerp(a2, a3, (t - t1) / (t3 - t1))
            out.append(lerp(b1, b2, (t - t1) / (t2 - t1)))
    return out


def length_of(points):
    return sum(math.dist(points[k], points[(k + 1) % len(points)]) for k in range(len(points)))


def resample(points, spacing):
    total = length_of(points)
    count = int(round(total / spacing))
    out = []
    k, walked = 0, 0.0
    seg = math.dist(points[0], points[1])
    for i in range(count):
        target = total * i / count
        while walked + seg < target:
            walked += seg
            k += 1
            seg = math.dist(points[k % len(points)], points[(k + 1) % len(points)])
        out.append(lerp(points[k % len(points)], points[(k + 1) % len(points)], (target - walked) / max(seg, 1e-6)))
    return out


def gaussian(points, sigma, only=None):
    n = len(points)
    reach = int(sigma * 3.0 / FINE) + 1
    weights = [math.exp(-0.5 * (j * FINE / sigma) ** 2) for j in range(-reach, reach + 1)]
    total = sum(weights)
    out = list(points)
    for i in (range(n) if only is None else only):
        x = sum(w * points[(i + j) % n][0] for j, w in zip(range(-reach, reach + 1), weights))
        z = sum(w * points[(i + j) % n][1] for j, w in zip(range(-reach, reach + 1), weights))
        out[i] = (x / total, z / total)
    return out


def heading(a, b):
    return math.atan2(b[1] - a[1], b[0] - a[0])


def wrap(angle):
    return (angle + math.pi) % (2.0 * math.pi) - math.pi


def radius_at(points, i, span=6):
    n = len(points)
    a, b, c = points[(i - span) % n], points[i], points[(i + span) % n]
    turn = abs(wrap(heading(b, c) - heading(a, b)))
    return 1e9 if turn < 1e-6 else (math.dist(a, b) + math.dist(b, c)) * 0.5 / turn


def open_tight_corners(points):
    n = len(points)
    for _ in range(12):
        tight = [i for i in range(n) if radius_at(points, i) < MIN_RADIUS]
        if not tight:
            break
        wide = sorted({(i + j) % n for i in tight for j in range(-8, 9)})
        points = resample(gaussian(points, 3.0, wide), FINE)
        n = len(points)
    return points


def centreline(repo, spec):
    points, official = load(repo, spec["source"])
    if spec.get("reverse"):
        points = [points[0]] + points[:0:-1]
    line = resample(spline(guard_straights(points)), FINE)
    line = resample(gaussian(line, SMOOTH), FINE)
    line = open_tight_corners(line)
    scale = official / length_of(line)
    line = [(p[0] * scale, p[1] * scale) for p in line]
    line = resample(line, FINE)
    shift = int(round(spec.get("start", 0.0) / length_of(line) * len(line))) % len(line)
    return line[shift:] + line[:shift], official


def height_at(keys, d, lap):
    """Smooth, closed interpolation of the height keyframes."""
    if len(keys) == 1:
        return keys[0][1]
    n = len(keys)
    k = max((i for i in range(n) if keys[i][0] <= d), default=n - 1)
    d0, h0 = keys[k]
    d1, h1 = keys[(k + 1) % n]
    span = (d1 - d0) % lap or lap
    t = ((d - d0) % lap) / span
    t = t * t * (3.0 - 2.0 * t)
    return h0 + (h1 - h0) * t


def control_points(line, spec, official):
    """Sparse points for the game's spline: close together in corners, 20 m on straights."""
    keep = [0]
    turned, walked = 0.0, 0.0
    for i in range(1, len(line)):
        turned += abs(wrap(heading(line[i], line[(i + 1) % len(line)]) - heading(line[i - 1], line[i])))
        walked += math.dist(line[i - 1], line[i])
        if turned > math.radians(9.0) and walked >= 4.0 or walked >= 20.0:
            keep.append(i)
            turned, walked = 0.0, 0.0
    if len(line) - keep[-1] < 4:
        keep.pop()
    spacing = official / len(line)
    return [(line[i][0], height_at(spec["height"], i * spacing, official), line[i][1]) for i in keep]


def corners(line, official):
    """(distance, 'L'/'R', degrees, tightest radius) for every turn over 25 degrees."""
    n = len(line)
    spacing = official / n
    out, start, total, tightest = [], 0, 0.0, 1e9
    for i in range(n + 1):
        turn = wrap(heading(line[i % n], line[(i + 6) % n]) - heading(line[(i - 6) % n], line[i % n])) / 6.0
        live = abs(turn) > math.radians(0.25)
        if total and (not live or turn * total < 0 or i == n):
            if abs(total) > math.radians(25):
                out.append((round(start * spacing), "R" if total > 0 else "L", round(math.degrees(abs(total))), round(tightest)))
            total, tightest = 0.0, 1e9
        if live:
            if not total:
                start = i
            total += turn
            tightest = min(tightest, radius_at(line, i % n))
    return out


def main():
    repo = sys.argv[1]
    report = "--report" in sys.argv
    here = os.path.dirname(os.path.abspath(__file__))
    blocks = []
    for name, spec in CIRCUITS.items():
        line, official = centreline(repo, spec)
        points = control_points(line, spec, official)
        if report:
            print(f"{name} ({spec['source']}): {official:.0f} m, {len(points)} points, tightest {min(radius_at(line, i) for i in range(len(line))):.1f} m")
            print("   " + "  ".join(f"{d}:{side}{angle}/r{radius}" for d, side, angle, radius in corners(line, official)))
            continue
        flat = ", ".join(f"{v:.1f}" for p in points for v in p)
        blocks.append(f'\t"{name}": [{official:.0f}, [{flat}]],')
    if report:
        return
    with open(os.path.join(here, "..", "data", "circuits.gd"), "w", encoding="utf-8", newline="\n") as out:
        out.write("class_name Circuits\nextends RefCounted\n"
                  "## Generated by tools/import_circuits.py from bacinger/f1-circuits (MIT licence, see\n"
                  "## THIRD_PARTY.md).  Do not edit by hand.  id -> [official metres, x, height, z, x, ...]\n\n"
                  "const DATA := {\n" + "\n".join(blocks) + "\n}\n")
    print("data/circuits.gd written")


main()
