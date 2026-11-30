"""KAHLSCHLAG – Paket M: Koehlerei und Holz-Brennstoffe (CC0, eigene Arbeit).

Kohle und Oel kommen nicht aus der Erde, sondern aus Holz: Koehlerei -> Presskohle -> Holzoel (Pyrolyse).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_charcoal.py -- [noexport] [nopreview] [only=a,b]
Maschinen nach assets/models/power/ (charcoal_kiln, charcoal_mound, briquette_press, pyrolysis_plant,
gas_holder, je mit <id>_far), Gueter nach assets/models/goods/ (good_charcoal, good_briquettes,
good_wood_oil). Manifeste werden zusammengefuehrt. Einzelvorschauen docs/art/werk/<dir>/<id>.png,
Bogen docs/art/preview_werk_charcoal.png.

Raster wie Paket A: 1 Feld = 2 x 2 m, Ursprung Mitte unten, Front +Y, Oeffnungen auf 0,8 m auf der Feldgrenze,
mittig auf einem Feld. 2 Felder breit: Linie x = -1, Nebenausgang rechts auf y = +1, in_2 bei (-2, -1, 0.8).
3 x 3 Felder (pyrolysis_plant): Linie x = 0, Nebenausgang rechts auf y = 0 (mittleres Feld).
Actions: work (Schleife), idle. briquette_press work = 1,5 s (36 Frames), gas_holder work = 4 s (96 Frames).
Gluehen = eigene Objekte mit emissivem Material, per Bone-Scale animiert.
"""

import math
import os
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import werk_common as W  # noqa: E402

importlib.reload(W)
import werk_factory as F  # noqa: E402
import werk_power as P  # noqa: E402

K, KK, C, box = W.K, W.KK, W.C, W.box
Z = W.BELT_Z
TAU = 2 * math.pi
LOOP = W.LOOP
IDLE = F.IDLE


def pulse(t, n=2, amp=0.25):
    """Weiches Pulsieren (n Pulse pro Schleife), Rueckgabe Skalierungsfaktor."""
    return 1.0 + amp * math.sin(TAU * n * t) + 0.08 * math.sin(TAU * 5 * t + 0.7)


def vault(mb, x0, x1, y0, y1, z0, segs=8, name='brick_dark'):
    """Halbtonnen-Gewoelbe ueber [x0, x1], Achse entlang Y."""
    cx, r = (x0 + x1) / 2, (x1 - x0) / 2
    poly = [(cx + math.cos(math.pi * k / segs) * r, y0, z0 + math.sin(math.pi * k / segs) * r)
            for k in range(segs + 1)]
    W.prism(mb, poly, (0, y1 - y0, 0), name)
    return cx, r


def charcoal_lumps(mb, cx, cy, z, rx, ry, n, seed=1, size=0.08):
    P.lumps(mb, cx, cy, rx, ry, n, seed, z=z, col='coal', size=size)


# ------------------------------------------------------------------ M1 Koehlerofen 2x2

def charcoal_kiln():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    x0, x1, y0, y1, h = -1.55, 1.35, -1.3, 1.15, 2.2
    zt = 0.1 + h
    box(mb, ((x0 + x1) / 2, (y0 + y1) / 2, 0.1 + h / 2), (x1 - x0, y1 - y0, h), 'brick', bevel=0)
    # Eisenbaender um den Ofen und ueber das Gewoelbe
    for z in (0.55, 1.35, 2.15):
        box(mb, ((x0 + x1) / 2, (y0 + y1) / 2, z), (x1 - x0 + 0.04, y1 - y0 + 0.04, 0.08), 'coal_light', bevel=0)
    cx, r = vault(mb, x0, x1, y0, y1, zt, segs=8)
    for y in (y0 + 0.35, (y0 + y1) / 2, y1 - 0.35):
        pts = [(cx + math.cos(math.pi * k / 8) * (r + 0.03), y, zt + math.sin(math.pi * k / 8) * (r + 0.03))
               for k in range(9)]
        W.pipe(mb, pts, 0.035, 'coal_light', sides=4, cap=False)
    # Ankerplatten an den Ecken
    for x in (x0 - 0.01, x1 + 0.01):
        for y in (y0 + 0.2, y1 - 0.2):
            box(mb, (x, y, 1.35), (0.04, 0.16, 0.16), 'steel', 2, bevel=0)
    # Feuerklappen-Rahmen vorn unten + Feuerloch
    fx, fz = 0.45, 0.55
    box(mb, (fx, y1 - 0.2, fz), (0.7, 0.42, 0.5), 'black', bevel=0)
    for s in (-1, 1):
        box(mb, (fx + s * 0.4, y1 + 0.03, fz), (0.1, 0.06, 0.66), 'coal_light', bevel=0)
    box(mb, (fx, y1 + 0.03, fz + 0.33), (0.9, 0.06, 0.1), 'coal_light', bevel=0)
    # Schild vorn
    W.sign(mb, None, (0.0, y1 + 0.005, 1.65), 0.1, bg='cream', fg=('wood_dark', 2), border='wood_dark',
           lines=['KÖHLEREI –', 'TRADITION SEIT DER RODUNG'])
    # Holz-Einwurf hinten (in), Einwurfkasten an der Rueckwand
    W.port(mb, (-1, -2, Z), '-Y', 0.9, 0.7, chute=0.6)
    box(mb, (-1, -1.55, 1.5), (1.2, 0.5, 0.55), 'brick_dark', bevel=0)
    box(mb, (-1, -1.82, 1.5), (1.0, 0.04, 0.4), 'coal_light', bevel=0)
    # Holzkohle-Ausgang vorn (out_main): Abzugsrinne mit Kohle
    W.port(mb, (-1, 2, Z), '+Y', 0.9, 0.7, chute=0.0)
    a, b = Vector((-1, y1, 1.2)), Vector((-1, 1.85, Z + 0.1))
    d = b - a
    Mx = K.frame_matrix((a + b) / 2, d, (1, 0, 0))
    KK.box_m(mb, Mx, (0.8, d.length, 0.04), 'steel', 3, bevel=0, offset=(0, 0, -0.04))
    for s in (-1, 1):
        KK.box_m(mb, Mx, (0.04, d.length, 0.18), 'orange', bevel=0, offset=(s * 0.4, 0, 0.04))
    box(mb, (-1, y1 + 0.02, 1.35), (0.7, 0.06, 0.4), 'coal_light', bevel=0)
    for k in range(4):
        p = a.lerp(b, 0.2 + 0.2 * k)
        K.add_shape(mb, K.OCTA, (p.x - 0.15 + 0.1 * k, p.y, p.z + 0.05), (0.08, 0.07, 0.05), None,
                    lambda n: C('coal'), smooth=False, rot=k)
    # Asche-Schublade rechts (out_side): Schublade in der Ofenwand, Schacht zur Oeffnung
    W.port(mb, (2, 1, Z), '+X', 0.8, 0.6, chute=0.45)
    box(mb, (x1 + 0.12, 0.6, 0.45), (0.24, 0.8, 0.3), 'steel', 2, bevel=0)
    box(mb, (x1 + 0.25, 0.6, 0.45), (0.03, 0.3, 0.05), 'steel', 5, bevel=0)
    box(mb, (x1 + 0.12, 0.6, 0.61), (0.2, 0.7, 0.02), 'ash', bevel=0)
    P.lumps(mb, 1.75, 1.0, 0.12, 0.2, 3, 7, z=Z - 0.32, col='ash', size=0.06)
    # Kurzer Schornstein hinten rechts auf dem Gewoelbe
    sx, sy = 0.6, -0.75
    box(mb, (sx, sy, 3.9), (0.5, 0.5, 1.8), 'brick', bevel=0)
    box(mb, (sx, sy, 4.85), (0.6, 0.6, 0.1), 'coal_light', bevel=0)
    box(mb, (sx, sy, 4.82), (0.36, 0.36, 0.06), 'soot', bevel=0)
    # Holzstapel links, Kohlesaecke vorn rechts, Schuerhaken
    for row, (zz, ys) in enumerate(((0.21, (-0.11, 0.11)), (0.39, (0.0,)))):
        for yy in ys:
            P.log(mb, (-1.72 + yy, -1.0, zz), (-1.72 + yy, 0.9, zz), 0.1)
    for k, (x, y) in enumerate(((1.0, 1.6), (1.45, 1.55))):
        W.lathe(mb, (x, y, 0.1), [(0, 0), (0.2, 0), (0.22, 0.3), (0.16, 0.5), (0, 0.5)], 6,
                [C('cardboard', 2), C('cardboard'), C('cardboard', 4), C('coal')])
    W.beam(mb, (1.75, 1.2, 0.12), (1.85, 1.25, 1.4), 0.03, 0.03, 'coal_light')
    W.lamp(mb, (-1.4, y1 + 0.1, 2.1))
    # Feuerklappe (Scharnier links), leicht geoeffnet, Lueftungsschlitze
    hinge = Vector((fx - 0.35, y1 + 0.07, fz))
    door = K.MB()
    Mo = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(25), 4, 'Z')
    KK.box_m(door, Mo, (0.7, 0.05, 0.58), 'coal_light', bevel=0, offset=(0.35, 0, 0))
    for k in range(3):
        KK.box_m(door, Mo, (0.45, 0.06, 0.04), 'black', bevel=0, offset=(0.35, 0.005, -0.12 + k * 0.12))
    KK.box_m(door, Mo, (0.1, 0.08, 0.04), 'steel', 4, bevel=0, offset=(0.62, 0.05, 0))
    glow_c = (fx, y1 - 0.12, fz - 0.1)
    glow = P.glow_mb(glow_c, 0.55, 0.2, 0.25)

    def work(t):
        f = pulse(t)
        return {'glow': {'scale': (1.0 + 0.04 * math.sin(TAU * 3 * t), f, f)}}

    def idle(t):
        return {'glow': {'scale': (0.6, 0.35, 0.5)}}
    return [{'name': 'charcoal_kiln', 'dir': 'power', 'budget': (1500, 3500),
             'bones': [('fire_door', tuple(hinge), tuple(hinge + Vector((0, 0, 0.3))), 'root'),
                       ('glow', glow_c, (glow_c[0], glow_c[1], glow_c[2] + 0.3), 'root')],
             'parts': [('charcoal_kiln_body', mb, None, 'root'), ('fire_door', door, tuple(hinge), 'fire_door'),
                       ('fire_glow', glow, glow_c, 'glow')],
             'empties': [('in', (-1, -2, Z)), ('out_main', (-1, 2, Z)), ('out_side', (2, 1, Z)),
                         ('smoke', (sx, sy, 4.9))],
             'actions': {'work': (work, LOOP, True), 'idle': (idle, LOOP, True)},
             'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0)}},
            P.far_spec('charcoal_kiln_far', kiln_far())]


def kiln_far():
    mb = K.MB()
    box(mb, (0, 0, 0.05), (3.9, 3.9, 0.1), 'concrete', bevel=0)
    box(mb, (-0.1, -0.075, 1.2), (2.9, 2.45, 2.2), 'brick', bevel=0)
    vault(mb, -1.55, 1.35, -1.3, 1.15, 2.3, segs=4)
    box(mb, (0.6, -0.75, 3.9), (0.5, 0.5, 1.8), 'brick', bevel=0)
    box(mb, (0.45, 1.17, 0.55), (0.7, 0.04, 0.5), 'ember', bevel=0, emit=True)
    box(mb, (-1, 1.6, 0.9), (0.9, 0.8, 0.2), 'coal', bevel=0)
    return mb


# ------------------------------------------------------------------ M2 Erdmeiler 2x2

def mound_point(a, rr, R=1.55, H=1.45):
    """Punkt auf der Meiler-Kuppel: Winkel a, Radius-Anteil rr (0..1)."""
    z = H * math.sqrt(max(0.0, 1 - rr * rr))
    return Vector((math.cos(a) * rr * R, math.sin(a) * rr * R, 0.1 + z))


def charcoal_mound():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2, name='soil_dark', base=3)
    R, H = 1.55, 1.45
    prof = [(R * math.sqrt(1 - (k / 6) ** 2) if k < 6 else 0, H * k / 6) for k in range(7)]
    prof = [(R + 0.05, 0)] + prof
    cells = [C('soil_dark'), C('soil'), C('soil_dark'), C('soil'), C('soil', 4), C('soil_dark', 3), C('soil', 2)]
    W.lathe(mb, (0, 0, 0.1), prof, 14, cells)
    # Grasnarben-Flicken auf der Kuppel
    for k in range(7):
        a = TAU * k / 7 + 0.3
        p = mound_point(a, 0.55 + 0.15 * (k % 2), R, H)
        K.add_shape(mb, K.OCTA, p, (0.22, 0.18, 0.06), None, lambda n: C('grass' if k % 2 else 'soil', ),
                    smooth=False, rot=a)
    # Scheite rundum am Fuss (angelehnt)
    for k in range(12):
        a = TAU * k / 12
        d = Vector((math.cos(a), math.sin(a), 0))
        foot = d * (R + 0.28) + Vector((0, 0, 0.12))
        top = d * (R - 0.05) + Vector((0, 0, 0.75))
        P.log(mb, foot, top, 0.07, sides=5)
    # Leiter angelehnt (vorn rechts)
    a = math.radians(55)
    d = Vector((math.cos(a), math.sin(a), 0))
    s = Vector((-d.y, d.x, 0))
    foot = d * 1.9 + Vector((0, 0, 0.1))
    top = d * 0.75 + Vector((0, 0, 1.45))
    for sg in (-1, 1):
        W.beam(mb, foot + s * sg * 0.2, top + s * sg * 0.2, 0.05, 0.05, 'wood_light', 3)
    for k in range(1, 6):
        p = foot.lerp(top, k / 6)
        W.beam(mb, p - s * 0.2, p + s * 0.2, 0.035, 0.035, 'wood', 3)
    # Schaufel in der Erde
    W.beam(mb, (-1.6, 1.4, 0.1), (-1.4, 1.25, 1.2), 0.04, 0.04, 'wood_light', 4)
    box(mb, (-1.62, 1.42, 0.2), (0.22, 0.04, 0.26), 'steel', 2, bevel=0)
    # Rauchloecher (dunkle Ringe) + Gluehen als eigene Objekte
    parts = [('charcoal_mound_body', mb, None, 'root')]
    bones, empties = [], []
    holes = [(0.15, 0.4), (2.2, 0.62), (4.1, 0.5)]
    for i, (a, rr) in enumerate(holes):
        p = mound_point(a, rr, R, H) + Vector((0, 0, 0.01))
        W.cylinder(mb, p - Vector((0, 0, 0.04)), p + Vector((0, 0, 0.03)), 0.12, 6, 'soot', cap=True)
        g = K.MB()
        K.add_shape(g, K.OCTA, p + Vector((0, 0, 0.04)), (0.09, 0.09, 0.05), None,
                    lambda n: C('ember', emit=True), smooth=False)
        K.add_shape(g, K.OCTA, p + Vector((0, 0, 0.05)), (0.05, 0.05, 0.04), None,
                    lambda n: C('ember_hot', emit=True), smooth=False)
        n = 'glow_%d' % (i + 1)
        piv = tuple(p + Vector((0, 0, 0.04)))
        parts.append((n, g, piv, n))
        bones.append((n, piv, (piv[0], piv[1], piv[2] + 0.3), 'root'))
        empties.append(('smoke_%d' % (i + 1), tuple(p + Vector((0, 0, 0.08)))))

    def work(t):
        return {'glow_%d' % (i + 1): {'scale': (pulse(t + i * 0.3, 2, 0.35),) * 3} for i in range(3)}

    def idle(t):
        return {'glow_%d' % (i + 1): {'scale': (0.5, 0.5, 0.5)} for i in range(3)}
    return [{'name': 'charcoal_mound', 'dir': 'power', 'budget': (0, 3500), 'bones': bones, 'parts': parts,
             'empties': empties, 'actions': {'work': (work, LOOP, True), 'idle': (idle, LOOP, True)},
             'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0)}},
            P.far_spec('charcoal_mound_far', mound_far())]


def mound_far():
    mb = K.MB()
    W.lathe(mb, (0, 0, 0.0), [(0, 0), (1.65, 0), (1.4, 0.75), (0.8, 1.35), (0, 1.55)], 8,
            [C('soil_dark'), C('soil'), C('soil', 4), C('soil_dark', 3)])
    for k in range(6):
        a = TAU * k / 6
        box(mb, (math.cos(a) * 1.65, math.sin(a) * 1.65, 0.3), (0.15, 0.15, 0.6), 'bark', bevel=0, rot=a)
    return mb


# ------------------------------------------------------------------ M3 Brikettpresse 2x2

def briquette(mb, x, y, z, rot=0.0):
    box(mb, (x, y, z + 0.03), (0.12, 0.08, 0.06), 'coal_light', bevel=0, rot=rot)


def briquette_press():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    em = F.ports(mb, 2, 2, side=False)
    em += F.left_inlet(mb, 'chips')
    # Presse an der Linie x = -1: Matrizentisch, zwei Saeulen, Querhaupt, Hydraulikzylinder
    box(mb, (-1, 0.1, 0.55), (1.0, 0.9, 0.9), 'blech', bevel=0)
    box(mb, (-1, 0.1, 1.05), (1.1, 1.0, 0.1), 'steel', 4, bevel=0)
    box(mb, (-1, 0.1, 1.12), (0.4, 0.4, 0.04), 'coal', bevel=0)          # Matrize mit Kohle
    W.hazard_bar(mb, (-1, 0.56, 0.55), (1.0, 0.02, 0.12), 'X', n=8)
    for s in (-1, 1):
        box(mb, (-1 + s * 0.42, 0.1, 1.95), (0.14, 0.3, 1.7), 'orange', bevel=0)
    box(mb, (-1, 0.1, 2.85), (1.1, 0.4, 0.25), 'orange', 4, bevel=0)
    W.cylinder(mb, (-1, 0.1, 2.97), (-1, 0.1, 3.45), 0.2, 10, 'blech_dark')
    W.pipe(mb, [(-0.8, 0.1, 3.3), (0.2, 0.1, 3.3), (0.6, 0.6, 1.4)], 0.03, 'black', sides=4, cap=False)
    # Kohle-Trichter oben hinten ueber der Matrize, Foerderrohr vom Eingang
    W.lathe(mb, (-1, -0.55, 0), [(0, 1.2), (0.12, 1.2), (0.4, 1.8), (0.43, 1.85), (0.36, 1.85), (0.1, 1.26),
                                  (0, 1.26)], 6, [C('blech_dark'), C('blech'), C('orange'), C('orange', 4),
                                                  C('coal'), C('coal')])
    W.pipe(mb, [(-1, -0.55, 1.22), (-1, -0.1, 1.12)], 0.08, 'blech', 3, sides=6, cap=False)
    W.pipe(mb, [(-0.55, -1.75, 0.9), (-0.55, -1.75, 2.15), (-0.75, -0.75, 2.15)], 0.1, 'blech', 4, sides=6)
    box(mb, (-0.75, -1.65, 0.6), (0.5, 0.5, 0.5), 'blech', bevel=0)
    F.motor(mb, (-0.45, -1.65, 0.6), (-0.15, -1.65, 0.6), 0.14)
    # Spaene-Zufuehrung vom linken Trichter zur Matrize
    W.pipe(mb, [(-1.5, -1.0, 1.25), (-1.3, -0.3, 1.25), (-1.1, 0.1, 1.15)], 0.06, 'blech', 3, sides=6, cap=False)
    # Briketts rutschen vorn aufs Band
    a, b = Vector((-1, 0.6, 1.08)), Vector((-1, 1.0, Z + 0.05))
    d = b - a
    Mx = K.frame_matrix((a + b) / 2, d, (1, 0, 0))
    KK.box_m(mb, Mx, (0.5, d.length, 0.03), 'steel', 4, bevel=0)
    F.static_belt(mb, (-1, 1.0), (-1, 1.9))
    for k, (dx, y) in enumerate(((-0.2, 1.15), (0.05, 1.3), (0.2, 1.5), (-0.1, 1.62), (0.15, 1.78),
                                 (-0.25, 1.4))):
        briquette(mb, -1 + dx, y, Z, rot=k * 0.4)
    for k in range(2):
        p = a.lerp(b, 0.3 + 0.35 * k)
        briquette(mb, p.x, p.y, p.z, rot=0.2)
    # Hydraulikaggregat rechts: Tank, Motor, Pumpe, Bedienpult
    box(mb, (1.2, -0.6, 0.45), (1.0, 0.8, 0.7), 'blech', bevel=0)
    box(mb, (1.2, -0.6, 0.82), (1.05, 0.85, 0.04), 'blech_dark', bevel=0)
    F.motor(mb, (0.85, -0.6, 1.05), (1.45, -0.6, 1.05), 0.17)
    W.cylinder(mb, (1.55, -1.45, 0.1), (1.55, -1.45, 1.1), 0.22, 8, 'orange', cap_name='steel')
    F.control_panel(mb, 0.2, 1.55, '+Y')
    # Schild "PRESSKOHLE – FOSSIL IM ABGANG" auf Tafel mit zwei Pfosten
    for x in (0.55, 1.75):
        box(mb, (x, 0.9, 1.0), (0.07, 0.07, 1.8), 'blech_dark', bevel=0)
    W.sign(mb, None, (1.15, 0.945, 1.6), 0.1, bg='white', fg=('coal',), border='orange',
           lines=['PRESSKOHLE –', 'FOSSIL IM ABGANG'])
    # Brikett-Paletten rechts vorn
    box(mb, (1.3, 1.5, 0.16), (0.8, 0.6, 0.12), 'wood', 2, bevel=0)
    box(mb, (1.3, 1.5, 0.42), (0.7, 0.5, 0.4), 'coal_light', bevel=0)
    for z in (0.3, 0.5):
        box(mb, (1.3, 1.5, z), (0.72, 0.52, 0.03), 'steam', bevel=0)
    W.lamp(mb, (-1, 0.1, 3.47))
    pr = K.MB()
    pz = 2.72
    W.cylinder(pr, (-1, 0.1, pz), (-1, 0.1, pz - 1.05), 0.07, 8, 'steel', 5)
    box(pr, (-1, 0.1, pz - 1.15), (0.38, 0.38, 0.2), 'orange', bevel=0)
    W.hazard_bar(pr, (-1, 0.3, pz - 1.15), (0.38, 0.02, 0.08), 'X', n=4)
    piv = (-1, 0.1, pz)
    frames = 36

    def work(t):
        # 1,5 s: Kolben faehrt herunter (0,25 m), presst kurz, faehrt wieder hoch
        if t < 0.35:
            dd = W.smooth(t / 0.35)
        elif t < 0.55:
            dd = 1.0
        else:
            dd = 1.0 - W.smooth((t - 0.55) / 0.4)
        return {'press': {'loc': (0, 0.25 * dd, 0)}}
    return [{'name': 'briquette_press', 'dir': 'power', 'budget': (1500, 3500),
             'bones': [('press', piv, (-1, 0.1, pz - 0.3), 'root')],
             'parts': [('briquette_press_body', mb, None, 'root'), ('press', pr, piv, 'press')],
             'empties': em, 'actions': {'work': (work, frames, False), 'idle': (F.still, frames, True)},
             'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0), 'frame': 12}},
            P.far_spec('briquette_press_far', press_far())]


def press_far():
    mb = K.MB()
    box(mb, (0, 0, 0.05), (3.9, 3.9, 0.1), 'concrete', bevel=0)
    box(mb, (-1, 0.1, 0.6), (1.0, 0.9, 1.0), 'blech', bevel=0)
    box(mb, (-1, 0.1, 2.0), (1.0, 0.35, 1.8), 'orange', bevel=0)
    W.cylinder(mb, (-1, -0.55, 1.2), (-1, -0.55, 1.85), 0.12, 6, 'blech', r2=0.42)
    box(mb, (-1, 1.45, 0.75), (1.0, 0.9, 0.1), 'belt_rubber', bevel=0)
    box(mb, (1.2, -0.8, 0.5), (1.0, 1.2, 0.8), 'blech', bevel=0)
    box(mb, (1.15, 0.92, 1.6), (1.3, 0.05, 0.5), 'white', bevel=0)
    return mb


# ------------------------------------------------------------------ M4 Holzverfluessigung 3x3

def tank(mb, x, y, r, H, col='blech', band='orange', sides=10):
    W.lathe(mb, (x, y, 0.1), [(0, 0), (r, 0), (r, H * 0.85), (r * 0.98, H * 0.88), (r * 0.6, H * 0.97), (0, H)],
            sides, [C(col, 2), C(col), C(col, 4), C(col, 4), C(col, 5)])
    W.lathe(mb, (x, y, 0.1 + H * 0.4), [(r + 0.01, 0), (r + 0.01, 0.25)], sides, C(band))
    for k in range(int(H / 0.3)):
        box(mb, (x + r + 0.04, y, 0.4 + k * 0.3), (0.04, 0.3, 0.03), 'steel', 2, bevel=0)


def pyrolysis_plant():
    mb = K.MB()
    W.plinth(mb, -3, 3, -3, 3)
    # Ports: in hinten (0,-3), out_main vorn (0,3), out_side rechts als Rohrstutzen mit Flansch (3,0)
    W.port(mb, (0, -3, Z), '-Y', 0.9, 0.7, chute=0.3)
    W.port(mb, (0, 3, Z), '+Y', 0.9, 0.7, chute=0.3)
    # Reaktorkessel liegend (Achse Y) auf Saetteln, Heizmantel, Feuerung darunter
    rx, ry0, ry1, rz, rr = 0.0, -2.1, 0.7, 1.75, 0.95
    M = W.axis_M((rx, ry0, rz), (0, 1, 0))
    L = ry1 - ry0
    W.lathe(mb, M, [(0, -0.35), (rr * 0.6, -0.25), (rr, 0), (rr, L), (rr * 0.6, L + 0.25), (0, L + 0.35)], 12,
            [C('steel', 3), C('steel', 4), C('blech_light'), C('steel', 4), C('steel', 3)])
    for k in range(4):
        W.lathe(mb, W.axis_M((rx, ry0 + 0.3 + k * 0.7, rz), (0, 1, 0)), [(rr + 0.03, 0), (rr + 0.03, 0.12)], 12,
                C('orange'))
    for y in (ry0 + 0.4, ry1 - 0.4):
        W.prism(mb, [(-0.8, y - 0.15, 0.1), (0.8, y - 0.15, 0.1), (0.55, y - 0.15, 1.0), (-0.55, y - 0.15, 1.0)],
                (0, 0.3, 0), 'blech_dark')
    box(mb, (rx, (ry0 + ry1) / 2, 0.5), (1.0, 1.8, 0.4), 'brick', bevel=0)
    box(mb, (rx, (ry0 + ry1) / 2, 0.5), (0.7, 1.82, 0.22), 'black', bevel=0)
    # Einzugsschnecke vom Eingang
    W.pipe(mb, [(0, -2.7, 1.0), (0, -2.35, 1.4)], 0.18, 'blech', 3, sides=8)
    F.motor(mb, (0.25, -2.75, 1.0), (0.6, -2.75, 1.0), 0.13)
    # Kondensator-Kolonne hinten rechts (8,5 m) mit Boeden, Buehne, Leiter
    cx, cy, CH = 1.9, -1.7, 8.4
    W.lathe(mb, (cx, cy, 0.1), [(0, 0), (0.5, 0), (0.5, CH - 0.4), (0.3, CH - 0.1), (0, CH)], 10,
            [C('blech', 2), C('blech'), C('blech', 4), C('blech_light')])
    for z in (1.8, 3.6, 5.4, 7.2):
        W.lathe(mb, (cx, cy, z), [(0.52, 0), (0.52, 0.1)], 10, C('blech_dark'))
    W.lathe(mb, (cx, cy, 4.5), [(0.53, 0), (0.95, 0), (0.95, 0.08), (0.53, 0.08)], 10,
            [C('steel', 2), C('signal', 4), C('steel', 4)])
    for k in range(25):
        box(mb, (cx - 0.56, cy, 0.4 + k * 0.32), (0.04, 0.34, 0.03), 'steel', 2, bevel=0)
    for s in (-1, 1):
        box(mb, (cx - 0.56, cy + s * 0.17, 4.2), (0.04, 0.04, 8.0), 'steel', 2, bevel=0)
    # Daempfe Reaktor -> Kolonne
    W.pipe(mb, [(0.3, -1.6, rz + rr), (0.3, -1.6, 3.4), (cx - 0.5, cy, 3.4)], 0.14, 'steel', 4, sides=6, cap=False)
    # Zwei Tanks links (Holzoel)
    tank(mb, -2.0, -1.4, 0.75, 2.6, 'bottle_brown', 'orange')
    tank(mb, -2.0, 0.6, 0.75, 2.6, 'bottle_brown', 'orange')
    # Rohrbruecke vorn quer (z 3,2) mit drei Leitungen
    for x in (-2.6, 0.0, 2.6):
        box(mb, (x, 1.7, 1.65), (0.16, 0.16, 3.1), 'blech_dark', bevel=0)
    box(mb, (0, 1.7, 3.25), (5.4, 0.5, 0.12), 'blech_dark', bevel=0)
    for k, col in enumerate(('bottle_brown', 'gas_blue', 'steel')):
        W.pipe(mb, [(-2.6, 1.55 + k * 0.15, 3.38), (2.6, 1.55 + k * 0.15, 3.38)], 0.06, col, 3, sides=6)
    # Kolonne -> Tanks (Oel), Tanks -> Abfuellung vorn
    W.pipe(mb, [(cx - 0.45, cy, 0.6), (-1.2, cy, 0.6), (-2.0, -0.4, 0.6), (-2.0, 0.6, 0.6)], 0.07,
           'bottle_brown', 3, sides=6, cap=False)
    W.pipe(mb, [(-2.0, 1.4, 0.5), (-2.0, 2.3, 0.5), (-0.45, 2.3, 0.5), (-0.45, 2.6, 0.8)], 0.07, 'bottle_brown', 3,
           sides=6)
    # Pyrolysegas: Kolonnenkopf -> rechts runter zum Stutzen (3,0,0.8) mit Flansch
    W.pipe(mb, [(cx, cy, CH), (cx, cy, CH + 0.3), (2.6, cy, CH + 0.3), (2.6, 0, CH + 0.3), (2.6, 0, Z),
                (2.88, 0, Z)], 0.1, 'gas_blue', 3, sides=6, cap=False)
    W.lathe(mb, W.axis_M((2.86, 0, Z), (1, 0, 0)), [(0, 0), (0.24, 0), (0.24, 0.14), (0, 0.14)], 10,
            [C('orange', 2), C('orange'), C('orange', 4)])
    for k in range(6):
        a = TAU * k / 6
        box(mb, (2.995, math.cos(a) * 0.18, Z + math.sin(a) * 0.18), (0.01, 0.04, 0.04), 'steel', 5, bevel=0)
    box(mb, (2.6, 0, Z - 0.5), (0.3, 0.3, 0.6), 'blech_dark', bevel=0)
    W.hazard_bar(mb, (2.75, 0, 0.12), (0.5, 0.8, 0.02), 'X', n=4)
    # Fackelmast vorn rechts mit Abfackel-Leitung
    fx_, fy_, FH = 2.45, 2.45, 7.8
    W.cylinder(mb, (fx_, fy_, 0.1), (fx_, fy_, FH), 0.12, 6, 'blech_dark', cap=True)
    for z in (2.0, 4.0, 6.0):
        W.lathe(mb, (fx_, fy_, z), [(0.14, 0), (0.14, 0.25)], 6, C('stripe_red'))
    for k in range(3):
        a = TAU * k / 3 + 0.4
        W.beam(mb, (fx_ + math.cos(a) * 0.45, fy_ + math.sin(a) * 0.45, 0.1), (fx_, fy_, 2.5), 0.04, 0.04, 'steel', 2)
    W.pipe(mb, [(2.6, 0.2, Z + 0.3), (2.45, 2.2, Z + 0.3)], 0.05, 'gas_blue', 3, sides=4, cap=False)
    # Schild auf Tafel vorn links
    for x in (-2.6, -0.8):
        box(mb, (x, 2.75, 1.3), (0.08, 0.08, 2.4), 'blech_dark', bevel=0)
    W.sign(mb, None, (-1.7, 2.795, 2.15), 0.085, bg='white', fg=('bottle_brown',), border='orange',
           lines=['SYNTHETISCHES ROHÖL', 'AUS NACHWACHSENDEN QUELLEN'])
    F.control_panel(mb, 1.3, 2.5, '+Y')
    flare = P.flame_mb((fx_, fy_, FH), 0.25, 1.0)
    fp = (fx_, fy_, FH)
    glow_c = (rx, (ry0 + ry1) / 2, 0.5)
    glow = P.glow_mb(glow_c, 0.5, 1.6, 0.15)

    def work(t):
        f = P.flicker(t, 1.6)
        return {'flare': {'scale': (2 - f, f, 2 - f)}, 'glow': {'scale': (1, 1, pulse(t, 3, 0.2))}}

    def idle(t):
        return {'flare': {'scale': (0.3, 0.25, 0.3)}, 'glow': {'scale': (0.5, 1, 0.4)}}
    return [{'name': 'pyrolysis_plant', 'dir': 'power', 'budget': (1500, 3500),
             'bones': [('flare', fp, (fx_, fy_, FH + 0.4), 'root'),
                       ('glow', glow_c, (glow_c[0], glow_c[1], glow_c[2] + 0.3), 'root')],
             'parts': [('pyrolysis_plant_body', mb, None, 'root'), ('flare', flare, fp, 'flare'),
                       ('fire_glow', glow, glow_c, 'glow')],
             'empties': [('in', (0, -3, Z)), ('out_main', (0, 3, Z)), ('out_side', (3, 0, Z)),
                         ('fx', (fx_, fy_, FH + 1.0), 'flare')],
             'actions': {'work': (work, LOOP, True), 'idle': (idle, LOOP, True)},
             'footprint': (-3, 3, -3, 3), 'view': {'human': (3.6, 0), 'width': 13.0, 'center': (0, 0, 4.0)}},
            P.far_spec('pyrolysis_plant_far', pyro_far())]


def pyro_far():
    mb = K.MB()
    box(mb, (0, 0, 0.05), (5.9, 5.9, 0.1), 'concrete', bevel=0)
    W.cylinder(mb, (0, -2.3, 1.75), (0, 0.9, 1.75), 0.95, 6, 'blech_light')
    W.cylinder(mb, (1.9, -1.7, 0.1), (1.9, -1.7, 8.4), 0.5, 6, 'blech')
    W.cylinder(mb, (-2.0, -1.4, 0.1), (-2.0, -1.4, 2.7), 0.75, 6, 'bottle_brown')
    W.cylinder(mb, (-2.0, 0.6, 0.1), (-2.0, 0.6, 2.7), 0.75, 6, 'bottle_brown')
    W.cylinder(mb, (2.45, 2.45, 0.1), (2.45, 2.45, 7.8), 0.12, 4, 'blech_dark')
    box(mb, (2.45, 2.45, 8.2), (0.35, 0.35, 0.8), 'flame', bevel=0, emit=True)
    box(mb, (0, 1.7, 3.3), (5.4, 0.5, 0.2), 'blech_dark', bevel=0)
    return mb


# ------------------------------------------------------------------ M5 Gasbehaelter 2x2

def gas_holder():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    em = F.ports(mb, 2, 2, side=False, chute=0.3)
    # Wasserbecken (Unterbau)
    W.lathe(mb, (0, 0, 0.1), [(0, 0), (1.62, 0), (1.62, 1.0), (1.68, 1.02), (1.68, 1.1), (1.5, 1.1), (1.5, 0.95),
                              (0, 0.95)], 16,
            [C('concrete', 2), C('concrete', 3), C('concrete', 4), C('concrete', 5), C('concrete', 4),
             C('water'), C('water')])
    # Fuehrungsgeruest: 8 Saeulen, Ringe oben und mittig, Diagonalen
    n, Rg, Hg = 8, 1.82, 4.6
    pts = [(math.cos(TAU * k / n + math.pi / 8) * Rg, math.sin(TAU * k / n + math.pi / 8) * Rg) for k in range(n)]
    for x, y in pts:
        box(mb, (x, y, 0.1 + Hg / 2), (0.12, 0.12, Hg), 'blech_dark', bevel=0)
    for z in (2.4, Hg + 0.05):
        for k in range(n):
            a, b = pts[k], pts[(k + 1) % n]
            W.beam(mb, (a[0], a[1], z), (b[0], b[1], z), 0.08, 0.12, 'orange' if z > 3 else 'blech_dark', 3,
                   x_hint=(0, 0, 1))
    for k in range(0, n, 2):
        a, b = pts[k], pts[(k + 1) % n]
        W.beam(mb, (a[0], a[1], 0.15), (b[0], b[1], 2.35), 0.04, 0.04, 'steel', 2, x_hint=(0, 0, 1))
    # Zu- und Ableitung zu den Ports
    W.pipe(mb, [(-1, -1.75, Z), (-1, -1.4, Z), (-0.6, -1.2, 0.5)], 0.12, 'gas_blue', 3, sides=6, cap=False)
    W.pipe(mb, [(-0.6, 1.2, 0.5), (-1, 1.4, Z), (-1, 1.75, Z)], 0.12, 'gas_blue', 3, sides=6, cap=False)
    for y in (-1.4, 1.4):
        box(mb, (-1, y, Z + 0.25), (0.08, 0.08, 0.2), 'steel', 3, bevel=0)
        W.cylinder(mb, (-1, y, Z + 0.35), (-1, y, Z + 0.38), 0.12, 8, 'stripe_red')
    # Schild am Geruest vorn
    W.sign(mb, None, (0.0, 1.9, 3.7), 0.11, bg='white', fg=('gas_blue', ), border='orange',
           lines=['PYROLYSEGAS –', 'ÜBERGANGSWEISE'])
    for s in (-1, 1):
        W.beam(mb, (s * 0.6, 1.86, 3.3), (s * 0.69, 1.68, 4.4), 0.05, 0.05, 'blech_dark')
    # Druckanzeige an einer Saeule
    W.cylinder(mb, (1.3, 1.4, 1.4), (1.36, 1.46, 1.4), 0.12, 8, 'white')
    W.lamp(mb, (pts[2][0], pts[2][1], Hg + 0.12))
    # Glocke (hebt/senkt sich): Zylinder mit flacher Kuppel, Rollenfuehrungen, Gewichte
    bell = K.MB()
    bz0, bh, br = 0.9, 2.3, 1.48
    W.lathe(bell, (0, 0, bz0), [(0, -0.01), (br, 0), (br, bh), (br * 0.85, bh + 0.25), (br * 0.4, bh + 0.42),
                                (0, bh + 0.45)], 16,
            [C('blech', 2), C('gas_blue', 3), C('blech_light'), C('blech_light', 4), C('blech_light', 5)])
    for z in (0.6, 1.5):
        W.lathe(bell, (0, 0, bz0 + z), [(br + 0.015, 0), (br + 0.015, 0.08)], 16, C('blech_dark'))
    for k in range(n):
        a = TAU * k / n + math.pi / 8
        box(bell, (math.cos(a) * (br + 0.12), math.sin(a) * (br + 0.12), bz0 + bh - 0.1), (0.2, 0.2, 0.12),
            'steel', 2, bevel=0, rot=a)
    box(bell, (0, 0, bz0 + bh + 0.48), (0.3, 0.3, 0.1), 'orange', bevel=0)
    piv = (0, 0, bz0)
    frames = 96

    def work(t):
        return {'bell': {'loc': (0, 0.7 * (0.5 - 0.5 * math.cos(TAU * t)), 0)}}
    return [{'name': 'gas_holder', 'dir': 'power', 'budget': (1500, 3500),
             'bones': [('bell', piv, (0, 0, bz0 + 0.5), 'root')],
             'parts': [('gas_holder_body', mb, None, 'root'), ('bell', bell, piv, 'bell')],
             'empties': em, 'actions': {'work': (work, frames, False), 'idle': (F.still, LOOP, True)},
             'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0), 'frame': 48}},
            P.far_spec('gas_holder_far', holder_far())]


def holder_far():
    mb = K.MB()
    box(mb, (0, 0, 0.05), (3.9, 3.9, 0.1), 'concrete', bevel=0)
    W.cylinder(mb, (0, 0, 0.1), (0, 0, 1.2), 1.68, 8, 'concrete')
    W.cylinder(mb, (0, 0, 1.2), (0, 0, 3.4), 1.48, 8, 'blech_light', cap_name='blech_light')
    for k in range(4):
        a = TAU * k / 4 + math.pi / 4
        box(mb, (math.cos(a) * 1.75, math.sin(a) * 1.75, 2.4), (0.12, 0.12, 4.6), 'blech_dark', bevel=0)
    box(mb, (0, 1.85, 3.7), (1.9, 0.05, 0.5), 'white', bevel=0)
    return mb


# ------------------------------------------------------------------ Gueter M6 - M8

GOOD_FP = (-1.0, 1.0, -1.0, 1.0)


def gspec(name, parts):
    return {'name': name, 'dir': 'goods', 'budget': (0, 400), 'parts': parts, 'footprint': GOOD_FP}


def good_charcoal():
    """Offener Jutesack mit Holzkohle, Aufdruck GRILLFERTIG."""
    mb = K.MB()
    r, H = 0.3, 0.62
    W.lathe(mb, (0, 0, 0), [(0, 0), (r * 0.9, 0), (r, 0.08), (r * 1.04, 0.3), (r, 0.5), (r * 0.94, H)], 8,
            [C('cardboard', 2), C('cardboard', 3), C('cardboard', 3), C('cardboard', 4), C('cardboard', 3)])
    # umgeschlagener Rand (Wulst) und Innenseite
    W.lathe(mb, (0, 0, 0), [(r * 0.94, H), (r * 1.08, H - 0.02), (r * 1.08, H - 0.1), (r * 0.98, H - 0.1)], 8,
            [C('cardboard', 5), C('cardboard_dark'), C('cardboard_dark')])
    W.lathe(mb, (0, 0, 0), [(r * 0.9, H), (r * 0.9, H - 0.08), (0, H - 0.08)], 8, [C('cardboard_dark'), C('coal')])
    KK.add_text_cyl(mb, 'GRILLFERTIG', (0, 0), r * 1.045, 0.245, 0.045, C('coal'), angle_center=math.radians(60))
    W.lathe(mb, (0, 0, 0.22), [(r * 1.04, 0), (r * 1.042, 0.1)], 8, C('cream'))
    # Kohlestuecke oben
    for k in range(6):
        a = TAU * k / 6
        rr = 0.07 + 0.12 * (k % 2)
        K.add_shape(mb, K.OCTA, (math.cos(a) * rr, math.sin(a) * rr, H - 0.03 + 0.02 * (k % 2)), (0.07, 0.06, 0.04),
                    None, lambda n: C('coal_light' if n.z > 0.5 else 'coal'), smooth=False, rot=a)
    return gspec('good_charcoal', [('good_charcoal', mb)])


def good_briquettes():
    """Kleine Palette mit gestapelten Briketts in Folie."""
    mb = K.MB()
    box(mb, (0, 0, 0.11), (1.0, 0.8, 0.025), 'wood_light', 3, bevel=0)
    for x in (-0.45, 0, 0.45):
        box(mb, (x, 0, 0.05), (0.1, 0.8, 0.1), 'wood', 2, bevel=0)
    for y in (-0.35, 0.35):
        box(mb, (0, y, 0.11), (1.0, 0.1, 0.026), 'wood_light', 4, bevel=0)
    z0, L, Wd, Hs = 0.123, 0.9, 0.7, 0.6
    box(mb, (0, 0, z0 + Hs / 2), (L, Wd, Hs), 'coal_light', bevel=0)
    # Fugen der Brikett-Lagen (Front und Seite)
    for k in range(1, 6):
        z = z0 + Hs * k / 6
        box(mb, (0, 0, z), (L + 0.004, Wd + 0.004, 0.012), 'coal', bevel=0)
    for k in range(1, 6):
        x = -L / 2 + L * k / 6
        box(mb, (x, 0, z0 + Hs / 2), (0.012, Wd + 0.004, Hs), 'coal', bevel=0)
    # Folie: Banderolen + Deckblatt (hell, leicht abstehend)
    for z in (0.2, 0.42, 0.62):
        box(mb, (0, 0, z0 + z), (L + 0.03, Wd + 0.03, 0.08), 'steam', 3, bevel=0)
    box(mb, (0, 0, z0 + Hs + 0.01), (L + 0.03, Wd + 0.03, 0.02), 'ice', bevel=0)
    K.add_shape(mb, K.OCTA, (0.3, 0.2, z0 + Hs + 0.03), (0.12, 0.09, 0.02), None, lambda n: C('ice'),
                smooth=False)
    return gspec('good_briquettes', [('good_briquettes', mb)])


def good_wood_oil():
    """Zwei Faesser (0,76 m) auf Palette, Aufdruck HOLZOEL."""
    mb = K.MB()
    box(mb, (0, 0, 0.11), (1.2, 0.8, 0.025), 'wood_light', 3, bevel=0)
    for x in (-0.55, 0, 0.55):
        box(mb, (x, 0, 0.05), (0.1, 0.8, 0.1), 'wood', 2, bevel=0)
    for y in (-0.35, 0.35):
        box(mb, (0, y, 0.11), (1.2, 0.1, 0.026), 'wood_light', 4, bevel=0)
    for x in (-0.29, 0.29):
        z0, H, r = 0.123, 0.76, 0.28
        W.lathe(mb, (x, 0, z0), [(0, 0), (r, 0), (r, 0.3), (r, 0.48), (r, H), (0, H)], 8,
                [C('bottle_brown'), C('bottle_brown'), C('cream'), C('bottle_brown'), C('bottle_brown', 4)],
                phase=math.pi / 8)
        if x < 0:   # Aufdruck auf dem linken Fass (Budget 400)
            KK.add_text_cyl(mb, 'HOLZÖL', (x, 0), r + 0.002, z0 + 0.35, 0.085, C('bottle_brown'),
                            angle_center=math.radians(60))
        for zz in (0.18, H - 0.18):
            W.lathe(mb, (x, 0, z0 + zz), [(r + 0.012, 0), (r + 0.012, 0.025)], 8, C('wood_dark'), phase=math.pi / 8)
        box(mb, (x + 0.14, 0.05, z0 + H + 0.008), (0.05, 0.05, 0.016), 'steel', 3, bevel=0)
    return gspec('good_wood_oil', [('good_wood_oil', mb)])


def goods():
    return [good_charcoal(), good_briquettes(), good_wood_oil()]


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    W.run_all([charcoal_kiln, charcoal_mound, briquette_press, pyrolysis_plant, gas_holder, goods],
              'power', 'charcoal', cols=4, argv=_args)
    print('DONE')
