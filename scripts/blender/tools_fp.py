"""KAHLSCHLAG – Ego-Handwerkzeuge (CC0, eigene Arbeit): Axt, Stahlaxt, Motorsaege, Bau-Tablet.

Aufruf (aus dem Repo-Root):
    blender -b --factory-startup --python scripts/blender/tools_fp.py -- [nopreview] [noexport]

Konventionen: Blender Z-up, Meter. Arbeitsende entlang +Y, oben +Z.
Ursprung = Griffpunkt der rechten Hand (Mitte der Faust am (hinteren) Griff).
- Aexte: Stiel entlang +Y, Kopf am +Y-Ende, Schneide zeigt nach -X (zur Bildmitte, wenn das Werkzeug
  rechts unten gehalten wird; ein waagerechter Hieb von rechts nach links fuehrt mit der Schneide).
- Motorsaege: hinterer (oberer) Griff im Ursprung, Schwert entlang +Y. Kette = eigenes, geskinntes
  Objekt "chain" aus Einzelgliedern an drei Bones (Obertrum, Umlenkstern, Untertrum). "Cut" bewegt die
  Kette pro Loop um genau eine Gliedteilung -> nahtlos, weil alle Glieder identisch sind.
- Tablet: Bildschirm schaut nach -Y (zum Spieler), Oberkante +Z, Griffbuegel rechts im Ursprung.
  Knopf "button" haengt am Bone "button_bone"; "Press" drueckt ihn in Richtung +Y (ins Gehaeuse).
Die Hand in der Vorschau ist nur ein Vorschau-Requisit und wird nicht exportiert.
"""

import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib  # noqa: E402

import kahl_kit as KK  # noqa: E402

importlib.reload(KK)
K = KK.K
C = KK.C
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


# ------------------------------------------------------------------ Geometrie-Helfer

def oval_tube(mb, rings, sides, cell_fn, smooth=True, cap_start=None, cap_end=None, phase=0.0):
    """Ovaler Schlauch entlang Y. rings: (cx, y, cz, rx, rz). cell_fn(ring_i, k)."""
    idx = []
    for cx, y, cz, rx, rz in rings:
        idx.append([mb.vert((cx + rx * math.cos(2 * math.pi * k / sides + phase), y,
                             cz + rz * math.sin(2 * math.pi * k / sides + phase))) for k in range(sides)])
    for i in range(len(rings) - 1):
        c = Vector([(rings[i][j] + rings[i + 1][j]) / 2 for j in range(3)])
        for k in range(sides):
            k2 = (k + 1) % sides
            mb.face([idx[i][k], idx[i][k2], idx[i + 1][k2], idx[i + 1][k]], cell_fn(i, k), smooth, inside=c)
    for ring, rr, cell, sgn in ((idx[0], rings[0], cap_start, -1), (idx[-1], rings[-1], cap_end, 1)):
        if cell is None:
            continue
        cx, y, cz, rx, rz = rr
        tip = mb.vert((cx, y + sgn * min(rx, rz) * 0.3, cz))
        for k in range(sides):
            mb.face([ring[k], ring[(k + 1) % sides], tip], cell, False, inside=(cx, y - sgn * 0.01, cz))
    return idx


def ring_at(table, y):
    """Lineare Interpolation in einer Tabelle (y, rx, rz)."""
    for (y0, a0, b0), (y1, a1, b1) in zip(table, table[1:]):
        if y0 <= y <= y1:
            t = (y - y0) / (y1 - y0) if y1 > y0 else 0
            return a0 + (a1 - a0) * t, b0 + (b1 - b0) * t
    return table[-1][1], table[-1][2]


def loft_head(mb, secs, nk, cell_fn):
    """Axtkopf als Loft entlang X. Jeder Schnitt: Rechteck in (Y, Z) mit gefasten Enden, nk Punkte je Seite.
    secs: dicts x, ylo, yhi, h (halbe Dicke), optional dx (x-Versatz je Punkt, fuer Scharten).
    cell_fn(s, i) fuer Seitenflaechen; s=-1 erste Kappe, s=-2 letzte Kappe."""
    rings, cents = [], []
    for sec in secs:
        x, ylo, yhi, h = sec['x'], sec['ylo'], sec['yhi'], sec['h']
        dx = sec.get('dx', [0.0] * nk)
        ch = min(h * 0.9, (yhi - ylo) * 0.12)
        ys = [ylo] + [ylo + ch + (yhi - ylo - 2 * ch) * j / (nk - 3) for j in range(nk - 2)] + [yhi]
        prof = [0.45] + [1.0] * (nk - 2) + [0.45]
        top = [mb.vert((x + dx[j], ys[j], h * prof[j])) for j in range(nk)]
        bot = [mb.vert((x + dx[j], ys[j], -h * prof[j])) for j in reversed(range(nk))]
        rings.append(top + bot)
        cents.append(Vector((x, (ylo + yhi) / 2, 0)))
    n = 2 * nk
    for s in range(len(secs) - 1):
        ins = (cents[s] + cents[s + 1]) / 2
        for i in range(n):
            i2 = (i + 1) % n
            mb.face([rings[s][i], rings[s][i2], rings[s + 1][i2], rings[s + 1][i]], cell_fn(s, i), False, inside=ins)
    d0 = (cents[1] - cents[0]).normalized()
    mb.face(rings[0], cell_fn(-1, 0), False, inside=cents[0] + d0 * 0.01)
    d1 = (cents[-1] - cents[-2]).normalized()
    mb.face(rings[-1], cell_fn(-2, 0), False, inside=cents[-1] - d1 * 0.01)


def prism(mb, M, pts2d, depth, cell_fn, skip_bottom=False):
    """Extrudiertes konvexes Polygon. pts2d in lokaler (Y, Z)-Ebene, Extrusion entlang lokal X (+-depth/2).
    M: 4x4 lokale -> Welt."""
    a = [mb.vert(M @ Vector((-depth / 2, p[0], p[1]))) for p in pts2d]
    b = [mb.vert(M @ Vector((depth / 2, p[0], p[1]))) for p in pts2d]
    cen = M @ Vector((0, sum(p[0] for p in pts2d) / len(pts2d), sum(p[1] for p in pts2d) / len(pts2d)))

    def emit(idx, kind):
        mb.face(idx, (0, 0), False, inside=cen)
        mb.f[-1] = (mb.f[-1][0], cell_fn(mb.normal(mb.f[-1][0]), kind), False)
    emit(a, 'side')
    emit(b, 'side')
    n = len(pts2d)
    for k in range(n):
        if skip_bottom and k == n - 1:
            continue
        emit([a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]], k)


def smooth_tube(mb, pts, r, sides, name, base=3, caps=True):
    cell = C(name, base)
    capc = C(name, min(7, base + 1)) if KK.PAL.has_family(name) else C(name)
    return K.add_tube(mb, pts, [r] * len(pts) if not isinstance(r, (list, tuple)) else r, sides,
                      lambda k, i: cell, smooth=True, cap_cell=capc if caps else None,
                      cap_start_cell=capc if caps else None)


def arc_pts(center, radius, a0, a1, n, plane='YZ'):
    c = Vector(center)
    out = []
    for i in range(n + 1):
        a = a0 + (a1 - a0) * i / n
        if plane == 'YZ':
            out.append(c + Vector((0, math.cos(a), math.sin(a))) * radius)
        else:
            out.append(c + Vector((math.cos(a), 0, math.sin(a))) * radius)
    return out


# ------------------------------------------------------------------ Aexte

def build_axe(kind):
    """kind: 'basic' (0.75 m Holz, abgenutzter Kopf, Preisaufkleber) oder 'steel' (0.9 m, Gummigriff)."""
    KK.clear_scene()
    mb = K.MB()
    basic = kind == 'basic'
    if basic:
        top = 0.672
        table = [(-0.05, 0.021, 0.017), (-0.043, 0.024, 0.019), (-0.032, 0.0225, 0.0175), (-0.015, 0.0185, 0.0148),
                 (0.05, 0.0178, 0.014), (0.15, 0.0172, 0.0136), (0.30, 0.0166, 0.0131), (0.45, 0.0168, 0.0132),
                 (0.55, 0.0182, 0.0139), (0.60, 0.0188, 0.0142), (top, 0.0188, 0.0142)]
        ys = [t[0] for t in table]
        rings = [(-0.004 if y < -0.02 else 0.0, y, 0.0, *ring_at(table, y)) for y in ys]

        def hcell(i, k):
            if i == 0:
                return C('wood', 2)
            return C('wood', 4 if math.sin(2 * math.pi * k / 10) > 0.3 else 3)
        oval_tube(mb, rings, 10, hcell, cap_start=C('wood', 2), cap_end=C('wood', 1))
        # Keil oben im Stiel
        KK.box(mb, (0, top + 0.002, 0), (0.026, 0.004, 0.004), 'grey', base=4, bevel=0.0)
        # Preisaufkleber (blanko) auf der +Z-Seite
        y0, y1 = 0.205, 0.238
        st = []
        for y in (y0, y1):
            rx, rz = ring_at(table, y)
            st.append([mb.vert((rx * 1.07 * math.cos(a), y, rz * 1.09 * math.sin(a)))
                       for a in [math.radians(55 + 70 * j / 4) for j in range(5)]])
        for j in range(4):
            mb.face([st[0][j], st[1][j], st[1][j + 1], st[0][j + 1]], C('cream', 6), False, inside=(0, (y0 + y1) / 2, 0))
        nicks = [0, 0, 0.007, 0, 0, 0.005, 0]
        secs = [dict(x=0.040, ylo=0.592, yhi=0.660, h=0.017),
                dict(x=0.030, ylo=0.585, yhi=0.667, h=0.021),
                dict(x=0.000, ylo=0.583, yhi=0.669, h=0.023),
                dict(x=-0.030, ylo=0.588, yhi=0.664, h=0.019),
                dict(x=-0.065, ylo=0.578, yhi=0.672, h=0.0135),
                dict(x=-0.100, ylo=0.560, yhi=0.688, h=0.0085),
                dict(x=-0.128, ylo=0.548, yhi=0.698, h=0.0045, dx=[v * 0.5 for v in nicks]),
                dict(x=-0.142, ylo=0.542, yhi=0.703, h=0.0012, dx=nicks)]
        worn = {(0, 1), (0, 9), (1, 2), (3, 10), (4, 3), (5, 11), (2, 12)}
        rust = {(1, 10), (4, 1), (5, 4)}
        last = len(secs) - 2

        def head_cell(s, i):
            if s == -1:
                return C('grey', 2)
            if s == -2 or s == last:
                return C('grey', 6)
            if (s, i) in rust:
                return C('wood', 1)
            if (s, i) in worn:
                return C('grey', 1)
            end = i in (6, 13)
            if s == last - 1:
                return C('grey', 4)
            return C('grey', 2 if end else 3)
        loft_head(mb, secs, 7, head_cell)
        name, length = 'axe_basic', 0.75
    else:
        top = 0.80
        table = [(-0.06, 0.022, 0.018), (-0.052, 0.026, 0.021), (-0.040, 0.0235, 0.019), (0.17, 0.0205, 0.0165),
                 (0.20, 0.0185, 0.0148), (0.40, 0.0172, 0.0138), (0.60, 0.0178, 0.0142), (top, 0.0195, 0.0152)]
        ys = [-0.06, -0.052, -0.040]
        y = -0.032
        rib = []
        while y < 0.165:
            ys.append(y)
            rib.append(len(ys) - 1)
            y += 0.024
        ys += [0.17, 0.20, 0.40, 0.60, 0.70, top]
        rings = []
        for i, y in enumerate(ys):
            rx, rz = ring_at(table, y)
            f = 1.07 if (i in rib and rib.index(i) % 2 == 0) else 1.0
            rings.append((0.0, y, 0.0, rx * f, rz * f))
        grip_end = ys.index(0.17)

        def hcell(i, k):
            if i < grip_end:
                return C('tire') if i % 2 else C('navy', 1)
            if i == grip_end:
                return C('navy', 2)
            return C('ochre', 4 if math.sin(2 * math.pi * k / 8) > 0.3 else 3)
        oval_tube(mb, rings, 8, hcell, cap_start=C('tire'), cap_end=C('navy', 1))
        # Schlagschutz-Manschette unter dem Kopf
        oval_tube(mb, [(0, 0.630, 0, 0.0215, 0.0170), (0, 0.645, 0, 0.0235, 0.0185), (0, 0.690, 0, 0.0235, 0.0185)],
                  8, lambda i, k: C('navy', 2 if i == 0 else 3), cap_start=C('navy', 2))
        KK.box(mb, (0, top + 0.002, 0), (0.03, 0.004, 0.004), 'grey', base=5, bevel=0.0)
        secs = [dict(x=0.050, ylo=0.702, yhi=0.788, h=0.021),
                dict(x=0.044, ylo=0.696, yhi=0.794, h=0.026),
                dict(x=0.000, ylo=0.694, yhi=0.797, h=0.027),
                dict(x=-0.035, ylo=0.700, yhi=0.790, h=0.022),
                dict(x=-0.080, ylo=0.685, yhi=0.802, h=0.015),
                dict(x=-0.125, ylo=0.660, yhi=0.820, h=0.0092),
                dict(x=-0.160, ylo=0.640, yhi=0.835, h=0.0046),
                dict(x=-0.176, ylo=0.632, yhi=0.840, h=0.0012)]
        last = len(secs) - 2

        def head_cell(s, i):
            end = i in (6, 13)
            if s == -1:
                return C('grey', 4)  # Hammerbahn, blank
            if s == -2 or s == last:
                return C('light')
            if s <= 2:
                return C('coral', 2 if end else 3)  # lackierter Nacken
            if s == 3:
                return C('grey', 4 if end else 5)
            return C('grey', 5) if end else C('steel')
        loft_head(mb, secs, 7, head_cell)
        name, length = 'axe_steel', 0.90
    obj = KK.build(mb, name)
    return obj, length


# ------------------------------------------------------------------ Motorsaege

PITCH = 0.03          # Gliedteilung
NOSE_LINKS = 4
RC = NOSE_LINKS * PITCH / math.pi   # Radius der Kettenmittellinie am Umlenkstern
YN = 0.78             # Umlenkstern (Schwertspitze) Y
ZC = -0.115           # Schwertmitte Z
N_RUN = 17            # Glieder je Trum
CUT_FRAMES = 6
IDLE_FRAMES = 12


def chain_link(mb, pos, tan, nor):
    """Ein Kettenglied: Seitenlasche (Quader ohne Boden) + Schneidzahn (Keil)."""
    M = Matrix((Vector((1, 0, 0)), tan, nor)).transposed().to_4x4()
    M.translation = pos
    # Profilpunkte (Laufrichtung, aussen); letzte Kante = Boden (wird weggelassen)
    prism(mb, M, [(0.011, -0.006), (0.011, 0.004), (-0.011, 0.004), (-0.011, -0.006)], 0.017,
          lambda n, k: C('grey', 3) if k == 1 else C('grey', 1), skip_bottom=True)
    prism(mb, M, [(0.004, 0.004), (0.004, 0.0095), (-0.002, 0.0095), (-0.008, 0.004)], 0.011,
          lambda n, k: C('steel') if k in (1, 2) else C('grey', 4), skip_bottom=True)


def chain_path():
    """Liste (gruppe, pos, tangente(Laufrichtung), aussen-normale)."""
    out = []
    for k in range(N_RUN):
        out.append(('chain_in' if k == 0 else 'chain_top', Vector((0, YN - (k + 0.5) * PITCH, ZC + RC)), Vector((0, 1, 0)), Vector((0, 0, 1))))
    for j in range(NOSE_LINKS):
        th = math.pi / 2 - (j + 0.5) * math.pi / NOSE_LINKS
        n = Vector((0, math.cos(th), math.sin(th)))
        out.append(('chain_out' if j == NOSE_LINKS - 1 else 'chain_nose', Vector((0, YN, ZC)) + n * RC, Vector((0, math.sin(th), -math.cos(th))), n))
    for k in range(N_RUN):
        out.append(('chain_bottom', Vector((0, YN - (k + 0.5) * PITCH, ZC - RC)), Vector((0, -1, 0)),
                    Vector((0, 0, -1))))
    return out


def pivot_for(a, b, phi):
    """Drehpunkt (Y, Z) der Drehung um X mit Winkel phi, die Punkt a auf Punkt b abbildet."""
    c, s = math.cos(phi), math.sin(phi)
    ra = (a[0] * c - a[1] * s, a[0] * s + a[1] * c)
    rhs = (b[0] - ra[0], b[1] - ra[1])
    m = ((1 - c, s), (-s, 1 - c))           # I - R
    det = m[0][0] * m[1][1] - m[0][1] * m[1][0]
    return ((rhs[0] * m[1][1] - m[0][1] * rhs[1]) / det, (m[0][0] * rhs[1] - m[1][0] * rhs[0]) / det)


def junction_pivots():
    """Uebergangsglieder Obertrum->Stern und Stern->Untertrum: eine starre Drehung um -pi/(2*NOSE_LINKS)
    bildet Startpose exakt auf die Pose des Nachbarglieds ab (Position und Ausrichtung)."""
    phi = -math.pi / (2 * NOSE_LINKS)
    th0 = math.pi / 2 - 0.5 * math.pi / NOSE_LINKS
    th1 = math.pi / 2 - (NOSE_LINKS - 0.5) * math.pi / NOSE_LINKS
    a_in, b_in = (YN - 0.5 * PITCH, ZC + RC), (YN + RC * math.cos(th0), ZC + RC * math.sin(th0))
    a_out, b_out = (YN + RC * math.cos(th1), ZC + RC * math.sin(th1)), (YN - 0.5 * PITCH, ZC - RC)
    return phi, pivot_for(a_in, b_in, phi), pivot_for(a_out, b_out, phi)


def build_chain():
    mb = K.MB()
    groups = {}
    for g, pos, tan, nor in chain_path():
        v0 = len(mb.v)
        chain_link(mb, pos, tan, nor)
        groups.setdefault(g, []).extend(range(v0, len(mb.v)))
    obj = KK.build(mb, 'chain')
    for g, ids in groups.items():
        vg = obj.vertex_groups.new(name=g)
        vg.add(ids, 1.0, 'REPLACE')
    return obj


def build_saw_body():
    mb = K.MB()
    # Gehaeuse (orange) + Creme-Haube
    KK.box(mb, (0, 0.18, -0.115), (0.13, 0.30, 0.15), 'ochre', bevel=0.35)
    KK.box(mb, (0, 0.165, -0.035), (0.112, 0.235, 0.05), 'cream', bevel=0.5)
    KK.box(mb, (0, 0.205, -0.004), (0.07, 0.10, 0.02), 'cream', base=4, bevel=0.5)       # Luftfilter-Buckel
    KK.box(mb, (0, 0.18, -0.188), (0.122, 0.285, 0.022), 'navy', base=2, bevel=0.4)      # Bodenwanne
    # Seitlicher Streifen (coral) und Kupplungsdeckel rechts
    for s in (-1, 1):
        KK.box(mb, (s * 0.064, 0.255, -0.095), (0.008, 0.11, 0.022), 'coral', bevel=0.0)
    KK.box(mb, (0.072, 0.275, -0.125), (0.026, 0.11, 0.095), 'navy', base=3, bevel=0.45)
    for k in range(3):
        KK.box(mb, (0.086, 0.245 + k * 0.025, -0.125), (0.006, 0.012, 0.06), 'navy', base=1, bevel=0.0)
    # Starter links: runde Creme-Kappe mit Rippen, Zuggriff (coral) und kurzem Seil
    cyl_c = Vector((-0.066, 0.13, -0.11))
    KK.cyl(mb, cyl_c, cyl_c + Vector((-0.022, 0, 0)), 0.058, 10, 'cream', base=3, cap_name='cream')
    for a in range(30, 360, 120):
        r = math.radians(a)
        p = cyl_c + Vector((-0.024, math.cos(r) * 0.032, math.sin(r) * 0.032))
        KK.box(mb, p, (0.006, 0.012, 0.012), 'ochre', base=2, bevel=0.0)
    KK.cyl(mb, cyl_c + Vector((-0.02, 0, 0)), cyl_c + Vector((-0.03, 0, 0)), 0.016, 8, 'navy', base=2)
    rope_a = cyl_c + Vector((-0.024, -0.035, 0.035))
    grip_c = Vector((-0.096, 0.07, -0.045))
    K.add_tube(mb, [rope_a, rope_a + Vector((-0.012, -0.015, 0.004)), grip_c + Vector((0.004, 0.006, -0.002))],
               [0.0035] * 3, 5, lambda k, i: C('cream', 5))
    Mg = K.frame_matrix(grip_c, (0, 1, 0.25), x_hint=(1, 0, 0))
    K.add_box_mat(mb, Mg, (0.018, 0.058, 0.02), KK.flat('coral'), bevel=0.5)
    # Tankdeckel (coral) und Oeldeckel (navy) oben
    KK.cyl(mb, (-0.035, 0.07, -0.012), (-0.035, 0.07, 0.004), 0.018, 8, 'coral', cap_name='coral')
    KK.cyl(mb, (0.035, 0.07, -0.012), (0.035, 0.07, 0.0), 0.014, 8, 'navy', base=2, cap_name='navy')
    # Hinterer Griff (Schlaufe in der YZ-Ebene), Griffpunkt im Ursprung, Gummimanschette
    loop = [(0, 0.115, -0.05), (0, 0.085, -0.008), (0, 0.045, 0.0), (0, -0.045, 0.0), (0, -0.088, -0.012),
            (0, -0.112, -0.055), (0, -0.112, -0.115), (0, -0.09, -0.16), (0, -0.04, -0.172), (0, 0.04, -0.172)]
    smooth_tube(mb, loop, 0.0175, 8, 'ochre', base=3)
    oval_tube(mb, [(0, -0.058, 0, 0.0205, 0.0205), (0, -0.052, 0, 0.0215, 0.0215), (0, 0.052, 0, 0.0215, 0.0215),
                   (0, 0.058, 0, 0.0205, 0.0205)], 10, lambda i, k: C('navy', 2 if i != 1 else 3))
    # Gashebel unter dem Griff, Sperre oben
    KK.box(mb, (0, 0.03, -0.026), (0.012, 0.035, 0.018), 'coral', base=3, bevel=0.0)
    KK.box(mb, (0, -0.005, 0.022), (0.012, 0.03, 0.008), 'cream', base=4, bevel=0.0)
    # Vorderer Buegelgriff (navy), von links ueber oben nach rechts
    fh = [(-0.068, 0.235, -0.13), (-0.075, 0.24, -0.06), (-0.07, 0.245, 0.0), (-0.042, 0.25, 0.04),
          (0.0, 0.252, 0.05), (0.042, 0.25, 0.04), (0.07, 0.245, 0.0), (0.075, 0.24, -0.06), (0.07, 0.235, -0.1)]
    smooth_tube(mb, fh, 0.0145, 8, 'navy', base=2)
    # Handschutz / Kettenbremse (coral), leicht nach vorn geneigt
    Mh = K.frame_matrix((0, 0.315, -0.01), (0, 0.25, 1.0), x_hint=(1, 0, 0))
    K.add_box_mat(mb, Mh, (0.13, 0.085, 0.012), KK.flat('coral'), bevel=0.45, offset=(0, 0.035, 0))
    for s in (-1, 1):
        KK.box(mb, (s * 0.06, 0.31, -0.04), (0.012, 0.03, 0.05), 'coral', base=2, bevel=0.0)
    # Krallenanschlag vorn unten
    for z in (-0.17, -0.148):
        prism(mb, Matrix.Translation((0.03, 0.332, z)),
              [(0.0, -0.008), (0.018, 0.0), (0.0, 0.008)], 0.01, lambda n, k: C('grey', 2))
        prism(mb, Matrix.Translation((-0.03, 0.332, z)),
              [(0.0, -0.008), (0.018, 0.0), (0.0, 0.008)], 0.01, lambda n, k: C('grey', 2))
    # Auspuff vorn rechts oben
    KK.box(mb, (0.04, 0.338, -0.065), (0.04, 0.02, 0.03), 'grey', base=3, bevel=0.0)
    for k in range(2):
        KK.box(mb, (0.04, 0.349, -0.07 + k * 0.012), (0.03, 0.003, 0.004), 'navy', base=1, bevel=0.0)
    # Schwert: flache Platte mit runder Nase
    hb = RC - 0.002
    pts = [(0.25, ZC + hb)]
    for i in range(9):
        a = math.pi / 2 - math.pi * i / 8
        pts.append((YN + hb * math.cos(a), ZC + hb * math.sin(a)))
    pts.append((0.25, ZC - hb))
    prism(mb, Matrix(), pts, 0.011, lambda n, k: C('grey', 3) if k == 'side' else C('grey', 4))
    for s in (-1, 1):  # Zierstreifen und Stern-Niete
        KK.box(mb, (s * 0.0057, 0.55, ZC), (0.0015, 0.36, 0.016), 'ochre', base=3, bevel=0.0)
        KK.cyl(mb, (s * 0.0055, YN, ZC), (s * 0.0072, YN, ZC), 0.012, 6, 'grey', base=5, cap_name='steel')
    return mb


def build_chainsaw():
    KK.clear_scene()
    bones = [('body', (0, 0, 0), (0, 0.1, 0), None),
             ('chain_top', (0, YN, ZC + RC), (0, YN + 0.05, ZC + RC), 'body'),
             ('chain_nose', (0, YN, ZC), (0, YN + 0.05, ZC), 'body'),
             ('chain_bottom', (0, YN, ZC - RC), (0, YN + 0.05, ZC - RC), 'body')]
    phi, p_in, p_out = junction_pivots()
    bones += [('chain_in', (0, *p_in), (0, p_in[0] + 0.05, p_in[1]), 'body'),
              ('chain_out', (0, *p_out), (0, p_out[0] + 0.05, p_out[1]), 'body')]
    arm = KK.make_armature('chainsaw', bones)
    body = KK.build(build_saw_body(), 'chainsaw_body')
    KK.attach(body, arm, 'body')
    chain = build_chain()
    chain.parent = arm
    mod = chain.modifiers.new('Armature', 'ARMATURE')
    mod.object = arm
    for bn in ('body',):
        arm.data.bones[bn].use_deform = False
    parts = [body, chain]
    rng = random.Random(11)

    def jitter(n, amp_l, amp_r):
        seq = [(tuple(rng.uniform(-1, 1) * amp_l for _ in range(3)), tuple(rng.uniform(-1, 1) * a for a in amp_r))
               for _ in range(n)]
        return seq + [seq[0]]

    acts = []
    # Idle: leichte Vibration (12 Frames, nahtlos), Kette steht
    jit = jitter(IDLE_FRAMES, 0.0007, (0.004, 0.002, 0.003))
    keys = []
    for f in range(IDLE_FRAMES + 1):
        lo, ro = jit[f]
        keys.append((f, {'body': {'loc': lo, 'rot': ro}}))
    acts.append(KK.make_action(arm, 'Idle', keys, linear=True))
    # Cut: Kette laeuft genau eine Teilung pro Loop, staerkere Vibration
    jit = jitter(CUT_FRAMES, 0.0022, (0.011, 0.005, 0.008))
    keys = []
    for f in range(CUT_FRAMES + 1):
        t = f / CUT_FRAMES
        lo, ro = jit[f]
        keys.append((f, {'body': {'loc': lo, 'rot': ro},
                         'chain_top': {'loc': (0, PITCH * t, 0)},
                         'chain_bottom': {'loc': (0, -PITCH * t, 0)},
                         'chain_nose': {'rot': (-math.pi / NOSE_LINKS * t, 0, 0)},
                         'chain_in': {'rot': (phi * t, 0, 0)},
                         'chain_out': {'rot': (phi * t, 0, 0)}}))
    acts.append(KK.make_action(arm, 'Cut', keys, linear=True))
    KK.stash_actions(arm, acts)
    return arm, parts


# ------------------------------------------------------------------ Tablet

TAB_W, TAB_H, TAB_D = 0.30, 0.205, 0.024
TAB_CX = -0.185        # Tabletmitte X (Griffbuegel rechts im Ursprung)
BTN = Vector((-0.072, -TAB_D / 2, -0.045))


def build_tablet_body():
    mb = K.MB()
    cx, hw, hh, hd = TAB_CX, TAB_W / 2, TAB_H / 2, TAB_D / 2
    KK.box(mb, (cx, 0.002, 0), (TAB_W - 0.01, TAB_D - 0.004, TAB_H - 0.01), 'ochre', bevel=0.5)   # Gehaeuse
    KK.box(mb, (cx, -hd + 0.002, 0), (TAB_W - 0.03, 0.006, TAB_H - 0.03), 'navy', base=2, bevel=0.0)  # Front
    # Gummi-Eckpuffer
    for sx in (-1, 1):
        for sz in (-1, 1):
            KK.box(mb, (cx + sx * (hw - 0.018), 0.001, sz * (hh - 0.018)), (0.046, TAB_D + 0.008, 0.046), 'tire',
                   bevel=0.45)
    # Bildschirm (emissiv) mit flachen UI-Bloecken (keine Schrift)
    sy = -hd - 0.0012
    x0, x1, z0, z1 = cx - hw + 0.03, -0.11, -hh + 0.03, hh - 0.03

    def quad(xa, xb, za, zb, y, cell):
        a, b, c, d = (mb.vert((xa, y, za)), mb.vert((xb, y, za)), mb.vert((xb, y, zb)), mb.vert((xa, y, zb)))
        mb.face([a, b, c, d], cell, False, inside=(0, 1, 0))
    quad(x0, x1, z0, z1, sy, C('navy', 1, emit=True))
    uy = sy - 0.0008
    quad(x0 + 0.008, x1 - 0.008, z1 - 0.026, z1 - 0.008, uy, C('coral', 4, emit=True))     # Kopfleiste
    quad(x0 + 0.008, x0 + 0.03, z1 - 0.022, z1 - 0.012, uy - 0.0004, C('cream', 6, emit=True))
    bars = [0.035, 0.06, 0.05, 0.085, 0.10]
    for i, h in enumerate(bars):  # Balkendiagramm
        xa = x0 + 0.012 + i * 0.022
        quad(xa, xa + 0.015, z0 + 0.03, z0 + 0.03 + h, uy, C('turq', 4, emit=True))
    quad(x0 + 0.125, x1 - 0.012, z0 + 0.03, z0 + 0.04, uy, C('navy', 3, emit=True))          # Fortschritt
    quad(x0 + 0.125, x0 + 0.125 + 0.05, z0 + 0.03, z0 + 0.04, uy - 0.0004, C('ochre', 4, emit=True))
    for i in range(3):  # Kacheln
        za = z0 + 0.06 + i * 0.03
        quad(x0 + 0.125, x1 - 0.012, za, za + 0.02, uy, C('green', emit=True) if i == 2 else C('navy', 4, emit=True))
    quad(x0 + 0.008, x1 - 0.008, z0 + 0.01, z0 + 0.018, uy, C('turq', 2, emit=True))         # Grundlinie
    # Knopf-Einfassung
    K.add_tube(mb, [BTN + Vector((0, 0.002, 0)), BTN + Vector((0, -0.005, 0))], [0.036, 0.034], 12,
               lambda k, i: C('tire'), cap_cell=None)
    ring = K.add_tube(mb, [BTN + Vector((0, -0.005, 0)), BTN + Vector((0, -0.0052, 0))], [0.034, 0.029], 12,
                      lambda k, i: C('tire'))
    del ring
    # Griffbuegel rechts (Gummi), Achse Z durch den Ursprung, mit zwei Haltern
    oval_grip = [(-0.075, 0.016), (-0.065, 0.0175), (0.065, 0.0175), (0.075, 0.016)]
    pts = [Vector((0, 0, z)) for z, _ in oval_grip]
    K.add_tube(mb, pts, [r for _, r in oval_grip], 10, lambda k, i: C('tire') if i == 1 else C('navy', 2),
               smooth=True, cap_cell=C('navy', 2), cap_start_cell=C('navy', 2))
    for sz in (-1, 1):
        KK.box(mb, (-0.022, 0.002, sz * 0.078), (0.05, 0.02, 0.024), 'ochre', base=2, bevel=0.0)
    # Rueckseite: Halteschlaufe und Typenfeld ohne Schrift
    KK.box(mb, (cx, hd + 0.003, 0), (0.15, 0.006, 0.09), 'ochre', base=2, bevel=0.0)
    return mb


def build_button():
    mb = K.MB()
    ax = Vector((0, -1, 0))
    rings = K.add_tube(mb, [BTN + ax * 0.002, BTN + ax * 0.011, BTN + ax * 0.0155],
                       [0.027, 0.027, 0.0225], 14, lambda k, i: C('green') if i == 0 else C('green'), smooth=True)
    K.add_disc(mb, rings[-1], BTN + ax * 0.0175, BTN, [(0.6, C('green'))], C('light'))
    return mb


def build_tablet():
    KK.clear_scene()
    arm = KK.make_armature('tablet', [('root', (0, 0, 0), (0, 0.1, 0), None),
                                      ('button_bone', tuple(BTN), tuple(BTN + Vector((0, 0.05, 0))), 'root')])
    body = KK.build(build_tablet_body(), 'tablet_body')
    KK.attach(body, arm, 'root')
    btn = KK.build(build_button(), 'button')
    KK.attach(btn, arm, 'button_bone')
    press = 0.008
    keys = [(0, {}), (3, {'button_bone': {'loc': (0, press, 0)}}), (7, {'button_bone': {'loc': (0, press, 0)}}),
            (12, {})]
    act = KK.make_action(arm, 'Press', keys)
    KK.stash_actions(arm, [act])
    return arm, [body, btn]


# ------------------------------------------------------------------ Vorschau: Hand und Szene

SKIN = (0.96, 0.62, 0.44)
SLEEVE = (0.12, 0.17, 0.30)
CUFF = (0.96, 0.62, 0.32)


def prev_obj(mb, name, rgb, M=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in mb.v], [], [f[0] for f in mb.f])
    for p in me.polygons:
        p.use_smooth = mb.f[p.index][2]
    ob = bpy.data.objects.new(name, me)
    me.materials.append(KK._plain_mat(name + '_mat', rgb))
    bpy.context.scene.collection.objects.link(ob)
    if M is not None:
        ob.matrix_world = M
    return ob


def build_hand(r, M, arm_dir):
    """Stilisierte rechte Faust um einen Griff entlang lokal Y (Radius r). Handruecken auf +Z, Unterarm +X.
    M: lokal -> Welt. arm_dir: Welt-Richtung des Unterarms (vom Handgelenk weg)."""
    rng = random.Random(1)
    mb = K.MB()
    for i, (y, s) in enumerate([(-0.033, 0.0095), (-0.011, 0.0108), (0.011, 0.011), (0.033, 0.0105)]):
        R = r + s * 0.95
        pts = arc_pts((0, 0, 0), R, math.radians(135), math.radians(135 + 260), 9, plane='XZ')
        pts = [Vector((p.x, y, p.z)) for p in pts]
        K.add_tube(mb, pts, [s] * len(pts), 8, lambda k, i: (0, 0), smooth=True, cap_cell=(0, 0),
                   cap_start_cell=(0, 0))
    # Handruecken / Ballen
    K.add_shape(mb, K.ico(2), (0.022, 0.0, r + 0.012), (0.042, 0.05, 0.02), rng, lambda n: (0, 0), smooth=True)
    K.add_shape(mb, K.ico(2), (0.035, -0.012, r * 0.2), (0.03, 0.045, 0.026), rng, lambda n: (0, 0), smooth=True)
    # Daumen: vom Ballen ueber den Zeigefinger
    th = [Vector((0.045, 0.035, r * 0.1)), Vector((0.03, 0.05, r + 0.006)), Vector((0.0, 0.05, r + 0.012)),
          Vector((-0.022, 0.044, r + 0.006))]
    K.add_tube(mb, th, [0.013, 0.012, 0.011, 0.0095], 8, lambda k, i: (0, 0), smooth=True, cap_cell=(0, 0),
               cap_start_cell=(0, 0))
    hand = prev_obj(mb, 'prev_hand', SKIN, M)
    wrist = M @ Vector((0.06, -0.004, r * 0.6))
    d = Vector(arm_dir).normalized()
    mb2 = K.MB()
    K.add_tube(mb2, [wrist - d * 0.02, wrist + d * 0.06], [0.03, 0.034], 12, lambda k, i: (0, 0), smooth=True)
    skin2 = prev_obj(mb2, 'prev_wrist', SKIN)
    mb3 = K.MB()
    K.add_tube(mb3, [wrist + d * 0.05, wrist + d * 0.09, wrist + d * 0.6], [0.042, 0.046, 0.06], 14,
               lambda k, i: (0, 0), smooth=True, cap_start_cell=(0, 0))
    sleeve = prev_obj(mb3, 'prev_sleeve', SLEEVE)
    mb4 = K.MB()
    K.add_tube(mb4, [wrist + d * 0.045, wrist + d * 0.075], [0.044, 0.046], 14, lambda k, i: (0, 0), smooth=True)
    cuff = prev_obj(mb4, 'prev_cuff', CUFF)
    return [hand, skin2, sleeve, cuff]


def build_backdrop():
    out = []
    mb = K.MB()
    s = 40
    a, b, c, d = (mb.vert((-s, -2, -1.6)), mb.vert((s, -2, -1.6)), mb.vert((s, s, -1.6)), mb.vert((-s, s, -1.6)))
    mb.face([a, b, c, d], (0, 0), False, inside=(0, 0, -5))
    out.append(prev_obj(mb, 'prev_ground', (0.55, 0.66, 0.42)))
    mb = K.MB()
    for (x, y, r) in ((-1.6, 5.0, 0.28), (1.9, 7.5, 0.34), (-4.2, 9.5, 0.4), (0.4, 12.0, 0.45)):
        K.add_tube(mb, [(x, y, -1.6), (x, y, 6)], [r * 1.15, r * 0.9], 10, lambda k, i: (0, 0), cap_cell=(0, 0))
    out.append(prev_obj(mb, 'prev_trunks', (0.48, 0.34, 0.22)))
    mb = K.MB()
    for (x, y, r) in ((-1.6, 5.0, 1.6), (1.9, 7.5, 2.0), (-4.2, 9.5, 2.2), (0.4, 12.0, 2.4)):
        K.add_shape(mb, K.ico(1), (x, y, 5.2), (r, r, r * 0.8), random.Random(int(x * 10)), lambda n: (0, 0),
                    jitter=0.12, smooth=False)
    out.append(prev_obj(mb, 'prev_crowns', (0.30, 0.55, 0.30)))
    return out


def fp_render(path, lens=24):
    import kahl_preview as P
    importlib.reload(P)
    cam = P.setup_scene(1280, 720)
    cam.data.type = 'PERSP'
    cam.data.lens = lens
    cam.data.sensor_fit = 'HORIZONTAL'
    cam.data.clip_start = 0.01
    cam.data.clip_end = 100
    cam.location = (0, 0, 0)
    cam.rotation_euler = (math.radians(90), 0, 0)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


def tool_matrix(grip, yaw, pitch, roll=0.0):
    return (Matrix.Translation(grip) @ Matrix.Rotation(yaw, 4, 'Z') @ Matrix.Rotation(pitch, 4, 'X')
            @ Matrix.Rotation(roll, 4, 'Y'))


# ------------------------------------------------------------------ Main

FP = {
    'axe_basic': dict(grip=(0.20, 0.38, -0.13), yaw=0.40, pitch=0.50, roll=-0.30, r=0.0175, hand=Matrix(),
                      arm=(0.45, -0.75, -0.5)),
    'axe_steel': dict(grip=(0.20, 0.38, -0.13), yaw=0.40, pitch=0.44, roll=-0.30, r=0.0205, hand=Matrix(),
                      arm=(0.45, -0.75, -0.5)),
    'chainsaw': dict(grip=(0.30, 0.52, -0.045), yaw=0.75, pitch=-0.10, roll=0.30, r=0.0215, hand=Matrix(),
                     arm=(0.5, -0.8, -0.35)),
    'tablet': dict(grip=(0.28, 0.44, -0.05), yaw=0.18, pitch=-0.35, roll=0.0, r=0.0175,
                   hand=Matrix.Rotation(math.radians(90), 4, 'X'),
                   arm=(0.55, -0.6, -0.55)),
}
PRODUCT = {'axe_basic': dict(elev=50, yaw=120), 'axe_steel': dict(elev=50, yaw=120),
           'chainsaw': dict(elev=28, yaw=125), 'tablet': dict(elev=18, yaw=30)}
BUDGET = {'axe_basic': 800, 'axe_steel': 900, 'chainsaw': 2000, 'tablet': 600}


def run(do_export=True, do_preview=True, only=None):
    out_dir = os.path.join(ROOT, 'assets', 'models', 'tools')
    tmp = os.path.join(ROOT, 'build', 'tmp_tools')
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(tmp, exist_ok=True)
    fp_shots, prod_shots, reps, glbs = [], [], {}, []
    for name in ('axe_basic', 'axe_steel', 'chainsaw', 'tablet'):
        if only and name not in only:
            continue
        if name.startswith('axe'):
            obj, _ = build_axe(name.split('_')[1])
            arm, parts, root = None, [obj], obj
        elif name == 'chainsaw':
            arm, parts = build_chainsaw()
            root = arm
        else:
            arm, parts = build_tablet()
            root = arm
        rep = KK.report(parts, BUDGET[name], arm)
        path = os.path.join(out_dir, name + '.glb')
        if do_export:
            KK.export([arm] + parts if arm else parts, path, animations=arm is not None)
            rep['glb'] = KK.verify_glb(path)
            glbs.append(path)
        reps[name] = rep
        print('REPORT', name, rep)
        if do_preview:
            if arm:
                KK.rest_pose(arm)
            # Produktansicht (3/4, ortho)
            c = [(rep['min_xyz'][i] + rep['max_xyz'][i]) / 2 for i in range(3)]
            w = max(rep['size_xyz']) * 1.45
            pv = PRODUCT[name]
            p = os.path.join(tmp, f'_prod_{name}.png')
            KK.render_view(c, w, (1280, 720), p, elev_deg=pv['elev'], yaw_deg=pv['yaw'])
            prod_shots.append(p)
            # Ego-Ansicht
            fp = FP[name]
            M = tool_matrix(Vector(fp['grip']), fp['yaw'], fp['pitch'], fp['roll'])
            if name == 'chainsaw':
                KK.set_pose_from_action(arm, bpy.data.actions['Cut'], 2)
            root.matrix_world = M
            bpy.context.view_layer.update()
            extra = build_hand(fp['r'], M @ fp['hand'], fp['arm']) + build_backdrop()
            p = os.path.join(tmp, f'_fp_{name}.png')
            fp_render(p)
            fp_shots.append(p)
            KK.remove(extra)
            root.matrix_world = Matrix()
    if do_preview and fp_shots:
        out = os.path.join(ROOT, 'docs', 'art', 'preview_tools.png' if not only else '_preview_tools_partial.png')
        KK.grid_images(fp_shots + prod_shots, out, 2, max_width=2048)
    if do_export and not only:
        lic = os.path.join(tmp, 'LICENSE.txt')
        with open(lic, 'w', encoding='utf-8') as fh:
            fh.write('KAHLSCHLAG first-person hand tools (axe_basic, axe_steel, chainsaw, tablet)\n\n'
                     'Own original work, generated procedurally with Blender from scripts/blender/tools_fp.py.\n'
                     'No third-party assets, textures or fonts are included.\n\n'
                     'License: CC0 1.0 Universal (Public Domain Dedication)\n'
                     'https://creativecommons.org/publicdomain/zero/1.0/\n'
                     'You may copy, modify and use these files for any purpose, without asking permission.\n')
        files = glbs + [lic]
        prev = os.path.join(ROOT, 'docs', 'art', 'preview_tools.png')
        if os.path.exists(prev):
            files.append(prev)
        KK.zip_dir(files, os.path.join(ROOT, 'build', 'asset_packs', 'tools.zip'))
    return reps


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    _only = [a for a in _args if a in ('axe_basic', 'axe_steel', 'chainsaw', 'tablet')]
    run('noexport' not in _args, 'nopreview' not in _args, _only or None)
    print('DONE')
