"""KAHLSCHLAG – Paket C: Werksgelaende und Haendler (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_yard.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/yard/<id>.glb, manifest.json, Einzelvorschauen docs/art/werk/yard/<id>.png
und den Bogen docs/art/preview_werk_yard.png. Budget <= 1.500 Dreiecke je Modell.

trader_stand     3 x 2 m Holzhaendler-Stand. Objekte scale_beam (Waagebalken), scale_pan (Ware),
                 scale_pan_weights (Gewichte). Actions weigh (2 s, Balken pendelt aus), idle.
                 Empties: trader (Standplatz der Figur hinter dem Tresen), counter (Ablage auf dem Tresen).
back_carrier     Rueckentrage (Kraxe), Ursprung = Schulterpunkt, Front +Y = Blickrichtung des Traegers.
                 Empties log_1..3 (Stammmitten, Stamm quer = entlang X).
hand_cart        Einachsiger Handkarren, wheel_l / wheel_r mit Ursprung auf der Achse.
                 Actions roll (eine Radumdrehung je Loop, fahrend nach +Y), idle. Empty load (Ladeflaeche).
site_fence_4m    Bauzaun-Feld 4 m (entlang X), Betonfuesse, aneinanderreihbar.
site_fence_gate  Bauzaun-Tor 4 m, Fluegel gate_l / gate_r (Ursprung im Scharnier). Actions open (1 s),
                 close (1 s), idle (zu).
rank_sign        Schild am Werkstor "LOSGRÖSSE", leeres Feld als eigenes Objekt number_field
                 (Material billboard_face, Zahl setzt Godot).
residue_pile_1..3 Reststoff-Haufen in drei Stufen, jede Stufe mit dem Schild
                 "SACHGERECHT ZWISCHENGELAGERT" (Schild steht immer an derselben Stelle; Stufe 3 begraebt es halb).
bottleneck_sign  Klappschild mit Warndreieck und "ENGPASS" (beidseitig).
"""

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
DIR = 'yard'
TAU = 2 * math.pi
BUDGET = (0, 1500)


def still(t):
    return {}


def cell(name, base=3):
    return C(name, base) if KK.PAL.has_family(name) else C(name)


def plate(mb, M, poly, thick, name, base=3):
    """Flache Platte: 2D-Polygon (u nach rechts lesend, v nach oben) in der Text-Ebene von M,
    nach lokal +Y um thick extrudiert (Vorderseite zeigt nach lokal +Y)."""
    pts = [M @ Vector((-u, 0, v)) for u, v in poly]
    n = (M.to_3x3() @ Vector((0, 1, 0))).normalized()
    W.prism(mb, [tuple(p) for p in pts], tuple(n * thick), name, base)


def heap(mb, cx, cy, R, H, rings, sides, colors, rng, z0=0.0, jitter=0.12, squash=1.0):
    ring_v = []
    for i in range(rings):
        t = i / rings
        rr = R * (1 - t) * (1 + (rng.uniform(-jitter, jitter) if i > 0 else 0))
        zz = z0 + H * math.sin(t * math.pi / 2) ** 0.8
        ring = []
        for k in range(sides):
            a = TAU * (k + 0.5 * (i % 2)) / sides
            j = 1 + rng.uniform(-jitter, jitter)
            ring.append(mb.vert((cx + math.cos(a) * rr * j, cy + math.sin(a) * rr * j * squash,
                                 max(z0, zz + (rng.uniform(-jitter, jitter) * H * 0.3 if i > 0 else 0)))))
        ring_v.append(ring)
    top = mb.vert((cx + rng.uniform(-0.05, 0.05) * R, cy, z0 + H))
    inside = Vector((cx, cy, z0 - 0.01))
    for i in range(rings - 1):
        a, b = ring_v[i], ring_v[i + 1]
        for k in range(sides):
            k2 = (k + 1) % sides
            mb.face([a[k], a[k2], b[k2], b[k]], cell(rng.choice(colors)), False, inside=inside)
    for k in range(sides):
        mb.face([ring_v[-1][k], ring_v[-1][(k + 1) % sides], top], cell(rng.choice(colors)), False, inside=inside)


def log(mb, a, b, r, sides=6, bark='bark'):
    a, b = Vector(a), Vector(b)
    M = W.axis_M(a, b - a)
    L = (b - a).length
    W.lathe(mb, M, [(0, 0), (r * 0.85, 0), (r, 0.02), (r, L - 0.02), (r * 0.85, L), (0, L)], sides,
            [C('debarked_end'), C('bark_light'), C(bark), C('bark_light'), C('debarked_end')], phase=math.pi / sides)


# ------------------------------------------------------------------ Haendler-Stand

SCALE_X, SCALE_Y = 0.75, 0.55
BEAM_Z = 1.62
ARM = 0.28


def trader_stand():
    mb = K.MB()
    # Pfosten (vorn hoeher -> Plane faellt nach hinten ab)
    fz, bz = 2.45, 2.15
    for x in (-1.42, 1.42):
        box(mb, (x, 0.9, fz / 2), (0.1, 0.1, fz), 'wood_dark', bevel=0)
        box(mb, (x, -0.9, bz / 2), (0.1, 0.1, bz), 'wood_dark', bevel=0)
    for y, z in ((0.9, fz - 0.05), (-0.9, bz - 0.05)):
        box(mb, (0, y, z), (2.94, 0.08, 0.1), 'wood', bevel=0)
    # Plane in Bahnen (blau/weiss), schraeg
    ang = math.atan2(fz - bz, 1.9)
    Lr = math.hypot(fz - bz, 1.9) + 0.06
    for k in range(6):
        x = -1.25 + k * 0.5
        Mr = Matrix.Translation((x, 0, (fz + bz) / 2 + 0.07)) @ Matrix.Rotation(ang, 4, 'X')
        KK.box_m(mb, Mr, (0.5, Lr, 0.03), 'tarp_blue' if k % 2 == 0 else 'white', 3, bevel=0)
    # Volant mit Zacken vorn
    box(mb, (0, 0.98, fz - 0.02), (3.0, 0.03, 0.18), 'tarp_blue', bevel=0)
    for k in range(12):
        x = -1.375 + k * 0.25
        W.prism(mb, [(x - 0.125, 0.98, fz - 0.11), (x + 0.125, 0.98, fz - 0.11), (x, 0.98, fz - 0.26)],
                (0, 0.02, 0), 'white' if k % 2 else 'tarp_blue', 4 if k % 2 else 3)
    # Tafel ANKAUF ueber der Front
    for x in (-0.55, 0.55):
        box(mb, (x, 0.93, fz + 0.2), (0.06, 0.05, 0.4), 'wood_dark', bevel=0)
    box(mb, (0, 0.96, fz + 0.32), (1.3, 0.05, 0.42), 'wood', 2, bevel=0)
    box(mb, (0, 0.975, fz + 0.32), (1.2, 0.04, 0.34), 'chalk', bevel=0)
    W.text(mb, 'ANKAUF', (0, 0.997, fz + 0.2), 0.22, C('chalk_white'))
    # Tresen
    cy = 0.62
    box(mb, (0, cy, 0.48), (2.7, 0.5, 0.96), 'wood', 3, bevel=0)
    for k in range(5):
        box(mb, (-1.08 + k * 0.54, cy + 0.255, 0.47), (0.04, 0.02, 0.9), 'wood_dark', bevel=0)
    box(mb, (0, cy, 0.99), (2.84, 0.62, 0.06), 'wood_light', 4, bevel=0)
    # Waage: Fuss + Saeule
    box(mb, (SCALE_X, SCALE_Y, 1.05), (0.5, 0.26, 0.06), 'steel', 2, bevel=0)
    W.cylinder(mb, (SCALE_X, SCALE_Y, 1.08), (SCALE_X, SCALE_Y, BEAM_Z - 0.03), 0.025, 6, 'steel', 4)
    lathe_top = (SCALE_X, SCALE_Y, BEAM_Z + 0.06)
    W.lathe(mb, lathe_top, [(0, 0), (0.03, 0), (0, 0.06)], 6, C('gold'))
    # Muenzschale + Papierkram auf dem Tresen
    W.cylinder(mb, (-0.6, 0.6, 1.02), (-0.6, 0.6, 1.06), 0.12, 8, 'steel', 4)
    for i, (x, y) in enumerate(((-0.62, 0.62), (-0.57, 0.58))):
        W.cylinder(mb, (x, y, 1.06), (x, y, 1.075), 0.03, 6, 'gold')
    box(mb, (-0.15, 0.6, 1.03), (0.3, 0.22, 0.02), 'doc', bevel=0)
    # Stammstapel hinter dem Tresen links (Ankauf-Ware)
    for (x, z) in ((-1.05, 0.12), (-0.8, 0.12), (-0.93, 0.33)):
        log(mb, (x, -0.85, z), (x, 0.2, z), 0.12)
    parts = [('trader_stand_body', mb, None, 'root')]
    # Waagebalken (dreht um Y)
    bm = K.MB()
    box(bm, (SCALE_X, SCALE_Y, BEAM_Z), (2 * ARM + 0.06, 0.04, 0.04), 'gold', bevel=0)
    W.prism(bm, [(SCALE_X - 0.02, SCALE_Y - 0.02, BEAM_Z), (SCALE_X + 0.02, SCALE_Y - 0.02, BEAM_Z),
                 (SCALE_X, SCALE_Y - 0.02, BEAM_Z + 0.16)], (0, 0.04, 0), 'label_red')
    parts.append(('scale_beam', bm, (SCALE_X, SCALE_Y, BEAM_Z), 'scale_beam'))

    def pan(name, x, weights):
        pm = K.MB()
        hz = BEAM_Z
        pz = 1.22
        for dx, dy in ((0.09, 0), (-0.045, 0.078), (-0.045, -0.078)):
            W.beam(pm, (x, SCALE_Y, hz), (x + dx, SCALE_Y + dy, pz), 0.008, 0.008, 'chain')
        W.lathe(pm, (x, SCALE_Y, pz - 0.04), [(0, 0), (0.08, 0), (0.12, 0.04), (0.11, 0.045), (0, 0.02)], 10,
                [C('gold_dark'), C('gold'), C('gold_light'), C('gold_dark')])
        if weights:
            for i, (wx, wy, h) in enumerate(((-0.03, 0.0, 0.07), (0.04, 0.02, 0.05))):
                W.cylinder(pm, (x + wx, SCALE_Y + wy, pz), (x + wx, SCALE_Y + wy, pz + h), 0.025, 6, 'steel', 2)
        else:
            log(pm, (x - 0.1, SCALE_Y, pz + 0.04), (x + 0.1, SCALE_Y, pz + 0.04), 0.035, sides=5)
        return pm
    parts.append(('scale_pan', pan('scale_pan', SCALE_X + ARM, False), (SCALE_X + ARM, SCALE_Y, BEAM_Z),
                  'scale_pan'))
    parts.append(('scale_pan_weights', pan('scale_pan_weights', SCALE_X - ARM, True),
                  (SCALE_X - ARM, SCALE_Y, BEAM_Z), 'scale_pan_weights'))
    bones = [('scale_beam', (SCALE_X, SCALE_Y, BEAM_Z), (SCALE_X, SCALE_Y + 0.2, BEAM_Z), 'root'),
             ('scale_pan', (SCALE_X + ARM, SCALE_Y, BEAM_Z), (SCALE_X + ARM, SCALE_Y + 0.2, BEAM_Z), 'scale_beam'),
             ('scale_pan_weights', (SCALE_X - ARM, SCALE_Y, BEAM_Z), (SCALE_X - ARM, SCALE_Y + 0.2, BEAM_Z),
              'scale_beam')]

    def weigh(t):
        # Ware kommt in die Schale: Balken kippt nach rechts, pendelt gedaempft aus; Schalen bleiben waagrecht
        a = 0.22 * (1 - math.exp(-5 * t) * math.cos(16 * t)) if t > 0 else 0.0
        a = a * W.smooth(t * 8) if t < 0.125 else a
        return {'scale_beam': {'rot': (0, a, 0)}, 'scale_pan': {'rot': (0, -a, 0)},
                'scale_pan_weights': {'rot': (0, -a, 0)}}
    return {'name': 'trader_stand', 'dir': DIR, 'budget': BUDGET, 'bones': bones, 'parts': parts,
            'empties': [('trader', (0.0, -0.3, 0.0)), ('counter', (-0.15, 0.62, 1.02)),
                        ('scale_load', (SCALE_X + ARM, SCALE_Y, 1.24), 'scale_pan')],
            'actions': {'weigh': (weigh, 48, True), 'idle': (still, 48, True)},
            'footprint': (-1.5, 1.5, -1.0, 1.0),
            'view': {'action': 'weigh', 'frame': 40, 'human': (0.0, -0.35)}}


# ------------------------------------------------------------------ Rueckentrage

def back_carrier():
    mb = K.MB()
    y = -0.2          # Rahmenebene hinter dem Ruecken
    # Seitenholme (oben leicht nach hinten geneigt)
    for x in (-0.2, 0.2):
        W.beam(mb, (x, y + 0.02, 0.18), (x, y - 0.04, -0.72), 0.04, 0.035, 'wood', 3)
    for z in (0.12, -0.1, -0.35, -0.55):
        box(mb, (0, y, z), (0.44, 0.03, 0.04), 'wood_light', 4, bevel=0)
    # Ruecken-Netz/Polster
    box(mb, (0, y + 0.03, -0.22), (0.3, 0.02, 0.32), 'tarp_green', bevel=0)
    # Ablage unten (Gabel) fuer die Staemme
    for x in (-0.2, 0.2):
        W.beam(mb, (x, y - 0.03, -0.7), (x, y - 0.42, -0.66), 0.04, 0.035, 'wood', 2)
        W.beam(mb, (x, y - 0.42, -0.66), (x, y - 0.46, -0.48), 0.035, 0.03, 'wood', 2)
    box(mb, (0, y - 0.25, -0.69), (0.44, 0.04, 0.03), 'wood_dark', bevel=0)
    # Schulterriemen: vom Rahmen ueber die Schulter nach vorn und unten zurueck
    for x in (-0.14, 0.14):
        pts = [(x, y + 0.02, 0.1), (x, -0.06, 0.06), (x, 0.06, 0.0), (x, 0.11, -0.15), (x, 0.09, -0.32),
               (x, y + 0.03, -0.45)]
        K.add_tube(mb, pts, [0.018] * len(pts), 4, lambda k, i: C('cardboard_dark'), ref_up=(1, 0, 0))
        box(mb, (x, 0.1, -0.2), (0.025, 0.012, 0.03), 'steel', 4, bevel=0)
    # Spanngurt fuer die Ladung (lose haengend)
    K.add_tube(mb, [(0.2, y - 0.02, 0.05), (0.26, y - 0.2, -0.1), (0.24, y - 0.3, -0.35)], [0.012] * 3, 4,
               lambda k, i: C('orange'), ref_up=(1, 0, 0))
    e = [('log_%d' % (k + 1), (0, y - 0.2, -0.56 + k * 0.22)) for k in range(3)]
    return {'name': 'back_carrier', 'dir': DIR, 'budget': BUDGET, 'parts': [('back_carrier', mb)],
            'empties': e, 'view': {'yaw': 210, 'elev': 18, 'width': 1.9}}


# ------------------------------------------------------------------ Handkarren

WR, AX_Z, WX = 0.36, 0.36, 0.58


def cart_wheel(x):
    mb = K.MB()
    c = Vector((x, 0, AX_Z))
    # Holzfelge mit Eisenreifen als geschlossener Ring (Lathe um X, Normalen nach aussen;
    # KK.wheel hatte im Rueckseiten-Culling fehlende Laufflaechen)
    h = 0.035
    M = W.axis_M(c, (1, 0, 0))
    W.lathe(mb, M, [(WR * 0.82, -h), (WR * 0.97, -h), (WR * 0.97, h), (WR * 0.82, h), (WR * 0.82, -h)], 12,
            [C('wood_dark', 2), C('wood_dark'), C('wood_dark', 4), C('wood_dark', 1)])
    W.lathe(mb, M, [(WR * 0.97, -h * 0.8), (WR, -h * 0.8), (WR, h * 0.8), (WR * 0.97, h * 0.8)], 12,
            [C('steel', 2), C('steel', 3), C('steel', 4)])
    W.cylinder(mb, c - Vector((0.06, 0, 0)), c + Vector((0.06, 0, 0)), 0.07, 8, 'steel', 2)
    for k in range(6):
        a = TAU * k / 6
        d = Vector((0, math.cos(a), math.sin(a)))
        W.beam(mb, c + d * 0.05, c + d * (WR * 0.82), 0.03, 0.03, 'wood', 3, x_hint=(1, 0, 0))
    return mb


def hand_cart():
    mb = K.MB()
    bz = 0.62
    # Achse
    W.cylinder(mb, (-WX + 0.04, 0, AX_Z), (WX - 0.04, 0, AX_Z), 0.025, 6, 'steel', 2)
    for x in (-0.36, 0.36):
        box(mb, (x, 0, (AX_Z + bz) / 2), (0.06, 0.08, bz - AX_Z), 'wood_dark', bevel=0)
    # Ladeflaeche mit Bordwaenden
    box(mb, (0, 0, bz), (0.9, 1.3, 0.05), 'wood_light', 4, bevel=0)
    for k in range(4):
        box(mb, (-0.34 + k * 0.226, 0, bz + 0.027), (0.01, 1.28, 0.004), 'wood', 2, bevel=0)
    for s in (-1, 1):
        box(mb, (s * 0.43, 0, bz + 0.17), (0.04, 1.3, 0.28), 'wood', 3, bevel=0)
        box(mb, (0, s * 0.63, bz + 0.17), (0.82, 0.04, 0.28), 'wood', 3, bevel=0)
        for y in (-0.6, 0, 0.6):
            box(mb, (s * 0.455, y, bz + 0.17), (0.02, 0.05, 0.3), 'steel', 2, bevel=0)
    # Holme nach vorn mit Griffen
    for s in (-1, 1):
        W.beam(mb, (s * 0.38, 0.5, bz - 0.04), (s * 0.3, 1.55, 0.85), 0.05, 0.05, 'wood_dark', 3, x_hint=(1, 0, 0))
    W.cylinder(mb, (-0.36, 1.52, 0.84), (0.36, 1.52, 0.84), 0.025, 6, 'black')
    # Stuetzbein vorn
    for s in (-1, 1):
        W.beam(mb, (s * 0.3, 0.55, bz - 0.03), (s * 0.3, 0.6, 0.0), 0.04, 0.04, 'wood_dark', 2)
    box(mb, (0, 0.6, 0.15), (0.64, 0.04, 0.04), 'wood_dark', bevel=0)
    parts = [('hand_cart_body', mb, None, 'root'),
             ('wheel_l', cart_wheel(-WX), (-WX, 0, AX_Z), 'wheel_l'),
             ('wheel_r', cart_wheel(WX), (WX, 0, AX_Z), 'wheel_r')]
    bones = [('wheel_l', (-WX, 0, AX_Z), (-WX + 0.2, 0, AX_Z), 'root'),
             ('wheel_r', (WX, 0, AX_Z), (WX + 0.2, 0, AX_Z), 'root')]

    def roll(t):
        a = -TAU * t   # Fahrt nach +Y: Oberseite des Rads bewegt sich nach +Y
        return {'wheel_l': {'rot': (0, a, 0)}, 'wheel_r': {'rot': (0, a, 0)}}
    return {'name': 'hand_cart', 'dir': DIR, 'budget': BUDGET, 'bones': bones, 'parts': parts,
            'empties': [('load', (0, 0, bz + 0.03)), ('handle', (0, 1.52, 0.84))],
            'actions': {'roll': (roll, 48, True), 'idle': (still, 48, True)},
            'view': {'action': 'roll', 'frame': 7, 'human': (-1.3, 0.2)}}


# ------------------------------------------------------------------ Bauzaun

FH = 2.0


def fence_panel(mb, x0, x1, z0=0.12, z1=FH, wire_step=0.25):
    """Bauzaun-Gitter: Rohrrahmen + Drahtgitter (duenne Staebe)."""
    r = 0.021
    W.pipe(mb, [(x0, 0, z0), (x0, 0, z1), (x1, 0, z1), (x1, 0, z0), (x0, 0, z0)], r, 'fence_grey', 3, 6, cap=False)
    n = max(2, int(round((x1 - x0) / wire_step)))
    for k in range(1, n):
        x = x0 + (x1 - x0) * k / n
        box(mb, (x, 0, (z0 + z1) / 2), (0.008, 0.008, z1 - z0), 'fence_grey', 2, bevel=0)
    m = 6
    for k in range(1, m):
        z = z0 + (z1 - z0) * k / m
        box(mb, ((x0 + x1) / 2, 0, z), (x1 - x0, 0.008, 0.008), 'fence_grey', 2, bevel=0)
    # Querstrebe (Verstaerkung) und Warnbanner-Clip
    box(mb, ((x0 + x1) / 2, 0, z0 + (z1 - z0) * 0.5), (x1 - x0, 0.02, 0.03), 'fence_grey', 4, bevel=0)


def fence_foot(mb, x):
    box(mb, (x, 0, 0.075), (0.68, 0.2, 0.15), 'concrete', 4, bevel=0.2)
    for dx in (-0.12, 0.12):
        box(mb, (x + dx, 0, 0.151), (0.05, 0.05, 0.004), 'black', bevel=0)


def site_fence_4m():
    mb = K.MB()
    fence_panel(mb, -1.88, 1.88, 0.15)
    for x in (-1.88, 1.88):
        W.cylinder(mb, (x, 0, 0.0), (x, 0, 0.16), 0.02, 6, 'fence_grey', 2)
    for x in (-1.62, 1.62):
        fence_foot(mb, x)
        # Fuesse tragen das Feld ueber kurze Rohrstuecke
        W.cylinder(mb, (x + (0.26 if x < 0 else -0.26), 0, 0.15), (x + (0.26 if x < 0 else -0.26), 0, 0.2),
                   0.02, 6, 'fence_grey', 2)
    # Kupplungsschellen an den Enden (verbinden mit dem Nachbarfeld)
    for x in (-1.96, 1.96):
        for z in (0.5, 1.6):
            box(mb, (x, 0, z), (0.08, 0.07, 0.07), 'steel', 2, bevel=0)
    return {'name': 'site_fence_4m', 'dir': DIR, 'budget': BUDGET, 'parts': [('site_fence_4m', mb)],
            'empties': [('link_l', (-2.0, 0, 0)), ('link_r', (2.0, 0, 0))],
            'footprint': (-2.0, 2.0, -0.2, 0.2), 'view': {'human': (0.6, 0.8)}}


def site_fence_gate():
    mb = K.MB()
    # Torpfosten mit Fuessen
    for x in (-1.97, 1.97):
        W.cylinder(mb, (x, 0, 0.0), (x, 0, FH + 0.1), 0.035, 6, 'fence_grey', 3)
        box(mb, (x * 0.93, 0, 0.075), (0.3, 0.3, 0.15), 'concrete', 4, bevel=0.2)
    # Mittelschloss-Halter am Boden
    box(mb, (0, 0.0, 0.02), (0.08, 0.08, 0.04), 'steel', 2, bevel=0)
    parts = [('site_fence_gate_frame', mb, None, 'root')]
    bones = []
    for side, s in (('gate_l', -1), ('gate_r', 1)):
        g = K.MB()
        hx = s * 1.92
        x0, x1 = sorted((hx, s * 0.02))
        fence_panel(g, x0, x1, 0.1, FH - 0.02)
        # Scharniere
        for z in (0.4, 1.7):
            box(g, (hx + s * 0.03, 0, z), (0.06, 0.06, 0.08), 'steel', 2, bevel=0)
        # rot-weisses Warnbrett
        for k in range(6):
            x = s * 0.2 + s * k * 0.28
            box(g, (x, 0.02, 1.05), (0.28, 0.02, 0.18), 'stripe_red' if k % 2 == 0 else 'stripe_white', bevel=0)
        if s > 0:
            box(g, (0.09, 0, 1.1), (0.1, 0.06, 0.12), 'steel', 4, bevel=0)   # Riegel/Schloss
        parts.append((side, g, (hx, 0, 0), side))
        bones.append((side, (hx, 0, 0), (hx, 0, 0.3), 'root'))
    OPEN = math.radians(95)

    def pose(f):
        return {'gate_l': {'rot': (0, -OPEN * f, 0)}, 'gate_r': {'rot': (0, OPEN * f, 0)}}
    return {'name': 'site_fence_gate', 'dir': DIR, 'budget': BUDGET, 'bones': bones, 'parts': parts,
            'empties': [('link_l', (-2.0, 0, 0)), ('link_r', (2.0, 0, 0))],
            'actions': {'open': (lambda t: pose(W.smooth(t)), 24, False),
                        'close': (lambda t: pose(1 - W.smooth(t)), 24, False),
                        'idle': (lambda t: pose(0), 24, True)},
            'footprint': (-2.0, 2.0, -0.2, 0.2), 'view': {'action': 'open', 'frame': 9, 'yaw': 160}}


# ------------------------------------------------------------------ Schilder

def rank_sign():
    mb = K.MB()
    for x in (-0.78, 0.78):
        W.cylinder(mb, (x, 0, 0), (x, 0, 2.55), 0.04, 6, 'steel', 3)
        box(mb, (x, 0, 0.05), (0.25, 0.25, 0.1), 'concrete', 4, bevel=0)
    box(mb, (0, 0.06, 1.75), (1.7, 0.05, 1.3), 'navy', 2, bevel=0)
    box(mb, (0, 0.06, 1.75), (1.76, 0.04, 1.36), 'signal', 4, bevel=0)
    W.text(mb, 'LOSGRÖSSE', (0, 0.087, 2.15), 0.2, C('cream', 4))
    # leeres Feld-Rahmen
    box(mb, (0, 0.085, 1.55), (1.36, 0.01, 0.72), 'signal', 4, bevel=0)
    nf = K.MB()
    box(nf, (0, 0.093, 1.55), (1.3, 0.01, 0.66), 'white', 4, bevel=0, emit=2)
    # kleine Rangpfeile (nach oben) als Deko links/rechts
    for x in (-0.76, 0.76):
        W.prism(mb, [(x - 0.04, 0.085, 1.4), (x + 0.04, 0.085, 1.4), (x, 0.085, 1.48)], (0, 0.01, 0), 'signal', 4)
    return {'name': 'rank_sign', 'dir': DIR, 'budget': BUDGET,
            'parts': [('rank_sign', mb), ('number_field', nf, (0, 0.098, 1.55))],
            'empties': [('number', (0, 0.1, 1.55))], 'footprint': (-1.0, 1.0, -0.2, 0.2),
            'view': {'human': (1.3, 0.3), 'yaw': 160}}


def residue_board(mb, x, y, tilt=0.0, sink=0.0):
    """Kleines Schild 'SACHGERECHT ZWISCHENGELAGERT' auf einem Pflock (zeigt nach +Y)."""
    R = Matrix.Translation((x, y, -sink)) @ Matrix.Rotation(tilt, 4, 'Y')
    KK.box_m(mb, R, (0.06, 0.06, 1.2), 'wood', 3, bevel=0, offset=(0, -0.04, 0.6))
    h = 0.06
    w1 = W.text_width('ZWISCHENGELAGERT', h) + 0.12
    KK.box_m(mb, R, (w1, 0.03, 0.3), 'white', 4, bevel=0, offset=(0, 0, 1.05))
    KK.box_m(mb, R, (w1 + 0.03, 0.02, 0.33), 'navy', 2, bevel=0, offset=(0, -0.012, 1.05))
    W.text(mb, 'SACHGERECHT', None, h, C('navy', 2), M=R @ Matrix.Translation((0, 0.016, 1.08)))
    W.text(mb, 'ZWISCHENGELAGERT', None, h, C('navy', 2), M=R @ Matrix.Translation((0, 0.016, 0.96)))


def residue_pile(stage):
    mb = K.MB()
    rng = random.Random(40 + stage)
    R, H = ((1.0, 0.55), (1.8, 1.25), (2.6, 2.3))[stage - 1]
    mix = ['chips', 'chips', 'bark', 'bark', 'bark_light', 'soil', 'debarked']
    heap(mb, 0, -0.3 * stage + 0.3, R, H, 4 + stage, 9 + stage * 3, mix, rng, jitter=0.1)
    # Herausragende Reste: Bretterbruch, Paletten, Stammstuecke, Fass
    n = 4 + stage * 4
    for i in range(n):
        a = rng.uniform(0, TAU)
        d = rng.uniform(0.15, 0.85) * R
        x, y = math.cos(a) * d, math.sin(a) * d - 0.3 * stage + 0.3
        z = H * max(0.05, 1 - (d / R) ** 1.4) * 0.9
        kind = i % 4
        M = (Matrix.Translation((x, y, z)) @ Matrix.Rotation(rng.uniform(0, 3.1), 4, 'Z') @
             Matrix.Rotation(rng.uniform(-0.7, 0.7), 4, 'X'))
        if kind == 0:
            KK.box_m(mb, M, (0.12, rng.uniform(0.6, 1.1), 0.03), rng.choice(['wood_light', 'wood']), bevel=0)
        elif kind == 1:
            a3 = M @ Vector((0, -0.35, 0))
            b3 = M @ Vector((0, 0.35, 0))
            log(mb, a3, b3, rng.uniform(0.07, 0.13), sides=5)
        elif kind == 2:
            KK.box_m(mb, M, (0.6, 0.5, 0.1), 'wood', 2, bevel=0)
            KK.box_m(mb, M, (0.6, 0.08, 0.04), 'wood_light', 4, bevel=0, offset=(0, 0.1, 0.07))
        else:
            KK.box_m(mb, M, (0.3, 0.3, 0.3), rng.choice(['cardboard', 'sack']), bevel=0)
    if stage >= 2:
        W.cylinder(mb, (R * 0.55, R * 0.1, 0.0), (R * 0.55 + 0.05, R * 0.12, 0.85), 0.3, 8, 'rust', 3,
                   cap_name='rust')
    # Schild immer an derselben Stelle; Stufe 3 begraebt es halb
    tilt, sink = ((0.0, 0.0), (0.05, 0.05), (0.3, 0.2))[stage - 1]
    residue_board(mb, -0.25, 1.7, tilt, sink)
    name = 'residue_pile_%d' % stage
    return {'name': name, 'dir': DIR, 'budget': BUDGET, 'parts': [(name, mb)],
            'empties': [('dump', (0, -0.3 * stage + 0.3, H))],
            'view': {'width': (4.2, 5.8, 7.6)[stage - 1], 'center': (0, 0, H * 0.5), 'human': (R + 0.6, 1.2)}}


def residue_piles():
    return [residue_pile(1), residue_pile(2), residue_pile(3)]


def bottleneck_sign():
    mb = K.MB()
    H, Wd, spread = 1.0, 0.6, 0.38
    tilt = math.atan2(spread / 2, H)
    for s in (1, -1):    # Vorderseite (+Y) und Rueckseite (-Y)
        M = (Matrix.Translation((0, s * spread / 4, H / 2)) @ Matrix.Rotation(0 if s > 0 else math.pi, 4, 'Z') @
             Matrix.Rotation(tilt, 4, 'X'))
        KK.box_m(mb, M, (Wd, 0.025, H), 'signal', 4, bevel=0)
        KK.box_m(mb, M, (Wd + 0.03, 0.02, H + 0.02), 'black', bevel=0, offset=(0, -0.006, 0))
        # Warndreieck: roter Rand, weisses Feld, schwarzes Ausrufezeichen
        Mt = M @ Matrix.Translation((0, 0.0125, 0.12))
        plate(mb, Mt, [(-0.25, -0.16), (0.25, -0.16), (0, 0.27)], 0.004, 'stripe_red')
        plate(mb, Mt @ Matrix.Translation((0, 0.004, 0)), [(-0.17, -0.115), (0.17, -0.115), (0, 0.18)], 0.004,
              'stripe_white')
        W.text(mb, '!', None, 0.17, C('black'), M=Mt @ Matrix.Translation((0.0, 0.0085, -0.1)))
        W.text(mb, 'ENGPASS', None, 0.075, C('black'), M=M @ Matrix.Translation((0, 0.0135, -0.33)))
    # Scharnier oben, Kettchen als Spreizsicherung
    W.cylinder(mb, (-0.28, 0, H + 0.0), (0.28, 0, H + 0.0), 0.02, 6, 'steel', 2)
    W.beam(mb, (-0.25, -spread * 0.3, 0.35), (-0.25, spread * 0.3, 0.35), 0.008, 0.008, 'chain')
    return {'name': 'bottleneck_sign', 'dir': DIR, 'budget': BUDGET, 'parts': [('bottleneck_sign', mb)],
            'footprint': (-0.4, 0.4, -0.3, 0.3), 'view': {'width': 1.9, 'yaw': 155}}


BUILDERS = [trader_stand, back_carrier, hand_cart, site_fence_4m, site_fence_gate, rank_sign, residue_piles,
            bottleneck_sign]

if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    W.run_all(BUILDERS, DIR, 'yard', cols=4, argv=_args)
    print('DONE')
