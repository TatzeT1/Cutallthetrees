"""Cut All the Trees – Kasino-Dealer "Risk Officer" und seine Requisiten (CC0, eigene Geometrie).

Aufruf (headless, eigener Prozess):
    blender -b --factory-startup -P scripts/blender/dealer_kit.py -- [assets/models/characters/dealer] [docs/art]

Modelle (Ordner assets/models/characters/dealer/, Details in manifest.json):
dealer              Croupier, ~1,70 m. Fett, verschwitzt, ueberdreht: Bauch spreizt die Teal-Weste mit
                    Messingknoepfen, vergilbtes Hemd mit Schweissflecken, Aermelhalter, Fliege, Messing-
                    Namensschild "RISK OFFICER" (Schrift als Geometrie), Siegelring, Armbanduhr, grosse
                    blutunterlaufene Glubschaugen, manisches Grinsen, Halbglatze mit Comb-over,
                    Nadelstreifenhose, abgewetzte Schuhe. Referenz: docs/art/ref/dealer/.
                    Starre Teile an Bones (wie merchant_kit, keine Skinning-Gewichte). Bones "card" (Spielkarte)
                    und "ball" (Roulettekugel) haengen an hand_r und sind ausser in deal bzw. spin auf 0,001
                    skaliert. Augen-Bones eye_r/eye_l fuer das Zucken, jaw fuer Grinsen/Lachen.
                    Actions: idle (Loop), deal, spin, win_player, lose_player.
dealer_card_shoe    Kartenschlitten mit Kartenstapel.
dealer_espresso_stack  Turm aus Espressobechern mit Untertassen.
dealer_energy_cans  Drei zerdrueckte Energydrink-Dosen (ohne Marke).

Konventionen wie merchant_kit/werk_common: Meter, Blender Z-up (glTF Y-up), Front = +Y (wird in Godot -Z),
Ursprung unten mittig (zwischen den Fuessen), gemeinsame 256er-Palette build_palette.
Alle Bones zeigen in Ruhe entlang +Y (Rollwinkel 0) -> Pose-Rotationen sind welt-ausgerichtet:
rot X+ = Vorderseite kippt nach oben (haengender Arm schwingt nach vorn, Kopf kippt nach hinten),
rot Y+ = Oberseite kippt nach +X, rot Z+ = Drehung gegen den Uhrzeigersinn (von oben).
"""

import json
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

_HERE = os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.'))))
ROOT = os.path.abspath(os.path.join(_HERE, '..', '..'))
sys.path.insert(0, _HERE)
sys.path.insert(0, os.path.join(ROOT, 'tools', 'blender'))
import importlib  # noqa: E402

import werk_common as W  # noqa: E402

importlib.reload(W)
import merchant_kit as MK  # noqa: E402  (Pose-Werkzeug, build_rigged, render_panel)

importlib.reload(MK)
K, KK, C, box = W.K, W.KK, W.C, W.box
track, add, P, blend_pose, smooth = MK.track, MK.add, MK.P, MK.blend_pose, MK.smooth

_ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
_POS = [a for a in _ARGS if '=' not in a]
OUT = os.path.abspath(_POS[0]) if len(_POS) > 0 else os.path.join(ROOT, 'assets', 'models', 'characters', 'dealer')
ART = os.path.abspath(_POS[1]) if len(_POS) > 1 else os.path.join(ROOT, 'docs', 'art')
TMP = os.path.join(ROOT, 'build', 'tmp_dealer')
MK.OUT = OUT
TAU = 2 * math.pi
FPS = 24
BUDGET_FIG = 3000
BUDGET_PROP = 800


def cell(name, base=3):
    return C(name, base) if KK.PAL.has_family(name) else C(name)


def ell(mb, center, radii, fn, sub=2, rot=0.0, tilt=0.0, smooth=True):
    if not callable(fn):
        c = fn
        fn = (lambda n: c)
    K.add_shape(mb, K.ico(sub), center, radii, None, fn, rot=rot, tilt=tilt, smooth=smooth)


def tube(mb, pts, radii, sides, name, base=3, cap=True):
    c = cell(name, base)
    K.add_tube(mb, pts, radii, sides, lambda k, i: c, cap_cell=c if cap else None,
               cap_start_cell=c if cap else None)


def ell_surface(center, radii, x, z, front=1.0):
    """Punkt und Normale auf der Ellipsoid-Vorderseite (y > Mitte) bei gegebenem x, z."""
    cx, cy, cz = center
    rx, ry, rz = radii
    q = 1.0 - ((x - cx) / rx) ** 2 - ((z - cz) / rz) ** 2
    y = cy + front * ry * math.sqrt(max(0.0, q))
    p = Vector((x, y, z))
    n = Vector(((x - cx) / rx ** 2, (y - cy) / ry ** 2, (z - cz) / rz ** 2)).normalized()
    return p, n


def facing_matrix(p, n):
    """Matrix mit Ursprung p, lokal +Y = n, lokal +Z moeglichst nach oben."""
    y = n.normalized()
    x = y.cross(Vector((0, 0, 1)))
    if x.length < 1e-4:
        x = Vector((1, 0, 0))
    x.normalize()
    z = x.cross(y).normalized()
    M = Matrix((x, y, z)).transposed().to_4x4()
    M.translation = p
    return M


# ======================================================================== Masse

HIP_Z = 0.64
BELLY_C = (0.0, 0.05, 0.86)
BELLY_R = (0.37, 0.37, 0.38)
CHEST_C = (0.0, -0.03, 1.13)
CHEST_R = (0.33, 0.25, 0.18)
HEAD_C = Vector((0.0, 0.03, 1.51))
HEAD_R = (0.155, 0.155, 0.165)
JOWL_C = Vector((0.0, 0.05, 1.41))
JOWL_R = (0.185, 0.16, 0.125)
SHOULDER_R = Vector((0.33, -0.03, 1.17))
ELBOW_R = Vector((0.47, 0.0, 0.92))
WRIST_R = Vector((0.50, 0.10, 0.71))
SHOULDER_L = Vector((-0.33, -0.03, 1.17))
ELBOW_L = Vector((-0.47, 0.0, 0.92))
WRIST_L = Vector((-0.50, 0.10, 0.71))
EYE_R = Vector((0.068, 0.165, 1.515))
EYE_L = Vector((-0.068, 0.165, 1.515))
GRIP_R = WRIST_R + Vector((0.0, 0.05, -0.08))


def _hash(n, salt=0):
    h = int(round(n.x * 97)) * 7 + int(round(n.y * 89)) * 13 + int(round(n.z * 83)) * 31 + salt * 101
    return random.Random(h).random()


def _shirt(n, salt=0, sweaty=0.2):
    """Vergilbtes Hemd: Off-White mit Schweissflecken (deterministisch aus der Normale)."""
    if _hash(n, salt) < sweaty:
        return C('straw')
    return C('paper')


def _belly_cell(n):
    if n.z < -0.74:
        return C('char')                              # Hosenbund (verdeckt)
    if n.y > 0.2 and n.z < -0.4:
        return _shirt(n, 1, 0.35)                     # Hemd quillt unter der Weste hervor
    if n.y > 0.3 and n.z > 0.55 and abs(n.x) < 0.1 + 0.9 * (n.z - 0.55):
        return _shirt(n, 2)                           # V-Ausschnitt
    return C('teal')


def belly(mb, sides=14, rings=8):
    """Bauch als Drehkoerper (waagrechte Ringe -> saubere Westen-/Hemdkanten), Zellen je Flaeche."""
    c = Vector(BELLY_C)
    prof = []
    for i in range(rings + 1):
        th = -math.pi / 2 + math.pi * i / rings
        prof.append((BELLY_R[0] * math.cos(th), BELLY_R[2] * math.sin(th)))
    n0 = len(mb.f)
    W.lathe(mb, Matrix.Translation(c), prof, sides, C('teal'))
    for j in range(n0, len(mb.f)):
        idx, _, sm = mb.f[j]
        q = sum((mb.v[i] for i in idx), Vector()) / len(idx) - c
        dz = q.z / BELLY_R[2]
        front = abs(math.atan2(q.y, q.x) - math.pi / 2) < 0.25
        n = mb.normal(idx)
        if dz < -0.8:
            cl = C('char')                            # Hosenbund (verdeckt)
        elif dz < -0.5:
            cl = _shirt(n, 1, 0.3)                    # Hemd quillt unter der Weste hervor
        elif front and dz > 0.55:
            cl = _shirt(n, 2)                         # V-Ausschnitt
        else:
            cl = C('teal')
        mb.f[j] = (idx, cl, sm)


def _chest_cell(n):
    if n.y > 0.3 and n.z > 0.0 and abs(n.x) < 0.2 + 0.6 * n.z:
        return _shirt(n, 3)                           # V-Ausschnitt der Weste
    if abs(n.x) > 0.7 and n.z > -0.4:
        return _shirt(n, 4, 0.5)                      # Armloch, Schulter (Schweiss unter den Achseln)
    if n.z > 0.8:
        return _shirt(n, 5)
    return C('teal')


def _jowl_cell(n):
    """Untere Gesichtshaelfte: volle Wangen oben, Bartschatten an Kinn und Wangen (der Mund ist Geometrie)."""
    if n.z < 0.05 or abs(n.x) > 0.55:
        return C('skin', 0)                           # Bartschatten
    return C('skin', 1)


def grin(mb, segs=8, z0=1.405, half_w=0.125):
    """Breites manisches Grinsen als flache Geometrie auf der Wangen-Ellipse: Mundwinkel hochgezogen,
    obere helle Zahnreihe, darunter dunkle Mundhoehle."""
    def on(x, z, lift):
        p, nn = ell_surface(tuple(JOWL_C), JOWL_R, x, z)
        return mb.vert(p + nn * lift)
    top, mid, bot = [], [], []
    for i in range(segs + 1):
        t = -1.0 + 2.0 * i / segs
        x = half_w * t
        zc = z0 + 0.04 * t * t
        h = 0.034 * (1.0 - t * t) + 0.003
        top.append(on(x, zc + h, 0.005))
        mid.append(on(x, zc + h - min(0.026, 1.1 * h), 0.005))
        bot.append(on(x, zc - h, 0.005))
    inside = Vector(JOWL_C)
    for i in range(segs):
        mb.face([top[i], top[i + 1], mid[i + 1], mid[i]], C('cream', 4), False, inside=inside)   # Zaehne
        mb.face([mid[i], mid[i + 1], bot[i + 1], bot[i]], C('char'), False, inside=inside)       # Mundhoehle


def _head_cell(n):
    return C('skin', 2 if n.z > 0.3 else 1)


# ======================================================================== Dealer-Figur

def dealer_parts():
    parts = []
    # ------------------------------------------------------------ Rumpf (body)
    mb = K.MB()
    belly(mb)
    ell(mb, CHEST_C, CHEST_R, _chest_cell, sub=1)
    ell(mb, (0.0, -0.03, HIP_Z + 0.02), (0.31, 0.27, 0.15), C('char'), sub=1)          # Hosenbund/Gesaess
    # Messingknoepfe auf der gespreizten Knopfleiste
    for z in (1.05, 0.93, 0.80):
        p, nn = ell_surface(BELLY_C, BELLY_R, 0.0, z)
        ell(mb, tuple(p + nn * 0.012), (0.022, 0.014, 0.022), C('brass'), sub=0, smooth=False)
    # gespreizte Knopfleiste: Hemd-Rauten zwischen den Knoepfen (flache Vierecke)
    for z in (0.99, 0.865):
        p, nn = ell_surface(BELLY_C, BELLY_R, 0.0, z)
        M = facing_matrix(p + nn * 0.003, nn)
        q = [mb.vert(M @ Vector(v)) for v in ((0, 0, -0.05), (-0.03, 0, 0), (0, 0, 0.05), (0.03, 0, 0))]
        mb.face(q, C('straw'), False, inside=p - nn * 0.05)
    # Namensschild "RISK OFFICER" (Messing, links auf der Brust = -X)
    p, nn = ell_surface(BELLY_C, BELLY_R, -0.17, 1.06)
    M = facing_matrix(p + nn * 0.008, nn)
    KK.box_m(mb, M, (0.15, 0.012, 0.072), 'brass', 3, bevel=0)
    for k, line in enumerate(('RISK', 'OFFICER')):
        KK.add_text_flat(mb, line, M @ Matrix.Translation((0, 0.0065, 0.006 - k * 0.03)), 0.021, C('black'))
    # Kragen und Hals
    tube(mb, [(0, 0.0, 1.24), (0, 0.02, 1.33)], [0.15, 0.135], 8, 'paper', 3, cap=False)
    for s in (-1, 1):
        W.prism(mb, [(s * 0.02, 0.16, 1.31), (s * 0.13, 0.11, 1.32), (s * 0.05, 0.17, 1.24)],
                (0, 0.02, 0.0), 'paper', 3)
    # Fliege (schwarz, wie im Detailblatt)
    for s in (-1, 1):
        W.prism(mb, [(0.0, 0.185, 1.285), (s * 0.085, 0.185, 1.325), (s * 0.085, 0.185, 1.245)],
                (0, 0.03, 0.0), 'black')
    box(mb, (0.0, 0.205, 1.285), (0.035, 0.03, 0.035), 'black', bevel=0)
    # Rueckengurt mit Schnalle
    for s in (-1, 1):
        p, nn = ell_surface(BELLY_C, BELLY_R, s * 0.12, 0.72, front=-1.0)
        KK.box_m(mb, facing_matrix(p + nn * 0.004, nn), (0.14, 0.01, 0.03), 'char_grey', 3, bevel=0)
    p, nn = ell_surface(BELLY_C, BELLY_R, 0.0, 0.72, front=-1.0)
    KK.box_m(mb, facing_matrix(p + nn * 0.01, nn), (0.04, 0.01, 0.04), 'brass', 3, bevel=0)
    parts.append(('dealer_body', mb, (0, 0, HIP_Z), 'body'))

    # ------------------------------------------------------------ Beine (Nadelstreifen, Schuhe)
    for s, bn in ((1, 'leg_r'), (-1, 'leg_l')):
        lm = K.MB()
        x = s * 0.16
        stripe = (lambda k, i: C('char_grey') if k % 3 == 0 else C('char'))
        K.add_tube(lm, [(x, -0.01, HIP_Z), (x, 0.0, 0.36), (s * 0.155, 0.0, 0.12)], [0.15, 0.135, 0.11], 12,
                   stripe, cap_cell=C('char'))
        tube(lm, [(s * 0.155, 0.0, 0.13), (s * 0.155, 0.0, 0.07)], [0.07, 0.07], 6, 'black', cap=False)  # Socke
        ell(lm, (s * 0.16, 0.07, 0.065), (0.09, 0.17, 0.07), C('oil'), sub=1)                      # Schuh
        box(lm, (s * 0.16, 0.07, 0.012), (0.15, 0.29, 0.022), 'soot', bevel=0)                       # Sohle
        parts.append(('dealer_' + bn, lm, (x, 0.0, HIP_Z), bn))

    # ------------------------------------------------------------ Kopf
    hm = K.MB()
    ell(hm, HEAD_C, HEAD_R, _head_cell, sub=2)
    ell(hm, JOWL_C, JOWL_R, _jowl_cell, sub=2)
    grin(hm)
    ell(hm, (0.0, 0.075, 1.30), (0.15, 0.11, 0.045), C('skin', 0), sub=1)                   # Doppelkinn
    ell(hm, (0.0, 0.205, 1.468), (0.046, 0.05, 0.044), C('skin', 2), sub=0)                 # Knollnase (Hautton)
    for s in (-1, 1):
        ell(hm, (s * 0.068, 0.148, 1.512), (0.064, 0.05, 0.064), C('lacquer'), sub=0)       # dunkle Augenringe
        W.beam(hm, (s * 0.025, 0.175, 1.595), (s * 0.125, 0.157, 1.62), 0.034, 0.03, 'soot')  # dicke Brauen
        ell(hm, (s * 0.17, 0.0, 1.49), (0.03, 0.05, 0.065), C('skin', 1), sub=0, smooth=False)  # Ohren
    # Schweisstropfen auf der Stirn
    for x, z in ((-0.06, 1.64), (0.035, 1.655), (0.095, 1.615), (-0.115, 1.59)):
        p, nn = ell_surface(tuple(HEAD_C), HEAD_R, x, z)
        ell(hm, tuple(p + nn * 0.004), (0.009, 0.006, 0.015), C('gold_light'), sub=0, smooth=False)
    # Haare: Halbglatze. Kranz auf Ohrhoehe um den Hinterkopf (Schlaefe zu Schlaefe), duenner Comb-over
    ring = []
    for k in range(9):
        a = math.radians(-25 - 230 * k / 8)          # von der rechten Schlaefe hinten herum zur linken
        ring.append((math.cos(a) * 0.15, HEAD_C.y + math.sin(a) * 0.15, 1.515 + 0.02 * math.sin(a)))
    v0 = len(hm.v)
    K.add_tube(hm, ring, [0.03, 0.045, 0.055, 0.06, 0.06, 0.06, 0.055, 0.045, 0.03], 6,
               lambda kk, ii: C('soot'))
    for i in range(v0, len(hm.v)):                   # Kranz hoch ziehen und eng an den Schaedel legen
        v = hm.v[i]
        z = 1.52 + (v.z - 1.52) * 1.8
        d = Vector((v.x, v.y - HEAD_C.y, 0.0))
        r = min(d.length, 0.168)
        d = d.normalized() * r if d.length > 1e-6 else d
        hm.v[i] = Vector((d.x, d.y + HEAD_C.y, z))
    for y0, z0, w in ((0.06, 1.655, 0.014), (0.0, 1.668, 0.012)):
        pts = [(-0.15, y0 - 0.01, z0 - 0.08), (-0.05, y0, z0 + 0.005), (0.06, y0 + 0.005, z0 + 0.002),
               (0.14, y0 - 0.005, z0 - 0.05)]
        K.add_tube(hm, pts, [w, w * 1.3, w, w * 0.6], 4, lambda kk, ii: C('soot'))
    for a, b in (((0.02, 0.0, 1.67), (0.05, -0.04, 1.72)), ((-0.03, -0.03, 1.665), (-0.07, -0.07, 1.705)),
                 ((0.1, -0.12, 1.56), (0.15, -0.16, 1.6))):
        W.beam(hm, a, b, 0.006, 0.006, 'soot')                                                    # Abstehhaare
    parts.append(('dealer_head', hm, (0, 0.02, 1.32), 'head'))

    # ------------------------------------------------------------ Kiefer (Kinn + untere Zaehne)
    jm = K.MB()

    def chin_cell(n):
        return C('skin', 0)                          # Kinn mit Bartschatten
    ell(jm, (0.0, 0.12, 1.335), (0.13, 0.085, 0.06), chin_cell, sub=1)
    parts.append(('dealer_jaw', jm, (0, 0.06, 1.39), 'jaw'))

    # ------------------------------------------------------------ Augen (Glubschaugen, blutunterlaufen)
    for side, c in (('r', EYE_R), ('l', EYE_L)):
        em = K.MB()
        s = 1 if side == 'r' else -1

        def sclera(n, s=s):
            if n.y < 0.8 and _hash(n, 7) < 0.3:
                return C('red')                        # rote Aederchen
            return C('white', 5)
        ell(em, tuple(c), (0.055, 0.045, 0.056), sclera, sub=1)
        ell(em, tuple(c + Vector((-s * 0.004, 0.042, 0.0))), (0.019, 0.01, 0.019), C('coffee'), sub=0,
            smooth=False)                                                                  # Iris
        ell(em, tuple(c + Vector((-s * 0.004, 0.049, 0.0))), (0.009, 0.005, 0.009), C('black'), sub=0,
            smooth=False)                                                                  # Pupille
        parts.append(('dealer_eye_' + side, em, tuple(c), 'eye_' + side))

    # ------------------------------------------------------------ Arme (kurze Hemdsaermel, Aermelhalter)
    for side in ('r', 'l'):
        s = 1 if side == 'r' else -1
        sh, el, wr = (SHOULDER_R, ELBOW_R, WRIST_R) if side == 'r' else (SHOULDER_L, ELBOW_L, WRIST_L)
        um = K.MB()
        n0 = len(um.f)
        K.add_tube(um, [sh, el], [0.10, 0.085], 8, lambda k, i: C('paper'), cap_start_cell=C('paper'))
        for j in range(n0, len(um.f)):
            idx, _, sm = um.f[j]
            um.f[j] = (idx, _shirt(um.normal(idx), 10 + j + (0 if side == 'r' else 50), 0.35), sm)
        g = sh.lerp(el, 0.55)
        tube(um, [g + (el - sh).normalized() * -0.012, g + (el - sh).normalized() * 0.012], [0.098, 0.098], 8,
             'black', cap=False)                                                           # Aermelhalter
        ell(um, tuple(el), (0.07, 0.07, 0.07), C('skin', 1), sub=0)
        parts.append(('dealer_arm_' + side, um, tuple(sh), 'arm_' + side))
        fm = K.MB()
        tube(fm, [el, wr], [0.07, 0.056], 8, 'skin', 1, cap=False)
        if side == 'l':
            W.beam(fm, el.lerp(wr, 0.86), el.lerp(wr, 0.95), 0.115, 0.115, 'brass', x_hint=(1, 0, 0))  # Uhr
        parts.append(('dealer_fore_' + side, fm, tuple(el), 'fore_' + side))
        # Patschhand: Ballen, Daumen, Fingerblock
        hm2 = K.MB()
        hc = wr + Vector((s * 0.005, 0.025, -0.065))
        ell(hm2, tuple(hc), (0.05, 0.065, 0.07), C('skin', 2), sub=1)
        W.cylinder(hm2, hc + Vector((-s * 0.03, 0.04, 0.02)), hc + Vector((-s * 0.04, 0.095, 0.0)), 0.021, 6,
                   'skin', 2)                                                              # Daumen
        box(hm2, tuple(hc + Vector((0.0, 0.035, -0.075))), (0.06, 0.09, 0.07), 'skin', 2, bevel=0)  # Finger
        if side == 'r':
            W.beam(hm2, hc + Vector((-0.03, 0.06, -0.06)), hc + Vector((-0.03, 0.06, -0.03)), 0.03, 0.03,
                   'brass')                                                                # Siegelring
            box(hm2, tuple(hc + Vector((-0.047, 0.06, -0.045))), (0.004, 0.02, 0.02), 'black', bevel=0)  # Pik
        parts.append(('dealer_hand_' + side, hm2, tuple(wr), 'hand_' + side))

    # ------------------------------------------------------------ Requisiten in der Hand
    cm = K.MB()
    Mc = Matrix.Translation(GRIP_R + Vector((-0.03, 0.06, -0.01))) @ Matrix.Rotation(0.3, 4, 'Z')
    KK.box_m(cm, Mc, (0.064, 0.09, 0.004), 'teal', 3, bevel=0)
    KK.box_m(cm, Mc, (0.054, 0.08, 0.002), 'brass', 3, bevel=0, offset=(0, 0, 0.0025))
    KK.box_m(cm, Mc, (0.064, 0.09, 0.002), 'white', 5, bevel=0, offset=(0, 0, -0.003))
    parts.append(('dealer_card', cm, tuple(GRIP_R), 'card'))
    bm = K.MB()
    ell(bm, tuple(GRIP_R + Vector((-0.03, 0.07, 0.01))), (0.022, 0.022, 0.022), C('white', 5), sub=0)
    parts.append(('dealer_ball', bm, tuple(GRIP_R), 'ball'))
    return parts


DEALER_BONES = [
    ('body', (0, 0, HIP_Z), 'root'),
    ('head', (0, 0.02, 1.32), 'body'),
    ('jaw', (0, 0.06, 1.39), 'head'),
    ('eye_r', tuple(EYE_R), 'head'),
    ('eye_l', tuple(EYE_L), 'head'),
    ('arm_r', tuple(SHOULDER_R), 'body'),
    ('fore_r', tuple(ELBOW_R), 'arm_r'),
    ('hand_r', tuple(WRIST_R), 'fore_r'),
    ('card', tuple(GRIP_R), 'hand_r'),
    ('ball', tuple(GRIP_R), 'hand_r'),
    ('arm_l', tuple(SHOULDER_L), 'body'),
    ('fore_l', tuple(ELBOW_L), 'arm_l'),
    ('hand_l', tuple(WRIST_L), 'fore_l'),
    ('leg_r', (0.16, 0.0, HIP_Z), 'root'),
    ('leg_l', (-0.16, 0.0, HIP_Z), 'root'),
]

HIDE = (0.001, 0.001, 0.001)
SHOW = (1.0, 1.0, 1.0)


def with_base(pose, card=False, ball=False):
    out = {k: dict(v) for k, v in pose.items()}
    out.setdefault('card', {}).setdefault('scale', SHOW if card else HIDE)
    out.setdefault('ball', {}).setdefault('scale', SHOW if ball else HIDE)
    return out


def mirror(rot):
    return (rot[0], -rot[1], -rot[2])


def twitch(t, starts, dur=0.05):
    """1 waehrend eines Zuckers (schnell zu, schnell auf), sonst 0."""
    v = 0.0
    for t0 in starts:
        x = (t - t0) / dur
        if 0.0 <= x <= 1.0:
            v = max(v, math.sin(math.pi * x))
    return v


# Grundhaltung hinter dem Tisch: Unterarme leicht nach vorn
READY = P(arm_r=dict(rot=(0.35, 0.1, 0.05)), fore_r=dict(rot=(0.9, 0, 0.25)),
          arm_l=dict(rot=(0.35, -0.1, -0.05)), fore_l=dict(rot=(0.9, 0, -0.25)))


def act_idle(t):
    a = TAU * t
    p = blend_pose({}, READY, 1.0)
    # nervoeses Wippen auf den Fussballen (4 Wipper je Loop) und unruhiges Schaukeln
    bob = abs(math.sin(2 * a))
    add(p, 'body', rot=(0.02 * math.sin(a), 0.025 * math.sin(a + 1.0), 0.04 * math.sin(a + 0.4)),
        loc=(0, 0, 0.014 * bob), scale=(1 + 0.012 * bob, 1 + 0.012 * bob, 1 - 0.01 * bob))
    add(p, 'head', rot=(-0.03 * math.sin(2 * a), 0.05 * math.sin(a * 3 + 0.5), 0.07 * math.sin(a + 2.0)))
    add(p, 'jaw', rot=(-0.03 * (0.5 + 0.5 * math.sin(4 * a)), 0, 0))
    add(p, 'arm_r', rot=(0.04 * math.sin(a + 0.7), 0, 0))
    add(p, 'arm_l', rot=(0.04 * math.sin(a + 2.2), 0, 0))
    add(p, 'hand_r', rot=(0.25 * max(0.0, math.sin(TAU * 6 * t)), 0, 0))           # Finger trommeln
    add(p, 'hand_l', rot=(0.2 * max(0.0, math.sin(TAU * 6 * t + 1.5)), 0, 0))
    for leg, ph in (('leg_r', 0.0), ('leg_l', math.pi)):
        add(p, leg, rot=(0.025 * math.sin(2 * a + ph), 0, 0))
    # Augenzucken: linkes Auge doppelt, rechtes einmal; beide reissen danach kurz auf
    tl = twitch(t, (0.30, 0.37, 0.80))
    tr = twitch(t, (0.55,))
    p['eye_l'] = {'scale': (1 + 0.05 * tl, 1, 1 - 0.75 * tl)}
    p['eye_r'] = {'scale': (1, 1, 1 - 0.7 * tr)}
    return with_base(p)


def act_deal(t):
    """~1 s: drei hektische Kartenwuerfe ueber den Tisch."""
    reach = P(arm_r=dict(rot=(0.75, 0.15, 0.1)), fore_r=dict(rot=(0.75, 0, 0.45)), hand_r=dict(rot=(0.2, 0, 0)),
              arm_l=dict(rot=(0.6, -0.25, -0.2)), fore_l=dict(rot=(1.1, 0, -0.55)),
              body=dict(rot=(-0.08, 0, 0.0), loc=(0, 0, -0.01)), head=dict(rot=(-0.15, 0, 0)),
              jaw=dict(rot=(-0.1, 0, 0)))
    p = track(t, [(0.0, READY), (0.14, reach), (0.86, reach), (1.0, READY)])
    env = smooth((t - 0.1) / 0.06) * smooth((0.9 - t) / 0.06)
    throws = (0.2, 0.42, 0.64)
    card_vis = 1.0 if 0.06 < t < 0.92 else 0.0
    for k, t0 in enumerate(throws):
        x = (t - t0) / 0.2
        if 0.0 <= x <= 1.0:
            flick = math.sin(math.pi * min(1.0, x * 1.6)) if x < 0.62 else 0.0
            yaw = (-0.35, 0.0, 0.35)[k]
            add(p, 'arm_r', rot=(0.25 * flick, 0, 0.0))
            add(p, 'fore_r', rot=(-0.55 * flick, 0, yaw * flick - 0.3 * flick))
            add(p, 'hand_r', rot=(-0.5 * flick, 0, -0.6 * flick))
            add(p, 'head', rot=(0.05 * flick, 0, -yaw * 0.6 * flick))
            add(p, 'body', rot=(0, 0, -0.08 * flick))
            if 0.35 < x < 0.7:
                card_vis = 0.0                                  # Karte fliegt (Spiel spawnt die echte Karte)
    add(p, 'body', loc=(0, 0, 0.01 * abs(math.sin(TAU * 4 * t)) * env))
    tl = twitch(t, (0.5,), 0.08)
    p['eye_l'] = {'scale': (1, 1, 1 - 0.7 * tl)}
    p['eye_r'] = {'scale': (1.12, 1.12, 1.12)}
    sc = max(0.001, card_vis)
    p['card'] = {'scale': (sc, sc, sc)}
    return with_base(p)


def act_spin(t):
    """~1,2 s: Roulettekugel mit grosser Geste einwerfen, mit irrem Blick hinterher."""
    wind = P(arm_r=dict(rot=(0.2, -0.5, -0.5)), fore_r=dict(rot=(1.1, 0, 0.3)), hand_r=dict(rot=(-0.3, 0, 0)),
             body=dict(rot=(0.04, 0, -0.35), loc=(0, 0, -0.01)), head=dict(rot=(-0.05, 0, -0.25)),
             jaw=dict(rot=(-0.05, 0, 0)), arm_l=dict(rot=(0.5, 0.0, 0.0)), fore_l=dict(rot=(1.2, 0, -0.4)))
    throw = P(arm_r=dict(rot=(1.15, 0.1, 0.4)), fore_r=dict(rot=(0.3, 0, 0.6)), hand_r=dict(rot=(0.2, 0, -0.5)),
              body=dict(rot=(-0.1, 0, 0.3), loc=(0, 0, 0.02)), head=dict(rot=(-0.2, 0, 0.35)),
              jaw=dict(rot=(-0.28, 0, 0)), arm_l=dict(rot=(0.3, 0.3, 0.0)), fore_l=dict(rot=(0.9, 0, -0.2)))
    watch = blend_pose(throw, P(head=dict(rot=(-0.25, 0.1, -0.1)), body=dict(rot=(-0.12, 0, 0.0)),
                                arm_r=dict(rot=(0.8, 0.0, 0.2)), fore_r=dict(rot=(0.6, 0, 0.3)),
                                jaw=dict(rot=(-0.15, 0, 0))), 1.0)
    p = track(t, [(0.0, READY), (0.3, wind), (0.45, throw), (0.6, throw), (0.85, watch), (1.0, READY)])
    # Kopf folgt der kreisenden Kugel
    env = smooth((t - 0.55) / 0.1) * smooth((0.95 - t) / 0.08)
    add(p, 'head', rot=(0, 0.06 * math.sin(TAU * 3 * t) * env, 0.25 * math.sin(TAU * 2.2 * t) * env))
    ball = 1.0 if 0.05 < t < 0.47 else 0.0
    eye = 1.0 + 0.25 * smooth((t - 0.4) / 0.1) * smooth((1.0 - t) / 0.15)
    p['eye_r'] = {'scale': (eye, eye, eye)}
    p['eye_l'] = {'scale': (eye, eye, eye * (1 - 0.6 * twitch(t, (0.7, 0.78), 0.05)))}
    sc = max(0.001, ball)
    p['ball'] = {'scale': (sc, sc, sc)}
    return with_base(p)


def act_win_player(t):
    """Spieler gewinnt: gequaeltes Grinsen, verkrampft, Zittern, Augen zucken (2 s)."""
    hold = P(body=dict(rot=(-0.07, 0.05, 0), loc=(0, 0, -0.025), scale=(1.0, 1.0, 0.98)),
             head=dict(rot=(-0.05, 0.22, 0.05), loc=(0, 0, -0.015)), jaw=dict(rot=(0.02, 0, 0)),
             arm_r=dict(rot=(0.45, 0.25, 0.2)), fore_r=dict(rot=(1.35, 0, 0.6)), hand_r=dict(rot=(0.3, 0, 0.3)),
             arm_l=dict(rot=(0.45, -0.25, -0.2)), fore_l=dict(rot=(1.35, 0, -0.6)), hand_l=dict(rot=(0.3, 0, -0.3)))
    p = track(t, [(0.0, READY), (0.2, hold), (0.85, hold), (1.0, READY)])
    env = smooth(t / 0.2) * smooth((1 - t) / 0.15)
    sh = math.sin(TAU * 22 * t)
    add(p, 'body', rot=(0, 0.015 * sh * env, 0.01 * sh * env))
    add(p, 'head', rot=(0.02 * math.sin(TAU * 17 * t) * env, 0, 0))
    add(p, 'hand_r', rot=(0.1 * sh * env, 0, 0))
    add(p, 'hand_l', rot=(-0.1 * sh * env, 0, 0))
    tr = twitch(t, (0.3, 0.38, 0.46, 0.62, 0.7), 0.05)
    tl = twitch(t, (0.52, 0.78), 0.06)
    p['eye_r'] = {'scale': (1, 1, (1 - 0.8 * tr) * (1 - 0.15 * env))}
    p['eye_l'] = {'scale': (1.1, 1.1, (1.1 - 0.7 * tl))}
    return with_base(p)


def act_lose_player(t):
    """Spieler verliert: Freudenzappeln mit Armen hoch, Huepfen, Lachen (2 s)."""
    up = P(arm_r=dict(rot=(0.3, -2.3, 0.0)), fore_r=dict(rot=(0.2, -0.4, 0)),
           arm_l=dict(rot=(0.3, 2.3, 0.0)), fore_l=dict(rot=(0.2, 0.4, 0)),
           head=dict(rot=(0.2, 0, 0)), jaw=dict(rot=(-0.3, 0, 0)), body=dict(rot=(0.06, 0, 0)))
    p = track(t, [(0.0, READY), (0.15, up), (0.85, up), (1.0, READY)])
    env = smooth(t / 0.15) * smooth((1 - t) / 0.15)
    a = TAU * 4 * t
    hop = abs(math.sin(a))
    add(p, 'body', loc=(0, 0, 0.045 * hop * env), rot=(0, 0.08 * math.sin(a) * env, 0.12 * math.sin(a / 2) * env),
        scale=(1 + 0.03 * (1 - hop) * env, 1 + 0.03 * (1 - hop) * env, 1 - 0.03 * (1 - hop) * env))
    add(p, 'arm_r', rot=(0, 0.35 * math.sin(a * 1.5) * env, 0))
    add(p, 'arm_l', rot=(0, 0.35 * math.sin(a * 1.5 + 1.0) * env, 0))
    add(p, 'fore_r', rot=(0, -0.4 * math.sin(a * 1.5 + 0.5) * env, 0))
    add(p, 'fore_l', rot=(0, 0.4 * math.sin(a * 1.5 + 1.5) * env, 0))
    add(p, 'jaw', rot=(-0.12 * abs(math.sin(TAU * 7 * t)) * env, 0, 0))
    add(p, 'head', rot=(0, 0.12 * math.sin(a) * env, 0.1 * math.sin(a / 2 + 0.5) * env))
    add(p, 'leg_r', rot=(0.25 * max(0.0, math.sin(a)) * env, 0, 0))
    add(p, 'leg_l', rot=(0.25 * max(0.0, -math.sin(a)) * env, 0, 0))
    e = 1 + 0.2 * env
    p['eye_r'] = {'scale': (e, e, e)}
    p['eye_l'] = {'scale': (e, e, e * (1 - 0.5 * twitch(t, (0.45,), 0.06)))}
    return with_base(p)


DEALER_ACTIONS = {
    'idle': (act_idle, 48),
    'deal': (act_deal, 24),
    'spin': (act_spin, 29),
    'win_player': (act_win_player, 48),
    'lose_player': (act_lose_player, 48),
}


# ======================================================================== Requisiten

def card_shoe():
    """Kartenschlitten: Holzkasten mit schraeger Rampe vorn, Kartenstapel, Andrueckklotz."""
    mb = K.MB()
    L, Wd = 0.30, 0.13
    # Seitenwaende als Prismen (Profil: hinten hoch, vorn flach), Boden
    prof = [(-L / 2, 0.0), (L / 2, 0.0), (L / 2, 0.035), (L / 2 - 0.06, 0.05), (-L / 2, 0.13)]
    for s in (-1, 1):
        x0 = s * (Wd / 2) - (0.012 if s > 0 else 0.0)
        W.prism(mb, [(x0, y, z) for y, z in prof], (0.012, 0, 0), 'wood_dark')
    box(mb, (0, 0, 0.006), (Wd, L, 0.012), 'wood_dark', bevel=0)
    box(mb, (0, -L / 2 + 0.006, 0.065), (Wd, 0.012, 0.13), 'wood_dark', bevel=0)     # Rueckwand
    # Kartenstapel (schraeg), Kanten weiss, Rueckseiten teal
    Mk = Matrix.Translation((0, -0.02, 0.065)) @ Matrix.Rotation(-0.45, 4, 'X')
    KK.box_m(mb, Mk, (Wd - 0.03, 0.16, 0.07), 'white', 4, bevel=0)
    KK.box_m(mb, Mk, (Wd - 0.03, 0.004, 0.07), 'teal', 3, bevel=0, offset=(0, 0.081, 0))
    KK.box_m(mb, Mk, (Wd - 0.032, 0.05, 0.04), 'black', 3, bevel=0, offset=(0, -0.1, 0.0))  # Andrueckklotz
    # oberste Karte guckt aus dem Schlitz
    Mt = Matrix.Translation((0, L / 2 - 0.035, 0.03)) @ Matrix.Rotation(-0.25, 4, 'X')
    KK.box_m(mb, Mt, (0.064, 0.09, 0.003), 'teal', 3, bevel=0)
    KK.box_m(mb, Mt, (0.054, 0.08, 0.002), 'brass', 3, bevel=0, offset=(0, 0, 0.002))
    box(mb, (0, L / 2 - 0.005, 0.02), (Wd + 0.004, 0.01, 0.04), 'brass', bevel=0)      # Messingkante
    return mb


def espresso_stack():
    """Wackeliger Turm aus fuenf Espressobechern auf Untertassen, daneben zwei einzelne."""
    mb = K.MB()
    rng = random.Random(4)
    prof_cup = [(0.0, 0.0), (0.022, 0.0), (0.028, 0.012), (0.032, 0.05), (0.026, 0.05), (0.0, 0.045)]
    prof_sau = [(0.0, 0.0), (0.035, 0.0), (0.055, 0.008), (0.05, 0.012), (0.0, 0.006)]
    z = 0.0
    x, y = 0.0, 0.0
    for k in range(5):
        M = Matrix.Translation((x, y, z)) @ Matrix.Rotation(rng.uniform(-0.06, 0.06), 4, 'X')
        W.lathe(mb, M, prof_sau, 8, C('white', 4))
        Mc = M @ Matrix.Translation((0, 0, 0.01))
        W.lathe(mb, Mc, prof_cup, 8, [C('white', 5), C('white', 5), C('white', 4), C('white', 5), C('coffee')])
        z += 0.058
        x += rng.uniform(-0.008, 0.008)
        y += rng.uniform(-0.008, 0.008)
    for (cx, cy, rz) in ((0.11, 0.03, 0.0), (0.075, -0.09, 0.0)):
        M = Matrix.Translation((cx, cy, rz))
        W.lathe(mb, M, prof_cup, 8, [C('white', 5), C('white', 5), C('white', 4), C('white', 5), C('coffee')])
    return mb


def energy_cans():
    """Drei zerdrueckte Dosen ohne Marke: eine steht zerknautscht, zwei liegen."""
    mb = K.MB()
    rng = random.Random(9)
    specs = [((0.0, 0.0, 0.0), 0.0, 0.0, 'plastic_green', 'black'),
             ((0.11, 0.05, 0.03), 1.5708, 0.6, 'blue', 'signal'),
             ((-0.08, 0.09, 0.03), 1.5708, -0.9, 'orange', 'black')]
    for (pos, lie, yaw, col, band) in specs:
        M = Matrix.Translation(pos) @ Matrix.Rotation(yaw, 4, 'Z') @ Matrix.Rotation(lie, 4, 'X')
        if lie:
            M = M @ Matrix.Translation((0, 0, -0.06))
        h = 0.10 if not lie else 0.12
        r = 0.033
        rings = []
        n = 4
        for i in range(n + 1):
            zz = h * i / n
            squish = 1.0 - (0.45 if i in (1, 2) else 0.0) * rng.uniform(0.5, 1.0)
            rings.append((r * squish, zz))
        prof = [(0.0, 0.0)] + rings + [(0.0, h - 0.004)]
        cells = []
        for i in range(len(prof) - 1):
            if i == 0 or i == len(prof) - 2:
                cells.append(C('chrome'))
            elif i == 3:
                cells.append(C(band))
            else:
                cells.append(C(col))
        W.lathe(mb, M, prof, 8, cells, phase=rng.uniform(0, 1))
    return mb


PROPS = [
    ('dealer_card_shoe', card_shoe, 'Kartenschlitten 0,30 x 0,13 m, Front (Kartenschlitz) +Y.'),
    ('dealer_espresso_stack', espresso_stack, 'Turm aus 5 Espressobechern mit Untertassen + 2 einzelne Becher.'),
    ('dealer_energy_cans', energy_cans, 'Drei zerdrueckte Energydrink-Dosen ohne Marke (eine steht, zwei liegen).'),
]


# ======================================================================== Bau, Export, Manifest

PREVIEW_POSES = [('rest', None, 0), ('idle', 'idle', 18), ('deal', 'deal', 11), ('spin', 'spin', 9),
                 ('win_player', 'win_player', 24), ('lose_player', 'lose_player', 20)]


def main():
    os.makedirs(TMP, exist_ok=True)
    panels, reports = [], []
    parts = dealer_parts()
    r, arm, objs = MK.build_rigged('dealer', DEALER_BONES, parts, DEALER_ACTIONS,
                                   empties=[('grip_r', tuple(GRIP_R), (0, 0, 0)),
                                            ('head_top', (0, 0, 1.70), (0, 0, 0))],
                                   budget=BUDGET_FIG)
    for en, bone in (('grip_r', 'hand_r'), ('head_top', 'head')):
        KK.attach(bpy.data.objects[en], arm, bone)
    path = os.path.join(OUT, 'dealer.glb')
    KK.export([arm] + objs + [bpy.data.objects['grip_r'], bpy.data.objects['head_top']], path, animations=True)
    r['glb'] = KK.verify_glb(path)
    r['glb'].pop('nodes', None)
    r['action_frames'] = {k: v[1] for k, v in DEALER_ACTIONS.items()}
    reports.append(r)
    for label, act, frame in PREVIEW_POSES:
        if act:
            KK.set_pose_from_action(arm, bpy.data.actions[act], frame)
        else:
            KK.set_pose_from_action(arm, bpy.data.actions['idle'], 1)
        p = os.path.join(TMP, 'd_%02d.png' % len(panels))
        title = label if act else 'dealer (%d tris)' % r['tris']
        panels.append(MK.render_panel(p, (0, 0.05, 0.9), 2.1, title, yaw=150, elev=12))
    KK.set_pose_from_action(arm, bpy.data.actions['idle'], 1)
    panels.append(MK.render_panel(os.path.join(TMP, 'd_face.png'), (0, 0.1, 1.45), 0.7, 'Gesicht',
                                  yaw=165, elev=6))
    panels.append(MK.render_panel(os.path.join(TMP, 'd_tag.png'), (-0.12, 0.3, 1.06), 0.3, None,
                                  yaw=180, elev=0))
    for name, fn, note in PROPS:
        rp, _, _ = MK.build_rigged(name, None, [(name, fn(), None, None)], None, budget=BUDGET_PROP)
        rp['note'] = note
        reports.append(rp)
        panels.append(MK.render_panel(os.path.join(TMP, name + '.png'), (0, 0, 0.1), 0.45,
                                      '%s (%d)' % (name, rp['tris']), yaw=150, elev=25))
    write_manifest(reports)
    KK.grid_images(panels, os.path.join(ART, 'preview_dealer.png'), cols=4, max_width=2400)
    for x in reports:
        print('REPORT', x['name'], json.dumps({k: x.get(k) for k in ('tris', 'size_xyz', 'min_xyz', 'max_xyz',
                                                                     'part_tris', 'actions', 'glb')}))


NOTES = {
    'dealer': {
        'notes': 'Kasino-Dealer "Risk Officer". Starre Teile an Bones, alle Bones in Ruhe entlang +Y (Blender), '
                 'Rotationen welt-ausgerichtet. Ursprung zwischen den Fuessen, Front +Y (Godot -Z). '
                 'Hoehe ~1,70 m. Actions bei 24 fps: idle (Loop 2 s), deal (1 s), spin (1,2 s), '
                 'win_player (2 s, gequaeltes Grinsen), lose_player (2 s, Freudenzappeln); alle One-Shots '
                 'beginnen und enden in der Tisch-Grundhaltung von idle. card (Spielkarte) nur in deal, '
                 'ball (Roulettekugel) nur in spin sichtbar (sonst Scale 0,001; in der Ruhepose ohne '
                 'Animation sichtbar -> idle abspielen). grip_r haengt an hand_r, head_top am Kopf.',
        'bones': ['root'] + [b[0] for b in DEALER_BONES],
    },
}


def write_manifest(reports):
    p = os.path.join(OUT, 'manifest.json')
    data = {'generated_by': 'scripts/blender/dealer_kit.py', 'license': 'CC0',
            'coords': 'Werte in Blender-Koordinaten (Z oben, Front +Y); Godot = (x, z, -y). '
                      'Ursprung unten mittig, Blick +Y (Godot -Z).',
            'models': {}}
    for r in reports:
        n = r['name']
        m = {k: r.get(k) for k in ('tris', 'size_xyz', 'min_xyz', 'max_xyz', 'empties', 'actions',
                                   'action_frames', 'pivots') if r.get(k)}
        m['budget'] = r['budget']
        if r.get('note'):
            m['notes'] = r['note']
        m.update(NOTES.get(n, {}))
        data['models'][n] = m
    with open(p, 'w', encoding='utf-8') as fh:
        json.dump(data, fh, indent=1, ensure_ascii=False)
    return p


if __name__ == '__main__':
    main()
    print('DONE')
