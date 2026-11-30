"""KAHLSCHLAG – modulares Fundament-Bauset (CC0, eigene Arbeit), prozedural mit dem gemeinsamen Kit.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/build_kit.py -- [noexport] [nopreview]
Erzeugt assets/models/build/<teil>.glb (12 Teile) und docs/art/preview_build_kit.png.

Allgemein: Meter, Blender Z-up (Export glTF binary, Y-up), Vorderseite/Aussenseite = +Y,
eine gemeinsame 256x256-Palette (`build_palette`, KK.use_big_palette), je Teil max. 300 Dreiecke,
keine Modifier (Meshes werden direkt gebaut), Normalen nach aussen (wird beim Lauf geprueft).

SNAP-KONVENTIONEN (Raster 4 m, alle Masse exakt):
  Zellen-Teile  (foundation_4x4, foundation_4x4_half, ramp_4x4, ramp_4x4_half, stairs_4m, roof_4x4)
    Ursprung = Mitte der 4x4-Zelle, unten. Grundriss x,y in [-2, 2]. In Welt: Zellmitte (4i, 4j).
    - foundation_4x4: Oberkante z = 1.0. foundation_4x4_half: Oberkante z = 0.5.
      Obere Kanten 5 cm gefast (Stahlkante), untere 3 cm -> zwischen Platten entsteht eine
      bewusste kleine V-Fuge; Seitenflaechen liegen exakt auf den Zellgrenzen (keine Luecke).
      Rasterlinien im 1-m-Raster auf der Oberseite (koplanar eingebaut, kein Z-Fighting).
    - ramp_4x4 / ramp_4x4_half: niedrige Kante bei -Y (z = 0, 3 cm Lippe), hohe Kante bei +Y
      (z = 1.0 bzw. 0.5) -> man laeuft "vorwaerts" (+Y) hinauf. In die Zelle VOR ein Fundament
      legen und so drehen, dass +Y zum Fundament zeigt.
    - stairs_4m: Stahltreppe 4 m breit, Lauf 2 m: belegt y in [0, 2] der Zelle (hintere Haelfte),
      oberste Stufe = Fundamentoberkante z = 1.0 an y = +2. Platzierung wie Rampe.
    - roof_4x4: Unterseite (Auflagerebene) z = 0; auf Wandoberkante setzen:
      z = Fundament-Oberkante + 4.0. Bleche liegen exakt in [-2, 2], Rippen-Teilung 0.5 m kachelt.
  Kanten-Teile  (wall_4m, wall_4m_window, wall_4m_door, railing_4m)
    Ursprung = Kantenmitte, unten, auf der Fundamentoberkante. Laengsachse = X, symmetrisch zur
    Kantenlinie (y = 0), +Y = aussen. Welt: Zellmitte + (0, +-2) mit Drehung 0/180 Grad oder
    (+-2, 0) mit +-90 Grad.
    - Waende: 4.0 m hoch (inkl. Abdeckblech), Laenge 3.8 m (x in [-1.9, 1.9]), Tiefe 0.17 m.
      Die 0.2 m fehlende Laenge fuellt pillar_4m auf jedem Rasterpunkt, an dem Waende enden
      (Ecken UND gerade Stoesse) -> keine Ueberlappung, kein Z-Fighting an Ecken.
    - railing_4m: 1.1 m hoch, Handlauf/Knieleiste/Fussleiste laufen exakt von x = -2 bis 2,
      Pfosten bei x = +-1.9 und +-0.633 (Stoss zweier Gelaender: Pfosten 20 cm auseinander).
  Punkt-Teile   (pillar_4m, railing_corner)
    Ursprung = Rasterpunkt (Zellecke), unten.
    - pillar_4m: H-Traeger 0.2 x 0.2 m, 4.0 m hoch; Flansche liegen auf x = +-0.1 (Waende entlang X
      stossen bundig an), um 90 Grad drehbar. Fussplatte 0.3 m.
    - railing_corner: Eckpfosten 0.1 x 0.1 m, 1.16 m hoch. Er sitzt auf dem Rasterpunkt, an dem
      zwei railing_4m im L zusammenlaufen, und umschliesst deren Rohr- und Fussleisten-Enden
      (diese enden genau im Rasterpunkt). Funktioniert fuer jede Eckrichtung.
"""

import math
import os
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

OUT = os.path.join(ROOT, 'assets', 'models', 'build')
PREV = os.path.join(ROOT, 'docs', 'art', 'preview_build_kit.png')
TMP = os.path.join(ROOT, 'build', 'tmp_build_kit')
BUDGET = 300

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
    """Streifen zwischen einer Kante mit vielen Punkten (inner, von oa- zu ob-Seite) und einer
    Gegenkante mit nur zwei Punkten (oa, ob) – ohne T-Stoesse."""
    k = (len(inner) - 1) // 2
    for i in range(k):
        F(mb, [oa, inner[i], inner[i + 1]], cell, out)
    F(mb, [oa, inner[k], ob], cell, out)
    for i in range(k, len(inner) - 1):
        F(mb, [ob, inner[i], inner[i + 1]], cell, out)


_BOXF = {'-x': ((0, 1, 3, 2), (-1, 0, 0)), '+x': ((4, 5, 7, 6), (1, 0, 0)),
         '-y': ((0, 1, 5, 4), (0, -1, 0)), '+y': ((2, 3, 7, 6), (0, 1, 0)),
         '-z': ((0, 2, 6, 4), (0, 0, -1)), '+z': ((1, 3, 7, 5), (0, 0, 1))}


def obox(mb, M, mn, mx, cells, skip=()):
    """Quader (lokal mn..mx) mit Matrix M. cells: Zelle, dict je Seite ('+z' ...) oder fn(normal)."""
    v = [V(mb, M @ Vector((x, y, z))) for x in (mn[0], mx[0]) for y in (mn[1], mx[1]) for z in (mn[2], mx[2])]
    R = M.to_3x3()
    for key, (q, d) in _BOXF.items():
        if key in skip:
            continue
        out = R @ Vector(d)
        if callable(cells):
            cell = cells(out.normalized())
        elif isinstance(cells, dict):
            cell = cells.get(key, cells.get('*'))
        else:
            cell = cells
        F(mb, [v[i] for i in q], cell, out)


def box(mb, mn, mx, cells, skip=()):
    obox(mb, Matrix.Identity(4), mn, mx, cells, skip)


def shade(name, base=3):
    """Oben eine Stufe heller, unten eine dunkler, Seiten Basis."""
    return KK.flat(name, base)


def prism(mb, poly, ext, cells, skip_sides=()):
    """Konvexes ebenes Polygon (geordnet) um `ext` extrudiert. cells(kind, i) mit kind 'cap0','cap1','side'."""
    poly = [Vector(p) for p in poly]
    ext = Vector(ext)
    a = [V(mb, p) for p in poly]
    b = [V(mb, p + ext) for p in poly]
    cen = sum(poly, Vector()) / len(poly)
    F(mb, a, cells('cap0', 0), -ext)
    F(mb, b, cells('cap1', 0), ext)
    n = len(a)
    for i in range(n):
        if i in skip_sides:
            continue
        j = (i + 1) % n
        mid = (poly[i] + poly[j]) / 2
        F(mb, [a[i], a[j], b[j], b[i]], cells('side', i), mid - cen)


def tube(mb, a, b, r, sides, cell, cap_cell=None, phase=0.0):
    """Rohr mit flachen Deckeln (n-Eck)."""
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
    F(mb, ra, cap_cell or cell, -t)
    F(mb, rb, cap_cell or cell, t)


def loft(mb, rings, cells):
    """Seitenflaechen zwischen aufeinanderfolgenden Ringen (gleich viele Punkte, um die Z-Achse)."""
    for r in range(len(rings) - 1):
        A, B = rings[r], rings[r + 1]
        n = len(A)
        for k in range(n):
            k2 = (k + 1) % n
            idx = [A[k], A[k2], B[k2], B[k]]
            cen = sum((mb.v[i] for i in idx), Vector()) / 4
            F(mb, idx, cells(r, k), Vector((cen.x, cen.y, 0)))


def rect_ring(mb, x0, x1, y0, y1, z):
    return [V(mb, (x0, y0, z)), V(mb, (x1, y0, z)), V(mb, (x1, y1, z)), V(mb, (x0, y1, z))]


def chamfer_slab(mb, cx, cy, sx, sy, z0, z1, c, side, cham, top, bottom=None):
    """Platte mit gefasten oberen Kanten (20 Dreiecke)."""
    hx, hy = sx / 2, sy / 2
    r0 = rect_ring(mb, cx - hx, cx + hx, cy - hy, cy + hy, z0)
    r1 = rect_ring(mb, cx - hx, cx + hx, cy - hy, cy + hy, z1 - c)
    r2 = rect_ring(mb, cx - hx + c, cx + hx - c, cy - hy + c, cy + hy - c, z1)
    loft(mb, [r0, r1, r2], lambda r, k: side if r == 0 else cham)
    F(mb, r2, top, (0, 0, 1))
    F(mb, r0, bottom or side, (0, 0, -1))


def frame_ring(mb, o, i, y0, y1, cells):
    """Rechteckiger Rahmen in der XZ-Ebene: o/i = (x0, x1, z0, z1) aussen/innen, Tiefe y0..y1.
    cells(kind) mit kind 'front', 'back', 'reveal', 'outer'."""
    def ring(r, y):
        x0, x1, z0, z1 = r
        return [V(mb, (x0, y, z0)), V(mb, (x1, y, z0)), V(mb, (x1, y, z1)), V(mb, (x0, y, z1))]
    of, inf, ob, ib = ring(o, y1), ring(i, y1), ring(o, y0), ring(i, y0)
    hc = Vector(((i[0] + i[1]) / 2, 0, (i[2] + i[3]) / 2))
    for k in range(4):
        k2 = (k + 1) % 4
        F(mb, [of[k], of[k2], inf[k2], inf[k]], cells('front'), (0, 1, 0))
        F(mb, [ob[k], ob[k2], ib[k2], ib[k]], cells('back'), (0, -1, 0))
        q = [inf[k], inf[k2], ib[k2], ib[k]]
        cen = sum((mb.v[j] for j in q), Vector()) / 4
        F(mb, q, cells('reveal'), Vector((hc.x - cen.x, 0, hc.z - cen.z)))
        q = [of[k], of[k2], ob[k2], ob[k]]
        cen = sum((mb.v[j] for j in q), Vector()) / 4
        F(mb, q, cells('outer'), Vector((cen.x - hc.x, 0, cen.z - hc.z)))


# ------------------------------------------------------------------ Teile

def foundation(name, h):
    mb = K.MB()
    c, cb, lw = 0.05, 0.03, 0.025
    band = 0.14 if h > 0.6 else 0.11
    xs = [-2 + c, -1 - lw, -1 + lw, -lw, lw, 1 - lw, 1 + lw, 2 - c]
    lines = {1, 3, 5}
    # wenige dunklere Flecken (Abnutzung) auf der Oberseite
    stains = {(0, 4), (2, 6), (4, 2), (6, 0), (6, 6), (2, 0), (4, 4)}
    G = [[V(mb, (xs[i], xs[j], h)) for j in range(8)] for i in range(8)]
    for i in range(7):
        for j in range(7):
            if i in lines or j in lines:
                cell = C('concrete', 2)
            elif (i, j) in stains:
                cell = C('concrete', 3)
            else:
                cell = C('concrete', 4)
            F(mb, [G[i][j], G[i + 1][j], G[i + 1][j + 1], G[i][j + 1]], cell, (0, 0, 1))
    R1 = rect_ring(mb, -2, 2, -2, 2, h - c)
    sides = [([G[i][0] for i in range(8)], 0, 1, (0, -1, 1)),
             ([G[7][j] for j in range(8)], 1, 2, (1, 0, 1)),
             ([G[i][7] for i in reversed(range(8))], 2, 3, (0, 1, 1)),
             ([G[0][j] for j in reversed(range(8))], 3, 0, (-1, 0, 1))]
    for inner, a, b, out in sides:
        fan(mb, inner, R1[a], R1[b], C('steel', 5), out)
    R2 = rect_ring(mb, -2, 2, -2, 2, h - c - band)
    R3 = rect_ring(mb, -2, 2, -2, 2, cb)
    R4 = rect_ring(mb, -2 + cb, 2 - cb, -2 + cb, 2 - cb, 0)

    def cells(r, k):
        if r == 0:  # Stahlkante, eine Seite staerker angelaufen
            return C('steel', 2 if k == 3 else 3)
        if r == 1:
            return C('concrete', 3)
        return C('concrete', 2)
    loft(mb, [R1, R2, R3, R4], cells)
    F(mb, R4, C('concrete', 1), (0, 0, -1))
    return mb


def ramp(name, H):
    mb = K.MB()
    lip = 0.03

    def zf(y):
        return lip + (H - lip) * (y + 2) / 4

    xs = [-2, -1.88, 1.88, 2]
    ys = [-2, -1.8, 1.85, 2]
    T = [[V(mb, (xs[i], ys[j], zf(ys[j]))) for j in range(4)] for i in range(4)]
    up = Vector((0, -(H - lip), 4)).normalized()
    for i in range(3):
        for j in range(3):
            if j == 0:
                cell = C('signal', 3)
            elif j == 2:
                cell = C('steel', 4)
            elif i != 1:
                cell = C('steel', 3)
            else:
                cell = C('concrete', 4)
            F(mb, [T[i][j], T[i + 1][j], T[i + 1][j + 1], T[i][j + 1]], cell, up)
    BL, BR = V(mb, (-2, -2, 0)), V(mb, (2, -2, 0))
    KL, KR = V(mb, (-2, 2, 0)), V(mb, (2, 2, 0))
    fan(mb, [T[i][0] for i in range(4)], BL, BR, C('signal', 1), (0, -1, 0))
    fan(mb, [T[i][3] for i in range(4)], KL, KR, C('concrete', 2), (0, 1, 0))
    fan(mb, [T[0][j] for j in range(4)], BL, KL, C('concrete', 3), (-1, 0, 0))
    fan(mb, [T[3][j] for j in range(4)], BR, KR, C('concrete', 3), (1, 0, 0))
    F(mb, [BL, BR, KR, KL], C('concrete', 1), (0, 0, -1))
    # Profilrippen (Stahl) quer zur Laufrichtung
    d = Vector((0, 4, H - lip)).normalized()
    n = 8
    for k in range(n):
        y = -1.45 + k * 0.42
        M = K.frame_matrix((0, y, zf(y)), d, (1, 0, 0))
        rust = k == 2
        obox(mb, M, (-1.8, -0.03, -0.008), (1.8, 0.03, 0.03),
             {'+z': C('rust', 3) if rust else C('steel', 5), '*': C('rust', 2) if rust else C('steel', 3)},
             skip=('-z',))
    return mb


def stairs(name):
    mb = K.MB()
    stl = lambda kind, i: C('steel', 4 if kind == 'side' and i == 1 else 2)  # noqa: E731
    # Wangen (Stahl), seitlich aussen
    for x0 in (-1.98, 1.88):
        prism(mb, [(x0, 0, 0), (x0, 0, 0.28), (x0, 2, 1.0), (x0, 2, 0.6)], (0.1, 0, 0),
              lambda kind, i: C('steel', 3) if kind.startswith('cap') else C('steel', 4 if i == 1 else 2))
    # Mittelholm unter den Stufen
    prism(mb, [(-0.04, 0.1, 0), (-0.04, 0.75, 0), (-0.04, 2, 0.5), (-0.04, 2, 0.76)], (0.08, 0, 0),
          lambda kind, i: C('steel', 1))
    # Stufen: Gitterrost + gelbe Trittkante
    for i in range(4):
        y0, z1 = 0.5 * i, 0.2 * (i + 1)
        z0 = z1 - 0.04
        box(mb, (-1.88, y0, z0), (1.88, y0 + 0.07, z1), {'+z': C('signal', 4), '*': C('signal', 2)}, skip=('+y',))
        box(mb, (-1.88, y0 + 0.07, z0), (1.88, y0 + 0.5, z1),
            {'+z': C('steel', 4 if i % 2 else 3), '*': C('steel', 1)}, skip=('-y',))
    # Fussplatten
    for x0 in (-2.0, 1.86):
        box(mb, (x0, -0.06, 0), (x0 + 0.14, 0.3, 0.03), shade('steel', 2), skip=('-z',))
    # Handlaeufe (gelb) mit je zwei Pfosten
    for x in (-1.93, 1.93):
        p0 = Vector((x, 0.12, 0.28 + 0.36 * 0.12))
        p1 = Vector((x, 1.9, 0.28 + 0.36 * 1.9))
        for p in (p0, p1):
            tube(mb, p - Vector((0, 0, 0.02)), p + Vector((0, 0, 0.92)), 0.028, 6, C('signal', 3), C('signal', 4))
        tube(mb, p0 + Vector((0, -0.06, 0.92 - 0.0216)), p1 + Vector((0, 0.06, 0.92 + 0.0216)), 0.034, 6,
             C('signal', 4), C('signal', 2))
    return mb


def railing(name):
    mb = K.MB()
    for x in (-1.9, -0.633, 0.633, 1.9):
        box(mb, (x - 0.045, -0.045, 0), (x + 0.045, 0.045, 0.03), shade('steel', 2), skip=('-z',))
        tube(mb, (x, 0, 0.02), (x, 0, 1.1), 0.03, 6, C('signal', 3), C('signal', 4))
    tube(mb, (-2, 0, 1.1), (2, 0, 1.1), 0.035, 6, C('signal', 4), C('signal', 2), phase=math.pi / 6)
    tube(mb, (-2, 0, 0.58), (2, 0, 0.58), 0.025, 6, C('signal', 3), C('signal', 2), phase=math.pi / 6)
    box(mb, (-2, -0.012, 0.04), (2, 0.012, 0.16), {'+z': C('signal', 3), '*': C('signal', 1)})
    return mb


def railing_corner(name):
    mb = K.MB()
    chamfer_slab(mb, 0, 0, 0.16, 0.16, 0, 0.045, 0.012, C('steel', 2), C('steel', 3), C('steel', 3), C('steel', 1))
    KK.box(mb, (0, 0, 0.6), (0.1, 0.1, 1.14), 'signal', 3, bevel=0.12)
    chamfer_slab(mb, 0, 0, 0.12, 0.12, 1.13, 1.165, 0.012, C('signal', 2), C('signal', 4), C('signal', 5))
    # gelb-schwarze Warnmanschette unten
    box(mb, (-0.056, -0.056, 0.12), (0.056, 0.056, 0.22), C('black'))
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(mb, (sx * 0.065 - 0.009, sy * 0.065 - 0.009, 0.045), (sx * 0.065 + 0.009, sy * 0.065 + 0.009, 0.06),
                C('steel', 5), skip=('-z',))
    return mb


WT = 0.04       # halbe Blechdicke
RH = 0.035      # Rippenhoehe
WL = 1.9        # halbe Wandlaenge
CAP = 0.085     # halbe Tiefe Abdeck-/Fussblech


def rib(mb, x, z0, z1, side, rust=False, base=0.15, top=0.09):
    y0 = side * (WT - 0.003)
    y1 = side * (WT + RH)
    poly = [(x - base, y0, z0), (x + base, y0, z0), (x + top, y1, z0), (x - top, y1, z0)]
    fam = 'rust'

    def cells(kind, i):
        if kind.startswith('cap'):
            return C(fam, 2)
        if rust:
            return C('rust', 1) if i == 2 else C('rust', 0)
        return C(fam, 5) if i == 2 else C(fam, 4)
    prism(mb, poly, (0, 0, z1 - z0), cells, skip_sides=(0,))


def wall_trims(mb, x_ranges_bottom):
    box(mb, (-WL, -CAP, 3.92), (WL, CAP, 4.0), {'+z': C('steel', 4), '*': C('steel', 3)})
    for x0, x1 in x_ranges_bottom:
        box(mb, (x0, -CAP, 0), (x1, CAP, 0.12), {'*': C('steel', 2), '-z': C('steel', 1)})


def wall(name):
    mb = K.MB()
    wall_trims(mb, [(-WL, WL)])
    box(mb, (-WL + 0.005, -WT, 0.06), (WL - 0.005, WT, 3.96), C('rust', 3))
    for side in (1, -1):
        for x in (-1.5, -0.9, -0.3, 0.3, 0.9, 1.5):
            if side == 1 and x in (-0.9, 1.5):  # Roststellen: Rippe geteilt, unten dunkel
                zc = 0.75 if x < 0 else 1.25
                rib(mb, x, 0.10, zc, side, rust=True)
                rib(mb, x, zc, 3.94, side)
            else:
                rib(mb, x, 0.10, 3.94, side)
    return mb


def wall_window(name):
    mb = K.MB()
    wall_trims(mb, [(-WL, WL)])
    ox, oz0, oz1 = 0.6, 1.3, 2.6
    frame_ring(mb, (-WL + 0.005, WL - 0.005, 0.06, 3.96), (-ox, ox, oz0, oz1), -WT, WT,
               lambda k: C('rust', 3) if k in ('front', 'back') else C('rust', 2))
    frame_ring(mb, (-ox - 0.1, ox + 0.1, oz0 - 0.1, oz1 + 0.1), (-ox, ox, oz0, oz1), -0.08, 0.08,
               lambda k: C('steel', 1) if k != 'reveal' else C('steel', 2))
    box(mb, (-ox, -0.01, oz0), (ox, 0.01, oz1), C('glass'))
    box(mb, (-0.03, -0.03, oz0), (0.03, 0.03, oz1), C('steel', 1))
    for side in (1, -1):
        for x in (-1.5, -0.9, 0.9, 1.5):
            if side == 1 and x == 0.9:
                rib(mb, x, 0.10, 0.9, side, rust=True)
                rib(mb, x, 0.9, 3.94, side)
            else:
                rib(mb, x, 0.10, 3.94, side)
        for x in (-0.3, 0.3):
            rib(mb, x, 0.10, oz0 - 0.09, side)
            rib(mb, x, oz1 + 0.09, 3.94, side)
    return mb


def wall_door(name):
    mb = K.MB()
    dx, dz = 1.5, 3.2
    wall_trims(mb, [(-WL, -dx), (dx, WL)])
    sheet = C('rust', 3)
    box(mb, (-WL + 0.005, -WT, 0.06), (-dx, WT, 3.96), sheet)
    box(mb, (dx, -WT, 0.06), (WL - 0.005, WT, 3.96), sheet)
    box(mb, (-dx, -WT, dz), (dx, WT, 3.96), sheet)
    # Fuehrungsschienen
    for s in (-1, 1):
        box(mb, (min(s * dx, s * (dx - 0.08)), -0.07, 0), (max(s * dx, s * (dx - 0.08)), 0.07, dz),
            {'*': C('steel', 1), '+z': C('steel', 2)})
    # Rolltor-Panzer: Lamellen vorne (abwechselnd), hinten glatt
    x0, x1, zb, zt, y0, y1 = -(dx - 0.06), dx - 0.06, 0.1, dz + 0.05, -0.02, 0.02
    N = 12
    zs = [zb + (zt - zb) * k / N for k in range(N + 1)]
    fl = [V(mb, (x0, y1, z)) for z in zs]
    fr = [V(mb, (x1, y1, z)) for z in zs]
    bl0, bl1 = V(mb, (x0, y0, zb)), V(mb, (x0, y0, zt))
    br0, br1 = V(mb, (x1, y0, zb)), V(mb, (x1, y0, zt))
    for k in range(N):
        F(mb, [fl[k], fr[k], fr[k + 1], fl[k + 1]], C('concrete', 5 if k % 2 else 4), (0, 1, 0))
    F(mb, [bl0, br0, br1, bl1], C('concrete', 3), (0, -1, 0))
    F(mb, [fl[0], fr[0], br0, bl0], C('steel', 2), (0, 0, -1))
    F(mb, [fl[-1], fr[-1], br1, bl1], C('steel', 2), (0, 0, 1))
    fan(mb, fl, bl0, bl1, C('steel', 2), (-1, 0, 0))
    fan(mb, fr, br0, br1, C('steel', 2), (1, 0, 0))
    # Bodenleiste (gelb, angestossen)
    box(mb, (-(dx - 0.08), -0.035, 0.0), (dx - 0.08, 0.035, 0.12),
        {'+z': C('signal', 4), '-z': C('signal', 1), '+y': C('signal', 3), '-y': C('signal', 3), '*': C('signal', 2)})
    # Wickelkasten innen (-Y), ohne Leuchtmaterial
    prism(mb, [(-1.55, -0.035, 3.22), (-1.55, -0.34, 3.22), (-1.55, -0.40, 3.28), (-1.55, -0.40, 3.66),
               (-1.55, -0.34, 3.72), (-1.55, -0.035, 3.72)], (3.1, 0, 0),
          lambda kind, i: C('steel', 1) if kind.startswith('cap') else C('steel', 4 if i == 4 else 2))
    # Rippen: Seitenpfeiler beidseitig, Sturz nur aussen
    for side in (1, -1):
        for x in (-1.7, 1.7):
            if side == 1 and x > 0:
                rib(mb, x, 0.10, 0.7, side, rust=True)
                rib(mb, x, 0.7, 3.94, side)
            else:
                rib(mb, x, 0.10, 3.94, side)
    for x in (-0.9, -0.3, 0.3, 0.9):
        rib(mb, x, dz + 0.01, 3.94, 1)
    return mb


def pillar(name):
    mb = K.MB()
    chamfer_slab(mb, 0, 0, 0.3, 0.3, 0, 0.03, 0.01, C('steel', 2), C('steel', 3), C('steel', 3), C('steel', 1))
    chamfer_slab(mb, 0, 0, 0.22, 0.22, 3.97, 4.0, 0.008, C('steel', 2), C('steel', 4), C('steel', 4), C('steel', 1))
    ft = 0.025
    for s in (-1, 1):
        xa, xb = sorted((s * 0.1, s * (0.1 - ft)))
        segs = [(0.02, 0.9, 'signal')]
        if s == 1:  # kleine Roststelle ueber der Schutzlackierung
            segs += [(0.9, 1.25, 'rust'), (1.25, 3.98, 'steel')]
        else:
            segs += [(0.9, 3.98, 'steel')]
        for z0, z1, fam in segs:
            box(mb, (xa, -0.1, z0), (xb, 0.1, z1), {'+x': C(fam, 3), '-x': C(fam, 2), '*': C(fam, 3)})
    for z0, z1, fam in ((0.02, 0.9, 'signal'), (0.9, 3.98, 'steel')):
        box(mb, (-0.1 + ft, -0.008, z0), (0.1 - ft, 0.008, z1), {'*': C(fam, 2)}, skip=('-x', '+x'))
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(mb, (sx * 0.12 - 0.012, sy * 0.12 - 0.012, 0.03), (sx * 0.12 + 0.012, sy * 0.12 + 0.012, 0.05),
                C('steel', 5), skip=('-z',))
    return mb


def roof(name):
    mb = K.MB()
    T = 0.08
    box(mb, (-2, -2, 0), (2, 2, T), {'+z': C('steel', 3), '-z': C('steel', 1), '*': C('steel', 2)})
    for k in range(8):
        x = -1.75 + 0.5 * k
        segs = [(-2, 2, False)]
        if k == 2:
            segs = [(-2, -0.6, False), (-0.6, 0.5, True), (0.5, 2, False)]
        elif k == 6:
            segs = [(-2, 1.1, False), (1.1, 2, True)]
        for y0, y1, rust in segs:
            poly = [(x - 0.12, y0, T), (x + 0.12, y0, T), (x + 0.06, y0, T + 0.05), (x - 0.06, y0, T + 0.05)]

            def cells(kind, i, rust=rust):
                if kind.startswith('cap'):
                    return C('steel', 2)
                if rust:
                    return C('rust', 3 if i == 2 else 2)
                return C('steel', 5 if i == 2 else 4)
            prism(mb, poly, (0, y1 - y0, 0), cells, skip_sides=(0,))
    return mb


PARTS = [
    ('foundation_4x4', lambda n: foundation(n, 1.0)),
    ('foundation_4x4_half', lambda n: foundation(n, 0.5)),
    ('ramp_4x4', lambda n: ramp(n, 1.0)),
    ('ramp_4x4_half', lambda n: ramp(n, 0.5)),
    ('stairs_4m', stairs),
    ('railing_4m', railing),
    ('railing_corner', railing_corner),
    ('wall_4m', wall),
    ('wall_4m_window', wall_window),
    ('wall_4m_door', wall_door),
    ('pillar_4m', pillar),
    ('roof_4x4', roof),
]

# Vorschau: (Zentrum, Ortho-Breite, Mensch-x, front_y)
VIEWS = {
    'foundation_4x4': ((0, 0, 0.6), 7.5, 2.8, 2.3), 'foundation_4x4_half': ((0, 0, 0.4), 7.5, 2.8, 2.3),
    'ramp_4x4': ((0, 0, 0.6), 7.5, 2.8, 2.3), 'ramp_4x4_half': ((0, 0, 0.4), 7.5, 2.8, 2.3),
    'stairs_4m': ((0, 0.6, 0.8), 7.0, 2.6, 2.3), 'railing_4m': ((0, 0, 0.6), 6.0, 2.5, 0.4),
    'railing_corner': ((0, 0, 0.6), 2.6, None, 0.3), 'wall_4m': ((0, 0, 2.0), 7.5, 2.6, 0.4),
    'wall_4m_window': ((0, 0, 2.0), 7.5, 2.6, 0.4), 'wall_4m_door': ((0, 0, 2.0), 7.5, 2.6, 0.4),
    'pillar_4m': ((0, 0, 1.9), 6.5, 0.9, 0.4), 'roof_4x4': ((0, 0, 0.3), 7.5, 2.8, 2.3),
}


# ------------------------------------------------------------------ Pruefungen

def mesh_check(obj):
    """Normalen (recalc auf Kopie: Anzahl umgedrehter Flaechen), degenerierte Flaechen, lose Vertices,
    Modifier."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    before = [f.normal.copy() for f in bm.faces]
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.normal_update()
    flipped = sum(1 for f, n in zip(bm.faces, before) if f.normal.dot(n) < 0)
    degen = sum(1 for f in bm.faces if f.calc_area() < 1e-7)
    loose = sum(1 for v in bm.verts if not v.link_faces)
    nonman = sum(1 for e in bm.edges if not e.is_manifold)
    bm.free()
    return {'flipped': flipped, 'degenerate': degen, 'loose_verts': loose, 'non_manifold_edges': nonman,
            'modifiers': len(obj.modifiers)}


# ------------------------------------------------------------------ Vorschau-Szene

SCENE = [  # (teil, x, y, z, drehung_grad)
    ('foundation_4x4', -2, -2, 0, 0), ('foundation_4x4', 2, -2, 0, 0),
    ('foundation_4x4', -2, 2, 0, 0), ('foundation_4x4', 2, 2, 0, 0),
    ('foundation_4x4_half', 6, 2, 0, 0), ('ramp_4x4_half', 6, 6, 0, 180),
    ('ramp_4x4', 2, 6, 0, 180), ('stairs_4m', -2, 6, 0, 180),
    ('wall_4m_door', -2, -4, 1, 180), ('wall_4m_window', 2, -4, 1, 180),
    ('wall_4m', -4, -2, 1, 90), ('wall_4m_window', -4, 2, 1, 90),
    ('pillar_4m', -4, -4, 1, 0), ('pillar_4m', 0, -4, 1, 0), ('pillar_4m', 4, -4, 1, 0),
    ('pillar_4m', -4, 0, 1, 90), ('pillar_4m', -4, 4, 1, 90), ('pillar_4m', 0, 0, 1, 0),
    ('roof_4x4', -2, -2, 5, 0),
    ('railing_4m', 4, -2, 1, -90), ('railing_4m', 4, 2, 1, -90), ('railing_corner', 4, 4, 1, 0),
    ('railing_4m', 6, 4, 0.5, 0), ('railing_corner', 8, 4, 0.5, 0), ('railing_4m', 8, 2, 0.5, -90),
]


def run(do_export=True, do_preview=True):
    KK.clear_scene()
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TMP, exist_ok=True)
    objs, reps = {}, {}
    for name, fn in PARTS:
        mb = fn(name)
        o = KK.build(mb, name)
        objs[name] = o
        r = KK.report([o], BUDGET)
        r.update(mesh_check(o))
        if do_export:
            path = os.path.join(OUT, name + '.glb')
            KK.export([o], path, animations=False)
            r['glb'] = KK.verify_glb(path)
        reps[name] = r
        print('REPORT', name, r)
    bad = [n for n, r in reps.items() if not r['ok'] or r['flipped'] or r['degenerate'] or r['loose_verts']]
    print('PROBLEMS', bad)
    if do_preview:
        shots = []
        for name, _ in PARTS:
            for n2, o in objs.items():
                o.hide_render = n2 != name
            (cx, cy, cz), w, hx, fy = VIEWS[name]
            helpers = KK.preview_helpers(min(w * 0.6, 4), x=cx, front_y=fy, human_x=hx,
                                         label_size=w * 0.035)
            t = KK.title('%s  (%d tris)' % (name, reps[name]['tris']), (cx, cy, cz + w * 0.33), w * 0.042,
                         rot_z=math.radians(145))
            p = os.path.join(TMP, '_p_%02d.png' % len(shots))
            KK.render_view((cx, cy, cz), w, (600, 480), p)
            KK.remove(helpers + [t])
            shots.append(p)
        grid = os.path.join(TMP, '_grid.png')
        KK.grid_images(shots, grid, 4, max_width=2400)
        for o in objs.values():
            o.hide_render = True
        inst = []
        for name, x, y, z, rot in SCENE:
            o = objs[name].copy()
            o.hide_render = False
            o.location = (x, y, z)
            o.rotation_euler = (0, 0, math.radians(rot))
            bpy.context.scene.collection.objects.link(o)
            inst.append(o)
        inst.append(KK.human(-1.0, 3.0, 1.0))
        t = KK.title('assembled example (4 m grid)', (1, 0, 8.6), 0.9, rot_z=math.radians(145))
        sp = os.path.join(TMP, '_scene.png')
        KK.render_view((1.5, 1.5, 1.6), 26, (2400, 1400), sp, elev_deg=30)
        KK.remove(inst + [t])
        import kahl_preview as P
        P.stitch_vertical([grid, sp], PREV, max_width=2400)
    return reps


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    run('noexport' not in _args, 'nopreview' not in _args)
    print('DONE')
