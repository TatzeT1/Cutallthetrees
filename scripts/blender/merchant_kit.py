"""Cut All the Trees – Haendler-Kit: Haendler-Figur und Shop-Bude (CC0, eigene Geometrie).

Aufruf (headless, eigener Prozess):
    blender -b --factory-startup -P scripts/blender/merchant_kit.py -- [assets/models/merchant] [docs/art]

Modelle (Ordner assets/models/merchant/, Details in manifest.json):
merchant          Haendler, ~1,7 m mit Hut. Kleiner runder Typ: viel zu grosser Strohhut (mit vergessenem
                  Preisschild), Sonnenbrille auf der Stirn, Hawaiihemd unter der Warnweste, Bauchtasche,
                  Klemmbrett, Kugelschreiber hinterm Ohr, Socken in Sandalen, breites Verkaeufer-Grinsen.
                  Starre Teile an Bones (wie das restliche Kit, keine Skinning-Gewichte). Kiefer-Bone "jaw"
                  fuer das Sprechen. Bones "bills" (Geldscheine auf dem Klemmbrett) und "bubble"
                  (Schlafblase) sind ausser in count_money bzw. sleep_standing auf 0,001 skaliert.
                  Actions: idle, wave, talk, point_at_goods, weigh, take_logs, count_money, thumbs_up,
                  shrug, sleep_standing.
merchant_shop     Shop-Bude 4,9 x 3,6 m: Theke, Werkzeugregal mit Platzhalter-Waren und Preisschildern ohne
                  Text, Lochwand, Fahrzeug-Prospekt-Staender, Kuehltruhe (Flaschen, Stangen), Waage,
                  Kasse mit Schublade, Thekenglocke, Markise, Lichterkette.
                  Actions: idle, open_till, ring, weigh.
                  Empties: merchant_spot, customer_spot, scale_plate, counter_drop, camera_shop.
                  Kollision: Empties col_* (Anzeige CUBE, Scale = halbe Ausdehnung, nur um Z gedreht).
merchant_shop_far Fern-Variante (Kloetze).

Konventionen wie kahl_kit/werk_common: Meter, Blender Z-up (glTF Y-up), Front = +Y (wird in Godot -Z),
Ursprung unten mittig, gemeinsame 256er-Palette build_palette.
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
K, KK, C, box = W.K, W.KK, W.C, W.box

_ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
_POS = [a for a in _ARGS if '=' not in a]
OUT = os.path.abspath(_POS[0]) if len(_POS) > 0 else os.path.join(ROOT, 'assets', 'models', 'merchant')
ART = os.path.abspath(_POS[1]) if len(_POS) > 1 else os.path.join(ROOT, 'docs', 'art')
TMP = os.path.join(ROOT, 'build', 'tmp_merchant')
TAU = 2 * math.pi
FPS = 24
BUDGET_FIG = 6000
BUDGET_SHOP = 5000
BUDGET_FAR = 500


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


def smooth(t):
    return W.smooth(t)


# ======================================================================== Pose-Werkzeug

ZERO = {'rot': (0, 0, 0), 'loc': (0, 0, 0), 'scale': (1, 1, 1)}


def blend_pose(a, b, s):
    out = {}
    for bone in set(a) | set(b):
        pa, pb = a.get(bone, {}), b.get(bone, {})
        d = {}
        for ch in ('rot', 'loc', 'scale'):
            va = pa.get(ch, ZERO[ch])
            vb = pb.get(ch, ZERO[ch])
            d[ch] = tuple(x + (y - x) * s for x, y in zip(va, vb))
        out[bone] = d
    return out


def track(t, keys):
    """keys: [(t0, pose), (t1, pose), ...] -> weich (smoothstep) interpolierte Pose bei t."""
    if t <= keys[0][0]:
        return keys[0][1]
    for (t0, p0), (t1, p1) in zip(keys, keys[1:]):
        if t <= t1:
            return blend_pose(p0, p1, smooth((t - t0) / max(1e-6, t1 - t0)))
    return keys[-1][1]


def add(pose, bone, rot=None, loc=None, scale=None):
    """Addiert rot/loc auf eine vorhandene Pose (scale wird multipliziert)."""
    p = pose.setdefault(bone, {})
    if rot is not None:
        p['rot'] = tuple(x + y for x, y in zip(p.get('rot', (0, 0, 0)), rot))
    if loc is not None:
        p['loc'] = tuple(x + y for x, y in zip(p.get('loc', (0, 0, 0)), loc))
    if scale is not None:
        p['scale'] = tuple(x * y for x, y in zip(p.get('scale', (1, 1, 1)), scale))
    return pose


def P(**bones):
    """P(arm_r=dict(rot=(..))) -> Pose-dict."""
    return {k: dict(v) for k, v in bones.items()}


# ======================================================================== Haendler-Figur

SHOULDER_R = Vector((0.30, 0.0, 1.02))
ELBOW_R = Vector((0.42, 0.03, 0.83))
WRIST_R = Vector((0.45, 0.10, 0.65))
SHOULDER_L = Vector((-0.30, 0.0, 1.02))
ELBOW_L = Vector((-0.43, 0.02, 0.83))
WRIST_L = Vector((-0.34, 0.30, 0.86))
HEAD_C = Vector((0.0, 0.02, 1.26))
HEAD_R = (0.25, 0.23, 0.24)
BELLY_C = Vector((0.0, 0.03, 0.80))
BELLY_R = (0.33, 0.30, 0.36)
HAT_PIVOT = Vector((0.0, -0.02, 1.47))
HAT_TILT = 0.24
NOSE_TIP = Vector((0.0, 0.32, 1.25))


def _shirt_cell(n):
    """Hawaiihemd: tuerkis mit Bluetenflecken (deterministisch aus der Flaechennormale)."""
    h = int(round(n.x * 97)) * 7 + int(round(n.y * 89)) * 13 + int(round(n.z * 83)) * 31
    r = random.Random(h).random()
    if r < 0.14:
        return C('pink')
    if r < 0.24:
        return C('road_yellow')
    if r < 0.30:
        return C('white', 4)
    return C('turq', 4 if n.z > 0.5 else 3)


def _belly_cell(n):
    if n.z < -0.55:
        return C('cardboard')                    # Hosenboden (Shorts)
    opening = 0.18 + 0.30 * max(0.0, n.z + 0.2)  # V-Ausschnitt der Weste wird nach oben breiter
    if n.y > 0.35 and abs(n.x) < opening:
        return _shirt_cell(n)
    if abs(n.z + 0.05) < 0.09 or abs(n.z + 0.38) < 0.08:
        return C('chrome')                       # Reflexstreifen
    return C('signal', 4 if n.z > 0.55 else 3)


def _head_cell(n):
    x, z = n.x, n.z
    if n.y > 0.4 and abs(x) < 0.62:
        upper = -0.16 + 0.55 * x * x            # breites Grinsen: Mundwinkel ziehen nach oben
        lower = -0.62 + 0.75 * x * x
        if lower < z < upper:
            if z > upper - 0.09:
                return C('white', 4)            # obere Zahnreihe
            return C('char')                    # Mundhoehle
    return C('skin', 4 if n.z > 0.5 else 3)


def merchant_parts():
    parts = []
    # ------------------------------------------------------------ Rumpf (body)
    mb = K.MB()
    ell(mb, BELLY_C, BELLY_R, _belly_cell, sub=3)
    # Hemdkragen-Spitzen auf der Brust
    for s in (-1, 1):
        W.prism(mb, [(s * 0.015, 0.255, 1.075), (s * 0.15, 0.235, 1.09), (s * 0.06, 0.27, 0.975)],
                (0, 0.02, 0.0), 'turq', 4)
    # Bauchtasche mit Gurt
    box(mb, (0.0, 0.305, 0.60), (0.30, 0.10, 0.15), 'purple', bevel=0.35)
    box(mb, (0.0, 0.357, 0.635), (0.25, 0.01, 0.018), 'pink', bevel=0)
    box(mb, (0.10, 0.362, 0.635), (0.03, 0.012, 0.05), 'chrome', bevel=0)
    rx, ry, zc = BELLY_R[0] * 0.84 + 0.012, BELLY_R[1] * 0.84 + 0.012, 0.60
    pts = [(BELLY_C.x + math.cos(a) * rx, BELLY_C.y + math.sin(a) * ry, zc)
           for a in [TAU * (k + 0.5) / 10 for k in range(10)]]
    for k in range(10):
        a, b = pts[k], pts[(k + 1) % 10]
        if a[1] > 0.2 and b[1] > 0.2:
            continue                             # vorn sitzt die Tasche
        W.beam(mb, a, b, 0.03, 0.012, 'black', x_hint=(0, 0, 1))
    # Shorts-Beine
    for s in (-1, 1):
        tube(mb, [(s * 0.14, 0.02, 0.58), (s * 0.15, 0.02, 0.40)], [0.13, 0.12], 8, 'cardboard', 3)
        box(mb, (s * 0.26, 0.04, 0.47), (0.02, 0.10, 0.08), 'cardboard_dark', bevel=0)  # Cargotasche
    parts.append(('merchant_body', mb, (0, 0, 0.5), 'body'))

    # ------------------------------------------------------------ Beine
    for s, bn in ((1, 'leg_r'), (-1, 'leg_l')):
        lm = K.MB()
        x = s * 0.14
        tube(lm, [(x, 0.02, 0.42), (x, 0.03, 0.17)], [0.055, 0.05], 8, 'skin', 3)
        tube(lm, [(x, 0.03, 0.19), (x, 0.03, 0.06)], [0.058, 0.056], 8, 'white', 4)     # Socken
        ell(lm, (x, 0.07, 0.06), (0.065, 0.12, 0.05), C('white', 4), sub=1)
        box(lm, (x, 0.08, 0.012), (0.15, 0.28, 0.025), 'wood_dark', bevel=0)            # Sandale
        box(lm, (x, 0.13, 0.065), (0.14, 0.04, 0.03), 'wood_dark', bevel=0)             # Riemen
        box(lm, (x, 0.0, 0.07), (0.14, 0.03, 0.03), 'wood_dark', bevel=0)
        parts.append(('merchant_' + bn, lm, (x, 0.02, 0.45), bn))

    # ------------------------------------------------------------ Kopf
    hm = K.MB()
    ell(hm, HEAD_C, HEAD_R, _head_cell, sub=3)
    ell(hm, (0.0, 0.27, 1.265), (0.065, 0.06, 0.058), C('skin', 2), sub=2)              # Knollnase
    ell(hm, (0.0, 0.245, 1.205), (0.11, 0.035, 0.022), C('wood_dark'), sub=1, smooth=False)  # Schnauzer
    for s in (-1, 1):
        ell(hm, (s * 0.09, 0.205, 1.335), (0.05, 0.04, 0.058), C('white', 4), sub=1)    # Augen
        ell(hm, (s * 0.085, 0.24, 1.33), (0.022, 0.012, 0.026), C('black'), sub=0, smooth=False)     # Pupillen
        box(hm, (s * 0.10, 0.215, 1.405), (0.09, 0.025, 0.022), 'wood_dark', bevel=0,
            rot=0.0)                                                                       # Augenbrauen
        ell(hm, (s * 0.25, 0.0, 1.27), (0.035, 0.055, 0.065), C('skin', 2), sub=0, smooth=False)      # Ohren
        ell(hm, (s * 0.14, 0.17, 1.24), (0.05, 0.03, 0.035), C('coral', 5), sub=1)      # Pausbacken
    # Sonnenbrille auf der Stirn (Rahmen pink, Glaeser schwarz)
    for s in (-1, 1):
        ell(hm, (s * 0.075, 0.205, 1.455), (0.058, 0.02, 0.04), C('black'), sub=1, tilt=-0.5, smooth=False)
        W.beam(hm, (s * 0.13, 0.19, 1.46), (s * 0.235, 0.02, 1.43), 0.012, 0.012, 'pink')
    W.beam(hm, (-0.03, 0.218, 1.462), (0.03, 0.218, 1.462), 0.02, 0.012, 'pink')
    # Haarbueschel hinten unter dem Hut
    ell(hm, (0.0, -0.15, 1.33), (0.2, 0.1, 0.09), C('wood_dark'), sub=0, smooth=False)
    for s in (-1, 1):
        ell(hm, (s * 0.21, -0.07, 1.35), (0.06, 0.07, 0.07), C('wood_dark'), sub=0, smooth=False)
    # Kugelschreiber hinterm rechten Ohr
    W.cylinder(hm, (0.27, -0.07, 1.37), (0.275, 0.11, 1.31), 0.011, 6, 'blue')
    W.cylinder(hm, (0.275, 0.11, 1.31), (0.276, 0.135, 1.302), 0.011, 6, 'chrome', r2=0.002)
    W.beam(hm, (0.282, -0.05, 1.372), (0.282, 0.01, 1.355), 0.004, 0.008, 'chrome')
    parts.append(('merchant_head', hm, (0, 0, 1.08), 'head'))

    # ------------------------------------------------------------ Kiefer (Kinn + Unterlippe)
    jm = K.MB()

    def chin_cell(n):
        if n.z > 0.55 and n.y > 0.1:
            return C('white', 4)                 # untere Zahnreihe
        return C('skin', 3)
    ell(jm, (0.0, 0.135, 1.115), (0.15, 0.11, 0.075), chin_cell, sub=2)
    parts.append(('merchant_jaw', jm, (0, 0.03, 1.2), 'jaw'))

    # ------------------------------------------------------------ Strohhut (viel zu gross)
    tm = K.MB()
    M = Matrix.Translation(HAT_PIVOT) @ Matrix.Rotation(HAT_TILT, 4, 'X')
    prof = [(0.0, -0.005), (0.50, -0.03), (0.57, -0.065), (0.555, -0.035), (0.50, -0.005), (0.215, 0.03),
            (0.22, 0.095), (0.205, 0.20), (0.15, 0.265), (0.0, 0.28)]
    cells = [C('straw', 1), C('barley', 2), C('barley', 3), C('straw', 3), C('straw', 4), C('ribbon'),
             C('straw', 3), C('straw', 4), C('straw', 5)]
    W.lathe(tm, M, prof, 16, cells)
    # vergessenes Preisschild an der Krempe (ohne Text)
    tag_a = M @ Vector((0.43, 0.25, -0.02))
    tag_b = tag_a + Vector((0.02, 0.0, -0.12))
    W.beam(tm, tag_a, tag_b, 0.004, 0.004, 'white')
    box(tm, tuple(tag_b + Vector((0, 0, -0.035))), (0.06, 0.008, 0.075), 'white', 4, bevel=0, rot=0.3)
    box(tm, tuple(tag_b + Vector((0.0, 0.0, -0.01))), (0.012, 0.012, 0.012), 'red', bevel=0)
    parts.append(('merchant_hat', tm, tuple(HAT_PIVOT), 'hat'))

    # ------------------------------------------------------------ Arme
    for side in ('r', 'l'):
        s = 1 if side == 'r' else -1
        sh, el, wr = (SHOULDER_R, ELBOW_R, WRIST_R) if side == 'r' else (SHOULDER_L, ELBOW_L, WRIST_L)
        um = K.MB()
        mid = sh.lerp(el, 0.55)
        n0 = len(um.f)
        K.add_tube(um, [sh, mid], [0.085, 0.08], 8, lambda k, i: C('turq', 4), cap_start_cell=C('turq', 4))
        for j in range(n0, len(um.f)):
            idx, _, sm = um.f[j]
            um.f[j] = (idx, _shirt_cell(um.normal(idx) + Vector((0, 0, 0.1 * j))), sm)
        ell(um, tuple(mid), (0.082, 0.082, 0.03), C('turq', 2), sub=1, smooth=False)    # Aermelsaum
        tube(um, [mid, el], [0.05, 0.048], 8, 'skin', 3, cap=False)
        ell(um, tuple(el), (0.05, 0.05, 0.05), C('skin', 3), sub=1)
        parts.append(('merchant_arm_' + side, um, tuple(sh), 'arm_' + side))
        fm = K.MB()
        tube(fm, [el, wr], [0.048, 0.042], 8, 'skin', 3, cap=False)
        W.beam(fm, el.lerp(wr, 0.75), el.lerp(wr, 0.85), 0.1, 0.1, 'gold', x_hint=(1, 0, 0))  # Armbanduhr (gold)
        parts.append(('merchant_fore_' + side, fm, tuple(el), 'fore_' + side))
    # rechte Hand: Faust mit Daumen nach vorn, Zeigefinger
    rh = K.MB()
    hc = WRIST_R + Vector((0.005, 0.02, -0.065))
    ell(rh, tuple(hc), (0.055, 0.06, 0.07), C('skin', 3), sub=1)
    W.cylinder(rh, hc + Vector((-0.02, 0.04, 0.02)), hc + Vector((-0.03, 0.10, 0.045)), 0.02, 6, 'skin', 3)  # Daumen
    W.cylinder(rh, hc + Vector((-0.01, 0.03, -0.05)), hc + Vector((-0.01, 0.06, -0.11)), 0.017, 6, 'skin', 3)
    W.beam(rh, hc + Vector((0.035, 0.0, -0.02)), hc + Vector((0.04, 0.0, 0.02)), 0.02, 0.02, 'gold')  # Siegelring
    parts.append(('merchant_hand_r', rh, tuple(WRIST_R), 'hand_r'))
    # linke Hand mit Klemmbrett
    lh = K.MB()
    hcl = WRIST_L + Vector((0.03, 0.06, 0.0))
    ell(lh, tuple(hcl), (0.06, 0.07, 0.055), C('skin', 3), sub=1)
    W.cylinder(lh, hcl + Vector((0.03, 0.03, 0.02)), hcl + Vector((0.06, 0.08, 0.05)), 0.02, 6, 'skin', 3)
    MB_ = clipboard_matrix()
    KK.box_m(lh, MB_, (0.24, 0.018, 0.32), 'wood_light', 3, bevel=0)
    KK.box_m(lh, MB_, (0.2, 0.004, 0.25), 'paper', 3, bevel=0, offset=(0, 0.011, -0.015))
    for k in range(5):
        KK.box_m(lh, MB_, (0.14 - 0.02 * (k % 2), 0.002, 0.012), 'ash', 3, bevel=0,
                 offset=(-0.02 + 0.01 * (k % 2), 0.0135, 0.06 - k * 0.045))
    KK.box_m(lh, MB_, (0.04, 0.002, 0.03), 'red', 3, bevel=0, offset=(0.06, 0.0135, -0.12))   # Unterschriftsfeld
    KK.box_m(lh, MB_, (0.1, 0.025, 0.04), 'chrome', 3, bevel=0, offset=(0, 0.01, 0.15))       # Klemme
    parts.append(('merchant_hand_l', lh, tuple(WRIST_L), 'hand_l'))
    # Geldscheine auf dem Klemmbrett (nur in count_money sichtbar)
    bm = K.MB()
    for k in range(4):
        Mk = MB_ @ Matrix.Translation((-0.01 + 0.012 * k, 0.018 + 0.004 * k, -0.02 - 0.01 * k)) @ \
            Matrix.Rotation(0.18 * (k - 1.5), 4, 'Y')
        KK.box_m(bm, Mk, (0.16, 0.003, 0.08), 'plastic_green', 3 if k % 2 else 4, bevel=0)
        KK.box_m(bm, Mk, (0.04, 0.003, 0.04), 'plastic_dark', 3, bevel=0, offset=(0, 0.0015, 0))
    parts.append(('merchant_bills', bm, tuple(MB_.translation), 'bills'))
    # Schlafblase an der Nase (nur in sleep_standing sichtbar)
    sm = K.MB()
    ell(sm, tuple(NOSE_TIP + Vector((0, 0.05, -0.005))), (0.05, 0.05, 0.05), C('ice'), sub=1)
    parts.append(('merchant_bubble', sm, tuple(NOSE_TIP), 'bubble'))
    return parts


def clipboard_matrix():
    """Klemmbrett in der linken Hand: aufrecht vor dem Bauch, nach hinten geneigt."""
    c = WRIST_L + Vector((0.12, 0.12, 0.03))
    return Matrix.Translation(c) @ Matrix.Rotation(-0.25, 4, 'Z') @ Matrix.Rotation(-0.35, 4, 'X')


MERCHANT_BONES = [
    ('body', (0, 0, 0.5), 'root'),
    ('head', (0, 0, 1.08), 'body'),
    ('jaw', (0, 0.03, 1.2), 'head'),
    ('hat', tuple(HAT_PIVOT), 'head'),
    ('bubble', tuple(NOSE_TIP), 'head'),
    ('arm_r', tuple(SHOULDER_R), 'body'),
    ('fore_r', tuple(ELBOW_R), 'arm_r'),
    ('hand_r', tuple(WRIST_R), 'fore_r'),
    ('arm_l', tuple(SHOULDER_L), 'body'),
    ('fore_l', tuple(ELBOW_L), 'arm_l'),
    ('hand_l', tuple(WRIST_L), 'fore_l'),
    ('bills', None, 'hand_l'),   # Pivot = Klemmbrett-Mitte (wird unten gesetzt)
    ('leg_r', (0.14, 0.02, 0.45), 'root'),
    ('leg_l', (-0.14, 0.02, 0.45), 'root'),
]

HIDE = (0.001, 0.001, 0.001)


def base_pose():
    return {'bills': {'scale': HIDE}, 'bubble': {'scale': HIDE}}


def with_base(pose):
    out = base_pose()
    for k, v in pose.items():
        out.setdefault(k, {}).update(v)
    return out


def act_idle(t):
    a = TAU * t
    p = {}
    add(p, 'body', rot=(0.035 * math.sin(a), 0.03 * math.sin(a + 1.0), 0.04 * math.sin(a)),
        loc=(0, 0, 0.012 * (0.5 + 0.5 * math.sin(2 * a))))
    add(p, 'head', rot=(-0.03 * math.sin(a), -0.04 * math.sin(a + 1.0), -0.03 * math.sin(a + 0.5)))
    add(p, 'hat', rot=(0.03 * math.sin(a - 0.8), 0.02 * math.sin(a - 0.3), 0))
    add(p, 'arm_r', rot=(0.05 * math.sin(a + 0.7), 0, 0))
    add(p, 'arm_l', rot=(0.03 * math.sin(a + 0.7), 0, 0))
    add(p, 'jaw', rot=(-0.02 - 0.02 * math.sin(2 * a), 0, 0))
    for leg, ph in (('leg_r', 0.0), ('leg_l', math.pi)):
        add(p, leg, rot=(0.03 * math.sin(a + ph), 0, 0))
    return with_base(p)


def act_wave(t):
    up = P(arm_r=dict(rot=(0.25, -1.85, 0.0)), fore_r=dict(rot=(0.2, -0.35, 0.0)),
           head=dict(rot=(0.08, -0.12, 0.1)), body=dict(rot=(0, -0.05, 0.08)), jaw=dict(rot=(-0.18, 0, 0)),
           hat=dict(rot=(0.05, 0, 0)))
    p = track(t, [(0.0, {}), (0.18, up), (0.82, up), (1.0, {})])
    env = smooth(t / 0.18) * smooth((1 - t) / 0.18)
    w = math.sin(TAU * 3 * t)
    add(p, 'fore_r', rot=(0, 0.45 * w * env, 0))
    add(p, 'hand_r', rot=(0, 0.25 * w * env, 0))
    add(p, 'body', loc=(0, 0, 0.012 * abs(w) * env))
    return with_base(p)


def act_talk(t):
    a = TAU * t
    # unregelmaessiges Plappern: Summe zweier Frequenzen, nur oeffnen (nie ueber geschlossen hinaus)
    o = max(0.0, 0.55 * math.sin(a * 7) + 0.35 * math.sin(a * 11 + 1.3) + 0.25)
    p = {}
    add(p, 'jaw', rot=(-0.32 * min(1.0, o), 0, 0))
    add(p, 'head', rot=(-0.06 * math.sin(a * 2), 0.07 * math.sin(a * 3 + 0.4), 0.08 * math.sin(a)))
    add(p, 'hat', rot=(0.04 * math.sin(a * 2 - 0.6), 0, 0))
    add(p, 'body', rot=(-0.04 + 0.02 * math.sin(a * 2), 0, 0.05 * math.sin(a)), loc=(0, 0, 0.008 * math.sin(a * 4)))
    # Verkaeufer-Gestik mit der rechten Hand
    add(p, 'arm_r', rot=(0.55 + 0.15 * math.sin(a * 2), 0.1 * math.sin(a * 2 + 1), 0.25))
    add(p, 'fore_r', rot=(0.9 + 0.25 * math.sin(a * 4), 0, 0.2 * math.sin(a * 2)))
    add(p, 'hand_r', rot=(0.2 * math.sin(a * 4 + 0.5), 0, 0))
    add(p, 'arm_l', rot=(0.05 * math.sin(a * 2), 0, 0))
    return with_base(p)


def act_point(t):
    point = P(body=dict(rot=(0, 0, -0.55)), head=dict(rot=(0.05, -0.08, 0.55)),
              arm_r=dict(rot=(-0.35, -1.45, -0.2)), fore_r=dict(rot=(0, -0.1, 0)),
              hand_r=dict(rot=(0, -0.2, 0)), jaw=dict(rot=(-0.2, 0, 0)), arm_l=dict(rot=(0.1, 0, 0)),
              hat=dict(rot=(0.04, 0, 0)))
    p = track(t, [(0.0, {}), (0.22, point), (0.8, point), (1.0, {})])
    env = smooth((t - 0.22) / 0.08) * smooth((0.8 - t) / 0.08)
    jab = math.sin(TAU * 4 * t)
    add(p, 'fore_r', rot=(0, -0.12 * max(0, jab) * env, 0))
    add(p, 'head', rot=(0, 0, 0.06 * jab * env))
    add(p, 'jaw', rot=(-0.1 * max(0, -jab) * env, 0, 0))
    return with_base(p)


def act_weigh(t):
    reach = P(body=dict(rot=(-0.22, 0, -0.6), loc=(0, 0, -0.02)), head=dict(rot=(-0.3, 0, 0.15)),
              arm_r=dict(rot=(1.2, -0.1, 0.1)), fore_r=dict(rot=(0.15, 0, 0)), hand_r=dict(rot=(0.4, 0, 0)),
              arm_l=dict(rot=(0.15, 0, 0)), hat=dict(rot=(-0.04, 0, 0)))
    press = blend_pose(reach, P(arm_r=dict(rot=(1.0, -0.1, 0.1)), body=dict(rot=(-0.28, 0, -0.6),
                                                                          loc=(0, 0, -0.03))), 1.0)
    look = blend_pose(reach, P(head=dict(rot=(-0.15, 0.12, 0.25)), jaw=dict(rot=(-0.25, 0, 0))), 1.0)
    p = track(t, [(0.0, {}), (0.28, reach), (0.4, press), (0.5, reach), (0.62, look), (0.8, look), (1.0, {})])
    return with_base(p)


def act_take_logs(t):
    reach = P(body=dict(rot=(-0.3, 0, 0), loc=(0, 0, -0.03)), head=dict(rot=(-0.2, 0, 0)),
              arm_r=dict(rot=(1.35, 0.35, 0.15)), fore_r=dict(rot=(0.2, 0, 0)),
              arm_l=dict(rot=(0.9, -0.3, -0.25)), fore_l=dict(rot=(-0.5, 0, 0)), jaw=dict(rot=(-0.12, 0, 0)))
    heave = P(body=dict(rot=(0.2, 0, 0), loc=(0, 0, -0.05)), head=dict(rot=(0.15, 0, 0)),
              arm_r=dict(rot=(0.9, 0.45, 0.2)), fore_r=dict(rot=(0.6, 0, 0)),
              arm_l=dict(rot=(0.6, -0.4, -0.3)), fore_l=dict(rot=(-0.1, 0, 0)), jaw=dict(rot=(-0.28, 0, 0)),
              hat=dict(rot=(-0.08, 0, 0)))
    turn = blend_pose(heave, P(body=dict(rot=(0.05, 0, 1.0), loc=(0, 0, -0.02)), head=dict(rot=(-0.1, 0, -0.2))), 1.0)
    drop = blend_pose(turn, P(arm_r=dict(rot=(1.1, 0.35, 0.15)), fore_r=dict(rot=(0.1, 0, 0)),
                              body=dict(rot=(-0.2, 0, 1.0), loc=(0, 0, -0.04)), jaw=dict(rot=(-0.05, 0, 0))), 1.0)
    p = track(t, [(0.0, {}), (0.2, reach), (0.3, reach), (0.45, heave), (0.62, turn), (0.75, drop), (1.0, {})])
    # Ächz-Zittern beim Hochheben
    env = smooth((t - 0.3) / 0.08) * smooth((0.6 - t) / 0.08)
    add(p, 'body', rot=(0, 0.025 * math.sin(TAU * 10 * t) * env, 0))
    return with_base(p)


def act_count_money(t):
    tray = P(fore_l=dict(rot=(0.1, 0, 0.15)), hand_l=dict(rot=(1.05, 0, 0.2)),
             arm_r=dict(rot=(0.75, -0.1, 0.75)), fore_r=dict(rot=(0.85, 0, 0.2)),
             head=dict(rot=(-0.35, 0, 0.1)), body=dict(rot=(-0.05, 0, 0.12)), bills={'scale': (1, 1, 1)})
    p = track(t, [(0.0, {}), (0.15, tray), (0.88, tray), (1.0, {})])
    env = smooth((t - 0.15) / 0.06) * smooth((0.88 - t) / 0.06)
    flick = max(0.0, math.sin(TAU * 7 * t))
    add(p, 'hand_r', rot=(-0.6 * flick * env, 0, 0.3 * flick * env))
    add(p, 'fore_r', rot=(0.15 * flick * env, 0, 0))
    add(p, 'head', rot=(-0.06 * flick * env, 0, 0))
    add(p, 'jaw', rot=(-0.14 * flick * env, 0, 0))
    # Scheine nur zwischen Ein- und Ausblenden sichtbar
    vis = smooth((t - 0.08) / 0.07) * smooth((0.95 - t) / 0.07)
    sc = max(0.001, vis)
    p.setdefault('bills', {})['scale'] = (sc, sc, sc)
    return p if 'bubble' in p else dict(p, bubble={'scale': HIDE})


def act_thumbs_up(t):
    up = P(arm_r=dict(rot=(1.05, -0.25, 0.25)), fore_r=dict(rot=(1.0, 0, 0)), hand_r=dict(rot=(0.1, 0.0, -0.2)),
           head=dict(rot=(0.05, 0.18, 0.1)), jaw=dict(rot=(-0.12, 0, 0)), body=dict(rot=(0.06, 0, 0.1)),
           hat=dict(rot=(0.08, 0.05, 0)))
    p = track(t, [(0.0, {}), (0.25, up), (0.8, up), (1.0, {})])
    env = smooth((t - 0.25) / 0.06) * smooth((0.8 - t) / 0.06)
    add(p, 'arm_r', rot=(0.06 * math.sin(TAU * 4 * t) * env, 0, 0))
    add(p, 'body', loc=(0, 0, 0.015 * abs(math.sin(TAU * 2 * t)) * env))
    return with_base(p)


def act_shrug(t):
    sh = P(arm_r=dict(rot=(0.15, -0.45, 0), loc=(0, 0, 0.05)), fore_r=dict(rot=(1.25, -0.6, 0.4)),
           hand_r=dict(rot=(0, -0.6, 0)),
           arm_l=dict(rot=(0.05, 0.35, 0), loc=(0, 0, 0.05)), fore_l=dict(rot=(0.15, 0.5, 0.3)),
           head=dict(rot=(0.1, 0.22, 0), loc=(0, 0, -0.02)), jaw=dict(rot=(-0.1, 0, 0)),
           hat=dict(loc=(0, 0, 0.04), rot=(0.05, -0.1, 0)), body=dict(loc=(0, 0, 0.02)))
    p = track(t, [(0.0, {}), (0.3, sh), (0.72, sh), (1.0, {})])
    return with_base(p)


def act_sleep(t):
    a = TAU * t
    br = 0.5 + 0.5 * math.sin(a * 2)   # zwei Atemzuege je Loop
    p = {}
    add(p, 'body', rot=(-0.05 - 0.02 * br, 0, 0.02 * math.sin(a)), loc=(0, 0, -0.025 + 0.01 * br),
        scale=(1 + 0.025 * br, 1 + 0.03 * br, 1))
    add(p, 'head', rot=(-0.38 + 0.05 * br, 0.1 * math.sin(a) + 0.12, 0))
    add(p, 'hat', rot=(-0.38, 0, 0), loc=(0, 0.0, -0.015))
    add(p, 'jaw', rot=(-0.14 - 0.08 * br, 0, 0))
    add(p, 'arm_r', rot=(-0.05, 0.15, 0))
    add(p, 'arm_l', rot=(-0.05, -0.1, 0))
    add(p, 'fore_l', rot=(-0.75, 0, 0))
    add(p, 'hand_l', rot=(-0.4, 0, 0))
    sc = 0.25 + 0.95 * br
    p['bubble'] = {'scale': (sc, sc, sc)}
    p['bills'] = {'scale': HIDE}
    return p


MERCHANT_ACTIONS = {
    'idle': (act_idle, 48),
    'wave': (act_wave, 48),
    'talk': (act_talk, 48),
    'point_at_goods': (act_point, 48),
    'weigh': (act_weigh, 48),
    'take_logs': (act_take_logs, 60),
    'count_money': (act_count_money, 60),
    'thumbs_up': (act_thumbs_up, 36),
    'shrug': (act_shrug, 36),
    'sleep_standing': (act_sleep, 96),
}


# ======================================================================== Shop-Bude

XW = 2.4           # halbe Breite (Achsmass der Seitenwaende)
Y_BACK = -1.8      # Rueckwand
Y_CTR = 0.62       # Thekenmitte
CTR_D = 0.6
CTR_H = 1.0
TOP_Z = CTR_H + 0.05
FRONT_Z, BACK_Z = 2.4, 2.75
Y_AWN = 1.45       # Vorderkante Markise
SCALE_C = Vector((1.3, 0.62, TOP_Z))
TILL_C = Vector((0.05, 0.5, TOP_Z))
BELL_C = Vector((0.62, 0.8, TOP_Z))
DROP_C = Vector((-1.0, 0.62, TOP_Z))
FREEZER_C = Vector((-1.7, 1.35, 0.0))
BROCH_C = Vector((1.85, 1.3, 0.0))
MERCHANT_SPOT = (0.45, -0.15, 0.0)
CUSTOMER_SPOT = (0.0, 1.75, 0.0)
CAM_POS = Vector((0.15, 4.4, 2.05))
CAM_TARGET = Vector((0.3, -0.2, 1.2))


def price_tag(mb, pos, color='white', rot=0.0):
    x, y, z = pos
    box(mb, (x, y + 0.004, z - 0.04), (0.07, 0.008, 0.05), color, 4 if KK.PAL.has_family(color) else 3,
        bevel=0, rot=rot)


def axe(mb, a, b, head_up=True):
    a, b = Vector(a), Vector(b)
    W.beam(mb, a, b, 0.035, 0.025, 'wood_light', x_hint=(0, 1, 0))
    d = (b - a).normalized()
    n = Vector((0, 0, 1)) if abs(d.z) < 0.8 else Vector((1, 0, 0))
    side = d.cross(n).normalized() * (1 if head_up else -1)
    hb = b - d * 0.04
    W.prism(mb, [hb - d * 0.05, hb + d * 0.05, hb + d * 0.08 + side * 0.15, hb - d * 0.08 + side * 0.15],
            tuple(Vector((0, 1, 0)).cross(d).normalized() * 0.02 if abs(d.y) < 0.9 else Vector((0.02, 0, 0))),
            'steel', 4)


def shop_body():
    mb = K.MB()
    # ---------------------------------------------------------- Boden-Podest und Waende
    box(mb, (0, (Y_BACK + Y_CTR) / 2, 0.04), (2 * XW, Y_CTR - Y_BACK, 0.08), 'wood_dark', bevel=0)
    box(mb, (0, Y_BACK, BACK_Z / 2), (2 * XW + 0.12, 0.12, BACK_Z), 'wood', 3, bevel=0)
    for k in range(9):                                       # Bretterfugen (innen)
        x = -XW + 0.25 + k * 0.55
        box(mb, (x, Y_BACK + 0.065, BACK_Z / 2), (0.03, 0.01, BACK_Z - 0.1), 'wood_dark', bevel=0)
    for s in (-1, 1):
        yb, yf = Y_BACK, Y_CTR - 0.25
        hw = 2.3
        box(mb, (s * XW, (yb + yf) / 2, hw / 2), (0.12, yf - yb, hw), 'wood', 2, bevel=0)
        box(mb, (s * XW, (yb + yf) / 2, hw + 0.03), (0.16, yf - yb + 0.04, 0.06), 'turq', 4, bevel=0)
        box(mb, (s * XW, (yb + yf) / 2, 0.15), (0.14, yf - yb, 0.3), 'turq', 3, bevel=0)
        # Eckpfosten vorn (tragen die Markise)
        box(mb, (s * XW, Y_CTR + 0.33, FRONT_Z / 2), (0.12, 0.12, FRONT_Z), 'turq', 2, bevel=0)
        box(mb, (s * XW, Y_AWN - 0.05, (FRONT_Z - 0.1) / 2), (0.08, 0.08, FRONT_Z - 0.1), 'wood_dark', bevel=0)
    box(mb, (0, Y_CTR + 0.33, FRONT_Z - 0.06), (2 * XW + 0.12, 0.1, 0.12), 'wood_dark', bevel=0)
    box(mb, (0, Y_AWN - 0.05, FRONT_Z - 0.16), (2 * XW + 0.08, 0.06, 0.08), 'wood_dark', bevel=0)
    # ---------------------------------------------------------- Markise (Streifen coral/creme)
    ang = math.atan2(BACK_Z - FRONT_Z + 0.1, Y_AWN - Y_BACK)
    L = math.hypot(BACK_Z - FRONT_Z, Y_AWN - Y_BACK) + 0.1
    yc, zc = (Y_AWN + Y_BACK) / 2, (FRONT_Z - 0.1 + BACK_Z) / 2 + 0.05
    n = 10
    for k in range(n):
        x = -XW - 0.1 + (2 * XW + 0.2) * (k + 0.5) / n
        Mr = Matrix.Translation((x, yc, zc)) @ Matrix.Rotation(-ang, 4, 'X')
        KK.box_m(mb, Mr, ((2 * XW + 0.2) / n, L, 0.035), 'coral' if k % 2 == 0 else 'cream', 3, bevel=0)
    # Volant mit Zacken
    yv = Y_AWN + 0.03
    zv = FRONT_Z - 0.1 + 0.02
    box(mb, (0, yv, zv - 0.07), (2 * XW + 0.2, 0.03, 0.16), 'coral', 2, bevel=0)
    for k in range(n * 2):
        x0 = -XW - 0.1 + (2 * XW + 0.2) * k / (2 * n)
        x1 = -XW - 0.1 + (2 * XW + 0.2) * (k + 1) / (2 * n)
        W.prism(mb, [(x0, yv, zv - 0.15), (x1, yv, zv - 0.15), ((x0 + x1) / 2, yv, zv - 0.29)], (0, 0.025, 0),
                'cream' if k % 2 else 'coral', 4 if k % 2 else 3)
    # Bild-Schild auf der Markise: Stamm -> Muenze (Piktogramm, keine Schrift)
    Ms = Matrix.Translation((0, Y_AWN - 0.25, FRONT_Z + 0.32)) @ Matrix.Rotation(-0.15, 4, 'X')
    KK.box_m(mb, Ms, (1.5, 0.06, 0.5), 'wood_dark', 3, bevel=0)
    KK.box_m(mb, Ms, (1.4, 0.06, 0.4), 'cream', 4, bevel=0, offset=(0, 0.01, 0))
    for x in (-0.5, 0.5):
        W.beam(mb, Ms @ Vector((x, 0, -0.25)), (x, Y_AWN - 0.4, FRONT_Z), 0.05, 0.05, 'wood_dark')
    Mlog = Ms @ Matrix.Translation((0.4, 0.045, 0)) @ Matrix.Rotation(math.pi / 2, 4, 'Y')
    KK.box_m(mb, Mlog, (0.2, 0.01, 0.42), 'bark', 3, bevel=0)
    W.cylinder(mb, Ms @ Vector((0.61, 0.045, 0)), Ms @ Vector((0.61, 0.055, 0)), 0.1, 8, 'debarked_end')
    KK.box_m(mb, Ms, (0.18, 0.01, 0.05), 'coral', 3, bevel=0, offset=(-0.02, 0.045, 0))   # Pfeil
    W.prism(mb, [Ms @ Vector((-0.11, 0.045, 0.09)), Ms @ Vector((-0.11, 0.045, -0.09)),
                 Ms @ Vector((-0.2, 0.045, 0))], tuple(Ms.to_3x3() @ Vector((0, 0.01, 0))), 'coral')
    for k, dx in enumerate((-0.42, -0.5)):
        W.cylinder(mb, Ms @ Vector((dx, 0.045 + 0.012 * k, 0.02 * k)), Ms @ Vector((dx, 0.06 + 0.012 * k, 0.02 * k)),
                   0.13 - 0.02 * k, 10, 'gold', cap_name='gold_light')

    # ---------------------------------------------------------- Theke
    box(mb, (0, Y_CTR, CTR_H / 2), (2 * XW - 0.12, CTR_D, CTR_H), 'turq', 3, bevel=0)
    for k in range(12):
        x = -XW + 0.25 + k * (2 * XW - 0.5) / 11
        box(mb, (x, Y_CTR + CTR_D / 2 + 0.006, CTR_H / 2 - 0.05), (0.03, 0.012, CTR_H - 0.25), 'turq', 2, bevel=0)
    box(mb, (0, Y_CTR + CTR_D / 2 + 0.01, 0.06), (2 * XW - 0.1, 0.03, 0.12), 'wood_dark', bevel=0)
    box(mb, (0, Y_CTR + 0.05, CTR_H + 0.025), (2 * XW + 0.04, CTR_D + 0.2, 0.05), 'wood_light', 4, bevel=0)
    # Thekenfront: Muenz-Medaillon
    W.cylinder(mb, (0, Y_CTR + CTR_D / 2, 0.58), (0, Y_CTR + CTR_D / 2 + 0.03, 0.58), 0.2, 12, 'gold',
               cap_name='gold_light')
    W.cylinder(mb, (0, Y_CTR + CTR_D / 2 + 0.03, 0.58), (0, Y_CTR + CTR_D / 2 + 0.04, 0.58), 0.13, 12, 'gold_dark')
    # Ablage fuer Staemme (Gummimatte)
    box(mb, (DROP_C.x, DROP_C.y, TOP_Z + 0.006), (1.1, 0.55, 0.012), 'rubber', bevel=0)
    for k in range(5):
        box(mb, (DROP_C.x - 0.44 + k * 0.22, DROP_C.y, TOP_Z + 0.014), (0.03, 0.5, 0.004), 'char_grey', bevel=0)

    # ---------------------------------------------------------- Werkzeugregal an der Rueckwand
    sx0, sx1 = -2.05, 0.65
    sy = Y_BACK + 0.25
    for x in (sx0, sx1, (sx0 + sx1) / 2):
        box(mb, (x, sy, 1.0), (0.05, 0.36, 2.0), 'wood_dark', bevel=0)
    shelves = (0.35, 0.95, 1.5, 2.0)
    for z in shelves:
        box(mb, ((sx0 + sx1) / 2, sy, z), (sx1 - sx0 + 0.05, 0.38, 0.04), 'wood', 4, bevel=0)
        box(mb, ((sx0 + sx1) / 2, sy + 0.19, z - 0.005), (sx1 - sx0 + 0.05, 0.015, 0.05), 'coral', 3, bevel=0)
    # Ebene 1 (z 0.35): Kanister, Helm, Handschuhe
    for k, x in enumerate((-1.85, -1.55)):
        box(mb, (x, sy, 0.37 + 0.17), (0.22, 0.14, 0.34), 'container_red', bevel=0.1)
        box(mb, (x + 0.04, sy, 0.37 + 0.37), (0.1, 0.03, 0.05), 'container_red', 2, bevel=0)
        box(mb, (x - 0.07, sy, 0.37 + 0.36), (0.035, 0.035, 0.04), 'black', bevel=0)
    W.lathe(mb, (-1.05, sy, 0.37), [(0.0, 0.0), (0.2, 0.0), (0.16, 0.02), (0.15, 0.1), (0.11, 0.17), (0.0, 0.19)],
            10, [C('orange', 2), C('orange', 4), C('orange'), C('orange', 4), C('orange', 5)])
    box(mb, (-1.05, sy, 0.47), (0.03, 0.26, 0.2), 'orange', 2, bevel=0)
    for k, x in enumerate((-0.55, -0.42)):
        box(mb, (x, sy, 0.39), (0.12, 0.16, 0.04), 'glove', 3 + k, bevel=0, rot=0.3 * k)
        box(mb, (x - 0.07, sy + 0.04, 0.4), (0.04, 0.06, 0.03), 'glove_dark', bevel=0)
    box(mb, (0.25, sy, 0.37 + 0.12), (0.5, 0.3, 0.24), 'cardboard', bevel=0)
    box(mb, (0.25, sy + 0.151, 0.37 + 0.12), (0.12, 0.004, 0.12), 'cardboard_dark', bevel=0)
    # Ebene 2 (z 0.95): Kettensaege-Platzhalter, Saege, Axt
    box(mb, (-1.65, sy, 1.09), (0.32, 0.18, 0.24), 'orange', bevel=0.15)
    box(mb, (-1.65, sy, 1.2), (0.2, 0.04, 0.06), 'black', bevel=0)
    box(mb, (-1.25, sy, 1.03), (0.5, 0.03, 0.1), 'steel', 4, bevel=0)
    W.prism(mb, [(-1.0, sy - 0.015, 0.97), (-0.42, sy - 0.015, 0.97), (-0.42, sy - 0.015, 1.18),
                 (-0.9, sy - 0.015, 1.08)], (0, 0.012, 0), 'chrome')
    box(mb, (-0.36, sy, 1.09), (0.1, 0.04, 0.18), 'wood_light', bevel=0)
    axe(mb, (-0.15, sy, 0.98), (0.45, sy, 0.98))
    # Ebene 3 (z 1.5): Oelflaschen, Kisten
    for k in range(4):
        x = -1.9 + k * 0.17
        W.cylinder(mb, (x, sy, 1.52), (x, sy, 1.76), 0.06, 6, 'plastic_green', 3)
        W.cylinder(mb, (x, sy, 1.76), (x, sy, 1.8), 0.025, 6, 'black')
    for k in range(3):
        box(mb, (-1.0 + k * 0.42, sy, 1.52 + 0.13), (0.36, 0.3, 0.26), 'cardboard', 3 + (k % 2), bevel=0)
        box(mb, (-1.0 + k * 0.42, sy + 0.151, 1.6), (0.25, 0.004, 0.05), 'tarp_blue' if k != 1 else 'red', bevel=0)
    # Ebene 4 (z 2.0): Helme gestapelt, Seilrolle
    for k in range(3):
        W.lathe(mb, (-1.6 + 0.02 * k, sy, 2.02 + 0.06 * k),
                [(0.0, 0.0), (0.17, 0.0), (0.14, 0.08), (0.0, 0.14)], 8, C('signal', 3 + k % 2))
    W.cylinder(mb, (-0.6, sy - 0.12, 2.16), (-0.6, sy + 0.12, 2.16), 0.14, 10, 'barley', cap_name='straw')
    # Preisschilder an den Brettkanten (ohne Text)
    for i, (x, z) in enumerate(((-1.85, 0.35), (-1.55, 0.35), (-1.05, 0.35), (-0.5, 0.35), (0.25, 0.35),
                                (-1.65, 0.95), (-1.2, 0.95), (0.15, 0.95), (-1.8, 1.5), (-0.6, 1.5),
                                (-1.6, 2.0), (-0.6, 2.0))):
        price_tag(mb, (x, sy + 0.2, z - 0.03), 'road_yellow' if i % 3 == 0 else 'white')

    # ---------------------------------------------------------- Lochwand rechts mit Werkzeug
    px0, px1 = 0.95, 2.2
    pyw = Y_BACK + 0.075
    box(mb, ((px0 + px1) / 2, pyw, 1.45), (px1 - px0, 0.03, 1.4), 'cardboard_dark', bevel=0)
    axe(mb, (1.15, pyw + 0.04, 0.9), (1.15, pyw + 0.04, 1.75))
    axe(mb, (1.45, pyw + 0.04, 0.95), (1.45, pyw + 0.04, 1.7), head_up=False)
    # Spaten
    W.beam(mb, (1.8, pyw + 0.04, 1.05), (1.8, pyw + 0.04, 2.05), 0.035, 0.025, 'wood_light')
    box(mb, (1.8, pyw + 0.04, 0.95), (0.22, 0.02, 0.28), 'steel', 4, bevel=0)
    box(mb, (1.8, pyw + 0.04, 2.08), (0.14, 0.03, 0.035), 'black', bevel=0)
    # Bogensaege
    W.beam(mb, (2.0, pyw + 0.04, 1.2), (2.0, pyw + 0.04, 1.9), 0.012, 0.012, 'chrome')
    W.beam(mb, (2.0, pyw + 0.04, 1.2), (2.12, pyw + 0.04, 1.3), 0.025, 0.025, 'orange')
    W.beam(mb, (2.12, pyw + 0.04, 1.3), (2.12, pyw + 0.04, 1.8), 0.025, 0.025, 'orange')
    W.beam(mb, (2.12, pyw + 0.04, 1.8), (2.0, pyw + 0.04, 1.9), 0.025, 0.025, 'orange')
    for x in (1.15, 1.45, 1.8, 2.06):
        price_tag(mb, (x + 0.06, pyw + 0.05, 0.85), 'white' if x != 1.8 else 'road_yellow')

    # ---------------------------------------------------------- Waage (Sockel + Skala, Teller beweglich)
    sc = SCALE_C
    box(mb, (sc.x, sc.y, sc.z + 0.04), (0.38, 0.32, 0.08), 'stainless', bevel=0.1)
    box(mb, (sc.x, sc.y - 0.12, sc.z + 0.22), (0.06, 0.05, 0.36), 'stainless', bevel=0)
    W.cylinder(mb, (sc.x, sc.y - 0.12, sc.z + 0.48), (sc.x, sc.y - 0.06, sc.z + 0.48), 0.13, 12, 'red',
               cap_name='white')
    W.cylinder(mb, (sc.x, sc.y - 0.12, sc.z + 0.48), (sc.x, sc.y - 0.18, sc.z + 0.48), 0.13, 12, 'red',
               cap_name='white')
    for k in range(8):                                       # Skalenstriche (vorn)
        a = math.radians(-70 + 140 * k / 7)
        box(mb, (sc.x + math.sin(a) * 0.1, sc.y - 0.054, sc.z + 0.48 + math.cos(a) * 0.1), (0.008, 0.004, 0.025),
            'black', bevel=0, rot=0)
    # ---------------------------------------------------------- Kasse (Gehaeuse; Schublade + Faehnchen beweglich)
    tc = TILL_C
    box(mb, (tc.x, tc.y, tc.z + 0.05), (0.46, 0.4, 0.1), 'cream', 3, bevel=0)
    Mk = Matrix.Translation((tc.x, tc.y + 0.03, tc.z + 0.16)) @ Matrix.Rotation(0.45, 4, 'X')
    KK.box_m(mb, Mk, (0.44, 0.3, 0.14), 'cream', 4, bevel=0)
    for k in range(4):
        for j in range(3):
            KK.box_m(mb, Mk, (0.05, 0.05, 0.02), 'white' if (k + j) % 3 else 'coral', 4, bevel=0,
                     offset=(-0.12 + k * 0.08, -0.06 + j * 0.065, 0.075))
    box(mb, (tc.x, tc.y - 0.13, tc.z + 0.32), (0.04, 0.04, 0.2), 'cream', 2, bevel=0)
    box(mb, (tc.x, tc.y - 0.13, tc.z + 0.44), (0.26, 0.06, 0.1), 'cream', 3, bevel=0)
    box(mb, (tc.x, tc.y - 0.1, tc.z + 0.44), (0.2, 0.004, 0.06), 'screen', bevel=0)
    box(mb, (tc.x, tc.y - 0.0975, tc.z + 0.44), (0.14, 0.004, 0.025), 'lcd', 3, bevel=0, emit=True)
    box(mb, (tc.x, tc.y - 0.16, tc.z + 0.44), (0.2, 0.004, 0.06), 'screen', bevel=0)
    # Trinkgeldglas
    W.lathe(mb, (tc.x - 0.38, tc.y + 0.2, tc.z), [(0.0, 0.0), (0.06, 0.0), (0.065, 0.14), (0.055, 0.15),
                                                   (0.0, 0.07)], 8, [C('glass'), C('glass'), C('glass'), C('gold')])
    # Glocke: Sockel fest
    W.cylinder(mb, (BELL_C.x, BELL_C.y, BELL_C.z), (BELL_C.x, BELL_C.y, BELL_C.z + 0.025), 0.07, 10, 'wood_dark')

    # ---------------------------------------------------------- Kuehltruhe (vor der Theke links)
    fc = FREEZER_C
    fw, fd, fh = 1.0, 0.6, 0.85
    box(mb, (fc.x, fc.y, fh / 2), (fw, fd, fh), 'white', 4, bevel=0.05)
    box(mb, (fc.x, fc.y + fd / 2 + 0.004, 0.12), (fw - 0.04, 0.01, 0.12), 'blue', bevel=0)
    box(mb, (fc.x, fc.y + fd / 2 + 0.004, 0.45), (0.5, 0.01, 0.2), 'tarp_blue', bevel=0)   # Wellen-Bild
    for k in range(4):
        box(mb, (fc.x - 0.18 + 0.12 * k, fc.y + fd / 2 + 0.008, 0.45 + 0.04 * (k % 2)), (0.1, 0.006, 0.03), 'ice',
            bevel=0)
    box(mb, (fc.x, fc.y, fh - 0.01), (fw - 0.06, fd - 0.06, 0.02), 'ice', bevel=0)             # Eis-Innenraum
    for s in (-1, 1):
        box(mb, (fc.x, fc.y + s * (fd / 2 - 0.02), fh + 0.015), (fw, 0.04, 0.03), 'stainless', bevel=0)
        box(mb, (fc.x + s * (fw / 2 - 0.02), fc.y, fh + 0.015), (0.04, fd, 0.03), 'stainless', bevel=0)
    # eine Glasscheibe zugeschoben (rechts, doppelt), links offen -> Inhalt sichtbar
    box(mb, (fc.x + 0.24, fc.y, fh + 0.035), (0.5, fd - 0.04, 0.012), 'glass', bevel=0)
    box(mb, (fc.x + 0.2, fc.y, fh + 0.05), (0.5, fd - 0.04, 0.012), 'glass_dark', bevel=0)
    for i in range(3):                                       # Flaschenhaelse im Kasten
        for j in range(3):
            x, y = fc.x - 0.38 + i * 0.09, fc.y - 0.12 + j * 0.11
            W.cylinder(mb, (x, y, fh - 0.06), (x, y, fh + 0.06), 0.022, 6, 'bottle_brown')
    box(mb, (fc.x - 0.29, fc.y, fh - 0.1), (0.3, 0.36, 0.08), 'crate_yellow', bevel=0)
    for k in range(3):                                       # Zigarettenstangen
        box(mb, (fc.x - 0.04 + k * 0.03, fc.y - 0.15 + k * 0.13, fh - 0.02 + 0.01 * k), (0.08, 0.26, 0.045),
            'white', 4, bevel=0, rot=0.15 * k)
        box(mb, (fc.x - 0.04 + k * 0.03, fc.y - 0.15 + k * 0.13, fh + 0.003 + 0.01 * k), (0.081, 0.12, 0.004),
            'label_red', bevel=0, rot=0.15 * k)

    # ---------------------------------------------------------- Fahrzeug-Prospekt-Staender
    bc = BROCH_C
    W.cylinder(mb, (bc.x, bc.y, 0.0), (bc.x, bc.y, 0.03), 0.22, 8, 'steel', 2)
    W.cylinder(mb, (bc.x, bc.y, 0.03), (bc.x, bc.y, 1.55), 0.025, 6, 'steel', 4)
    colors = (('road_yellow', 'tire'), ('tarp_green', 'tire'), ('orange', 'tire'), ('blue', 'tire'),
              ('red', 'tire'), ('purple', 'tire'))
    for row in range(3):
        z = 0.55 + row * 0.38
        Mr = Matrix.Translation((bc.x, bc.y + 0.03, z)) @ Matrix.Rotation(-0.3, 4, 'X')
        KK.box_m(mb, Mr, (0.5, 0.05, 0.02), 'steel', 4, bevel=0, offset=(0, 0.02, -0.14))
        for c in range(2):
            col, dark = colors[row * 2 + c]
            ox = -0.12 + c * 0.24
            KK.box_m(mb, Mr, (0.2, 0.012, 0.28), 'paper', 3, bevel=0, offset=(ox, 0.0, 0.0))
            KK.box_m(mb, Mr, (0.18, 0.004, 0.12), col, 3, bevel=0, offset=(ox, 0.008, 0.06))
            # Fahrzeug-Piktogramm: Aufbau + Kabine + zwei Raeder
            KK.box_m(mb, Mr, (0.1, 0.004, 0.035), dark, 3, bevel=0, offset=(ox - 0.02, 0.0115, -0.06))
            KK.box_m(mb, Mr, (0.04, 0.004, 0.05), dark, 3, bevel=0, offset=(ox + 0.05, 0.0115, -0.053))
            KK.box_m(mb, Mr, (0.12, 0.004, 0.022), dark, 3, bevel=0, offset=(ox, 0.0115, -0.09))   # Raeder
    # Wimpel oben
    W.prism(mb, [(bc.x, bc.y, 1.55), (bc.x, bc.y, 1.4), (bc.x + 0.28, bc.y, 1.48)], (0, 0.01, 0), 'coral')

    # ---------------------------------------------------------- Lichterkette (unter der Markisen-Vorderkante)
    nb = 23
    yl = Y_AWN - 0.07
    prev = None
    bulbs = ('red', 'road_yellow', 'green', 'blue', 'pink')
    for k in range(nb + 1):
        x = -XW + 2 * XW * k / nb
        u = (x / XW)
        z = FRONT_Z - 0.2 - 0.28 * (1 - u * u)
        pt = (x, yl, z)
        if prev is not None:
            W.beam(mb, prev, pt, 0.008, 0.008, 'black', x_hint=(0, 1, 0))
        if 0 < k < nb:
            K.add_shape(mb, K.OCTA, (x, yl, z - 0.035), (0.022, 0.022, 0.035), None,
                        (lambda n, b=bulbs[k % len(bulbs)]: C(b, 3, True) if KK.PAL.has_family(b) else
                         (KK.PAL.cell(b)[0], KK.PAL.cell(b)[1], 1)), smooth=False)
        prev = pt
    return mb


def shop_moving():
    """Bewegliche Teile der Bude: (name, mb, pivot, bone)."""
    out = []
    # Waagteller
    sc = SCALE_C
    pm = K.MB()
    W.lathe(pm, (sc.x, sc.y + 0.03, sc.z + 0.08), [(0.0, 0.0), (0.03, 0.0), (0.03, 0.02), (0.16, 0.025),
                                                   (0.17, 0.045), (0.0, 0.035)], 12,
            [C('chrome'), C('chrome'), C('stainless', 2), C('stainless', 3), C('stainless', 5)])
    out.append(('scale_pan', pm, (sc.x, sc.y + 0.03, sc.z + 0.08), 'scale_plate'))
    # Zeiger (vorn und hinten), dreht um Y
    nm = K.MB()
    for yy in (sc.y - 0.054, sc.y - 0.186):
        W.prism(nm, [(sc.x - 0.008, yy, sc.z + 0.48), (sc.x + 0.008, yy, sc.z + 0.48), (sc.x, yy, sc.z + 0.59)],
                (0, 0.006 if yy > sc.y - 0.1 else -0.006, 0), 'black')
    out.append(('scale_needle', nm, (sc.x, sc.y - 0.12, sc.z + 0.48), 'scale_needle'))
    # Kassenschublade (oeffnet zum Haendler, -Y)
    tc = TILL_C
    dm = K.MB()
    box(dm, (tc.x, tc.y - 0.01, tc.z + 0.05), (0.42, 0.38, 0.08), 'cream', 2, bevel=0)
    for k in range(4):
        box(dm, (tc.x - 0.15 + k * 0.1, tc.y - 0.05, tc.z + 0.085), (0.08, 0.2, 0.01), 'char', bevel=0)
    for k in range(3):
        box(dm, (tc.x - 0.15 + k * 0.1, tc.y - 0.05, tc.z + 0.092), (0.07, 0.15, 0.006), 'plastic_green', 3 + k % 2,
            bevel=0)
    W.cylinder(dm, (tc.x + 0.15, tc.y - 0.1, tc.z + 0.085), (tc.x + 0.15, tc.y - 0.1, tc.z + 0.095), 0.03, 8,
               'gold')
    box(dm, (tc.x, tc.y - 0.2, tc.z + 0.05), (0.12, 0.02, 0.025), 'chrome', bevel=0)
    out.append(('till_drawer', dm, (tc.x, tc.y, tc.z + 0.05), 'till_drawer'))
    # Kassen-Faehnchen (springt hoch)
    fm = K.MB()
    box(fm, (tc.x + 0.08, tc.y - 0.13, tc.z + 0.52), (0.012, 0.012, 0.1), 'chrome', bevel=0)
    box(fm, (tc.x + 0.08, tc.y - 0.13, tc.z + 0.6), (0.1, 0.014, 0.06), 'road_yellow', bevel=0)
    box(fm, (tc.x + 0.08, tc.y - 0.122, tc.z + 0.6), (0.02, 0.004, 0.02), 'red', bevel=0)
    out.append(('till_flag', fm, (tc.x + 0.08, tc.y - 0.13, tc.z + 0.42), 'till_flag'))
    # Glocke: Kuppel + Druckknopf
    bc = BELL_C
    gm = K.MB()
    W.lathe(gm, (bc.x, bc.y, bc.z + 0.025), [(0.0, 0.0), (0.065, 0.0), (0.06, 0.035), (0.042, 0.065),
                                              (0.0, 0.075)], 12, [C('gold', 2), C('gold', 3), C('gold', 4),
                                                                  C('gold_light')])
    out.append(('bell_dome', gm, (bc.x, bc.y, bc.z + 0.025), 'bell_dome'))
    km = K.MB()
    W.cylinder(km, (bc.x, bc.y, bc.z + 0.095), (bc.x, bc.y, bc.z + 0.13), 0.008, 6, 'chrome')
    W.lathe(km, (bc.x, bc.y, bc.z + 0.13), [(0.0, 0.0), (0.022, 0.0), (0.02, 0.012), (0.0, 0.016)], 8,
            [C('chrome'), C('chrome'), C('stainless', 5)])
    out.append(('bell_plunger', km, (bc.x, bc.y, bc.z + 0.095), 'bell_plunger'))
    return out


SHOP_BONES = [
    ('scale_plate', (SCALE_C.x, SCALE_C.y + 0.03, SCALE_C.z + 0.08), 'root'),
    ('scale_needle', (SCALE_C.x, SCALE_C.y - 0.12, SCALE_C.z + 0.48), 'root'),
    ('till_drawer', (TILL_C.x, TILL_C.y, TILL_C.z + 0.05), 'root'),
    ('till_flag', (TILL_C.x + 0.08, TILL_C.y - 0.13, TILL_C.z + 0.42), 'root'),
    ('bell_dome', (BELL_C.x, BELL_C.y, BELL_C.z + 0.025), 'root'),
    ('bell_plunger', (BELL_C.x, BELL_C.y, BELL_C.z + 0.095), 'root'),
]


def shop_still(t):
    return {}


def shop_open_till(t):
    # 0..0.25 aufspringen (mit Ueberschwingen), Halten, ab 0.7 zuschieben
    if t < 0.25:
        s = smooth(t / 0.25)
        o = s + 0.15 * math.sin(math.pi * s)
    elif t < 0.7:
        o = 1.0
    else:
        o = 1.0 - smooth((t - 0.7) / 0.3)
    flag = smooth(t / 0.12) * (1.0 - smooth((t - 0.75) / 0.25))
    return {'till_drawer': {'loc': (0, -0.27 * o, 0)}, 'till_flag': {'loc': (0, 0, 0.16 * flag)}}


def shop_ring(t):
    press = smooth(t / 0.08) * (1 - smooth((t - 0.1) / 0.1))
    dec = math.exp(-5 * t) * smooth(t / 0.08)
    wob = 0.04 * math.sin(TAU * 9 * t) * dec
    return {'bell_plunger': {'loc': (0, 0, -0.025 * press)},
            'bell_dome': {'scale': (1 + wob, 1 + wob, 1 - wob)}}


def shop_weigh(t):
    dip = smooth(t / 0.15) * (1 - smooth((t - 0.8) / 0.2))
    osc = math.exp(-4 * t) * math.sin(TAU * 3 * t)
    ang = (-1.0 + 0.35 * osc) * dip   # Zeiger schlaegt aus und pendelt sich ein
    return {'scale_plate': {'loc': (0, 0, -0.02 * dip)}, 'scale_needle': {'rot': (0, ang, 0)}}


SHOP_ACTIONS = {
    'idle': (shop_still, 24),
    'open_till': (shop_open_till, 36),
    'ring': (shop_ring, 18),
    'weigh': (shop_weigh, 36),
}

# Kollisionsboxen (Blender-Koordinaten): Name, Mitte, halbe Ausdehnung, Drehung um Z
SHOP_COLS = [
    ('col_counter', (0.0, Y_CTR + 0.05, 0.5), (XW + 0.06, CTR_D / 2 + 0.1, 0.5), 0.0),
    ('col_wall_back', (0.0, Y_BACK, BACK_Z / 2), (XW + 0.06, 0.06, BACK_Z / 2), 0.0),
    ('col_wall_l', (-XW, (Y_BACK + Y_CTR - 0.25) / 2, 1.15), (0.06, (Y_CTR - 0.25 - Y_BACK) / 2, 1.15), 0.0),
    ('col_wall_r', (XW, (Y_BACK + Y_CTR - 0.25) / 2, 1.15), (0.06, (Y_CTR - 0.25 - Y_BACK) / 2, 1.15), 0.0),
    ('col_shelf', (-0.7, Y_BACK + 0.25, 1.0), (1.4, 0.2, 1.0), 0.0),
    ('col_freezer', (FREEZER_C.x, FREEZER_C.y, 0.45), (0.5, 0.3, 0.45), 0.0),
    ('col_brochure', (BROCH_C.x, BROCH_C.y, 0.8), (0.25, 0.22, 0.8), 0.0),
    ('col_post_l', (-XW, Y_AWN - 0.05, FRONT_Z / 2), (0.06, 0.06, FRONT_Z / 2), 0.0),
    ('col_post_r', (XW, Y_AWN - 0.05, FRONT_Z / 2), (0.06, 0.06, FRONT_Z / 2), 0.0),
]


def shop_far():
    mb = K.MB()
    box(mb, (0, Y_BACK, BACK_Z / 2), (2 * XW + 0.12, 0.12, BACK_Z), 'wood', bevel=0)
    for s in (-1, 1):
        box(mb, (s * XW, (Y_BACK + Y_CTR - 0.25) / 2, 1.15), (0.12, Y_CTR - 0.25 - Y_BACK, 2.3), 'wood', 2, bevel=0)
        box(mb, (s * XW, Y_AWN - 0.05, (FRONT_Z - 0.1) / 2), (0.08, 0.08, FRONT_Z - 0.1), 'wood_dark', bevel=0)
    box(mb, (0, Y_CTR, CTR_H / 2), (2 * XW - 0.12, CTR_D, CTR_H), 'turq', bevel=0)
    box(mb, (0, Y_CTR + 0.05, CTR_H + 0.025), (2 * XW + 0.04, CTR_D + 0.2, 0.05), 'wood_light', 4, bevel=0)
    box(mb, (-0.7, Y_BACK + 0.25, 1.0), (2.7, 0.36, 2.0), 'cardboard', bevel=0)
    box(mb, (FREEZER_C.x, FREEZER_C.y, 0.43), (1.0, 0.6, 0.86), 'white', 4, bevel=0)
    box(mb, (BROCH_C.x, BROCH_C.y, 0.8), (0.4, 0.2, 1.4), 'paper', bevel=0)
    ang = math.atan2(BACK_Z - FRONT_Z + 0.1, Y_AWN - Y_BACK)
    L = math.hypot(BACK_Z - FRONT_Z, Y_AWN - Y_BACK) + 0.1
    yc, zc = (Y_AWN + Y_BACK) / 2, (FRONT_Z - 0.1 + BACK_Z) / 2 + 0.05
    for k in range(5):
        x = -XW - 0.1 + (2 * XW + 0.2) * (k + 0.5) / 5
        Mr = Matrix.Translation((x, yc, zc)) @ Matrix.Rotation(-ang, 4, 'X')
        KK.box_m(mb, Mr, ((2 * XW + 0.2) / 5, L, 0.035), 'coral' if k % 2 == 0 else 'cream', 3, bevel=0)
    box(mb, (0, Y_AWN + 0.03, FRONT_Z - 0.15), (2 * XW + 0.2, 0.03, 0.2), 'coral', 2, bevel=0)
    return mb


# ======================================================================== Bau, Export, Manifest

def g(v):
    """Blender (x, y, z) -> Godot (x, z, -y)."""
    return [round(v[0], 3), round(v[2], 3), round(-v[1], 3)]


def col_empty(name, center, half, yaw=0.0):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'CUBE'
    e.empty_display_size = 1.0
    e.location = Vector(center)
    e.scale = Vector(half)
    e.rotation_euler = (0, 0, yaw)
    bpy.context.scene.collection.objects.link(e)
    return e


def build_rigged(name, bones, parts, actions, empties=(), cols=(), budget=1000):
    """Baut Armatur (alle Bones entlang +Y), haengt Teile an, legt Actions an, exportiert das GLB."""
    KK.clear_scene()
    W.TEXT_FACES.clear()
    arm = None
    if bones is not None:
        bl = [('root', (0, 0, 0), (0, 0.1, 0), None)]
        for bn, piv, par in bones:
            bl.append((bn, piv, (piv[0], piv[1] + 0.1, piv[2]), par))
        arm = KK.make_armature(name, bl)
    objs, mbs = [], {}
    for pname, mb, pivot, bone in parts:
        o = W._build_part(pname, mb, pivot)
        mbs[pname] = mb
        if arm is not None:
            KK.attach(o, arm, bone or 'root')
        objs.append(o)
    emp = []
    for en, loc, rot in empties:
        e = KK.empty(en, loc, None, None, size=0.1, rot=rot)
        emp.append(e)
    colo = [col_empty(*c) for c in cols]
    acts = []
    if actions:
        for an, (fn, frames) in actions.items():
            keys = [(1 + f, fn(f / frames)) for f in range(frames + 1)]
            acts.append(KK.make_action(arm, an, keys))
        KK.stash_actions(arm, acts)
    r = KK.report(objs, budget, arm)
    r['name'] = name
    r['part_tris'] = {o.name: K.tri_count(o) for o in objs}
    r['checks'] = {o.name: W.mesh_checks(o, mbs.get(o.name)) for o in objs}
    r['empties'] = {e.name: [round(v, 3) for v in e.matrix_world.translation] for e in emp}
    r['pivots'] = {o.name: [round(v, 3) for v in o.matrix_world.translation] for o in objs}
    r['col'] = [{'name': n, 'center': g(c), 'half': [round(h[0], 3), round(h[2], 3), round(h[1], 3)],
                 'yaw': round(y, 4)} for n, c, h, y in cols]
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + '.glb')
    if arm is not None:
        KK.rest_pose(arm)
    KK.export(([arm] if arm else []) + objs + emp + colo, path, animations=bool(actions))
    r['glb'] = KK.verify_glb(path)
    r['glb'].pop('nodes', None)
    return r, arm, objs


def render_panel(path, center, width, label=None, yaw=145, elev=18, res=(520, 560)):
    t = None
    if label:
        t = KK.title(label, (center[0], center[1], center[2] + width * 0.47), width * 0.045,
                     rot_z=math.radians(yaw))
    try:
        bpy.context.scene.display.shading.show_backface_culling = True
    except Exception:
        pass
    KK.render_view(center, width, res, path, elev_deg=elev, yaw_deg=yaw)
    if t is not None:
        KK.remove([t])
    return path


PREVIEW_POSES = [
    ('rest', None, 0), ('idle', 'idle', 12), ('wave', 'wave', 22), ('talk', 'talk', 9),
    ('point_at_goods', 'point_at_goods', 24), ('weigh', 'weigh', 18), ('take_logs', 'take_logs', 28),
    ('count_money', 'count_money', 30), ('thumbs_up', 'thumbs_up', 18), ('shrug', 'shrug', 18),
    ('sleep_standing', 'sleep_standing', 24),
]


def main():
    os.makedirs(TMP, exist_ok=True)
    panels = []
    reports = []
    # ------------------------------------------------------------ Figur
    parts = merchant_parts()
    bones = []
    for bn, piv, par in MERCHANT_BONES:
        if piv is None:
            piv = tuple(clipboard_matrix().translation)
        bones.append((bn, piv, par))
    r, arm, objs = build_rigged('merchant', bones, parts, MERCHANT_ACTIONS,
                                empties=[('grip_r', tuple(WRIST_R + Vector((0, 0.03, -0.07))), (0, 0, 0)),
                                         ('head_top', (0, 0, 1.72), (0, 0, 0))],
                                budget=BUDGET_FIG)
    # Greif-Empty an die Hand haengen (folgt den Animationen)
    for en, bone in (('grip_r', 'hand_r'), ('head_top', 'hat')):
        KK.attach(bpy.data.objects[en], arm, bone)
    KK.export([arm] + objs + [bpy.data.objects['grip_r'], bpy.data.objects['head_top']],
              os.path.join(OUT, 'merchant.glb'), animations=True)
    r['glb'] = KK.verify_glb(os.path.join(OUT, 'merchant.glb'))
    r['glb'].pop('nodes', None)
    reports.append(r)
    for label, act, frame in PREVIEW_POSES:
        if act:
            KK.set_pose_from_action(arm, bpy.data.actions[act], frame)
        else:
            KK.rest_pose(arm)
        p = os.path.join(TMP, 'm_%02d.png' % len(panels))
        title = label if act else 'merchant (%d tris)' % r['tris']
        panels.append(render_panel(p, (0, 0.05, 0.9), 2.0, title, yaw=150, elev=12))
    KK.rest_pose(arm)
    # Nahaufnahme Gesicht (talk, Mund offen)
    KK.set_pose_from_action(arm, bpy.data.actions['talk'], 5)
    panels.append(render_panel(os.path.join(TMP, 'm_face.png'), (0, 0.1, 1.33), 0.95, 'talk (Gesicht)',
                               yaw=160, elev=8))
    KK.rest_pose(arm)

    # ------------------------------------------------------------ Bude
    cam_dir = (CAM_TARGET - CAM_POS).normalized()
    pitch = math.asin(cam_dir.z)
    yaw = math.atan2(-cam_dir.x, cam_dir.y)   # Drehung, die +Y auf die Blickrichtung dreht
    empties = [('merchant_spot', MERCHANT_SPOT, (0, 0, 0)),
               ('customer_spot', CUSTOMER_SPOT, (0, 0, math.pi)),
               ('scale_plate', (SCALE_C.x, SCALE_C.y + 0.03, SCALE_C.z + 0.125), (0, 0, 0)),
               ('counter_drop', (DROP_C.x, DROP_C.y, DROP_C.z + 0.02), (0, 0, 0)),
               ('camera_shop', tuple(CAM_POS), (pitch, 0, yaw))]
    shop_parts = [('merchant_shop_body', shop_body(), None, 'root')] + shop_moving()
    r, arm, objs = build_rigged('merchant_shop', SHOP_BONES, shop_parts, SHOP_ACTIONS, empties=empties,
                                cols=SHOP_COLS, budget=BUDGET_SHOP)
    r['footprint'] = [-XW - 0.15, XW + 0.15, Y_BACK - 0.1, Y_AWN + 0.35]
    reports.append(r)
    # Haendler in den Laden stellen (nur Vorschau)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, 'merchant.glb'))
    imported = [o for o in bpy.data.objects if o not in before]
    for o in imported:
        if o.parent is None:
            o.location += Vector(MERCHANT_SPOT)
    marks = W._empty_markers(r['empties'], 0.05)
    hum = KK.human(CUSTOMER_SPOT[0] + 0.5, CUSTOMER_SPOT[1], 0.0)
    panels.append(render_panel(os.path.join(TMP, 's_a.png'), (0, -0.1, 1.3), 6.0,
                               'merchant_shop (%d tris)' % r['tris'], yaw=150, elev=18))
    panels.append(render_panel(os.path.join(TMP, 's_b.png'), (0, -0.2, 1.2), 6.0, 'Aufsicht', yaw=200,
                               elev=40))
    KK.remove(marks + [hum])
    # Kamerablick camera_shop (perspektivisch, wie im Shop-Menue)
    import kahl_preview as PV
    cam = PV.setup_scene(520, 560)
    cam.data.type = 'PERSP'
    cam.data.lens = 28
    cam.data.sensor_fit = 'HORIZONTAL'
    cam.location = CAM_POS
    cam.rotation_euler = (math.radians(90) + pitch, 0, yaw)
    bpy.context.scene.render.filepath = os.path.join(TMP, 's_c.png')
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 520, 560
    bpy.ops.render.render(write_still=True)
    panels.append(os.path.join(TMP, 's_c.png'))
    for o in imported:
        if o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    # Kasse offen + Glocke + Waage (Nahaufnahme)
    for o in bpy.data.objects:
        pass
    shop_arm = bpy.data.objects['merchant_shop']
    KK.set_pose_from_action(shop_arm, bpy.data.actions['open_till'], 12)
    panels.append(render_panel(os.path.join(TMP, 's_d.png'), (0.6, 0.55, 1.25), 1.9, 'open_till / Waage / Glocke',
                               yaw=200, elev=35))
    KK.rest_pose(shop_arm)

    # ------------------------------------------------------------ Fern-Variante
    rf, _, _ = build_rigged('merchant_shop_far', None, [('merchant_shop_far', shop_far(), None, None)], None,
                            budget=BUDGET_FAR)
    reports.append(rf)
    panels.append(render_panel(os.path.join(TMP, 's_e.png'), (0, -0.1, 1.3), 6.0,
                               'merchant_shop_far (%d tris)' % rf['tris'], yaw=150, elev=18))

    # ------------------------------------------------------------ Manifest + Vorschau
    write_manifest(reports)
    out = os.path.join(ART, 'preview_merchant.png')
    KK.grid_images(panels, out, cols=6, max_width=2400)
    summary = [(x['name'], x['tris'], x['ok'],
                {k: v for k, v in x['checks'].items() if v['degenerate'] or v['flipped']}) for x in reports]
    print('SUMMARY', json.dumps(summary))
    for x in reports:
        print('REPORT', x['name'], json.dumps({k: x[k] for k in ('size_xyz', 'min_xyz', 'max_xyz', 'part_tris',
                                                                  'actions', 'glb')}))


NOTES = {
    'merchant': {
        'notes': 'Starre Teile an Bones. Alle Bones in Ruhe entlang +Y (Blender), Rotationen welt-ausgerichtet. '
                 'Ursprung zwischen den Fuessen, Front +Y (Godot -Z). Kiefer-Bone jaw fuer talk. '
                 'bills (Geldscheine) nur in count_money, bubble (Schlafblase) nur in sleep_standing sichtbar '
                 '(sonst Scale 0,001; in der Ruhepose ohne Animation sichtbar -> idle abspielen). '
                 'grip_r haengt an hand_r. Hoehe mit Hut ~1,72 m.',
        'bones': [b[0] for b in MERCHANT_BONES],
    },
    'merchant_shop': {
        'notes': 'Haendler steht auf merchant_spot (Blick +Y = Godot -Z, auf dem 8-cm-Podest: Figur um 0,08 m '
                 'anheben), Spieler auf customer_spot (Blick zur Theke). counter_drop = Ablage fuer Staemme '
                 '(Gummimatte), scale_plate = Oberseite Waagteller. camera_shop: Kamera-Position; Godot-Camera3D '
                 'mit global_transform des Nodes blickt entlang dessen -Z auf den Haendler. col_*: Empty (CUBE), '
                 'Scale = halbe Ausdehnung, nur um Z gedreht; In Godot WallBoxes.add(pos.x, pos.z, scale.x, '
                 'scale.z, rotation.y). Actions: open_till (Schublade zum Haendler, Faehnchen springt hoch), '
                 'ring (Thekenglocke), weigh (Teller sinkt, Zeiger pendelt), idle.',
        'bones': [b[0] for b in SHOP_BONES],
    },
    'merchant_shop_far': {'notes': 'Fern-Variante ohne Rig und Empties.'},
}


def write_manifest(reports):
    p = os.path.join(OUT, 'manifest.json')
    data = {'generated_by': 'scripts/blender/merchant_kit.py', 'license': 'CC0',
            'coords': 'Werte in Blender-Koordinaten (Z oben, Front +Y); Godot = (x, z, -y). '
                      '"col" bereits in Godot-Koordinaten (center, half = halbe Ausdehnung, yaw = rotation.y).',
            'models': {}}
    for r in reports:
        n = r['name']
        m = {k: r.get(k) for k in ('tris', 'size_xyz', 'min_xyz', 'max_xyz', 'footprint', 'empties', 'actions',
                                   'pivots', 'col') if r.get(k)}
        m['budget'] = r['budget']
        m.update(NOTES.get(n, {}))
        data['models'][n] = m
    with open(p, 'w', encoding='utf-8') as fh:
        json.dump(data, fh, indent=1, ensure_ascii=False)
    return p


if __name__ == '__main__':
    main()
    print('DONE')
