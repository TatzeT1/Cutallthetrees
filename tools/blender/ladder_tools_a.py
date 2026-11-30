"""KAHLSCHLAG - Werkzeug-Leiter, Teil A (CC0, eigene Arbeit), prozedural:
Zahnstocher, Bastelschere, Taschenmesser, Brotmesser, Gartenschere.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/ladder_tools_a.py -- [noexport] [nopreview] [<name> ...]

Ausgabe:
    assets/models/tools/ladder/  toothpick.glb, craft_scissors.glb, pocket_knife.glb, bread_knife.glb,
                                 pruning_shears.glb
    docs/art/preview_ladder_tools_a.png  (Zeile 1: Ego-Ansicht Ruhe, Zeile 2: 3/4-Produktansicht,
                                          Zeile 3: Ego-Ansicht inspect, Frame 18)

Konventionen (wie scripts/blender/tools_fp.py): Meter, Echtmassstab (Zahnstocher Faktor 3),
Blender Z-up (glTF/Godot Y-up), Ursprung = Griffpunkt der rechten Hand, Arbeitsende entlang +Y,
oben +Z. EINE Palettentextur `build_palette` (kahl_kit.use_big_palette).
Rig: Armatur mit Bone `root` im Griffpunkt (Bewegung des ganzen Werkzeugs) plus Teil-Bones:
    craft_scissors  blade_a (obere Klinge + Griffauge rechts, coral, Namensschild), blade_b (untere
                    Klinge + Griffauge links, tuerkis); Drehpunkt Schraube, Achse Z.
    pruning_shears  blade (Schneidklinge oben + unterer Griff), hook (Gegenhaken unten + oberer Griff
                    mit Sperre); Drehpunkt Bolzen, Achse X.
Actions: idle (48 Frames = 2 s, nahtlos), strike (10 Frames = 0,4 s, Start = Ende),
         inspect (36 Frames = 1,5 s: anheben, um die Griffachse rollen, Arbeitsende zum Spieler).
Die Faust in der Vorschau ist nur ein Vorschau-Requisit und wird nicht exportiert.
"""

import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

_HERE = os.path.dirname(os.path.abspath(globals().get('__file__', 'tools/blender/ladder_tools_a.py')))
REPO = os.path.abspath(os.path.join(_HERE, '..', '..'))
sys.path.insert(0, os.path.join(REPO, 'scripts', 'blender'))
import importlib  # noqa: E402

import tools_fp as T  # noqa: E402  (laedt kahl_kit neu -> danach erst die grosse Palette setzen)
import kahl_kit as KK  # noqa: E402

K = KK.K
KK.use_big_palette()
C = KK.C

OUT = os.path.join(REPO, 'assets', 'models', 'tools', 'ladder')
PREV_PATH = os.path.join(REPO, 'docs', 'art', 'preview_ladder_tools_a.png')
TMP = os.path.join(REPO, 'build', 'tmp_ladder_tools_a')
TAU = 2 * math.pi
NAMES = ('toothpick', 'craft_scissors', 'pocket_knife', 'bread_knife', 'pruning_shears')


# ------------------------------------------------------------------ Geometrie-Helfer

def slab(mb, M, cols, thick, cell_fn):
    """Flaches, geschlossenes Profilteil (Klinge, Saege, Haken). cols: Spalten entlang der Laenge, jede
    eine Liste von Reihen (u, v) im lokalen (Y, Z)-Profil; Dicke entlang lokal X (+-thick).
    thick: Liste je Reihe oder fn(i, r). cell_fn(i, r, tag) mit tag 'side' | 'a' (erste Reihe) |
    'b' (letzte Reihe) | 'cap'."""
    tf = thick if callable(thick) else (lambda i, r: thick[r])
    n, R = len(cols), len(cols[0])
    V, cents = [], []
    for i, col in enumerate(cols):
        row = []
        for r, (u, v) in enumerate(col):
            t = tf(i, r)
            row.append((mb.vert(M @ Vector((t, u, v))), mb.vert(M @ Vector((-t, u, v)))))
        V.append(row)
        cents.append(M @ Vector((0, sum(p[0] for p in col) / R, sum(p[1] for p in col) / R)))
    for i in range(n - 1):
        ins = (cents[i] + cents[i + 1]) / 2
        for r in range(R - 1):
            for s in (0, 1):
                mb.face([V[i][r][s], V[i + 1][r][s], V[i + 1][r + 1][s], V[i][r + 1][s]], cell_fn(i, r, 'side'),
                        False, inside=ins)
        for r, tag in ((0, 'a'), (R - 1, 'b')):
            mb.face([V[i][r][0], V[i + 1][r][0], V[i + 1][r][1], V[i][r][1]], cell_fn(i, r, tag), False,
                    inside=ins)
    for i, j in ((0, 1), (n - 1, n - 2)):
        ring = [V[i][r][0] for r in range(R)] + [V[i][r][1] for r in reversed(range(R))]
        mb.face(ring, cell_fn(i, 0, 'cap'), False, inside=cents[j])


def torus(mb, M, rx, ry, rt, nseg, nside, cell_fn, smooth=True):
    """Ovaler Ring in der lokalen XY-Ebene (Mittellinie Ellipse rx/ry), Rohrradius rt."""
    rings, cs = [], []
    for i in range(nseg):
        a = TAU * i / nseg
        c = Vector((rx * math.cos(a), ry * math.sin(a), 0))
        nrm = Vector((math.cos(a) / rx, math.sin(a) / ry, 0)).normalized()
        rings.append([mb.vert(M @ (c + (nrm * math.cos(TAU * k / nside) + Vector((0, 0, 1)) *
                                        math.sin(TAU * k / nside)) * rt)) for k in range(nside)])
        cs.append(M @ c)
    for i in range(nseg):
        i2 = (i + 1) % nseg
        for k in range(nside):
            k2 = (k + 1) % nside
            mb.face([rings[i][k], rings[i2][k], rings[i2][k2], rings[i][k2]], cell_fn(i, k), smooth,
                    inside=(cs[i] + cs[i2]) / 2)


def tri_count(mb):
    return sum(len(f[0]) - 2 for f in mb.f)


# ------------------------------------------------------------------ Rig / Actions

IDLE_F, STRIKE_F, INSPECT_F = 48, 10, 36


def make_rig(name, extra_bones=()):
    bones = [('root', (0, 0, 0), (0, 0.05, 0), None)] + list(extra_bones)
    arm = KK.make_armature(name, bones)
    for b in arm.data.bones:
        b.use_deform = False
    return arm


def idle_keys(amp=1.0):
    keys = []
    for f in range(0, IDLE_F + 1, 6):
        ph = TAU * f / IDLE_F
        keys.append((f, {'root': {'rot': (0.014 * amp * math.sin(ph), 0.010 * amp * math.sin(2 * ph),
                                          0.008 * amp * math.sin(ph + math.sin(ph))),
                                  'loc': (0.0, 0.0012 * amp * math.sin(2 * ph), 0.0025 * amp * math.sin(ph))}}))
    keys[-1] = (IDLE_F, keys[0][1])
    return keys


def inspect_keys(lift=1.0, parts_open=None):
    """Anheben und zum Spieler holen, um die Griffachse rollen (ca. 110-140 Grad), Spitze hoch, Flachseite
    zur Kamera, halten mit leichter Drift, zurueck. parts_open: Pose der Teil-Bones waehrend der Ansicht."""
    po = parts_open or {}

    def rot(roll, pitch, yaw):
        # erst um die eigene Griffachse rollen, dann Spitze heben, dann zur Bildmitte drehen
        R = Matrix.Rotation(yaw, 3, 'Z') @ Matrix.Rotation(pitch, 3, 'X') @ Matrix.Rotation(roll, 3, 'Y')
        return tuple(R.to_euler('XYZ'))
    a = KK.merge({'root': {'rot': rot(-1.95, INSPECT_PITCH, INSPECT_YAW),
                           'loc': (-0.025 * lift, -0.012 * lift, 0.055 * lift)}}, po)
    b = KK.merge({'root': {'rot': rot(-2.40, INSPECT_PITCH + 0.08, INSPECT_YAW + 0.1),
                           'loc': (-0.03 * lift, -0.015 * lift, 0.06 * lift)}}, po)
    return [(0, {}), (10, a), (26, b), (INSPECT_F, {})]


INSPECT_PITCH, INSPECT_YAW = 0.65, 0.0   # Rollen ~110-140 Grad nach aussen: Flachseite zur Kamera


def finish_actions(arm, strike, inspect=None, idle_amp=1.0, strike_linear=False):
    acts = [KK.make_action(arm, 'idle', idle_keys(idle_amp)),
            KK.make_action(arm, 'strike', strike, linear=strike_linear),
            KK.make_action(arm, 'inspect', inspect or inspect_keys())]
    KK.stash_actions(arm, acts)
    return acts


# ------------------------------------------------------------------ 1 Zahnstocher

def build_toothpick():
    """6,5 cm x 3 = 19,5 cm, Durchmesser 2 mm x 3 = 6 mm. Spitze +Y intakt, hinten abgebrochen (zackig).
    Griffpunkt 1/3 vom abgebrochenen Ende."""
    KK.clear_scene()
    rng = random.Random(7)
    mb = K.MB()
    S = 10
    yb, y0, y1, yt, r = -0.065, -0.047, 0.098, 0.130, 0.003
    ring_def = [(yb, 0.0019), (y0, r), (0.02, r * 0.985), (y1, r)]
    rings = []
    for j, (y, rr) in enumerate(ring_def):
        ring = []
        for k in range(S):
            a = TAU * k / S
            yy = y + (rng.uniform(-0.0035, 0.0025) if j == 0 else 0.0)
            ring.append(mb.vert((rr * math.cos(a), yy, rr * math.sin(a))))
        rings.append(ring)

    def cell(j, k):
        top = math.sin(TAU * (k + 0.5) / S) > 0.35
        return C('wood_light', 4 if top else 3) if j != 0 else C('wood_light', 3 if top else 2)
    for j in range(len(rings) - 1):
        mid = Vector((0, (ring_def[j][0] + ring_def[j + 1][0]) / 2, 0))
        for k in range(S):
            k2 = (k + 1) % S
            mb.face([rings[j][k], rings[j][k2], rings[j + 1][k2], rings[j + 1][k]], cell(j, k), True, inside=mid)
    tip = mb.vert((0, yt, 0))
    for k in range(S):
        mb.face([rings[-1][k], rings[-1][(k + 1) % S], tip], C('wood_light', 5 if k < S // 2 else 4), True,
                inside=(0, y1, 0))
    # Bruchstelle: zackiger Faecher, frisches helles Holz
    brk = mb.vert((0.0004, yb - 0.0015, -0.0003))
    for k in range(S):
        mb.face([rings[0][k], rings[0][(k + 1) % S], brk], C('wood_light', 6 if k % 2 else 5), False,
                inside=(0, yb + 0.01, 0))
    # abstehender Splitter an der Bruchkante
    a = mb.vert((0.0012, yb + 0.003, 0.0011))
    b = mb.vert((0.0018, yb + 0.003, -0.0004))
    c = mb.vert((0.0016, yb - 0.0075, 0.0006))
    d = mb.vert((0.0008, yb + 0.002, 0.0003))
    for f in ([a, b, c], [b, d, c], [d, a, c], [a, d, b]):
        mb.face(f, C('wood_light', 5), False, inside=(0.0013, yb + 0.0005, 0.0004))
    arm = make_rig('toothpick')
    obj = KK.build(mb, 'toothpick_mesh')
    KK.attach(obj, arm, 'root')
    jab = [(0, {}),
           (2, {'root': {'loc': (0.0, 0.055, 0.004), 'rot': (-0.05, 0.0, 0.02)}}),
           (3, {'root': {'loc': (0.0, 0.004, 0.0), 'rot': (0.02, 0.0, 0.0)}}),
           (5, {'root': {'loc': (-0.006, 0.06, 0.007), 'rot': (-0.07, 0.1, 0.05)}}),
           (6, {'root': {'loc': (0.0, 0.003, 0.001)}}),
           (8, {'root': {'loc': (0.005, 0.05, 0.0), 'rot': (-0.03, -0.08, -0.04)}}),
           (STRIKE_F, {})]
    finish_actions(arm, jab, inspect_keys(0.8), strike_linear=True)
    return arm, [obj], []


# ------------------------------------------------------------------ 2 Bastelschere

SC_PIV = Vector((0, 0.042, 0))


def scissor_half(mb, side):
    """side +1: Haelfte A (Klinge oben/links, Griffauge rechts, coral, Namensschild);
    -1: Haelfte B (Klinge unten/rechts, Griffauge links, tuerkis)."""
    s = side
    zc = 0.0008 * s
    # Profil (u = Welt-Y, v = Welt-X); Dicke entlang Welt-Z  (lokal X->Z, Y->Y, Z->X)
    M = Matrix(((0, 0, 1, 0), (0, 1, 0, 0), (1, 0, 0, zc), (0, 0, 0, 1)))
    e = 0.0012 * s           # Schneide (zur anderen Klinge)
    yt, hw = 0.105, 0.0031   # Mittelpunkt der Rundung, halbe Breite an der Spitze
    cols = []
    for y in (0.028, 0.034, 0.042, 0.060, 0.080, yt):
        sp = -s * (0.0075 - (0.0075 - 0.005) * max(0.0, (y - 0.042)) / (yt - 0.042))
        if y < 0.034:
            sp = -s * 0.0062
        cols.append([(y, e), (y, sp)])
    cx = (e + (-s * 0.005)) / 2
    for th in (35, 62, 82):
        t = math.radians(th)
        cols.append([(yt + hw * math.sin(t), cx + s * hw * math.cos(t)),
                     (yt + hw * math.sin(t), cx - s * hw * math.cos(t))])

    def bc(i, r, tag):
        if tag == 'a':
            return C('chrome')
        if tag == 'cap':
            return C('stainless')
        return C('stainless')
    slab(mb, M, cols, [0.0008, 0.0008], bc)
    # Kunststoffgriff: Schaft + Griffauge
    fam = 'coral' if s > 0 else 'turq'
    zp = 0.0022 * s
    a = Vector((0.0045 * -s * -1, 0.040, zp))       # beim Drehpunkt, auf der Seite des Griffauges
    loop_c = Vector((0.0165 * s, -0.006, zp)) if s > 0 else Vector((-0.0155, -0.004, zp))
    rx, ry = (0.0125, 0.0105) if s > 0 else (0.0115, 0.0095)
    b = loop_c + Vector((-0.004 * s, ry * 0.9, 0))
    d = (b - a)
    Ms = K.frame_matrix((a + b) / 2, d, x_hint=(1, 0, 0))
    KK.box_m(mb, Ms, (0.0105, d.length + 0.004, 0.0058), fam, base=3, bevel=0.45)
    Mt = Matrix.Translation(loop_c)
    torus(mb, Mt, rx, ry, 0.0033, 14, 6,
          lambda i, k: C(fam, 4 if math.sin(TAU * k / 6) > 0.4 else (2 if math.sin(TAU * k / 6) < -0.4 else 3)))
    if s > 0:
        # Namensschild (Papieraufkleber) oben auf dem Schaft, lesbar von links (Kameraseite)
        top = (a + b) / 2 + Vector((0, 0, 0.0029))
        KK.box_m(mb, K.frame_matrix(top + Vector((0, 0, 0.0002)), d, x_hint=(1, 0, 0)),
                 (0.0074, 0.033, 0.0005), 'paper', bevel=0.0)
        rd = d.normalized()                         # Leserichtung: zum Griff hin (lesbar von -X, der Kameraseite)
        lx = -rd
        ly = Vector((0, 0, 1))
        lz = lx.cross(ly)
        Mx = Matrix((lx, ly, lz)).transposed().to_4x4()
        Mx.translation = top + Vector((0, 0, 0.00045))
        KK.add_text_flat(mb, 'KLASSE 4B', Mx, 0.0036, C('blue'), offset=0.0001)


def build_scissors():
    KK.clear_scene()
    arm = make_rig('craft_scissors', [('blade_a', tuple(SC_PIV), tuple(SC_PIV + Vector((0, 0.05, 0))), 'root'),
                                      ('blade_b', tuple(SC_PIV), tuple(SC_PIV + Vector((0, 0.05, 0))), 'root')])
    parts = []
    for side, bn in ((1, 'blade_a'), (-1, 'blade_b')):
        mb = K.MB()
        scissor_half(mb, side)
        ob = KK.build(mb, 'craft_scissors_' + bn)
        KK.attach(ob, arm, bn)
        parts.append(ob)
    mb = K.MB()
    KK.cyl(mb, SC_PIV + Vector((0, 0, -0.0028)), SC_PIV + Vector((0, 0, 0.0030)), 0.0026, 8, 'chrome',
           cap_name='stainless')
    KK.cyl(mb, SC_PIV + Vector((0, 0, 0.0030)), SC_PIV + Vector((0, 0, 0.0036)), 0.0018, 8, 'stainless',
           cap_name='steel')
    ob = KK.build(mb, 'craft_scissors_screw')
    KK.attach(ob, arm, 'root')
    parts.append(ob)
    op = math.radians(17.5)
    strike = [(0, {}),
              (3, {'blade_a': {'rot': (0, 0, op)}, 'blade_b': {'rot': (0, 0, -op)},
                   'root': {'rot': (0.03, 0, 0), 'loc': (0, -0.006, 0)}}),
              (5, {'root': {'rot': (-0.04, 0, 0), 'loc': (0, 0.012, 0)}}),
              (7, {'root': {'rot': (0.01, 0, 0)}}),
              (STRIKE_F, {})]
    half = math.radians(11)
    finish_actions(arm, strike, inspect_keys(0.9, {'blade_a': {'rot': (0, 0, half)},
                                                   'blade_b': {'rot': (0, 0, -half)}}))
    return arm, parts, []


# ------------------------------------------------------------------ 3 Taschenmesser

def build_pocket_knife():
    """Rote Schalen, Stahl-Platinen (oben/unten sichtbar), Hauptklinge nach +Y, Saege halb ausgeklappt
    (40 Grad nach oben), Schluesselring hinten. Kein Logo."""
    KK.clear_scene()
    mb = K.MB()
    S = 10
    prof = [(-0.0465, 0.0050, 0.0062), (-0.0450, 0.0072, 0.0095), (-0.0415, 0.0080, 0.0110),
            (0.0415, 0.0080, 0.0110), (0.0450, 0.0072, 0.0095), (0.0465, 0.0050, 0.0062)]
    rings = [(0.0, y, 0.0, rx, rz) for y, rx, rz in prof]

    def body_cell(i, k):
        if k in (2, 7):
            return C('steel', 6) if k == 2 else C('steel', 4)   # Platinen (Ruecken oben/unten)
        if i in (0, len(rings) - 2):
            return C('roof', 2)
        return C('roof', 4 if k in (1, 3) else 3)
    T.oval_tube(mb, rings, S, body_cell, smooth=False, cap_start=C('roof', 2), cap_end=C('roof', 2))
    # Nieten auf beiden Schalen
    for y in (-0.036, 0.036):
        for sx in (-1, 1):
            KK.cyl(mb, (sx * 0.0074, y, 0.0), (sx * 0.0087, y, 0.0), 0.0024, 6, 'chrome', cap_name='stainless')
    # Hauptklinge (Drop-Point), Drehpunkt vorne, Schicht x = -0.002
    def spine(y):
        if y < 0.085:
            return 0.0055 + 0.001 * min(1.0, (y - 0.033) / 0.02)
        t = (y - 0.085) / (0.113 - 0.085)
        return 0.0065 * (1 - t * t) + 0.0006 * t * t

    def edge(y):
        if y < 0.05:
            return -0.004 - 0.0035 * (y - 0.033) / 0.017
        if y < 0.09:
            return -0.0075
        t = (y - 0.09) / (0.113 - 0.09)
        return -0.0075 * (1 - t) ** 1.6 - 0.0006 * t
    cols = []
    for y in (0.033, 0.040, 0.050, 0.065, 0.080, 0.090, 0.098, 0.105, 0.110, 0.113):
        sp, ed = spine(y), edge(y)
        cols.append([(y, sp), (y, ed + 0.45 * (sp - ed)), (y, ed)])

    def blade_cell(i, r, tag):
        if tag == 'b':
            return C('chrome')
        if tag == 'side':
            return C('stainless') if r == 0 else C('chrome')
        return C('stainless')
    slab(mb, Matrix.Translation((-0.0022, 0, 0.0)), cols, [0.0011, 0.0010, 0.00025], blade_cell)
    # Nagelhau (dunkle Kerbe) auf beiden Seiten der Klinge
    for sx in (-1, 1):
        KK.box(mb, (sx * 0.0012 - 0.0022, 0.056, 0.0035), (0.0004, 0.008, 0.0012), 'steel', base=2, bevel=0.0)
    # Saege, halb ausgeklappt, Zaehne aussen (lokal +Z)
    scols = []
    yy = [0.0, 0.006]
    y = 0.010
    while y < 0.056:
        yy += [y, y + 0.002]
        y += 0.004
    yy += [0.058, 0.062]
    for j, y in enumerate(yy):
        if y < 0.009:
            top = 0.0042
        elif y >= 0.058:
            top = 0.0035 if y < 0.06 else 0.0
        else:
            top = 0.0052 if (j % 2 == 0) else 0.0036
        scols.append([(y, top), (y, -0.0045 if y < 0.06 else -0.003)])
    Msaw = Matrix.Translation((0.0026, 0.040, 0.001)) @ Matrix.Rotation(math.radians(40), 4, 'X')
    slab(mb, Msaw, scols, [0.0006, 0.0006],
         lambda i, r, tag: C('chrome') if tag == 'a' else C('stainless'))
    # Schluesselring hinten
    Mr = Matrix.Translation((0.0, -0.0505, 0.0)) @ Matrix.Rotation(math.radians(90), 4, 'Y')
    torus(mb, Mr, 0.0062, 0.0062, 0.0010, 10, 4, lambda i, k: C('chrome') if k < 2 else C('stainless'))
    arm = make_rig('pocket_knife')
    obj = KK.build(mb, 'pocket_knife_mesh')
    KK.attach(obj, arm, 'root')
    saw = [(0, {}),
           (3, {'root': {'loc': (0.0, 0.055, -0.004), 'rot': (-0.04, 0, 0.03)}}),
           (7, {'root': {'loc': (0.0, -0.035, 0.002), 'rot': (0.03, 0, -0.02)}}),
           (STRIKE_F, {})]
    finish_actions(arm, saw, inspect_keys(0.85))
    return arm, [obj], []


# ------------------------------------------------------------------ 4 Brotmesser

def build_bread_knife():
    """33 cm: Holzgriff 12 cm mit drei Nieten und Stahlzwinge, Klinge 21 cm mit Wellenschliff unten (-Z),
    ein Brotkruemel hinten oben am Griff."""
    KK.clear_scene()
    mb = K.MB()
    rings = [(0, -0.064, -0.001, 0.0072, 0.0100), (0, -0.0605, -0.001, 0.0093, 0.0132),
             (0, -0.035, 0.0, 0.0097, 0.0138), (0, 0.0, 0.0005, 0.0092, 0.0128),
             (0, 0.035, 0.001, 0.0089, 0.0123), (0, 0.051, 0.001, 0.0088, 0.0121)]
    S = 8

    def hcell(i, k):
        if i == 0:
            return C('wood', 2)
        up = math.sin(TAU * (k + 0.5) / S)
        return C('wood', 4 if up > 0.5 else (2 if up < -0.5 else 3))
    T.oval_tube(mb, rings, S, hcell, smooth=True, cap_start=C('wood', 2), cap_end=C('wood', 2))
    T.oval_tube(mb, [(0, 0.049, 0.001, 0.0091, 0.0124), (0, 0.054, 0.001, 0.0095, 0.0128),
                     (0, 0.061, 0.0, 0.0068, 0.0102)], S,
                lambda i, k: C('stainless') if math.sin(TAU * (k + 0.5) / S) > 0 else C('steel', 5),
                smooth=True, cap_start=C('steel', 4), cap_end=C('steel', 5))
    for y in (-0.041, -0.010, 0.022):
        KK.cyl(mb, (-0.0102, y, 0.0005), (0.0102, y, 0.0005), 0.0024, 6, 'chrome', cap_name='stainless')
    # Klinge
    E = -0.019

    def spine(y):
        if y < 0.232:
            return 0.009
        t = min(1.0, (y - 0.232) / 0.038)
        return max(E + 0.004, E + (0.009 - E) * math.sqrt(max(0.0, 1 - t * t)))
    edge_pts = [(0.057, -0.0115), (0.063, -0.0175)]
    N, y0, y1 = 14, 0.069, 0.252
    p = (y1 - y0) / N
    for j in range(N):
        yb = y0 + j * p
        edge_pts += [(yb, E), (yb + p * 0.33, E + 0.0022), (yb + p * 0.67, E + 0.0022)]
    edge_pts += [(y1, E), (0.259, E + 0.0012), (0.265, E + 0.0028), (0.2685, E + 0.0045)]
    cols = []
    for y, ez in edge_pts:
        sp = spine(y)
        base = min(ez, E + 0.0012) if y < 0.255 else ez
        gr = base + 0.40 * (sp - base) if y > 0.064 else ez + 0.5 * (sp - ez)
        cols.append([(y, sp), (y, gr), (y, ez)])

    def bc(i, r, tag):
        if tag == 'b':
            return C('chrome')
        if tag == 'a':
            return C('stainless')
        if tag == 'side':
            return C('stainless') if r == 0 else C('chrome')
        return C('stainless')
    slab(mb, Matrix(), cols, [0.0010, 0.0008, 0.0002], bc)
    # Brotkruemel hinten oben auf dem Griff
    K.add_shape(mb, K.ico(1), (-0.0025, -0.0525, 0.0142), (0.0034, 0.0029, 0.0024), random.Random(3),
                lambda n: C('ochre', 2) if n.z > 0.35 else C('cream', 2), jitter=0.22, smooth=False, rot=0.5)
    arm = make_rig('bread_knife')
    obj = KK.build(mb, 'bread_knife_mesh')
    KK.attach(obj, arm, 'root')
    saw = [(0, {}),
           (3, {'root': {'loc': (0.0, 0.085, -0.008), 'rot': (-0.05, 0, 0.02)}}),
           (7, {'root': {'loc': (0.0, -0.045, -0.004), 'rot': (0.02, 0, -0.02)}}),
           (STRIKE_F, {})]
    finish_actions(arm, saw, inspect_keys(1.0))
    return arm, [obj], []


# ------------------------------------------------------------------ 5 Gartenschere

PS_PIV = Vector((0, 0.050, 0.0))


def build_pruning_shears():
    """Bypass-Gartenschere 21 cm: Schneidklinge oben (Teil 'blade' samt unterem Griff), gebogener
    Gegenhaken unten (Teil 'hook' samt oberem Griff mit Sperre). Feder zwischen den Griffen, Bolzen."""
    KK.clear_scene()
    arm = make_rig('pruning_shears', [('blade', tuple(PS_PIV), tuple(PS_PIV + Vector((0, 0.05, 0))), 'root'),
                                      ('hook', tuple(PS_PIV), tuple(PS_PIV + Vector((0, 0.05, 0))), 'root')])

    def grip(mb, sgn):
        """sgn +1 oberer Griff, -1 unterer Griff (Stahlarm + gruene Griffschale)."""
        steel = [(0, 0.008, 0.0120 * sgn, 0.0050, 0.0058), (0, 0.030, 0.0085 * sgn, 0.0046, 0.0054),
                 (0, 0.046, 0.0045 * sgn, 0.0042, 0.0050)]   # oval_tube erwartet steigendes Y
        T.oval_tube(mb, steel, 8, lambda i, k: C('steel', 5 if math.sin(TAU * k / 8) * sgn > 0.3 else 4),
                    smooth=True, cap_start=C('steel', 4), cap_end=C('steel', 4))
        gp = [(0.010, 0.0115, 0.0068, 0.0076), (0.004, 0.0124, 0.0086, 0.0098), (-0.030, 0.0160, 0.0090, 0.0108),
              (-0.065, 0.0205, 0.0088, 0.0106), (-0.088, 0.0240, 0.0094, 0.0114), (-0.094, 0.0250, 0.0080, 0.0095)]
        rr = [(0.0, y, z * sgn, rx, rz) for y, z, rx, rz in reversed(gp)]   # steigendes Y

        def gc(i, k):
            up = math.sin(TAU * k / 8) * sgn
            if i == len(gp) - 2:
                return C('green', 1)
            return C('green', 4 if up > 0.3 else (2 if up < -0.3 else 3))
        T.oval_tube(mb, rr, 8, gc, smooth=True, cap_start=C('green', 2), cap_end=C('green', 2))

    # Teil 'blade': Schneidklinge oben + unterer Griff
    mb = K.MB()
    sp = [(0.036, 0.0135), (0.045, 0.0150), (0.058, 0.0142), (0.072, 0.0122), (0.088, 0.0098), (0.102, 0.0070),
          (0.114, 0.0040), (0.121, 0.0018), (0.125, 0.0003)]
    ed = [-0.0125, -0.0112, -0.0040, -0.0022, -0.0024, -0.0022, -0.0014, -0.0007, -0.0003]
    cols = []
    for (y, s), e in zip(sp, ed):
        cols.append([(y, s), (y, e + 0.38 * (s - e)), (y, e)])
    slab(mb, Matrix.Translation((0.0022, 0, 0)), cols, [0.0017, 0.0015, 0.0003],
         lambda i, r, tag: C('chrome') if (tag == 'b' or (tag == 'side' and r == 1)) else C('stainless'))
    grip(mb, -1)
    blade = KK.build(mb, 'pruning_shears_blade')
    KK.attach(blade, arm, 'blade')
    # Teil 'hook': Gegenhaken unten + oberer Griff + Sperre
    mb = K.MB()
    top = [(0.036, 0.0120), (0.045, 0.0100), (0.056, 0.0025), (0.068, 0.0003), (0.082, -0.0008), (0.094, 0.0004),
           (0.103, 0.0035), (0.109, 0.0072), (0.112, 0.0098)]
    bot = [-0.0130, -0.0150, -0.0148, -0.0135, -0.0112, -0.0075, -0.0035, 0.0010, 0.0060]
    cols = [[(y, t), (y, b)] for (y, t), b in zip(top, bot)]
    slab(mb, Matrix.Translation((-0.0026, 0, 0)), cols, [0.0024, 0.0024],
         lambda i, r, tag: C('steel', 2) if tag == 'side' else C('steel', 4))
    grip(mb, 1)
    # Sperrhebel oben am oberen Griff (rot)
    KK.box_m(mb, K.frame_matrix((0, 0.028, 0.0150), (0, 1, 0.25)), (0.0062, 0.013, 0.0042), 'roof', base=4,
             bevel=0.4)
    KK.cyl(mb, (0, 0.022, 0.0118), (0, 0.022, 0.0152), 0.0018, 6, 'steel', base=5)
    hook = KK.build(mb, 'pruning_shears_hook')
    KK.attach(hook, arm, 'hook')
    # Bolzen + Mutter + Feder (am root)
    mb = K.MB()
    p = PS_PIV
    KK.cyl(mb, p + Vector((-0.0068, 0, 0)), p + Vector((0.0058, 0, 0)), 0.0042, 8, 'chrome', cap_name='stainless')
    KK.cyl(mb, p + Vector((0.0058, 0, 0)), p + Vector((0.0072, 0, 0)), 0.0050, 6, 'steel', base=5,
           cap_name='steel')
    hel = []
    turns, n = 3.5, 22
    for i in range(n + 1):
        t = i / n
        a = TAU * turns * t
        hel.append((0.0032 * math.cos(a), 0.019 + 0.0032 * math.sin(a), -0.0085 + 0.0175 * t))
    K.add_tube(mb, hel, [0.0007] * len(hel), 4, lambda k, i: C('chrome') if k < 2 else C('stainless'),
               cap_cell=C('stainless'), cap_start_cell=C('stainless'))
    bolt = KK.build(mb, 'pruning_shears_bolt')
    KK.attach(bolt, arm, 'root')
    op = math.radians(16)
    strike = [(0, {}),
              (3, {'blade': {'rot': (op, 0, 0)}, 'hook': {'rot': (-op, 0, 0)},
                   'root': {'rot': (0.03, 0, 0), 'loc': (0, 0.006, 0)}}),
              (5, {'root': {'rot': (-0.05, 0, 0.02), 'loc': (0, 0.014, -0.004)}}),
              (7, {'root': {'rot': (0.012, 0, 0)}}),
              (STRIKE_F, {})]
    hop = math.radians(10)
    finish_actions(arm, strike, inspect_keys(1.0, {'blade': {'rot': (hop, 0, 0)}, 'hook': {'rot': (-hop, 0, 0)}}))
    return arm, [blade, hook, bolt], []


# ------------------------------------------------------------------ Pruefungen

def mesh_checks(obj):
    """Geschlossene Inseln: recalc_face_normals darf nichts umdrehen. Offene Inseln (Schrift) muessen
    nach aussen (weg vom Objektzentrum bzw. nach oben) zeigen."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    degenerate = sum(1 for f in bm.faces if f.calc_area() < 1e-11)
    bm.normal_update()
    vs = [v.co for v in bm.verts]
    ctr = Vector([(min(v[i] for v in vs) + max(v[i] for v in vs)) / 2 for i in range(3)])
    seen, flipped, open_faces, islands = set(), 0, 0, 0
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        islands += 1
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
                if f.normal.z < 0.7 and f.normal.dot(f.calc_center_median() - ctr) < 0:
                    flipped += 1
                open_faces += 1
    bm.free()
    return {'degenerate': degenerate, 'flipped': flipped, 'open_faces': open_faces, 'islands': islands}


# ------------------------------------------------------------------ Vorschau

FP = {
    'toothpick': dict(grip=(0.125, 0.250, -0.100), yaw=0.85, pitch=0.30, roll=-0.25, r=0.004),
    'craft_scissors': dict(grip=(0.130, 0.250, -0.100), yaw=0.85, pitch=0.30, roll=-0.20, r=0.008),
    'pocket_knife': dict(grip=(0.130, 0.250, -0.100), yaw=0.85, pitch=0.30, roll=-0.30, r=0.010),
    'bread_knife': dict(grip=(0.140, 0.270, -0.110), yaw=0.80, pitch=0.25, roll=-0.30, r=0.0115),
    'pruning_shears': dict(grip=(0.135, 0.260, -0.105), yaw=0.80, pitch=0.28, roll=-0.20, r=0.019),
}
PRODUCT = {'toothpick': dict(elev=40, yaw=125), 'craft_scissors': dict(elev=62, yaw=215),
           'pocket_knife': dict(elev=28, yaw=60), 'bread_knife': dict(elev=30, yaw=60),
           'pruning_shears': dict(elev=22, yaw=70)}
BUDGET = {'toothpick': 200, 'craft_scissors': 1200, 'pocket_knife': 1200, 'bread_knife': 1200,
          'pruning_shears': 1200}
ARM_DIR = (0.45, -0.75, -0.5)


def fp_label(text):
    t = KK.title(text, (0.20, 0.5, 0.17), 0.026)
    return [t]


def fp_shot(name, arm, path, label, action=None, frame=0):
    fp = FP[name]
    M = T.tool_matrix(Vector(fp['grip']), fp['yaw'], fp['pitch'], fp['roll'])
    if action:
        KK.set_pose_from_action(arm, bpy.data.actions[action], frame)
    else:
        KK.rest_pose(arm)
    arm.matrix_world = M
    bpy.context.view_layer.update()
    Hm = M @ arm.pose.bones['root'].matrix
    extra = T.build_hand(fp['r'], Hm, (Hm.to_3x3() @ (M.to_3x3().inverted() @ Vector(ARM_DIR))))
    extra += T.build_backdrop() + fp_label(label)
    T.fp_render(path)
    KK.remove(extra)
    KK.rest_pose(arm)
    arm.matrix_world = Matrix()
    bpy.context.view_layer.update()
    return path


def product_shot(name, objs, rep, path):
    pv = PRODUCT[name]
    pts = [o.matrix_world @ Vector(c) for o in objs if o.type == 'MESH' for c in o.bound_box]
    lo = [min(p[i] for p in pts) for i in range(3)]
    hi = [max(p[i] for p in pts) for i in range(3)]
    c = Vector([(lo[i] + hi[i]) / 2 for i in range(3)])
    w = math.sqrt(sum((hi[i] - lo[i]) ** 2 for i in range(3))) * 1.75
    el, yw = math.radians(pv['elev']), math.radians(pv['yaw'])
    up = Vector((-math.sin(yw) * math.sin(el), math.cos(yw) * math.sin(el), math.cos(el)))
    fwd = Vector((math.sin(yw) * math.cos(el), -math.cos(yw) * math.cos(el), math.sin(el)))
    txt = '%s  %.1f x %.1f x %.1f cm, %d tris' % (name, (hi[0] - lo[0]) * 100, (hi[1] - lo[1]) * 100,
                                                  (hi[2] - lo[2]) * 100, rep['tris'])
    t = KK.title(txt, c, w * 0.026, rot_z=yw)
    t.location = c + up * (w * 9 / 16 / 2 - w * 0.05) + fwd * 0.5
    t.rotation_euler = (math.pi / 2 - el, 0, yw)
    KK.render_view(tuple(c), w, (1280, 720), path, elev_deg=pv['elev'], yaw_deg=pv['yaw'])
    KK.remove([t])
    return path


# ------------------------------------------------------------------ Main

BUILDERS = {'toothpick': build_toothpick, 'craft_scissors': build_scissors, 'pocket_knife': build_pocket_knife,
            'bread_knife': build_bread_knife, 'pruning_shears': build_pruning_shears}


def run(do_export=True, do_preview=True, only=None):
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TMP, exist_ok=True)
    reps = {}
    fp_rest, prods, fp_insp = [], [], []
    for name in NAMES:
        if only and name not in only:
            continue
        arm, parts, empties = BUILDERS[name]()
        rep = KK.report(parts, BUDGET[name], arm)
        rep['checks'] = {o.name: mesh_checks(o) for o in parts}
        rep['bones'] = [b.name for b in arm.data.bones]
        rep['frames'] = {a.name: [int(a.frame_range[0]), int(a.frame_range[1])] for a in bpy.data.actions}
        if do_export:
            path = os.path.join(OUT, name + '.glb')
            KK.export([arm] + parts + empties, path, animations=True)
            rep['glb'] = KK.verify_glb(path)
            rep['glb_kb'] = round(os.path.getsize(path) / 1024, 1)
        reps[name] = rep
        print('REPORT', name, json.dumps(rep))
        if do_preview:
            fp_rest.append(fp_shot(name, arm, os.path.join(TMP, f'_fp_{name}.png'), name + ' (Ruhe)'))
            KK.rest_pose(arm)
            prods.append(product_shot(name, parts, rep, os.path.join(TMP, f'_prod_{name}.png')))
            fp_insp.append(fp_shot(name, arm, os.path.join(TMP, f'_insp_{name}.png'), name + ' (inspect f18)',
                                   'inspect', 18))
    if do_preview and fp_rest:
        import shutil
        for p in fp_rest + prods + fp_insp:
            shutil.copy(p, os.path.join(TMP, 'keep' + os.path.basename(p)))
        out = PREV_PATH if not only else os.path.join(TMP, 'preview_partial.png')
        KK.grid_images(fp_rest + prods + fp_insp, out, len(fp_rest), max_width=3200)
    summary = {k: dict(tris=v['tris'], budget=v['budget'], size=v['size_xyz'], actions=v['actions'],
                       glb_anims=v.get('glb', {}).get('animations'), img=v.get('glb', {}).get('images_embedded'),
                       checks={o: (c['flipped'], c['degenerate']) for o, c in v['checks'].items()})
               for k, v in reps.items()}
    print('SUMMARY', json.dumps(summary))
    probs = [k for k, v in reps.items() if not v['ok'] or any(c['flipped'] or c['degenerate']
                                                             for c in v['checks'].values())
             or (do_export and v['glb']['animations'] != ['idle', 'inspect', 'strike']
                 and sorted(v['glb']['animations']) != ['idle', 'inspect', 'strike'])]
    print('PROBLEMS', probs)
    return reps


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    _only = [a for a in _args if a in NAMES]
    run('noexport' not in _args, 'nopreview' not in _args, _only or None)
    print('DONE')
