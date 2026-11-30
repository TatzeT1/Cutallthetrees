"""KAHLSCHLAG – Abstellmoebel, Gerstenfeld + Fass, Waldbrand-Reste (CC0, eigene Arbeit), prozedural.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/furniture_farm_burnt.py -- [noexport] [nopreview]
Erzeugt:
    assets/models/props/furniture/beer_tent_set.glb, cable_drum_table.glb, cooler_box.glb
    assets/models/props/farm/barley_field_{seed,young,ripe,harvested}.glb, barrel_50l.glb, barrel_stack.glb
    assets/models/trees/burnt/stump_burnt.glb, log_burnt.glb, scorch_decal.glb
    docs/art/preview_furniture_farm_burnt.png

Konventionen: Meter, Blender Z-up (glTF Y-up), Front = +Y, Ursprung unten mittig, gemeinsame
256x256-Palette `build_palette` (KK.use_big_palette), keine Modifier, Normalen nach aussen.

ABSTELLFLAECHEN (Empties place_*, liegen exakt auf der Flaechenhoehe; alle Flaechen sind eben,
ohne Fasen/Bolzen dort, wo etwas steht):
  beer_tent_set: Objekte `table` (Ursprung 0,0,0), `bench_front` (0,+0.55,0), `bench_back` (0,-0.55,0).
    place_table_1..4  Kind von `table`,  z = 0.76, x = -0.825 / -0.275 / 0.275 / 0.825
    place_bench_front Kind von `bench_front`, lokal (0,0,0.47) -> Welt (0, 0.55, 0.47)
    place_bench_back  Kind von `bench_back`,  lokal (0,0,0.47) -> Welt (0,-0.55, 0.47)
  cable_drum_table: place_drum (0,0,1.05)
  cooler_box: Objekte `cooler_box` (Korpus) + `cooler_lid` (Kind, Ursprung = Scharnierachse
    (0,-0.205,0.33), zum Aufklappen um lokale X drehen). place_cooler ist Kind des Deckels,
    Welt (0,0,0.40).
GERSTENFELD: Kachel exakt 4 x 4 m (x,y in [-2,2]), 10 Reihen entlang Y im 0,4-m-Raster
  (Reihenmitte x = -1.8 + 0.4 i), Furche z = 0.03, Damm z = 0.09, Seitenschuerzen bis z = 0
  -> nahtlos kachelbar in X und Y, alle vier Stufen haben dasselbe Bodenprofil.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

_HERE = os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.'))))
ROOT = os.path.abspath(os.path.join(_HERE, '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'scripts', 'blender'))
import importlib  # noqa: E402

import kahl_kit as KK  # noqa: E402

importlib.reload(KK)
K = KK.K
KK.use_big_palette()
C = KK.C

OUT_FURN = os.path.join(ROOT, 'assets', 'models', 'props', 'furniture')
OUT_FARM = os.path.join(ROOT, 'assets', 'models', 'props', 'farm')
OUT_BURNT = os.path.join(ROOT, 'assets', 'models', 'trees', 'burnt')
PREV = os.path.join(ROOT, 'docs', 'art', 'preview_furniture_farm_burnt.png')
TMP = os.path.join(ROOT, 'build', 'tmp_furniture_farm_burnt')
Z = Vector((0, 0, 1))

# ------------------------------------------------------------------ Mesh-Helfer


def V(mb, p):
    return mb.vert(p)


def F(mb, idx, cell, out):
    """Flaeche, so orientiert, dass die Normale in Richtung `out` zeigt."""
    idx = list(idx)
    n = K.newell([mb.v[i] for i in idx])
    if n.dot(Vector(out)) < 0:
        idx.reverse()
    mb.f.append((idx, cell, False))


def fan(mb, inner, oa, ob, cell, out):
    """Streifen zwischen einer Kante mit vielen Punkten und einer Gegenkante mit zwei Punkten."""
    k = (len(inner) - 1) // 2
    for i in range(k):
        F(mb, [oa, inner[i], inner[i + 1]], cell, out)
    F(mb, [oa, inner[k], ob], cell, out)
    for i in range(k, len(inner) - 1):
        F(mb, [ob, inner[i], inner[i + 1]], cell, out)


_BOXF = {'-x': ((0, 1, 3, 2), (-1, 0, 0)), '+x': ((4, 5, 7, 6), (1, 0, 0)),
         '-y': ((0, 1, 5, 4), (0, -1, 0)), '+y': ((2, 3, 7, 6), (0, 1, 0)),
         '-z': ((0, 2, 6, 4), (0, 0, -1)), '+z': ((1, 3, 7, 5), (0, 0, 1))}


def obox(mb, mn, mx, cells, M=None, skip=()):
    """Quader (lokal mn..mx), optional Matrix M. cells: Zelle oder fn(normal)."""
    M = M or Matrix.Identity(4)
    v = [V(mb, M @ Vector((x, y, z))) for x in (mn[0], mx[0]) for y in (mn[1], mx[1]) for z in (mn[2], mx[2])]
    R = M.to_3x3()
    for key, (q, d) in _BOXF.items():
        if key in skip:
            continue
        out = R @ Vector(d)
        F(mb, [v[i] for i in q], cells(out.normalized()) if callable(cells) else cells, out)


def tube(mb, a, b, r, sides, cell, caps=(True, True), phase=0.0):
    a, b = Vector(a), Vector(b)
    t = (b - a).normalized()
    ref = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
    u = t.cross(ref).normalized()
    w = t.cross(u)
    ra, rb = [], []
    for k in range(sides):
        ang = 2 * math.pi * k / sides + phase
        d = u * math.cos(ang) + w * math.sin(ang)
        ra.append(V(mb, a + d * r))
        rb.append(V(mb, b + d * r))
    for k in range(sides):
        k2 = (k + 1) % sides
        mid = (mb.v[ra[k]] + mb.v[ra[k2]]) / 2
        F(mb, [ra[k], ra[k2], rb[k2], rb[k]], cell, mid - a)
    if caps[0]:
        F(mb, ra, cell, -t)
    if caps[1]:
        F(mb, rb, cell, t)


def loft(mb, rings, cells, center=(0, 0)):
    for r in range(len(rings) - 1):
        A, B = rings[r], rings[r + 1]
        n = len(A)
        for k in range(n):
            k2 = (k + 1) % n
            idx = [A[k], A[k2], B[k2], B[k]]
            cen = sum((mb.v[i] for i in idx), Vector()) / 4
            F(mb, idx, cells(r, k), Vector((cen.x - center[0], cen.y - center[1], 0)))


def rect_ring(mb, x0, x1, y0, y1, z):
    return [V(mb, (x0, y0, z)), V(mb, (x1, y0, z)), V(mb, (x1, y1, z)), V(mb, (x0, y1, z))]


def xform(mb, start, M):
    for i in range(start, len(mb.v)):
        mb.v[i] = M @ mb.v[i]


def flat_cell(name, base=3):
    return KK.flat(name, base)


def mesh_check(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    before = [f.normal.copy() for f in bm.faces]
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.normal_update()
    # Inseln bestimmen; recalc ist nur auf geschlossenen Inseln aussagekraeftig
    isl, seen = {}, set()
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        stack, comp = [f0], []
        seen.add(f0.index)
        while stack:
            f = stack.pop()
            comp.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        stack.append(g)
        closed = all(e.is_manifold for f in comp for e in f.edges)
        for f in comp:
            isl[f.index] = closed
    flipped = sum(1 for f, n in zip(bm.faces, before) if f.normal.dot(n) < 0 and isl[f.index])
    flipped_open = sum(1 for f, n in zip(bm.faces, before) if f.normal.dot(n) < 0 and not isl[f.index])
    degen = sum(1 for f in bm.faces if f.calc_area() < 1e-8)
    loose = sum(1 for v in bm.verts if not v.link_faces)
    down = sum(1 for n in before if n.z < -0.2)
    bm.free()
    return {'flipped': flipped, 'flipped_open_heuristic': flipped_open, 'degenerate': degen, 'loose_verts': loose, 'down_faces': down}


def child_empty(name, parent, local):
    e = KK.empty(name, local)
    if parent is not None:
        e.parent = parent
        e.matrix_parent_inverse = Matrix.Identity(4)
        e.location = Vector(local)
    return e


# ================================================================== 6. MOEBEL

STEEL = C('steel', 4)
STEEL_D = C('steel', 2)


def plank_slab(mb, x0, x1, ys, z0, z1, top_cells, side, bottom):
    """Platte; Oberseite exakt eben bei z1, in Bretter (Streifen entlang X) geteilt (koplanar)."""
    tl = [V(mb, (x0, y, z1)) for y in ys]
    tr = [V(mb, (x1, y, z1)) for y in ys]
    b = {(sx, sy): V(mb, (sx, sy, z0)) for sx in (x0, x1) for sy in (ys[0], ys[-1])}
    for i in range(len(ys) - 1):
        F(mb, [tl[i], tr[i], tr[i + 1], tl[i + 1]], top_cells[i % len(top_cells)], (0, 0, 1))
    F(mb, [tl[0], tr[0], b[(x1, ys[0])], b[(x0, ys[0])]], side, (0, -1, 0))
    F(mb, [tl[-1], tr[-1], b[(x1, ys[-1])], b[(x0, ys[-1])]], side, (0, 1, 0))
    fan(mb, tl, b[(x0, ys[0])], b[(x0, ys[-1])], side, (-1, 0, 0))
    fan(mb, tr, b[(x1, ys[0])], b[(x1, ys[-1])], side, (1, 0, 0))
    F(mb, [b[(x0, ys[0])], b[(x1, ys[0])], b[(x1, ys[-1])], b[(x0, ys[-1])]], bottom, (0, 0, -1))


def folding_legs(mb, x, hy_top, hy_bot, z_top, brace_to_x, r=0.016):
    """Klappbein-Rahmen einer Bierzeltgarnitur (Stahlrohr) bei x."""
    for s in (-1, 1):
        tube(mb, (x, s * hy_top, z_top), (x, s * hy_bot, 0.025), r, 6, STEEL, caps=(False, False))
    tube(mb, (x, -hy_bot - 0.04, 0.018), (x, hy_bot + 0.04, 0.018), r * 1.1, 6, STEEL_D)  # Fussrohr
    zc = z_top * 0.62
    f = zc / z_top
    hyc = hy_bot + (hy_top - hy_bot) * f
    tube(mb, (x, -hyc, zc), (x, hyc, zc), r * 0.8, 6, STEEL, caps=(False, False))  # Querstrebe
    tube(mb, (x, 0, zc), (brace_to_x, 0, z_top), r * 0.8, 4, STEEL_D, caps=(False, True))  # Klappstrebe
    # Gelenkplatte unter der Platte
    obox(mb, (x - 0.04, -hy_top - 0.02, z_top - 0.012), (x + 0.04, hy_top + 0.02, z_top), STEEL_D)


def beer_table():
    mb = K.MB()
    top = [C('wood_light', 4), C('wood_light', 3), C('wood_light', 4)]
    plank_slab(mb, -1.1, 1.1, [-0.25, -0.0833, 0.0833, 0.25], 0.73, 0.76, top,
               C('wood_light', 2), C('wood', 2))
    for s in (-1, 1):  # Zargen (Stahlwinkel) unter der Platte
        obox(mb, (-1.0, s * 0.215 - 0.012, 0.70), (1.0, s * 0.215 + 0.012, 0.73), STEEL_D)
    for x in (-0.86, 0.86):
        folding_legs(mb, x, 0.2, 0.23, 0.718, x * 0.45)
    return mb


def beer_bench():
    mb = K.MB()
    top = [C('wood_light', 4), C('wood_light', 3)]
    plank_slab(mb, -1.1, 1.1, [-0.125, 0.0, 0.125], 0.44, 0.47, top, C('wood_light', 2), C('wood', 2))
    for s in (-1, 1):
        obox(mb, (-1.0, s * 0.09 - 0.01, 0.415), (1.0, s * 0.09 + 0.01, 0.44), STEEL_D)
    for x in (-0.86, 0.86):
        folding_legs(mb, x, 0.09, 0.11, 0.428, x * 0.5, r=0.015)
    return mb


def disc_slab(mb, r, z0, z1, sides, side_fn, top_strips, top_center, bottom_cell, phase=0.0):
    r0 = [V(mb, (r * math.cos(2 * math.pi * k / sides + phase), r * math.sin(2 * math.pi * k / sides + phase), z0))
          for k in range(sides)]
    r1 = [V(mb, (mb.v[i].x, mb.v[i].y, z1)) for i in r0]
    for k in range(sides):
        k2 = (k + 1) % sides
        mid = (mb.v[r0[k]] + mb.v[r0[k2]]) / 2
        F(mb, [r0[k], r0[k2], r1[k2], r1[k]], side_fn(k), Vector((mid.x, mid.y, 0)))
    K.add_disc(mb, r1, (0, 0, z1), (0, 0, z1 - 1), top_strips, top_center)
    if bottom_cell is not None:
        F(mb, r0, bottom_cell, (0, 0, -1))


def cable_drum():
    mb = K.MB()
    H, R, T = 1.05, 0.4, 0.045
    side = lambda k: C('wood', 3 if k % 2 else 2)  # noqa: E731  Brett-Enden
    # untere Scheibe
    disc_slab(mb, R, 0.0, T, 16, side, [(0.94, C('wood_light', 2))], C('wood_light', 3), None)
    # obere Scheibe = Tischplatte, exakt eben bei H (nur koplanare Farbringe)
    disc_slab(mb, R, H - T, H, 16, side,
              [(0.93, C('wood_light', 3)), (0.2, C('wood_light', 4))], C('wood_dark', 2), C('wood', 1))
    # Kern
    K.add_tube(mb, [(0, 0, T), (0, 0, H - T)], [0.17, 0.17], 12, lambda k, i: C('wood', 2 + (k % 2)))
    # Zuganker
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        p = Vector((math.cos(a) * 0.3, math.sin(a) * 0.3, 0))
        tube(mb, p + Vector((0, 0, T)), p + Vector((0, 0, H - T)), 0.011, 4, STEEL_D, caps=(False, False))
        obox(mb, p + Vector((-0.022, -0.022, T)), p + Vector((0.022, 0.022, T + 0.02)), STEEL)
    # Kabelreste auf dem Kern (Wicklungen)
    zs = [T, 0.09, 0.14, 0.19, 0.24, 0.29, 0.33]
    rs = [0.25, 0.26, 0.25, 0.26, 0.25, 0.26, 0.25]
    rings = K.add_tube(mb, [(0, 0, z) for z in zs], rs, 12, lambda k, i: C('rubber' if i % 2 else 'tire'),
                       phase=0.13)
    K.add_disc(mb, rings[-1], (0, 0, zs[-1]), (0, 0, 0), [(0.7, C('tire'))], C('tire'))
    # loses Kabelende mit blanken Kupferadern
    a0 = math.radians(20)
    p0 = Vector((math.cos(a0) * 0.25, math.sin(a0) * 0.25, 0.31))
    tg = Vector((-math.sin(a0), math.cos(a0), 0))
    pts = [p0, p0 + tg * 0.18 + Vector((0.05, 0, -0.05)), p0 + tg * 0.34 + Vector((0.14, 0, -0.22)),
           p0 + tg * 0.45 + Vector((0.25, 0, -0.29)), p0 + tg * 0.6 + Vector((0.45, 0, -0.29))]
    K.add_tube(mb, pts, [0.022] * len(pts), 6, lambda k, i: C('rubber'), cap_cell=C('copper'))
    # Stempel auf dem Kern
    KK.add_text_cyl(mb, 'KAHL NR. 1', (0, 0), 0.17, 0.72, 0.055, C('white', 2), angle_center=math.pi / 2,
                    offset=0.003)
    return mb


def cooler_body():
    mb = K.MB()
    K.add_box(mb, (0, 0, 0.175), (0.6, 0.4, 0.31), flat_cell('turq', 3), bevel=0.2)
    for x in (-0.25, 0.25):  # Gummifuesse
        for y in (-0.15, 0.15):
            obox(mb, (x - 0.03, y - 0.03, 0.0), (x + 0.03, y + 0.03, 0.02), C('rubber'))
    for s in (-1, 1):  # Seitengriffe
        for y in (-0.07, 0.07):
            obox(mb, (min(s * 0.3, s * 0.335), y - 0.012, 0.24), (max(s * 0.3, s * 0.335), y + 0.012, 0.275),
                 C('white', 2))
        obox(mb, (min(s * 0.322, s * 0.345), -0.085, 0.226), (max(s * 0.322, s * 0.345), 0.085, 0.25),
             C('rubber'))
    obox(mb, (-0.04, 0.2, 0.27), (0.04, 0.214, 0.33), C('white', 2))  # Verschluss
    for x in (-0.18, 0.18):  # Scharniere
        obox(mb, (x - 0.035, -0.212, 0.3), (x + 0.035, -0.2, 0.33), STEEL_D)
    M = Matrix.Translation((0, 0.2, 0.125))
    KK.add_text_flat(mb, 'WERKSBRÄU', M, 0.05, C('white', 4), offset=0.002)
    obox(mb, (-0.24, 0.2, 0.1), (0.24, 0.2015, 0.108), C('coral', 3), skip=('-y',))  # Zierstreifen
    return mb


def cooler_lid():
    mb = K.MB()
    z0, z1, c = 0.33, 0.40, 0.015
    hx, hy = 0.305, 0.205
    r0 = rect_ring(mb, -hx, hx, -hy, hy, z0)
    r1 = rect_ring(mb, -hx, hx, -hy, hy, z1 - c)
    r2 = rect_ring(mb, -hx + c, hx - c, -hy + c, hy - c, z1)
    loft(mb, [r0, r1, r2], lambda r, k: C('white', 3) if r == 0 else C('white', 4))
    F(mb, r2, C('white', 5), (0, 0, 1))  # exakt ebene Abstellflaeche z = 0.40
    F(mb, r0, C('white', 1), (0, 0, -1))
    obox(mb, (-0.05, 0.205, 0.335), (0.05, 0.218, 0.37), C('white', 2))  # Griffmulde/Lasche vorne
    return mb


# ================================================================== 9. GERSTENFELD + FASS

ROWS, PITCH, HF, HR = 10, 0.4, 0.03, 0.09


def soil_points(slot=False):
    pts = []  # (x, z, kind) kind = Zelle des Segments, das HIER beginnt
    for i in range(ROWS):
        x0 = -2 + PITCH * i
        pts.append((x0, HF, 'slope'))
        if slot:
            pts += [(x0 + 0.13, HR, 'top'), (x0 + 0.185, HR, 'slot'), (x0 + 0.215, HR, 'top')]
        else:
            pts.append((x0 + 0.13, HR, 'top'))
        pts.append((x0 + 0.27, HR, 'slope'))
    pts.append((2.0, HF, None))
    return pts


def soil_z(x):
    x = (x + 2) % PITCH
    if x < 0.13:
        return HF + (HR - HF) * x / 0.13
    if x < 0.27:
        return HR
    return HR - (HR - HF) * (x - 0.27) / 0.13


def soil_tile(mb, slot=False, top='soil', slope='soil_dark'):
    pts = soil_points(slot)
    front = [V(mb, (x, -2, z)) for x, z, _ in pts]
    back = [V(mb, (x, 2, z)) for x, z, _ in pts]
    cells = {'top': C(top), 'slope': C(slope), 'slot': C('soil_dark')}
    for i in range(len(pts) - 1):
        F(mb, [front[i], front[i + 1], back[i + 1], back[i]], cells[pts[i][2]], (0, 0, 1))
    skirt = C('soil_dark')
    for row, y in ((front, -2), (back, 2)):
        oa, ob = V(mb, (-2, y, 0)), V(mb, (2, y, 0))
        fan(mb, row, oa, ob, skirt, (0, y, 0))
    for s in (-1, 1):
        q = [V(mb, (s * 2, -2, 0)), V(mb, (s * 2, 2, 0))]
        i = 0 if s < 0 else -1
        F(mb, [q[0], q[1], back[i], front[i]], skirt, (s, 0, 0))


def row_x(i):
    return -2 + PITCH * i + 0.2


def spike(mb, base, h, r, lean, rot, cell_fn):
    """Dreiseitige Spitze ohne Boden (3 Dreiecke) – Halm/Trieb/Stoppel."""
    base = Vector(base)
    b = [V(mb, base + Vector((math.cos(rot + 2 * math.pi * k / 3) * r, math.sin(rot + 2 * math.pi * k / 3) * r, 0)))
         for k in range(3)]
    apex = V(mb, base + Vector((lean[0], lean[1], h)))
    cen = base + Vector((lean[0], lean[1], h)) * 0.25
    for k in range(3):
        idx = [b[k], b[(k + 1) % 3], apex]
        n = K.newell([mb.v[i] for i in idx])
        c = sum((mb.v[i] for i in idx), Vector()) / 3
        out = c - cen
        if n.dot(out) < 0:
            idx.reverse()
            n = -n
        mb.f.append((idx, cell_fn(n.normalized()), False))


def field_seed():
    rng = random.Random(901)
    mb = K.MB()
    soil_tile(mb, slot=True)
    for _ in range(26):  # Erdkluten
        x, y = rng.uniform(-1.9, 1.9), rng.uniform(-1.9, 1.9)
        s = rng.uniform(0.035, 0.06)
        K.add_shape(mb, K.OCTA, (x, y, soil_z(x) + s * 0.3), (s, s * 0.8, s * 0.55), rng,
                    lambda n: C('soil' if n.z > 0.3 else 'soil_dark'), jitter=0.2, rot=rng.uniform(0, 6),
                    smooth=False)
    for i in range(ROWS):  # einzelne Saatkoerner in der Drillrille
        for j in range(12):
            x = row_x(i) + rng.uniform(-0.012, 0.012)
            y = -1.85 + j * 0.33 + rng.uniform(-0.08, 0.08)
            a = rng.uniform(0, math.pi)
            d = Vector((math.cos(a), math.sin(a), 0))
            p = Vector((x, y, HR + 0.002))
            idx = [V(mb, p + d * 0.022), V(mb, p - d * 0.022 + d.cross(Z) * 0.012),
                   V(mb, p - d * 0.022 - d.cross(Z) * 0.012)]
            F(mb, idx, C('barley'), (0, 0, 1))
    return mb


def field_young():
    rng = random.Random(902)
    mb = K.MB()
    soil_tile(mb)
    greens = [C('barley_green'), C('green', 3), C('leaf'), C('green', 4)]
    for i in range(ROWS):
        for j in range(40):
            x = row_x(i) + rng.uniform(-0.045, 0.045)
            y = -1.9 + j * (3.8 / 39) + rng.uniform(-0.02, 0.02)
            h = rng.uniform(0.13, 0.26)
            la = rng.uniform(0, 2 * math.pi)
            lean = (math.cos(la) * rng.uniform(0.02, 0.06), math.sin(la) * rng.uniform(0.02, 0.06))
            g = rng.choice(greens)
            spike(mb, (x, y, HR - 0.005), h, 0.018, lean, rng.uniform(0, 2), lambda n, g=g: g)
    return mb


def barley_stalk(mb, base, h, yaw, lean, ear_len, droop, rng, stalk_cell, ear_cell):
    """Ein Gerstenhalm als Spindel (6 Dreiecke): Bodenpunkt -> Knick-Ring (3 Vertices) -> Grannenspitze.
    Unterer Teil = Halm, oberer Teil = nach aussen/unten haengende Aehre."""
    base = Vector(base)
    d = Vector((math.cos(yaw), math.sin(yaw), 0))
    bend = base + d * lean + Vector((0, 0, h))
    ear_dir = (d * ear_len - Vector((0, 0, droop)))
    tip = bend + ear_dir
    ax = (Vector((0, 0, 1)) + ear_dir.normalized()).normalized()  # Ring quer zur Biegung
    u = ax.cross(Vector((1, 0, 0)) if abs(ax.x) < 0.9 else Vector((0, 1, 0))).normalized()
    w = ax.cross(u)
    ph = rng.uniform(0, 2 * math.pi)
    r = 0.04
    ring = [V(mb, bend + (u * math.cos(ph + 2 * math.pi * k / 3) + w * math.sin(ph + 2 * math.pi * k / 3)) * r)
            for k in range(3)]
    p0 = V(mb, base)
    pt = V(mb, tip)
    lo = (base + bend * 3) / 4
    hi = (bend * 3 + tip) / 4
    for k in range(3):
        k2 = (k + 1) % 3
        mb.face([p0, ring[k], ring[k2]], stalk_cell, False, inside=lo)
        mb.face([ring[k], pt, ring[k2]], ear_cell, False, inside=hi)


def field_ripe():
    """Reife Gerste: Reihen einzelner Halmbuesche (2-3 Halme je Busch) mit nickenden Aehren,
    dazwischen sichtbare Furchen. Alle Spitzen bleiben innerhalb der Kachel (nahtlos)."""
    rng = random.Random(903)
    mb = K.MB()
    soil_tile(mb)
    stalks = [C('straw'), C('straw'), C('barley')]
    ears = [C('barley'), C('label_gold'), C('signal', 2), C('barley')]
    PER_ROW = 9
    for i in range(ROWS):
        for j in range(PER_ROW):
            cx = row_x(i) + rng.uniform(-0.04, 0.04)
            cy = -2 + 4 * (j + 0.5) / PER_ROW + rng.uniform(-0.06, 0.06)
            n = 3 if rng.random() < 0.4 else 2
            yaw0 = rng.uniform(0, 2 * math.pi)
            hc = rng.uniform(0.66, 0.84)  # Buschhoehe
            for s in range(n):
                yaw = yaw0 + s * 2 * math.pi / n + rng.uniform(-0.5, 0.5)
                h = hc * rng.uniform(0.9, 1.05)
                lean = rng.uniform(0.05, 0.1)
                el, dr = rng.uniform(0.15, 0.2), rng.uniform(0.12, 0.19)
                reach = lean + el + 0.03
                bx = max(-1.99 + reach, min(1.99 - reach, cx + math.cos(yaw) * 0.025))
                by = max(-1.99 + reach, min(1.99 - reach, cy + math.sin(yaw) * 0.025))
                barley_stalk(mb, (bx, by, HR - 0.01), h, yaw, lean, el, dr, rng,
                             rng.choice(stalks), rng.choice(ears))
    return mb


def field_harvested():
    rng = random.Random(904)
    mb = K.MB()
    soil_tile(mb, top='soil', slope='soil_dark')
    stub = [C('straw'), C('barley'), C('wood_light', 4)]
    for i in range(ROWS):
        for j in range(36):
            x = row_x(i) + rng.uniform(-0.05, 0.05)
            y = -1.95 + j * (3.9 / 35) + rng.uniform(-0.03, 0.03)
            c = rng.choice(stub)
            spike(mb, (x, y, HR - 0.005), rng.uniform(0.06, 0.12), 0.014,
                  (rng.uniform(-0.015, 0.015), rng.uniform(-0.015, 0.015)), rng.uniform(0, 2), lambda n, c=c: c)
    for _ in range(55):  # liegengebliebenes Stroh
        x, y = rng.uniform(-1.85, 1.85), rng.uniform(-1.85, 1.85)
        a = rng.uniform(0, math.pi)
        d = Vector((math.cos(a), math.sin(a), 0))
        L, w = rng.uniform(0.18, 0.4) / 2, rng.uniform(0.012, 0.025)
        side = d.cross(Z) * w
        p0, p1 = Vector((x, y, 0)) - d * L, Vector((x, y, 0)) + d * L
        z0, z1 = soil_z(p0.x) + 0.012, soil_z(p1.x) + 0.012
        idx = [V(mb, (p0 - side).to_2d().to_3d() + Vector((0, 0, z0))),
               V(mb, (p1 - side).to_2d().to_3d() + Vector((0, 0, z1))),
               V(mb, (p1 + side).to_2d().to_3d() + Vector((0, 0, z1))),
               V(mb, (p0 + side).to_2d().to_3d() + Vector((0, 0, z0)))]
        F(mb, idx, rng.choice((C('straw'), C('barley'))), (0, 0, 1))
    return mb


# ---- Fass

BH = 0.55
STAVES = [3, 2, 4, 3, 2, 3, 4, 2, 3, 3, 2, 4]


def r_at(z):
    return 0.178 + 0.027 * math.sin(math.pi * z / BH)


def barrel_mb(mb, M, lod=0, bung_angle=math.pi / 2, seed=5):
    """50-l-Fass stehend (Achse Z, Boden z=0), danach mit M transformiert."""
    rng = random.Random(seed)
    start = len(mb.v)
    S = 12
    ang = [2 * math.pi * k / S + math.pi / S for k in range(S)]

    def ring(z, r):
        return [V(mb, (math.cos(a) * r, math.sin(a) * r, z)) for a in ang]
    zs = [0, 0.02, 0.14, 0.275, 0.41, 0.53, BH]
    rings = [ring(z, r_at(z)) for z in zs]
    for i in range(len(zs) - 1):
        for k in range(S):
            k2 = (k + 1) % S
            mb.face([rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]], C('wood', STAVES[k]), False,
                    inside=(0, 0, (zs[i] + zs[i + 1]) / 2))
    # Kimme + Boeden (leicht eingelassen)
    for zr, zh, sgn in ((BH, BH - 0.018, 1), (0.0, 0.018, -1)):
        rim = rings[-1] if sgn > 0 else rings[0]
        inner = ring(zh, r_at(zr) - 0.016)
        for k in range(S):
            k2 = (k + 1) % S
            mb.face([rim[k], rim[k2], inner[k2], inner[k]], C('wood', 1), False, inside=(0, 0, BH / 2))
        mb.face(inner, C('wood_light', 2), False, inside=(0, 0, BH / 2))
    # Eisenreifen
    t = 0.007
    for zc in (0.06, 0.275, 0.49):
        z0, z1 = zc - 0.018, zc + 0.018
        cell = C('steel', 1)
        if lod == 0:
            rr = [ring(z0, r_at(z0)), ring(z0, r_at(z0) + t), ring(z1, r_at(z1) + t), ring(z1, r_at(z1))]
        else:
            rr = [ring(z0, r_at(z0) + t), ring(z1, r_at(z1) + t)]
        for i in range(len(rr) - 1):
            for k in range(S):
                k2 = (k + 1) % S
                c = C('rust', 1) if rng.random() < 0.12 else cell
                mb.face([rr[i][k], rr[i][k2], rr[i + 1][k2], rr[i + 1][k]], c, False, inside=(0, 0, zc))
    # Spund
    d = Vector((math.cos(bung_angle), math.sin(bung_angle), 0))
    zb = 0.37
    a = Vector((0, 0, zb)) + d * (r_at(zb) * math.cos(math.pi / S) - 0.006)
    tube(mb, a, a + d * 0.016, 0.022, 6, C('cork'), caps=(False, True))
    xform(mb, start, M)


def barrel_single():
    mb = K.MB()
    barrel_mb(mb, Matrix.Identity(4), 0)
    return mb


def barrel_stack():
    mb = K.MB()
    for s in (-1, 1):  # Kanthoelzer
        obox(mb, (-0.72, s * 0.17 - 0.05, 0), (0.72, s * 0.17 + 0.05, 0.08), flat_cell('wood_dark', 3))
        for x in (-0.665, 0.665):  # Keile
            xi = x - math.copysign(0.07, x)
            pts = [V(mb, (x, s * 0.17 + dy, z)) for dy in (-0.045, 0.045)
                   for z in (0.08, 0.19)]
            pb = [V(mb, (xi, s * 0.17 + dy, 0.08)) for dy in (-0.045, 0.045)]
            # Keilprisma: Rueckwand senkrecht bei x, Schraege nach innen
            out = math.copysign(1, x)
            F(mb, [pts[0], pts[2], pts[3], pts[1]], C('wood', 2), (out, 0, 0))
            F(mb, [pts[1], pts[3], pb[1], pb[0]], C('wood', 4), (-out, 0, 1))
            F(mb, [pts[0], pts[1], pb[0]], C('wood', 3), (0, -1, 0))
            F(mb, [pts[2], pts[3], pb[1]], C('wood', 3), (0, 1, 0))
    rlie = r_at(0.105)
    zc = 0.08 + rlie
    dx = 0.43
    Rx = Matrix.Rotation(-math.pi / 2, 4, 'X')
    pos = [(-dx, zc), (0, zc), (dx, zc)]
    ztop = zc + math.sqrt(dx ** 2 - (dx / 2) ** 2)
    pos += [(-dx / 2, ztop), (dx / 2, ztop)]
    for n, (x, z) in enumerate(pos):
        M = Matrix.Translation((x, 0, z)) @ Rx @ Matrix.Translation((0, 0, -BH / 2))
        barrel_mb(mb, M, 1, bung_angle=-math.pi / 2 + (n - 2) * 0.12, seed=20 + n)
    return mb


# ================================================================== 10. WALDBRAND-RESTE

def ember_cell(rng, hot=0.35):
    return C('ember_hot' if rng.random() < hot else 'ember', emit=True)


def charred_lathe(mb, centers, radii, grooves, nb, rng, color_fn, ref_up=(0, 0, 1), depth=0.86, wob=0.07,
                  ang_jit=0.14, phase=0.0):
    """Verkohlter Stamm (Lathe entlang centers): Bloecke ('Krokodilhaut') mit V-Rissen.
    Je Block 3 Spalten: Blockflaeche + 2 Rissflanken (mittlere Vertex-Linie eingesenkt).
    grooves[i] = True -> ganzer Ring eingesenkt (Querriss). color_fn(i, col, is_groove)."""
    pts = [Vector(c) for c in centers]
    n = len(pts)
    tans = [(pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized() for i in range(n)]
    u = tans[0].cross(Vector(ref_up)).normalized()
    step = 2 * math.pi / nb
    band, off = 0, 0.0
    bw = [rng.uniform(1 - wob, 1 + wob) for _ in range(nb)]
    rings = []
    for i in range(n):
        t = tans[i]
        u = (u - t * u.dot(t)).normalized()
        w = t.cross(u)
        if i > 0 and grooves[i - 1]:
            band += 1
            off = rng.uniform(-ang_jit, ang_jit) * step
            bw = [rng.uniform(1 - wob, 1 + wob) for _ in range(nb)]
        ring = []
        for b in range(nb):
            for j, f in enumerate((0.0, 0.74, 0.87)):
                a = phase + (b + f) * step + off
                rr = radii[i] * bw[b]
                if j == 2 or grooves[i]:
                    rr *= depth
                ring.append(V(mb, pts[i] + (u * math.cos(a) + w * math.sin(a)) * rr))
        rings.append(ring)
    m = 3 * nb
    for i in range(n - 1):
        mid = (pts[i] + pts[i + 1]) / 2
        for c in range(m):
            c2 = (c + 1) % m
            g = (c % 3 != 0) or grooves[i] or grooves[i + 1]
            mb.face([rings[i][c], rings[i][c2], rings[i + 1][c2], rings[i + 1][c]], color_fn(i, c, g), False,
                    inside=mid)
    return rings


def char_block(rng):
    r = rng.random()
    return C('char_grey') if r < 0.55 else (C('char') if r < 0.9 else C('ash'))


def stump_burnt():
    rng = random.Random(1010)
    mb = K.MB()
    spec = [(0.0, 0.84, False), (0.15, 0.64, False), (0.3, 0.6, False), (0.33, 0.58, True), (0.36, 0.58, False),
            (0.54, 0.55, False), (0.57, 0.53, True), (0.6, 0.53, False), (0.76, 0.5, False)]
    nb = 8
    hot_cols = set(rng.sample(range(nb), 3))
    info = {'hot': []}

    def cf(i, c, g):
        b = c // 3
        if g:
            col_groove = c % 3 != 0
            if col_groove and b in hot_cols and rng.random() < 0.8 and i >= 1:
                info['hot'].append((i, c))
                return ember_cell(rng)
            if not col_groove and rng.random() < 0.3:
                return ember_cell(rng, 0.2)
            return C('char')
        return char_block(rng)
    rings = charred_lathe(mb, [(0, 0, z) for z, _, _ in spec], [r for _, r, _ in spec], [g for _, _, g in spec],
                          nb, rng, cf, ref_up=(1, 0, 0), phase=0.3)
    # abgebrochene, zackige Oberkante
    top = rings[-1]
    spikes = set(rng.sample(range(nb), 3))
    for c, vi in enumerate(top):
        b = c // 3
        mb.v[vi].z += rng.uniform(0.18, 0.34) if b in spikes else rng.uniform(-0.04, 0.08)
    ctop = Vector((0.03, -0.02, 0.76))
    K.add_disc(mb, top, ctop, ctop - Z * 2, [(0.78, C('char')), (0.5, C('ember', emit=True))],
               C('ember_hot', emit=True), sink=0.16, axis=Z)
    # Wurzelanlaeufe
    for k in range(4):
        a = 0.3 + k * math.pi / 2 + rng.uniform(-0.3, 0.3)
        d = Vector((math.cos(a), math.sin(a), 0))
        K.add_tube(mb, [d * 0.6 + Z * 0.16, d * 1.08 - Z * 0.02], [0.17, 0.05], 4,
                   lambda k2, i: C('char_grey') if k2 % 2 else C('char'), phase=0.785,
                   cap_cell=C('char'), ref_up=(0, 0, 1))
    # Holzkohlebrocken
    for p, s in (((0.95, 0.55, 0.05), 0.11), ((-0.7, 0.85, 0.04), 0.08)):
        K.add_shape(mb, K.ico(0), p, (s, s * 0.8, s * 0.6), rng,
                    lambda n: ember_cell(rng) if n.z < 0.2 and rng.random() < 0.3 else C('char_grey'),
                    jitter=0.25, rot=rng.uniform(0, 3), smooth=False)
    # Andockpunkte fuer Partikel (Godot)
    i, c = sorted(info['hot'], key=lambda t: abs(t[0] - 4))[0]
    face_pts = [mb.v[rings[i][c]], mb.v[rings[i][(c + 1) % 24]], mb.v[rings[i + 1][c]], mb.v[rings[i + 1][(c + 1) % 24]]]
    hp = sum(face_pts, Vector()) / 4
    hp += Vector((hp.x, hp.y, 0)).normalized() * 0.03
    anchors = {'smoke_top': (ctop.x, ctop.y, 0.95), 'fire_top': (ctop.x, ctop.y, 0.62),
               'smoke_crack': tuple(round(v, 3) for v in hp)}
    return mb, anchors


def log_burnt():
    rng = random.Random(2020)
    mb = K.MB()
    spec = [(-2.4, 0.43, False), (-1.42, 0.42, False), (-1.37, 0.41, True), (-1.32, 0.41, False),
            (-0.3, 0.4, False), (-0.25, 0.39, True), (-0.2, 0.39, False), (0.92, 0.37, False),
            (0.97, 0.37, True), (1.02, 0.37, False), (2.4, 0.35, False)]
    nb = 7
    hot_cols = set(rng.sample(range(nb), 3))
    info = {'hot': []}

    def cf(i, c, g):
        b = c // 3
        if g:
            col_groove = c % 3 != 0
            if col_groove and b in hot_cols and rng.random() < 0.7:
                info['hot'].append((i, c))
                return ember_cell(rng)
            if not col_groove and rng.random() < 0.35:
                return ember_cell(rng, 0.2)
            return C('char')
        return char_block(rng)
    cs = [(x, 0.06 * math.sin(x * 0.9), r * 0.93) for x, r, _ in spec]
    rings = charred_lathe(mb, cs, [r for _, r, _ in spec], [g for _, _, g in spec], nb, rng, cf,
                          ref_up=(0, 0, 1), phase=0.2)
    m = 3 * nb
    ends = []
    for ring, sgn, c in ((rings[0], -1, cs[0]), (rings[-1], 1, cs[-1])):
        for vi in ring:  # weggebrannte, zackige Enden
            mb.v[vi].x -= sgn * rng.uniform(0.0, 0.22)
        cen = Vector(c) - Vector((sgn * 0.06, 0, 0))
        K.add_disc(mb, ring, cen, cen - Vector((sgn * 2, 0, 0)),
                   [(0.75, C('char')), (0.45, C('ember', emit=True))], C('ember_hot', emit=True),
                   sink=0.14, axis=(sgn, 0, 0))
        ends.append(cen)
    # verkohlter Aststummel
    sb = Vector((0.5, 0.02, cs[6][2] + 0.3))
    K.add_tube(mb, [sb - Vector((0, 0, 0.12)), sb + Vector((0.18, 0.1, 0.22))], [0.1, 0.06], 4,
               lambda k, i: C('char_grey') if k % 2 else C('char'), cap_cell=ember_cell(rng, 1.0))
    # Andockpunkte
    top_hot = [hc for hc in info['hot']]
    best = None
    for i, c in top_hot:
        p = (mb.v[rings[i][c]] + mb.v[rings[i + 1][(c + 1) % m]]) / 2
        if best is None or p.z > best.z:
            best = p
    anchors = {'smoke_end_a': tuple(round(v, 3) for v in ends[0]),
               'smoke_end_b': tuple(round(v, 3) for v in ends[1]),
               'fire_crack': tuple(round(v, 3) for v in (best + Vector((0, 0, 0.03))))}
    return mb, anchors


def scorch_decal():
    rng = random.Random(3030)
    mb = K.MB()
    S, z = 22, 0.005
    base = []
    for k in range(S):
        a = 2 * math.pi * k / S
        # mittlerer Radius ~3,0 m -> etwa 6 m Durchmesser (unregelmaessiger Rand bis 3,1 m)
        r = 3.0 + 0.1 * math.sin(3 * a + 1.0) + 0.06 * math.sin(5 * a + 2.0) + rng.uniform(-0.04, 0.04)
        base.append((a + rng.uniform(-0.05, 0.05), min(r, 3.1)))
    fracs = [1.0, 0.84, 0.64, 0.43, 0.22]
    rings = []
    for fi, fr in enumerate(fracs):
        ring = []
        for a, r in base:
            j = 1.0 if fi == 0 else rng.uniform(0.9, 1.1)
            rr = r * fr * j
            ring.append(V(mb, (math.cos(a) * rr, math.sin(a) * rr, z)))
        rings.append(ring)

    def band(fi):
        if fi == 0:
            return C('ash') if rng.random() < 0.75 else C('char_grey')
        if fi == 1:
            return C('char_grey') if rng.random() < 0.7 else C('ash')
        if fi == 2:
            return C('char_grey') if rng.random() < 0.5 else C('char')
        return C('char')
    for fi in range(len(rings) - 1):
        A, B = rings[fi], rings[fi + 1]
        for k in range(S):
            k2 = (k + 1) % S
            F(mb, [A[k], A[k2], B[k2], B[k]], band(fi), (0, 0, 1))
    c = V(mb, (0, 0, z))
    for k in range(S):
        F(mb, [rings[-1][k], rings[-1][(k + 1) % S], c], C('char'), (0, 0, 1))
    # Glutnester und Ascheflecken (2 mm hoeher)
    for n in range(12):
        a, r = rng.uniform(0, 2 * math.pi), rng.uniform(0.2, 1.9)
        p = Vector((math.cos(a) * r, math.sin(a) * r, z + 0.002))
        s = rng.uniform(0.05, 0.12)
        rot = rng.uniform(0, 2 * math.pi)
        idx = [V(mb, p + Vector((math.cos(rot + q * 2.1) * s, math.sin(rot + q * 2.1) * s * 0.7, 0))) for q in range(3)]
        F(mb, idx, ember_cell(rng, 0.4) if n < 8 else C('ash'), (0, 0, 1))
    return mb


# ================================================================== Lauf

def build_obj(mb, name, loc=(0, 0, 0)):
    o = KK.build(mb, name)
    o.location = loc
    return o


def make_all():
    """Gibt {asset: (objekte_fuer_export, budget, ausgabepfad, extra)} zurueck."""
    A = {}
    # --- Moebel
    table = build_obj(beer_table(), 'table')
    bf = build_obj(beer_bench(), 'bench_front', (0, 0.55, 0))
    bb = build_obj(beer_bench(), 'bench_back', (0, -0.55, 0))
    emp = [child_empty('place_table_%d' % (i + 1), table, (x, 0, 0.76))
           for i, x in enumerate((-0.825, -0.275, 0.275, 0.825))]
    emp += [child_empty('place_bench_front', bf, (0, 0, 0.47)), child_empty('place_bench_back', bb, (0, 0, 0.47))]
    A['beer_tent_set'] = ([table, bf, bb] + emp, 800 * 3, os.path.join(OUT_FURN, 'beer_tent_set.glb'),
                          {'per_part_budget': 800})
    drum = build_obj(cable_drum(), 'cable_drum_table')
    A['cable_drum_table'] = ([drum, child_empty('place_drum', drum, (0, 0, 1.05))], 800,
                             os.path.join(OUT_FURN, 'cable_drum_table.glb'), {})
    body = build_obj(cooler_body(), 'cooler_box')
    lid = build_obj(cooler_lid(), 'cooler_lid')
    hinge = Vector((0, -0.205, 0.33))
    lid.data.transform(Matrix.Translation(-hinge))
    lid.location = hinge
    lid.parent = body
    pe = child_empty('place_cooler', lid, (0, 0.205, 0.07))
    A['cooler_box'] = ([body, lid, pe], 800, os.path.join(OUT_FURN, 'cooler_box.glb'), {})
    # --- Feld + Fass
    for st, fn in (('seed', field_seed), ('young', field_young), ('ripe', field_ripe), ('harvested', field_harvested)):
        n = 'barley_field_' + st
        A[n] = ([build_obj(fn(), n)], 1500, os.path.join(OUT_FARM, n + '.glb'), {})
    A['barrel_50l'] = ([build_obj(barrel_single(), 'barrel_50l')], 500, os.path.join(OUT_FARM, 'barrel_50l.glb'), {})
    A['barrel_stack'] = ([build_obj(barrel_stack(), 'barrel_stack')], 2000,
                         os.path.join(OUT_FARM, 'barrel_stack.glb'), {})
    # --- Brand
    mb, anc = stump_burnt()
    st = build_obj(mb, 'stump_burnt')
    A['stump_burnt'] = ([st] + [child_empty(k, st, v) for k, v in anc.items()], 800,
                        os.path.join(OUT_BURNT, 'stump_burnt.glb'), {})
    mb, anc = log_burnt()
    lg = build_obj(mb, 'log_burnt')
    A['log_burnt'] = ([lg] + [child_empty(k, lg, v) for k, v in anc.items()], 800,
                      os.path.join(OUT_BURNT, 'log_burnt.glb'), {})
    A['scorch_decal'] = ([build_obj(scorch_decal(), 'scorch_decal')], 300,
                         os.path.join(OUT_BURNT, 'scorch_decal.glb'), {})
    bpy.context.view_layer.update()
    return A


def empties_info(objs):
    return {o.name: [round(v, 3) for v in o.matrix_world.translation] for o in objs if o.type == 'EMPTY'}


VIEWS = {  # center, ortho, human_x, front_y
    'beer_tent_set': ((0, 0, 0.8), 3.8, -1.55, 0.95),
    'cable_drum_table': ((0, 0, 0.9), 3.4, -0.95, 0.6),
    'cooler_box': ((0, 0, 0.9), 3.4, -0.8, 0.4),
    'barrel_50l': ((0, 0, 0.9), 3.4, -0.7, 0.35),
    'barrel_stack': ((0, 0, 0.9), 3.4, -1.1, 0.5),
    'stump_burnt': ((0, 0, 0.9), 3.4, -1.4, 1.2),
    'log_burnt': ((0, 0, 0.5), 5.8, None, 0.8),
    'scorch_decal': ((0, 0, 0.3), 8.0, -2.0, 3.2),
    'barley_field_seed': ((0, 0, 0.4), 6.4, -2.6, 2.2),
    'barley_field_young': ((0, 0, 0.4), 6.4, -2.6, 2.2),
    'barley_field_ripe': ((0, 0, 0.5), 6.4, -2.6, 2.2),
    'barley_field_harvested': ((0, 0, 0.4), 6.4, -2.6, 2.2),
}


def bottles_on(empties):
    mb = K.MB()
    for e in empties:
        p = e.matrix_world.translation
        obox(mb, (p.x - 0.035, p.y - 0.035, p.z), (p.x + 0.035, p.y + 0.035, p.z + 0.2), C('bottle_brown'))
        obox(mb, (p.x - 0.014, p.y - 0.014, p.z + 0.2), (p.x + 0.014, p.y + 0.014, p.z + 0.27), C('bottle_brown'))
    o = KK.build(mb, 'prev_bottles')
    return o


def run(do_export=True, do_preview=True):
    KK.clear_scene()
    os.makedirs(TMP, exist_ok=True)
    A = make_all()
    reps = {}
    for name, (objs, budget, path, extra) in A.items():
        meshes = [o for o in objs if o.type == 'MESH']
        r = KK.report(meshes, budget)
        r['parts_tris'] = {o.name: K.tri_count(o) for o in meshes}
        r['check'] = {o.name: mesh_check(o) for o in meshes}
        r['empties'] = empties_info(objs)
        if extra.get('per_part_budget'):
            r['ok'] = r['ok'] and all(t <= extra['per_part_budget'] for t in r['parts_tris'].values())
        if do_export:
            KK.export(objs, path, animations=False)
            r['glb'] = KK.verify_glb(path)
        reps[name] = r
        print('REPORT', name, r)
    print('OVER_BUDGET', [n for n, r in reps.items() if not r['ok']])
    if do_preview:
        allmesh = [o for o in bpy.data.objects if o.type == 'MESH']
        shots = []
        for name in VIEWS:
            objs = A[name][0]
            for o in allmesh:
                o.hide_render = o not in objs
            extra = []
            pl = [o for o in objs if o.type == 'EMPTY' and o.name.startswith('place_')]
            if pl:
                extra.append(bottles_on(pl))
            (cx, cy, cz), w, hx, fy = VIEWS[name]
            helpers = KK.preview_helpers(min(w * 0.6, 4), x=cx, front_y=fy, human_x=hx, label_size=w * 0.035)
            t = KK.title('%s  (%d tris)' % (name, reps[name]['tris']), (cx, cy, cz + w * 0.33), w * 0.042,
                         rot_z=math.radians(145))
            p = os.path.join(TMP, '_p_%02d.png' % len(shots))
            KK.render_view((cx, cy, cz), w, (600, 480), p)
            KK.remove(helpers + [t] + extra)
            shots.append(p)
        grid = os.path.join(TMP, '_grid.png')
        KK.grid_images(shots, grid, 4, max_width=2400)
        # Feldkacheln nebeneinander (Nahtlosigkeit) + Brandstelle mit Stumpf und Stamm
        for o in allmesh:
            o.hide_render = True
        inst = []
        stages = ['seed', 'young', 'ripe', 'harvested']
        for i, st in enumerate(stages):
            src = bpy.data.objects['barley_field_' + st]
            for j in range(2):
                o = src.copy()
                o.hide_render = False
                o.location = (-6 + 4 * i, -4 + 4 * j, 0)
                bpy.context.scene.collection.objects.link(o)
                inst.append(o)
            inst.append(KK.title(st, (-6 + 4 * i, 2.7, 0.1), 0.6, rot_z=math.radians(145)))
        for src, loc, rot in (('scorch_decal', (13, -1, 0), 0), ('stump_burnt', (12.4, -0.6, 0), 0),
                              ('log_burnt', (13.4, -2.0, 0), 0.5)):
            o = bpy.data.objects[src].copy()
            o.hide_render = False
            o.location = loc
            o.rotation_euler = (0, 0, rot)
            bpy.context.scene.collection.objects.link(o)
            inst.append(o)
        inst.append(KK.human(-9.0, -3.0, 0))
        inst.append(KK.title('field tiles 2x tiled per stage (4 m grid)  |  burnt site', (2, 2.5, 7.5), 0.7,
                             rot_z=math.radians(145)))
        sp = os.path.join(TMP, '_scene.png')
        KK.render_view((2.5, -1.5, 0.8), 26, (2400, 1000), sp, elev_deg=28)
        KK.remove(inst)
        import kahl_preview as P
        P.stitch_vertical([grid, sp], PREV, max_width=2400)
    return reps


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    run('noexport' not in _args, 'nopreview' not in _args)
    print('DONE')
