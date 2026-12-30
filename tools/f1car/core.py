"""Shared tools for the car's parts: splines, the texture atlas, the mesh builder.

Coordinates are the game's: x right, y up, z back (forward is -z), origin on the ground
between the axles.  A part module's `build(car)` asks `car.part(...)` for the objects it
adds to; an object is "<group>_<material>", plus "_v<n>" where teams differ in shape.
"""
import math

import bmesh
import bpy
from mathutils import Vector

FRONT_Z, REAR_Z = -1.80, 1.70
WHEEL_R, TRACK_X = 0.34, 0.82
RIM_R = 0.235                # 18 inch rim
ATLAS = 4096

# Per level: ring samples, length samples per span, wheel segments, subdivisions.
LEVELS = [
    {"ring": 32, "span": 4, "wheel": 96, "subdiv": 1, "bevel": 2, "tube": 12, "profile": 4},
    {"ring": 13, "span": 2, "wheel": 24, "subdiv": 0, "bevel": 0, "tube": 5, "profile": 1},
    {"ring": 7, "span": 1, "wheel": 9, "subdiv": 0, "bevel": 0, "tube": 3, "profile": 1},
    {"ring": 6, "span": 1, "wheel": 8, "subdiv": 0, "bevel": 0, "tube": 3, "profile": 1},
]

BAKED = ("paint", "matte", "carbon")
SHAPED = {"nose": 0, "pod": 1, "plate": 2}


def B(p):
    """Game coordinates to Blender's (z up, y forward)."""
    return (p[0], -p[2], p[1])


def catmull(p0, p1, p2, p3, t):
    t2, t3 = t * t, t * t * t
    return tuple(0.5 * (2 * b + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3)
                 for a, b, c, d in zip(p0, p1, p2, p3))


def spline(keys, samples):
    """Smooth curve through `keys` (tuples of any width), `samples` steps per span."""
    if samples <= 1:
        return [tuple(k) for k in keys]
    out = []
    for i in range(len(keys) - 1):
        p0 = keys[max(i - 1, 0)]
        p3 = keys[min(i + 2, len(keys) - 1)]
        for k in range(samples):
            out.append(catmull(p0, keys[i], keys[i + 1], p3, k / samples))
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


class Atlas:
    """Rectangles of the baked maps, shared by every level of detail."""

    def __init__(self):
        self.sizes, self.rects, self.frozen = {}, {}, False

    def want(self, name, w, h):
        if not self.frozen:
            # Paint carries the panel lines; bare carbon only needs its soft shading.
            k = 0.28 if "_carbon" in name else (0.5 if "_matte" in name or "mirror" in name else 1.0)
            self.sizes[name] = (max(w, 0.02) * k, max(h, 0.02) * k)

    def pack(self):
        density = 1100.0
        while True:
            x = y = row = 0
            rects, ok = {}, True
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
                area = {}
                for name, (w, h) in self.sizes.items():
                    key = name.split("/")[0]
                    area[key] = area.get(key, 0.0) + w * h
                print("atlas area:", " ".join("%s=%.2f" % kv for kv in sorted(area.items(), key=lambda kv: -kv[1])[:14]))
                print("atlas: %d patches at %.0f px/m" % (len(rects), density))
                return
            density *= 0.96

    def uv(self, name, u, v):
        x, y, w, h = self.rects.get(name, (0.0, 0.0, 0.0005, 0.0005))
        return (x + u * w, y + v * h)


ATLAS_MAP = Atlas()


class Part:
    """One exported object: faces gathered from any number of surfaces."""

    def __init__(self, name, lv, baked=False, subdiv=False, bevel=0.0, variant=-1):
        self.name, self.lv, self.baked = name, lv, baked
        self.subdiv = subdiv and LEVELS[lv]["subdiv"] > 0
        self.bevel, self.variant = bevel, variant
        self.verts, self.faces, self.uvs, self.colors = [], [], [], []
        self.creases = []          # edges that stay sharp under subdivision
        self.patch = 0
        self.tint = (1.0, 1.0, 1.0, 1.0)     # vertex colour of what is added next

    def vert(self, p):
        self.verts.append(B(p))
        return len(self.verts) - 1

    def face(self, idx, uvs, color=None):
        self.faces.append(idx)
        self.uvs.append(uvs)
        self.colors.append(color or self.tint)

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

    def body(self, keys, cx=0.0, side=0.0, samples=None, **kw):
        """Loft of superellipse sections.  keys: (z, cx, half width, bottom, top, e_top, e_bottom, undercut)."""
        lv = LEVELS[self.lv]
        rings = []
        for k in spline(keys, lv["span"] if samples is None else samples):
            z, x, hw, bottom, top, et, eb, uc = k
            ring = superellipse(cx + x, max(hw, 0.003), bottom, max(top, bottom + 0.005), et, eb, lv["ring"], uc, side)
            rings.append([(px, py, z) for px, py in ring])
        self.loft(rings, **kw)

    def tube(self, points, rx, ry=None, samples=None, color=None, taper=None, sides=None):
        """An elliptical tube along a smooth path; rx is across, ry up (airfoil-like when flat)."""
        lv = LEVELS[self.lv]
        ry = rx if ry is None else ry
        samples = lv["span"] * 2 if samples is None else samples
        path = [Vector(p) for p in spline(points, samples if len(points) > 2 else 1)]
        n = lv["tube"] if sides is None else sides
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

    def airfoil(self, stations, flip=False, samples=None, per=None, color=None):
        """A wing element lofted across the span.  stations: (x, z_front, y, chord, angle, thickness)."""
        lv = LEVELS[self.lv]
        per = max(lv["ring"] // 2, 3) if per is None else per
        rings = []
        for x, zf, y, chord, angle, thick in spline(stations, lv["span"] if samples is None else samples):
            ca, sa = math.cos(angle), math.sin(angle)
            upper, lower = [], []
            for i in range(per + 1):
                u = 0.5 - 0.5 * math.cos(math.pi * i / per)
                t = 5.0 * thick * (0.2969 * math.sqrt(u) - 0.126 * u - 0.3516 * u * u + 0.2843 * u ** 3 - 0.1036 * u ** 4)
                camber = 0.09 * 4.0 * u * (1.0 - u)        # downforce wing: camber hangs below
                upper.append((u, -camber + t + 0.0012))
                lower.append((u, -camber - t - 0.0012))
            loop = upper + lower[::-1]
            ring = []
            for u, v in loop:
                z = u * chord * ca - v * chord * sa
                h = u * chord * sa + v * chord * ca
                ring.append((x, y + h, zf + z))
            rings.append(ring)
        forward = stations[-1][0] > stations[0][0]
        self.loft(rings, flip=(not forward) != flip, color=color)

    def shell(self, sections, thickness, color=None):
        """A thin curved plate: `sections` are rows of points on its outer face, running along
        the car; the inner face lies `thickness` towards the car's centre line."""
        side = 1.0 if sections[0][0][0] > 0.0 else -1.0
        rings = []
        for row in sections:
            outer = list(row)
            inner = [(x - side * thickness, y, z) for x, y, z in reversed(row)]
            ring = outer + inner
            rings.append(ring if side > 0.0 else ring[::-1])
        self.loft(rings, color=color)

    def revolve(self, profile, segments, color=None, cx=0.0, cy=0.0, cz=0.0, u_repeat=8.0, start=0.0, sweep=None):
        """Surface of revolution about the x axis.  profile: (x, radius).  `start`/`sweep`
        in radians give a sector instead of the whole turn (its ends stay open)."""
        full = sweep is None
        sweep = 2.0 * math.pi if full else sweep
        count = segments if full else segments + 1
        ids = []
        for x, r in profile:
            ids.append([self.vert((cx + x, cy + r * math.cos(start + sweep * i / segments), cz + r * math.sin(start + sweep * i / segments)))
                        for i in range(count)])
        length = [0.0]
        for a, b in zip(profile, profile[1:]):
            length.append(length[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
        total = length[-1] or 1.0
        for p in range(len(profile) - 1):
            for i in range(segments):
                j = (i + 1) % count if full else i + 1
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

    def stud(self, at, normal, radius, height, color=None):
        """A bolt, fastener or boss: a short round stub standing out along `normal`."""
        a = Vector(at)
        n = Vector(normal).normalized()
        self.tube([tuple(a - n * height * 0.4), tuple(a + n * height * 0.6)], radius, color=color, sides=max(LEVELS[self.lv]["tube"] // 2, 5))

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
        mesh.set_sharp_from_angle(angle=math.radians(42.0))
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


class Car:
    """The parts of one level of detail."""

    def __init__(self, lv):
        self.lv = lv
        self.level = LEVELS[lv]
        self.parts = {}

    def part(self, key, variant=-1, **kw):
        """The object called `key` ("group_material"), made on first use.  From the middle
        distance down, the small materials are drawn as bare carbon."""
        material = key.rsplit("_", 1)[-1]
        if self.lv >= 2 and material in ("metal", "fabric", "rubber", "glass", "matte") and not key.startswith(("helm", "front_", "rear_")):
            key = key.rsplit("_", 1)[0] + "_carbon"
            material = "carbon"
        name = key if variant < 0 else "%s_v%d" % (key, variant)
        if name not in self.parts:
            if material in BAKED:
                kw.setdefault("baked", True)
            self.parts[name] = Part(name, self.lv, variant=variant, **kw)
        return self.parts[name]
