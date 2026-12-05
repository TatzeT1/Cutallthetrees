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


BUILDERS = [hand_saw_bench]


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
