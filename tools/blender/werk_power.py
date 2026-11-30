"""KAHLSCHLAG – Paket F: Strom. Kraftwerke, Leitungen und Netz (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_power.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/power/<id>.glb (+ <id>_far.glb fuer Kraftwerke), manifest.json, Einzelvorschauen
docs/art/werk/power/<id>.png und den Bogen docs/art/preview_werk_power.png.

Raster wie Paket A (werk_factory.py): 1 Feld = 2 x 2 m, Ursprung = Mitte der Grundflaeche unten, Front = +Y.
Brennstoff-Eingang HINTEN (-Y) auf Bandhoehe 0,8 m, Empty "in" in der Oeffnungsmitte auf der Feldgrenze,
mittig auf einem Feld (gerade Feldanzahl in X: Feldspalte links der Mitte; ungerade: mittlere Spalte).
"power_out" sitzt oben auf dem Isolator des Trafos. "smoke"/"smoke_N" an jeder Schornsteinspitze.
Actions: work (Schleife 48 Frames = 2 s), idle (Stillstand). Ausbaustufen in Reihenfolge:
wood -> diesel -> coal -> oil -> gas -> megablock.

Fuellstufen (coal_pile_1..3, fuel_bunker_1..3) liegen als drei getrennte Objekte im selben GLB;
im Spiel ist jeweils eine sichtbar (Godot: visible umschalten).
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
Z = W.BELT_Z
DIR = 'power'
TAU = 2 * math.pi
LOOP = W.LOOP


def still(t):
    return {}


IDLE = (still, LOOP, True)


# ------------------------------------------------------------------ Helfer

def log(mb, a, b, r, sides=7):
    """Stamm mit Rinde und hellen Schnittflaechen."""
    K.add_tube(mb, [a, b], [r, r], sides, lambda k, i: C('bark' if k % 2 else 'bark_light'),
               cap_cell=C('debarked_end'), cap_start_cell=C('debarked_end'))


def log_stack(mb, cx, cy, length, r, rows=3, axis='X'):
    """Pyramidenstapel (rows unten, eins weniger je Lage), Staemme entlang axis."""
    for row in range(rows):
        n = rows - row
        for k in range(n):
            off = (k - (n - 1) / 2) * 2 * r * 1.02
            z = r + row * r * 1.75
            if axis == 'X':
                log(mb, (cx - length / 2, cy + off, z), (cx + length / 2, cy + off, z), r)
            else:
                log(mb, (cx + off, cy - length / 2, z), (cx + off, cy + length / 2, z), r)


def striped_chimney(mb, x, y, z0, H, r0, r1, bands=8, sides=10, a='stripe_red', b='stripe_white'):
    """Konischer Schornstein mit rot-weissen Ringen, oben offen (dunkles Inneres)."""
    prof, cells = [], []
    for i in range(bands + 1):
        f = i / bands
        prof.append((r0 + (r1 - r0) * f, H * f))
        if i < bands:
            cells.append(C(a if i % 2 else b) if i < bands - 2 else C(a))
    ri = r1 * 0.78
    prof += [(ri, H), (ri, H - 0.6), (0, H - 0.6)]
    cells += [C('soot'), C('soot'), C('black')]
    W.lathe(mb, Matrix.Translation((x, y, z0)), prof, sides, cells)
    # Galerie-Ring knapp unter der Spitze
    W.lathe(mb, Matrix.Translation((x, y, z0 + H * 0.86)),
            [(0, 0), (r0 + (r1 - r0) * 0.86 + 0.25, 0), (r0 + (r1 - r0) * 0.86 + 0.25, 0.12), (0, 0.12)],
            sides, [C('steel', 2), C('steel', 3), C('steel', 4)])


def metal_chimney(mb, x, y, z0, H, r, cap=True):
    W.cylinder(mb, (x, y, z0), (x, y, z0 + H), r, 8, 'steel', 2, cap=False)
    W.lathe(mb, Matrix.Translation((x, y, z0 + H)), [(r, 0), (r * 0.8, 0), (r * 0.8, -0.3), (0, -0.3)], 8,
            [C('soot'), C('soot'), C('black')])
    for z in (z0 + H * 0.33, z0 + H * 0.66):
        W.cylinder(mb, (x, y, z), (x, y, z + 0.08), r + 0.03, 8, 'steel', 4)
    if cap:
        # Regenhut auf drei Stuetzen
        for k in range(3):
            a = TAU * k / 3
            W.beam(mb, (x + math.cos(a) * r * 0.9, y + math.sin(a) * r * 0.9, z0 + H),
                   (x + math.cos(a) * r * 0.9, y + math.sin(a) * r * 0.9, z0 + H + 0.3), 0.03, 0.03, 'steel', 2)
        W.lathe(mb, Matrix.Translation((x, y, z0 + H + 0.3)), [(0, 0), (r * 1.5, 0), (0, r * 0.7)], 8,
                [C('steel', 1), C('steel', 4)])


def insulator(mb, x, y, z, h=0.45, r=0.09, sheds=3, sides=6):
    """Isolator (Porzellan, Schirme). Gibt die Spitze zurueck."""
    prof = [(0, 0)]
    for k in range(sheds):
        z0 = h * k / sheds
        prof += [(r * 0.55, z0), (r, z0 + h / sheds * 0.35), (r * 0.55, z0 + h / sheds * 0.7)]
    prof += [(r * 0.5, h), (0, h)]
    W.lathe(mb, Matrix.Translation((x, y, z)), prof, sides, C('insulator'))
    W.cylinder(mb, (x, y, z + h), (x, y, z + h + 0.06), 0.025, 6, 'steel', 4)
    return (x, y, z + h + 0.06)


def transformer(mb, cx, cy, z=0.0, s=1.0, n_ins=3, cooler=True):
    """Trafo: Kessel mit Kuehlrippen und Isolatoren oben. Gibt Position der mittleren Isolatorspitze zurueck."""
    box(mb, (cx, cy, z + 0.55 * s), (1.1 * s, 0.8 * s, 1.1 * s), 'turq', 2, bevel=0.1)
    box(mb, (cx, cy, z + 1.14 * s), (1.0 * s, 0.7 * s, 0.08 * s), 'turq', 3, bevel=0)
    if cooler:
        for k in range(5):
            box(mb, (cx - 0.4 * s + 0.2 * s * k, cy + 0.48 * s, z + 0.55 * s), (0.05 * s, 0.16 * s, 0.9 * s),
                'turq', 1, bevel=0)
    tips = []
    for k in range(n_ins):
        x = cx + (k - (n_ins - 1) / 2) * 0.32 * s
        tips.append(insulator(mb, x, cy - 0.05 * s, z + 1.18 * s, 0.4 * s, 0.08 * s, sheds=2, sides=5))
    # Warnschild (Blitz)
    bolt_sign(mb, cx - 0.25 * s, cy + 0.402 * s + 0.16 * s * 0, z + 0.7 * s, 0.22 * s)
    return tips[len(tips) // 2]


def bolt_sign(mb, x, y, z, size, facing='+Y'):
    """Gelbes Warndreieck mit schwarzem Blitz (Geometrie), Front = facing."""
    rz = {'+Y': 0.0, '-Y': math.pi, '+X': -math.pi / 2, '-X': math.pi / 2}[facing]
    R = Matrix.Translation((x, y, z)) @ Matrix.Rotation(rz, 4, 'Z')
    s = size
    tri = [(-s / 2, 0, -s * 0.43), (s / 2, 0, -s * 0.43), (0, 0, s * 0.43)]
    W.prism(mb, [R @ Vector(p) for p in tri], R.to_3x3() @ Vector((0, 0.012, 0)), 'signal', 4)
    tri2 = [(-s * 0.42, 0, -s * 0.37), (s * 0.42, 0, -s * 0.37), (0, 0, s * 0.36)]
    W.prism(mb, [R @ Vector(p) for p in tri2], R.to_3x3() @ Vector((0, 0.016, 0)), 'black')
    tri3 = [(-s * 0.34, 0, -s * 0.32), (s * 0.34, 0, -s * 0.32), (0, 0, s * 0.27)]
    W.prism(mb, [R @ Vector(p) for p in tri3], R.to_3x3() @ Vector((0, 0.02, 0)), 'signal', 4)
    # Blitz als zwei schraege Keile
    bolt_a = [(0.02, 0, s * 0.18), (-0.07 * s / 0.3, 0, -s * 0.02), (0.0, 0, -s * 0.02)]
    bolt_b = [(0.0, 0, s * 0.03), (0.07 * s / 0.3, 0, s * 0.03), (-0.03 * s / 0.3, 0, -s * 0.26)]
    for poly in (bolt_a, bolt_b):
        W.prism(mb, [R @ Vector(p) for p in poly], R.to_3x3() @ Vector((0, 0.024, 0)), 'black')


def heap(mb, cx, cy, rx, ry, h, seed, cols=('coal', 'coal_light'), sides=10, rings=4):
    """Schuetthaufen (Kegel mit Zufallsrand), Unterseite offen auf z=0."""
    rng = random.Random(seed)
    rs = []
    for i in range(rings):
        f = i / rings
        ring = []
        for k in range(sides):
            a = TAU * k / sides + i * 0.3
            j = 1 + rng.uniform(-0.12, 0.12)
            rr = (1 - f) ** 0.9 * j
            ring.append(mb.vert((cx + math.cos(a) * rx * rr, cy + math.sin(a) * ry * rr,
                                 h * (1 - (1 - f) ** 1.6) * (1 + rng.uniform(-0.05, 0.05)) if i else 0.0)))
        rs.append(ring)
    top = mb.vert((cx + rng.uniform(-0.1, 0.1) * rx, cy, h))
    ins = Vector((cx, cy, -h - 1.0))   # unter dem Boden: liegt fuer alle Mantelflaechen innen
    for i in range(rings - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            mb.face([rs[i][k], rs[i][k2], rs[i + 1][k2], rs[i + 1][k]], C(cols[(k + i) % 2]), False, inside=ins)
    for k in range(sides):
        mb.face([rs[-1][k], rs[-1][(k + 1) % sides], top], C(cols[k % 2]), False, inside=ins)


def lumps(mb, cx, cy, rx, ry, n, seed, z=0.0, col='coal', size=0.12):
    rng = random.Random(seed)
    for _ in range(n):
        a = rng.uniform(0, TAU)
        rr = rng.uniform(0.85, 1.15)
        K.add_shape(mb, K.OCTA, (cx + math.cos(a) * rx * rr, cy + math.sin(a) * ry * rr, z + size * 0.5),
                    (size, size * 0.9, size * 0.7), rng, lambda n_: C(col), jitter=0.2, rot=rng.uniform(0, 3),
                    smooth=False)


def windows(mb, x0, x1, y, z0, z1, n, facing=1, frame='blech_dark', pane='glass_dark'):
    """Fensterband: n Fenster zwischen x0..x1 auf der Wand y (facing +1 = +Y, -1 = -Y)."""
    w = (x1 - x0) / n
    for k in range(n):
        x = x0 + w * (k + 0.5)
        box(mb, (x, y + facing * 0.015, (z0 + z1) / 2), (w * 0.8, 0.03, z1 - z0), pane, bevel=0)
        box(mb, (x, y + facing * 0.03, z0 - 0.04), (w * 0.86, 0.06, 0.06), frame, bevel=0)


def windows_x(mb, y0, y1, x, z0, z1, n, facing=1, frame='blech_dark', pane='glass_dark'):
    w = (y1 - y0) / n
    for k in range(n):
        y = y0 + w * (k + 0.5)
        box(mb, (x + facing * 0.015, y, (z0 + z1) / 2), (0.03, w * 0.8, z1 - z0), pane, bevel=0)
        box(mb, (x + facing * 0.03, y, z0 - 0.04), (0.06, w * 0.86, 0.06), frame, bevel=0)


def glow_mb(c, sx, sy, sz):
    mb = K.MB()
    box(mb, c, (sx, sy, sz), 'ember', bevel=0, emit=True)
    K.add_shape(mb, K.OCTA, (c[0], c[1], c[2] + sz * 0.4), (sx * 0.35, sy * 0.4, sz * 0.9), None,
                lambda n: C('ember_hot', emit=True), smooth=False)
    return mb


def flame_mb(c, r, h):
    mb = K.MB()
    x, y, z = c
    W.lathe(mb, Matrix.Translation((x, y, z)), [(0, 0), (r, h * 0.2), (r * 0.7, h * 0.55), (0, h)], 6,
            [C('flame', emit=True), C('glow', emit=True), C('ember', emit=True)])
    W.lathe(mb, Matrix.Translation((x, y, z + h * 0.05)), [(0, 0), (r * 0.55, h * 0.2), (0, h * 0.6)], 5,
            [C('light', emit=True), C('flame', emit=True)], phase=0.4)
    return mb


def beacon_mb(c, r=0.12):
    mb = K.MB()
    K.add_shape(mb, K.OCTA, c, (r, r, r), None, lambda n: C('red', emit=True), smooth=False)
    return mb


def flicker(t, k=1.0):
    w = TAU * t
    return 1.0 + 0.14 * k * math.sin(3 * w) + 0.07 * k * math.sin(7 * w + 1.3) + 0.04 * k * math.sin(11 * w + 0.4)


def blink(t, phase=0.0):
    """Hindernisfeuer: 2 Blitze pro Loop."""
    f = (2 * t + phase) % 1.0
    return 1.0 if f < 0.3 else 0.05


def ash_chute(mb, port_c, wall_x, facing='+X', hopper_z=1.5):
    """Ascheausgang an einer +X-Seite: Oeffnung (W.port) auf 0,8 m, Aschebunker darueber mit Schuette
    schraeg in den Schacht, graue Asche sichtbar. wall_x = Gehaeusekante, bis zu der der Schacht reicht."""
    x, y, z = port_c
    chute = max(0.0, x - wall_x - 0.1)
    W.port(mb, port_c, facing, w=0.8, h=0.6, chute=chute)
    hx = x - 0.4
    # Bunker (Pyramidenstumpf-Optik: Kasten + Trichter), auf Stuetzen
    box(mb, (hx, y, hopper_z + 0.35), (0.6, 0.9, 0.7), 'blech', bevel=0)
    box(mb, (hx, y, hopper_z + 0.72), (0.66, 0.96, 0.06), 'orange', bevel=0)
    box(mb, (hx, y, hopper_z + 0.69), (0.5, 0.8, 0.02), 'ash', bevel=0)
    W.cylinder(mb, (hx, y, hopper_z), (hx, y, z + 0.5), 0.26, 4, 'blech', 2, r2=0.12, cap=False)
    for sy in (-1, 1):
        box(mb, (hx + 0.2, y + sy * 0.38, (hopper_z + 0.12) / 2), (0.06, 0.06, hopper_z - 0.12), 'blech_dark',
            bevel=0)
    # Schuette (offene Rinne) vom Trichterauslauf in den Schacht, Asche darin
    a, b = Vector((hx, y, z + 0.5)), Vector((x - 0.12, y, z + 0.1))
    d = b - a
    Mx = K.frame_matrix((a + b) / 2, d, (0, 1, 0))
    KK.box_m(mb, Mx, (0.5, d.length, 0.03), 'steel', 3, bevel=0)
    KK.box_m(mb, Mx, (0.4, d.length * 0.8, 0.03), 'ash', bevel=0, offset=(0, 0, 0.03))
    for s in (-1, 1):
        KK.box_m(mb, Mx, (0.03, d.length, 0.16), 'orange', bevel=0, offset=(s * 0.25, 0, 0.06))
    lumps(mb, x - 0.32, y, 0.1, 0.18, 3, int(x * 10 + y), z=z - 0.33, col='ash', size=0.07)


def far_spec(name, mb, budget=200):
    return {'name': name, 'dir': DIR, 'budget': (0, budget), 'parts': [(name, mb, None, None)],
            'view': {'markers': False, 'grid': False}}


# ------------------------------------------------------------------ 1. Holzkraftwerk 2x2

def power_wood():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2, z=0.1)
    # Gemauerter Ofen
    fx0, fx1, fy0, fy1, fh = -1.6, 1.6, -1.5, 0.9, 2.3
    box(mb, ((fx0 + fx1) / 2, (fy0 + fy1) / 2, 0.1 + fh / 2), (fx1 - fx0, fy1 - fy0, fh), 'brick', bevel=0)
    for k in range(1, 6):
        z = 0.1 + fh * k / 6
        box(mb, ((fx0 + fx1) / 2, (fy0 + fy1) / 2, z), (fx1 - fx0 + 0.02, fy1 - fy0 + 0.02, 0.035), 'brick_dark',
            bevel=0)
    # Gewoelbe-Abdeckung
    box(mb, ((fx0 + fx1) / 2, (fy0 + fy1) / 2, 0.1 + fh + 0.08), (fx1 - fx0 + 0.16, fy1 - fy0 + 0.16, 0.16),
        'concrete', 3, bevel=0)
    W.prism(mb, [(fx0 + 0.2, fy0 + 0.2, 2.56), (fx1 - 0.2, fy0 + 0.2, 2.56), (fx1 - 0.2, fy1 - 0.2, 2.56),
                 (fx0 + 0.2, fy1 - 0.2, 2.56)], (0, 0, 0.25), 'brick_dark')
    # Feueroeffnung vorn (Rahmen + dunkles Loch)
    dx, dz = 0.3, 0.75
    box(mb, (dx, fy1 - 0.27, dz), (0.7, 0.2, 0.6), 'black', bevel=0)
    for s in (-1, 1):
        box(mb, (dx + s * 0.4, fy1 + 0.04, dz), (0.1, 0.08, 0.8), 'steel', 1, bevel=0)
    box(mb, (dx, fy1 + 0.04, dz + 0.4), (0.9, 0.08, 0.1), 'steel', 1, bevel=0)
    box(mb, (dx, fy1 + 0.04, dz - 0.36), (0.9, 0.12, 0.08), 'steel', 0, bevel=0)
    # Aschekasten-Klappe unten
    box(mb, (dx, fy1 + 0.02, 0.28), (0.6, 0.06, 0.22), 'steel', 1, bevel=0)
    box(mb, (dx, fy1 + 0.06, 0.28), (0.3, 0.03, 0.04), 'steel', 4, bevel=0)
    # Schild "HEIZWERK – 100 % HOLZ AUS DER REGION"
    W.sign(mb, None, (0.0, fy1 + 0.05, 1.82), 0.105, bg='cream', fg=('wood_dark', 2), border='wood_dark',
           lines=['HEIZWERK', '100 % HOLZ AUS DER REGION'])
    # Brennstoff-Einwurf hinten (Feld links der Mitte)
    W.port(mb, (-1, -2, Z), '-Y', w=0.9, h=0.7, chute=0.4)
    box(mb, (-1, -1.66, 1.45), (1.2, 0.32, 0.5), 'brick', 1, bevel=0)
    # Blechschornstein hinten rechts
    metal_chimney(mb, 1.1, -0.9, 2.56, 4.6, 0.24)
    # Ascheausgang RECHTS (U4): Aschekasten am Ofen + Schuette zur Oeffnung (2, -1, 0.8)
    ash_chute(mb, (2.0, -1.0, Z), 1.6, '+X')
    # Abgaskanal Ofen -> Schornstein (gemauerter Fuchs)
    # Generator-Haeuschen vorn rechts mit Trafo
    box(mb, (1.45, 1.45, 0.65), (1.0, 1.0, 1.1), 'blech', bevel=0)
    box(mb, (1.45, 1.45, 1.24), (1.1, 1.1, 0.08), 'blech_dark', bevel=0)
    for k in range(4):
        box(mb, (1.95, 1.2 + 0.15 * k, 0.75), (0.02, 0.08, 0.6), 'blech_dark', bevel=0)
    W.pipe(mb, [(fx1, 0.5, 1.6), (1.45, 0.5, 1.6), (1.45, 1.1, 1.6), (1.45, 1.1, 1.28)], 0.07, 'steel', 2,
           cap=False)
    W.cylinder(mb, (1.45, 0.5, 1.6), (1.45, 0.5, 1.75), 0.1, 6, 'coral')
    tip = insulator(mb, 1.45, 1.45, 1.28, 0.45, 0.09)
    insulator(mb, 1.2, 1.45, 1.28, 0.35, 0.07)
    insulator(mb, 1.7, 1.45, 1.28, 0.35, 0.07)
    bolt_sign(mb, 1.45, 1.955, 0.75, 0.3)
    # Manometer am Ofen
    W.cylinder(mb, (-1.1, fy1, 1.3), (-1.1, fy1 + 0.06, 1.3), 0.12, 8, 'white')
    W.pipe(mb, [(-1.1, fy1 + 0.02, 1.18), (-1.1, fy1 + 0.02, 0.9)], 0.02, 'copper', 3)
    # Stammstapel vorn links + Hackklotz mit Axt
    log_stack(mb, -1.15, 1.45, 1.2, 0.13, rows=3)
    log(mb, (0.55, 1.35, 0.1), (0.55, 1.35, 0.5), 0.2)
    W.beam(mb, (0.55, 1.35, 0.55), (0.75, 1.55, 0.85), 0.04, 0.04, 'wood_light', 4)
    box(mb, (0.53, 1.33, 0.56), (0.03, 0.16, 0.1), 'steel', 4, bevel=0)
    # Laterne ueber der Tuer
    W.lamp(mb, (-0.55, fy1 + 0.1, 2.25))
    body = mb

    # Feuerklappe: geschlossen von Scharnier (x=-0.1) nach +X, offen um +110 Grad gedreht
    hinge = Vector((dx - 0.4, fy1 + 0.09, dz))
    door = K.MB()
    Mo = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(110), 4, 'Z')
    KK.box_m(door, Mo, (0.8, 0.06, 0.7), 'steel', 1, bevel=0, offset=(0.4, 0.0, 0))
    KK.box_m(door, Mo, (0.7, 0.03, 0.08), 'steel', 3, bevel=0, offset=(0.4, 0.04, 0.2))
    KK.box_m(door, Mo, (0.7, 0.03, 0.08), 'steel', 3, bevel=0, offset=(0.4, 0.04, -0.2))
    KK.box_m(door, Mo, (0.12, 0.08, 0.04), 'black', bevel=0, offset=(0.72, 0.07, 0.0))
    for s in (-1, 1):
        KK.box_m(door, Mo, (0.06, 0.08, 0.1), 'black', bevel=0, offset=(0.0, 0.0, s * 0.25))
    glow_c = (dx, fy1 - 0.08, dz - 0.15)
    glow = glow_mb(glow_c, 0.6, 0.18, 0.25)
    bones = [('fire_door', tuple(hinge), tuple(hinge + Vector((0, 0, 0.4))), 'root'),
             ('glow', glow_c, (glow_c[0], glow_c[1], glow_c[2] + 0.3), 'root')]

    def work(t):
        f = flicker(t)
        return {'glow': {'scale': (1.0 + 0.05 * math.sin(TAU * 5 * t), f, 1.0 + 0.1 * (f - 1))},
                'fire_door': {'rot': (0, 0.04 * math.sin(TAU * 2 * t), 0)}}

    def idle(t):
        return {'fire_door': {'rot': (0, -math.radians(110), 0)}, 'glow': {'scale': (0.6, 0.4, 0.6)}}
    return [{'name': 'power_wood', 'dir': DIR, 'budget': (2000, 4000), 'bones': bones,
             'parts': [('power_wood_body', body, None, 'root'), ('fire_door', door, tuple(hinge), 'fire_door'),
                       ('fire_glow', glow, glow_c, 'glow')],
             'empties': [('in', (-1, -2, Z)), ('out_side', (2.0, -1.0, Z)), ('power_out', tip),
                         ('smoke', (1.1, -0.9, 2.56 + 4.6 + 0.65))],
             'actions': {'work': (work, LOOP, True), 'idle': (idle, LOOP, True)},
             'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 1.0)}},
            far_spec('power_wood_far', power_wood_far())]


def power_wood_far():
    mb = K.MB()
    box(mb, (0, -0.3, 1.2), (3.2, 2.4, 2.3), 'brick', bevel=0)
    box(mb, (0.3, 0.92, 0.75), (0.7, 0.04, 0.6), 'ember', bevel=0, emit=True)
    box(mb, (1.45, 1.45, 0.65), (1.0, 1.0, 1.2), 'blech', bevel=0)
    box(mb, (-1.15, 1.45, 0.3), (1.2, 0.8, 0.6), 'bark', bevel=0)
    W.cylinder(mb, (1.1, -0.9, 2.3), (1.1, -0.9, 7.2), 0.24, 6, 'steel', 2)
    return mb


# ------------------------------------------------------------------ 2. Diesel-Aggregat 1x2

def power_diesel():
    mb = K.MB()
    W.plinth(mb, -1, 1, -2, 2, z=0.12)
    # Container-Generator
    x0, x1, y0, y1, h = -0.9, 0.9, -1.75, 1.0, 2.2
    body = K.MB()
    zc = 0.12 + 0.08 + h / 2
    box(body, (0, (y0 + y1) / 2, zc), (x1 - x0, y1 - y0, h), 'container_green', bevel=0)
    # Sicken (Trapezblech) auf den Seiten
    for k in range(9):
        y = y0 + 0.15 + k * (y1 - y0 - 0.3) / 8
        for s in (-1, 1):
            box(body, (s * (x1 + 0.015), y, zc), (0.03, 0.09, h * 0.9), 'container_green', 1 if s > 0 else 2,
                bevel=0)
    # Eckbeschlaege
    for sx in (x0, x1):
        for sy in (y0, y1):
            for sz in (0.2, zc + h / 2 - 0.08):
                box(body, (sx - math.copysign(0.07, sx), sy - math.copysign(0.07, sy), sz + 0.04),
                    (0.16, 0.16, 0.16), 'steel', 1, bevel=0)
    # Kufen
    for s in (-1, 1):
        box(body, (s * 0.6, (y0 + y1) / 2, 0.16), (0.16, y1 - y0, 0.08), 'black', bevel=0)
    # Kuehlergitter vorn
    box(body, (0, y1 + 0.01, zc + 0.2), (1.3, 0.03, 1.2), 'blech_dark', bevel=0)
    for k in range(8):
        box(body, (0, y1 + 0.03, zc - 0.32 + k * 0.15), (1.22, 0.03, 0.05), 'black', bevel=0)
    # Seitentuer + Bedienfeld links (-X)
    box(body, (x0 - 0.01, 0.2, zc - 0.1), (0.03, 0.8, 1.7), 'container_green', 2, bevel=0)
    box(body, (x0 - 0.03, -0.9, zc + 0.2), (0.04, 0.5, 0.4), 'blech_dark', bevel=0)
    box(body, (x0 - 0.05, -0.9, zc + 0.25), (0.02, 0.3, 0.12), 'lcd', bevel=0, emit=True)
    for k in range(3):
        box(body, (x0 - 0.05, -1.02 + 0.12 * k, zc + 0.08), (0.03, 0.06, 0.06), ['red', 'green', 'signal'][k],
            bevel=0)
    # Tank-Einfuellstutzen hinten = Brennstoff-Oeffnung
    W.hazard_bar(body, (0, y0 - 0.01, 0.12 + 0.08 + h - 0.1), (1.8, 0.03, 0.1), 'X')
    # Ansaugkasten auf dem Dach
    box(body, (0.35, -0.6, zc + h / 2 + 0.2), (0.6, 0.8, 0.4), 'blech', bevel=0)
    for k in range(4):
        box(body, (0.66, -0.9 + 0.2 * k, zc + h / 2 + 0.2), (0.02, 0.1, 0.3), 'black', bevel=0)
    # Kanisterstapel vorn
    for i, (cx, cz) in enumerate(((-0.55, 0.12), (-0.15, 0.12), (0.25, 0.12), (0.65, 0.12),
                                  (-0.35, 0.62), (0.05, 0.62), (0.45, 0.62), (-0.15, 1.12))):
        for cy in ((1.4, 1.75) if cz < 1 else (1.55,)):
            box(mb, (cx, cy, cz + 0.22), (0.17, 0.32, 0.44), 'container_red' if (i + int(cy * 10)) % 3 else 'red',
                bevel=0.15)
            box(mb, (cx, cy, cz + 0.47), (0.06, 0.18, 0.05), 'black', bevel=0)
            box(mb, (cx, cy + 0.12, cz + 0.47), (0.05, 0.04, 0.06), 'signal', 4, bevel=0)
    # Kabelabgang + Isolator auf dem Dach hinten links
    tip = insulator(body, -0.45, -1.35, zc + h / 2, 0.45, 0.09)
    insulator(body, -0.45, -1.0, zc + h / 2, 0.35, 0.07)
    W.pipe(body, [(-0.45, -1.6, zc + h / 2 + 0.05), (-0.45, -1.6, 0.4)], 0.04, 'black', 1, sides=5)
    bolt_sign(body, 0.5, y1 + 0.02, zc + 0.95, 0.3)
    # Einfuell-Oeffnung hinten
    W.port(mb, (0, -2, Z), '-Y', w=0.7, h=0.55, chute=0.15)
    W.pipe(mb, [(0, -1.8, Z + 0.2), (0, -1.76, Z + 0.2)], 0.1, 'signal', 4, cap=False)

    # Auspuff (wackelt): Fusspunkt auf dem Dach
    roof = zc + h / 2
    ex_p = Vector((-0.35, -0.2, roof))
    ex = K.MB()
    W.cylinder(ex, ex_p, ex_p + Vector((0, 0, 0.2)), 0.12, 8, 'steel', 2)
    W.pipe(ex, [ex_p + Vector((0, 0, 0.2)), ex_p + Vector((0, 0, 1.4)), ex_p + Vector((0, 0.15, 1.6))], 0.08,
           'soot', sides=8, cap=False)
    W.cylinder(ex, ex_p + Vector((0, 0, 0.55)), ex_p + Vector((0, 0, 0.95)), 0.11, 8, 'steel', 4)
    # Regenklappe
    KK.box_m(ex, Matrix.Translation(ex_p + Vector((0, 0.15, 1.62))) @ Matrix.Rotation(-0.4, 4, 'X'),
             (0.2, 0.2, 0.02), 'steel', 2, bevel=0, offset=(0, 0.08, 0))
    bones = [('body', (0, 0, 0.2), (0, 0, 0.7), 'root'),
             ('exhaust', tuple(ex_p), tuple(ex_p + Vector((0, 0, 0.4))), 'body')]

    def work(t):
        w = TAU * t
        return {'exhaust': {'rot': (0.06 * math.sin(8 * w), 0, 0.06 * math.sin(8 * w + 1.4))},
                'body': {'loc': (0.004 * math.sin(24 * w), 0, 0.003 * math.sin(24 * w + 1))}}
    return [{'name': 'power_diesel', 'dir': DIR, 'budget': (2000, 4000), 'bones': bones,
             'parts': [('power_diesel_base', mb, None, 'root'), ('power_diesel_body', body, (0, 0, 0.2), 'body'),
                       ('exhaust', ex, tuple(ex_p), 'exhaust')],
             'empties': [('in', (0, -2, Z)), ('power_out', tip, 'body'),
                         ('smoke', tuple(ex_p + Vector((0, 0.2, 1.65))), 'exhaust')],
             'actions': {'work': (work, LOOP, True), 'idle': IDLE},
             'footprint': (-1, 1, -2, 2), 'view': {'human': (1.6, 0.5)}},
            far_spec('power_diesel_far', power_diesel_far())]


def power_diesel_far():
    mb = K.MB()
    box(mb, (0, -0.375, 1.3), (1.8, 2.75, 2.2), 'container_green', bevel=0)
    box(mb, (0.05, 1.55, 0.6), (1.5, 0.7, 1.1), 'container_red', bevel=0)
    W.cylinder(mb, (-0.35, -0.2, 2.4), (-0.35, -0.2, 4.0), 0.1, 5, 'soot')
    return mb


# ------------------------------------------------------------------ 3. Kohlekraftwerk 4x3

def power_coal():
    mb = K.MB()
    W.plinth(mb, -4, 4, -3, 3, z=0.12, name='asphalt', base=3)
    # Kesselhaus
    hx0, hx1, hy0, hy1 = -3.9, 1.3, -1.2, 2.2
    W.panel_box(mb, ((hx0 + hx1) / 2, (hy0 + hy1) / 2, 0.12 + 1.4), (hx1 - hx0, hy1 - hy0, 2.8), 'brick',
                seam_name='brick_dark', axis_faces=('+Y', '-X'))
    W.panel_box(mb, ((hx0 + hx1) / 2, (hy0 + hy1) / 2, 2.92 + 2.6), (hx1 - hx0 - 0.1, hy1 - hy0 - 0.1, 5.2), 'blech',
                axis_faces=('+Y', '+X'))
    box(mb, ((hx0 + hx1) / 2, (hy0 + hy1) / 2, 8.15), (hx1 - hx0 + 0.1, hy1 - hy0 + 0.1, 0.1), 'blech_dark',
        bevel=0)
    # Sheddach-Aufsatz
    for k in range(3):
        x = hx0 + 0.9 + k * 1.7
        W.prism(mb, [(x - 0.8, hy0 + 0.2, 8.2), (x + 0.8, hy0 + 0.2, 8.2), (x + 0.8, hy0 + 0.2, 9.0)],
                (0, hy1 - hy0 - 0.4, 0), 'blech_dark')
        box(mb, (x + 0.79, (hy0 + hy1) / 2, 8.6), (0.03, hy1 - hy0 - 0.5, 0.6), 'glass_dark', bevel=0)
    # Fensterbaender vorne und links
    windows(mb, hx0 + 0.3, hx1 - 0.3, hy1 - 0.05, 3.5, 4.6, 6)
    windows(mb, hx0 + 0.3, hx1 - 0.3, hy1 - 0.05, 5.8, 6.9, 6)
    windows_x(mb, hy0 + 0.3, hy1 - 0.3, hx0 + 0.05, 4.0, 6.5, 2, facing=-1)
    windows(mb, hx0 + 0.4, -1.4, hy1, 1.0, 2.0, 3, pane='glass')
    # Tor vorn
    box(mb, (0.3, hy1 + 0.02, 1.4), (1.6, 0.04, 2.5), 'blech_dark', bevel=0)
    for k in range(9):
        box(mb, (0.3, hy1 + 0.045, 0.3 + k * 0.27), (1.56, 0.02, 0.03), 'steel', 2, bevel=0)
    W.hazard_bar(mb, (0.3, hy1 + 0.03, 2.75), (1.8, 0.06, 0.12), 'X')
    # Plakette "BRUECKENTECHNOLOGIE SEIT 1890"
    W.sign(mb, None, (-2.55, hy1 + 0.01, 2.45), 0.085, bg='gold', fg=('navy', 1), border='gold_dark',
           lines=['BRÜCKENTECHNOLOGIE', 'SEIT 1890'])
    # Rauchgaskanal zu den Schornsteinen
    W.pipe(mb, [(hx1, 0.0, 6.2), (2.9, 0.0, 6.2)], 0.45, 'steel', 1, sides=8, cap=False)
    W.pipe(mb, [(2.9, 0.0, 6.2), (2.9, 0.0, 5.0)], 0.45, 'steel', 1, sides=8, cap=False)
    box(mb, (2.9, 0.0, 6.2), (1.0, 3.2, 0.9), 'blech_dark', bevel=0)
    # Zwei rot-weisse Schornsteine 20 m
    for y in (-1.25, 1.25):
        box(mb, (2.9, y, 0.5), (1.3, 1.3, 0.8), 'concrete', 3, bevel=0)
        striped_chimney(mb, 2.9, y, 0.9, 19.1, 0.58, 0.4, bands=10, sides=8)
    # Kohleannahme hinten (Feldspalte links der Mitte: x = -1)
    W.port(mb, (-1, -3, Z), '-Y', w=1.0, h=0.7, chute=0.45)
    box(mb, (-1, -2.3, 1.0), (1.4, 1.0, 1.9), 'blech', bevel=0)
    W.hazard_bar(mb, (-1, -2.82, 1.5), (1.4, 0.04, 0.12), 'X')
    # Becherwerk-Turm von der Annahme hoch zum Kohlebunker im Kesselhaus
    W.panel_box(mb, (-1.0, -2.1, 5.0), (0.8, 0.7, 7.6), 'blech_light', seam_name='blech')
    box(mb, (-1.0, -2.1, 8.95), (1.0, 0.9, 0.3), 'blech_dark', bevel=0)
    # Bandbruecke oben ins Kesselhaus
    box(mb, (-1.0, (hy0 - 1.75) / 2, 8.4), (0.9, abs(hy0 + 1.75) + 0.1, 0.8), 'blech', bevel=0)
    windows_x(mb, -1.7, hy0, -0.55, 8.2, 8.55, 1, facing=1, pane='glass_dark')
    # Steigleiter am Becherwerk
    for s in (-1, 1):
        box(mb, (-1.0 + s * 0.2, -2.48, 4.6), (0.04, 0.04, 7.8), 'signal', 3, bevel=0)
    for k in range(5):
        box(mb, (-1.0, -2.48, 1.0 + k * 1.5), (0.4, 0.03, 0.03), 'signal', 3, bevel=0)
    # Kohlelager hinten rechts: Stuetzmauern
    box(mb, (2.6, -2.85, 0.6), (2.6, 0.2, 1.0), 'concrete', 2, bevel=0)
    box(mb, (1.4, -2.15, 0.6), (0.2, 1.6, 1.0), 'concrete', 2, bevel=0)
    box(mb, (2.6, -1.95, 0.13), (2.4, 1.6, 0.02), 'coal', bevel=0)
    # Trafo vorn links
    tip = transformer(mb, -3.0, 2.6, 0.12, s=0.7)
    W.pipe(mb, [(-3.0, 2.3, 1.1), (-3.0, hy1 + 0.02, 1.9)], 0.04, 'black', 1, sides=5, cap=False)
    # Rohrleitungen an der Fassade
    W.pipe(mb, [(hx1 + 0.05, 1.8, 0.3), (hx1 + 0.05, 1.8, 7.5)], 0.12, 'turq', 3, sides=6)
    W.pipe(mb, [(hx1 + 0.05, -0.8, 0.3), (hx1 + 0.05, -0.8, 4.5), (2.0, -0.8, 4.5)], 0.08, 'coral', 3, sides=6)
    W.lamp(mb, (-3.6, hy1 + 0.1, 3.0))
    W.lamp(mb, (1.0, hy1 + 0.1, 3.0))
    # Ascheausgang RECHTS (U5): Aschebunker ueber der Oeffnung (4, 1, 0.8), Aschekanal zwischen den Schornsteinen
    ash_chute(mb, (4.0, 1.0, Z), 3.62, '+X', hopper_z=2.6)
    W.pipe(mb, [(hx1, 0.3, 2.4), (3.75, 0.3, 2.4), (3.75, 1.0, 2.4), (3.75, 1.0, 2.15)], 0.13, 'blech', 2, sides=4)

    # Kohlehalde in drei Fuellstufen (getrennte Objekte, im Spiel eine sichtbar)
    piles = []
    for i, (h, rx, ry, nl) in enumerate(((0.45, 0.8, 0.6, 2), (0.9, 1.05, 0.68, 3), (1.5, 1.15, 0.72, 4))):
        p = K.MB()
        heap(p, 2.65, -2.0, rx, ry, h, 11 + i, sides=10, rings=5)
        lumps(p, 2.65, -2.0, rx * 0.95, ry * 0.95, nl, 31 + i, col='coal_light', size=0.1)
        piles.append(('coal_pile_%d' % (i + 1), p, (2.65, -2.0, 0.12), 'root'))
    for name, p, _, _ in piles:
        for k in range(len(p.v)):
            p.v[k] = p.v[k] + Vector((0, 0, 0.12))

    # Becherwerk-Kopfrad (dreht in work)
    wheel_c = Vector((-1.0, -2.1, 8.95))
    wh = K.MB()
    W.cylinder(wh, wheel_c + Vector((-0.52, 0, 0)), wheel_c + Vector((-0.5, 0, 0)), 0.38, 8, 'orange')
    for k in range(4):
        a = TAU * k / 8
        d = Vector((0, math.cos(a), math.sin(a))) * 0.36
        W.beam(wh, wheel_c + Vector((-0.54, 0, 0)) - d, wheel_c + Vector((-0.54, 0, 0)) + d, 0.03, 0.04,
               'orange_dark', x_hint=(1, 0, 0))
    W.cylinder(wh, wheel_c + Vector((-0.56, 0, 0)), wheel_c + Vector((-0.46, 0, 0)), 0.07, 6, 'steel', 4)
    beacons = []
    bones = [('wheel', tuple(wheel_c), tuple(wheel_c + Vector((-0.4, 0, 0))), 'root')]
    for i, y in enumerate((-1.25, 1.25)):
        c = (2.9, y + 0.44, 0.9 + 19.1 * 0.86 + 0.25)
        bones.append(('beacon_%d' % (i + 1), c, (c[0], c[1], c[2] + 0.3), 'root'))
        beacons.append(('beacon_%d' % (i + 1), beacon_mb(c), c, 'beacon_%d' % (i + 1)))

    def work(t):
        b1, b2 = blink(t), blink(t, 0.5)
        return {'wheel': {'rot': (0, TAU * 2 * t, 0)},
                'beacon_1': {'scale': (b1, b1, b1)}, 'beacon_2': {'scale': (b2, b2, b2)}}

    def idle(t):
        b = blink(t * 0.5)
        return {'beacon_1': {'scale': (b, b, b)}, 'beacon_2': {'scale': (b, b, b)}}
    return [{'name': 'power_coal', 'dir': DIR, 'budget': (2000, 4000), 'bones': bones,
             'parts': [('power_coal_body', mb, None, 'root'), ('elevator_wheel', wh, tuple(wheel_c), 'wheel')]
             + beacons + piles,
             'empties': [('in', (-1, -3, Z)), ('out_side', (4.0, 1.0, Z)), ('power_out', tip),
                         ('smoke_1', (2.9, -1.25, 20.0)), ('smoke_2', (2.9, 1.25, 20.0))],
             'actions': {'work': (work, LOOP, True), 'idle': (idle, LOOP, True)},
             'footprint': (-4, 4, -3, 3),
             'view': {'human': (4.6, 2.0), 'center': (0, 0, 9.5), 'width': 32, 'elev': 20}},
            far_spec('power_coal_far', power_coal_far())]


def power_coal_far():
    mb = K.MB()
    box(mb, (-1.3, 0.5, 4.1), (5.2, 3.4, 8.0), 'blech', bevel=0)
    box(mb, (-1.3, 0.5, 1.5), (5.25, 3.45, 2.8), 'brick', bevel=0)
    box(mb, (-1.0, -2.1, 4.6), (0.8, 0.7, 8.6), 'blech_light', bevel=0)
    box(mb, (2.65, -2.0, 0.5), (2.2, 1.5, 0.8), 'coal', bevel=0)
    for y in (-1.25, 1.25):
        prof = [(0.58, 0), (0.53, 4.8), (0.49, 9.6), (0.45, 14.4), (0.4, 20.0)]
        cells = [C('stripe_white'), C('stripe_red'), C('stripe_white'), C('stripe_red')]
        W.lathe(mb, Matrix.Translation((2.9, y, 0)), prof, 6, cells)
    return mb


# ------------------------------------------------------------------ 4. Oelkraftwerk 4x3

def power_oil():
    mb = K.MB()
    W.plinth(mb, -4, 4, -3, 3, z=0.12, name='asphalt', base=3)
    # Auffangwanne um die Tanks
    box(mb, (1.85, -1.55, 0.25), (4.2, 2.8, 0.06), 'concrete', 2, bevel=0)
    for (cx, cy, sx, sy) in ((1.85, -2.92, 4.2, 0.12), (1.85, -0.18, 4.2, 0.12), (-0.22, -1.55, 0.12, 2.8),
                             (3.92, -1.55, 0.12, 2.8)):
        box(mb, (cx, cy, 0.42), (sx, sy, 0.6), 'concrete', 3, bevel=0)
    # Tanks
    for cx, cy, r, h, col in ((1.15, -1.55, 1.2, 3.6, 'white'), (3.2, -1.95, 0.65, 2.6, 'white')):
        prof = [(r, 0.28), (r, h), (r * 0.6, h + 0.3), (0, h + 0.38)]
        W.lathe(mb, Matrix.Translation((cx, cy, 0)), prof, 14, [C(col, 3), C(col, 5), C(col, 4)])
        for k in range(1, 4):
            W.cylinder(mb, (cx, cy, 0.28 + (h - 0.28) * k / 4), (cx, cy, 0.28 + (h - 0.28) * k / 4 + 0.06),
                       r + 0.02, 14, 'steel', 3, cap=False)
        W.cylinder(mb, (cx, cy, 0.28 + h * 0.45), (cx, cy, 0.28 + h * 0.6), r + 0.015, 14, 'orange', cap=False)
        # Wendeltreppe angedeutet: Leiter + Gelaender oben
        lx, ly = cx + r * math.cos(2.3), cy + r * math.sin(2.3)
        W.beam(mb, (lx, ly + 0.05, 0.3), (lx, ly + 0.05, h + 0.2), 0.05, 0.05, 'signal', 3)
        for k in range(8):
            a = TAU * k / 8
            box(mb, (cx + math.cos(a) * r * 0.55, cy + math.sin(a) * r * 0.55, h + 0.55), (0.04, 0.04, 0.5),
                'signal', 3, bevel=0)
    # Maschinenhaus links
    hx0, hx1, hy0, hy1 = -3.9, -0.5, -1.0, 2.75
    W.panel_box(mb, ((hx0 + hx1) / 2, (hy0 + hy1) / 2, 0.12 + 2.3), (hx1 - hx0, hy1 - hy0, 4.6), 'blech')
    box(mb, ((hx0 + hx1) / 2, (hy0 + hy1) / 2, 4.78), (hx1 - hx0 + 0.1, hy1 - hy0 + 0.1, 0.12), 'blech_dark',
        bevel=0)
    windows(mb, hx0 + 0.3, hx1 - 0.3, hy1, 2.8, 3.8, 4)
    windows_x(mb, hy0 + 0.3, hy1 - 0.3, hx1, 2.8, 3.8, 4, facing=1)
    box(mb, (-2.9, hy1 + 0.02, 1.2), (1.4, 0.04, 2.1), 'blech_dark', bevel=0)
    W.hazard_bar(mb, (-2.9, hy1 + 0.03, 2.35), (1.6, 0.05, 0.12), 'X')
    box(mb, (-1.3, hy1 + 0.02, 1.05), (0.8, 0.04, 1.9), 'orange', bevel=0)
    # Kamin des Maschinenhauses
    metal_chimney(mb, -3.1, -0.3, 4.84, 6.2, 0.38, cap=False)
    # Roehrenbruecke Tanks -> Haus
    for x in (0.0, 1.0, 2.2):
        box(mb, (x, 0.3, 1.1), (0.12, 0.12, 2.0), 'steel', 2, bevel=0)
    box(mb, (1.1, 0.3, 2.1), (2.4, 0.4, 0.1), 'steel', 2, bevel=0)
    for k, (col, dz) in enumerate((('oil', 2.25), ('orange', 2.25), ('steel', 2.25))):
        y = 0.18 + 0.12 * k
        W.pipe(mb, [(hx1, y, dz), (2.3, y, dz)], 0.05, col, 3 if col != 'oil' else 3, sides=6, cap=False)
    W.pipe(mb, [(1.15, -0.32, 0.5), (1.15, 0.18, 0.5), (1.15, 0.18, dz)], 0.06, 'oil', sides=6, cap=False)
    W.pipe(mb, [(3.2, -1.28, 0.5), (3.2, 0.3, 0.5), (2.3, 0.3, 0.5), (2.3, 0.3, 2.25)], 0.05, 'oil', sides=6,
           cap=False)
    for x in (0.4, 1.6):
        W.lathe(mb, axis_x((x, 0.18, 2.25)), [(0, -0.05), (0.1, -0.05), (0.1, 0.05), (0, 0.05)], 6,
                [C('red'), C('red'), C('red')])
    # Oel-Annahme hinten (Feldspalte links der Mitte: x = -1)
    W.port(mb, (-1, -3, Z), '-Y', w=0.8, h=0.6, chute=0.5)
    box(mb, (-1, -2.25, 0.9), (1.2, 0.9, 1.6), 'blech_dark', bevel=0)
    W.pipe(mb, [(-1, -1.85, 0.6), (-1, -1.0, 0.6)], 0.08, 'oil', sides=6, cap=False)
    W.cylinder(mb, (-1, -2.25, 1.7), (-1, -2.25, 1.85), 0.25, 8, 'signal', 4)
    # Trafo vorn rechts
    tip = transformer(mb, 1.7, 2.15, 0.12, s=0.85)
    tip2 = transformer(mb, 3.1, 2.15, 0.12, s=0.7, n_ins=2)
    W.pipe(mb, [(hx1, 2.0, 3.0), (0.9, 2.0, 3.0), (0.9, 2.0, 1.2)], 0.05, 'black', 1, sides=5, cap=False)
    # Fackelmast vorn rechts
    fx, fy = 3.4, 0.55
    W.cylinder(mb, (fx, fy, 0.12), (fx, fy, 0.5), 0.35, 8, 'concrete', 3)
    W.cylinder(mb, (fx, fy, 0.5), (fx, fy, 9.0), 0.13, 8, 'steel', 2, cap=False)
    for k in range(4):
        z = 1.5 + k * 2.0
        W.cylinder(mb, (fx, fy, z), (fx, fy, z + 0.25), 0.18, 8, 'stripe_red' if k % 2 else 'stripe_white')
    W.lathe(mb, Matrix.Translation((fx, fy, 9.0)), [(0.13, 0), (0.2, 0.1), (0.2, 0.3), (0.12, 0.3), (0, 0.25)], 8,
            [C('soot'), C('soot'), C('black'), C('black')])
    # Abspannseile (duenne Balken)
    for k in range(3):
        a = TAU * k / 3 + 0.3
        gx, gy = fx + math.cos(a) * 0.55, fy + math.sin(a) * 0.55
        W.beam(mb, (gx, gy, 0.15), (fx, fy, 6.0), 0.015, 0.015, 'steel', 4)
    W.pipe(mb, [(3.2, -1.28, 2.4), (3.4, -0.2, 2.4), (fx, fy - 0.13, 2.4)], 0.04, 'steel', 3, sides=5, cap=False)
    W.lamp(mb, (-3.7, hy1 + 0.1, 2.6))

    fl_c = Vector((fx, fy, 9.3))
    fl = flame_mb(fl_c, 0.35, 1.4)
    bones = [('flare', tuple(fl_c), tuple(fl_c + Vector((0, 0, 0.5))), 'root')]

    def work(t):
        f = flicker(t, 1.6)
        w = TAU * t
        return {'flare': {'scale': (f, f * 1.1, f), 'rot': (0.08 * math.sin(3 * w), 0.6 * t * TAU,
                                                            0.08 * math.sin(5 * w + 1))}}

    def idle(t):
        f = 0.35 + 0.03 * math.sin(TAU * 2 * t)
        return {'flare': {'scale': (f, f, f)}}
    return [{'name': 'power_oil', 'dir': DIR, 'budget': (2000, 4000), 'bones': bones,
             'parts': [('power_oil_body', mb, None, 'root'), ('flare', fl, tuple(fl_c), 'flare')],
             'empties': [('in', (-1, -3, Z)), ('power_out', tip), ('fx', tuple(fl_c + Vector((0, 0, 1.4))), 'flare'),
                         ('smoke', (-3.1, -0.3, 11.04))],
             'actions': {'work': (work, LOOP, True), 'idle': (idle, LOOP, True)},
             'footprint': (-4, 4, -3, 3),
             'view': {'human': (4.6, 2.0), 'center': (0, 0, 5.0), 'width': 21, 'elev': 22}},
            far_spec('power_oil_far', power_oil_far())]


def axis_x(c):
    return W.axis_M(c, (1, 0, 0))


def power_oil_far():
    mb = K.MB()
    box(mb, (-2.2, 0.95, 2.4), (3.4, 3.9, 4.7), 'blech', bevel=0)
    W.cylinder(mb, (1.15, -1.55, 0), (1.15, -1.55, 3.9), 1.2, 8, 'white', 4)
    W.cylinder(mb, (3.2, -1.95, 0), (3.2, -1.95, 2.9), 0.65, 6, 'white', 4)
    W.cylinder(mb, (3.4, 0.55, 0), (3.4, 0.55, 9.3), 0.15, 4, 'steel', 2)
    W.cylinder(mb, (-3.1, -0.3, 4.8), (-3.1, -0.3, 11.0), 0.38, 6, 'steel', 2)
    box(mb, (3.4, 0.55, 9.9), (0.4, 0.4, 1.0), 'flame', bevel=0, emit=True)
    return mb


# ------------------------------------------------------------------ 5. Gasturbinen-Halle 3x3

def power_gas():
    mb = K.MB()
    W.plinth(mb, -3, 3, -3, 3, z=0.12, name='concrete', base=4)
    hx0, hx1, hy0, hy1, hh = -2.9, 2.9, -2.6, 1.7, 6.0
    # Glatte Fassade: Grundkoerper weiss, Fugenraster flach, Attika
    box(mb, (0, (hy0 + hy1) / 2, 0.12 + hh / 2), (hx1 - hx0, hy1 - hy0, hh), 'white', bevel=0)
    for k in range(1, 6):
        x = hx0 + (hx1 - hx0) * k / 6
        box(mb, (x, hy1 + 0.004, 0.12 + hh / 2), (0.02, 0.01, hh * 0.98), 'white', 1, bevel=0)
    box(mb, (0, (hy0 + hy1) / 2, 0.12 + hh + 0.1), (hx1 - hx0 + 0.06, hy1 - hy0 + 0.06, 0.2), 'steel', 4,
        bevel=0)
    # Fensterband (durchgehend) + Sockel
    box(mb, (0, hy1 + 0.01, 4.2), (hx1 - hx0 - 0.4, 0.03, 0.9), 'glass', bevel=0)
    for k in range(9):
        box(mb, (hx0 + 0.2 + (hx1 - hx0 - 0.4) * k / 8, hy1 + 0.03, 4.2), (0.05, 0.03, 0.95), 'steel', 4, bevel=0)
    box(mb, (0, hy1 + 0.01, 0.4), (hx1 - hx0, 0.03, 0.56), 'gas_blue', bevel=0)
    for s in (-1, 1):
        box(mb, (s * (hx1 + 0.01), (hy0 + hy1) / 2, 4.2), (0.03, hy1 - hy0 - 0.4, 0.9), 'glass', bevel=0)
        box(mb, (s * (hx1 + 0.01), (hy0 + hy1) / 2, 0.4), (0.03, hy1 - hy0, 0.56), 'gas_blue', bevel=0)
    # Eingang mit Vordach
    box(mb, (-1.6, hy1 + 0.02, 1.25), (1.4, 0.04, 2.1), 'glass_dark', bevel=0)
    box(mb, (-1.6, hy1 + 0.45, 2.45), (2.0, 0.9, 0.08), 'steel', 4, bevel=0)
    # Schild "UEBERGANGSWEISE SAUBER"
    W.sign(mb, 'ÜBERGANGSWEISE SAUBER', (0.0, hy1 + 0.05, 5.25), 0.2, bg='white', fg=('turq', 1), pad=0.1,
           border='gas_blue')
    # Ansauggitter (Filterhaus) auf dem Dach + Luftkuehler
    box(mb, (-1.2, -0.5, 6.12 + 0.9), (2.4, 2.4, 1.8), 'blech_light', bevel=0)
    for k in range(7):
        box(mb, (-1.2, 0.71, 6.4 + k * 0.22), (2.3, 0.03, 0.08), 'blech_dark', bevel=0)
    for k in range(7):
        box(mb, (-2.41, -0.5, 6.4 + k * 0.22), (0.03, 2.3, 0.08), 'blech_dark', bevel=0)
    # Schlanker Kamin hinten rechts
    cx, cy = 1.9, -1.6
    W.cylinder(mb, (cx, cy, 0.12 + hh), (cx, cy, 0.12 + hh + 0.6), 0.7, 10, 'steel', 3)
    W.cylinder(mb, (cx, cy, 6.72), (cx, cy, 17.0), 0.42, 10, 'steel', 4, cap=False)
    W.lathe(mb, Matrix.Translation((cx, cy, 17.0)), [(0.42, 0), (0.33, 0), (0.33, -0.4), (0, -0.4)], 10,
            [C('soot'), C('soot'), C('black')])
    W.cylinder(mb, (cx, cy, 16.3), (cx, cy, 16.45), 0.5, 10, 'gas_blue')
    W.cylinder(mb, (cx, cy, 13.0), (cx, cy, 13.12), 0.58, 10, 'steel', 2)
    # Gasleitung hinten (mittlere Feldspalte x = 0)
    W.port(mb, (0, -3, Z), '-Y', w=0.7, h=0.55, chute=0.3)
    W.pipe(mb, [(0.6, -3.0 + 0.15, 1.5), (0.6, -2.7, 1.5), (0.6, -2.7, 0.3)], 0.09, 'signal', 4, sides=8,
           cap=False)
    W.lathe(mb, W.axis_M((0.6, -2.95, 1.5), (0, 1, 0)), [(0, 0), (0.16, 0), (0.16, 0.08), (0, 0.08)], 8,
            [C('signal', 3), C('signal', 2), C('signal', 5)])
    W.hazard_bar(mb, (-0.9, -2.62, 1.2), (0.9, 0.03, 0.1), 'X')
    # Trafo vorn rechts (Gitterzaun angedeutet)
    tip = transformer(mb, 1.8, 2.35, 0.12, s=0.8)
    for x in (0.9, 2.8):
        box(mb, (x, 2.35, 0.75), (0.05, 1.1, 1.3), 'fence_grey', bevel=0) if False else None
    for k in range(5):
        box(mb, (0.95 + k * 0.45, 2.95, 0.75), (0.04, 0.04, 1.3), 'steel', 3, bevel=0)
    box(mb, (1.85, 2.95, 1.38), (1.85, 0.03, 0.04), 'steel', 3, bevel=0)
    box(mb, (1.85, 2.95, 0.6), (1.85, 0.02, 0.9), 'fence_grey', bevel=0)
    W.pipe(mb, [(1.8, hy1, 3.0), (1.8, 2.1, 3.0), (1.8, 2.1, 1.1)], 0.05, 'black', 1, sides=5, cap=False)
    W.lamp(mb, (2.7, hy1 + 0.1, 2.6))
    # Geschaeftsmaessige Fahnenmasten (leer)
    for x in (-2.6, -2.2):
        W.cylinder(mb, (x, 2.75, 0.12), (x, 2.75, 3.8), 0.03, 5, 'steel', 4)

    fan_c = Vector((1.0, 0.3, 6.12 + 0.25))
    fan = K.MB()
    W.cylinder(fan, fan_c + Vector((0, 0, 0.0)), fan_c + Vector((0, 0, 0.12)), 0.12, 6, 'steel', 2)
    for k in range(4):
        a = TAU * k / 4
        M = Matrix.Translation(fan_c + Vector((0, 0, 0.06))) @ Matrix.Rotation(a, 4, 'Z') @ \
            Matrix.Rotation(0.35, 4, 'Y')
        KK.box_m(fan, M, (0.55, 0.2, 0.02), 'steel', 3, bevel=0, offset=(0.35, 0, 0))
    W.lathe(mb, Matrix.Translation(fan_c - Vector((0, 0, 0.25))),
            [(0.7, 0), (0.75, 0), (0.75, 0.5), (0.7, 0.5)], 12, [C('blech_dark'), C('blech'), C('blech_dark')])
    bones = [('fan', tuple(fan_c), tuple(fan_c + Vector((0, 0, 0.3))), 'root')]
    return [{'name': 'power_gas', 'dir': DIR, 'budget': (2000, 4000), 'bones': bones,
             'parts': [('power_gas_body', mb, None, 'root'), ('fan', fan, tuple(fan_c), 'fan')],
             'empties': [('in', (0, -3, Z)), ('power_out', tip), ('smoke', (cx, cy, 17.0))],
             'actions': {'work': (lambda t: {'fan': {'rot': (0, TAU * 4 * t, 0)}}, LOOP, True), 'idle': IDLE},
             'footprint': (-3, 3, -3, 3),
             'view': {'human': (3.6, 2.0), 'center': (0, 0, 8.0), 'width': 26, 'elev': 22}},
            far_spec('power_gas_far', power_gas_far())]


def power_gas_far():
    mb = K.MB()
    box(mb, (0, -0.45, 3.1), (5.8, 4.3, 6.0), 'white', bevel=0)
    box(mb, (0, 1.76, 4.2), (5.4, 0.04, 0.9), 'glass', bevel=0)
    box(mb, (-1.2, -0.5, 7.0), (2.4, 2.4, 1.8), 'blech_light', bevel=0)
    W.cylinder(mb, (1.9, -1.6, 6.1), (1.9, -1.6, 17.0), 0.42, 6, 'steel', 4)
    box(mb, (1.8, 2.35, 0.6), (1.0, 0.8, 1.1), 'turq', bevel=0)
    return mb


# ------------------------------------------------------------------ 6. Megablock 6x5

TOWER_PROF = [(2.5, 0.0), (2.2, 3.0), (1.85, 7.0), (1.7, 10.5), (1.75, 13.5), (1.92, 16.5)]


def cooling_tower(mb, cx, cy, sides=12):
    prof = list(TOWER_PROF)
    cells = [C('tower'), C('tower'), C('tower_dark'), C('tower'), C('tower')]
    ri = TOWER_PROF[-1][0] * 0.92
    prof += [(ri, 16.5), (ri, 15.6), (0, 15.6)]
    cells += [C('tower', 5) if False else C('tower'), C('soot'), C('steam')]
    W.lathe(mb, Matrix.Translation((cx, cy, 0.12)), prof, sides, cells)
    # Stuetzen-Kranz unten (dunkler Lufteintritt)
    W.lathe(mb, Matrix.Translation((cx, cy, 0.12)), [(2.52, 0), (2.52, 0.9), (2.42, 0.9)], sides,
            [C('soot'), C('tower_dark')])
    # Wartungsbuehne-Streifen oben
    W.lathe(mb, Matrix.Translation((cx, cy, 15.0)), [(1.9, 0), (1.95, 0), (1.95, 0.2), (1.9, 0.2)], sides,
            [C('stripe_red'), C('stripe_red'), C('stripe_red')])


def power_megablock():
    mb = K.MB()
    W.plinth(mb, -6, 6, -5, 5, z=0.12, name='asphalt', base=3)
    # Kuehltuerme hinten
    for x in (-3.4, 3.4):
        cooling_tower(mb, x, -2.45, sides=10)
    # Hauptschornstein in der Mitte, 28 m
    box(mb, (0.9, -2.4, 0.8), (2.0, 2.0, 1.4), 'concrete', 2, bevel=0)
    striped_chimney(mb, 0.9, -2.4, 1.5, 26.5, 0.85, 0.55, bands=12, sides=8)
    # Blockgebaeude vorn
    bx0, bx1, by0, by1, bh = -5.9, 5.9, -0.3, 4.75, 10.5
    W.panel_box(mb, (0, (by0 + by1) / 2, 0.12 + bh / 2), (bx1 - bx0, by1 - by0, bh), 'blech', seam_name='blech_dark',
                axis_faces=('+Y',))
    box(mb, (0, (by0 + by1) / 2, 0.12 + 1.5), (bx1 - bx0 + 0.04, by1 - by0 + 0.04, 3.0), 'brick', bevel=0)
    box(mb, (0, (by0 + by1) / 2, 0.12 + bh + 0.12), (bx1 - bx0 + 0.1, by1 - by0 + 0.1, 0.24), 'blech_dark', bevel=0)
    # Kesselhaus-Aufsatz (hoeher) links
    W.panel_box(mb, (-2.8, 1.8, 0.12 + bh + 2.5), (5.0, 3.6, 5.0), 'blech_light', seam_name='blech', axis_faces=('+Y',))
    box(mb, (-2.8, 1.8, 0.12 + bh + 5.08), (5.1, 3.7, 0.16), 'blech_dark', bevel=0)
    windows(mb, -5.1, -0.5, 3.6, 12.0, 14.2, 3)
    windows(mb, bx0 + 0.4, bx1 - 0.4, by1, 4.0, 5.4, 4)
    windows(mb, bx0 + 0.4, bx1 - 0.4, by1, 6.6, 8.0, 4)
    for s in (-1, 1):
        windows_x(mb, by0 + 0.4, by1 - 0.4, s * bx1, 4.0, 8.0, 2, facing=s)
    # Schild "ENERGIEPARTNER DES WALDES" ueber den Fenstern
    W.sign(mb, 'ENERGIEPARTNER DES WALDES', (0.0, by1 + 0.05, 9.4), 0.42, bg='navy', fg=('cream', 4), pad=0.18,
           border='green')
    # Firmenblatt (gruen) neben dem Schild – ein Blatt reicht
    KK.box_m(mb, Matrix.Translation((-5.0, by1 + 0.07, 9.4)) @ Matrix.Rotation(0.7, 4, 'Y'), (0.7, 0.04, 0.35),
             'green', 4, bevel=0)
    # Tore
    for x in (-3.5, 3.5):
        box(mb, (x, by1 + 0.02, 1.6), (2.4, 0.04, 3.0), 'blech_dark', bevel=0)
        W.hazard_bar(mb, (x, by1 + 0.03, 3.2), (2.6, 0.06, 0.14), 'X', n=11)
    box(mb, (0, by1 + 0.02, 1.2), (1.4, 0.04, 2.2), 'glass_dark', bevel=0)
    # Kohle-Bandbruecke von hinten (x = -1) schraeg hoch in den Block
    W.port(mb, (-1, -5, Z), '-Y', w=1.0, h=0.7, chute=0.4)
    box(mb, (-1, -4.25, 1.0), (1.5, 1.0, 1.8), 'blech', bevel=0)
    a, b = Vector((-1, -4.0, 2.0)), Vector((-1, by0, 7.5))
    W.beam(mb, a, b, 1.0, 0.9, 'blech_light', x_hint=(1, 0, 0))
    for k in range(4):
        p = a.lerp(b, 0.15 + 0.22 * k)
        if p.z > 2.0:
            box(mb, (p.x, p.y, (p.z - 0.4) / 2 + 0.06), (0.25, 0.25, p.z - 0.4), 'steel', 2, bevel=0)
    # Trafo-Reihe auf dem Dach rechts
    tips = []
    for x in (2.4, 4.4):
        tips.append(transformer(mb, x, 2.6, 0.12 + bh + 0.24, s=0.9))
    # Rauchgaskanal Block -> Schornstein
    W.pipe(mb, [(0.9, by0, 8.0), (0.9, -1.4, 8.0), (0.9, -2.4, 8.0)], 0.6, 'steel', 1, sides=8, cap=False)
    # Rohrbuendel zu den Kuehltuermen
    for x in (-3.4, 3.4):
        W.pipe(mb, [(x * 0.7, by0, 1.6), (x * 0.82, -1.0, 1.6), (x, -1.0, 1.6), (x, -1.0, 0.6)], 0.22, 'turq',
               3, sides=4, cap=False)
    for x in (-5.5, 5.5):
        W.lamp(mb, (x, by1 + 0.1, 3.4))
    # Ascheausgang RECHTS (U5): Aschebunker ueber der Oeffnung (6, -1, 0.8), Kanal aus dem Block
    ash_chute(mb, (6.0, -1.0, Z), 5.55, '+X', hopper_z=2.8)
    W.pipe(mb, [(5.3, by0, 3.6), (5.3, -1.0, 3.6), (5.3, -1.0, 3.1)], 0.16, 'blech', 2, sides=6)

    beacon_c = Vector((0.9, -2.4 + 0.75, 1.5 + 26.5 * 0.86 + 0.25))
    bc = beacon_mb(tuple(beacon_c), 0.16)
    bc2_c = Vector((-2.8, 1.8 + 1.85, 0.12 + bh + 5.3))
    bc2 = beacon_mb(tuple(bc2_c), 0.12)
    bones = [('beacon_1', tuple(beacon_c), tuple(beacon_c + Vector((0, 0, 0.3))), 'root'),
             ('beacon_2', tuple(bc2_c), tuple(bc2_c + Vector((0, 0, 0.3))), 'root')]

    def work(t):
        b1, b2 = blink(t), blink(t, 0.5)
        return {'beacon_1': {'scale': (b1,) * 3}, 'beacon_2': {'scale': (b2,) * 3}}

    def idle(t):
        b = blink(t * 0.5)
        return {'beacon_1': {'scale': (b,) * 3}, 'beacon_2': {'scale': (b,) * 3}}
    return [{'name': 'power_megablock', 'dir': DIR, 'budget': (2000, 4000), 'bones': bones,
             'parts': [('power_megablock_body', mb, None, 'root'), ('beacon_1', bc, tuple(beacon_c), 'beacon_1'),
                       ('beacon_2', bc2, tuple(bc2_c), 'beacon_2')],
             'empties': [('in', (-1, -5, Z)), ('out_side', (6.0, -1.0, Z)), ('power_out', tips[0]), ('smoke', (0.9, -2.4, 28.0)),
                         ('steam_1', (-3.4, -2.45, 16.6)), ('steam_2', (3.4, -2.45, 16.6))],
             'actions': {'work': (work, LOOP, True), 'idle': (idle, LOOP, True)},
             'footprint': (-6, 6, -5, 5),
             'view': {'human': (6.6, 3.0), 'center': (0, 0, 13.5), 'width': 44, 'elev': 18}},
            far_spec('power_megablock_far', power_megablock_far())]


def power_megablock_far():
    mb = K.MB()
    box(mb, (0, 2.3, 5.4), (11.8, 5.2, 10.6), 'blech', bevel=0)
    box(mb, (-2.8, 1.8, 13.2), (5.0, 3.6, 5.0), 'blech_light', bevel=0)
    box(mb, (0, 4.92, 9.4), (8.8, 0.04, 0.8), 'navy', bevel=0)
    for x in (-3.4, 3.4):
        W.lathe(mb, Matrix.Translation((x, -2.45, 0)), [(2.5, 0), (1.75, 9.0), (1.92, 16.6), (0, 15.8)], 8,
                [C('tower'), C('tower'), C('steam')])
    W.lathe(mb, Matrix.Translation((0.9, -2.4, 0)), [(0.85, 0), (0.75, 9.0), (0.65, 18.0), (0.55, 28.0)], 6,
            [C('stripe_white'), C('stripe_red'), C('stripe_white')])
    return mb


# ------------------------------------------------------------------ Netz

def power_pole_wood():
    mb = K.MB()
    # Mast (konisch, imprägniert), 8 m
    W.lathe(mb, Matrix.Translation((0, 0, 0)), [(0.15, 0), (0.12, 8.0), (0, 8.08)], 8,
            [C('wood_dark', 2), C('wood_dark', 3)])
    # Querträger
    box(mb, (0, 0, 7.4), (1.7, 0.12, 0.14), 'wood_dark', 3, bevel=0)
    for s in (-1, 1):
        W.beam(mb, (0, 0.0, 6.8), (s * 0.55, 0.0, 7.33), 0.06, 0.06, 'steel', 2, x_hint=(0, 1, 0))
    tips = []
    for s in (-1, 1):
        W.cylinder(mb, (s * 0.7, 0, 7.47), (s * 0.7, 0, 7.55), 0.03, 5, 'steel', 3)
        tips.append(insulator(mb, s * 0.7, 0, 7.55, 0.28, 0.07, sheds=3))
    # Erdungsdraht + Schild + Steigeisen
    W.cylinder(mb, (0.12, 0.05, 0.0), (0.11, 0.05, 6.9), 0.01, 3, 'steel', 4, cap=False)
    bolt_sign(mb, 0, 0.14, 2.6, 0.26)
    for k in range(10):
        s = 1 if k % 2 else -1
        box(mb, (s * 0.15, 0, 2.8 + k * 0.4), (0.12, 0.03, 0.03), 'steel', 3, bevel=0)
    # Ringe der Nummerierung (Farbbaender)
    W.cylinder(mb, (0, 0, 2.0), (0, 0, 2.1), 0.142, 8, 'signal', 4, cap=False)
    return {'name': 'power_pole_wood', 'dir': DIR, 'budget': (0, 1500), 'parts': [('power_pole_wood', mb, None)],
            'empties': [('wire_a', tips[0]), ('wire_b', tips[1])], 'view': {'human': (1.4, 0.0)}}


def power_pole_steel():
    mb = K.MB()
    H = 25.0
    levels = [0.0, 4.5, 9.0, 13.0, 17.0, 21.0, 23.0]

    def half(z):
        return 1.6 + (0.45 - 1.6) * (z / H) if z <= 21.0 else 0.45 * 1.0 + 0.0 * z
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    for sx, sy in corners:
        pts = [(sx * half(z), sy * half(z), z) for z in levels]
        for i in range(len(pts) - 1):
            W.beam(mb, pts[i], pts[i + 1], 0.09, 0.09, 'steel', 2, x_hint=(sx, -sy, 0))
        box(mb, (sx * 1.6, sy * 1.6, 0.25), (0.5, 0.5, 0.5), 'concrete', 3, bevel=0)
    for i in range(1, len(levels)):
        z0, z1 = levels[i - 1], levels[i]
        for k in range(4):
            ax, ay = corners[k]
            bx, by = corners[(k + 1) % 4]
            p1 = Vector((ax * half(z1), ay * half(z1), z1))
            p2 = Vector((bx * half(z1), by * half(z1), z1))
            W.beam(mb, p1, p2, 0.05, 0.05, 'steel', 3, x_hint=(0, 0, 1))
            q1 = Vector((ax * half(z0), ay * half(z0), z0))
            q2 = Vector((bx * half(z0), by * half(z0), z0))
            if i < len(levels) - 1:
                W.beam(mb, q1, p2, 0.04, 0.04, 'steel', 4, x_hint=(0, 0, 1))
                W.beam(mb, q2, p1, 0.04, 0.04, 'steel', 4, x_hint=(0, 0, 1))
    # Spitze
    for sx, sy in corners:
        W.beam(mb, (sx * 0.45, sy * 0.45, 23.0), (0, 0, H), 0.06, 0.06, 'steel', 2, x_hint=(sx, -sy, 0))
    # Traversen bei 21 m (dreieckig, je Seite 4 m)
    tips = []
    for s in (-1, 1):
        for y in (-0.45, 0.45):
            W.beam(mb, (s * 0.45, y, 21.0), (s * 4.2, 0, 21.0), 0.08, 0.08, 'steel', 2, x_hint=(0, 0, 1))
            W.beam(mb, (s * 0.45, y, 22.6), (s * 4.2, 0, 21.05), 0.05, 0.05, 'steel', 3, x_hint=(0, 0, 1))
        # Haengeisolatorkette
        top = Vector((s * 4.0, 0, 21.0))
        W.cylinder(mb, top, top - Vector((0, 0, 0.12)), 0.02, 4, 'steel', 4)
        for k in range(3):
            z = 20.8 - k * 0.3
            W.lathe(mb, Matrix.Translation((s * 4.0, 0, z - 0.06)), [(0.03, 0), (0.13, 0.05), (0.03, 0.1)], 5,
                    C('insulator'))
        W.cylinder(mb, top - Vector((0, 0, 1.05)), top - Vector((0, 0, 1.15)), 0.04, 5, 'steel', 4)
        tips.append(tuple(top - Vector((0, 0, 1.15))))
    # Warnschild + Rot-weisse Markierung an der Spitze
    bolt_sign(mb, 0, -1.4, 3.0, 0.4, facing='-Y') if False else None
    KK.box_m(mb, Matrix.Translation((0, 1.6 - (1.6 - 0.45) * 3.0 / H + 0.06, 3.0)), (0.5, 0.02, 0.5), 'white',
             4, bevel=0)
    bolt_sign(mb, 0, 1.6 - (1.6 - 0.45) * 3.0 / H + 0.075, 3.0, 0.36)
    return {'name': 'power_pole_steel', 'dir': DIR, 'budget': (0, 1500), 'parts': [('power_pole_steel', mb, None)],
            'empties': [('wire_a', tips[0]), ('wire_b', tips[1])],
            'view': {'human': (2.6, 0.0), 'center': (0, 0, 13.5), 'width': 40, 'elev': 15, 'markers': True}}


def transformer_box():
    mb = K.MB()
    W.plinth(mb, -1, 1, -1, 1, z=0.15, inset=0.05)
    # Betonhaeuschen 1,6 x 1,6 x 2,1
    box(mb, (0, 0, 0.15 + 1.05), (1.6, 1.6, 2.1), 'concrete', 4, bevel=0)
    W.prism(mb, [(-0.88, -0.88, 2.25), (0.88, -0.88, 2.25), (0.88, 0.88, 2.25), (-0.88, 0.88, 2.25)], (0, 0, 0.1),
            'steel', 2)
    # Stahltuer vorn mit Lueftungsschlitzen
    box(mb, (0, 0.81, 1.15), (0.9, 0.03, 1.8), 'steel', 2, bevel=0)
    for k in range(6):
        box(mb, (0, 0.83, 0.4 + 0.09 * k), (0.6, 0.02, 0.03), 'black', bevel=0)
    box(mb, (0.36, 0.84, 1.15), (0.04, 0.04, 0.14), 'black', bevel=0)
    # Seitliche Lueftungsgitter
    for s in (-1, 1):
        for k in range(5):
            box(mb, (s * 0.81, 0, 1.6 + 0.08 * k), (0.02, 0.8, 0.03), 'black', bevel=0)
        box(mb, (s * 0.81, 0, 1.75), (0.01, 0.9, 0.45), 'steel', 1, bevel=0)
    # Blitz-Warnschild (gross) auf der Tuer
    KK.box_m(mb, Matrix.Translation((0, 0.83, 1.6)), (0.5, 0.01, 0.5), 'white', 4, bevel=0)
    bolt_sign(mb, 0, 0.835, 1.6, 0.42)
    # Isolatoren-Durchfuehrungen auf dem Dach
    tip_out = insulator(mb, 0.4, 0.0, 2.35, 0.4, 0.08)
    tip_in = insulator(mb, -0.4, 0.0, 2.35, 0.4, 0.08)
    insulator(mb, 0.0, 0.0, 2.35, 0.4, 0.08)
    # Kabelschutzrohre in den Boden
    W.pipe(mb, [(-0.6, -0.81, 0.8), (-0.6, -0.95, 0.8), (-0.6, -0.95, 0.15)], 0.05, 'black', 1, sides=5)
    return {'name': 'transformer_box', 'dir': DIR, 'budget': (0, 1500), 'parts': [('transformer_box', mb, None)],
            'empties': [('power_out', tip_out), ('power_in', tip_in)], 'footprint': (-1, 1, -1, 1),
            'view': {'human': (1.6, 0.5)}}


def fuel_bunker():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2, z=0.12, inset=0.0, name='concrete', base=3)
    # U-foermige Stuetzwaende hinten, links, rechts (vorn offen)
    box(mb, (0, -1.85, 0.9), (4.0, 0.3, 1.6), 'concrete', 2, bevel=0)
    for s in (-1, 1):
        box(mb, (s * 1.85, 0.05, 0.9), (0.3, 3.5, 1.6), 'concrete', 2, bevel=0)
        W.hazard_bar(mb, (s * 1.85, 1.81, 0.9), (0.02, 0.02, 1.6), 'Z', n=8)
        box(mb, (s * 1.85, 0.05, 1.73), (0.3, 3.5, 0.06), 'concrete', 4, bevel=0)
    box(mb, (0, -1.85, 1.73), (4.0, 0.3, 0.06), 'concrete', 4, bevel=0)
    # Einwurf hinten (Feldspalte x = -1) als Schacht durch die Wand
    W.port(mb, (-1, -2, Z), '-Y', w=0.9, h=0.6, chute=0.0, hood=False)
    # Austrag vorn links: niedrige Wand mit Abzugsschacht (out_main), rechts offen fuer den Radlader
    box(mb, (-1.2, 1.85, 0.6), (1.3, 0.3, 1.0), 'concrete', 2, bevel=0)
    W.port(mb, (-1, 2, Z), '+Y', w=0.7, h=0.5, chute=0.0, hood=False)
    # Messlatte an der rechten Wand innen (Fuellstand)
    for k in range(6):
        box(mb, (1.69, -1.3, 0.25 + k * 0.25), (0.02, 0.12, 0.12), 'signal' if k % 2 else 'black', 4, bevel=0)
    W.lamp(mb, (1.85, -1.85, 1.76))
    # Kipper-Abladekante hinten (U6): Abladerost auf der Rueckwand, Prallblech, Radanschlag (ausserhalb ok)
    box(mb, (0.55, -1.85, 1.79), (2.4, 0.28, 0.06), 'steel', 2, bevel=0)
    for k in range(7):
        box(mb, (-0.5 + k * 0.35, -1.85, 1.85), (0.05, 0.28, 0.06), 'steel', 4, bevel=0)
    for y in (-1.97, -1.73):
        box(mb, (0.55, y, 1.86), (2.4, 0.05, 0.08), 'steel', 3, bevel=0)
    W.hazard_bar(mb, (0.55, -1.98, 1.62), (2.4, 0.04, 0.2), 'X', n=12)
    a, b = Vector((0.55, -1.6, 1.8)), Vector((0.55, -0.9, 0.9))
    d = b - a
    Mx = K.frame_matrix((a + b) / 2, d, (1, 0, 0))
    KK.box_m(mb, Mx, (2.3, d.length, 0.04), 'steel', 4, bevel=0)
    for sx in (-1, 1):
        KK.box_m(mb, Mx, (0.04, d.length, 0.3), 'orange', bevel=0, offset=(sx * 1.15, 0, 0.13))
    fills = []
    for i, (h, n_logs, n_l) in enumerate(((0.35, 2, 4), (0.75, 4, 6), (1.3, 6, 8))):
        p = K.MB()
        heap(p, 0.05, -0.45, 1.45, 1.2, h, 70 + i, cols=('coal', 'coal_light'), sides=12, rings=5)
        lumps(p, 0.05, -0.45, 1.3, 1.05, n_l, 80 + i, col='coal_light', size=0.11)
        rng = random.Random(90 + i)
        for k in range(n_logs):
            x = rng.uniform(-1.0, 1.0)
            y = rng.uniform(-1.0, 0.4)
            a = rng.uniform(0, math.pi)
            d = Vector((math.cos(a), math.sin(a), 0.12)) * 0.6
            zc = h * 0.55
            log(p, (x - d.x, y - d.y, zc - d.z), (x + d.x, y + d.y, zc + d.z), 0.11, sides=6)
        for k in range(len(p.v)):
            p.v[k] = p.v[k] + Vector((0, 0, 0.12))
        fills.append(('fuel_bunker_%d' % (i + 1), p, (0.05, -0.45, 0.12)))
    return {'name': 'fuel_bunker', 'dir': DIR, 'budget': (0, 2000),
            'parts': [('fuel_bunker_body', mb, None)] + fills,
            'empties': [('in', (-1, -2, Z)), ('out_main', (-1, 2, Z)), ('truck', (0.0, -2.6, 1.2))],
            'footprint': (-2, 2, -2, 2),
            'view': {'human': (2.6, 1.0)}}


def solar_panel_fake():
    mb = K.MB()
    # Stativ (drei Beine)
    top = Vector((0, 0, 0.95))
    for k in range(3):
        a = TAU * k / 3 + math.pi / 2
        W.beam(mb, (math.cos(a) * 0.45, math.sin(a) * 0.45, 0.0), top, 0.03, 0.03, 'steel', 3, x_hint=(0, 0, 1))
        box(mb, (math.cos(a) * 0.45, math.sin(a) * 0.45, 0.01), (0.06, 0.06, 0.02), 'rubber', bevel=0)
    W.cylinder(mb, top - Vector((0, 0, 0.1)), top + Vector((0, 0, 0.08)), 0.04, 6, 'steel', 2)
    # Modul 1,0 x 0,6, nach vorn geneigt
    M = Matrix.Translation(top + Vector((0, 0, 0.12))) @ Matrix.Rotation(math.radians(-35), 4, 'X')
    KK.box_m(mb, M, (1.0, 0.6, 0.04), 'steel', 4, bevel=0)
    KK.box_m(mb, M, (0.94, 0.54, 0.01), 'solar', bevel=0, offset=(0, 0, 0.022))
    for k in range(1, 6):
        KK.box_m(mb, M, (0.006, 0.54, 0.004), 'steel', 4, bevel=0, offset=(-0.47 + 0.94 * k / 6, 0, 0.028))
    for k in range(1, 3):
        KK.box_m(mb, M, (0.94, 0.006, 0.004), 'steel', 4, bevel=0, offset=(0, -0.27 + 0.54 * k / 3, 0.028))
    # Anschlussdose hinten, Kabel haengt lose bis zum Boden, Stecker liegt im Gras (nicht angeschlossen)
    KK.box_m(mb, M, (0.12, 0.08, 0.04), 'black', bevel=0, offset=(0.3, -0.1, -0.04))
    jb = M @ Vector((0.3, -0.1, -0.06))
    pts = [jb, jb + Vector((0.05, -0.05, -0.25)), Vector((jb.x + 0.12, jb.y - 0.12, 0.35)),
           Vector((jb.x + 0.2, jb.y - 0.2, 0.06)), Vector((jb.x + 0.5, jb.y - 0.3, 0.025)),
           Vector((jb.x + 0.8, jb.y - 0.25, 0.025))]
    K.add_tube(mb, pts, [0.012] * len(pts), 4, lambda k, i: C('black'))
    end = pts[-1]
    box(mb, (end.x + 0.04, end.y, 0.03), (0.08, 0.05, 0.05), 'black', bevel=0)
    for s in (-1, 1):
        box(mb, (end.x + 0.1, end.y + s * 0.012, 0.03), (0.04, 0.006, 0.006), 'steel', 5, bevel=0)
    # Schild "UNSER BEITRAG" auf einem Pflock
    W.beam(mb, (-0.75, 0.25, 0.0), (-0.75, 0.25, 0.75), 0.04, 0.04, 'wood_light', 3)
    W.sign(mb, 'UNSER BEITRAG', (-0.75, 0.29, 0.85), 0.06, bg='white', fg=('green', 1), border='green', pad=0.05)
    return {'name': 'solar_panel_fake', 'dir': DIR, 'budget': (0, 1500), 'parts': [('solar_panel_fake', mb, None)],
            'empties': [], 'view': {'human': (1.2, -0.3), 'markers': False}}


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    if 'cull' in _args:   # Debug: Rueckseiten ausblenden, um falsch orientierte Flaechen zu sehen
        import bpy
        bpy.context.scene.display.shading.show_backface_culling = True
    W.run_all([power_wood, power_diesel, power_coal, power_oil, power_gas, power_megablock,
               power_pole_wood, power_pole_steel, transformer_box, fuel_bunker, solar_panel_fake],
              DIR, 'power', cols=4, argv=_args)
    print('DONE')
