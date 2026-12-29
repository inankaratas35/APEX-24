"""APEX 24 open-wheel car, modelled in Blender from code.

Run:  blender --background --factory-startup --python tools/generate_f1_car.py

Writes assets/models/car/car_{0,1,2,3}.glb (player, near, mid, far) and
assets/models/car/car_maps.png (R,G: tangent-space normal, B: ambient occlusion),
baked from a subdivided high-poly copy with panel lines and screws.

The object names are the mesh keys the game asks for.  Coordinates below are the game's:
x right, y up, z back (forward is -z), origin on the ground between the axles.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "car")

FRONT_Z, REAR_Z = -1.80, 1.70
ATLAS = 2048

# Per level: ring samples, length samples per span, wheel segments, subdivisions.
LEVELS = [
    {"ring": 28, "span": 3, "wheel": 80, "subdiv": 1, "bevel": 2, "tube": 12, "profile": 3},
    {"ring": 16, "span": 2, "wheel": 26, "subdiv": 0, "bevel": 0, "tube": 6, "profile": 1},
    {"ring": 9, "span": 1, "wheel": 12, "subdiv": 0, "bevel": 0, "tube": 3, "profile": 1},
    {"ring": 6, "span": 1, "wheel": 8, "subdiv": 0, "bevel": 0, "tube": 3, "profile": 1},
]


def B(p):
    """Game coordinates to Blender's (z up, y forward)."""
    return (p[0], -p[2], p[1])


# ---------------------------------------------------------------- splines

def catmull(p0, p1, p2, p3, t):
    t2, t3 = t * t, t * t * t
    return tuple(0.5 * (2 * b + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3)
                 for a, b, c, d in zip(p0, p1, p2, p3))


def spline(keys, samples):
    """Smooth curve through `keys` (tuples of any width), `samples` steps per span."""
    if samples <= 1 and len(keys) > 2:
        return [tuple(k) for k in keys]
    out = []
    for i in range(len(keys) - 1):
        p0 = keys[max(i - 1, 0)]
        p3 = keys[min(i + 2, len(keys) - 1)]
        for k in range(max(samples, 1)):
            out.append(catmull(p0, keys[i], keys[i + 1], p3, k / max(samples, 1)))
    out.append(tuple(keys[-1]))
    return out


def superellipse(cx, hw, bottom, top, exp_top, exp_bottom, n, undercut=0.0, side=0.0):
    """A closed cross-section, counter-clockwise seen from behind the car."""
    cy, hy = (top + bottom) * 0.5, (top - bottom) * 0.5
    ring = []
    for i in range(n):
        a = 2.0 * math.pi * i / n
        c, s = math.cos(a), math.sin(a)
        e = exp_top if s >= 0.0 else exp_bottom
        x = hw * math.copysign(abs(c) ** (2.0 / e), c)
        y = hy * math.copysign(abs(s) ** (2.0 / e), s)
        if side and s < 0.0 and c * side > 0.0:
            # The flank tucks in underneath: the undercut that feeds the diffuser.
            x *= 1.0 - undercut * (-s) * abs(c) ** 0.25
        ring.append((cx + x, cy + y))
    return ring


# ---------------------------------------------------------------- atlas

class Atlas:
    """Rectangles of the baked maps, shared by every level of detail."""

    def __init__(self):
        self.sizes = {}
        self.rects = {}
        self.frozen = False

    def want(self, name, w, h):
        if not self.frozen:
            # Paint carries the panel lines; bare carbon only needs its soft shading.
            k = 1.0 if "paint" in name or "plate" in name or name.startswith("flap") else 0.4
            self.sizes[name] = (max(w, 0.02) * k, max(h, 0.02) * k)

    def pack(self):
        density = 700.0
        while True:
            x = y = row = 0
            rects = {}
            ok = True
            for name, (w, h) in sorted(self.sizes.items(), key=lambda kv: (-kv[1][1], kv[0])):
                pw = min(int(w * density) + 8, ATLAS - 4)
                ph = min(int(h * density) + 8, ATLAS - 4)
                if x + pw > ATLAS:
                    x, y, row = 0, y + row, 0
                if y + ph > ATLAS:
                    ok = False
                    break
                rects[name] = ((x + 4) / ATLAS, (y + 4) / ATLAS, (pw - 8) / ATLAS, (ph - 8) / ATLAS)
                x += pw
                row = max(row, ph)
            if ok:
                self.rects, self.frozen = rects, True
                print("atlas: %d patches at %.0f px/m" % (len(rects), density))
                return
            density *= 0.96

    def uv(self, name, u, v):
        x, y, w, h = self.rects.get(name, (0.0, 0.0, 0.001, 0.001))
        return (x + u * w, y + v * h)


ATLAS_MAP = Atlas()


# ---------------------------------------------------------------- mesh building

class Part:
    """One exported object: faces gathered from any number of surfaces."""

    def __init__(self, name, lv, baked=False, subdiv=False, bevel=0.0):
        self.name, self.lv, self.baked = name, lv, baked
        self.subdiv = subdiv and LEVELS[lv]["subdiv"] > 0
        self.bevel = bevel
        self.verts, self.faces, self.uvs, self.colors = [], [], [], []
        self.creases = []          # edges that stay sharp under subdivision
        self.patch = 0

    def vert(self, p):
        self.verts.append(B(p))
        return len(self.verts) - 1

    def face(self, idx, uvs, color=None):
        self.faces.append(idx)
        self.uvs.append(uvs)
        self.colors.append(color or (1.0, 1.0, 1.0, 1.0))

    def patch_name(self):
        self.patch += 1
        return "%s/%d" % (self.name, self.patch)

    # -- surfaces -----------------------------------------------------

    def loft(self, rings, cap_start=True, cap_end=True, flip=False, color=None):
        """Skin closed rings of 3D points.  Rings run counter-clockwise for increasing z."""
        n = len(rings[0])
        name = self.patch_name()
        around = [0.0]
        mid = rings[len(rings) // 2]
        for i in range(n):
            around.append(around[-1] + math.dist(mid[i], mid[(i + 1) % n]))
        along = [0.0]
        for r in range(1, len(rings)):
            along.append(along[-1] + max(math.dist(rings[r][i], rings[r - 1][i]) for i in range(n)))
        total_u, total_v = around[-1] or 1.0, along[-1] or 1.0
        if self.baked:
            ATLAS_MAP.want(name, total_u, total_v)
        ids = [[self.vert(p) for p in ring] for ring in rings]
        for r in range(len(rings) - 1):
            for i in range(n):
                j = (i + 1) % n
                quad = [ids[r][i], ids[r][j], ids[r + 1][j], ids[r + 1][i]]
                u0, u1 = around[i] / total_u, around[i + 1] / total_u
                v0, v1 = along[r] / total_v, along[r + 1] / total_v
                uv = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
                if self.baked:
                    uv = [ATLAS_MAP.uv(name, *c) for c in uv]
                if flip:
                    quad, uv = quad[::-1], uv[::-1]
                self.face(quad, uv, color)
        for wanted, r, backwards in ((cap_start, 0, True), (cap_end, len(rings) - 1, False)):
            if wanted:
                self.cap(rings[r], backwards != flip, color, ids[r])

    def cap(self, ring, backwards, color=None, ids=None):
        name = self.patch_name()
        if ids is None:
            ids = [self.vert(p) for p in ring]
        lo = [min(p[k] for p in ring) for k in range(3)]
        hi = [max(p[k] for p in ring) for k in range(3)]
        size = [hi[k] - lo[k] for k in range(3)]
        a, b = sorted(range(3), key=lambda k: -size[k])[:2]
        if self.baked:
            ATLAS_MAP.want(name, size[a] or 0.02, size[b] or 0.02)
        uv = [((p[a] - lo[a]) / (size[a] or 1.0), (p[b] - lo[b]) / (size[b] or 1.0)) for p in ring]
        if self.baked:
            uv = [ATLAS_MAP.uv(name, *c) for c in uv]
        order = list(range(len(ring)))
        if backwards:
            order = order[::-1]
        self.face([ids[i] for i in order], [uv[i] for i in order], color)
        for i in range(len(ring)):
            self.creases.append((ids[i], ids[(i + 1) % len(ring)]))

    def body(self, keys, cx=0.0, side=0.0, **kw):
        """Loft of superellipse sections.  keys: (z, cx, half width, bottom, top, e_top, e_bottom, undercut)."""
        lv = LEVELS[self.lv]
        rings = []
        for k in spline(keys, lv["span"]):
            z, x, hw, bottom, top, et, eb, uc = k
            ring = superellipse(cx + x, max(hw, 0.004), bottom, max(top, bottom + 0.006), et, eb, lv["ring"], uc, side)
            rings.append([(px, py, z) for px, py in ring])
        self.loft(rings, **kw)

    def tube(self, points, rx, ry=None, samples=None, color=None, taper=None):
        """An elliptical tube along a smooth path; rx is across, ry up (airfoil-like when flat)."""
        lv = LEVELS[self.lv]
        ry = rx if ry is None else ry
        samples = lv["span"] * 2 if samples is None else samples
        path = [Vector(p) for p in spline(points, samples if len(points) > 2 else 1)]
        n = lv["tube"]
        rings = []
        for i, p in enumerate(path):
            d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            across = d.cross(Vector((0, 1, 0)))
            if across.length < 0.05:
                across = d.cross(Vector((0, 0, 1)))
            across.normalize()
            up = across.cross(d).normalized()
            k = i / (len(path) - 1)
            s = 1.0 if taper is None else taper(k)
            ring = []
            for j in range(n):
                a = 2.0 * math.pi * j / n
                q = p + across * (math.cos(a) * rx * s) + up * (math.sin(a) * ry * s)
                ring.append((q.x, q.y, q.z))
            rings.append(ring)
        # Ring direction against the path decides which way is out.
        d0 = path[1] - path[0]
        r0 = Vector(rings[0][0]) - path[0]
        r1 = Vector(rings[0][1]) - path[0]
        self.loft(rings, flip=r0.cross(r1).dot(d0) < 0.0, color=color)

    def box(self, center, size, rot=None, color=None):
        """A box, rounded by the bevel modifier.  rot = (rx, ry, rz) in radians, game axes."""
        cx, cy, cz = center
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5

        def turn(x, y, z):
            if rot:
                rx, ry, rz = rot
                y, z = y * math.cos(rx) - z * math.sin(rx), y * math.sin(rx) + z * math.cos(rx)
                x, z = x * math.cos(ry) + z * math.sin(ry), -x * math.sin(ry) + z * math.cos(ry)
                x, y = x * math.cos(rz) - y * math.sin(rz), x * math.sin(rz) + y * math.cos(rz)
            return (cx + x, cy + y, cz + z)

        ring = [(-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy)]
        self.loft([[turn(x, y, -hz) for x, y in ring], [turn(x, y, hz) for x, y in ring]], color=color)

    def plate(self, outline, y0, y1, color=None):
        """Extrude a top-view outline [(x, z), ...] (x-z counter-clockwise seen from above)."""
        ring = [(x, y0, z) for x, z in outline]
        top = [(x, y1, z) for x, z in outline]
        area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(outline, outline[1:] + outline[:1]))
        self.loft([ring, top], flip=area > 0.0, color=color)

    def airfoil(self, stations, flip=False):
        """A wing element lofted across the span.  stations: (x, z_front, y, chord, angle, thickness)."""
        lv = LEVELS[self.lv]
        per = max(lv["ring"] // 2, 3)
        rings = []
        for x, zf, y, chord, angle, thick in spline(stations, lv["span"]):
            ca, sa = math.cos(angle), math.sin(angle)
            upper, lower = [], []
            for i in range(per + 1):
                u = 0.5 - 0.5 * math.cos(math.pi * i / per)
                t = 5.0 * thick * (0.2969 * math.sqrt(u) - 0.126 * u - 0.3516 * u * u + 0.2843 * u ** 3 - 0.1036 * u ** 4)
                camber = 0.09 * 4.0 * u * (1.0 - u)        # downforce wing: camber hangs below
                upper.append((u, -camber + t + 0.0015))
                lower.append((u, -camber - t - 0.0015))
            loop = upper + lower[::-1]
            ring = []
            for u, v in loop:
                z = u * chord * ca - v * chord * sa
                h = u * chord * sa + v * chord * ca
                ring.append((x, y + h, zf + z))
            rings.append(ring)
        forward = stations[-1][0] > stations[0][0]
        self.loft(rings, flip=(not forward) != flip)

    def revolve(self, profile, segments, color=None, cx=0.0, cy=0.0, cz=0.0, u_repeat=8.0, closed=False):
        """Surface of revolution about the x axis.  profile: (x, radius)."""
        ids = []
        for x, r in profile:
            ids.append([self.vert((cx + x, cy + r * math.cos(2 * math.pi * i / segments), cz + r * math.sin(2 * math.pi * i / segments)))
                        for i in range(segments)])
        length = [0.0]
        for a, b in zip(profile, profile[1:]):
            length.append(length[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
        total = length[-1] or 1.0
        rows = list(range(len(profile) - 1))
        for p in rows:
            for i in range(segments):
                j = (i + 1) % segments
                u0, u1 = i / segments * u_repeat, (i + 1) / segments * u_repeat
                v0, v1 = length[p] / total, length[p + 1] / total
                # A profile running towards +x faces away from the axle.
                self.face([ids[p][i], ids[p][j], ids[p + 1][j], ids[p + 1][i]],
                          [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], color)

    def ellipsoid(self, center, radii, rows, cols, lat=(-90.0, 90.0), lon=(0.0, 360.0), shape=None, color=None):
        """Latitude/longitude patch.  Longitude 0 faces forward (-z), 90 faces +x."""
        full = lon[1] - lon[0] >= 359.0
        nc = cols if full else cols + 1
        ids = []
        for r in range(rows + 1):
            la = math.radians(lat[0] + (lat[1] - lat[0]) * r / rows)
            row = []
            for c in range(nc):
                lo = math.radians(lon[0] + (lon[1] - lon[0]) * c / cols)
                d = (math.cos(la) * math.sin(lo), math.sin(la), -math.cos(la) * math.cos(lo))
                k = 1.0 if shape is None else shape(d)
                row.append(self.vert(tuple(center[i] + d[i] * radii[i] * k for i in range(3))))
            ids.append(row)
        for r in range(rows):
            for c in range(cols):
                d = (c + 1) % nc if full else c + 1
                self.face([ids[r][c], ids[r + 1][c], ids[r + 1][d], ids[r][d]],
                          [(c / cols, r / rows), (c / cols, (r + 1) / rows), ((c + 1) / cols, (r + 1) / rows), ((c + 1) / cols, r / rows)], color)

    # -- object -------------------------------------------------------

    def build(self, collection):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        uv = mesh.uv_layers.new(name="UVMap")
        col = mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        loop = 0
        for f, poly in enumerate(mesh.polygons):
            poly.use_smooth = True
            for k in range(poly.loop_total):
                uv.data[loop].uv = self.uvs[f][k]
                col.data[loop].color = self.colors[f]
                loop += 1
        mesh.validate(clean_customdata=False)
        mesh.update()
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0004)
        bm.to_mesh(mesh)
        bm.free()
        mesh.set_sharp_from_angle(angle=math.radians(46.0))
        obj = bpy.data.objects.new(self.name, mesh)
        collection.objects.link(obj)
        level = LEVELS[self.lv]
        if self.subdiv:
            mod = obj.modifiers.new("subdivision", "SUBSURF")
            mod.levels = mod.render_levels = level["subdiv"]
            mod.uv_smooth = "NONE"
            self._crease(mesh)
        if self.bevel > 0.0 and level["bevel"] > 0:
            mod = obj.modifiers.new("bevel", "BEVEL")
            mod.width = self.bevel
            mod.segments = level["bevel"]
            mod.limit_method = "ANGLE"
            mod.angle_limit = math.radians(40.0)
            mod.use_clamp_overlap = True
            mod.harden_normals = False
            weighted = obj.modifiers.new("weighted normal", "WEIGHTED_NORMAL")
            weighted.keep_sharp = True
        return obj

    def _crease(self, mesh):
        keys = set()
        for a, b in self.creases:
            keys.add((tuple(round(c, 3) for c in self.verts[a]), tuple(round(c, 3) for c in self.verts[b])))
        layer = mesh.attributes.get("crease_edge") or mesh.attributes.new("crease_edge", "FLOAT", "EDGE")
        for i, edge in enumerate(mesh.edges):
            a = tuple(round(c, 3) for c in mesh.vertices[edge.vertices[0]].co)
            b = tuple(round(c, 3) for c in mesh.vertices[edge.vertices[1]].co)
            if (a, b) in keys or (b, a) in keys:
                layer.data[i].value = 0.85


# ---------------------------------------------------------------- the car

def build_car(lv):
    lvl = LEVELS[lv]
    fine = lv == 0
    parts = {}

    def part(name, **kw):
        if name not in parts:
            parts[name] = Part(name, lv, **kw)
        return parts[name]

    # --- nose and monocoque: (z, cx, half width, bottom, top, e_top, e_bottom, undercut)
    nose = part("nose_paint", baked=True, subdiv=True)
    nose.body([(-2.86, 0, 0.018, 0.255, 0.285, 2.0, 2.0, 0), (-2.80, 0, 0.055, 0.235, 0.305, 2.2, 2.4, 0),
               (-2.62, 0, 0.088, 0.225, 0.352, 2.3, 2.8, 0), (-2.30, 0, 0.122, 0.213, 0.422, 2.4, 3.0, 0),
               (-1.88, 0, 0.172, 0.200, 0.507, 2.6, 3.4, 0), (-1.45, 0, 0.232, 0.176, 0.572, 2.8, 4.0, 0)],
              cap_end=False)
    paint = part("paint", baked=True, subdiv=True)
    paint.body([(-1.45, 0, 0.232, 0.176, 0.572, 2.8, 4.0, 0), (-1.05, 0, 0.292, 0.150, 0.618, 3.0, 4.5, 0),
                (-0.70, 0, 0.345, 0.140, 0.655, 3.2, 4.5, 0), (-0.42, 0, 0.372, 0.140, 0.672, 3.2, 4.5, 0),
                (-0.36, 0, 0.368, 0.142, 0.655, 3.0, 4.5, 0)], cap_start=False)
    for side in (-1.0, 1.0):
        # Cockpit walls, rising into the headrest shoulders.
        paint.body([(-0.52, side * 0.262, 0.072, 0.160, 0.622, 2.6, 4.0, 0), (-0.36, side * 0.291, 0.078, 0.146, 0.657, 2.6, 4.0, 0), (-0.05, side * 0.318, 0.084, 0.150, 0.640, 2.6, 4.0, 0),
                    (0.22, side * 0.318, 0.090, 0.150, 0.672, 2.4, 4.0, 0), (0.44, side * 0.262, 0.092, 0.160, 0.700, 2.4, 4.0, 0),
                    (0.62, side * 0.150, 0.070, 0.175, 0.660, 2.4, 3.0, 0)])

    # --- front bulkhead, cockpit floor and tub
    carbon = part("carbon", baked=True, bevel=0.006)
    carbon.box((0, 0.375, -0.375), (0.46, 0.42, 0.03))
    carbon.box((0, 0.165, 0.10), (0.56, 0.05, 0.86))
    carbon.box((0, 0.40, 0.50), (0.42, 0.44, 0.04), rot=(-0.25, 0, 0))

    # --- floor with a curved edge, plank and edge wings
    left = [(-0.20, -1.22), (-0.36, -1.14), (-0.55, -0.98), (-0.70, -0.80), (-0.785, -0.52), (-0.80, -0.05),
            (-0.79, 0.45), (-0.75, 0.90), (-0.66, 1.22), (-0.52, 1.46), (-0.44, 1.62)]
    floor_left = spline(left, lvl["span"])
    outline = floor_left + [(-x, z) for x, z in reversed(floor_left)]
    carbon.plate(outline, 0.092, 0.126)
    carbon.box((0, 0.076, -0.20), (0.30, 0.034, 3.10))
    for side in (-1.0, 1.0):
        carbon.tube([(side * 0.775, 0.150, -0.50), (side * 0.805, 0.175, 0.05), (side * 0.795, 0.180, 0.55),
                     (side * 0.730, 0.150, 1.05)], 0.010, 0.026)
        if lv < 3:
            for k in range(3):
                z = -1.02 + k * 0.13
                carbon.tube([(side * (0.34 + k * 0.10), 0.125, z), (side * (0.40 + k * 0.11), 0.235 - k * 0.02, z + 0.16),
                             (side * (0.48 + k * 0.12), 0.215 - k * 0.02, z + 0.36)], 0.0035, 0.034)

    # --- engine, gearbox and crash structure under the cover
    carbon.body([(0.55, 0, 0.19, 0.14, 0.52, 3.0, 3.0, 0), (1.20, 0, 0.14, 0.17, 0.46, 3.0, 3.0, 0),
                 (1.95, 0, 0.11, 0.22, 0.45, 3.0, 3.0, 0), (2.36, 0, 0.055, 0.30, 0.43, 2.5, 2.5, 0)])

    # --- sidepods: undercut, coke-bottle waist, deep radiator inlets
    for side, tag in ((-1.0, "l"), (1.0, "r")):
        keys = [(-0.50, side * 0.565, 0.236, 0.325, 0.565, 3.6, 4.0, 0.02), (-0.34, side * 0.575, 0.258, 0.290, 0.590, 3.4, 3.6, 0.26),
                (-0.05, side * 0.565, 0.268, 0.262, 0.592, 3.0, 3.2, 0.38), (0.42, side * 0.505, 0.262, 0.205, 0.535, 2.8, 3.0, 0.30),
                (0.92, side * 0.395, 0.185, 0.170, 0.448, 2.6, 3.0, 0.14), (1.40, side * 0.292, 0.095, 0.168, 0.350, 2.4, 3.0, 0.02),
                (1.66, side * 0.245, 0.038, 0.180, 0.280, 2.2, 2.5, 0)]
        pod = part("pod_%s_paint" % tag, baked=True, subdiv=True)

        def ring_at(key, scale, z):
            _z, x, hw, bottom, top, et, eb, uc = key
            cy, hy = (bottom + top) * 0.5, (top - bottom) * 0.5
            ring = superellipse(x, hw * scale, cy - hy * scale, cy + hy * scale, et, eb, lvl["ring"], uc, side)
            return [(px, py, z) for px, py in ring]

        body = []
        for k in spline(keys, lvl["span"]):
            z, x, hw, bottom, top, et, eb, uc = k
            body.append([(px, py, z) for px, py in superellipse(x, hw, bottom, top, et, eb, lvl["ring"], uc, side)])
        # The lip rolls from inside the mouth round to the outer skin.
        pod.loft([ring_at(keys[0], 0.83, -0.497), ring_at(keys[0], 0.94, -0.522)] + body, cap_start=False)
        duct = part("pod_%s_carbon" % tag, bevel=0.004)
        duct.loft([ring_at(keys[0], 0.83, -0.497), ring_at(keys[0], 0.70, -0.36)], cap_start=False, flip=True)
        duct.cap(ring_at(keys[0], 0.70, -0.36), True)
        if lv < 2:
            for k in range(3):
                duct.box((side * 0.565, 0.40 + k * 0.045, -0.375), (0.30, 0.007, 0.02))

        # Mirror: a curved shell on a stalk, with a glass face towards the driver.
        mx = side * 0.555
        pod.body([(-0.485, mx, 0.030, 0.728, 0.752, 2.0, 2.0, 0), (-0.462, mx, 0.070, 0.707, 0.775, 2.6, 2.6, 0),
                  (-0.428, mx, 0.088, 0.698, 0.783, 3.6, 3.6, 0), (-0.392, mx, 0.086, 0.700, 0.782, 4.0, 4.0, 0)])
        if lv < 3:
            glass = part("pod_%s_glass" % tag)
            glass.box((mx, 0.741, -0.388), (0.150, 0.062, 0.008))
            duct.tube([(side * 0.385, 0.655, -0.36), (side * 0.445, 0.708, -0.40), (side * 0.50, 0.728, -0.425)], 0.022, 0.007)
            duct.tube([(side * 0.70, 0.56, -0.40), (side * 0.60, 0.68, -0.43), (side * 0.575, 0.705, -0.43)], 0.018, 0.005)

    # --- engine cover, airbox and fin
    cover = part("cover_paint", baked=True, subdiv=True)
    cover.body([(0.30, 0, 0.335, 0.160, 0.645, 3.0, 4.0, 0), (0.44, 0, 0.252, 0.170, 0.700, 2.8, 4.0, 0),
                (0.54, 0, 0.190, 0.175, 0.875, 2.3, 4.0, 0), (0.66, 0, 0.168, 0.180, 0.995, 2.1, 3.5, 0),
                (0.95, 0, 0.170, 0.200, 0.925, 2.1, 3.0, 0), (1.30, 0, 0.142, 0.220, 0.792, 2.2, 3.0, 0),
                (1.70, 0, 0.100, 0.250, 0.625, 2.2, 2.5, 0), (2.06, 0, 0.066, 0.285, 0.478, 2.0, 2.0, 0)])
    intake = part("cover_carbon", bevel=0.005)
    # Round intake above the driver's head: painted lip, dark throat.
    n = lvl["ring"]

    def circle(r, z, cy=0.895):
        return [(r * math.cos(2 * math.pi * i / n) * 1.05, cy + r * math.sin(2 * math.pi * i / n) * 0.92, z) for i in range(n)]

    cover.loft([circle(0.066, 0.505), circle(0.080, 0.488), circle(0.096, 0.502), circle(0.108, 0.57), circle(0.112, 0.68)],
               cap_start=False, cap_end=False)
    intake.loft([circle(0.066, 0.505), circle(0.052, 0.60)], cap_start=False, cap_end=False, flip=True)
    intake.cap(circle(0.052, 0.60), True)
    # Shark fin: a thin swept blade.
    fin = []
    for z, lo, hi in spline([(0.98, 0.88, 0.935), (1.25, 0.76, 0.928), (1.55, 0.65, 0.912), (1.90, 0.53, 0.885), (2.12, 0.46, 0.760)], lvl["span"]):
        fin.append([(-0.009, lo, z), (0.009, lo, z), (0.007, hi, z), (-0.007, hi, z)])
    cover.loft(fin)
    if lv < 3:
        intake.body([(0.66, 0, 0.012, 1.000, 1.030, 2.0, 2.0, 0), (0.71, 0, 0.042, 0.998, 1.048, 3.0, 3.0, 0),
                     (0.80, 0, 0.036, 0.980, 1.035, 3.0, 3.0, 0)])
        for side in (-1.0, 1.0):
            intake.tube([(side * 0.02, 1.02, 0.74), (side * 0.105, 1.015, 0.74)], 0.016, 0.006)
    for side in (-1.0, 1.0):
        if lv < 2:
            for k in range(4):
                intake.box((side * (0.168 - k * 0.010), 0.50 + k * 0.012, 1.02 + k * 0.11), (0.012, 0.028, 0.072), rot=(0, side * 0.12, side * 0.5))

    # --- front wing: four curved elements a side, flowing into the endplate
    for side, tag in ((-1.0, "l"), (1.0, "r")):
        def element(mesh, z0, z1, y0, y1, c0, c1, a0, a1, thick, inner=0.075):
            keys = []
            for t, sweep in ((0.0, 0.0), (0.30, 0.18), (0.60, 0.42), (0.82, 0.70), (0.95, 0.92), (1.0, 1.0)):
                x = side * (inner + (0.972 - inner) * t)
                keys.append((x, z0 + (z1 - z0) * sweep, y0 + (y1 - y0) * sweep ** 1.6, c0 + (c1 - c0) * t, a0 + (a1 - a0) * t, thick))
            mesh.airfoil(keys)

        deg = math.radians
        main = part("fw_%s_carbon" % tag, baked=True)
        element(main, -2.865, -2.775, 0.112, 0.128, 0.300, 0.255, deg(1), deg(7), 0.055)
        upper = part("fw_%s_paint" % tag, baked=True)
        element(upper, -2.665, -2.560, 0.158, 0.192, 0.185, 0.170, deg(11), deg(19), 0.075, 0.10)
        if lv < 2:
            element(upper, -2.545, -2.445, 0.203, 0.252, 0.142, 0.138, deg(20), deg(30), 0.080, 0.13)
        element(upper, -2.452, -2.350, 0.252, 0.312, 0.105, 0.112, deg(30), deg(40), 0.085, 0.16)

        plate = part("fw_%s_plate" % tag, baked=True, subdiv=True, bevel=0.0)
        rings = []
        for z, lo, hi, x, flare in spline([(-2.975, 0.082, 0.130, 0.968, 0.004), (-2.90, 0.070, 0.232, 0.972, 0.014),
                                          (-2.76, 0.068, 0.330, 0.978, 0.022), (-2.58, 0.072, 0.368, 0.974, 0.020),
                                          (-2.42, 0.090, 0.362, 0.962, 0.012), (-2.33, 0.150, 0.300, 0.952, 0.004)], lvl["span"]):
            steps = max(lvl["ring"] // 4, 2)
            outer = [(side * (x + 0.009 + flare * (1.0 - i / steps) ** 2), lo + (hi - lo) * i / steps, z) for i in range(steps + 1)]
            inner = [(side * (x - 0.009 + flare * (1.0 - i / steps) ** 2), lo + (hi - lo) * i / steps, z) for i in range(steps + 1)]
            ring = outer + inner[::-1]
            rings.append(ring if side > 0.0 else ring[::-1])
        plate.loft(rings)
        stub = part("nose_carbon", bevel=0.003)
        stub.tube([(side * 0.070, 0.265, -2.63), (side * 0.082, 0.19, -2.70), (side * 0.092, 0.125, -2.78)], 0.010, 0.030)
        if lv < 2:
            upper.tube([(side * 0.99, 0.175, -2.78), (side * 1.000, 0.165, -2.60), (side * 0.985, 0.195, -2.45)], 0.006, 0.014)

    # --- rear wing: cambered main plane, rounded endplates, beam wing and pylon
    rw_paint = part("rw_paint", baked=True, subdiv=True)
    rw_carbon = part("rw_carbon", baked=True)

    def span_keys(zf, y, chord, angle, thick, half=0.522, droop=0.022):
        return [(x * half, zf, y - droop * (1.0 - x * x), chord, angle, thick) for x in (-1.0, -0.66, -0.33, 0.0, 0.33, 0.66, 1.0)]

    rw_carbon.airfoil(span_keys(2.055, 0.862, 0.265, math.radians(11), 0.090))
    for side in (-1.0, 1.0):
        rings = []
        for z, lo, hi in spline([(2.015, 0.640, 0.700), (2.040, 0.520, 0.925), (2.11, 0.445, 1.005), (2.24, 0.425, 1.048),
                                 (2.38, 0.440, 1.068), (2.49, 0.520, 1.060), (2.525, 0.640, 0.995)], lvl["span"]):
            steps = max(lvl["ring"] // 4, 2)
            outer = [(side * 0.541, lo + (hi - lo) * i / steps, z) for i in range(steps + 1)]
            inner = [(side * 0.519, lo + (hi - lo) * i / steps, z) for i in range(steps + 1)]
            ring = outer + inner[::-1]
            rings.append(ring if side > 0.0 else ring[::-1])
        rw_paint.loft(rings)
    carbon.airfoil(span_keys(2.10, 0.500, 0.185, math.radians(14), 0.075, 0.510, 0.035))
    carbon.body([(2.06, 0, 0.018, 0.40, 0.50, 2.0, 2.0, 0), (2.14, 0, 0.022, 0.42, 0.84, 3.0, 3.0, 0),
                 (2.20, 0, 0.014, 0.45, 0.83, 3.0, 3.0, 0)])

    # The DRS flap is built about its hinge: leading edge at the origin.
    flap = part("flap", baked=True)
    flap.airfoil(span_keys(0.0, 0.0, 0.205, 0.0, 0.085, 0.518, 0.012))

    # --- diffuser: a rising tunnel with strakes
    diffuser = part("diffuser_carbon", baked=True, bevel=0.004)
    n = max(lvl["ring"] // 2, 4)
    rings = []
    for z, half, y, arch in spline([(1.55, 0.44, 0.108, 0.006), (1.80, 0.48, 0.135, 0.030), (2.02, 0.52, 0.200, 0.055), (2.26, 0.54, 0.305, 0.070)], lvl["span"]):
        top = [(half * (2.0 * i / n - 1.0), y + 0.014 + arch * math.sin(math.pi * i / n), z) for i in range(n + 1)]
        bottom = [(x, yy - 0.026, z) for x, yy, z in top]
        rings.append(bottom + top[::-1])
    diffuser.loft(rings)
    for k in (-3, -2, -1, 1, 2, 3) if lv < 3 else (-2, 2):
        x = k * 0.158
        diffuser.tube([(x, 0.11, 1.66), (x * 1.04, 0.125, 1.90), (x * 1.09, 0.185, 2.10), (x * 1.13, 0.285, 2.27)], 0.007, 0.048)

    # --- halo: one smooth oval tube, flaring where it meets the body
    halo = part("halo", subdiv=False)
    hoop = [(0.255, 0.500, 0.490), (0.348, 0.735, 0.350), (0.352, 0.872, 0.115), (0.292, 0.918, -0.215), (0.165, 0.921, -0.450)]
    halo.tube([(-x, y, z) for x, y, z in hoop] + [(0.0, 0.915, -0.550)] + hoop[::-1], 0.029, 0.024,
              taper=lambda k: 1.0 + 0.30 * max(0.0, 1.0 - min(k, 1.0 - k) * 10.0))
    halo.tube([(0.0, 0.915, -0.545), (0.0, 0.830, -0.605), (0.0, 0.715, -0.655), (0.0, 0.625, -0.705)],
              0.022, 0.034, taper=lambda k: 1.0 + 0.6 * max(0.0, k - 0.72) * 3.0)

    # --- suspension: flat airfoil arms, push rods, uprights and brake ducts
    for side, tag in ((-1.0, "l"), (1.0, "r")):
        front = part("susp_f" + tag, bevel=0.004)
        for z in (FRONT_Z - 0.28, FRONT_Z + 0.30):
            front.tube([(side * 0.17, 0.455, z), (side * 0.655, 0.440, FRONT_Z)], 0.030, 0.009)
            front.tube([(side * 0.15, 0.225, z), (side * 0.655, 0.230, FRONT_Z)], 0.030, 0.009)
        front.tube([(side * 0.62, 0.245, FRONT_Z - 0.01), (side * 0.19, 0.525, FRONT_Z + 0.02)], 0.016, 0.012)
        front.tube([(side * 0.20, 0.34, FRONT_Z - 0.16), (side * 0.64, 0.33, FRONT_Z - 0.11)], 0.018, 0.007)
        front.box((side * 0.648, 0.34, FRONT_Z), (0.048, 0.30, 0.12))
        if lv < 3:
            front.body([(FRONT_Z + 0.02, side * 0.625, 0.030, 0.24, 0.45, 3.0, 3.0, 0), (FRONT_Z + 0.14, side * 0.625, 0.048, 0.22, 0.47, 3.5, 3.5, 0),
                        (FRONT_Z + 0.22, side * 0.625, 0.040, 0.25, 0.44, 3.0, 3.0, 0)])
        rear = part("susp_r" + tag, bevel=0.004)
        for z in (REAR_Z - 0.40, REAR_Z + 0.22):
            rear.tube([(side * 0.14, 0.445, z), (side * 0.585, 0.425, REAR_Z)], 0.034, 0.010)
            rear.tube([(side * 0.14, 0.225, z), (side * 0.585, 0.240, REAR_Z)], 0.034, 0.010)
        rear.tube([(side * 0.55, 0.255, REAR_Z), (side * 0.17, 0.50, REAR_Z - 0.08)], 0.018, 0.013)
        rear.tube([(side * 0.12, 0.34, REAR_Z), (side * 0.60, 0.34, REAR_Z)], 0.022, 0.022)
        rear.box((side * 0.582, 0.34, REAR_Z), (0.048, 0.30, 0.14))

    build_cockpit(part, lv)
    build_wheels(part, lv)

    # --- rain light on the crash structure
    led = part("led", bevel=0.006)
    led.box((0, 0.36, 2.405), (0.110, 0.078, 0.030))
    carbon.box((0, 0.36, 2.375), (0.140, 0.104, 0.036))
    return parts


def build_cockpit(part, lv):
    lvl = LEVELS[lv]
    if lv >= 3:
        part("helmet").ellipsoid((0, 0, 0), (0.138, 0.148, 0.150), 5, 8)
        return
    seat = part("seat", subdiv=True)
    seat.tube([(-0.262, 0.565, -0.12), (-0.255, 0.655, 0.10), (-0.205, 0.690, 0.30), (0.0, 0.702, 0.385),
               (0.205, 0.690, 0.30), (0.255, 0.655, 0.10), (0.262, 0.565, -0.12)], 0.045, 0.034)
    suit = part("suit", subdiv=True)
    suit.body([(0.10, 0, 0.195, 0.29, 0.600, 2.5, 2.5, 0), (0.24, 0, 0.215, 0.29, 0.630, 2.5, 2.5, 0),
               (0.42, 0, 0.200, 0.29, 0.660, 2.5, 2.5, 0)])
    for side in (-1.0, 1.0):
        suit.tube([(side * 0.195, 0.545, 0.270), (side * 0.228, 0.555, 0.080), (side * 0.196, 0.600, -0.100),
                   (side * 0.135, 0.652, -0.262)], 0.047, taper=lambda k: 1.0 - 0.34 * k)

    # Steering wheel, about its own centre: x right, y up, +z towards the driver.
    helm = part("helm", bevel=0.007)
    half = spline([(-0.070, -0.066), (-0.112, -0.074), (-0.142, -0.060), (-0.152, -0.010), (-0.146, 0.052),
                   (-0.122, 0.070), (-0.098, 0.062), (-0.070, 0.064)], max(lvl["span"] - 1, 1))
    rim = half + [(-x, y) for x, y in reversed(half)]
    back = [(x, y, -0.016) for x, y in rim]
    face = [(x, y, 0.016) for x, y in rim]
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(rim, rim[1:] + rim[:1]))
    helm.loft([back, face], flip=area < 0.0)
    for side in (-1.0, 1.0):
        helm.tube([(side * 0.135, 0.045, 0.0), (side * 0.150, -0.005, 0.004), (side * 0.140, -0.055, 0.0)], 0.020)
        helm.box((side * 0.092, -0.010, -0.030), (0.050, 0.100, 0.008))       # shift paddles
    if lv >= 2:
        build_helmet(part, lv)
        return
    screen = part("helm_screen", bevel=0.002)
    screen.box((0.0, -0.006, 0.0175), (0.104, 0.062, 0.004))
    buttons = part("helm_buttons")
    colors = [(0.9, 0.12, 0.1, 1), (0.1, 0.45, 0.95, 1), (0.15, 0.8, 0.25, 1), (0.95, 0.75, 0.05, 1),
              (0.9, 0.9, 0.92, 1), (0.95, 0.4, 0.05, 1)]
    spots = [(-0.090, 0.026), (-0.112, -0.004), (-0.084, -0.038), (0.090, 0.026), (0.112, -0.004), (0.084, -0.038)]
    for (x, y), color in zip(spots, colors):
        buttons.ellipsoid((x, y, 0.017), (0.0095, 0.0095, 0.008), 4, max(lvl["tube"], 6), color=color)
    for x in (-0.034, 0.0, 0.034):
        buttons.ellipsoid((x, -0.052, 0.017), (0.011, 0.011, 0.010), 4, max(lvl["tube"], 6), color=(0.55, 0.57, 0.62, 1))
    gloves = part("helm_gloves", subdiv=True)
    for side in (-1.0, 1.0):
        gloves.ellipsoid((side * 0.143, -0.008, 0.012), (0.036, 0.050, 0.040), max(lvl["tube"] // 2, 4), lvl["tube"])
        gloves.tube([(side * 0.132, 0.022, 0.030), (side * 0.112, 0.040, 0.020), (side * 0.095, 0.034, 0.004)], 0.014)
        gloves.tube([(side * 0.150, -0.030, 0.030), (side * 0.140, -0.052, 0.062), (side * 0.128, -0.066, 0.090)], 0.026)

    build_helmet(part, lv)


def build_helmet(part, lv):
    """About its own centre."""
    lvl = LEVELS[lv]
    rows, cols = (20, 40) if lv == 0 else ((9, 18) if lv == 1 else (6, 12))

    def shell(d):
        chin = max(0.0, -d[2]) * max(0.0, -d[1])
        return 1.0 + 0.16 * chin - 0.10 * max(0.0, -d[1] - 0.55)

    helmet = part("helmet")
    helmet.ellipsoid((0, 0, 0), (0.136, 0.146, 0.152), rows, cols, shape=shell)
    visor = part("helmet_visor")
    visor.ellipsoid((0, 0, 0), (0.1385, 0.1486, 0.1548), max(rows // 3, 2), max(cols // 2, 6), lat=(-9.0, 16.0), lon=(-72.0, 72.0), shape=shell)
    # Four patterns: crest, double band, halo ring, twin fins.
    trim = part("helmet_trim_0")
    trim.tube([(0, 0.120, -0.085), (0, 0.155, -0.010), (0, 0.140, 0.075), (0, 0.090, 0.125)], 0.013, 0.008)
    trim = part("helmet_trim_1")
    for lat in (26.0, 48.0):
        trim.ellipsoid((0, 0, 0), (0.1382, 0.1483, 0.1545), 1, cols, lat=(lat, lat + 9.0))
    trim = part("helmet_trim_2")
    trim.ellipsoid((0, 0, 0), (0.1384, 0.1486, 0.1548), rows, 3, lat=(-55.0, 89.0), lon=(84.0, 96.0))
    trim.ellipsoid((0, 0, 0), (0.1384, 0.1486, 0.1548), rows, 3, lat=(-55.0, 89.0), lon=(264.0, 276.0))
    trim = part("helmet_trim_3")
    for side in (-1.0, 1.0):
        trim.tube([(side * 0.062, 0.126, -0.050), (side * 0.076, 0.146, 0.030), (side * 0.078, 0.112, 0.110)], 0.009, 0.022)


def build_wheels(part, lv):
    lvl = LEVELS[lv]
    seg = lvl["wheel"]
    for kind, width in (("front", 0.34), ("rear", 0.44)):
        w = width * 0.5
        tyre = part(kind + "_tyre")
        half = [(-w + 0.030, 0.205), (-w + 0.004, 0.214), (-w - 0.008, 0.248), (-w - 0.009, 0.280), (-w + 0.004, 0.310),
                (-w + 0.028, 0.3305), (-w + 0.070, 0.3385), (-w * 0.35, 0.3405)]
        profile = half + [(-x, r) for x, r in reversed(half)]
        tyre.revolve(spline(profile, lvl["profile"]) if lv < 2 else profile[::2] + [profile[-1]], seg)
        if lv >= 3:
            continue
        rim = part(kind + "_rim", bevel=0.0)
        # Lip, deep barrel and the back of the wheel.
        rim.revolve([(-w + 0.032, 0.196), (-w + 0.022, 0.208), (-w + 0.040, 0.186), (w - 0.085, 0.178), (w - 0.028, 0.188),
                     (w - 0.014, 0.206), (w - 0.004, 0.214), (w + 0.002, 0.204), (w - 0.014, 0.196), (w - 0.045, 0.190),
                     (w - 0.150, 0.180)], seg)
        # Hub and centre lock.
        rim.revolve([(w - 0.085, 0.062), (w - 0.062, 0.052), (w - 0.040, 0.040), (w - 0.032, 0.026), (w - 0.032, 0.0)], max(seg // 3, 8))
        rim.revolve([(w - 0.036, 0.030), (w - 0.004, 0.028), (w + 0.004, 0.018), (w + 0.004, 0.0)], 6 if lv else 8, color=(0.75, 0.6, 0.15, 1))
        spokes = 12 if lv == 0 else (9 if lv == 1 else 5)
        for s in range(spokes):
            a = 2.0 * math.pi * s / spokes
            lean = 0.20 if s % 2 == 0 else -0.04

            def at(x, r, da):
                return (x, r * math.cos(a + da), r * math.sin(a + da))

            rim.tube([at(w - 0.064, 0.048, 0.0), at(w - 0.046, 0.110, lean * 0.6), at(w - 0.030, 0.188, lean)], 0.013, 0.007,
                     samples=1 if lv else 3)
        disc = part(kind + "_disc")
        disc.revolve([(w - 0.135, 0.085), (w - 0.135, 0.166), (w - 0.108, 0.166), (w - 0.108, 0.085), (w - 0.135, 0.085)], max(seg // 2, 12))
        if lv < 2:
            for s in range(18):
                a = 2.0 * math.pi * s / 18
                disc.box((w - 0.1065, 0.142 * math.cos(a), 0.142 * math.sin(a)), (0.003, 0.016, 0.016), rot=(a, 0, 0), color=(0.25, 0.25, 0.25, 1))
        caliper = part(kind + "_caliper", bevel=0.006)
        rings = []
        steps = 6 if lv == 0 else 3
        for i in range(steps + 1):
            a = math.radians(52.0 + 76.0 * i / steps)
            rings.append([(x, r * math.cos(a), r * math.sin(a)) for x, r in
                          ((w - 0.150, 0.118), (w - 0.092, 0.118), (w - 0.092, 0.180), (w - 0.150, 0.180))])
        caliper.loft(rings, flip=True)


# ---------------------------------------------------------------- panel lines and bake

def panel_material(name):
    """The high-poly surface: shut lines, hatches and screws, as a bump the bake picks up."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes["Principled BSDF"]
    geo = nodes.new("ShaderNodeNewGeometry")
    sep = nodes.new("ShaderNodeSeparateXYZ")
    links.new(geo.outputs["Position"], sep.inputs[0])

    def op(kind, a, b=None):
        n = nodes.new("ShaderNodeMath")
        n.operation = kind
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                links.new(v, n.inputs[i])
        return n.outputs[0]

    x = op("ABSOLUTE", sep.outputs["X"])          # game x, mirrored
    y = sep.outputs["Z"]                            # game y (height)
    z = op("MULTIPLY", sep.outputs["Y"], -1.0)      # game z

    def near(v, at, width=0.0055):
        d = op("ABSOLUTE", op("SUBTRACT", v, at))
        return op("MAXIMUM", op("SUBTRACT", 1.0, op("DIVIDE", d, width)), 0.0)

    def inside(v, lo, hi):
        return op("MULTIPLY", op("GREATER_THAN", v, lo), op("LESS_THAN", v, hi))

    def hatch(x0, x1, z0, z1, y0):
        edge = op("MAXIMUM", op("MULTIPLY", op("MAXIMUM", near(z, z0), near(z, z1)), inside(x, x0 - 0.004, x1 + 0.004)),
                  op("MULTIPLY", op("MAXIMUM", near(x, x0), near(x, x1)), inside(z, z0 - 0.004, z1 + 0.004)))
        return op("MULTIPLY", edge, op("GREATER_THAN", y, y0))

    lines = [op("MULTIPLY", near(z, -1.45, 0.006), 1.0), near(z, -2.45), near(z, -0.92),
             op("MULTIPLY", near(y, 0.415), inside(z, -0.30, 1.30)),
             hatch(0.0, 0.11, -2.05, -1.62, 0.34), hatch(0.0, 0.17, -0.86, -0.50, 0.5),
             hatch(0.43, 0.70, 0.02, 0.62, 0.40), hatch(0.0, 0.10, 0.90, 1.55, 0.55)]
    screws = []
    for sx, sz in ((0.075, -2.02), (0.075, -1.66), (0.135, -0.82), (0.135, -0.54), (0.47, 0.06), (0.66, 0.06),
                   (0.47, 0.58), (0.66, 0.58), (0.065, 0.95), (0.065, 1.50), (0.20, -1.42), (0.20, -1.48)):
        dx = op("SUBTRACT", x, sx)
        dz = op("SUBTRACT", z, sz)
        d = op("SQRT", op("ADD", op("MULTIPLY", dx, dx), op("MULTIPLY", dz, dz)))
        screws.append(op("MULTIPLY", op("MAXIMUM", op("SUBTRACT", 1.0, op("DIVIDE", d, 0.012)), 0.0), op("GREATER_THAN", y, 0.3)))
    height = 0.0
    for line in lines + screws:
        height = op("MAXIMUM", height, line) if not isinstance(height, float) else line
    bump = nodes.new("ShaderNodeBump")
    bump.invert = True
    bump.inputs["Strength"].default_value = 1.0
    bump.inputs["Distance"].default_value = 0.0035
    links.new(height, bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def evaluated_copy(obj, collection, name, extra_subdiv=0):
    """The object with its modifiers applied, optionally subdivided further."""
    if extra_subdiv:
        mod = obj.modifiers.new("fine", "SUBSURF")
        mod.subdivision_type = "SIMPLE"
        mod.levels = mod.render_levels = extra_subdiv
        mod.uv_smooth = "NONE"
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    if extra_subdiv:
        obj.modifiers.remove(obj.modifiers["fine"])
    copy = bpy.data.objects.new(name, mesh)
    copy.location = obj.location
    collection.objects.link(copy)
    return copy


def bake(objects):
    """Normal (high to low) and ambient occlusion of the player's car into one texture."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    if scene.world is None:
        scene.world = bpy.data.worlds.new("world")
    scene.world.light_settings.distance = 0.35

    normal = bpy.data.images.new("bake_normal", ATLAS, ATLAS, alpha=True)
    ao = bpy.data.images.new("bake_ao", ATLAS, ATLAS, alpha=True)
    for img, fill in ((normal, (0.5, 0.5, 1.0, 1.0)), (ao, (1.0, 1.0, 1.0, 1.0))):
        img.colorspace_settings.name = "Non-Color"
        img.pixels.foreach_set(np.tile(np.array(fill, dtype=np.float32), ATLAS * ATLAS))

    low_mat = bpy.data.materials.new("low")
    low_mat.use_nodes = True
    target = low_mat.node_tree.nodes.new("ShaderNodeTexImage")
    low_mat.node_tree.nodes.active = target
    high_mat = panel_material("panels")
    work = bpy.data.collections.new("bake")
    scene.collection.children.link(work)

    for o in scene.objects:
        o.hide_render = True
    lows = []
    for o in objects:
        low = evaluated_copy(o, work, o.name + "_low")
        low.data.materials.clear()
        low.data.materials.append(low_mat)
        lows.append((o.name, low))

    # The ground shades the underside.
    ground = bpy.data.meshes.new("ground")
    ground.from_pydata([(-3, -4, 0), (3, -4, 0), (3, 4, 0), (-3, 4, 0)], [], [(0, 1, 2, 3)])
    floor = bpy.data.objects.new("ground", ground)
    work.objects.link(floor)

    baked = [(name, low) for (name, low), o in zip(lows, objects) if o.get("baked")]
    high_copies = {}
    for o in objects:
        if o.get("baked"):
            high = evaluated_copy(o, work, o.name + "_high", 2)
            high.data.materials.clear()
            high.data.materials.append(high_mat)
            high.hide_render = True
            high_copies[o.name] = high

    def select(active, others=()):
        bpy.ops.object.select_all(action="DESELECT")
        for o in others:
            o.select_set(True)
        active.select_set(True)
        bpy.context.view_layer.objects.active = active

    target.image = ao
    for name, low in baked:
        select(low)
        bpy.ops.object.bake(type="AO", use_clear=False, margin=6)
    print("ambient occlusion baked")

    target.image = normal
    for _name, low in lows:
        low.hide_render = True
    floor.hide_render = True
    for name, low in baked:
        high = high_copies[name]
        high.hide_render = False
        low.hide_render = False
        select(low, [high])
        bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=0.0009, max_ray_distance=0.0022,
                            use_clear=False, margin=6, normal_space="TANGENT")
        high.hide_render = True
        low.hide_render = True
    print("normals baked")

    n = np.empty(ATLAS * ATLAS * 4, dtype=np.float32)
    a = np.empty(ATLAS * ATLAS * 4, dtype=np.float32)
    normal.pixels.foreach_get(n)
    ao.pixels.foreach_get(a)
    out = np.ones(ATLAS * ATLAS * 4, dtype=np.float32)
    out[0::4] = n[0::4]
    out[1::4] = n[1::4]
    out[2::4] = a[0::4]
    packed = bpy.data.images.new("car_maps", ATLAS, ATLAS, alpha=False)
    packed.colorspace_settings.name = "Non-Color"
    packed.pixels.foreach_set(out)
    packed.filepath_raw = os.path.join(OUT, "car_maps.png")
    packed.file_format = "PNG"
    packed.save()

    for o in list(work.objects):
        bpy.data.objects.remove(o)
    bpy.data.collections.remove(work)
    for o in scene.objects:
        o.hide_render = False


# ---------------------------------------------------------------- export

def export(lv, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    known = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    wanted = {"filepath": os.path.join(OUT, "car_%d.glb" % lv), "export_format": "GLB", "use_selection": True,
              "export_apply": True, "export_yup": True, "export_texcoords": True, "export_normals": True,
              "export_tangents": False, "export_materials": "NONE", "export_vertex_color": "ACTIVE",
              "export_active_vertex_color_when_no_material": True, "export_animations": False, "export_skins": False,
              "export_morph": False}
    bpy.ops.export_scene.gltf(**{k: v for k, v in wanted.items() if k in known})


def triangles(objects):
    graph = bpy.context.evaluated_depsgraph_get()
    total, counts = 0, {}
    for o in objects:
        mesh = o.evaluated_get(graph).to_mesh()
        mesh.calc_loop_triangles()
        counts[o.name] = len(mesh.loop_triangles)
        o.evaluated_get(graph).to_mesh_clear()
    for name, count in counts.items():
        times = 4 if name.startswith(("front_", "rear_")) else 1
        if name.startswith(("front_", "rear_")):
            times = 2
        if name.startswith("helmet_trim") and not name.endswith("_0"):
            times = 0
        total += count * times
    return total, counts


def main():
    os.makedirs(OUT, exist_ok=True)
    skip_bake = "--no-bake" in sys.argv
    # Level 0 decides where everything sits in the texture, so it is laid out first.
    build_car(0)
    ATLAS_MAP.pack()
    for lv in range(len(LEVELS)):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        parts = build_car(lv)
        collection = bpy.context.scene.collection
        objects = []
        for name, p in parts.items():
            if not p.faces:
                continue
            obj = p.build(collection)
            obj["baked"] = bool(p.baked)
            objects.append(obj)
        total, counts = triangles(objects)
        print("level %d: %d triangles a car, %d objects" % (lv, total, len(objects)))
        print("  ", " ".join("%s=%d" % kv for kv in sorted(counts.items(), key=lambda kv: -kv[1])))
        if lv == 0:
            if not skip_bake:
                bake(objects)
        export(lv, objects)
    print("written to", OUT)


main()
