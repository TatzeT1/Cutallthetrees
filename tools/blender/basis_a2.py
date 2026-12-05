"""CUT ALL THE TREES – Asset-Session A2: Hand-Stationen der Basis (PLAN_BASIS 2 und 6.10), nach den Referenzbloecken
docs/art/ref/<name>/sheet.png. Eigene Arbeit, CC0, prozedural.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/basis_a2.py -- [noexport] [only=hand_saw_bench,...]
Erzeugt assets/models/base/hand/<name>.glb und manifest.json (Dreiecke, Masse, Pivots, Marker).
Vergleichsbild je Modell:
    blender -b --factory-startup --python tools/blender/ref_compare.py -- assets/models/base/hand/<name>.glb <name> [yaw,..]

Konventionen: Meter, Blender Z-up (glTF Y-up), Front = +Y (Godot -Z), Ursprung am Boden-Mittelpunkt, gemeinsame
256er Bau-Palette (kahl_kit). Bewegliche Teile sind eigene Objekte (= glTF-Nodes) mit Ursprung an der Drehachse /
dem Hub-Punkt; Marker `input_point` (hier liegt der Stamm / das Eingangsgut) und `output_point` (hier erscheint das
Produkt) sind Empties. Keine Armatur, keine Animationen: Godot dreht/verschiebt die Nodes im Minigame selbst.

  hand_saw_bench   Saegebock. Nodes: body, log, planks, saw (Pivot Mitte Sageblatt; Hubachse = X, Hub +-0,35 m).
  hand_chipper     Haeckselkurbel. Nodes: body, crank (Pivot auf der Kurbelwelle, Drehachse = X), chips, bucket.
  hand_kiln        Erdmeiler. Nodes: body, flap (Luftklappe, Pivot am Scharnier, Drehachse = X), smoke, shovel.
  hand_workbench   Werkbank. Nodes: body, hammer (Pivot am Stielende), chair, nails.
  hand_stamp_desk  Stempeltisch. Nodes: body, stamp (Pivot am Stempelgriff, Hub = Z), in_stack, out_stack.
"""

import json
import math
import os
import random
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import werk_common as W  # noqa: E402

importlib.reload(W)
K, KK, C, box = W.K, W.KK, W.C, W.box
DIR = 'base/hand'
TAU = 2 * math.pi
BUDGET = (0, 2000)
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def bx(mb, c, s, name, base=3, rot=0.0):
    """Quader um c, gedreht um Z."""
    KK.box_m(mb, Matrix.Translation(Vector(c)) @ Matrix.Rotation(rot, 4, 'Z'), s, name, base, bevel=0)


def bm(mb, M, s, name, base=3, off=(0, 0, 0)):
    KK.box_m(mb, M, s, name, base, bevel=0, offset=off)


def ringlog(mb, a, b, r, sides=8, bark='bark', rings=True):
    """Stamm von a nach b: Rinde seitlich, Stirnseiten mit Jahresringen (abwechselnd zwei Holztoene)."""
    a, b = Vector(a), Vector(b)
    L = (b - a).length
    M = W.axis_M(a, b - a)
    e1, e2 = C('debarked_end'), C('wood_light', 3)
    prof = [(0, 0), (0.3 * r, 0), (0.55 * r, 0), (0.8 * r, 0), (0.93 * r, 0), (r, 0.03), (r, L - 0.03),
            (0.93 * r, L), (0.8 * r, L), (0.55 * r, L), (0.3 * r, L), (0, L)]
    cells = [e1, e2, e1, e2, C('bark_light'), C(bark), C('bark_light'), e2, e1, e2, e1]
    W.lathe(mb, M, prof, sides, cells, phase=math.pi / sides)


def scatter(mb, rng, n, cx, cy, rad, name, size=(0.035, 0.07), z=0.0, base=3, flat_h=0.012):
    """Streu aus kleinen Plaettchen (Sagespaene, Hackschnitzel)."""
    for _ in range(n):
        a, d = rng.uniform(0, TAU), rad * math.sqrt(rng.uniform(0, 1))
        s = rng.uniform(*size)
        bx(mb, (cx + math.cos(a) * d, cy + math.sin(a) * d, z + flat_h / 2), (s, s * rng.uniform(0.6, 1.3), flat_h),
           name, rng.choice((2, 3, 4)) if base is None else base, rot=rng.uniform(0, 3.1))


def shift(mb, v):
    """Verschiebt ein in lokalen Koordinaten gebautes Teil an seinen Pivot (build_model zieht den Pivot wieder ab)."""
    v = Vector(v)
    mb.v = [Vector(p) + v for p in mb.v]
    return mb


# ================================================================== Saegebock

def hand_saw_bench():
    HX, BZ = 0.80, 0.84               # halbe Bocklaenge, Oberkante Querbalken
    LOGR, LOGZ, LOGL = 0.21, BZ + 0.19, 1.25
    rng = random.Random(11)
    body = K.MB()
    # Querbalken oben (zwei Balken, dazwischen der Stamm) und Gestelle (A-Form in der YZ-Ebene) an beiden Enden
    for x in (-HX + 0.12, HX - 0.12):
        bx(body, (x, 0, BZ - 0.07), (0.2, 0.34, 0.14), 'wood_light', 3)
        for s in (-1, 1):
            W.beam(body, (x, s * 0.42, 0.05), (x, s * 0.1, BZ - 0.1), 0.15, 0.13, 'wood', 3)
        W.beam(body, (x, -0.28, 0.46), (x, 0.28, 0.46), 0.12, 0.06, 'wood_dark', 3)   # Quersprosse im Gestell
        for s in (-1, 1):                                                              # Fussschuhe
            bx(body, (x, s * 0.42, 0.03), (0.18, 0.17, 0.06), 'werk_navy', 3)
    W.beam(body, (-HX + 0.12, 0, 0.30), (HX - 0.12, 0, 0.30), 0.09, 0.28, 'wood', 3)  # untere Langstrebe (Brett)
    for x in (-HX + 0.12, HX - 0.12):                                                 # Bolzen
        for s in (-1, 1):
            bx(body, (x + (0.11 if x > 0 else -0.11), s * 0.12, BZ - 0.12), (0.03, 0.05, 0.05), 'werk_navy', 3)
    # Klemmen: gruene Backen oben, blaue Spindeln unter dem Balken
    for x in (-0.36, 0.36):
        bx(body, (x, 0, BZ + 0.15), (0.17, 0.30, 0.30), 'werk_green', 3)
        bx(body, (x, 0, BZ + 0.15 + 0.17), (0.17, 0.30, 0.04), 'werk_green_light', 3)
        W.cylinder(body, (x, 0, BZ - 0.32), (x, 0, BZ + 0.0), 0.035, 6, 'werk_navy', 3)
        W.cylinder(body, (x - 0.07, 0, BZ - 0.32), (x + 0.07, 0, BZ - 0.32), 0.022, 6, 'werk_navy', 3)
    # Sagespaene vorn auf dem Boden
    scatter(body, rng, 80, 0.0, 0.5, 0.5, 'chips', size=(0.03, 0.07), base=None)
    # Stamm (Achse Y) mit Jahresring-Stirnseite
    log = K.MB()
    ringlog(log, (0, -LOGL / 2, LOGZ), (0, LOGL / 2, LOGZ), LOGR, sides=9)
    # Brettstapel rechts (x = +1,05)
    planks = K.MB()
    for i in range(6):
        z = 0.035 + (i // 2) * 0.075
        bx(planks, (1.12 + (i % 2) * 0.17 - 0.04, 0.05, z), (0.16, 0.80, 0.07), 'wood_light', 3 + (i % 2))
    # Handsaege (Bogensaege): Pivot Mitte Sageblatt, Hub entlang X
    ZB = LOGZ + LOGR - 0.03
    saw = K.MB()
    # Blatt: Sagezahn-Profil in der XZ-Ebene, 0,012 dick (Y)
    n_t = 16
    poly = [(-0.64, -0.035, 0)]
    for i in range(n_t):
        x0 = -0.64 + 1.28 * i / n_t
        poly += [(x0, -0.035 - 0.0, 0), (x0 + 0.04, -0.062, 0)]
    poly += [(0.64, -0.035, 0), (0.64, 0.035, 0), (-0.64, 0.035, 0)]
    pts = [(p[0], -0.006, p[1]) for p in poly]
    W.prism(saw, pts, (0, 0.012, 0), 'steel', 3)
    # Bogen: Eckpunkte (x, z) relativ zum Blatt, links/rechts gespiegelt
    top = [(-0.68, 0.0), (-0.70, 0.12), (-0.60, 0.30), (-0.30, 0.37), (0.0, 0.40), (0.30, 0.37), (0.60, 0.30),
           (0.70, 0.12), (0.68, 0.0)]
    for p, q in zip(top, top[1:]):
        W.beam(saw, (p[0], 0, p[1]), (q[0], 0, q[1]), 0.045, 0.05, 'werk_orange', 3, x_hint=(0, 1, 0))
    for s in (-1, 1):
        # Griff am Blattende: blauer Zylinder schraeg zum Bogen, orange Kappe
        a, b2 = Vector((s * 0.69, 0, 0.0)), Vector((s * 0.70, 0, 0.14))
        W.cylinder(saw, a, b2, 0.05, 6, 'werk_navy', 3, cap_name='werk_navy')
        W.cylinder(saw, a - Z * 0.07, a, 0.04, 6, 'werk_orange', 3)
        bx(saw, (s * 0.64, 0, 0.0), (0.06, 0.03, 0.05), 'steel', 3)  # Blatthalter
    # Stamm- und Bretter-Positionen
    spec = {'name': 'hand_saw_bench', 'dir': DIR, 'budget': BUDGET, 'parts': [
        ('body', body, None), ('log', log, None), ('planks', planks, None), ('saw', shift(saw, (0, 0, ZB)), (0, 0, ZB))],
        'empties': [('input_point', (0, 0, LOGZ + LOGR)), ('output_point', (1.2, 0.0, 0.3))],
        'view': {'yaw': 145, 'width': 3.0}}
    return spec


# ================================================================== Haeckselkurbel

def pail(mb, cx, cy, r0=0.15, r1=0.21, h=0.30, name='blech'):
    """Eimer mit offener Oberseite, Boden und Buegel."""
    M = Matrix.Translation((cx, cy, 0.0))
    W.lathe(mb, M, [(0, 0), (r0, 0), (r1, h), (r1 - 0.02, h), (r0 - 0.02, 0.04), (0, 0.04)], 10,
            [C('blech_dark'), C(name, 3), C(name, 5), C('blech_dark'), C('blech_dark', 2)], phase=0.0)
    pts = [(cx + r1 * math.cos(a), cy, h + 0.02 + r1 * math.sin(a) * 0.8) for a in
           (0, 0.5, 1.0, 1.57, 2.14, 2.64, 3.14)]
    W.pipe(mb, pts, 0.012, 'wood', 3, sides=4, cap=True)


def hand_chipper():
    rng = random.Random(7)
    s2 = math.sqrt(2)
    body = K.MB()
    TZ = 0.56                                   # Oberkante Gestell
    for sx in (-1, 1):
        for sy in (-1, 1):
            W.beam(body, (sx * 0.42, sy * 0.38, 0.07), (sx * 0.27, sy * 0.22, TZ), 0.09, 0.09, 'wood', 3)
            bx(body, (sx * 0.425, sy * 0.385, 0.035), (0.14, 0.14, 0.07), 'werk_navy', 3)
    for sy in (-1, 1):
        W.beam(body, (-0.35, sy * 0.3, 0.3), (0.35, sy * 0.3, 0.3), 0.06, 0.06, 'wood_light', 3)
    for sx in (-1, 1):
        W.beam(body, (sx * 0.35, -0.3, 0.3), (sx * 0.35, 0.3, 0.3), 0.06, 0.06, 'wood_light', 3)
        W.beam(body, (sx * 0.4, -0.34, 0.08), (sx * 0.3, 0.1, 0.5), 0.05, 0.05, 'wood', 2)   # Strebe
    # Gehaeuse (orange) mit Nieten und Klappe vorn
    bx(body, (0, 0, TZ + 0.25), (0.66, 0.58, 0.50), 'werk_orange', 3)
    bx(body, (0, 0, TZ + 0.0), (0.70, 0.62, 0.04), 'werk_navy', 3)
    for sx in (-1, 1):
        for sz in (0.08, 0.40):
            bx(body, (sx * 0.32, -0.3, TZ + sz), (0.04, 0.03, 0.04), 'werk_navy', 4)
            bx(body, (sx * 0.32, 0.3, TZ + sz), (0.04, 0.03, 0.04), 'werk_navy', 4)
    bx(body, (0, -0.3, TZ + 0.25), (0.40, 0.02, 0.34), 'werk_orange', 4)               # Wartungsplatte hinten
    # Trichter: vierseitiger Kegelstumpf, innen cremefarben
    W.lathe(body, Matrix.Translation((0, 0, 0)),
            [(0.34 * s2, TZ + 0.5), (0.42 * s2, TZ + 0.82), (0.38 * s2, TZ + 0.82), (0.16 * s2, TZ + 0.52)], 4,
            [C('werk_navy', 3), C('cream', 5), C('cream', 3)], phase=math.pi / 4)
    bx(body, (0, 0, TZ + 0.49), (0.22, 0.22, 0.02), 'werk_navy', 1)                     # Schlund
    # Rutsche vorn schraeg nach unten + Seitenwangen
    cz0, cz1, y0, y1 = TZ + 0.1, 0.46, 0.28, 0.66
    ang = math.atan2(cz0 - cz1, y1 - y0)
    Mc = Matrix.Translation(((0), (y0 + y1) / 2, (cz0 + cz1) / 2)) @ Matrix.Rotation(-ang, 4, 'X')
    ln = math.hypot(y1 - y0, cz0 - cz1) + 0.06
    bm(body, Mc, (0.24, ln, 0.03), 'werk_orange', 3, off=(0, 0, -0.04))
    for sx in (-1, 1):
        bm(body, Mc, (0.03, ln, 0.14), 'werk_orange', 4, off=(sx * 0.115, 0, 0.0))
    # Eimer (eigener Node) und Hackschnitzel darin
    bucket = K.MB()
    pail(bucket, 0.0, 0.68)
    chips = K.MB()
    scatter(chips, rng, 26, 0.0, 0.68, 0.15, 'chips', size=(0.04, 0.075), z=0.24, base=None, flat_h=0.05)
    scatter(chips, rng, 6, 0.0, 0.5, 0.06, 'chips', size=(0.04, 0.07), z=0.45, base=None, flat_h=0.05)
    # Kurbel: Schwungrad (Ring + Speichen), Welle, Arm, Holzgriff; Pivot auf der Welle (Achse X)
    PZ = TZ + 0.28
    PX = 0.33
    crank = K.MB()
    Mw = W.axis_M((PX + 0.04, 0, 0), X)       # lokales Z = X; Pivot-Lokalkoordinaten (y,z) = (0,0)
    W.lathe(crank, Mw, [(0.22, -0.035), (0.31, -0.035), (0.31, 0.035), (0.22, 0.035), (0.22, -0.035)], 12,
            [C('werk_navy', 3)] * 4)
    W.cylinder(crank, (PX + 0.04, 0, -0.0), (PX + 0.1, 0, 0), 0.09, 6, 'werk_navy', 4)
    for k in range(4):
        a = k * TAU / 4 + math.pi / 4
        W.beam(crank, (PX + 0.04, 0, 0), (PX + 0.04, math.cos(a) * 0.24, math.sin(a) * 0.24), 0.05, 0.035,
               'werk_navy', 4, x_hint=(0, 0, 1))
    W.cylinder(crank, (PX - 0.1, 0, 0), (PX + 0.2, 0, 0), 0.035, 6, 'steel', 3)
    arm = Vector((0, -0.24, -0.1))
    W.beam(crank, (PX + 0.14, 0, 0), (PX + 0.14, arm.y, arm.z), 0.05, 0.03, 'steel', 3, x_hint=(1, 0, 0))
    W.cylinder(crank, (PX + 0.14, arm.y, arm.z), (PX + 0.46, arm.y, arm.z), 0.035, 6, 'wood', 3, r2=0.045,
               cap_name='wood_dark')
    # Kurbel wurde auf Wellenhoehe 0 gebaut -> auf Weltlage heben
    shift(crank, (0, 0, PZ))
    return {'name': 'hand_chipper', 'dir': DIR, 'budget': BUDGET, 'parts': [
        ('body', body, None), ('crank', crank, (PX, 0, PZ)), ('bucket', bucket, None), ('chips', chips, None)],
        'empties': [('input_point', (0, 0, TZ + 0.85)), ('output_point', (0, 0.68, 0.34))],
        'view': {'yaw': 145, 'width': 2.6}}


# ================================================================== Erdmeiler

def hand_kiln():
    rng = random.Random(5)
    body = K.MB()
    R0, H = 1.0, 1.22
    prof = [(R0, 0.0), (R0 * 0.99, 0.16 * H), (R0 * 0.92, 0.34 * H), (R0 * 0.77, 0.52 * H), (R0 * 0.56, 0.70 * H),
            (R0 * 0.32, 0.86 * H), (0.14, H), (0.0, H)]
    cells = [C('soil'), C('soil_dark', 5), C('soil'), C('werk_green_light'), C('werk_green'), C('werk_green_light'),
             C('werk_green')]

    def dome_r(z):
        for (r0, z0), (r1, z1) in zip(prof, prof[1:]):
            if z0 <= z <= z1:
                return r0 + (r1 - r0) * (z - z0) / max(1e-6, z1 - z0)
        return 0.0
    W.lathe(body, Matrix.Translation((0, 0, 0)), prof, 12, cells, phase=0.2)
    # Rauchabzug oben: dunkle Haube
    W.cylinder(body, (0, 0, H - 0.04), (0, 0, H + 0.12), 0.11, 6, 'werk_navy', 3)
    W.cylinder(body, (0, 0, H + 0.12), (0, 0, H + 0.2), 0.17, 6, 'werk_navy', 2, r2=0.13)
    # Stammreihe an der Vorderseite (aufgeschichtet, ragen aus der Kuppel)
    zt = 0.58 * H
    for i in range(7):
        x = -0.6 + i * 0.2
        lo = Vector((x, math.sqrt(max(0.02, (R0 + 0.07) ** 2 - x * x)), 0.05))
        xt = x * 0.75
        hi = Vector((xt, math.sqrt(max(0.02, (dome_r(zt) + 0.07) ** 2 - xt * xt)), zt))
        W.cylinder(body, lo, hi, 0.095, 6, 'wood' if i % 2 else 'wood_dark', 3, cap_name='debarked_end')
    # Luftklappen-Rahmen
    for sx in (-1, 1):
        bx(body, (sx * 0.3, R0 + 0.1, 0.2), (0.06, 0.1, 0.4), 'werk_navy', 3)
    bx(body, (0, R0 + 0.1, 0.42), (0.66, 0.1, 0.06), 'werk_navy', 3)
    bx(body, (0, R0 + 0.1, 0.03), (0.66, 0.1, 0.06), 'werk_navy', 3)
    # Steine und Grasbueschel
    for _ in range(9):
        a = rng.uniform(0, TAU)
        rr, zz = rng.uniform(0.35, 1.0), 0
        z = H * (1 - (rr / R0) ** 2) ** 0.5 * 0.9 if rr < R0 else 0.0
        bx(body, (math.cos(a) * rr, math.sin(a) * rr, max(0.02, z * 0.75)),
           (0.12, 0.12, 0.09), 'concrete', rng.choice((2, 3, 4)), rot=rng.uniform(0, 3))
    for _ in range(16):
        a = rng.uniform(0, TAU)
        rr = rng.uniform(0.9, 1.3)
        W.lathe(body, Matrix.Translation((math.cos(a) * rr, math.sin(a) * rr, 0)), [(0.05, 0), (0.0, 0.13)], 4,
                [C('werk_green_light', 3)], phase=0.3)
    # Klappe (Pivot am unteren Scharnier) mit Hebel
    PV = Vector((0, R0 + 0.18, 0.07))
    flap = K.MB()
    bx(flap, (0, 0.0, 0.17), (0.5, 0.04, 0.34), 'werk_navy', 4)
    for sx in (-1, 1):
        for sz in (0.07, 0.28):
            bx(flap, (sx * 0.2, 0.025, sz), (0.04, 0.02, 0.04), 'steel', 4)
    W.cylinder(flap, (0, 0.02, 0.18), (0.0, 0.38, 0.1), 0.03, 6, 'werk_orange', 3)
    shift(flap, PV)
    # Rauch (drei cremefarbene Klumpen)
    smoke = K.MB()
    for i, (dx, dz, sz) in enumerate(((0.0, 0.0, 0.14), (0.04, 0.17, 0.12), (-0.03, 0.33, 0.1))):
        bm(smoke, Matrix.Translation((dx, 0, H + 0.3 + dz)) @ Matrix.Rotation(0.5 + i, 4, 'Z') @
           Matrix.Rotation(0.4, 4, 'X'), (sz * 1.4, sz * 1.4, sz * 1.4), 'cream', 5)
    # Schaufel
    shovel = K.MB()
    a = Vector((0.9, 0.72, 0.0))
    b = Vector((0.66, 0.5, 0.85))
    d = (b - a).normalized()
    W.beam(shovel, a + d * 0.2, b, 0.04, 0.04, 'werk_orange', 3)
    W.beam(shovel, b - Vector((0, 0, 0.0)) - Vector((0.07, -0.05, 0)), b + Vector((0.07, -0.05, 0)), 0.04, 0.04,
           'werk_navy', 3, x_hint=(0, 0, 1))
    Mb = K.frame_matrix(a + d * 0.12, d, x_hint=(0.6, -0.8, 0))
    bm(shovel, Mb, (0.2, 0.26, 0.025), 'werk_navy', 3, off=(0, -0.0, 0))
    return {'name': 'hand_kiln', 'dir': DIR, 'budget': BUDGET, 'parts': [
        ('body', body, None), ('flap', flap, tuple(PV)), ('smoke', smoke, None), ('shovel', shovel, None)],
        'empties': [('input_point', (0, 0, H + 0.1)), ('output_point', (0, R0 + 0.6, 0.1))],
        'view': {'yaw': 145, 'width': 3.0}}


# ================================================================== Werkbank

def chair(mb, cx, cy, z0, yaw, name='wood_light'):
    """Halbfertiger Stuhl aus hellem Holz (Front lokal +Y)."""
    M = Matrix.Translation((cx, cy, z0)) @ Matrix.Rotation(yaw, 4, 'Z')
    for sx in (-1, 1):
        for sy in (-1, 1):
            bm(mb, M, (0.045, 0.045, 0.36), name, 3, off=(sx * 0.15, sy * 0.15, 0.18))
        bm(mb, M, (0.04, 0.34, 0.04), name, 4, off=(sx * 0.15, 0, 0.3))                 # Seitenrahmen
        bm(mb, M, (0.045, 0.045, 0.40), name, 3, off=(sx * 0.15, -0.15, 0.56))           # Rueckenpfosten
    bm(mb, M, (0.34, 0.04, 0.04), name, 4, off=(0, 0.15, 0.3))
    bm(mb, M, (0.34, 0.04, 0.04), name, 4, off=(0, -0.15, 0.3))
    bm(mb, M, (0.34, 0.03, 0.07), name, 4, off=(0, -0.15, 0.80))
    bm(mb, M, (0.34, 0.03, 0.06), name, 4, off=(0, -0.15, 0.62))
    bm(mb, M, (0.36, 0.02, 0.03), name, 5, off=(0, 0.0, 0.17))


def hand_workbench():
    rng = random.Random(3)
    TZ = 0.88
    body = K.MB()
    # Gestell + Platte
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(body, (sx * 0.68, sy * 0.30, (TZ - 0.1) / 2), (0.15, 0.15, TZ - 0.1), 'wood', 3)
    bx(body, (0, 0, TZ - 0.06), (1.64, 0.82, 0.12), 'wood', 4)
    for i in range(3):                                          # Plankenfugen oben angedeutet
        bx(body, (0, -0.27 + i * 0.27, TZ + 0.002), (1.62, 0.012, 0.01), 'wood_dark', 3)
    for sx in (-1, 1):
        bx(body, (sx * 0.8, 0, TZ - 0.02), (0.06, 0.84, 0.06), 'wood_dark', 3)      # Stirnleisten
    for sy in (-1, 1):
        bx(body, (0, sy * 0.30, 0.24), (1.3, 0.07, 0.07), 'wood_dark', 3)           # untere Rahmen
        bx(body, (0, sy * 0.3, 0.74), (1.3, 0.07, 0.08), 'wood_dark', 3)
    for sx in (-1, 1):
        bx(body, (sx * 0.68, 0, 0.24), (0.07, 0.6, 0.07), 'wood_dark', 3)
    for k in range(5):                                          # Ablage unten
        bx(body, (0, -0.22 + k * 0.11, 0.285), (1.3, 0.1, 0.03), 'wood_light', 2 + k % 2)
    bx(body, (-0.38, 0.0, 0.40), (0.4, 0.3, 0.19), 'werk_green', 3)                  # Kiste
    bx(body, (-0.38, 0.0, 0.50), (0.42, 0.32, 0.02), 'werk_green_dark', 3)
    for i in range(4):
        bx(body, (0.30, -0.05 + 0.0, 0.32 + i * 0.045), (0.50 - 0.02 * (i % 2), 0.22, 0.04), 'wood_light', 3 + i % 2)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(body, (sx * 0.68, sy * 0.378, 0.65), (0.03, 0.02, 0.03), 'werk_navy', 3)   # Bolzen
    # Rueckwand mit Werkzeugleiste (hinten, -Y)
    BY = -0.37
    bx(body, (0, BY, TZ + 0.26), (1.64, 0.07, 0.52), 'wood_dark', 3)
    for sx in (-1, 1):
        bx(body, (sx * 0.78, BY, TZ + 0.33), (0.08, 0.09, 0.66), 'wood', 3)
    bx(body, (0.25, BY + 0.06, TZ + 0.33), (1.0, 0.04, 0.04), 'wood_light', 3)       # Leiste
    for i, x in enumerate((0.0, 0.14, 0.28)):                                           # Stechbeitel
        W.cylinder(body, (x, BY + 0.07, TZ + 0.22), (x, BY + 0.07, TZ + 0.36), 0.022, 6, 'werk_orange', 3)
        bx(body, (x, BY + 0.07, TZ + 0.15), (0.03, 0.012, 0.13), 'steel', 4)
    sM = Matrix.Translation((0.55, BY + 0.06, TZ + 0.30))                              # Handsaege an der Wand
    bm(body, sM, (0.07, 0.015, 0.34), 'steel', 4, off=(0, 0, -0.02))
    bm(body, sM, (0.05, 0.025, 0.12), 'werk_navy', 3, off=(0, 0, 0.21))
    bx(body, (-0.62, BY + 0.07, TZ + 0.28), (0.07, 0.06, 0.2), 'werk_green', 3)       # Zwinge
    bx(body, (-0.62, BY + 0.07, TZ + 0.45), (0.07, 0.1, 0.04), 'werk_green', 3)
    # Schraubstock vorn links, Kurbel
    bx(body, (-0.84, 0.28, TZ - 0.08), (0.1, 0.22, 0.2), 'werk_navy', 3)
    bx(body, (-0.84, 0.28, TZ + 0.06), (0.12, 0.22, 0.08), 'werk_navy', 4)
    W.cylinder(body, (-0.98, 0.28, TZ - 0.1), (-0.78, 0.28, TZ - 0.1), 0.02, 6, 'steel', 3)
    W.cylinder(body, (-1.06, 0.28, TZ - 0.1), (-1.06, 0.28, TZ - 0.32), 0.022, 6, 'werk_orange', 3)
    # Leimtopf (Creme mit gruenem Streifen) + Pinsel
    GX, GY = 0.58, -0.17
    W.cylinder(body, (GX, GY, TZ), (GX, GY, TZ + 0.17), 0.09, 8, 'cream', 3)
    W.cylinder(body, (GX, GY, TZ + 0.06), (GX, GY, TZ + 0.1), 0.095, 8, 'werk_green', 3, cap=False)
    W.cylinder(body, (GX + 0.01, GY, TZ + 0.1), (GX + 0.07, GY + 0.01, TZ + 0.3), 0.012, 4, 'werk_orange', 3)
    # Nagelkiste
    bx(body, (0.17, -0.2, TZ + 0.05), (0.2, 0.15, 0.1), 'werk_green', 3, rot=0.25)
    for i in range(7):
        a = rng.uniform(0, 6.28)
        d = rng.uniform(0, 0.05)
        bx(body, (0.17 + math.cos(a) * d, -0.2 + math.sin(a) * d, TZ + 0.1 + 0.01), (0.012, 0.012, 0.06), 'steel', 3)
    # Hobel
    hM = Matrix.Translation((0.62, 0.2, TZ)) @ Matrix.Rotation(0.5, 4, 'Z')
    bm(body, hM, (0.1, 0.26, 0.06), 'wood', 3, off=(0, 0, 0.03))
    bm(body, hM, (0.09, 0.07, 0.07), 'werk_orange', 3, off=(0, -0.06, 0.09))
    bm(body, hM, (0.1, 0.06, 0.02), 'werk_navy', 3, off=(0, 0.06, 0.07))
    # Hobelspaene
    for _ in range(26):
        a, d = rng.uniform(0, 6.28), rng.uniform(0.0, 0.55)
        x, y = -0.1 + math.cos(a) * d * 1.3, 0.0 + math.sin(a) * d * 0.5
        bx(body, (x, y, TZ + 0.012), (0.035, 0.03, 0.02), 'chips', 3, rot=rng.uniform(0, 3))
    # Stuhl (eigener Node), Hammer (eigener Node, Pivot am Stielende), Naegel-Gruppe entfaellt
    ch = K.MB()
    chair(ch, -0.35, 0.05, TZ, 0.35)
    ham = K.MB()
    HP = Vector((0.02, 0.17, TZ + 0.02))
    HM = Matrix.Translation(HP) @ Matrix.Rotation(-0.9, 4, 'Z')
    W.cylinder(ham, HP, HM @ Vector((0, 0.3, 0)), 0.02, 6, 'werk_orange', 3)
    bm(ham, HM, (0.14, 0.05, 0.05), 'werk_navy', 3, off=(0, 0.3, 0.01))
    bm(ham, HM, (0.05, 0.05, 0.05), 'werk_navy', 4, off=(0.095, 0.3, 0.01))
    return {'name': 'hand_workbench', 'dir': DIR, 'budget': BUDGET, 'parts': [
        ('body', body, None), ('chair', ch, None), ('hammer', ham, tuple(HP))],
        'empties': [('input_point', (0.3, 0.05, TZ)), ('output_point', (-0.35, 0.05, TZ + 0.02))],
        'view': {'yaw': 145, 'width': 3.0}}


# ================================================================== Stempeltisch

def hand_stamp_desk():
    TZ = 0.75
    body = K.MB()
    bx(body, (0, 0, TZ - 0.03), (1.6, 0.8, 0.06), 'wood', 4)
    bx(body, (0, 0, TZ - 0.07), (1.64, 0.84, 0.02), 'wood_dark', 3)
    for sx in (-1, 1):                                                  # Schubladenschraenke
        bx(body, (sx * 0.62, 0, 0.33), (0.36, 0.7, 0.62), 'werk_green', 3)
        bx(body, (sx * 0.62, 0, 0.015), (0.38, 0.72, 0.03), 'wood_dark', 3)
        for z in (0.17, 0.48):
            bx(body, (sx * 0.62, 0.352, z), (0.30, 0.012, 0.25), 'werk_green', 4)
            bx(body, (sx * 0.62, 0.36, z + 0.03), (0.12, 0.02, 0.03), 'werk_navy', 3)
    bx(body, (0, -0.3, 0.38), (0.9, 0.04, 0.66), 'wood_dark', 3)       # Blende hinten
    # Stuhl davor (Blick nach -Y)
    CM = Matrix.Translation((0, 0.78, 0)) @ Matrix.Rotation(math.pi, 4, 'Z')
    for sx in (-1, 1):
        for sy in (-1, 1):
            bm(body, CM, (0.05, 0.05, 0.44), 'wood', 3, off=(sx * 0.2, sy * 0.2, 0.22))
        bm(body, CM, (0.05, 0.05, 0.4), 'wood', 3, off=(sx * 0.2, -0.2, 0.64))
    bm(body, CM, (0.46, 0.46, 0.06), 'werk_navy', 3, off=(0, 0, 0.47))
    bm(body, CM, (0.46, 0.05, 0.28), 'werk_green', 3, off=(0, -0.2, 0.78))
    # Lampe hinten rechts (Fuss, Arm, Schirm)
    LX, LY = 0.62, -0.2
    W.cylinder(body, (LX, LY, TZ), (LX, LY, TZ + 0.03), 0.07, 8, 'werk_navy', 3)
    W.beam(body, (LX, LY, TZ + 0.03), (LX - 0.05, LY, TZ + 0.34), 0.03, 0.03, 'werk_green', 3)
    W.beam(body, (LX - 0.05, LY, TZ + 0.34), (LX - 0.22, LY, TZ + 0.5), 0.03, 0.03, 'werk_green', 3)
    bx(body, (LX - 0.05, LY, TZ + 0.34), (0.05, 0.05, 0.05), 'werk_orange', 3)
    W.cylinder(body, (LX - 0.22, LY, TZ + 0.5), (LX - 0.34, LY, TZ + 0.4), 0.05, 6, 'werk_green', 3, r2=0.12,
               cap=False)
    W.cylinder(body, (LX - 0.26, LY, TZ + 0.46), (LX - 0.27, LY, TZ + 0.45), 0.05, 6, 'light', 3)
    # Kaffeetasse
    W.cylinder(body, (-0.02, 0.05, TZ), (-0.02, 0.05, TZ + 0.1), 0.05, 8, 'cream', 3, cap=False)
    W.cylinder(body, (-0.02, 0.05, TZ + 0.095), (-0.02, 0.05, TZ + 0.1), 0.045, 8, 'coffee', 3)
    bx(body, (0.045, 0.05, TZ + 0.055), (0.035, 0.015, 0.05), 'cream', 3)
    # Eingangs- und Ausgangsschale (gruen / orange) mit Rand
    for cx, nm, nm2 in ((0.2, 'werk_green', 'werk_green_light'), (0.45, 'werk_orange', 'orange_dark')):
        bx(body, (cx, 0.02, TZ + 0.015), (0.22, 0.30, 0.03), nm, 3)
        for sx in (-1, 1):
            bx(body, (cx + sx * 0.1, 0.02, TZ + 0.05), (0.02, 0.30, 0.07), nm, 4)
        bx(body, (cx, -0.13, TZ + 0.05), (0.22, 0.02, 0.07), nm, 4)
        bx(body, (cx, 0.17, TZ + 0.035), (0.22, 0.02, 0.04), nm, 4)
    bx(body, (0.2, 0.02, TZ + 0.05), (0.17, 0.24, 0.025), 'doc', 3)       # Papier in der Eingangsschale
    # Stempelkissen
    PXC, PYC = -0.27, 0.05
    bx(body, (PXC, PYC, TZ + 0.02), (0.22, 0.17, 0.04), 'werk_navy', 2)
    bx(body, (PXC, PYC, TZ + 0.042), (0.18, 0.13, 0.008), 'werk_navy', 5)
    # Papierstapel links (eigener Node, wird im Spiel kleiner) und Ausgangsstapel (waechst)
    pin = K.MB()
    for i in range(10):
        bx(pin, (-0.58, 0.02, TZ + 0.025 + i * 0.045), (0.24 - 0.004 * (i % 2), 0.32, 0.04), 'doc', 3 + i % 2)
    pout = K.MB()
    for i in range(3):
        bx(pout, (0.45, 0.02, TZ + 0.045 + i * 0.012), (0.17 - 0.004 * i, 0.24, 0.01), 'doc', 3 + i % 2)
    # Stempel: Griff, Schaft, Platte; Pivot = Auflageflaeche auf dem Kissen
    SP = Vector((PXC, PYC, TZ + 0.045))
    stamp = K.MB()
    bm(stamp, Matrix.Translation(SP), (0.13, 0.09, 0.03), 'wood', 3, off=(0, 0, 0.015))
    W.cylinder(stamp, SP + Vector((0, 0, 0.03)), SP + Vector((0, 0, 0.09)), 0.02, 6, 'wood_dark', 3)
    W.lathe(stamp, Matrix.Translation(SP + Vector((0, 0, 0.09))), [(0.03, 0), (0.05, 0.03), (0.04, 0.08),
                                                                     (0.0, 0.09)], 8,
            [C('wood_dark', 3), C('wood_dark', 4), C('wood_dark', 5)])
    return {'name': 'hand_stamp_desk', 'dir': DIR, 'budget': BUDGET, 'parts': [
        ('body', body, None), ('in_stack', pin, None), ('out_stack', pout, None), ('stamp', stamp, tuple(SP))],
        'empties': [('input_point', (-0.58, 0.02, TZ + 0.5)), ('output_point', (0.45, 0.02, TZ + 0.08))],
        'view': {'yaw': 145, 'width': 3.0}}


BUILDERS = [hand_saw_bench, hand_chipper, hand_kiln, hand_workbench, hand_stamp_desk]


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    only = [a[5:].split(',') for a in argv if a.startswith('only=')]
    only = only[0] if only else None
    do_export = 'noexport' not in argv
    reports = []
    for b in BUILDERS:
        if only and b.__name__ not in only:
            continue
        r = W.build_model(b(), do_export, False)
        r['name'] = b.__name__
        reports.append(r)
    if do_export and reports:
        W.write_manifest(DIR, reports, {'generated_by': 'tools/blender/basis_a2.py'})
    for r in reports:
        print('TRIS', r['name'], r['tris'], 'size', r['size_xyz'], 'min', r['min_xyz'])
    print('DONE')


main()
