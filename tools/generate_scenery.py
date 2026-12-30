"""Builds the trees and the trackside art of APEX 24.

Run with Blender, from the project root:
    blender --background --factory-startup --python tools/generate_scenery.py

Writes into assets/models/scenery/:
    trees.glb        eight plants, each as <name>_near and <name>_mid
    foliage.png      the leaf cards: pine spray (left half), broadleaf cluster (right half)
    tree_far.png     4 x 2 billboard atlas of the same eight plants (R leaf, G bark, A cover)
    adverts.png      eight invented brands, one per row

Everything is made here from code; nothing is downloaded or copied.
"""

import math
import os
import random
import struct
import zlib

import bpy
import numpy as np

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "models", "scenery")

FOLIAGE_W, FOLIAGE_H = 1024, 512
# A small solid patch in the corner of the leaf atlas; trunks and limbs are mapped onto it.
BARK_UV = (10.0 / FOLIAGE_W, 10.0 / FOLIAGE_H)

# The order is the billboard atlas order and must match TreeLibrary.NAMES.
NAMES = ["pine_a", "pine_b", "pine_c", "broad_a", "broad_b", "broad_c", "cypress", "bush"]


def write_png(path, rgba):
    """rgba: uint8 array (h, w, 4), first row at the top."""
    h, w, _ = rgba.shape
    raw = b"".join(b"\x00" + rgba[y].tobytes() for y in range(h))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


# ---------------------------------------------------------------- leaf cards

def stroke(lum, cover, a, b, width, value):
    """A tapered line from a to b (pixels), painted over what is there."""
    h, w = lum.shape
    pad = width + 1
    x0, x1 = max(int(min(a[0], b[0]) - pad), 0), min(int(max(a[0], b[0]) + pad) + 1, w)
    y0, y1 = max(int(min(a[1], b[1]) - pad), 0), min(int(max(a[1], b[1]) + pad) + 1, h)
    if x0 >= x1 or y0 >= y1:
        return
    ys, xs = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = np.clip(((xs - a[0]) * dx + (ys - a[1]) * dy) / max(dx * dx + dy * dy, 1e-6), 0.0, 1.0)
    dist = np.hypot(xs - a[0] - dx * t, ys - a[1] - dy * t)
    inside = dist <= width * (1.0 - 0.6 * t)
    lum[y0:y1, x0:x1][inside] = value
    cover[y0:y1, x0:x1][inside] = 1.0


def leaf(lum, cover, centre, angle, length, breadth, value):
    """A pointed leaf with a darker midrib."""
    h, w = lum.shape
    pad = int(length) + 1
    x0, x1 = max(int(centre[0]) - pad, 0), min(int(centre[0]) + pad, w)
    y0, y1 = max(int(centre[1]) - pad, 0), min(int(centre[1]) + pad, h)
    if x0 >= x1 or y0 >= y1:
        return
    ys, xs = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    c, s = math.cos(angle), math.sin(angle)
    along = (xs - centre[0]) * c + (ys - centre[1]) * s
    across = -(xs - centre[0]) * s + (ys - centre[1]) * c
    t = np.clip(along / length, -1.0, 1.0)
    inside = (np.abs(along) <= length) & (np.abs(across) <= breadth * (1.0 - t * t))
    shade = np.where(np.abs(across) < 1.0, value * 0.72, value * (1.0 - 0.18 * (across > 0)))
    lum[y0:y1, x0:x1][inside] = shade[inside]
    cover[y0:y1, x0:x1][inside] = 1.0


def foliage_atlas():
    rng = random.Random(24)
    lum = np.zeros((FOLIAGE_H, FOLIAGE_W), np.float32)
    cover = np.zeros_like(lum)
    # Pine: a branch from the trunk side (left) to the tip, needles raked forward.
    stroke(lum, cover, (16, 256), (496, 256), 9.0, 0.45)
    for k in range(17):
        u = 30 + k * 27 + rng.uniform(-8, 8)
        reach = 210.0 * math.sin(math.pi * min((u + 40) / 560.0, 1.0)) ** 0.7
        for side in (-1, 1):
            end = (u + reach * 0.55, 256 + side * reach * rng.uniform(0.75, 1.05))
            stroke(lum, cover, (u, 256), end, 4.0, 0.5)
            for n in range(22):
                t = n / 22.0
                p = (u + (end[0] - u) * t, 256 + (end[1] - 256) * t)
                for lean in (-1, 1):
                    tip = (p[0] + rng.uniform(16, 30), p[1] + lean * rng.uniform(10, 24) + side * 6)
                    stroke(lum, cover, p, tip, 3.4, rng.uniform(0.55, 1.0))
    # Broadleaf: a ragged cluster of leaves.
    for k in range(330):
        r = 236.0 * math.sqrt(rng.random())
        a = rng.uniform(0, math.tau)
        centre = (768 + r * math.cos(a), 256 + r * math.sin(a))
        leaf(lum, cover, centre, a + rng.uniform(-1.2, 1.2), rng.uniform(19, 33), rng.uniform(9, 16),
             rng.uniform(0.5, 1.0) * (0.85 + 0.15 * (k / 330.0)))
    lum[cover == 0.0] = 0.7          # so mipmaps never bleed dark into the edges
    lum[0:24, 0:24] = 1.0
    cover[0:24, 0:24] = 1.0
    return lum, cover


# ---------------------------------------------------------------- plant geometry
# Blender space: z up.  Each face is (corners, uvs in image space, brightness).

def card(faces, corners, cell, shade):
    u0, u1 = (0.02, 0.5) if cell == "pine" else (0.5, 1.0)
    uvs = [(u0, 0.02), (u1, 0.02), (u1, 0.98), (u0, 0.98)]
    faces.append((corners, uvs, shade))


def limb(faces, a, b, ra, rb, sides=5):
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    d /= np.linalg.norm(d)
    side = np.cross(d, [0.0, 0.0, 1.0] if abs(d[2]) < 0.9 else [1.0, 0.0, 0.0])
    side /= np.linalg.norm(side)
    up = np.cross(side, d)
    for i in range(sides):
        r0 = side * math.cos(math.tau * i / sides) + up * math.sin(math.tau * i / sides)
        r1 = side * math.cos(math.tau * (i + 1) / sides) + up * math.sin(math.tau * (i + 1) / sides)
        faces.append(([a + r0 * ra, a + r1 * ra, b + r1 * rb, b + r0 * rb], [BARK_UV] * 4, 1.0))


def pine(seed, height, radius, mid):
    rng = random.Random(seed)
    faces = []
    limb(faces, (0, 0, 0), (0, 0, height * 0.9), height * 0.02, 0.02, 4 if mid else 6)
    layers = 7 if mid else 15
    for i in range(layers):
        t = i / (layers - 1)
        h = height * (0.17 + 0.74 * t) + rng.uniform(-0.2, 0.2)
        reach = radius * (1.0 - t) ** 0.75 + 0.45
        n = 4 if mid else rng.choice((5, 6, 6, 7))
        turn = rng.uniform(0, math.tau)
        for k in range(n):
            a = turn + math.tau * k / n + rng.uniform(-0.25, 0.25)
            r = reach * rng.uniform(0.75, 1.15)
            out = np.array([math.cos(a), math.sin(a), 0.0])
            side = np.array([-math.sin(a), math.cos(a), 0.0])
            half = r * (0.85 if mid else 0.6)
            root = np.array([0, 0, h + 0.18 * r])
            knee = out * r * 0.55 + [0, 0, h + 0.05]
            tip = out * r + [0, 0, h - rng.uniform(0.18, 0.42) * r]
            shade = (0.55 + 0.45 * t) * rng.uniform(0.82, 1.12)
            if mid:
                faces.append(([root - side * half * 0.4, tip - side * half, tip + side * half, root + side * half * 0.4],
                              [(0.02, 0.02), (0.5, 0.02), (0.5, 0.98), (0.02, 0.98)], shade))
                continue
            # Two panels, bent at the knee so the branch arches.
            faces.append(([root - side * half * 0.35, knee - side * half, knee + side * half, root + side * half * 0.35],
                          [(0.02, 0.02), (0.27, 0.02), (0.27, 0.98), (0.02, 0.98)], shade * 0.9))
            faces.append(([knee - side * half, tip - side * half * 0.6, tip + side * half * 0.6, knee + side * half],
                          [(0.27, 0.02), (0.5, 0.02), (0.5, 0.98), (0.27, 0.98)], shade))
    for k in range(2 if mid else 3):
        a = math.pi * k / (2 if mid else 3)
        side = np.array([math.cos(a), math.sin(a), 0.0]) * radius * 0.2
        base, top = np.array([0, 0, height * 0.82]), np.array([0, 0, height])
        faces.append(([base - side, top - side * 0.2, top + side * 0.2, base + side],
                      [(0.02, 0.02), (0.5, 0.35), (0.5, 0.65), (0.02, 0.98)], 1.05))
    return faces


def clusters(faces, rng, lumps, count, size, low, high):
    """Cards spread over the surfaces of a few overlapping lumps, facing every way."""
    for i in range(count):
        centre, r = lumps[i % len(lumps)]
        while True:
            d = np.array([rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)])
            if 0.05 < d.dot(d) <= 1.0:
                break
        d /= np.linalg.norm(d)
        p = np.array(centre) + d * r * rng.uniform(0.6, 1.0)
        # Roughly tangent to the lump, with plenty of scatter.
        n = d + np.array([rng.uniform(-0.7, 0.7) for _ in range(3)])
        n /= np.linalg.norm(n)
        a = np.cross(n, [0.0, 0.0, 1.0] if abs(n[2]) < 0.9 else [1.0, 0.0, 0.0])
        a /= np.linalg.norm(a)
        b = np.cross(n, a)
        spin = rng.uniform(0, math.tau)
        a, b = a * math.cos(spin) + b * math.sin(spin), b * math.cos(spin) - a * math.sin(spin)
        h = size * rng.uniform(0.75, 1.25) * 0.5
        height = (p[2] - low) / max(high - low, 0.1)
        shade = (0.5 + 0.55 * min(max(height, 0.0), 1.0)) * rng.uniform(0.82, 1.15)
        card(faces, [p - a * h - b * h, p + a * h - b * h, p + a * h + b * h, p - a * h + b * h], "broad", shade)


def broadleaf(seed, height, radius, mid):
    rng = random.Random(seed)
    faces = []
    fork = height * 0.34
    limb(faces, (0, 0, 0), (0, 0, fork), height * 0.034, height * 0.022, 4 if mid else 6)
    lumps = [((0.0, 0.0, height * 0.68), radius * 0.72)]
    for k in range(5):
        a = math.tau * k / 5 + rng.uniform(-0.4, 0.4)
        out = radius * rng.uniform(0.45, 0.68)
        at = (math.cos(a) * out, math.sin(a) * out, height * rng.uniform(0.5, 0.76))
        lumps.append((at, radius * rng.uniform(0.38, 0.52)))
        if not mid:
            limb(faces, (0, 0, fork * rng.uniform(0.85, 1.0)), at, height * 0.014, 0.03, 4)
    lumps.append(((rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), height * 0.86), radius * 0.4))
    clusters(faces, rng, lumps, 44 if mid else 190, radius * (0.85 if mid else 0.52), height * 0.3, height)
    return faces


def cypress(mid):
    rng = random.Random(61)
    faces = []
    limb(faces, (0, 0, 0), (0, 0, 1.2), 0.2, 0.15, 4 if mid else 5)
    lumps = [((0, 0, z), r) for z, r in ((1.7, 0.85), (3.0, 1.05), (4.4, 1.0), (5.8, 0.82), (7.0, 0.6), (8.0, 0.38))]
    clusters(faces, rng, lumps, 36 if mid else 150, 1.5 if mid else 0.9, 1.0, 8.6)
    return faces


def bush(mid):
    rng = random.Random(77)
    faces = []
    lumps = [((0, 0, 0.62), 0.75)]
    for k in range(3):
        a = math.tau * k / 3 + 0.4
        lumps.append(((math.cos(a) * 0.55, math.sin(a) * 0.55, 0.45), 0.55))
    clusters(faces, rng, lumps, 14 if mid else 60, 1.1 if mid else 0.68, 0.0, 1.4)
    return faces


def plants(mid):
    return {
        "pine_a": pine(1, 9.8, 2.5, mid), "pine_b": pine(2, 11.4, 2.3, mid), "pine_c": pine(3, 8.2, 2.9, mid),
        "broad_a": broadleaf(4, 7.8, 3.1, mid), "broad_b": broadleaf(5, 9.0, 3.0, mid),
        "broad_c": broadleaf(6, 6.6, 2.9, mid), "cypress": cypress(mid), "bush": bush(mid),
    }


def make_object(name, faces):
    verts, polys = [], []
    for corners, _, _ in faces:
        polys.append(tuple(range(len(verts), len(verts) + len(corners))))
        verts.extend(tuple(float(v) for v in c) for c in corners)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], polys)
    uv = mesh.uv_layers.new(name="UVMap")
    col = mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    loop = 0
    for _, uvs, shade in faces:
        for k in range(4):
            uv.data[loop].uv = (uvs[k][0], 1.0 - uvs[k][1])
            s = min(shade, 1.0)
            col.data[loop].color = (s, s, s, 1.0)
            loop += 1
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def export(objects):
    for o in bpy.context.scene.objects:
        o.select_set(o in objects)
    known = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    wanted = {"filepath": os.path.join(OUT, "trees.glb"), "export_format": "GLB", "use_selection": True,
              "export_apply": True, "export_yup": True, "export_texcoords": True, "export_normals": True,
              "export_tangents": False, "export_materials": "NONE", "export_vertex_color": "ACTIVE",
              "export_active_vertex_color_when_no_material": True, "export_animations": False,
              "export_skins": False, "export_morph": False}
    bpy.ops.export_scene.gltf(**{k: v for k, v in wanted.items() if k in known})


# ---------------------------------------------------------------- billboards

def raster(triangle, depth_buffer, paint):
    """Calls paint(mask, ys, xs, w0, w1, w2) for the pixels of a screen triangle that are nearest."""
    (ax, ay, az), (bx, by, bz), (cx, cy, cz) = triangle
    h, w = depth_buffer.shape
    x0, x1 = max(int(min(ax, bx, cx)), 0), min(int(max(ax, bx, cx)) + 2, w)
    y0, y1 = max(int(min(ay, by, cy)), 0), min(int(max(ay, by, cy)) + 2, h)
    area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
    if x0 >= x1 or y0 >= y1 or abs(area) < 1e-9:
        return
    ys, xs = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    w1 = ((xs - ax) * (cy - ay) - (cx - ax) * (ys - ay)) / area
    w2 = ((bx - ax) * (ys - ay) - (xs - ax) * (by - ay)) / area
    w0 = 1.0 - w1 - w2
    mask = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
    mask &= (w0 * az + w1 * bz + w2 * cz) < depth_buffer[y0:y1, x0:x1]
    if mask.any():
        paint(mask, (slice(y0, y1), slice(x0, x1)), w0, w1, w2, w0 * az + w1 * bz + w2 * cz)


def billboard(faces, lum, cover, cell_w=256, cell_h=512):
    pts = np.array([c for corners, _, _ in faces for c in corners])
    half = float(np.abs(pts[:, 0]).max())
    top = float(pts[:, 2].max())
    w, h = cell_w * 2, cell_h * 2
    leaf_c = np.zeros((h, w), np.float32)
    bark_c = np.zeros_like(leaf_c)
    alpha = np.zeros_like(leaf_c)
    depth = np.full((h, w), 1e9, np.float32)
    for corners, uvs, shade in faces:
        screen = [((c[0] / half * 0.5 + 0.5) * (w - 1), (1.0 - c[2] / top) * (h - 1), c[1]) for c in corners]
        bark = uvs[0] == BARK_UV
        for tri in ((0, 1, 2), (0, 2, 3)):
            def paint(mask, where, w0, w1, w2, z, tri=tri):
                u = w0 * uvs[tri[0]][0] + w1 * uvs[tri[1]][0] + w2 * uvs[tri[2]][0]
                v = w0 * uvs[tri[0]][1] + w1 * uvs[tri[1]][1] + w2 * uvs[tri[2]][1]
                px = np.clip((u * FOLIAGE_W).astype(int), 0, FOLIAGE_W - 1)
                py = np.clip((v * FOLIAGE_H).astype(int), 0, FOLIAGE_H - 1)
                hit = mask & (cover[py, px] > 0.5)
                depth[where][hit] = z[hit]
                alpha[where][hit] = 1.0
                value = lum[py, px] * min(shade, 1.0)
                leaf_c[where][hit] = 0.0 if bark else value[hit]
                bark_c[where][hit] = value[hit] if bark else 0.0
            raster([screen[i] for i in tri], depth, paint)
    out = np.zeros((cell_h, cell_w, 4), np.float32)

    def shrink(a):
        return (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) * 0.25

    cov = shrink(alpha)
    norm = np.maximum(cov, 1e-6)
    out[..., 0] = shrink(leaf_c) / norm
    out[..., 1] = shrink(bark_c) / norm
    out[..., 3] = cov
    # Fill the empty pixels with a mid tone so filtering does not darken the outline.
    out[..., 0][cov == 0] = 0.55
    return (out * 255 + 0.5).astype(np.uint8), (half * 2.0, top)


# ---------------------------------------------------------------- adverts

BRANDS = [
    ("VELOCE OIL", (184, 15, 20), (255, 210, 0)),
    ("LUMEN FUELS", (0, 120, 130), (240, 250, 250)),
    ("ZAP ENERGY", (245, 200, 0), (20, 20, 30)),
    ("CHROMA", (255, 110, 0), (25, 25, 30)),
    ("KVANT", (20, 56, 166), (240, 242, 248)),
    ("BOREAL AIR", (14, 92, 62), (206, 220, 0)),
    ("MIRAVO", (236, 236, 232), (110, 30, 150)),
    ("ORBITA TYRES", (18, 18, 20), (255, 196, 0)),
]


def text_triangles(body):
    curve = bpy.data.curves.new("text", type="FONT")
    curve.body = body
    curve.size = 1.0
    curve.offset = 0.022           # heavier letters
    curve.shear = 0.28             # leaning into the run
    obj = bpy.data.objects.new("text", curve)
    bpy.context.scene.collection.objects.link(obj)
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    mesh.calc_loop_triangles()
    tris = [[(mesh.vertices[i].co.x, mesh.vertices[i].co.y) for i in t.vertices] for t in mesh.loop_triangles]
    bpy.data.objects.remove(obj)
    return tris


def adverts():
    row_w, row_h = 1024, 128
    atlas = np.zeros((row_h * len(BRANDS), row_w, 4), np.uint8)
    for k, (name, back, ink) in enumerate(BRANDS):
        tris = text_triangles(name)
        xs = [p[0] for t in tris for p in t]
        ys = [p[1] for t in tris for p in t]
        big_w, big_h = row_w * 2, row_h * 2
        scale = min(big_w * 0.74 / (max(xs) - min(xs)), big_h * 0.62 / (max(ys) - min(ys)))
        left = big_w * 0.56 - (max(xs) - min(xs)) * scale * 0.5
        base = big_h * 0.5 + (max(ys) - min(ys)) * scale * 0.5
        mask_full = np.zeros((big_h, big_w), np.float32)
        depth = np.full((big_h, big_w), 1e9, np.float32)
        for t in tris:
            screen = [(left + (x - min(xs)) * scale, base - (y - min(ys)) * scale, 0.0) for x, y in t]

            def paint(mask, where, w0, w1, w2, z):
                mask_full[where][mask] = 1.0
            raster(screen, depth, paint)
        # A badge before the name: slanted bars, different for each brand.
        gy, gx = np.mgrid[0:big_h, 0:big_w].astype(np.float32)
        slant = gx + gy * 0.45
        start = left - big_h * 1.05
        for bar in range(1 + k % 3):
            a = start + bar * 62.0
            inside = (slant > a) & (slant < a + 38.0) & (gy > big_h * 0.2) & (gy < big_h * 0.8)
            mask_full[inside] = 1.0
        mask_full[big_h - 22:big_h - 8, :] = 1.0
        m = (mask_full[0::2, 0::2] + mask_full[1::2, 0::2] + mask_full[0::2, 1::2] + mask_full[1::2, 1::2]) * 0.25
        row = np.array(back, np.float32)[None, None, :] * (1 - m[..., None]) + np.array(ink, np.float32)[None, None, :] * m[..., None]
        atlas[k * row_h:(k + 1) * row_h, :, :3] = row.astype(np.uint8)
        atlas[k * row_h:(k + 1) * row_h, :, 3] = 255
    return atlas


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    os.makedirs(OUT, exist_ok=True)

    lum, cover = foliage_atlas()
    foliage = np.zeros((FOLIAGE_H, FOLIAGE_W, 4), np.uint8)
    foliage[..., :3] = (lum[..., None] * 255 + 0.5).astype(np.uint8)
    foliage[..., 3] = (cover * 255).astype(np.uint8)
    write_png(os.path.join(OUT, "foliage.png"), foliage)

    near, mid = plants(False), plants(True)
    objects = []
    far = np.zeros((1024, 1024, 4), np.uint8)
    sizes = {}
    for index, name in enumerate(NAMES):
        objects.append(make_object(name + "_near", near[name]))
        objects.append(make_object(name + "_mid", mid[name]))
        cell, sizes[name] = billboard(near[name], lum, cover)
        col, row = index % 4, index // 4
        far[row * 512:(row + 1) * 512, col * 256:(col + 1) * 256] = cell
    write_png(os.path.join(OUT, "tree_far.png"), far)
    export(objects)
    write_png(os.path.join(OUT, "adverts.png"), adverts())

    for name in NAMES:
        print("%-8s near %4d tris  mid %3d tris  billboard %.2f x %.2f m"
              % (name, len(near[name]) * 2, len(mid[name]) * 2, *sizes[name]))


main()
