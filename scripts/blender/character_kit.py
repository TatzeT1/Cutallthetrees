"""Cut All the Trees – Spielfigur (CC0, eigene Arbeit): ein Skelett, vier Outfit-Stufen, 13 Actions.

Aufruf (aus dem Repo-Root, nur headless):
    blender -b --factory-startup -P scripts/blender/character_kit.py -- [outdir] [artdir] [nopreview] [noexport]
Standard: outdir = assets/models/character, artdir = docs/art.

Ergebnis:
- `player.glb`: Armatur „player“ (18 Bones; Handgelenke heissen wrist_r/wrist_l, damit die Empties hand_r/hand_l eindeutig sind), vier geskinnte Outfit-Meshes am selben Skelett
  (`outfit_day_laborer`, `outfit_foreman`, `outfit_area_manager`, `outfit_board_member`; im Spiel
  ist immer genau eines sichtbar), Empties `hand_r`, `hand_l`, `back`, `eyes` und 13 Animationen.
- `manifest.json`: Skelett, Outfits (Dreiecke/Budget), Empties, Actions (Frames, Loop, Hinweise),
  gemessene Andockpunkte (Sitz, Schiebegriff, Leiter).
- `docs/art/preview_character.png`: Outfit-Reihe und je Action ein Bild (mit Axt, Motorsaege,
  Trage und Handkarren aus dem Repo als Vorschau-Requisiten; diese werden nicht exportiert).

Konventionen: Blender Z-up, Meter, Blick nach +Y (Godot -Z), rechte Hand auf +X.
Ursprung zwischen den Fuessen auf dem Boden. Alle Actions laufen auf der Stelle (keine Root-Motion);
Fortbewegung/Hoehe setzt der Spielcode (Richtwerte im Manifest).
Haut-Gewichte sind starr je Koerperteil, an Ellbogen, Knien, Taille und Hals weich ueberblendet.
Hand-Empties: Ursprung = Faustmitte, lokales +Y = Richtung, in die ein Werkzeug aus der Faust ragt
(passt zu den Werkzeug-Modellen: Griff im Ursprung, Arbeitsende +Y), +Z = Daumenseite.
Ruecken-Empty `back`: Schulterpunkt hinten oben (= Ursprung der Trage `yard/back_carrier.glb`).
"""

import json
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib  # noqa: E402

import kahl_kit as KK  # noqa: E402

importlib.reload(KK)
K = KK.K
KK.use_big_palette()
C = KK.C
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FPS = KK.FPS
BUDGET = 5000

# ------------------------------------------------------------------ Skelett

SIDES = (('r', 1.0), ('l', -1.0))


def bone_list():
    b = [('root', (0, 0, 0), (0, 0.2, 0), None),
         ('hips', (0, 0, 0.95), (0, 0, 1.06), 'root'),
         ('spine', (0, 0, 1.06), (0, 0, 1.26), 'hips'),
         ('chest', (0, 0, 1.26), (0, 0, 1.47), 'spine'),
         ('neck', (0, 0, 1.47), (0, 0.01, 1.56), 'chest'),
         ('head', (0, 0.01, 1.56), (0, 0.01, 1.78), 'neck')]
    for s, x in SIDES:
        b += [('upperarm_' + s, (x * 0.20, -0.01, 1.42), (x * 0.235, -0.01, 1.15), 'chest'),
              ('forearm_' + s, (x * 0.235, -0.01, 1.15), (x * 0.25, 0.0, 0.91), 'upperarm_' + s),
              ('wrist_' + s, (x * 0.25, 0.0, 0.91), (x * 0.25, 0.01, 0.80), 'forearm_' + s),
              ('thigh_' + s, (x * 0.10, 0.0, 0.93), (x * 0.10, 0.01, 0.51), 'hips'),
              ('shin_' + s, (x * 0.10, 0.01, 0.51), (x * 0.10, -0.01, 0.10), 'thigh_' + s),
              ('foot_' + s, (x * 0.10, -0.01, 0.10), (x * 0.10, 0.15, 0.03), 'shin_' + s)]
    return b


BONES = bone_list()
HEAD = {n: Vector(h) for n, h, _, _ in BONES}
TAIL = {n: Vector(t) for n, _, t, _ in BONES}

# ------------------------------------------------------------------ Geskinnter Mesh-Builder


class SMB:
    """MB mit Gewichten je Vertex. bone()/weights() setzen die Gewichte fuer alles, was danach entsteht."""

    def __init__(self):
        self.mb = K.MB()
        self.w = []
        self.cur = {'hips': 1.0}

    def sync(self):
        while len(self.w) < len(self.mb.v):
            self.w.append(dict(self.cur))

    def bone(self, name):
        return self.weights({name: 1.0})

    def weights(self, w):
        self.sync()
        self.cur = dict(w)
        return self.mb


def lerp_w(a, b, t):
    out = {}
    for k, v in a.items():
        out[k] = out.get(k, 0) + v * (1 - t)
    for k, v in b.items():
        out[k] = out.get(k, 0) + v * t
    return {k: v for k, v in out.items() if v > 1e-4}


def loft(s, rings, sides, cell_fn, cap_start=None, cap_end=None, phase=0.0):
    """rings: [(center, u, v, rx, ry, weights)]. Punkt k: center + u*cos(a)*rx + v*sin(a)*ry,
    a = 2*pi*k/sides + phase. cell_fn(seg, k, mid_angle_deg) -> Zelle oder None (Flaeche weglassen)."""
    s.sync()
    ids = []
    for c, u, v, rx, ry, w in rings:
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides + phase
            ring.append(s.mb.vert(Vector(c) + u * (math.cos(a) * rx) + v * (math.sin(a) * ry)))
            s.w.append(dict(w))
        ids.append(ring)
    for i in range(len(rings) - 1):
        mid = (Vector(rings[i][0]) + Vector(rings[i + 1][0])) / 2
        for k in range(sides):
            ang = math.degrees(2 * math.pi * (k + 0.5) / sides + phase) % 360
            cell = cell_fn(i, k, ang)
            if cell is None:
                continue
            k2 = (k + 1) % sides
            s.mb.face([ids[i][k], ids[i][k2], ids[i + 1][k2], ids[i + 1][k]], cell, False, inside=mid)
    for cap, ri, rn in ((cap_start, 0, 1), (cap_end, -1, -2)):
        if cap is None:
            continue
        c = Vector(rings[ri][0])
        d = (c - Vector(rings[rn][0])).normalized()
        tip = s.mb.vert(c + d * min(rings[ri][3], rings[ri][4]) * 0.3)
        s.w.append(dict(rings[ri][5]))
        for k in range(sides):
            s.mb.face([ids[ri][k], ids[ri][(k + 1) % sides], tip], cap, False, inside=c - d)
    s.cur = dict(rings[-1][5])
    return ids


def limb_frame(t):
    t = Vector(t).normalized()
    u = Vector((1, 0, 0))
    u = (u - t * u.dot(t)).normalized()
    v = Vector((0, 1, 0))
    v = (v - t * v.dot(t) - u * v.dot(u)).normalized()
    return u, v


def box(s, center, size, cell, rot=(0, 0, 0), bevel=0.2):
    M = Matrix.Translation(Vector(center)) @ Euler(rot, 'XYZ').to_matrix().to_4x4()
    K.add_box_mat(s.mb, M, size, lambda n: cell, bevel)


def ball(s, center, r, cell, sub=1, scale=(1, 1, 1)):
    K.add_shape(s.mb, K.ico(sub), center, (r * scale[0], r * scale[1], r * scale[2]), None, lambda n: cell,
                smooth=False)


# ------------------------------------------------------------------ Koerper

# Rumpf-Querschnitte (z, rx, ry, y-Versatz)
TORSO = [(0.86, 0.150, 0.100, 0.0), (0.95, 0.165, 0.110, 0.0), (1.00, 0.163, 0.108, 0.0),
         (1.05, 0.158, 0.104, 0.0), (1.12, 0.160, 0.106, 0.0), (1.20, 0.166, 0.110, 0.005),
         (1.28, 0.176, 0.115, 0.01), (1.36, 0.186, 0.116, 0.01), (1.42, 0.188, 0.112, 0.005),
         (1.46, 0.150, 0.098, 0.0), (1.49, 0.075, 0.062, 0.0)]


def torso_at(z):
    for (z0, a0, b0, y0), (z1, a1, b1, y1) in zip(TORSO, TORSO[1:]):
        if z0 <= z <= z1:
            t = (z - z0) / (z1 - z0)
            return a0 + (a1 - a0) * t, b0 + (b1 - b0) * t, y0 + (y1 - y0) * t
    z0, a0, b0, y0 = TORSO[0] if z < TORSO[0][0] else TORSO[-1]
    return a0, b0, y0


def torso_w(z):
    if z <= 0.98:
        return {'hips': 1.0}
    if z < 1.08:
        return lerp_w({'hips': 1.0}, {'spine': 1.0}, (z - 0.98) / 0.10)
    if z <= 1.22:
        return {'spine': 1.0}
    if z < 1.32:
        return lerp_w({'spine': 1.0}, {'chest': 1.0}, (z - 1.22) / 0.10)
    return {'chest': 1.0}


X, Y, Zv = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def shell(s, zs, grow, cell_fn, sides=12, cap_start=None, cap_end=None, extra=None):
    """Rumpf-Schale (Koerper, Weste, Sakko) entlang der Rumpf-Querschnitte, um `grow` aufgeweitet.
    extra(z) -> zusaetzliche Aufweitung (z.B. Sakko-Saum)."""
    rings = []
    for z in zs:
        rx, ry, yo = torso_at(z)
        g = grow + (extra(z) if extra else 0.0)
        rings.append((Vector((0, yo, z)), X, Y, rx + g, ry + g, torso_w(z)))
    return loft(s, rings, sides, cell_fn, cap_start, cap_end)


def is_front(a, half=32):
    return abs(a - 90) <= half


def is_back(a, half=32):
    return abs(a - 270) <= half


def body_torso(s, look):
    """look: Funktion (z0, z1, angle) -> Zelle."""
    zs = [z for z, _, _, _ in TORSO]
    shell(s, zs, 0.0, lambda i, k, a: look(zs[i], zs[i + 1], a), cap_start=look(0.86, 0.86, 0),
          cap_end=look(1.49, 1.49, 90))


def head(s, skin, hair, hair_style='short', mustache=None, stubble=False):
    # Hals
    s.weights({'chest': 0.5, 'neck': 0.5})
    loft(s, [(Vector((0, 0, 1.44)), X, Y, 0.05, 0.048, {'chest': 0.5, 'neck': 0.5}),
             (Vector((0, 0.005, 1.51)), X, Y, 0.048, 0.046, {'neck': 1.0}),
             (Vector((0, 0.01, 1.585)), X, Y, 0.046, 0.044, {'neck': 0.3, 'head': 0.7})], 8,
         lambda i, k, a: skin)
    s.bone('head')
    hd = {'head': 1.0}
    prof = [(1.545, 0.045, 0.045, 0.0), (1.575, 0.075, 0.080, 0.015), (1.62, 0.100, 0.108, 0.010),
            (1.67, 0.108, 0.112, 0.0), (1.72, 0.103, 0.108, -0.005), (1.76, 0.080, 0.086, -0.01),
            (1.785, 0.045, 0.050, -0.01)]
    chin = C('skin') if not stubble else C('glove_dark')

    def head_cell(i, k, a):
        if stubble and i in (0, 1) and 20 < a < 160:
            return chin
        return skin
    loft(s, [(Vector((0, 0.01 + y, z)), X, Y, rx, ry, hd) for z, rx, ry, y in prof], 10, head_cell,
         cap_start=chin if stubble else skin, cap_end=skin)
    dark = C('char')
    for x in (-1, 1):
        box(s, (x * 0.038, 0.117, 1.678), (0.022, 0.012, 0.030), dark, bevel=0.3)       # Augen
        box(s, (x * 0.041, 0.118, 1.712), (0.042, 0.012, 0.012), hair, rot=(0, x * 0.12, 0), bevel=0)
        box(s, (x * 0.108, 0.0, 1.665), (0.024, 0.040, 0.056), skin, bevel=0.3)         # Ohren
    box(s, (0, 0.128, 1.652), (0.030, 0.040, 0.046), skin, rot=(0.25, 0, 0), bevel=0.3)  # Nase
    box(s, (0, 0.118, 1.607), (0.046, 0.010, 0.010), C('coffee'), bevel=0)               # Mund
    if mustache is not None:
        box(s, (0, 0.124, 1.622), (0.062, 0.014, 0.016), mustache, bevel=0.3)
    # Haare: Kappe ueber dem Hinterkopf, Stirn frei
    hz = [(1.63, 0.0), (1.69, 0.0), (1.73, 0.0), (1.765, 0.0), (1.795, 0.0)]

    def hair_cell(i, k, a):
        z0 = hz[i][0]
        if z0 < 1.685 and 25 < a < 155:
            return None
        if z0 < 1.725 and 50 < a < 130:
            return None
        return hair
    rings = []
    for z, _ in hz:
        rx, ry, y = 0.0, 0.0, 0.0
        for (za, ax, ay, yy), (zb, bx, by, yb) in zip(prof, prof[1:]):
            if za <= z <= zb:
                t = (z - za) / (zb - za)
                rx, ry, y = ax + (bx - ax) * t, ay + (by - ay) * t, yy + (yb - yy) * t
        if z > prof[-1][0]:
            rx, ry, y = 0.03, 0.034, -0.01
        rings.append((Vector((0, 0.01 + y - 0.004, z)), X, Y, rx + 0.012, ry + 0.012, hd))
    loft(s, rings, 10, hair_cell, cap_end=hair)
    if hair_style == 'messy':
        for (x, y, rz, ry) in ((-0.05, 0.03, 0.4, -0.3), (0.03, 0.06, -0.3, 0.35), (0.06, -0.04, 0.8, 0.2),
                               (-0.02, -0.07, -0.6, -0.25)):
            box(s, (x, y, 1.80), (0.05, 0.035, 0.03), hair, rot=(0.3, ry, rz), bevel=0)
    elif hair_style == 'parted':
        box(s, (-0.03, 0.065, 1.783), (0.09, 0.05, 0.022), hair, rot=(0.35, -0.15, 0), bevel=0.3)


def arms(s, colors, cuff=None, shoulder=None):
    """colors: 6 Zellen fuer die Segmente Schulter->Handgelenk; cuff: Zelle fuer das letzte Segment."""
    for side, x in SIDES:
        ua, fa, hb = 'upperarm_' + side, 'forearm_' + side, 'wrist_' + side
        sh, el, wr = HEAD[ua], HEAD[fa], HEAD[hb]
        rs = [(0.0, 0.054, {ua: 1.0}), (0.45, 0.050, {ua: 1.0}), (0.85, 0.046, {ua: 0.8, fa: 0.2}),
              (1.0, 0.044, {ua: 0.5, fa: 0.5}), (1.15, 0.043, {ua: 0.2, fa: 0.8}), (1.6, 0.040, {fa: 1.0}),
              (1.97, 0.035, {fa: 0.7, hb: 0.3})]
        rings = []
        for f, r, w in rs:
            p = sh.lerp(el, f) if f <= 1.0 else el.lerp(wr, f - 1.0)
            t = (el - sh) if f <= 1.0 else (wr - el)
            u, v = limb_frame(t)
            rings.append((p, u, v, r, r * 0.95, w))
        segc = list(colors) + ([cuff] if cuff else [])
        loft(s, rings, 8, lambda i, k, a: segc[min(i, len(segc) - 1)] if not (cuff and i == 5) else cuff)
        s.bone(ua)
        ball(s, sh + Vector((x * 0.005, 0, -0.005)), 0.06, shoulder or colors[0], sub=1, scale=(1, 0.95, 1))


def hands(s, cell, ring=None, watch=None):
    for side, x in SIDES:
        s.bone('wrist_' + side)
        c = Vector((x * 0.25, 0.012, 0.845))
        box(s, c, (0.072, 0.092, 0.092), cell, bevel=0.35)
        box(s, c + Vector((-x * 0.03, 0.045, 0.02)), (0.030, 0.032, 0.046), cell, rot=(0.3, 0, 0), bevel=0.3)
        if ring is not None and side == 'r':
            box(s, c + Vector((-x * 0.02, 0.048, -0.02)), (0.02, 0.02, 0.012), ring, bevel=0)
        if watch is not None and side == 'l':
            s.bone('forearm_' + side)
            box(s, Vector((x * 0.249, 0.0, 0.925)), (0.078, 0.078, 0.03), watch, bevel=0.2)


def legs(s, pants, knee=None, patch=None):
    for side, x in SIDES:
        th, sh, ft = 'thigh_' + side, 'shin_' + side, 'foot_' + side
        hp, kn, an = HEAD[th], HEAD[sh], HEAD[ft]
        rs = [(-0.05, 0.090, {th: 1.0}), (0.35, 0.084, {th: 1.0}), (0.80, 0.072, {th: 1.0}),
              (0.90, 0.066, {th: 0.8, sh: 0.2}), (1.0, 0.063, {th: 0.5, sh: 0.5}),
              (1.10, 0.061, {th: 0.2, sh: 0.8}), (1.40, 0.057, {sh: 1.0}), (1.75, 0.050, {sh: 1.0}),
              (1.95, 0.045, {sh: 1.0})]
        rings = []
        for f, r, w in rs:
            p = hp.lerp(kn, f) if f <= 1.0 else kn.lerp(an, f - 1.0)
            t = (kn - hp) if f <= 1.0 else (an - kn)
            u, v = limb_frame(t)
            rings.append((p, u, v, r, r * 1.02, w))

        def cell(i, k, a, side=side):
            if patch is not None and side == 'l' and i == 4 and 60 < a < 120:
                return patch
            return pants
        loft(s, rings, 8, cell)
        if knee is not None:
            s.weights({th: 0.5, sh: 0.5})
            box(s, kn + Vector((0, 0.065, 0.0)), (0.10, 0.03, 0.11), knee, bevel=0.3)


def shoes(s, cell, sole, length=0.27, width=0.11, height=0.085, shaft=None, shaft_top=0.0, rim=None):
    """Schuh/Stiefel. shaft: Zelle fuer einen Schaft bis shaft_top (z) am Schienbein."""
    for side, x in SIDES:
        sh, ft = 'shin_' + side, 'foot_' + side
        s.bone(ft)
        box(s, (x * 0.10, 0.045, height / 2 + 0.012), (width, length, height), cell, bevel=0.35)
        box(s, (x * 0.10, 0.045, 0.008), (width + 0.006, length + 0.008, 0.016), sole, bevel=0)
        if shaft is not None:
            kn, an = HEAD[sh], HEAD[ft]
            f_top = (kn.z - shaft_top) / (kn.z - an.z)
            p0, p1 = kn.lerp(an, 1.02), kn.lerp(an, f_top)
            u, v = limb_frame(an - kn)
            rings = [(p0, u, v, 0.062, 0.066, {ft: 0.5, sh: 0.5}), (p0.lerp(p1, 0.5), u, v, 0.064, 0.068, {sh: 1.0}),
                     (p1, u, v, 0.068, 0.072, {sh: 1.0})]
            loft(s, rings, 8, lambda i, k, a: shaft)
            if rim is not None:
                loft(s, [(p1 + Vector((0, 0, -0.005)), u, v, 0.072, 0.076, {sh: 1.0}),
                         (p1 + Vector((0, 0, 0.02)), u, v, 0.072, 0.076, {sh: 1.0})], 8, lambda i, k, a: rim)


def belt(s, cell, z=1.0, buckle=None):
    shell(s, [z - 0.02, z + 0.02], 0.008, lambda i, k, a: cell)
    if buckle is not None:
        rx, ry, yo = torso_at(z)
        s.weights(torso_w(z))
        box(s, (0, yo + ry + 0.012, z), (0.045, 0.012, 0.035), buckle, bevel=0)


def vest(s, open_front=False, badge=None):
    zs = [0.99, 1.05, 1.10, 1.25, 1.30, 1.40, 1.45]
    orange, stripe = C('orange'), C('chrome')

    def cell(i, k, a):
        z0 = zs[i]
        if z0 >= 1.40 and not (is_front(a, 40) or is_back(a, 40)):
            return None   # Armausschnitt
        if open_front and z0 >= 1.25 and is_front(a):
            return None   # V-Ausschnitt: Hemd und Krawatte bleiben sichtbar
        if i in (1, 3):
            return stripe
        return orange
    shell(s, zs, 0.016, cell)
    # Saum unten dunkler, Taschen
    s.weights({'spine': 0.5, 'hips': 0.5})
    for x in (-1, 1):
        rx, ry, yo = torso_at(1.15)
        box(s, (x * 0.085, yo + ry + 0.022, 1.16), (0.07, 0.012, 0.06), C('orange_dark'), bevel=0)
    if badge is not None:
        s.weights({'chest': 1.0})
        rx, ry, yo = torso_at(1.35)
        box(s, (-0.10, yo + ry + 0.022, 1.35), (0.05, 0.008, 0.03), badge, bevel=0)


def tie_collar(s, tie, collar):
    s.bone('chest')
    for x in (-1, 1):
        box(s, (x * 0.032, 0.072, 1.478), (0.05, 0.022, 0.032), collar, rot=(0.6, x * 0.5, 0), bevel=0)
    box(s, (0, 0.104, 1.44), (0.036, 0.026, 0.032), tie, rot=(0.4, 0, 0), bevel=0.3)
    rx, ry, yo = torso_at(1.33)
    box(s, (0, yo + ry + 0.006, 1.34), (0.05, 0.008, 0.16), tie, rot=(-0.05, 0, 0), bevel=0)
    s.bone('spine')
    rx, ry, yo = torso_at(1.18)
    box(s, (0, yo + ry + 0.006, 1.19), (0.056, 0.008, 0.15), tie, bevel=0)
    box(s, (0, yo + ry + 0.006, 1.115), (0.04, 0.008, 0.04), tie, rot=(0, math.radians(45), 0), bevel=0)


def jacket(s, cloth, lapel, buttons, pocket):
    zs = [0.84, 0.95, 1.05, 1.12, 1.20, 1.28, 1.36, 1.42, 1.46, 1.485]

    def cell(i, k, a):
        z0 = zs[i]
        if z0 >= 1.20 and is_front(a):
            return None
        if z0 >= 1.20 and (abs(a - 45) < 16 or abs(a - 135) < 16):
            return lapel
        return cloth
    shell(s, zs, 0.02, cell, extra=lambda z: max(0.0, (0.97 - z)) * 0.25)
    for z in (1.07, 0.97):
        rx, ry, yo = torso_at(z)
        s.weights(torso_w(z))
        box(s, (0, yo + ry + 0.024, z), (0.02, 0.012, 0.02), buttons, bevel=0.3)
    s.bone('chest')
    rx, ry, yo = torso_at(1.36)
    box(s, (-0.11, yo + ry + 0.02, 1.37), (0.05, 0.012, 0.022), pocket, bevel=0)     # Einstecktuch
    box(s, (-0.075, yo + ry + 0.024, 1.42), (0.016, 0.012, 0.016), buttons, bevel=0)  # Anstecknadel


def helmet(s, shell_cell, brim_cell, band=None, ridge=None):
    s.bone('head')
    hd = {'head': 1.0}
    prof = [(1.705, 0.124, 0.130, -0.003), (1.76, 0.120, 0.126, -0.003), (1.81, 0.100, 0.106, -0.004),
            (1.845, 0.062, 0.066, -0.005), (1.862, 0.025, 0.027, -0.005)]
    loft(s, [(Vector((0, 0.01 + y, z)), X, Y, rx, ry, hd) for z, rx, ry, y in prof], 12,
         lambda i, k, a: (band if (band is not None and i == 0) else shell_cell), cap_end=shell_cell)
    # Krempe: flacher Ring, vorn als Schirm verlaengert
    n = 12
    c0 = Vector((0, 0.007, 1.705))
    top_in, top_out, bot_out, bot_in = [], [], [], []
    for k in range(n):
        a = 2 * math.pi * k / n
        ca, sa = math.cos(a), math.sin(a)
        front = max(0.0, sa) ** 2
        ri = Vector((ca * 0.122, sa * 0.128, 0))
        ro = Vector((ca * 0.150, sa * (0.156 + 0.05 * front), -0.012 * front))
        top_in.append(s.mb.vert(c0 + ri + Vector((0, 0, 0.004))))
        top_out.append(s.mb.vert(c0 + ro + Vector((0, 0, 0.002))))
        bot_out.append(s.mb.vert(c0 + ro + Vector((0, 0, -0.010))))
        bot_in.append(s.mb.vert(c0 + ri + Vector((0, 0, -0.008))))
    s.sync()
    rim = band if band is not None else brim_cell
    for k in range(n):
        k2 = (k + 1) % n
        mid_r = (s.mb.v[top_in[k]] + s.mb.v[top_out[k2]]) / 2
        s.mb.face([top_in[k], top_in[k2], top_out[k2], top_out[k]], brim_cell, False,
                  inside=mid_r - Vector((0, 0, 0.05)))
        s.mb.face([bot_in[k], bot_in[k2], bot_out[k2], bot_out[k]], brim_cell, False,
                  inside=mid_r + Vector((0, 0, 0.05)))
        s.mb.face([top_out[k], top_out[k2], bot_out[k2], bot_out[k]], rim, False, inside=c0)
    if ridge is not None:
        box(s, (0, 0.0, 1.853), (0.032, 0.15, 0.024), ridge, rot=(0, 0, 0), bevel=0.3)


# ------------------------------------------------------------------ Outfits

def tank_top(shirt, skin, pants):
    def look(z0, z1, a):
        if z0 < 0.995:
            return pants
        if z0 >= 1.46:
            return skin
        if z0 >= 1.36 and not (is_front(a, 32) or is_back(a, 32)):
            return skin
        return shirt
    return look


def tee(shirt, pants, neck_skin):
    def look(z0, z1, a):
        if z0 < 0.995:
            return pants
        if z0 >= 1.46:
            return neck_skin
        return shirt
    return look


def outfit_day_laborer(s):
    skin, shirt, pants = C('skin'), C('white', 5), C('container_blue')
    body_torso(s, tank_top(shirt, skin, pants))
    belt(s, C('cardboard_dark'))
    head(s, skin, C('wood_dark', 2), 'messy', stubble=True)
    arms(s, [skin] * 6)
    hands(s, skin)
    legs(s, pants, patch=C('cardboard'))
    green = C('tarp_green')
    shoes(s, green, C('rubber'), length=0.28, width=0.12, height=0.095, shaft=green, shaft_top=0.42,
          rim=C('plastic_dark'))


def outfit_foreman(s):
    skin, shirt, pants = C('skin'), C('navy', 4), C('asphalt', 4)
    body_torso(s, tee(shirt, pants, shirt))
    belt(s, C('black'), buckle=C('chrome'))
    vest(s, badge=C('white', 5))
    head(s, skin, C('wood', 2), 'short', mustache=C('wood', 1))
    arms(s, [shirt, skin, skin, skin, skin, skin], shoulder=shirt)
    hands(s, C('glove'))
    legs(s, pants, knee=C('rubber'))
    brown = C('wood_dark', 3)
    shoes(s, brown, C('rubber'), length=0.28, width=0.12, height=0.09, shaft=brown, shaft_top=0.20)
    helmet(s, C('signal', 3), C('signal', 4), ridge=C('signal', 4))


def outfit_area_manager(s):
    skin, shirt, pants = C('skin'), C('gas_blue'), C('cardboard')
    body_torso(s, tee(shirt, pants, shirt))
    belt(s, C('lacquer'), buckle=C('chrome'))
    tie_collar(s, C('ribbon'), shirt)
    vest(s, open_front=True)
    head(s, skin, C('wood_dark', 3), 'parted')
    arms(s, [shirt] * 6)
    hands(s, skin)
    legs(s, pants)
    shoes(s, C('lacquer'), C('black'), length=0.28, width=0.105, height=0.075)
    helmet(s, C('white', 5), C('white', 6), ridge=C('white', 6))


def outfit_board_member(s):
    skin, shirt, suit = C('skin'), C('white', 6), C('navy', 2)
    body_torso(s, tee(shirt, suit, shirt))
    tie_collar(s, C('ribbon'), shirt)
    jacket(s, suit, C('navy', 1), C('gold'), C('ribbon'))
    head(s, skin, C('concrete', 5), 'parted')
    arms(s, [suit] * 5, cuff=shirt)
    hands(s, skin, ring=C('gold'), watch=C('gold'))
    legs(s, suit)
    shoes(s, C('black'), C('char'), length=0.285, width=0.105, height=0.075)
    helmet(s, C('white', 6), C('white', 6), band=C('gold'), ridge=C('gold_light'))


OUTFITS = [
    ('day_laborer', 'Tagelöhner', 'Day Laborer', outfit_day_laborer,
     'Gummistiefel, Unterhemd, geflickte Jeans, Bartstoppeln. Kein Helm (Kostenstelle offen).'),
    ('foreman', 'Vorarbeiter', 'Foreman', outfit_foreman,
     'Warnweste mit Reflexstreifen, gelber Helm, Arbeitshandschuhe, Knieschoner, Schnurrbart.'),
    ('area_manager', 'Bereichsleiter', 'Area Manager', outfit_area_manager,
     'Hellblaues Hemd, rote Krawatte im offenen V der Warnweste, weißer Helm, Chinos, Halbschuhe.'),
    ('board_member', 'Vorstand', 'Board Member', outfit_board_member,
     'Dunkler Anzug mit Goldknöpfen und Einstecktuch, weißer Helm mit Goldrand, Siegelring, Golduhr.'),
]


def build_outfit(name, fn, arm):
    s = SMB()
    fn(s)
    s.sync()
    obj = KK.build(s.mb, name)
    groups = {}
    for i, w in enumerate(s.w):
        tot = sum(w.values())
        for b, val in w.items():
            groups.setdefault(b, {}).setdefault(round(val / tot, 4), []).append(i)
    for b in [n for n, _, _, _ in BONES]:
        vg = obj.vertex_groups.new(name=b)
        for val, idx in groups.get(b, {}).items():
            vg.add(idx, val, 'REPLACE')
    unknown = set(groups) - {n for n, _, _, _ in BONES}
    assert not unknown, unknown
    obj.parent = arm
    mod = obj.modifiers.new('Armature', 'ARMATURE')
    mod.object = arm
    return obj


# ------------------------------------------------------------------ Posen / Actions
# Pose-Dict: {bone: (x, y, z) Grad, gedreht um die ARMATUR-Achsen im Ruhe-Rahmen des Bones}
# und {'@hips': (x, y, z) m Versatz der Huefte}. Vorzeichen (Blick +Y, rechts +X):
#   X+ : Glied nach vorn heben (Oberschenkel/Arm), Unterarm beugen; Rumpf/Kopf X+ = nach hinten.
#   Schienbein X- = Knie beugen. Fuss X+ = Zehen hoch. Hand X+ = Werkzeug kippt nach oben.
#   Y : rechter Arm/rechtes Bein nach aussen = Y-, links Y+.  Z+ : Drehung nach links (von oben CCW).

THIGH, SHIN = 0.42, 0.41


def deg(v):
    return tuple(math.radians(a) for a in v)


def mirror(rot):
    x, y, z = rot
    return (x, -y, -z)


def sym(p, bone, rot_r, rot_l=None):
    p[bone + '_r'] = tuple(rot_r)
    p[bone + '_l'] = tuple(rot_l) if rot_l is not None else mirror(rot_r)


def ground(p, extra=0.0):
    """Setzt die Hueftenhoehe so, dass der tiefste Knoechel auf Ruhehoehe (Fuss am Boden) liegt."""
    zs = []
    for s in 'rl':
        th = p.get('thigh_' + s, (0, 0, 0))
        sh = p.get('shin_' + s, (0, 0, 0))
        a, b = math.radians(th[0]), math.radians(th[0] + sh[0])
        spread = math.cos(math.radians(th[1]))
        zs.append(0.93 - (THIGH * math.cos(a) + SHIN * math.cos(b)) * spread)
    dz = 0.10 - min(zs) + extra
    x, y, z = p.get('@hips', (0, 0, 0))
    p['@hips'] = (x, y, z + dz)
    return p


def flat_feet(p, amount=1.0):
    for s in 'rl':
        th = p.get('thigh_' + s, (0, 0, 0))[0]
        sh = p.get('shin_' + s, (0, 0, 0))[0]
        x, y, z = p.get('foot_' + s, (0, 0, 0))
        p['foot_' + s] = (x - (th + sh) * amount, y, z)
    return p


def stand_pose():
    p = {}
    sym(p, 'thigh', (3, -2, 0))
    sym(p, 'shin', (-6, 0, 0))
    sym(p, 'upperarm', (2, -5, 0))
    sym(p, 'forearm', (10, 0, 0))
    flat_feet(p)
    return ground(p)


def idle_pose(t):
    ph = 2 * math.pi * t
    s = math.sin(ph)
    p = stand_pose()
    p['spine'] = (-1 + 0.8 * s, 0, 0)
    p['chest'] = (1.5 * s, 0, 0)
    p['head'] = (-1, 0, 6 * math.sin(ph))
    sym(p, 'upperarm', (2 + 2 * s, -5, 0))
    sym(p, 'forearm', (10 + 3 * s, 0, 0))
    p['@hips'] = (p['@hips'][0], p['@hips'][1], p['@hips'][2] - 0.004 * (1 - math.cos(ph)))
    return p


def gait(t, amp=25.0, bias=0.0, knee=40.0, arm=20.0, elbow=15.0, lean=-3.0, twist=6.0, extra=0.0):
    ph = 2 * math.pi * t
    s, c = math.sin(ph), math.cos(ph)
    p = {}
    for side, sg in (('r', 1.0), ('l', -1.0)):
        ss, cc = s * sg, c * sg
        th = bias + amp * ss
        sh = -(6 + knee * max(0.0, cc))
        p['thigh_' + side] = (th, -2 * sg, 0)
        p['shin_' + side] = (sh, 0, 0)
        p['foot_' + side] = (-(th + sh) * 0.85, 0, 0)
        p['upperarm_' + side] = (-arm * ss, -6 * sg, 0)
        p['forearm_' + side] = (elbow + 0.5 * elbow * max(0.0, -ss), 0, 0)
    p['hips'] = (0, 0, twist * s)
    p['spine'] = (lean, 0, -twist * 0.8 * s)
    p['chest'] = (0, 0, -twist * 0.9 * s)
    p['head'] = (-lean * 0.6, 0, twist * 0.6 * s)
    return ground(p, extra)


def walk_pose(t):
    return gait(t)


def run_pose(t):
    c = math.cos(2 * math.pi * t)
    return gait(t, amp=36, bias=10, knee=80, arm=38, elbow=75, lean=-12, twist=9, extra=0.035 * abs(c))


def carry_pose(t):
    p = gait(t, amp=19, knee=34, arm=0, lean=-12, twist=4)
    s = math.sin(2 * math.pi * t)
    sym(p, 'upperarm', (18 + 2 * s, 0, 14))
    sym(p, 'forearm', (118, 0, 0))
    sym(p, 'wrist', (-25, 0, 0))
    p['head'] = (12, 0, 2 * s)
    return p


def push_pose(t):
    p = gait(t, amp=24, bias=-4, knee=40, arm=0, lean=-20, twist=3)
    s = math.sin(2 * math.pi * t)
    p['chest'] = (-4, 0, -2 * s)
    p['head'] = (22, 0, 0)
    sym(p, 'upperarm', (72 + 2 * s, 0, 6))
    sym(p, 'forearm', (12, 0, 0))
    sym(p, 'wrist', (-80, 0, 0))
    return p


def stairs_pose(t):
    p = gait(t, amp=28, bias=18, knee=52, arm=16, elbow=20, lean=-8, twist=4)
    return p


def ladder_pose(t):
    s = math.sin(2 * math.pi * t)
    p = {}
    for side, sg in (('r', 1.0), ('l', -1.0)):
        ss = s * sg
        p['upperarm_' + side] = (128 + 18 * ss, -4 * sg, 10 * sg)
        p['forearm_' + side] = (26 - 16 * ss, 0, 0)
        p['wrist_' + side] = (-30, 0, 0)
        th = 48 - 32 * ss
        sh = -(th * 1.7)
        p['thigh_' + side] = (th, -5 * sg, 0)
        p['shin_' + side] = (sh, 0, 0)
        p['foot_' + side] = (-(th + sh), 0, 0)
    p['spine'] = (2, 0, 0)
    p['head'] = (8, 0, 3 * s)
    p['hips'] = (0, 0, -4 * s)
    p['@hips'] = (0, 0.04, 0.0)
    return p


def sit_pose(t):
    s = math.sin(2 * math.pi * t)
    p = {}
    sym(p, 'thigh', (88, -5, 0))
    sym(p, 'shin', (-84, 0, 0))
    sym(p, 'foot', (-4, 0, 0))
    p['spine'] = (6, 0, 0)
    p['chest'] = (0, 0, 2.5 * s)
    p['head'] = (-6, 0, -3 * s)
    p['upperarm_r'] = (52, -3 * s, 20)
    p['upperarm_l'] = (52, -3 * s, -20)
    sym(p, 'forearm', (38, 0, 0))
    sym(p, 'wrist', (-55, 0, 0))
    p['@hips'] = (0, 0.0, -0.45)
    return p


def stance(p, crouch=0.0, wide=7.0):
    """Arbeitsstand: linker Fuss vorn, Beine leicht gegraetscht, optional in die Knie."""
    p['thigh_l'] = (14 + crouch, wide, 0)
    p['shin_l'] = (-16 - crouch * 1.6, 0, 0)
    p['thigh_r'] = (-8 + crouch, -wide, 0)
    p['shin_r'] = (-6 - crouch * 1.6, 0, 0)
    flat_feet(p)
    return ground(p)


def chop_overhead_keys():
    def ready():
        p = {'spine': (-6, 0, 0), 'head': (4, 0, 0)}
        sym(p, 'upperarm', (60, 0, 26))
        sym(p, 'forearm', (25, 0, 0))
        p['wrist_r'] = (-10, 0, 0)
        p['wrist_l'] = (-10, 0, 0)
        return stance(p, 4)

    def windup(lift=170):
        p = {'spine': (8, 0, 0), 'chest': (4, 0, 0), 'head': (-10, 0, 0)}
        sym(p, 'upperarm', (lift, 0, 14))
        sym(p, 'forearm', (38, 0, 0))
        sym(p, 'wrist', (25, 0, 0))
        return stance(p, 0)

    def strike(d=0):
        p = {'spine': (-26 - d, 0, 0), 'chest': (-8, 0, 0), 'head': (22, 0, 0)}
        sym(p, 'upperarm', (46 - d, 0, 22))
        sym(p, 'forearm', (6, 0, 0))
        sym(p, 'wrist', (-38, 0, 0))
        return stance(p, 14)
    return [(1, ready()), (12, windup()), (16, windup(176)), (21, strike()), (25, strike(4)), (37, ready())]


def chop_side_keys():
    def base(chest_z, spine_z, hips_z, arm_z=22, hand=-72, lift=76):
        p = {'hips': (0, 0, hips_z), 'spine': (-8, 0, spine_z), 'chest': (0, 0, chest_z),
             'head': (4, 0, -(chest_z + spine_z + hips_z) * 0.6)}
        sym(p, 'upperarm', (lift, 0, arm_z))
        sym(p, 'forearm', (12, 0, 0))
        sym(p, 'wrist', (hand, 0, 0))
        return stance(p, 8, wide=10)
    return [(1, base(0, 0, 0)), (10, base(-42, -14, -10, arm_z=8, hand=-55, lift=84)),
            (13, base(-46, -16, -12, arm_z=6, hand=-50, lift=86)), (17, base(30, 10, 8, arm_z=26, hand=-86)),
            (21, base(46, 14, 12, arm_z=30, hand=-90, lift=70)), (33, base(0, 0, 0))]


def saw_pose(t):
    ph = 2 * math.pi * t
    j = 1.4 * math.sin(3 * ph) + 0.7 * math.sin(5 * ph)
    p = {'spine': (-16, 0, 0), 'chest': (0, 0, -10), 'head': (16, 0, 8)}
    p['upperarm_r'] = (30 + j, 0, 12)
    p['forearm_r'] = (52, 0, 0)
    p['wrist_r'] = (-72 + j, 0, 0)
    p['upperarm_l'] = (48 + j, 0, -34)
    p['forearm_l'] = (56, 0, 0)
    p['wrist_l'] = (-62, 0, 0)
    stance(p, 14)
    x, y, z = p['@hips']
    p['@hips'] = (x, y, z + 0.003 * math.sin(4 * ph))
    return p


def jump_keys():
    def crouch(depth=1.0, arms_back=True):
        p = {'spine': (-20 * depth, 0, 0), 'head': (14 * depth, 0, 0)}
        sym(p, 'thigh', (50 * depth, -3, 0))
        sym(p, 'shin', (-88 * depth, 0, 0))
        sym(p, 'upperarm', ((-40 if arms_back else 35) * depth, -10, 0))
        sym(p, 'forearm', (20, 0, 0))
        flat_feet(p)
        return ground(p)
    launch = {'spine': (4, 0, 0)}
    sym(launch, 'thigh', (-4, -2, 0))
    sym(launch, 'shin', (-4, 0, 0))
    sym(launch, 'foot', (-35, 0, 0))
    sym(launch, 'upperarm', (150, -12, 0))
    sym(launch, 'forearm', (15, 0, 0))
    ground(launch, 0.07)
    apex = {'spine': (-6, 0, 0), '@hips': (0, 0, 0.0)}
    sym(apex, 'thigh', (48, -4, 0))
    sym(apex, 'shin', (-75, 0, 0))
    sym(apex, 'foot', (10, 0, 0))
    sym(apex, 'upperarm', (115, -22, 0))
    sym(apex, 'forearm', (30, 0, 0))
    return [(1, stand_pose()), (7, crouch()), (11, launch), (17, apex), (23, crouch(0.8, arms_back=False)),
            (29, stand_pose())]


def enter_keys():
    step = {'spine': (-10, 0, 0), 'head': (12, 0, 0), '@hips': (0, 0.04, 0.03)}
    step['upperarm_r'] = (142, 0, 10)
    step['forearm_r'] = (22, 0, 0)
    step['wrist_r'] = (-20, 0, 0)
    step['upperarm_l'] = (40, 6, 0)
    step['forearm_l'] = (35, 0, 0)
    step['thigh_l'] = (78, 4, 0)
    step['shin_l'] = (-96, 0, 0)
    step['foot_l'] = (18, 0, 0)
    step['thigh_r'] = (0, -3, 0)
    step['shin_r'] = (-4, 0, 0)
    pull = {'spine': (-16, 0, 0), 'head': (16, 0, 0), '@hips': (0, 0.08, 0.10)}
    pull['upperarm_r'] = (112, 0, 12)
    pull['forearm_r'] = (65, 0, 0)
    pull['upperarm_l'] = (60, 6, -10)
    pull['forearm_l'] = (50, 0, 0)
    pull['thigh_l'] = (42, 4, 0)
    pull['shin_l'] = (-52, 0, 0)
    pull['foot_l'] = (8, 0, 0)
    pull['thigh_r'] = (-24, -3, 0)
    pull['shin_r'] = (-62, 0, 0)
    pull['foot_r'] = (-20, 0, 0)
    swing = {'spine': (0, 0, 0), 'chest': (0, 0, 10), 'head': (0, 0, -6), '@hips': (0, 0.03, -0.30)}
    sym(swing, 'thigh', (70, -5, 0))
    sym(swing, 'shin', (-76, 0, 0))
    sym(swing, 'upperarm', (42, 0, 14))
    sym(swing, 'forearm', (42, 0, 0))
    return [(1, stand_pose()), (10, step), (20, pull), (30, swing), (40, sit_pose(0.0))]


def sampled(fn, frames, steps):
    return [(1 + frames * i / steps, fn((i % steps) / steps)) for i in range(steps + 1)]


ACTIONS = [
    # name, keys, loop, hinweis (DE), Richtwerte
    ('idle', sampled(idle_pose, 48, 8), True, 'Stehen, Atmen, Kopf schaut sich leicht um.', {}),
    ('walk', sampled(walk_pose, 24, 8), True, 'Gehen auf der Stelle; Schrittlaenge ca. 0,7 m.',
     {'speed_mps': 1.4}),
    ('run', sampled(run_pose, 16, 8), True, 'Laufen auf der Stelle, Oberkoerper vorgeneigt.', {'speed_mps': 3.8}),
    ('jump', jump_keys(), False, 'Absprung bei Frame 11, Scheitel 17, Landung 23. Hoehe setzt der Spielcode.',
     {'takeoff_frame': 11, 'land_frame': 23}),
    ('chop_overhead', chop_overhead_keys(), True,
     'Beidhaendiger Hieb von oben (Axt in hand_r, linke Hand fuehrt). Treffer bei Frame 21.', {'hit_frame': 21}),
    ('chop_side', chop_side_keys(), True,
     'Waagrechter Hieb von rechts nach links (Axt in hand_r). Treffer bei Frame 17.', {'hit_frame': 17}),
    ('saw_hold', sampled(saw_pose, 24, 12), True,
     'Motorsaege auf Hueftehoehe, hinterer Griff in hand_r, vorderer bei hand_l; leichtes Vibrieren.', {}),
    ('carry_logs', sampled(carry_pose, 28, 8), True,
     'Gehen mit der Trage (back_carrier am Empty back); Haende an den Schulterriemen.', {'speed_mps': 1.1}),
    ('push_cart', sampled(push_pose, 24, 8), True,
     'Schieben, vorgebeugt, Haende am Querholm (siehe anchors.push_cart_hands).', {'speed_mps': 1.2}),
    ('enter_vehicle', enter_keys(), False,
     'Einsteigen: Griff, Tritt, Hochziehen, Eindrehen; endet exakt in der sit_drive-Pose. Der Spielcode '
     'schiebt den Ursprung waehrend des Clips von der Tuer zum Sitz (anchors.seat_hips). Aussteigen = rueckwaerts.',
     {}),
    ('climb_ladder', sampled(ladder_pose, 32, 8), True,
     'Leiter hoch, diagonal Hand/Fuss im Wechsel; Leiter ca. 0,35 m vor dem Ursprung.',
     {'rise_per_cycle_m': 0.6}),
    ('climb_stairs', sampled(stairs_pose, 28, 8), True, 'Treppe hoch, Stufenhoehe ca. 0,18 m.',
     {'rise_per_cycle_m': 0.36, 'forward_per_cycle_m': 0.56}),
    ('sit_drive', sampled(sit_pose, 48, 8), True, 'Sitzen am Lenkrad mit leichtem Lenken.', {}),
]


def apply_pose(arm, pose, prev):
    for pb in arm.pose.bones:
        B = pb.bone.matrix_local.to_3x3()
        Bi = B.inverted()
        rot = pose.get(pb.name)
        Ra = Euler(deg(rot), 'XYZ').to_matrix() if rot else Matrix.Identity(3)
        q = (Bi @ Ra @ B).to_quaternion()
        if pb.name in prev and q.dot(prev[pb.name]) < 0:
            q.negate()
        prev[pb.name] = q.copy()
        pb.rotation_quaternion = q
        loc = pose.get('@' + pb.name)
        pb.location = (Bi @ Vector(loc)) if loc else Vector((0, 0, 0))


def make_action(arm, name, keys):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act
    prev = {}
    for f, pose in keys:
        apply_pose(arm, pose, prev)
        for pb in arm.pose.bones:
            pb.keyframe_insert('rotation_quaternion', frame=f)
            pb.keyframe_insert('location', frame=f)
    act.frame_range = (keys[0][0], keys[-1][0])
    try:
        act.use_frame_range = True
    except Exception:
        pass
    return act


def reset_pose(arm):
    if arm.animation_data:
        arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
    bpy.context.view_layer.update()


# ------------------------------------------------------------------ Aufbau

def build_all():
    KK.clear_scene()
    arm = KK.make_armature('player', BONES)
    for pb in arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    outfits = [build_outfit('outfit_' + oid, fn, arm) for oid, _, _, fn, _ in OUTFITS]
    em = {
        'hand_r': (KK.empty('hand_r', (0.25, 0.012, 0.845), arm, 'wrist_r'), 'wrist_r',
                   'Werkzeug rechte Hand (Faustmitte; +Y = Arbeitsende, +Z = Daumen)'),
        'hand_l': (KK.empty('hand_l', (-0.25, 0.012, 0.845), arm, 'wrist_l'), 'wrist_l',
                   'Werkzeug/zweiter Griff linke Hand (wie hand_r)'),
        'back': (KK.empty('back', (0.0, 0.0, 1.47), arm, 'chest'), 'chest',
                 'Trage (yard/back_carrier.glb, Ursprung = Schulterpunkt), +Y = Blickrichtung'),
        'eyes': (KK.empty('eyes', (0.0, 0.10, 1.68), arm, 'head'), 'head',
                 'Augenhoehe/Kamera-Ziel (Ego-Kamera, Third-Person-Blickpunkt)'),
    }
    acts = [make_action(arm, n, keys) for n, keys, _, _, _ in ACTIONS]
    KK.stash_actions(arm, acts)
    reset_pose(arm)
    return arm, outfits, em, acts


def world_at(arm, act, frame, objs):
    KK.set_pose_from_action(arm, act, frame)
    bpy.context.view_layer.update()
    out = {o.name: [round(c, 3) for c in o.matrix_world.translation] for o in objs}
    return out


def measure(arm, em, acts):
    by = {a.name: a for a in acts}
    hips = arm.pose.bones['hips']

    def hips_at(act, f):
        KK.set_pose_from_action(arm, by[act], f)
        bpy.context.view_layer.update()
        return [round(c, 3) for c in (arm.matrix_world @ hips.head)]
    objs = [em['hand_r'][0], em['hand_l'][0], em['back'][0], em['eyes'][0]]
    a = {
        'seat_hips': {'value': hips_at('sit_drive', 1),
                      'info': 'Hueftgelenk-Mitte in sit_drive (H-Punkt): Ursprung so setzen, dass dieser Punkt '
                              'auf dem Sitz-H-Punkt des Fahrzeugs liegt; Sitzflaeche ca. 0,08 m darunter.'},
        'drive_hands': {'value': world_at(arm, by['sit_drive'], 1, objs[:2]),
                        'info': 'Haende am Lenkrad in sit_drive (Frame 1).'},
        'push_cart_hands': {'value': world_at(arm, by['push_cart'], 1, objs[:2]),
                            'info': 'Haende am Schiebegriff (push_cart, Frame 1); yard/hand_cart: Empty handle.'},
        'carry_back': {'value': world_at(arm, by['carry_logs'], 1, objs[2:3]),
                       'info': 'Lage des Empties back beim Tragen (carry_logs, Frame 1).'},
        'ladder_hands_top': {'value': world_at(arm, by['climb_ladder'], 9, objs[:2]),
                             'info': 'Haende an der Leiter (climb_ladder, Frame 9, rechte Hand oben).'},
        'idle_eyes': {'value': world_at(arm, by['idle'], 1, objs[3:4]), 'info': 'Augenhoehe im Stand.'},
    }
    reset_pose(arm)
    return a


def write_manifest(out_dir, arm, outfits, em, acts, anchors, glb_info):
    bpy.context.view_layer.update()
    reps = {}
    for (oid, de, en, _, desc), obj in zip(OUTFITS, outfits):
        r = KK.report([obj], BUDGET)
        reps[oid] = {'name_de': de, 'name_en': en, 'mesh': obj.name, 'tris': r['tris'], 'budget': BUDGET,
                     'ok': r['ok'], 'size_xyz': r['size_xyz'], 'min_xyz': r['min_xyz'], 'max_xyz': r['max_xyz'],
                     'description': desc}
    actions = {}
    for (n, keys, loop, info, extra), act in zip(ACTIONS, acts):
        f0, f1 = int(keys[0][0]), int(keys[-1][0])
        d = {'frames': [f0, f1], 'seconds': round((f1 - f0) / FPS, 3), 'loop': loop, 'info': info}
        d.update(extra)
        actions[n] = d
    man = {
        'generated_by': 'scripts/blender/character_kit.py',
        'license': 'CC0',
        'model': 'player.glb',
        'coordinates': 'Blender-Koordinaten (Z oben, Blick +Y, rechts +X); in Godot: (x, z, -y).',
        'height_m': {'body': 1.795, 'with_helmet': 1.862},
        'origin': 'Boden, Mitte zwischen den Fuessen',
        'fps': FPS,
        'root_motion': False,
        'skeleton': {
            'armature': arm.name,
            'bones': [{'name': n, 'parent': p, 'head': [round(c, 3) for c in h], 'tail': [round(c, 3) for c in t]}
                      for n, h, t, p in BONES],
            'skinning': 'starr je Koerperteil, an Ellbogen/Knien/Taille/Hals weich ueberblendet (max. 2 Bones)',
        },
        'outfits': reps,
        'outfit_order': [o[0] for o in OUTFITS],
        'outfit_usage': 'Alle vier Meshes haengen am selben Skelett; genau eines sichtbar schalten.',
        'empties': {k: {'bone': b, 'pos': [round(c, 3) for c in e.matrix_world.translation], 'info': info}
                    for k, (e, b, info) in em.items()},
        'tool_hints': {
            'chop_overhead': {'hand_r': 'tools/axe_basic.glb, tools/axe_steel.glb, tools/ladder/hatchet.glb, '
                                        'tools/ladder/splitting_axe.glb'},
            'chop_side': {'hand_r': 'Aexte wie oben'},
            'saw_hold': {'hand_r': 'tools/chainsaw.glb, tools/ladder/chainsaw.glb'},
            'carry_logs': {'back': 'yard/back_carrier.glb'},
            'push_cart': {'between_hands': 'yard/hand_cart.glb (Empty handle auf anchors.push_cart_hands)'},
            'small_tools': {'hand_r': 'tools/ladder/* (toothpick, pocket_knife, ... ) mit idle/chop_side'},
        },
        'actions': actions,
        'anchors': anchors,
        'palette': 'build_palette (256x256, eingebettet)',
        'glb': glb_info,
    }
    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, 'manifest.json'), 'w', encoding='utf-8') as fh:
        json.dump(man, fh, indent=1, ensure_ascii=False)
    return man


# ------------------------------------------------------------------ Vorschau

def import_prop(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in new if o.parent is None or o.parent not in new]
    return new, roots


def hang(roots, target):
    for r in roots:
        r.parent = target
        r.matrix_parent_inverse = Matrix.Identity(4)
        r.location = (0, 0, 0)


def render_previews(arm, outfits, em, acts, art_dir):
    tmp = os.path.join(art_dir, '_char_tmp')
    os.makedirs(tmp, exist_ok=True)
    by = {a.name: a for a in acts}
    models = os.path.join(ROOT, 'assets', 'models')
    props = {}
    for key, rel, target in (('axe', 'tools/axe_basic.glb', 'hand_r'), ('saw', 'tools/chainsaw.glb', 'hand_r'),
                             ('carrier', 'yard/back_carrier.glb', 'back'), ('cart', 'yard/hand_cart.glb', None)):
        p = os.path.join(models, rel)
        if not os.path.exists(p):
            continue
        new, roots = import_prop(p)
        for o in new:
            if o.animation_data:
                o.animation_data.action = None
        if target:
            hang(roots, em[target][0])
        props[key] = (new, roots)

    def show_props(keys):
        for k, (new, _) in props.items():
            for o in new:
                o.hide_render = k not in keys

    panels = []
    for i, (oid, de, _, _, _) in enumerate(OUTFITS):
        panels.append((de, i, 'idle', 1, ()))
    plan = [('walk', 7, 0, ()), ('run', 5, 1, ()), ('jump', 17, 2, ()), ('chop_overhead', 12, 0, ('axe',)),
            ('chop_side', 17, 1, ('axe',)), ('saw_hold', 1, 0, ('saw',)), ('carry_logs', 7, 0, ('carrier',)),
            ('push_cart', 7, 1, ('cart',)), ('enter_vehicle', 20, 2, ()), ('climb_ladder', 9, 1, ()),
            ('climb_stairs', 7, 2, ()), ('sit_drive', 1, 3, ())]
    for name, f, oi, pr in plan:
        panels.append((name, oi, name, f, pr))
    paths = []
    for idx, (label, oi, act, frame, pr) in enumerate(panels):
        for j, o in enumerate(outfits):
            o.hide_render = j != oi
        show_props(pr)
        KK.set_pose_from_action(arm, by[act], frame)
        bpy.context.view_layer.update()
        if 'cart' in pr and 'cart' in props:
            hr, hl = em['hand_r'][0].matrix_world.translation, em['hand_l'][0].matrix_world.translation
            mid = (hr + hl) / 2
            for r in props['cart'][1]:
                r.rotation_euler = (0, 0, math.pi)
                r.location = (mid.x, mid.y + 1.52, mid.z - 0.84)
        t = KK.title(label.upper() if idx >= 4 else label, (0, 0, 2.05), 0.12, rot_z=math.radians(145))
        p = os.path.join(tmp, 'p%02d.png' % idx)
        KK.render_view((0, 0, 1.0), 2.2, (360, 470), p, elev_deg=14, yaw_deg=145)
        KK.remove([t])
        paths.append(p)
    for o in outfits:
        o.hide_render = False
    for k, (new, _) in props.items():
        KK.remove(new)
    reset_pose(arm)
    out = KK.grid_images(paths, os.path.join(art_dir, 'preview_character.png'), cols=6)
    try:
        os.rmdir(tmp)
    except OSError:
        pass
    return out


# ------------------------------------------------------------------ main

def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    flags = {a for a in argv if a in ('nopreview', 'noexport')}
    pos = [a for a in argv if a not in flags]
    out_dir = os.path.abspath(pos[0]) if len(pos) > 0 else os.path.join(ROOT, 'assets', 'models', 'character')
    art_dir = os.path.abspath(pos[1]) if len(pos) > 1 else os.path.join(ROOT, 'docs', 'art')
    bpy.context.scene.render.fps = FPS
    arm, outfits, em, acts = build_all()
    anchors = measure(arm, em, acts)
    glb_info = {}
    if 'noexport' not in flags:
        path = os.path.join(out_dir, 'player.glb')
        KK.export([arm] + outfits + [e for e, _, _ in em.values()], path, animations=True)
        glb_info = KK.verify_glb(path)
        glb_info['bytes'] = os.path.getsize(path)
    man = write_manifest(out_dir, arm, outfits, em, acts, anchors, glb_info)
    print('CHAR_REPORT', json.dumps({k: (v['tris'], v['ok'], v['size_xyz']) for k, v in man['outfits'].items()}))
    print('CHAR_GLB', json.dumps(glb_info))
    print('CHAR_ANCHORS', json.dumps(anchors))
    if 'nopreview' not in flags:
        print('CHAR_PREVIEW', render_previews(arm, outfits, em, acts, art_dir))


if __name__ == '__main__':
    main()
