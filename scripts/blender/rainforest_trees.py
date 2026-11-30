"""KAHLSCHLAG – Regenwald-Baeume (CC0, eigene Arbeit), prozedural erzeugt.

Aufruf (Blender 4.2+ / 5.x):
    blender -b --factory-startup -P scripts/blender/rainforest_trees.py -- assets/models/trees docs/art
oder ueber das Blender-MCP: globale Variable OUT_DIR setzen und Datei per exec ausfuehren.
Erzeugt je Baum full/_mid/_far, Stuempfe, Stamm, eine Palette und eine Vorschau.
"""

import math
import os
import random
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import kahl_lowpoly as K  # noqa: E402

importlib.reload(K)

PAL = K.Palette('rainforest_palette', [
    ('leaf_dark', '2e7d32'), ('leaf_mid', '4caf50'), ('leaf_light', '8bc34a'),
    ('bark_dark', '6d4c41'), ('bark_light', '8d6e63'), ('pink', 'ff6b5a'), ('orange', 'f4a259'),
], [
    ('cut_light', 'e8c9a0'), ('cut_ring', 'b5835a'), ('moss', '6b8e23'), ('moss_light', '9ccc65'),
    ('brom_red', 'e5484d'), ('brom_yellow', 'f2c94c'), ('liana', '558b2f'), ('weathered', '8a7f73'),
])

BUDGET = {
    'tree_emergent': 4200, 'tree_canopy_a': 3500, 'tree_canopy_b': 3500, 'tree_blossom': 3500,
    'tree_palm': 400, 'tree_young': 3500, 'stump_fresh': 140, 'stump_old': 140, 'log_cut': 200,
}
MID_BUDGET, FAR_BUDGET = 220, 60
TREES = ['tree_emergent', 'tree_canopy_a', 'tree_canopy_b', 'tree_blossom', 'tree_palm', 'tree_young']
Z = Vector((0, 0, 1))


def bark_fn(rng, base=3):
    table = [rng.choice((-1, 0, 0, 1)) for _ in range(64)]

    def fn(k, i):
        fam = 'bark_light' if k % 2 == 0 else 'bark_dark'
        return PAL.cell(fam, base + table[(k * 7 + i * 3) % 64])
    return fn


def axis_at(pts, z):
    for a, b in zip(pts, pts[1:]):
        if a[2] <= z <= b[2]:
            t = (z - a[2]) / max(b[2] - a[2], 1e-6)
            return Vector(a).lerp(Vector(b), t)
    return Vector(pts[-1])


def bez(p0, p1, p2, n):
    p0, p1, p2 = Vector(p0), Vector(p1), Vector(p2)
    return [p0 * (1 - t) ** 2 + p1 * 2 * (1 - t) * t + p2 * t * t for t in (i / (n - 1) for i in range(n))]


def add_clump(mb, info, center, radii, fam, rng, base=3, sub=1):
    info['crown'].append((Vector(center), tuple(radii), fam))
    K.add_shape(mb, K.ico(sub), center, radii, rng, K.shade_by_normal(PAL, fam, base, rng), jitter=0.07,
                rot=rng.uniform(0, 6.3), smooth=True)


def add_branch(mb, info, start, end, r0, r1, rng, lift=1.2, sides=5):
    start, end = Vector(start), Vector(end)
    mid = (start + end) / 2 + Z * lift
    pts = bez(start, mid, end, 3)
    K.add_tube(mb, pts, [r0, (r0 + r1) / 2, r1], sides, bark_fn(rng, 3), rng=rng, wobble=0.05)
    info['branches'].append(pts)
    return pts


def add_fin(mb, info, ang, r0, L, H, thick, segs, bend, rng, record=True):
    d = Vector((math.cos(ang), math.sin(ang), 0))
    p = Vector((-math.sin(ang), math.cos(ang), 0))
    secs, cents = [], []
    for s in range(segs + 1):
        t = s / segs
        c = d * (r0 + t * L) + p * (bend * math.sin(math.pi * t))
        h = max(H * (1 - t) ** 1.7, 0.18)
        th = thick * (1 - 0.55 * t)
        dz = Vector((0, 0, -0.15))
        secs.append([mb.vert(c + p * th + dz), mb.vert(c + p * th * 0.6 + Z * h),
                     mb.vert(c - p * th * 0.6 + Z * h), mb.vert(c - p * th + dz)])
        cents.append(c + Z * h * 0.4)
    bf = bark_fn(rng, 3)
    for s in range(segs):
        a, b = secs[s], secs[s + 1]
        ins = (cents[s] + cents[s + 1]) / 2
        for q in range(3):
            mb.face([a[q], b[q], b[q + 1], a[q + 1]], bf(q, s), False, ins)
    last = secs[-1]
    mb.face(last, bf(1, segs), False, cents[-1] - d * 0.5)
    if record:
        info['fins'].append((ang, r0, L, H, thick, bend))


def add_bromeliad(mb, base, size, rng):
    base = Vector(base)
    n = 6
    for k in range(n):
        a = k / n * 2 * math.pi + rng.uniform(-0.2, 0.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        pts = [base, base + d * 0.35 * size + Z * 0.38 * size, base + d * 0.8 * size + Z * 0.42 * size]
        shade = rng.choice((3, 4, 5))
        K.add_blade(mb, pts, [0.09 * size, 0.14 * size, 0], Z.cross(d), 0.04 * size,
                    lambda i, top, s=shade: PAL.cell('leaf_light', s if top else s - 2), droop=0.25)
    K.add_shape(mb, K.OCTA, base + Z * 0.28 * size, (0.17 * size,) * 3, rng,
                lambda n: PAL.cell('brom_red'), smooth=False, rot=rng.uniform(0, 1))


def add_liana(mb, info, start, length, rng, segs=7, leaves=3, radius=0.14):
    start = Vector(start)
    ang = rng.uniform(0, 2 * math.pi)
    d = Vector((math.cos(ang), math.sin(ang), 0))
    pts = []
    for i in range(segs + 1):
        t = i / segs
        pts.append(start - Z * (length * t) + d * (1.1 * math.sin(t * math.pi * 1.3)) + d.cross(Z) * 0.4 * t)
    K.add_tube(mb, pts, [radius * (1 - 0.3 * i / segs) for i in range(segs + 1)], 3,
               lambda k, i: PAL.cell('liana'), phase=rng.uniform(0, 1))
    for j in range(leaves):
        t = (j + 1) / (leaves + 0.3)
        p = pts[int(t * segs)]
        K.add_shape(mb, K.OCTA, p + d.cross(Z) * 0.2, (0.6, 0.4, 0.16), rng,
                    K.shade_by_normal(PAL, 'leaf_mid', 3, rng), rot=rng.uniform(0, 6.3), smooth=False,
                    tilt=rng.uniform(-0.6, 0.6))
    info['lianas'].append((pts[0], pts[-1]))


def new_info(seed):
    return {'seed': seed, 'crown': [], 'branches': [], 'fins': [], 'lianas': [], 'blossom': False,
            'palm': None, 'mid_k': 8, 'far_k': 2}


# ------------------------------------------------------------------ Baeume

def tree_emergent():
    rng = random.Random(101)
    mb, info = K.MB(), new_info(101)
    info['mid_k'] = 7
    zs =[0, 0.7, 2.2, 6, 11, 16, 21, 25, 28, 30.5]
    rs = [1.55, 1.25, 1.08, 0.98, 0.9, 0.82, 0.74, 0.66, 0.6, 0.5]
    pts = [(0.35 * math.sin(z * 0.13), 0.25 * math.sin(z * 0.09 + 1), z) for z in zs]
    K.add_tube(mb, pts, rs, 10, bark_fn(rng), groove=0.12, rng=rng, wobble=0.04)
    info['trunk'] = (pts, rs)
    for k in range(6):
        add_fin(mb, info, k / 6 * 2 * math.pi + rng.uniform(-0.2, 0.2), 0.7, rng.uniform(4, 5.5),
                rng.uniform(6, 8), 0.34, 4, rng.uniform(-0.8, 0.8), rng)
    cx, cy = pts[-1][0], pts[-1][1]
    outer, under = [], []
    for k in range(9):
        a = k / 9 * 2 * math.pi + rng.uniform(-0.15, 0.15)
        R = 8.2 + rng.uniform(-0.6, 0.6)
        r = 4.0 + rng.uniform(-0.4, 0.4)
        c = (cx + R * math.cos(a), cy + R * math.sin(a), 30.3 + rng.uniform(-0.5, 0.5))
        add_clump(mb, info, c, (r, r, 2.2), 'leaf_mid', rng, base=3)
        outer.append((Vector(c), 2.2))
    for k in range(5):
        a = (k + 0.5) / 5 * 2 * math.pi
        c = (cx + 4.2 * math.cos(a), cy + 4.2 * math.sin(a), 32.0 + rng.uniform(-0.3, 0.3))
        add_clump(mb, info, c, (4.0, 4.0, 2.5), 'leaf_mid', rng, base=4)
    add_clump(mb, info, (cx, cy, 32.4), (4.5, 4.5, 2.5), 'leaf_light', rng, base=3)
    for k in range(5):
        a = (k + 0.2) / 5 * 2 * math.pi
        c = (cx + 5.6 * math.cos(a), cy + 5.6 * math.sin(a), 28.4)
        add_clump(mb, info, c, (2.6, 2.6, 1.4), 'leaf_dark', rng, base=3)
        under.append((Vector(c), 1.4))
    for k in range(7):
        a = rng.uniform(0, 2 * math.pi)
        R = rng.uniform(1.5, 7.5)
        c = (cx + R * math.cos(a), cy + R * math.sin(a), 33.2 - 0.12 * R)
        add_clump(mb, info, c, (2.2, 2.2, 1.5), 'leaf_light', rng, base=4)
    tops = []
    for c, rz in outer + under:
        s = axis_at(pts, rng.uniform(24, 29))
        tops.append(add_branch(mb, info, s, c - Z * rz * 0.3, 0.42, 0.18, rng, lift=1.5))
    for bpts in (tops[0], tops[3], tops[6]):
        p = bpts[1]
        add_bromeliad(mb, p + Z * 0.3, 1.4, rng)
    for c, rz in (under[0], under[2]):
        add_liana(mb, info, c - Z * rz * 0.7, rng.uniform(10, 14), rng)
    return mb, info


def tree_canopy_a():
    rng = random.Random(202)
    mb, info = K.MB(), new_info(202)
    zs = [0, 0.4, 1.5, 5, 9, 13, 16.5]
    rs = [0.95, 0.72, 0.6, 0.55, 0.5, 0.45, 0.38]
    pts = [(0.25 * math.sin(z * 0.2), 0.15 * math.sin(z * 0.15 + 2), z) for z in zs]
    K.add_tube(mb, pts, rs, 8, bark_fn(rng), groove=0.1, rng=rng, wobble=0.04)
    info['trunk'] = (pts, rs)
    for k in range(4):
        add_fin(mb, info, k / 4 * 2 * math.pi + 0.4 + rng.uniform(-0.2, 0.2), 0.35, 1.3, 1.9, 0.18, 2,
                rng.uniform(-0.2, 0.2), rng)
    cx, cy = pts[-1][0], pts[-1][1]
    l1, l2 = [], []
    for k in range(7):
        a = k / 7 * 2 * math.pi + rng.uniform(-0.12, 0.12)
        r = rng.uniform(2.8, 3.2)
        c = Vector((cx + 5.0 * math.cos(a), cy + 5.0 * math.sin(a), 13.6 + rng.uniform(-0.3, 0.3)))
        add_clump(mb, info, c, (r, r, 2.0), 'leaf_dark', rng, base=4)
        l1.append(c)
    for k in range(6):
        a = (k + 0.5) / 6 * 2 * math.pi
        c = Vector((cx + 3.4 * math.cos(a), cy + 3.4 * math.sin(a), 16.6 + rng.uniform(-0.3, 0.3)))
        add_clump(mb, info, c, (2.9, 2.9, 2.2), 'leaf_mid', rng, base=3)
        l2.append(c)
    for k in range(4):
        a = k / 4 * 2 * math.pi + 0.3
        add_clump(mb, info, (cx + 1.7 * math.cos(a), cy + 1.7 * math.sin(a), 19.2), (2.4, 2.4, 1.9),
                  'leaf_light', rng, base=3)
    add_clump(mb, info, (cx, cy, 20.4), (2.3, 2.3, 1.55), 'leaf_light', rng, base=4)
    br = []
    for c in l1:
        br.append(add_branch(mb, info, axis_at(pts, rng.uniform(10, 12.5)), c - Z * 0.6, 0.3, 0.12, rng, lift=1.0))
    for c in l2:
        add_branch(mb, info, axis_at(pts, rng.uniform(13, 15.5)), c - Z * 0.6, 0.26, 0.1, rng, lift=0.8)
    for bpts in (br[1], br[4]):
        add_bromeliad(mb, bpts[1] + Z * 0.2, 1.1, rng)
    return mb, info


def tree_canopy_b():
    rng = random.Random(303)
    mb, info = K.MB(), new_info(303)
    info['mid_k'] = 7
    zs = [0, 0.4, 1.5, 4, 7, 10]
    rs = [0.85, 0.62, 0.52, 0.48, 0.44, 0.4]
    pts = [(0.2 * math.sin(z * 0.3), 0.1 * z / 10, z) for z in zs]
    K.add_tube(mb, pts, rs, 8, bark_fn(rng), groove=0.1, rng=rng, wobble=0.04)
    info['trunk'] = (pts, rs)
    top = Vector(pts[-1])
    limb_ends = []
    for k in range(3):
        a = k / 3 * 2 * math.pi + 0.2
        d = Vector((math.cos(a), math.sin(a), 0))
        lp = [top - Z * 0.5, top + d * 2.2 + Z * 2.0, top + d * 4.5 + Z * 3.6]
        K.add_tube(mb, lp, [0.36, 0.3, 0.22], 6, bark_fn(rng), rng=rng, wobble=0.05)
        info['branches'].append(lp)
        limb_ends.append(lp[-1])
    add_clump(mb, info, (top.x, top.y, 16.2), (3.6, 3.6, 1.8), 'leaf_light', rng, base=3)
    for k in range(6):
        a = k / 6 * 2 * math.pi + 0.2
        add_clump(mb, info, (top.x + 4.6 * math.cos(a), top.y + 4.6 * math.sin(a), 15.4 + rng.uniform(-0.2, 0.2)),
                  (3.4, 3.4, 1.7), 'leaf_mid', rng, base=4)
    ring = []
    for k in range(9):
        a = k / 9 * 2 * math.pi + rng.uniform(-0.1, 0.1)
        R = 8.6 + rng.uniform(-0.5, 0.5)
        c = Vector((top.x + R * math.cos(a), top.y + R * math.sin(a), 14.6 + rng.uniform(-0.3, 0.3)))
        r = rng.uniform(2.9, 3.3)
        add_clump(mb, info, c, (r, r, 1.5), rng.choice(('leaf_mid', 'leaf_dark')), rng, base=4)
        ring.append(c)
    for c in ring:
        le = min(limb_ends, key=lambda p: (p - c).length)
        add_branch(mb, info, le, c - Z * 0.4, 0.2, 0.09, rng, lift=0.7)
    for i in (0, 2, 4, 6, 7):
        add_liana(mb, info, ring[i] - Z * 1.1, rng.uniform(6, 10), rng)
    add_bromeliad(mb, info['branches'][1][1] + Z * 0.25, 1.1, rng)
    return mb, info


def tree_blossom():
    rng = random.Random(404)
    mb, info = K.MB(), new_info(404)
    info['blossom'] = True
    zs = [0, 0.4, 1.5, 4, 7, 9.5]
    rs = [0.75, 0.55, 0.45, 0.42, 0.38, 0.34]
    pts = [(0.4 * math.sin(z * 0.25), 0.0, z) for z in zs]
    K.add_tube(mb, pts, rs, 8, bark_fn(rng), groove=0.1, rng=rng, wobble=0.04)
    info['trunk'] = (pts, rs)
    c0 = Vector((pts[-1][0], 0, 11.6))
    clumps = [(c0, (2.8, 2.8, 2.4))]
    add_clump(mb, info, c0, (2.8, 2.8, 2.4), 'leaf_mid', rng, base=3)
    golden = math.pi * (3 - 5 ** 0.5)
    for k in range(10):
        el = math.radians(-20 + 70 * (k / 9))
        az = k * golden
        d = Vector((math.cos(el) * math.cos(az), math.cos(el) * math.sin(az), math.sin(el)))
        r = rng.uniform(2.1, 2.5)
        c = c0 + d * 2.9
        add_clump(mb, info, c, (r, r, r * 0.85), rng.choice(('leaf_mid', 'leaf_dark', 'leaf_light')), rng, base=3)
        clumps.append((c, (r, r, r * 0.85)))
        if k % 3 == 0:
            add_branch(mb, info, axis_at(pts, rng.uniform(7.5, 9.3)), c - d * 1.0, 0.22, 0.1, rng, lift=0.6)
    ct = Vector((c0.x, c0.y, 13.9))
    add_clump(mb, info, ct, (2.2, 2.2, 1.85), 'leaf_light', rng, base=3)
    clumps.append((ct, (2.2, 2.2, 1.85)))

    def inside_any(p, skip):
        for j, (c, r) in enumerate(clumps):
            if j == skip:
                continue
            q = Vector(((p.x - c.x) / r[0], (p.y - c.y) / r[1], (p.z - c.z) / r[2]))
            if q.length < 0.95:
                return True
        return False

    placed = 0
    tries = 0
    while placed < 52 and tries < 2000:
        tries += 1
        j = rng.randrange(len(clumps))
        c, r = clumps[j]
        d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), abs(rng.gauss(0, 1)) * 1.3 - 0.25)).normalized()
        p = Vector((c.x + d.x * r[0] * 0.98, c.y + d.y * r[1] * 0.98, c.z + d.z * r[2] * 0.98))
        if inside_any(p, j):
            continue
        fam = 'pink' if rng.random() < 0.6 else 'orange'
        s = rng.choice((2, 3, 4, 5))
        K.add_shape(mb, K.ico(0), p, (0.42, 0.42, 0.32), rng,
                    lambda n, fam=fam, s=s: PAL.cell(fam, s + (1 if n.z > 0.3 else 0)), jitter=0.12,
                    rot=rng.uniform(0, 6.3), smooth=False)
        placed += 1
    return mb, info


def tree_palm():
    rng = random.Random(505)
    mb, info = K.MB(), new_info(505)
    n = 8
    pts = [(2.2 * (i / (n - 1)) ** 2, 0.0, 11.0 * i / (n - 1)) for i in range(n)]
    rs = [0.45] + [0.34 - 0.12 * i / (n - 1) for i in range(1, n)]
    K.add_tube(mb, pts, rs, 5, lambda k, i: PAL.cell('bark_light' if i % 2 else 'bark_dark', 3 + (k % 2)),
               rng=rng, wobble=0.03)
    info['trunk'] = (pts, rs)
    top = Vector(pts[-1])
    K.add_shape(mb, K.ico(0), top + Z * 0.15, (0.55, 0.55, 0.45), rng, K.shade_by_normal(PAL, 'leaf_dark', 3, rng),
                smooth=False)
    fronds = []
    widths = [0.2, 1.1, 0.8, 1.25, 0.75, 0]
    for k in range(7):
        a = k / 7 * 2 * math.pi + rng.uniform(-0.2, 0.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        L = rng.uniform(4.8, 5.5)
        fp = []
        for i in range(6):
            s = i / 5
            fp.append(top + d * (L * s) + Z * (0.9 * math.sin(s * math.pi * 0.9) - 1.8 * s * s + 0.2))
        shade = rng.choice((3, 4))
        K.add_blade(mb, fp, widths, Z.cross(d), 0.08,
                    lambda i, t, sh=shade: PAL.cell('leaf_light' if i % 2 else 'leaf_mid', sh) if t
                    else PAL.cell('leaf_dark', 2), droop=0.22)
        fronds.append((fp, Z.cross(d)))
    for k in range(3):
        a = k / 3 * 2 * math.pi + 0.5
        K.add_shape(mb, K.OCTA, top + Vector((math.cos(a) * 0.38, math.sin(a) * 0.38, -0.3)), (0.22,) * 3, rng,
                    lambda n: PAL.cell('bark_dark', 2 + (n.z > 0)), smooth=False)
    info['palm'] = {'fronds': fronds, 'widths': widths, 'top': top}
    return mb, info


def tree_young():
    rng = random.Random(606)
    mb, info = K.MB(), new_info(606)
    info['mid_k'] = 7
    zs = [0, 0.3, 1.5, 3.0, 4.4]
    rs = [0.2, 0.14, 0.12, 0.1, 0.08]
    pts = [(0.12 * math.sin(z * 0.9), 0.06 * z, z) for z in zs]
    K.add_tube(mb, pts, rs, 6, bark_fn(rng), groove=0.08, rng=rng, wobble=0.04)
    info['trunk'] = (pts, rs)
    top = Vector(pts[-1])
    add_clump(mb, info, (top.x, top.y, 4.6), (1.0, 1.0, 0.85), 'leaf_light', rng, base=3)
    for k in range(5):
        a = k / 5 * 2 * math.pi + rng.uniform(-0.2, 0.2)
        c = Vector((top.x + 0.9 * math.cos(a), top.y + 0.9 * math.sin(a), rng.uniform(4.3, 5.0)))
        add_clump(mb, info, c, (0.75, 0.75, 0.6), rng.choice(('leaf_mid', 'leaf_light')), rng, base=3)
        if k % 2 == 0:
            add_branch(mb, info, axis_at(pts, rng.uniform(3.2, 4.0)), c, 0.06, 0.035, rng, lift=0.2)
    add_clump(mb, info, (top.x + 0.1, top.y + 0.1, 5.4), (0.7, 0.7, 0.6), 'leaf_light', rng, base=4)
    return mb, info


# ------------------------------------------------------------------ Stuempfe, Stamm

def stump_fresh():
    rng = random.Random(707)
    mb = K.MB()
    pts = [(0, 0, 0), (0, 0, 0.25), (0, 0, 0.8)]
    rings = K.add_tube(mb, pts, [0.82, 0.6, 0.52], 10, bark_fn(rng), groove=0.1, rng=rng, wobble=0.04)
    top = rings[-1]
    for i in top:  # leicht schraeger Schnitt
        mb.v[i].z += mb.v[i].x * 0.05
    c = sum((mb.v[i] for i in top), Vector()) / len(top)
    K.add_disc(mb, top, c, c - Z, [
        (0.86, PAL.cell('bark_dark', 2)), (0.62, PAL.cell('cut_light')), (0.54, PAL.cell('cut_ring')),
        (0.3, PAL.cell('cut_light')),
    ], PAL.cell('cut_ring'))
    return mb


def stump_old():
    rng = random.Random(808)
    mb = K.MB()
    pts = [(0, 0, 0), (0, 0, 0.22), (0, 0, 0.48), (0, 0, 0.68)]

    def cf(k, i):
        if i == 2 and rng.random() < 0.55:
            return PAL.cell(rng.choice(('moss', 'moss_light')))
        if i == 0 and rng.random() < 0.3:
            return PAL.cell('moss')
        return PAL.cell('weathered') if (k + i) % 3 == 0 else PAL.cell('bark_dark', rng.choice((1, 2)))

    rings = K.add_tube(mb, pts, [0.78, 0.58, 0.52, 0.5], 9, cf, groove=0.09, rng=rng, wobble=0.08)
    top = rings[-1]
    for i in top:
        mb.v[i].z += rng.uniform(-0.18, 0.06)
    c = sum((mb.v[i] for i in top), Vector()) / len(top)
    K.add_disc(mb, top, c, c - Z, [(0.8, PAL.cell('weathered'))], PAL.cell('moss'), sink=0.12, axis=Z)
    K.add_shape(mb, K.ico(0), Vector(mb.v[top[2]]) + Vector((0, 0, 0.02)), (0.26, 0.2, 0.09), rng,
                lambda n: PAL.cell('moss_light'), smooth=False, rot=0.5)
    K.add_shape(mb, K.ico(0), (0.55, -0.35, 0.05), (0.32, 0.26, 0.12), rng,
                lambda n: PAL.cell('moss' if n.z < 0.5 else 'moss_light'), smooth=False, rot=1.2)
    # kleiner Pilz
    K.add_tube(mb, [(-0.62, 0.3, 0.0), (-0.62, 0.3, 0.16)], [0.035, 0.03], 3, lambda k, i: PAL.cell('cut_light'))
    K.add_shape(mb, K.OCTA, (-0.62, 0.3, 0.18), (0.1, 0.1, 0.06), rng,
                lambda n: PAL.cell('orange', 3 if n.z > 0 else 1), smooth=False)
    return mb


def log_cut():
    rng = random.Random(909)
    mb = K.MB()
    xs = [-5, -3, -1, 1, 3, 5]
    rs = [0.52, 0.5, 0.48, 0.46, 0.44, 0.42]
    pts = [(x, 0.08 * math.sin(x * 0.5), r * 0.92) for x, r in zip(xs, rs)]
    rings = K.add_tube(mb, pts, rs, 9, bark_fn(rng), groove=0.08, rng=rng, wobble=0.05,
                       ref_up=(0, 0, 1))
    c0 = Vector(pts[0])
    K.add_disc(mb, rings[0], c0, c0 + Vector((1, 0, 0)), [
        (0.84, PAL.cell('bark_dark', 2)), (0.5, PAL.cell('cut_light')), (0.4, PAL.cell('cut_ring')),
    ], PAL.cell('cut_light'))
    c1 = Vector(pts[-1])
    K.add_disc(mb, rings[-1], c1, c1 - Vector((1, 0, 0)), [(0.82, PAL.cell('bark_dark', 2))], PAL.cell('cut_light'))
    # Aststummel
    sb = Vector((1.6, 0.05, pts[3][2] + 0.4))
    tip = sb + Vector((0.25, 0.15, 0.35))
    srings = K.add_tube(mb, [sb - Vector((0, 0, 0.1)), tip], [0.11, 0.09], 4, bark_fn(rng))
    mb.face(srings[-1], PAL.cell('cut_light'), False, inside=sb)  # Quad-Deckel (2 Dreiecke)
    return mb


# ------------------------------------------------------------------ LODs

def merge_crown(crown, k):
    if k >= len(crown):
        groups = [[c] for c in crown]
    else:
        cents = [max(crown, key=lambda c: c[0].z)[0].copy()]
        while len(cents) < k:
            far = max(crown, key=lambda c: min((c[0] - m).length for m in cents) * c[1][0])
            cents.append(far[0].copy())
        for _ in range(15):
            groups = [[] for _ in cents]
            for c in crown:
                j = min(range(len(cents)), key=lambda j: (c[0] - cents[j]).length)
                groups[j].append(c)
            groups = [g for g in groups if g]
            cents = [sum((c[0] * c[1][0] ** 3 for c in g), Vector()) / sum(c[1][0] ** 3 for c in g) for g in groups]
    blobs = []
    for g in groups:
        mn = Vector((min(c[0].x - c[1][0] for c in g), min(c[0].y - c[1][1] for c in g),
                     min(c[0].z - c[1][2] for c in g)))
        mx = Vector((max(c[0].x + c[1][0] for c in g), max(c[0].y + c[1][1] for c in g),
                     max(c[0].z + c[1][2] for c in g)))
        fams = [c[2] for c in g]
        blobs.append(((mn + mx) / 2, (mx - mn) / 2, max(set(fams), key=fams.count)))
    return blobs


def make_lod(info, level):
    rng = random.Random(info['seed'] * 10 + (1 if level == 'mid' else 2))
    mb = K.MB()
    pts, rs = info['trunk']
    if not info['palm'] and info['crown']:
        low = min(c[0].z for c in info['crown'])
        if low > pts[-1][2] + 0.5:
            pts = list(pts) + [(pts[-1][0], pts[-1][1], low)]
            rs = list(rs) + [rs[-1] * 0.85]
    n = len(pts)
    if info['palm']:
        if level == 'mid':
            sel = [0, n // 3, 2 * n // 3, n - 1]
            K.add_tube(mb, [pts[i] for i in sel], [rs[i] * 1.1 for i in sel], 4,
                       lambda k, i: PAL.cell('bark_light' if i % 2 else 'bark_dark', 3))
            top = info['palm']['top']
            K.add_shape(mb, K.ico(0), top + Z * 0.15, (0.6, 0.6, 0.5), rng,
                        K.shade_by_normal(PAL, 'leaf_dark', 3, rng, noise=0), smooth=False)
            for fp, side in info['palm']['fronds']:
                K.add_blade(mb, [fp[0], fp[3], fp[5]], [0.6, 1.2, 0], side, 0.1,
                            lambda i, t: PAL.cell('leaf_mid', 3) if t else PAL.cell('leaf_dark', 2), droop=0.22)
        else:
            sel = [0, n // 2, n - 1]
            K.add_tube(mb, [pts[i] for i in sel], [rs[i] * 1.3 for i in sel], 3,
                       lambda k, i: PAL.cell('bark_dark', 3))
            for fp, side in info['palm']['fronds']:
                K.add_blade(mb, [fp[0], fp[2], fp[5]], [0, 1.2, 0], side, 0.12,
                            lambda i, t: PAL.cell('leaf_mid', 3) if t else PAL.cell('leaf_dark', 2), droop=0.22)
        return mb
    if level == 'mid':
        sel = sorted(set([0, n // 3, 2 * n // 3, n - 1]))
        K.add_tube(mb, [pts[i] for i in sel], [rs[i] * 1.1 for i in sel], 5,
                   lambda k, i: PAL.cell('bark_light' if k % 2 == 0 else 'bark_dark', 3))
        for (ang, r0, L, H, thick, bend) in info['fins'][::2] if len(info['fins']) > 4 else []:
            add_fin(mb, info, ang, r0, L, H, thick * 1.1, 1, 0, rng, record=False)
        for a, b in info['lianas'][:3]:
            K.add_tube(mb, [a, b], [0.13, 0.1], 3, lambda k, i: PAL.cell('liana'))
        k = info['mid_k']
    else:
        K.add_tube(mb, [pts[0], pts[-1]], [rs[0] * 0.9, rs[-1] * 1.3], 3, lambda k, i: PAL.cell('bark_dark', 3))
        k = info['far_k']
    blossom_p = 0.35 if level == 'mid' else 0.45
    for c, r, fam in merge_crown(info['crown'], k):
        scale = 1.06
        radii = (r.x * scale, r.y * scale, r.z * scale)
        base = K.shade_by_normal(PAL, fam, 3, rng, noise=0.15)
        if info['blossom']:
            def cf(nrm, base=base):
                if nrm.z > 0.0 and rng.random() < blossom_p:
                    return PAL.cell(rng.choice(('pink', 'pink', 'orange')), 3)
                return base(nrm)
        else:
            cf = base
        K.add_shape(mb, K.ico(0), c, radii, rng, cf, jitter=0.05, rot=rng.uniform(0, 6.3), smooth=True)
    return mb


# ------------------------------------------------------------------ Main

def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)
    for c in list(bpy.data.curves):
        bpy.data.curves.remove(c)


def build_all(out_dir):
    clear_scene()
    img = PAL.build_image()
    mat = K.make_material('rainforest_palette', img)
    coll = bpy.context.scene.collection
    objs, report = {}, {}
    builders = {'tree_emergent': tree_emergent, 'tree_canopy_a': tree_canopy_a, 'tree_canopy_b': tree_canopy_b,
                'tree_blossom': tree_blossom, 'tree_palm': tree_palm, 'tree_young': tree_young}
    for name, fn in builders.items():
        mb, info = fn()
        objs[name] = mb.build(name, mat, coll)
        for lvl, bud in (('mid', MID_BUDGET), ('far', FAR_BUDGET)):
            nm = f'{name}_{lvl}'
            objs[nm] = make_lod(info, lvl).build(nm, mat, coll)
    for name, fn in (('stump_fresh', stump_fresh), ('stump_old', stump_old), ('log_cut', log_cut)):
        objs[name] = fn().build(name, mat, coll)
    for nm, o in objs.items():
        tris = K.tri_count(o)
        if nm.endswith('_mid'):
            bud = MID_BUDGET
        elif nm.endswith('_far'):
            bud = FAR_BUDGET
        else:
            bud = BUDGET[nm]
        bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
        report[nm] = {'tris': tris, 'budget': bud, 'ok': tris <= bud,
                      'height': round(max(v.z for v in bb), 2),
                      'width': round(max(max(v.x for v in bb) - min(v.x for v in bb),
                                         max(v.y for v in bb) - min(v.y for v in bb)), 2),
                      'min_z': round(min(v.z for v in bb), 2)}
    return objs, report


def export_all(objs, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    for nm, o in objs.items():
        K.export_glb([o], os.path.join(out_dir, nm + '.glb'))


def render_preview(objs, out_png, tmp_dir):
    import kahl_preview as P
    importlib.reload(P)
    cam = P.setup_scene(2400, 2600)
    gap = 6.0
    layout = [('stump_fresh', -8.0), ('stump_old', -5.0), ('log_cut', 3.5)]
    for nm, px in layout:
        objs[nm].location = (px, 0, -300)
    widths = [max(objs[t].dimensions.x, objs[t].dimensions.y, 11.0) for t in TREES]
    total = sum(widths) + gap * (len(TREES) - 1)
    x = -total / 2
    rows = [('', 0.0), ('_mid', -50.0), ('_far', -100.0)]
    for t, w in zip(TREES, widths):
        cx = x + w / 2
        for suf, z in rows:
            o = objs[t + suf]
            o.location = (cx, 0, z)
            P.add_label(t + suf, (cx, -15, z - 4.5), 1.9)
        x += w + gap
    a = os.path.join(tmp_dir, '_prev_a.png')
    P.render_panel(cam, (0, 0, -35), total + 14, (2400, 2700), a)
    # Panel B: Stuempfe und Stamm (eigener Massstab)
    for nm, px in layout:
        P.add_label(nm, (px, -1.6, -300 - 0.75), 0.42)
    b = os.path.join(tmp_dir, '_prev_b.png')
    P.render_panel(cam, (-1.5, 0, -300.1), 21, (2400, 640), b, elev_deg=28, yaw_deg=-20)
    P.stitch_vertical([a, b], out_png)


if __name__ == '__main__' and '--' in sys.argv:
    _args = sys.argv[sys.argv.index('--') + 1:]
    OUT = os.path.abspath(_args[0])
    _objs, _rep = build_all(OUT)
    for _k, _v in _rep.items():
        print('REPORT', _k, _v)
    if 'noexport' not in _args:
        export_all(_objs, OUT)
    if 'nopreview' not in _args:
        _prev = os.path.abspath(_args[1]) if len(_args) > 1 and _args[1] not in ('noexport', 'nopreview') else OUT
        os.makedirs(_prev, exist_ok=True)
        render_preview(_objs, os.path.join(_prev, 'preview_rainforest_trees.png'), _prev)
    print('DONE')
