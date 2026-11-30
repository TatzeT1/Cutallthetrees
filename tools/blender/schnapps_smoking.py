"""KAHLSCHLAG - Feierabend-Requisiten: Schnaps und Rauchwaren (CC0, eigene Arbeit), prozedural.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/schnapps_smoking.py -- [noexport] [nopreview]

Ausgabe:
    assets/models/tools/drinks/   hip_flask.glb, schnapps_bottle.glb, shot_glass.glb, shot_glass_full.glb
    assets/models/tools/smoking/  cigarette.glb, cigarette_pack.glb, lighter.glb, ashtray.glb, butt_pile.glb
    docs/art/preview_schnapps_smoking.png   (temporaer: build/tmp_schnapps_smoking/)

Konventionen: Meter, Blender Z-up (glTF/Godot Y-up), Front = +Y, EINE Palettentextur `build_palette`
(kahl_kit.use_big_palette). Handobjekte: Ursprung = Griffpunkt, +Z = entlang des Objekts nach oben,
+Y = vorne (vom Spieler weg). Weltobjekte: Ursprung unten mittig.

* hip_flask        Flachmann 9 x 2.8 x 13 cm (leicht gebogen). Ursprung = Koerpermitte (Griff, Pose
                   hold_glass). Bones root / hinge / cap. Actions: open (Deckel aufschrauben und am
                   Scharnier nach +X wegklappen, 16 Frames), drink (Deckel offen, Oberteil kippt 70 Grad
                   zum Spieler (-Y) und hebt sich, 29 Frames = 1.2 s). Empty `mouth` an der Tuelle (root).
* schnapps_bottle  0.7-l-Obstbrandflasche mit Korken, Etikett "KAHL NR. 1" / "OBSTBRAND" + Birne.
                   Ursprung unten mittig. Empty `mouth` an der Flaschenmuendung.
* shot_glass(_full) Schnapsglas 5 x 6 cm mit dickem Boden. Ursprung = Koerpermitte (Griff).
                   Empties `place_bottom` (Standflaeche) und `mouth` (Rand oben).
* cigarette        0.8 x 8.4 cm, Laengsachse +Y, Glut bei +Y (emissiv). Ursprung = Griffpunkt zwischen
                   Zeige- und Mittelfinger, 1/3 vom Filterende. Empty `smoke` an der Glut.
* cigarette_pack   Klappschachtel "FORST FILTER", 5.5 x 2.2 x 8.8 cm, Ursprung unten mittig.
                   Bones root / lid, Action open (Deckel klappt nach hinten, sichtbare Filter).
* lighter          Benzinfeuerzeug 3.8 x 1.3 x 5.7 cm, Ursprung = Gehaeusemitte (Griff).
                   Bones root / lid / wheel / flame_bone. Actions flick (Deckel auf, Rad dreht, Flamme
                   waechst, endet brennend) und close. Empty `flame` am Docht. Die Flamme ist in der
                   Ruhepose auf 1/25 verkleinert und im geschlossenen Deckel verborgen.
* ashtray          Blech-Aschenbecher Ø 12.4 cm mit drei Ablagekerben, Ursprung unten mittig,
                   Empty `place_ashtray` im Boden der Schale.
* butt_pile        Bodendeko: ~25 Kippen auf Asche, flach, Ursprung unten mittig.
"""

import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

_HERE = os.path.dirname(os.path.abspath(globals().get('__file__', 'tools/blender/schnapps_smoking.py')))
REPO = os.path.abspath(os.path.join(_HERE, '..', '..'))
sys.path.insert(0, os.path.join(REPO, 'scripts', 'blender'))
import importlib  # noqa: E402

import kahl_lowpoly as K  # noqa: E402
import kahl_kit as KK  # noqa: E402

importlib.reload(K)
importlib.reload(KK)
KK.use_big_palette()
C = KK.C

DRINKS = os.path.join(REPO, 'assets', 'models', 'tools', 'drinks')
SMOKING = os.path.join(REPO, 'assets', 'models', 'tools', 'smoking')
PREV_PATH = os.path.join(REPO, 'docs', 'art', 'preview_schnapps_smoking.png')
TMP = os.path.join(REPO, 'build', 'tmp_schnapps_smoking')
TAU = 2 * math.pi


# ------------------------------------------------------------------ Geometrie-Helfer

def lathe(mb, prof, sides, M=None, phase=0.0, cellfn=None, smooth=True, zfn=None, cap_start=None, cap_end=None):
    """Drehkoerper um die lokale Z-Achse. prof: [(r, z, cell)], cell gilt fuer das Band zum naechsten Punkt.
    Normalen: e_theta x Profilrichtung (Profil unten-innen -> aussen -> oben -> innen laufen lassen).
    r == 0 -> Faecher zur Achse. cap_start/cap_end: n-Eck-Deckel fuer offene Enden. M: lokale -> Welt."""
    M = M or Matrix()
    rings = []
    for i, (r, z, _) in enumerate(prof):
        if r < 1e-9:
            rings.append(mb.vert(M @ Vector((0, 0, z))))
            continue
        ring = []
        for k in range(sides):
            a = phase + TAU * k / sides
            zz = zfn(i, k, z) if zfn else z
            ring.append(mb.vert(M @ Vector((r * math.cos(a), r * math.sin(a), zz))))
        rings.append(ring)
    for i in range(len(prof) - 1):
        A, B = rings[i], rings[i + 1]
        for k in range(sides):
            k2 = (k + 1) % sides
            cell = cellfn(i, k, prof[i][2]) if cellfn else prof[i][2]
            if isinstance(A, int) and isinstance(B, int):
                continue
            if isinstance(A, int):
                mb.face([A, B[k2], B[k]], cell, smooth)
            elif isinstance(B, int):
                mb.face([A[k], A[k2], B], cell, smooth)
            else:
                mb.face([A[k], A[k2], B[k2], B[k]], cell, smooth)
    if cap_start is not None and not isinstance(rings[0], int):
        mb.face(list(reversed(rings[0])), cap_start, False)
    if cap_end is not None and not isinstance(rings[-1], int):
        mb.face(list(rings[-1]), cap_end, False)
    return rings


def loft(mb, rings, cellfn, smooth=True, cap_bottom=None, cap_top=None, center_bottom=None, center_top=None):
    """Ringe (gleich viele Punkte, gegen den Uhrzeigersinn von oben) von unten nach oben verbinden."""
    idx = [[mb.vert(p) for p in ring] for ring in rings]
    n = len(rings[0])
    for i in range(len(idx) - 1):
        for k in range(n):
            k2 = (k + 1) % n
            mb.face([idx[i][k], idx[i][k2], idx[i + 1][k2], idx[i + 1][k]], cellfn(i, k), smooth)
    if cap_bottom is not None:
        c = mb.vert(center_bottom)
        for k in range(n):
            mb.face([c, idx[0][(k + 1) % n], idx[0][k]], cap_bottom, False)
    if cap_top is not None:
        c = mb.vert(center_top)
        for k in range(n):
            mb.face([idx[-1][k], idx[-1][(k + 1) % n], c], cap_top, False)
    return idx


def poly(mb, pts, cell, normal_hint):
    """Flaches Polygon (konvex), Normale Richtung normal_hint."""
    idx = [mb.vert(p) for p in pts]
    c = sum((Vector(p) for p in pts), Vector()) / len(pts)
    mb.face(idx, cell, False, inside=c - Vector(normal_hint))


def flat_box(mb, center, size, fn, bevel=0.2, rot=0.0):
    K.add_box(mb, center, size, fn, rot=rot, bevel=bevel)


def by_normal(side, top=None, bottom=None, front=None, back=None, xside=None):
    """cell_fn(normal) mit getrennten Zellen je Richtung."""
    def fn(n):
        if top is not None and n.z > 0.6:
            return top
        if bottom is not None and n.z < -0.6:
            return bottom
        if front is not None and n.y > 0.7:
            return front
        if back is not None and n.y < -0.7:
            return back
        if xside is not None and abs(n.x) > 0.7:
            return xside
        return side
    return fn


def cyl_pt(cx, cy, R, ang_c, x, z):
    """Punkt auf einem senkrechten Zylinder (wie kahl_kit.add_text_cyl): x = Bogenlaenge nach rechts."""
    a = ang_c + x / R
    return Vector((cx + math.cos(a) * R, cy + math.sin(a) * R, z))


def cyl_fan(mb, cx, cy, R, ang_c, center_xz, outline_xz, cell):
    """Faecher-Polygon auf einem Zylindermantel (fuer Etiketten-Grafik)."""
    c = mb.vert(cyl_pt(cx, cy, R, ang_c, *center_xz))
    ring = [mb.vert(cyl_pt(cx, cy, R, ang_c, x, z)) for x, z in outline_xz]
    n = len(ring)
    for k in range(n):
        q = [c, ring[k], ring[(k + 1) % n]]
        zc = sum(mb.v[i].z for i in q) / 3
        mb.face(q, cell, False, inside=Vector((cx, cy, zc)))


def circle_xz(cx, cz, rx, rz, n, a0=0.0):
    return [(cx + rx * math.cos(a0 + TAU * k / n), cz + rz * math.sin(a0 + TAU * k / n)) for k in range(n)]


def tri_count(mb):
    return mb.tris


# ------------------------------------------------------------------ Schnaps

def build_flask():
    KK.clear_scene()
    A, B, BEND = 0.045, 0.0115, 0.005

    def ring(z, sx, sy, n=16):
        pts = []
        for k in range(n):
            t = TAU * k / n
            c, s = math.cos(t), math.sin(t)
            x = A * sx * math.copysign(abs(c) ** 0.55, c)
            y = B * sy * math.copysign(abs(s) ** 0.55, s)
            y += BEND * (x / A) ** 2
            pts.append(Vector((x, y, z)))
        return pts

    spec = [(-0.055, 0.92, 0.80), (-0.0515, 1.0, 1.0), (0.046, 1.0, 1.0), (0.051, 0.92, 0.86),
            (0.0548, 0.68, 0.72), (0.0572, 0.36, 0.55)]
    cells = [C('steel', 5), C('stainless'), C('chrome'), C('chrome'), C('chrome')]
    body = K.MB()
    loft(body, [ring(*s) for s in spec], lambda i, k: cells[i], smooth=True,
         cap_bottom=C('steel', 4), cap_top=C('chrome'), center_bottom=(0, 0.0015, -0.0556),
         center_top=(0, 0.0, 0.0578))
    # Hals mit Kragen und Oeffnung
    lathe(body, [(0.0104, 0.0555, C('steel', 5)), (0.0104, 0.0592, C('steel', 6)), (0.009, 0.0597, C('chrome')),
                 (0.009, 0.064, C('chrome')), (0.0062, 0.064, C('char'))] + [(0.0, 0.0632, C('char'))], 12)
    # Scharnierlasche am Kragen (fest)
    flat_box(body, (0.0135, 0, 0.0595), (0.0075, 0.0055, 0.006), KK.flat('steel', 5), bevel=0.2)
    # Gravurschild auf der Spielerseite (-Y)
    yb = -B * 1.0 - 0.0004
    Mp = Matrix.Translation((0, yb, -0.004)) @ Matrix.Rotation(math.pi, 4, 'Z')
    poly(body, [Mp @ Vector(v) for v in ((-0.017, 0, -0.008), (0.017, 0, -0.008), (0.017, 0, 0.012),
                                         (-0.017, 0, 0.012))], C('steel', 6), Mp.to_3x3() @ Vector((0, 1, 0)))
    KK.add_text_flat(body, 'KAHL', Mp @ Matrix.Translation((0, 0, 0.0005)), 0.009, C('steel', 1), offset=0.0004)
    # Scharnier (Knoechel + Lasche zum Deckel)
    HINGE = Vector((0.0165, 0.0, 0.0645))
    hinge = K.MB()
    KK.cyl(hinge, HINGE - Vector((0, 0.003, 0)), HINGE + Vector((0, 0.003, 0)), 0.0019, 8, 'steel', base=6)
    flat_box(hinge, (0.0139, 0, 0.0688), (0.0058, 0.0055, 0.0068), KK.flat('steel', 5), bevel=0.2)
    # Schraubdeckel mit Riffeln
    cap = K.MB()
    lathe(cap, [(0.0, 0.0642, C('steel', 3)), (0.0112, 0.0642, C('chrome')), (0.0116, 0.0742, C('chrome')),
                (0.0096, 0.0756, C('chrome')), (0.0, 0.0756, C('chrome'))], 12,
          cellfn=lambda i, k, c: (C('steel', 6) if (i == 1 and k % 2) else c), smooth=False)

    arm = KK.make_armature('hip_flask', [('root', (0, 0, 0), (0, 0.05, 0), None),
                                         ('hinge', tuple(HINGE), tuple(HINGE + Vector((0, 0.02, 0))), 'root'),
                                         ('cap', (0, 0, 0.0642), (0, 0, 0.0842), 'hinge')])
    ob = KK.build(body, 'hip_flask_body')
    oh = KK.build(hinge, 'hip_flask_hinge')
    oc = KK.build(cap, 'hip_flask_cap')
    KK.attach(ob, arm, 'root')
    KK.attach(oh, arm, 'hinge')
    KK.attach(oc, arm, 'cap')
    mouth = KK.empty('mouth', (0, 0, 0.064), arm, 'root', size=0.01)

    OPEN = {'hinge': {'rot': (0, math.radians(150), 0)},
            'cap': {'rot': (0, -math.radians(80), 0), 'loc': (0, 0.0022, 0)}}
    act_open = KK.make_action(arm, 'open', [
        (0, {}),
        (6, {'cap': {'rot': (0, -math.radians(80), 0), 'loc': (0, 0.0022, 0)}}),
        (8, {'cap': {'rot': (0, -math.radians(80), 0), 'loc': (0, 0.0022, 0)}}),
        (14, KK.merge(OPEN, {'hinge': {'rot': (0, math.radians(158), 0)}})),
        (16, OPEN)])
    tilt = {'root': {'rot': (math.radians(70), 0, 0), 'loc': (0, -0.03, 0.06)}}
    act_drink = KK.make_action(arm, 'drink', [
        (0, OPEN), (10, KK.merge(OPEN, tilt)), (20, KK.merge(OPEN, tilt)), (29, OPEN)])
    KK.stash_actions(arm, [act_open, act_drink])
    return arm, [ob, oh, oc], [mouth]


def build_bottle():
    KK.clear_scene()
    R = 0.036
    g, gi, lab, red = C('glass'), C('ice'), C('paper'), C('label_red')
    prof = [(0.0, 0.004, C('glass_dark')), (0.033, 0.0, g), (0.036, 0.004, g), (R, 0.040, red), (R, 0.0445, lab),
            (R, 0.1215, red), (R, 0.126, g), (R, 0.178, gi), (0.0352, 0.192, gi), (0.031, 0.212, gi),
            (0.0205, 0.234, gi), (0.0138, 0.25, gi), (0.0128, 0.262, red), (0.0128, 0.272, gi),
            (0.0128, 0.284, gi), (0.0148, 0.2865, gi), (0.0148, 0.2915, gi), (0.0118, 0.293, C('cork')),
            (0.0118, 0.296, C('wood_dark', 3)), (0.0152, 0.2965, C('wood_dark', 3)), (0.0152, 0.308, C('wood_dark', 4)),
            (0.0128, 0.3105, C('wood_dark', 5)), (0.0, 0.3105, C('wood_dark', 5))]
    mb = K.MB()
    lathe(mb, prof, 16)
    # Etikett: Birne, Schriftzug
    Rr = R + 0.0006
    cyl_fan(mb, 0, 0, Rr, math.pi / 2, (0, 0.091), circle_xz(0, 0.091, 0.0115, 0.0115, 10), C('ochre', 4))
    cyl_fan(mb, 0, 0, Rr, math.pi / 2, (0, 0.1045), circle_xz(0, 0.1045, 0.0068, 0.0078, 8), C('ochre', 4))
    cyl_fan(mb, 0, 0, Rr + 0.0003, math.pi / 2, (-0.0035, 0.0885),
            circle_xz(-0.0035, 0.0885, 0.0045, 0.0055, 6), C('ochre', 6))
    stem = [(-0.0006, 0.111), (0.0008, 0.111), (0.0022, 0.1175), (0.0010, 0.1178)]
    cyl_fan(mb, 0, 0, Rr + 0.0002, math.pi / 2, (0.0008, 0.1143), stem, C('wood_dark', 2))
    leaf = [(0.0015, 0.1135), (0.006, 0.1105), (0.0115, 0.1135), (0.0068, 0.1172)]
    cyl_fan(mb, 0, 0, Rr + 0.0002, math.pi / 2, (0.0064, 0.1138), leaf, C('green', 3))
    KK.add_text_cyl(mb, 'KAHL NR. 1', (0, 0), R, 0.064, 0.0072, C('navy', 3), offset=0.0006)
    KK.add_text_cyl(mb, 'OBSTBRAND', (0, 0), R, 0.0495, 0.0062, C('label_red'), offset=0.0006)
    ob = KK.build(mb, 'schnapps_bottle')
    mouth = KK.empty('mouth', (0, 0, 0.2915), size=0.02)
    return ob, [mouth]


def build_shot(full):
    KK.clear_scene()
    g, gi, gd = C('glass'), C('ice'), C('glass_dark')
    zin = -0.0135
    prof = [(0.0, -0.030, g), (0.0212, -0.030, g), (0.0224, -0.0288, g), (0.0226, -0.0155, gi),
            (0.025, 0.0288, gi), (0.0248, 0.030, C('light')), (0.0224, 0.030, gi), (0.0222, 0.0288, g),
            (0.0204, zin + 0.0012, gd), (0.0192, zin, gd), (0.0, zin, gd)]
    mb = K.MB()
    lathe(mb, prof, 14)
    name = 'shot_glass_full' if full else 'shot_glass'
    if full:
        zl = 0.0205
        t = (zl - (zin + 0.0012)) / (0.0288 - (zin + 0.0012))
        rl = 0.0204 + (0.0222 - 0.0204) * t
        lathe(mb, [(rl - 0.0001, zl, C('schnapps')), (rl * 0.8, zl, C('schnapps')), (0.0, zl - 0.0004, C('schnapps'))],
              14, smooth=False)
    ob = KK.build(mb, name)
    es = [KK.empty('place_bottom', (0, 0, -0.03), size=0.02), KK.empty('mouth', (0, 0, 0.03), size=0.02)]
    return ob, es


# ------------------------------------------------------------------ Rauchwaren

CIG_R = 0.004


def cig_profile(y0=-0.028, y1=0.056):
    """Zigarette entlang lokal Z (Filterende y0, Glut y1)."""
    r = CIG_R
    return [(0.0, y0, C('cream')), (r, y0, C('filter')), (r, y0 + 0.021, C('label_gold')),
            (r, y0 + 0.0222, C('paper')), (r, y1 - 0.0035, C('ash')), (r * 0.96, y1 - 0.0016, C('ember', emit=True)),
            (r * 0.78, y1 - 0.0003, C('ember_hot', emit=True)), (0.0, y1, C('ember_hot', emit=True))]


def build_cigarette():
    KK.clear_scene()
    mb = K.MB()
    lathe(mb, cig_profile(), 8, M=Matrix.Rotation(-math.pi / 2, 4, 'X'), smooth=True)
    ob = KK.build(mb, 'cigarette')
    smoke = KK.empty('smoke', (0, 0.0565, 0), size=0.01)
    return ob, [smoke]


PW, PD, PH, PL = 0.055, 0.022, 0.066, 0.022  # Schachtel: Breite, Tiefe, Koerperhoehe, Deckelhoehe


def build_pack():
    KK.clear_scene()
    body = K.MB()
    green, gold = C('green', 1), C('label_gold')
    flat_box(body, (0, 0, PH / 2), (PW, PD, PH), by_normal(green, top=C('paper'), bottom=C('green', 0),
                                                            xside=C('green', 2)), bevel=0.12)
    yf = PD / 2 + 0.0003
    # Weisses Feld vorne mit Schriftzug
    poly(body, [(-0.0245, yf, 0.029), (0.0245, yf, 0.029), (0.0245, yf, 0.061), (-0.0245, yf, 0.061)],
         C('white', 4), (0, 1, 0))
    poly(body, [(-0.0245, yf, 0.0272), (0.0245, yf, 0.0272), (0.0245, yf, 0.029), (-0.0245, yf, 0.029)],
         gold, (0, 1, 0))
    Mf = Matrix.Translation((0, yf, 0))
    KK.add_text_flat(body, 'FORST', Mf @ Matrix.Translation((0, 0, 0.0475)), 0.0095, C('green', 0), offset=0.0003)
    KK.add_text_flat(body, 'FILTER', Mf @ Matrix.Translation((0, 0, 0.0335)), 0.0080, C('green', 2), offset=0.0003)
    # Baum-Logo (weiss auf gruen)
    w = C('white', 4)
    for zb, half, h in ((0.0075, 0.0095, 0.008), (0.0125, 0.0075, 0.007), (0.017, 0.0052, 0.0065)):
        poly(body, [(-half, yf, zb), (half, yf, zb), (0, yf, zb + h)], w, (0, 1, 0))
    poly(body, [(-0.0014, yf, 0.0035), (0.0014, yf, 0.0035), (0.0014, yf, 0.0076), (-0.0014, yf, 0.0076)],
         C('wood_light', 5), (0, 1, 0))
    # Zigaretten (Filter oben), eine herausgeschoben
    tips = [(-0.02, 0.0048, 0.0745), (-0.01, 0.0048, 0.0745), (0.0, 0.0048, 0.0842), (0.01, 0.0048, 0.0745),
            (0.02, 0.0048, 0.0745), (-0.015, -0.0048, 0.0738), (-0.005, -0.0048, 0.0738), (0.005, -0.0048, 0.0738),
            (0.015, -0.0048, 0.0738)]
    for x, y, zt in tips:
        lathe(body, [(CIG_R * 0.97, PH - 0.004, C('filter')), (CIG_R * 0.97, zt, C('cream')), (0.0, zt, C('cream'))],
              6, M=Matrix.Translation((x, y, 0)), phase=0.3, cap_start=C('filter'))
    lid = K.MB()
    flat_box(lid, (0, 0, PH + 0.0003 + PL / 2), (PW, PD, PL),
             by_normal(green, top=C('green', 2), bottom=C('paper', 3), xside=C('green', 2)), bevel=0.12)
    yl = PD / 2 + 0.0003
    z0 = PH + 0.0003
    poly(lid, [(-PW / 2 + 0.001, yl, z0 + 0.0035), (PW / 2 - 0.001, yl, z0 + 0.0035),
               (PW / 2 - 0.001, yl, z0 + 0.0055), (-PW / 2 + 0.001, yl, z0 + 0.0055)], gold, (0, 1, 0))
    KK.add_text_flat(lid, 'KAHL', Matrix.Translation((0, yl, z0 + 0.0095)), 0.0065, C('white', 4), offset=0.0003)

    HINGE = (0, -PD / 2, PH + 0.0003)
    arm = KK.make_armature('cigarette_pack', [('root', (0, 0, 0), (0, 0.03, 0), None),
                                              ('lid', HINGE, (0, -PD / 2 + 0.02, HINGE[2]), 'root')])
    ob = KK.build(body, 'cigarette_pack_body')
    ol = KK.build(lid, 'cigarette_pack_lid')
    KK.attach(ob, arm, 'root')
    KK.attach(ol, arm, 'lid')
    act = KK.make_action(arm, 'open', [(0, {}), (6, {'lid': {'rot': (math.radians(120), 0, 0)}}),
                                       (9, {'lid': {'rot': (math.radians(110), 0, 0)}})])
    KK.stash_actions(arm, [act])
    return arm, [ob, ol], []


LW, LD, LB, LL = 0.038, 0.013, 0.0386, 0.0182  # Feuerzeug: Breite, Tiefe, Gehaeuse-, Deckelhoehe
FLAME_REST = 25.0


def build_lighter():
    KK.clear_scene()
    zt = LB / 2  # Oberkante Gehaeuse (Ursprung = Gehaeusemitte)
    metal = by_normal(C('stainless'), top=C('chrome'), bottom=C('steel', 4), xside=C('steel', 6))
    body = K.MB()
    flat_box(body, (0, 0, 0), (LW, LD, LB), metal, bevel=0.35)
    # Einsatz: Kamin mit Loechern, Radhalter, Docht
    chim_c, chim = Vector((-0.006, 0, zt + 0.0085)), (0.018, 0.011, 0.017)
    flat_box(body, chim_c, chim, by_normal(C('chrome'), top=C('char'), xside=C('steel', 6)), bevel=0.0)
    for sy in (-1, 1):
        y = sy * (chim[1] / 2 + 0.0002)
        for row, z in enumerate((zt + 0.0115, zt + 0.0145)):
            for col in range(3):
                x = chim_c.x - 0.0055 + col * 0.0055 + (0.0027 if row else 0)
                if x > chim_c.x + 0.007:
                    continue
                h = 0.0011
                poly(body, [(x - h, y, z - h), (x + h, y, z - h), (x + h, y, z + h), (x - h, y, z + h)],
                     C('char'), (0, sy, 0))
    for sy in (-1, 1):
        flat_box(body, (0.0075, sy * 0.0036, zt + 0.0065), (0.0062, 0.0008, 0.013), KK.flat('steel', 6), bevel=0.0)
    flat_box(body, (0.0075, 0, zt + 0.004), (0.0045, 0.0064, 0.008), KK.flat('steel', 4), bevel=0.0)
    WICK = Vector((-0.006, 0, zt + 0.0172))
    lathe(body, [(0.0017, zt + 0.0168, C('cream', 2)), (0.0017, WICK.z, C('char_grey')), (0.0, WICK.z + 0.0003,
                                                                                         C('char_grey'))], 6)
    KK.add_text_flat(body, 'KAHL', Matrix.Translation((0, LD / 2, -0.004)), 0.0055, C('steel', 2), offset=0.0003)
    poly(body, [(-0.012, LD / 2 + 0.0002, -0.0125), (0.012, LD / 2 + 0.0002, -0.0125),
                (0.012, LD / 2 + 0.0002, -0.0115), (-0.012, LD / 2 + 0.0002, -0.0115)], C('steel', 3), (0, 1, 0))
    # Deckel mit Scharnierknoechel (Scharnier rechts, Achse Y)
    HINGE = Vector((LW / 2, 0, zt + 0.0002))
    lid = K.MB()
    flat_box(lid, (0, 0, zt + 0.0004 + LL / 2), (LW, LD, LL),
             by_normal(C('stainless'), top=C('chrome'), bottom=C('char_grey'), xside=C('steel', 6)), bevel=0.35)
    KK.cyl(lid, HINGE + Vector((0.0008, -0.0032, 0)), HINGE + Vector((0.0008, 0.0032, 0)), 0.0016, 8, 'steel', base=5)
    # Reibrad (Achse Y) mit Riffeln
    WHEEL = Vector((0.0075, 0, zt + 0.0103))
    wheel = K.MB()
    lathe(wheel, [(0.0, -0.0027, C('steel', 4)), (0.0038, -0.0027, C('steel', 3)), (0.0038, 0.0027, C('steel', 5)),
                  (0.0, 0.0027, C('steel', 4))], 10, M=Matrix.Translation(WHEEL) @ Matrix.Rotation(-math.pi / 2, 4, 'X'),
          cellfn=lambda i, k, c: (C('steel', 2) if (i == 1 and k % 2) else c), smooth=False)
    # Flamme (Ruhepose 1/FLAME_REST, wird in flick hochskaliert)
    s = 1.0 / FLAME_REST
    fl = K.MB()
    fp = [(0.0, 0.0, C('glow', emit=True)), (0.0032, 0.0028, C('glow', emit=True)), (0.0044, 0.0072, C('flame', emit=True)),
          (0.0031, 0.0130, C('flame', emit=True)), (0.0012, 0.0185, C('flame', emit=True)),
          (0.0, 0.0225, C('flame', emit=True))]
    lathe(fl, [(r * s, z * s, c) for r, z, c in fp], 8, M=Matrix.Translation(WICK), smooth=True)

    arm = KK.make_armature('lighter', [('root', (0, 0, 0), (0, 0.03, 0), None),
                                       ('lid', tuple(HINGE), tuple(HINGE + Vector((0, 0.02, 0))), 'root'),
                                       ('wheel', tuple(WHEEL), tuple(WHEEL + Vector((0, 0.01, 0))), 'root'),
                                       ('flame_bone', tuple(WICK), tuple(WICK + Vector((0, 0, 0.02))), 'root')])
    objs = []
    for mb, nm, bone in ((body, 'lighter_body', 'root'), (lid, 'lighter_lid', 'lid'), (wheel, 'lighter_wheel', 'wheel'),
                         (fl, 'lighter_flame', 'flame_bone')):
        o = KK.build(mb, nm)
        KK.attach(o, arm, bone)
        objs.append(o)
    e = KK.empty('flame', tuple(WICK), arm, 'root', size=0.01)
    OPEN = {'lid': {'rot': (0, math.radians(95), 0)}}
    F = FLAME_REST
    big = {'flame_bone': {'scale': (F, F, F)}}
    keys = [(0, {}), (3, {'lid': {'rot': (0, math.radians(104), 0)}}), (5, OPEN), (8, OPEN),
            (12, KK.merge(OPEN, {'wheel': {'rot': (0, -TAU, 0)}})),
            (13, KK.merge(OPEN, {'wheel': {'rot': (0, -TAU * 1.1, 0)}, 'flame_bone': {'scale': (F * 0.3, F * 0.3, F * 0.5)}})),
            (16, KK.merge(OPEN, {'wheel': {'rot': (0, -TAU * 1.15, 0)}, 'flame_bone': {'scale': (F * 1.05, F * 1.05, F * 1.25)}})),
            (20, KK.merge(OPEN, {'wheel': {'rot': (0, -TAU * 1.15, 0)}, 'flame_bone': {'scale': (F * 0.95, F * 0.95, F * 0.95)}})),
            (24, KK.merge(OPEN, {'wheel': {'rot': (0, -TAU * 1.15, 0)}, 'flame_bone': {'scale': (F, F, F)}}))]
    act_flick = KK.make_action(arm, 'flick', keys)
    act_close = KK.make_action(arm, 'close', [
        (0, KK.merge(OPEN, big)), (3, KK.merge(OPEN, {'lid': {'rot': (0, math.radians(60), 0)},
                                                      'flame_bone': {'scale': (F * 0.2, F * 0.2, F * 0.2)}})),
        (6, {'lid': {'rot': (0, math.radians(-2), 0)}}), (8, {})])
    KK.stash_actions(arm, [act_flick, act_close])
    return arm, objs, [e]


def build_ashtray():
    KK.clear_scene()
    sides = 24
    notches = {0, 1, 8, 9, 16, 17}
    m_out, m_in = C('stainless'), C('steel', 5)
    prof = [(0.0, 0.0, C('steel', 3)), (0.050, 0.0, C('steel', 4)), (0.052, 0.003, m_out), (0.058, 0.020, m_out),
            (0.062, 0.0235, C('chrome')), (0.062, 0.0255, C('chrome')), (0.0535, 0.0255, m_in),
            (0.047, 0.007, C('steel', 4)), (0.0, 0.007, C('steel', 4))]

    def zfn(i, k, z):
        if k in notches and i in (4, 5, 6):
            return z - (0.0075 if i in (5, 6) else 0.0065)
        if k in notches and i == 3:
            return z - 0.004
        return z
    mb = K.MB()
    lathe(mb, prof, sides, phase=-TAU / sides * 0.5, zfn=zfn, smooth=False,
          cellfn=lambda i, k, c: (C('steel', 6) if (i in (4, 5) and k in notches) else c))
    rng = random.Random(7)
    pts = [(math.cos(TAU * k / 9) * 0.022 * rng.uniform(0.6, 1.1) + 0.006,
            math.sin(TAU * k / 9) * 0.018 * rng.uniform(0.6, 1.1) - 0.004, 0.0074) for k in range(9)]
    c = mb.vert((0.006, -0.004, 0.0076))
    ring = [mb.vert(p) for p in pts]
    for k in range(9):
        mb.face([c, ring[k], ring[(k + 1) % 9]], C('ash'), False, inside=(0.006, -0.004, 0.0))
    ob = KK.build(mb, 'ashtray')
    e = KK.empty('place_ashtray', (0, 0, 0.007), size=0.03)
    return ob, [e]


def build_butt_pile():
    KK.clear_scene()
    rng = random.Random(42)
    mb = K.MB()
    # Asche als flacher, unregelmaessiger Fleck
    n = 14
    cen = mb.vert((0, 0, 0.0008))
    ring = [mb.vert((math.cos(TAU * k / n) * 0.17 * rng.uniform(0.7, 1.05),
                     math.sin(TAU * k / n) * 0.14 * rng.uniform(0.7, 1.05), 0.0004)) for k in range(n)]
    for k in range(n):
        mb.face([cen, ring[k], ring[(k + 1) % n]], C('ash'), False, inside=(0, 0, -1))
    for (sx, sy, rr) in ((0.05, 0.03, 0.05), (-0.06, -0.02, 0.04), (0.0, -0.06, 0.035)):
        m = 7
        c2 = mb.vert((sx, sy, 0.0012))
        rg = [mb.vert((sx + math.cos(TAU * k / m) * rr * rng.uniform(0.6, 1.0),
                       sy + math.sin(TAU * k / m) * rr * rng.uniform(0.6, 1.0), 0.001)) for k in range(m)]
        for k in range(m):
            mb.face([c2, rg[k], rg[(k + 1) % m]], C('concrete', 1), False, inside=(sx, sy, -1))
    placed = []
    count = 0
    tries = 0
    while count < 25 and tries < 2000:
        tries += 1
        a = rng.uniform(0, TAU)
        d = 0.13 * math.sqrt(rng.random())
        x, y = math.cos(a) * d * 1.1, math.sin(a) * d * 0.9
        yaw = rng.uniform(0, TAU)
        lf = rng.uniform(0.019, 0.023)
        ls = rng.uniform(0.003, 0.02)
        L = lf + ls
        r = CIG_R * rng.uniform(0.92, 1.0)
        # Ueberlappung grob vermeiden; Kippen nahe der Mitte duerfen auf anderen liegen
        z = r
        tilt = 0.0
        hit = [p for p in placed if math.hypot(p[0] - x, p[1] - y) < 0.016]
        if hit:
            if d > 0.05 or len(hit) > 1:
                continue
            z = r * 2.6
            tilt = rng.uniform(-0.25, 0.25)
        placed.append((x, y))
        M = (Matrix.Translation((x, y, z)) @ Matrix.Rotation(yaw, 4, 'Z') @ Matrix.Rotation(tilt, 4, 'Y')
             @ Matrix.Rotation(-math.pi / 2, 4, 'X') @ Matrix.Translation((0, 0, -L / 2)))
        squash = rng.random() < 0.35
        end = C('char') if rng.random() < 0.6 else C('tobacco')
        prof = [(r, 0.0, C('filter')), (r, lf, C('paper')), (r * (0.75 if squash else 0.95), L, end)]
        lathe(mb, prof, 5, M=M, phase=rng.uniform(0, 1), smooth=False, cap_start=C('cream'), cap_end=end)
        count += 1
    ob = KK.build(mb, 'butt_pile')
    return ob, [], count


# ------------------------------------------------------------------ Pruefungen

def mesh_checks(obj):
    """Geschlossene Inseln: bmesh recalc_face_normals darf nichts umdrehen. Offene, flache Inseln
    (Aufdrucke, Schrift, Ascheflecken) sind dafuer mehrdeutig; dort muss die Normale vom Objektzentrum
    (Achse bei Drehkoerpern egal, da Aufdrucke seitlich bzw. oben liegen) weg zeigen."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    degenerate = sum(1 for f in bm.faces if f.calc_area() < 1e-9)
    bm.normal_update()
    vs = [v.co for v in bm.verts]
    ctr = Vector([(min(v[i] for v in vs) + max(v[i] for v in vs)) / 2 for i in range(3)])
    seen, flipped, decal_faces = set(), 0, 0
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        isl, stack = [], [f0]
        seen.add(f0.index)
        while stack:
            f = stack.pop()
            isl.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        stack.append(g)
        closed = all(len(e.link_faces) == 2 for f in isl for e in f.edges)
        if closed and len(isl) > 3:
            sub = bmesh.new()
            m = {}
            for f in isl:
                for v in f.verts:
                    if v.index not in m:
                        m[v.index] = sub.verts.new(v.co)
                sub.faces.new([m[v.index] for v in f.verts])
            sub.normal_update()
            before = [f.normal.copy() for f in sub.faces]
            bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
            sub.normal_update()
            flipped += sum(1 for f, n in zip(sub.faces, before) if f.normal.dot(n) < 0)
            sub.free()
        else:
            for f in isl:
                d = f.calc_center_median() - ctr
                if abs(f.normal.z) < 0.7:
                    d.z = 0
                if f.normal.dot(d) < 0 and f.normal.z < 0.7:
                    flipped += 1
                decal_faces += 1
    bm.free()
    return {'degenerate': degenerate, 'flipped_after_recalc': flipped, 'open_island_faces': decal_faces}


# ------------------------------------------------------------------ Vorschau

PANELS = []


def shot(label, objs, yaw=145, elev=28, frame_w=None):
    os.makedirs(TMP, exist_ok=True)
    r = KK.report(objs, 0)
    tris = r['tris']
    sz = r['size_xyz']
    mn, mx = r['min_xyz'], r['max_xyz']
    pts = [o.matrix_world @ Vector(c) for o in objs if o.type == 'MESH' for c in o.bound_box]
    lo = [min(p[i] for p in pts) for i in range(3)]
    hi = [max(p[i] for p in pts) for i in range(3)]
    cx, cy, cz = [(lo[i] + hi[i]) / 2 for i in range(3)]
    diag = math.hypot(hi[0] - lo[0], hi[1] - lo[1])
    w = frame_w or max(diag * 1.5, (hi[2] - lo[2]) * 2.25, 0.06)
    txt = '%s\n%.1f x %.1f x %.1f cm, %d tris' % (label, (hi[0] - lo[0]) * 100, (hi[1] - lo[1]) * 100,
                                                  (hi[2] - lo[2]) * 100, tris)
    el = math.radians(elev)
    t = KK.title(txt, (cx, cy, cz), w * 0.042, rot_z=math.radians(yaw))
    # Titel oben im Bild: entlang der Bild-Hochachse verschieben
    yw = math.radians(yaw)
    up = Vector((-math.sin(yw) * math.sin(el), math.cos(yw) * math.sin(el), math.cos(el)))
    fwd = Vector((math.sin(yw) * math.cos(el), -math.cos(yw) * math.cos(el), math.sin(el)))
    t.location = Vector((cx, cy, cz)) + up * (w * 0.8 / 2 - w * 0.085) + fwd * 0.5
    t.rotation_euler = (math.pi / 2 - el, 0, yw)
    pth = os.path.join(TMP, '_p_%02d.png' % len(PANELS))
    KK.render_view((cx, cy, cz + w * 0.04), w, (800, 640), pth, elev_deg=elev, yaw_deg=yaw)
    KK.remove([t])
    PANELS.append(pth)
    return {'tris': tris, 'size_xyz': sz, 'min_xyz': mn, 'max_xyz': mx}


# ------------------------------------------------------------------ Main

def finish(name, out_dir, arm, objs, empties, budget, do_export, reps):
    rep = KK.report(objs, budget, arm)
    rep['checks'] = {o.name: mesh_checks(o) for o in objs}
    rep['empties'] = {e.name: [round(v, 4) for v in e.matrix_world.translation] for e in empties}
    if do_export:
        path = os.path.join(out_dir, name + '.glb')
        KK.export(([arm] if arm else []) + objs + empties, path, animations=arm is not None)
        rep['glb'] = KK.verify_glb(path)
        rep['glb_kb'] = round(os.path.getsize(path) / 1024, 1)
    reps[name] = rep
    print('REPORT', name, json.dumps(rep))
    return rep


def run(do_export=True, do_preview=True):
    reps = {}
    os.makedirs(DRINKS, exist_ok=True)
    os.makedirs(SMOKING, exist_ok=True)

    arm, objs, es = build_flask()
    finish('hip_flask', DRINKS, arm, objs, es, 600, do_export, reps)
    if do_preview:
        KK.rest_pose(arm)
        shot('hip_flask (Spielerseite -Y)', objs, yaw=35, elev=20)
        KK.set_pose_from_action(arm, bpy.data.actions['open'], 16)
        shot('hip_flask: open', objs, yaw=35, elev=24)
        KK.set_pose_from_action(arm, bpy.data.actions['drink'], 15)
        shot('hip_flask: drink (f15, Seite +X)', objs, yaw=90, elev=10)
        KK.rest_pose(arm)

    ob, es = build_bottle()
    finish('schnapps_bottle', DRINKS, None, [ob], es, 1100, do_export, reps)
    if do_preview:
        shot('schnapps_bottle 0,7 l', [ob], yaw=180, elev=12)

    for full in (False, True):
        ob, es = build_shot(full)
        nm = 'shot_glass_full' if full else 'shot_glass'
        finish(nm, DRINKS, None, [ob], es, 400, do_export, reps)
        if do_preview:
            shot(nm, [ob], yaw=145, elev=35, frame_w=0.16)

    ob, es = build_cigarette()
    finish('cigarette', SMOKING, None, [ob], es, 200, do_export, reps)
    if do_preview:
        shot('cigarette (Glut +Y)', [ob], yaw=125, elev=30)

    arm, objs, es = build_pack()
    finish('cigarette_pack', SMOKING, arm, objs, es, 600, do_export, reps)
    if do_preview:
        KK.rest_pose(arm)
        shot('cigarette_pack', objs, yaw=150, elev=18)
        KK.set_pose_from_action(arm, bpy.data.actions['open'], 9)
        shot('cigarette_pack: open', objs, yaw=150, elev=38)
        KK.rest_pose(arm)

    arm, objs, es = build_lighter()
    finish('lighter', SMOKING, arm, objs, es, 600, do_export, reps)
    if do_preview:
        KK.rest_pose(arm)
        shot('lighter', objs, yaw=145, elev=22)
        KK.set_pose_from_action(arm, bpy.data.actions['flick'], 10)
        shot('lighter: flick (f10)', objs, yaw=145, elev=22)
        KK.set_pose_from_action(arm, bpy.data.actions['flick'], 24)
        shot('lighter: flick (f24, Flamme)', objs, yaw=145, elev=22)
        KK.rest_pose(arm)

    ob, es = build_ashtray()
    finish('ashtray', SMOKING, None, [ob], es, 400, do_export, reps)
    if do_preview:
        shot('ashtray', [ob], yaw=145, elev=35)

    ob, es, n = build_butt_pile()
    rep = finish('butt_pile', SMOKING, None, [ob], es, 800, do_export, reps)
    rep['butts'] = n
    if do_preview:
        shot('butt_pile (%d Kippen)' % n, [ob], yaw=145, elev=45)

    if do_preview:
        KK.grid_images(PANELS, PREV_PATH, 4, max_width=2400)
    summary = {k: (v['tris'], v['budget'], v['size_xyz'], v['actions'],
                   {o: c['flipped_after_recalc'] for o, c in v['checks'].items()}) for k, v in reps.items()}
    print('SUMMARY', json.dumps(summary))
    print('PROBLEMS', [k for k, v in reps.items() if not v['ok']
                       or any(c['flipped_after_recalc'] or c['degenerate'] for c in v['checks'].values())])
    return reps


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    run('noexport' not in _args, 'nopreview' not in _args)
    print('DONE')
