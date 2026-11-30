"""KAHLSCHLAG – Paket G: Werks-Ergaenzungen fuer den Fabrik-Planer (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_factory_g.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/factory/<id>.glb (+ <id>_far.glb), ergaenzt factory/manifest.json, Einzelvorschauen
docs/art/werk/factory/<id>.png und den Bogen docs/art/preview_werk_factory_g.png.

Konventionen wie werk_factory.py (2-m-Raster, Oeffnungen auf 0,8 m, Eingang hinten -Y, Hauptausgang vorn +Y,
Nebenausgang rechts +X, Actions work (48 Frames = 2 s) und idle).

G1 merger            1x1  Zusammenfuehrung: in, in_left, in_side -> out_main; Leitwalze "roller".
G2 splitter_overflow 1x1  Ueberlaufweiche: Klappe "flap" (geradeaus, bei Ueberlauf nach rechts), Schild UEBERLAUF.
G3 glue_kitchen      2x2  Leimkueche: Kessel mit Ruehrwerk "stirrer", Empty "steam".
G4 nursery           2x2  Ausgleichsbaumschule: Folientunnel, Presse "press", Sack SPAENE.
G5 bourse            3x3  Waldboerse: Luefter "fan_1..3", Laufband "ticker" (eigene LED-Textur, UV entlang X,
                          1x pro Meter), Leuchten "lamp_up"/"lamp_down", Empties heat_1..3.
G6 status_beacon     0,25 m Rundumleuchte: Kuppel "dome" (eigenes Material "beacon_dome"), Reflektor "reflector".
G7 belt_ramp         1x2  Bandrampe 0,8 -> 1,8 m, belt_surface + roller_1..8.
G8 belt_lift         1x1  Paternoster 6,2 m, Schalen bucket_1..6 laufen nahtlos um.
"""

import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import werk_factory as F  # noqa: E402

importlib.reload(F)
W = F.W
K, KK, C, box = W.K, W.KK, W.C, W.box
Z = W.BELT_Z
DIR = 'factory'
TAU = 2 * math.pi
ROT = {'+Y': 0.0, '-Y': math.pi, '+X': -math.pi / 2, '-X': math.pi / 2}


def mini_port(mb, center, facing, w=0.9, h=0.5, t=0.07, hazard=True):
    """Schlanke Oeffnungsmarkierung fuer Kleinteile: orange Seitenpfosten + Warnstreifen-Sturz,
    Vorderkante buendig auf `center` (Feldgrenze)."""
    M = Matrix.Translation(Vector(center)) @ Matrix.Rotation(ROT[facing], 4, 'Z')
    for s in (-1, 1):
        KK.box_m(mb, M, (t, 0.1, h + t), 'orange', bevel=0, offset=(s * (w / 2 + t / 2), -0.05, t / 2))
    if hazard:
        n = 3
        for k in range(n):
            KK.box_m(mb, M, ((w + 2 * t) / n, 0.1, t), 'signal' if k % 2 == 0 else 'black', 4 if k % 2 == 0 else 3,
                     bevel=0, offset=(-(w + 2 * t) / 2 + (w + 2 * t) / n * (k + 0.5), -0.05, h / 2 + t / 2))
    else:
        KK.box_m(mb, M, (w + 2 * t, 0.1, t), 'orange', 4, bevel=0, offset=(0, -0.05, h / 2 + t / 2))


def beam(mb, a, b, w, d, name, base=3, x_hint=(1, 0, 0)):
    """Profil von a nach b (Breite w entlang x_hint, Tiefe d). Eigene Kopie (unabhaengig von W.beam)."""
    a, b = Vector(a), Vector(b)
    ax = (b - a).normalized()
    if abs(ax.dot(Vector(x_hint).normalized())) > 0.99:
        x_hint = (0, 0, 1) if abs(ax.z) < 0.9 else (0, 1, 0)
    KK.box_m(mb, K.frame_matrix((a + b) / 2, b - a, x_hint), (w, (b - a).length, d), name, base, bevel=0)


def flat_quad(mb, pts, cell, normal):
    """Einzelne flache Flaeche (Schildsymbol), Normale = normal."""
    pts = [Vector(p) for p in pts]
    c = sum(pts, Vector()) / len(pts)
    mb.face([mb.vert(p) for p in pts], cell, False, inside=c - Vector(normal) * 0.01)


# ------------------------------------------------------------------ G1 merger

def merger():
    mb = K.MB()
    poly = [(-0.9, -0.9), (0.9, -0.9), (0.9, 0.55), (0.55, 0.9), (-0.55, 0.9), (-0.9, 0.55)]
    # Sockel bis Bandhoehe (Trichter-Grundriss: hinten breit, vorn schmal)
    W.prism(mb, [(x, y, 0.3) for x, y in poly], (0, 0, Z - 0.3), 'blech', 3)
    zt = 1.1
    hw = zt - Z
    wz = Z + hw / 2
    # Rueckwand und Seitenwaende mit Oeffnungen (je zwei Wangen)
    for s in (-1, 1):
        box(mb, (s * 0.71, -0.875, wz), (0.38, 0.05, hw), 'blech_light', bevel=0)
        box(mb, (s * 0.875, -0.71, wz), (0.05, 0.38, hw), 'blech_light', bevel=0)
        beam(mb, (s * 0.875, 0.5, wz), (s * 0.53, 0.875, wz), hw, 0.05, 'blech_light', x_hint=(0, 0, 1))
    mini_port(mb, (0, -1.0, Z), '-Y')
    mini_port(mb, (-1.0, 0, Z), '-X')
    mini_port(mb, (1.0, 0, Z), '+X')
    mini_port(mb, (0, 1.0, Z), '+Y', w=0.9)
    # Antrieb der Leitwalze aussen an der rechten Schraege
    box(mb, (0.8, 0.72, 0.95), (0.16, 0.2, 0.22), 'orange', bevel=0)
    for x, y in ((-0.72, -0.72), (0.72, -0.72), (-0.42, 0.72), (0.42, 0.72)):
        box(mb, (x, y, 0.15), (0.08, 0.08, 0.3), 'steel', 2, bevel=0)
    rl = K.MB()
    rp = (0, 0.62, Z + 0.07)
    W.cylinder(rl, (-0.78, 0.62, Z + 0.07), (0.78, 0.62, Z + 0.07), 0.07, 8, 'roller', cap_name='orange')
    return {'name': 'merger', 'dir': DIR, 'budget': (0, 450),
            'bones': [('roller', rp, (0.3, 0.62, Z + 0.07), 'root')],
            'parts': [('merger_body', mb, None, 'root'), ('roller', rl, rp, 'roller')],
            'empties': [('in', (0, -1, Z)), ('in_left', (-1, 0, Z)), ('in_side', (1, 0, Z)), ('out_main', (0, 1, Z))],
            'actions': {'work': (F.spin('roller', -4), W.LOOP, True), 'idle': F.IDLE},
            'footprint': (-1, 1, -1, 1), 'view': {'human': (1.6, 0)}}


# ------------------------------------------------------------------ G2 splitter_overflow

def splitter_overflow():
    mb = K.MB()
    for s in (-1, 1):
        box(mb, (s * 0.56, -0.775, Z - 0.07), (0.08, 0.45, 0.2), 'blech', bevel=0)
        box(mb, (s * 0.56, -0.8, (Z - 0.17) / 2), (0.07, 0.07, Z - 0.17), 'steel', 2, bevel=0)
    box(mb, (0, 0, Z - 0.12), (1.1, 1.1, 0.2), 'blech', bevel=0)
    box(mb, (0, 0, Z - 0.015), (1.0, 1.0, 0.03), 'steel', 4, bevel=0)
    for x in (-0.5, 0.5):
        box(mb, (x, 0.5, (Z - 0.22) / 2), (0.08, 0.08, Z - 0.22), 'steel', 2, bevel=0)
    for d in ((0, 1), (-1, 0), (1, 0)):
        dv = Vector((d[0], d[1], 0))
        sv = Vector((-d[1], d[0], 0))
        c = dv * 0.775
        L = 0.45
        box(mb, (c.x, c.y, Z - 0.03), (abs(d[0]) * L + abs(d[1]) * 1.0, abs(d[1]) * L + abs(d[0]) * 1.0, 0.04),
            'steel', 3, bevel=0)
        if d == (0, 1):
            for s in (-1, 1):
                q = c + sv * s * 0.54
                box(mb, (q.x, q.y, Z + 0.02), (0.06, L, 0.14), 'blech', bevel=0)
    box(mb, (0, 0, Z - 0.32), (0.3, 0.3, 0.2), 'orange', bevel=0)
    # Schild UEBERLAUF mit Pfeil geradeaus und Wellenlinie zur Seite (auf Pfosten hinten links)
    box(mb, (-0.85, -0.85, (Z + 0.55) / 2), (0.05, 0.05, Z + 0.55), 'steel', 2, bevel=0)
    sx, sy, sz = -0.5, -0.86, 1.18
    box(mb, (sx, sy, sz), (0.68, 0.03, 0.36), 'white', 4, bevel=0)
    fy = sy + 0.016
    nrm = (0, 1, 0)
    cell = C('navy', 3)
    # Pfeil geradeaus (nach oben auf dem Schild)
    ax = sx - 0.12
    flat_quad(mb, [(ax + 0.015, fy, sz - 0.02), (ax - 0.015, fy, sz - 0.02), (ax - 0.015, fy, sz + 0.09),
                   (ax + 0.015, fy, sz + 0.09)], cell, nrm)
    flat_quad(mb, [(ax + 0.05, fy, sz + 0.09), (ax - 0.05, fy, sz + 0.09), (ax, fy, sz + 0.15)], cell, nrm)
    # Wellenlinie zur Seite (nach rechts, Ueberlauf)
    pts = [(ax + 0.02, sz + 0.02), (ax + 0.07, sz + 0.06), (ax + 0.12, sz + 0.0), (ax + 0.17, sz + 0.06),
           (ax + 0.22, sz + 0.0), (ax + 0.27, sz + 0.04)]
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        d = Vector((x1 - x0, 0, z1 - z0)).normalized()
        n = Vector((-d.z, 0, d.x)) * 0.013
        flat_quad(mb, [(x0 - n.x, fy, z0 - n.z), (x1 - n.x, fy, z1 - n.z), (x1 + n.x, fy, z1 + n.z),
                       (x0 + n.x, fy, z0 + n.z)], C('signal', 2), nrm)
    flat_quad(mb, [(ax + 0.27, fy, sz + 0.08), (ax + 0.27, fy, sz + 0.0), (ax + 0.32, fy, sz + 0.04)],
              C('signal', 2), nrm)
    W.text(mb, 'UEBERLAUF', (sx, fy + 0.001, sz - 0.13), 0.07, cell, facing='+Y')
    fl = K.MB()
    W.cylinder(fl, (0, 0, Z), (0, 0, Z + 0.32), 0.05, 6, 'steel', 4)
    KK.box_m(fl, Matrix.Translation((0, 0, Z + 0.16)), (0.05, 0.62, 0.28), 'orange', bevel=0, offset=(0, 0.3, 0))
    strip = [((-0.5, -1.0, Z), (0.5, -1.0, Z), 0.0), ((-0.5, -0.55, Z), (0.5, -0.55, Z), 0.45)]

    def work(t):
        # Normalbetrieb geradeaus; bei Ueberlauf (zweite Haelfte) kurz nach rechts, dann zurueck
        if t < 0.5:
            a = 0.0
        elif t < 0.6:
            a = -0.7 * W.smooth((t - 0.5) / 0.1)
        elif t < 0.85:
            a = -0.7
        else:
            a = -0.7 * (1 - W.smooth((t - 0.85) / 0.1))
        return {'flap': {'rot': (0, a, 0)}}
    return {'name': 'splitter_overflow', 'dir': DIR, 'budget': (0, 450),
            'bones': [('flap', (0, 0, Z), (0, 0, Z + 0.3), 'root')],
            'parts': [('splitter_overflow_frame', mb, None, 'root'), ('flap', fl, (0, 0, Z), 'flap'),
                      ('belt_surface', lambda: W.build_belt_surface('belt_surface', strip), None, 'root')],
            'empties': [('in', (0, -1, Z)), ('out_main', (0, 1, Z)), ('out_left', (-1, 0, Z)),
                        ('out_side', (1, 0, Z))],
            'actions': {'work': (work, W.LOOP, False), 'idle': F.IDLE}, 'footprint': (-1, 1, -1, 1),
            'view': {'human': (1.6, 0)}}


# ------------------------------------------------------------------ G3 glue_kitchen

def bucket(mb, x, y, z, r=0.15, h=0.3, glue=True):
    W.lathe(mb, (x, y, z), [(0, 0), (r * 0.85, 0), (r, h), (r * 1.04, h), (r * 1.04, h + 0.02), (0, h + 0.02)], 8,
            [C('white', 3), C('white', 4), C('white', 5), C('white', 5), C('ochre', 3) if glue else C('white', 5)])
    beam(mb, (x - r, y, z + h + 0.02), (x, y, z + h + 0.12), 0.015, 0.015, 'steel', 2)
    beam(mb, (x, y, z + h + 0.12), (x + r, y, z + h + 0.02), 0.015, 0.015, 'steel', 2)


def glue_kitchen():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    em = F.ports(mb, 2, 2, side=False)
    F.posts_roof(mb, -1.95, 1.95, -1.95, 1.95, 3.6, 3.3, roof='blech')
    W.sign(mb, None, (0.15, 1.97, 2.86), 0.13, '+Y', bg='white', fg=('ochre', 1), border='orange',
           lines=['LEIMKUECHE –', '100 % NATUERLICHE BINDUNG'])
    # Rueckwand halbhoch mit Eingang
    W.panel_box(mb, (0.45, -1.9, 1.0), (2.9, 0.1, 1.8), axis_faces=('+Y', '-Y'))
    box(mb, (-1.0, -1.9, 1.5), (1.1, 0.1, 0.8), 'blech', bevel=0)
    kx, ky = -0.6, -0.3
    # Feuerung (Ziegel) mit Glutloch, darauf der offene Kessel
    box(mb, (kx, ky, 0.35), (1.6, 1.6, 0.5), 'brick', bevel=0)
    box(mb, (kx, ky, 0.62), (1.7, 1.7, 0.06), 'concrete', 3, bevel=0)
    box(mb, (kx + 0.4, ky + 0.81, 0.32), (0.4, 0.02, 0.26), 'black', bevel=0)
    box(mb, (kx + 0.4, ky + 0.822, 0.28), (0.3, 0.01, 0.12), 'ember', bevel=0, emit=True)
    W.lathe(mb, (kx, ky, 0.65), [(0, 0), (0.6, 0), (0.75, 0.2), (0.75, 0.95), (0.81, 0.98), (0.81, 1.05),
                                  (0.7, 1.05), (0.7, 0.3), (0, 0.3)], 12,
            [C('copper'), C('copper'), C('copper_light'), C('copper_light'), C('copper_light'), C('copper'),
             C('copper'), C('copper')])
    W.lathe(mb, (kx, ky, 0.65), [(0.7, 0.8), (0, 0.8)], 12, C('ochre', 2))       # Leimspiegel
    for z in (0.95, 1.35):
        W.lathe(mb, (kx, ky, z), [(0.755, 0), (0.755, 0.06)], 12, C('steel', 2))
    # Ruehrwerk: Saeule mit Ausleger und Getriebemotor ueber der Kesselmitte
    px, py = kx + 1.05, ky - 0.75
    box(mb, (px, py, 1.3), (0.18, 0.18, 2.4), 'blech_dark', bevel=0)
    beam(mb, (px, py, 2.45), (kx, ky, 2.45), 0.18, 0.16, 'orange', x_hint=(0, 0, 1))
    box(mb, (kx, ky, 2.35), (0.3, 0.3, 0.3), 'blech', bevel=0)
    F.motor(mb, (kx, ky, 2.62), (kx, ky, 2.95), 0.12)
    W.lamp(mb, (px, py, 2.54))
    # Rindenschuette: steigendes Band vom Eingang bis zum Kesselrand, Rinde darauf
    a, b = Vector((-1.0, -1.85, Z)), Vector((-0.9, -1.0, 1.75))
    d = b - a
    Mx = K.frame_matrix((a + b) / 2, d, (1, 0, 0))
    KK.box_m(mb, Mx, (0.7, d.length, 0.05), 'belt_rubber', bevel=0)
    for s in (-1, 1):
        KK.box_m(mb, Mx, (0.05, d.length, 0.22), 'orange', bevel=0, offset=(s * 0.38, 0, 0.05))
    for k in range(3):
        p = a.lerp(b, 0.25 + k * 0.25)
        K.add_shape(mb, K.OCTA, (p.x, p.y, p.z + 0.06), (0.14, 0.09, 0.05), None, lambda n: C('bark_light'),
                    smooth=False, rot=k)
    for y in (-1.4, -1.05):
        box(mb, (-1.0, y, (Z + 0.6) / 2 + 0.05 + (y + 1.4) * 0.6), (0.06, 0.06, 0.9 + (y + 1.4) * 1.2), 'steel', 2,
            bevel=0)
    # Abfuellung vorn: Ablassrohr mit Hahn, Rollenbahn, Eimer
    F.static_belt(mb, (-1.0, 0.75), (-1.0, 1.95))
    W.pipe(mb, [(kx - 0.2, ky + 0.7, 0.75), (-1.0, 0.6, 0.75), (-1.0, 0.95, 1.45), (-1.0, 0.95, 1.3)], 0.06,
           'copper', sides=6)
    W.cylinder(mb, (-1.1, 0.95, 1.42), (-0.9, 0.95, 1.42), 0.07, 6, 'red')
    bucket(mb, -1.0, 0.95, Z, glue=True)
    bucket(mb, -1.0, 1.55, Z, glue=True)
    # Rechts: Eimerstapel, Rindenhaufen, Bedienpult, Leimfaesser
    for i in range(3):
        bucket(mb, 1.3, 1.35, 0.1 + i * 0.27, glue=False)
    for i, (x, y) in enumerate(((0.9, -1.2), (1.3, -1.0), (1.05, -0.8), (1.45, -1.45), (1.15, -1.5))):
        K.add_shape(mb, K.OCTA, (x, y, 0.2), (0.25, 0.18, 0.12), None, lambda n: C('bark'), smooth=False, rot=i)
    for x in (0.55, 1.05):
        W.cylinder(mb, (x, 0.5, 0.1), (x, 0.5, 0.95), 0.25, 8, 'ochre', 2, cap_name='steel')
    F.control_panel(mb, 0.2, 1.55, '+Y')
    st = K.MB()
    sp = (kx, ky, 1.5)
    W.cylinder(st, (kx, ky, 0.95), (kx, ky, 2.2), 0.045, 6, 'steel', 4)
    for k in range(4):
        a_ = TAU * k / 4
        dv = Vector((math.cos(a_), math.sin(a_), 0))
        Mx = K.frame_matrix(Vector((kx, ky, 1.05 + 0.08 * (k % 2))) + dv * 0.32, dv, (0, 0, 1))
        KK.box_m(st, Mx, (0.16, 0.55, 0.04), 'steel', 4, bevel=0)
    return {'name': 'glue_kitchen', 'dir': DIR, 'budget': (1500, 3000),
            'bones': [('stirrer', sp, (kx, ky, 1.8), 'root')],
            'parts': [('glue_kitchen_body', mb, None, 'root'), ('stirrer', st, sp, 'stirrer')],
            'empties': em + [('steam', (kx, ky, 1.85))],
            'actions': {'work': (F.spin('stirrer', 1), W.LOOP, True), 'idle': F.IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0)}}


# ------------------------------------------------------------------ G4 nursery

def nursery():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    em = F.ports(mb, 2, 2, side=False)
    R, y0, y1, cz = 1.85, -1.9, 0.5, 0.1
    n = 8
    a0, a1 = math.radians(22), math.radians(158)
    angs = [a0 + (a1 - a0) * i / n for i in range(n + 1)]

    def P(a, y, r=R):
        return Vector((r * math.cos(a), y, cz + r * math.sin(a)))
    # Folie aussen (hell) und innen (etwas dunkler), Seiten hochgerollt
    for i in range(n):
        q = [P(angs[i], y0), P(angs[i + 1], y0), P(angs[i + 1], y1), P(angs[i], y1)]
        mb.face([mb.vert(p) for p in q], C('ice'), False, inside=(0, (y0 + y1) / 2, cz))
        qi = [P(angs[i], y0, R - 0.01), P(angs[i + 1], y0, R - 0.01), P(angs[i + 1], y1, R - 0.01),
              P(angs[i], y1, R - 0.01)]
        mb.face([mb.vert(p) for p in qi], C('steam'), False, inside=(0, (y0 + y1) / 2, cz + 3 * R))
    for a in (a0, a1):
        p0, p1 = P(a, y0, R + 0.03), P(a, y1, R + 0.03)
        W.cylinder(mb, p0, p1, 0.06, 6, 'white', 4)
    # Rueckgiebel (Folie) und Buegel aus Stahlrohr
    gc = Vector((0, y0, cz))
    ring = [P(a, y0) for a in [math.pi * i / n for i in range(n + 1)]]
    for i in range(n):
        mb.face([mb.vert(gc), mb.vert(ring[i]), mb.vert(ring[i + 1])], C('ice'), False, inside=(0, y0 + 1, cz + 0.5))
    for y in (y0 + 0.02, -0.7, 0.48):
        pts = [P(math.pi * i / n, y, R + 0.02) for i in range(n + 1)]
        K.add_tube(mb, pts, [0.03] * len(pts), 4, lambda k, i: C('steel', 3))
    # Schild AUSGLEICHSPFLANZUNG am vorderen Buegel
    W.sign(mb, 'AUSGLEICHSPFLANZUNG', (0.3, 0.55, 1.3), 0.12, '+Y', bg='white', fg=('green', 1), border='green')
    for x in (-0.85, 1.45):
        box(mb, (x, 0.53, 0.72), (0.05, 0.05, 1.25), 'steel', 2, bevel=0)
    # Innen: Band entlang x = -1, zwei Tische mit Reihen identischer Mini-Setzlinge
    F.static_belt(mb, (-1.0, -1.9), (-1.0, 0.75))
    for tx in (0.15, 1.05):
        box(mb, (tx, -0.7, 0.72), (0.7, 2.2, 0.05), 'wood_light', 3, bevel=0)
        for ty in (-1.65, 0.25):
            box(mb, (tx, ty, 0.4), (0.6, 0.06, 0.6), 'steel', 2, bevel=0)
        box(mb, (tx, -0.7, 0.77), (0.6, 2.1, 0.05), 'soil_dark', bevel=0)
        for i in range(3):
            for j in range(7):
                K.add_shape(mb, K.OCTA, (tx - 0.2 + i * 0.2, -1.6 + j * 0.3, 0.88), (0.06, 0.06, 0.08), None,
                            lambda nn: C('plastic_green'), smooth=False)
    # Presse vorn ueber dem Band: Portal, Spaenetrichter, Band zum Ausgang
    F.static_belt(mb, (-1.0, 0.75), (-1.0, 1.95))
    for x in (-1.55, -0.45):
        box(mb, (x, 1.2, 1.05), (0.1, 0.14, 1.9), 'orange', bevel=0)
    box(mb, (-1.0, 1.2, 2.05), (1.25, 0.24, 0.16), 'orange', 4, bevel=0)
    box(mb, (-1.0, 1.2, 2.25), (0.35, 0.35, 0.24), 'blech_dark', bevel=0)
    W.lathe(mb, (-1.0, 1.2, 2.37), [(0.08, 0), (0.3, 0.35), (0.3, 0.42), (0.28, 0.42), (0, 0.38)], 8,
            [C('blech'), C('blech', 4), C('blech', 4), C('chips')])
    W.hazard_bar(mb, (-1.0, 1.33, 2.05), (1.25, 0.02, 0.1), 'X', n=8)
    # Setzling-Tray auf dem Band (vor der Presse, schon "gepresst")
    box(mb, (-1.0, 1.75, Z + 0.03), (0.5, 0.35, 0.06), 'pot_black', bevel=0)
    for i in range(4):
        for j in range(2):
            K.add_shape(mb, K.OCTA, (-1.15 + i * 0.1, 1.68 + j * 0.14, Z + 0.12), (0.035, 0.035, 0.05), None,
                        lambda nn: C('plastic_green'), smooth=False)
    # Sack SPAENE neben der Presse mit Schlauch zum Trichter, verschuettete Spaene
    sx, sy = -0.05, 1.25
    W.lathe(mb, (sx, sy, 0.1), [(0, 0), (0.28, 0), (0.3, 0.2), (0.28, 0.6), (0.16, 0.72), (0.08, 0.76), (0, 0.76)],
            8, [C('sack'), C('sack'), C('sack'), C('sack'), C('sack'), C('sack')])
    KK.add_text_cyl(mb, 'SPAENE', (sx, sy), 0.296, 0.33, 0.09, C('bark'), angle_center=math.radians(70))
    W.pipe(mb, [(sx, sy, 0.8), (sx, sy, 1.2), (-0.6, 1.2, 2.6), (-0.75, 1.2, 2.7)], 0.04, 'black', sides=4)
    K.add_shape(mb, K.ico(1), (0.35, 1.55, 0.12), (0.3, 0.22, 0.06), None, lambda nn: C('chips'), smooth=False)
    F.control_panel(mb, 1.4, 1.5, '+Y')
    pr = K.MB()
    pz = 1.95
    W.cylinder(pr, (-1.0, 1.2, pz), (-1.0, 1.2, pz - 0.55), 0.07, 6, 'steel', 5)
    box(pr, (-1.0, 1.2, pz - 0.62), (0.55, 0.4, 0.14), 'orange', bevel=0)
    box(pr, (-1.0, 1.2, pz - 0.7), (0.5, 0.36, 0.03), 'steel', 2, bevel=0)
    piv = (-1.0, 1.2, pz)

    def work(t):
        ph = (t * 2) % 1.0
        d = 0.85 * (math.sin(math.pi * ph) ** 2)
        return {'press': {'loc': (0, d, 0)}}
    return {'name': 'nursery', 'dir': DIR, 'budget': (1500, 3000),
            'bones': [('press', piv, (-1.0, 1.2, pz - 0.3), 'root')],
            'parts': [('nursery_body', mb, None, 'root'), ('press', pr, piv, 'press')],
            'empties': em, 'actions': {'work': (work, W.LOOP, True), 'idle': F.IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0), 'frame': 13}}


# ------------------------------------------------------------------ G5 bourse

def ticker_material():
    m = bpy.data.materials.get('ticker_led')
    if m is not None:
        return m
    wpx, hpx = 32, 8
    img = bpy.data.images.new('ticker_led', wpx, hpx, alpha=False)
    import random
    rng = random.Random(7)
    cols = [(1.0, 0.62, 0.1), (0.35, 0.95, 0.35), (1.0, 0.25, 0.2)]
    grid = [[(0.05, 0.05, 0.06)] * wpx for _ in range(hpx)]
    x = 0
    while x + 4 <= wpx:
        col = cols[(x // 10) % 3]
        for gx in range(4):
            for gy in range(1, 7):
                if rng.random() < 0.55:
                    grid[gy][x + gx] = col
        x += 5
    px = []
    for gy in range(hpx):
        for gx in range(wpx):
            px += [*grid[gy][gx], 1.0]
    img.pixels[:] = px
    img.pack()
    return K.make_material('ticker_led', img, emissive=True)


def build_ticker(name, x0, x1, y, z0, z1):
    """Laufband (Front +Y): eine Flaeche, UV u = x in Metern (Textur 1x pro Meter), v 0..1 ueber die Hoehe."""
    verts = [(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)]
    me = bpy.data.meshes.new(name)
    # Reihenfolge so, dass die Normale nach +Y zeigt
    me.from_pydata(verts, [], [(0, 1, 2, 3)])
    me.update()
    if me.polygons[0].normal.y < 0:
        me.polygons[0].flip()
    uv = me.uv_layers.new(name='UVMap')
    for li in me.polygons[0].loop_indices:
        v = me.vertices[me.loops[li].vertex_index].co
        uv.data[li].uv = (v.x - x0, (v.z - z0) / (z1 - z0))
    me.materials.append(ticker_material())
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def bourse():
    mb = K.MB()
    W.plinth(mb, -3, 3, -3, 3)
    em = F.ports(mb, 3, 3, side=False)
    zb, H = 0.25, 2.7
    zt = zb + H
    # Container-Block (zwei Container nebeneinander) auf Schwellen
    for y in (-2.3, 2.3):
        box(mb, (0, y, 0.175), (4.9, 0.3, 0.15), 'concrete', 3, bevel=0)
    box(mb, (0, 0, zb + H / 2), (4.9, 5.8, H), 'white', 3, bevel=0)
    box(mb, (0, 0, zb + 0.35), (4.92, 5.82, 0.12), 'container_blue', bevel=0)
    box(mb, (0, 0, zt - 0.06), (4.94, 5.84, 0.12), 'steel', 3, bevel=0)
    box(mb, (0, 0, zb + H / 2), (0.04, 5.84, H), 'steel', 2, bevel=0)      # Fuge zwischen den Containern
    for sx in (-1, 1):
        for k in range(13):
            y = -2.7 + k * 0.45
            box(mb, (sx * 2.47, y, zb + H / 2), (0.04, 0.12, H - 0.3), 'white', 2, bevel=0)
    for x in (-2.42, 2.42):
        for y in (-2.87, 2.87):
            for z in (zb + 0.08, zt - 0.08):
                box(mb, (x, y, z), (0.18, 0.18, 0.16), 'steel', 1, bevel=0)
    # Rueckseite: Containertueren mit Verschlussstangen
    for x in (-1.8, -1.2, 1.2, 1.8):
        box(mb, (x, -2.92, zb + H / 2), (0.04, 0.04, H - 0.3), 'steel', 2, bevel=0)
    # Front: Rahmen fuer das Laufband, Wartungstuer
    box(mb, (0, 2.92, 2.45), (4.6, 0.06, 0.48), 'black', bevel=0)
    box(mb, (1.6, 2.91, 1.15), (0.9, 0.04, 1.8), 'white', 4, bevel=0)
    box(mb, (1.25, 2.94, 1.15), (0.05, 0.03, 0.2), 'steel', 2, bevel=0)
    # Schild WALDBOERSE auf dem Dach
    for x in (-1.5, 1.5):
        box(mb, (x, 2.5, zt + 0.35), (0.08, 0.08, 0.7), 'steel', 2, bevel=0)
    W.sign(mb, 'WALDBOERSE', (0, 2.56, zt + 0.95), 0.32, '+Y', bg='navy', fg=('gold_light',), border='gold')
    # Kuehlgeblaese: Ringgehaeuse auf dem Dach
    fans = [(-0.9, -1.7), (1.0, -1.7), (0.0, 0.3)]
    for i, (fx, fy) in enumerate(fans):
        W.lathe(mb, (fx, fy, zt), [(0.66, 0), (0.66, 0.45), (0.6, 0.45), (0.6, 0.1), (0, 0.1)], 12,
                [C('blech'), C('blech', 4), C('blech_dark'), C('black')])
        box(mb, (fx, fy, zt + 0.18), (1.1, 0.05, 0.05), 'steel', 2, bevel=0)
    # Klimageraete links, Kabelkasten und dicke Stromkabel nach rechts
    for y in (-1.2, 1.0):
        box(mb, (-2.6, y, 0.8), (0.3, 1.0, 0.9), 'blech_light', bevel=0)
        W.lathe(mb, W.axis_M((-2.75, y, 0.85), (-1, 0, 0)), [(0, 0), (0.32, 0), (0.32, 0.02), (0, 0.02)], 10,
                [C('black'), C('black'), C('blech_dark')])
    box(mb, (2.58, -0.5, 1.6), (0.2, 1.2, 0.7), 'blech_dark', bevel=0)
    W.lamp(mb, (2.58, -0.5, 1.95))
    for k, y in enumerate((-0.85, -0.5, -0.15)):
        W.pipe(mb, [(2.68, y, 1.4), (2.8, y, 1.2), (2.82, y, 0.25), (2.9, y, 0.2)], 0.075, 'black', sides=6,
               cap=False)
    box(mb, (2.85, -0.5, 0.15), (0.28, 1.1, 0.1), 'signal', 3, bevel=0)
    F.control_panel(mb, -2.2, 2.6, '+Y')
    parts = [('bourse_body', mb, None, 'root'),
             ('ticker', lambda: build_ticker('ticker', -2.2, 2.2, 2.955, 2.26, 2.64), None, 'root')]
    bones = []
    empties = list(em)
    for i, (fx, fy) in enumerate(fans):
        nme = 'fan_%d' % (i + 1)
        fb = K.MB()
        fz = zt + 0.3
        W.cylinder(fb, (fx, fy, fz - 0.05), (fx, fy, fz + 0.05), 0.12, 8, 'blech_dark')
        for k in range(5):
            a = TAU * k / 5
            dv = Vector((math.cos(a), math.sin(a), 0))
            Mx = K.frame_matrix(Vector((fx, fy, fz)) + dv * 0.33, dv, (0, 0, 1))
            KK.box_m(fb, Mx @ Matrix.Rotation(0.35, 4, 'Y'), (0.04, 0.42, 0.16), 'steel', 4, bevel=0)
        bones.append((nme, (fx, fy, fz), (fx, fy, fz + 0.3), 'root'))
        parts.append((nme, fb, (fx, fy, fz), nme))
        empties.append(('heat_%d' % (i + 1), (fx, fy, zt + 0.95)))
    for nme, col, z in (('lamp_up', 'green', 2.56), ('lamp_down', 'red', 2.34)):
        lb = K.MB()
        W.lathe(lb, W.axis_M((-2.36, 2.9, z), (0, 1, 0)), [(0, 0), (0.08, 0), (0.08, 0.04), (0.05, 0.08), (0, 0.09)],
                8, [C(col, emit=True)] * 4)
        parts.append((nme, lb, (-2.36, 2.9, z), 'root'))
    spins = [F.spin('fan_%d' % (i + 1), 6 + i) for i in range(3)]
    return {'name': 'bourse', 'dir': DIR, 'budget': (1500, 3000), 'bones': bones, 'parts': parts,
            'empties': empties, 'actions': {'work': (F.combine(*spins), W.LOOP, True), 'idle': F.IDLE},
            'footprint': (-3, 3, -3, 3), 'view': {'human': (3.6, 0)}}


# ------------------------------------------------------------------ G6 status_beacon

def status_beacon():
    base = K.MB()
    W.lathe(base, (0, 0, 0), [(0, 0), (0.085, 0), (0.085, 0.015), (0.07, 0.025), (0.07, 0.07), (0.075, 0.075),
                              (0, 0.075)], 8,
            [C('black'), C('black'), C('black'), C('rubber'), C('black'), C('black')])
    dm = K.MB()
    W.lathe(dm, (0, 0, 0), [(0.066, 0.075), (0.066, 0.17), (0.055, 0.215), (0.03, 0.242), (0, 0.25)], 8,
            [C('light', emit=True)] * 4)

    def dome():
        o = W._build_part('dome', dm, None)
        m = bpy.data.materials.get('kit_mat_emit').copy()
        m.name = 'beacon_dome'
        o.data.materials[0] = m
        return o
    rf = K.MB()
    rp = (0, 0, 0.13)
    W.cylinder(rf, (0, 0, 0.075), (0, 0, 0.19), 0.012, 6, 'steel', 4)
    KK.box_m(rf, Matrix.Translation(rp), (0.08, 0.008, 0.08), 'chrome', bevel=0, offset=(0, -0.02, 0))
    K.add_shape(rf, K.OCTA, (0, 0.005, 0.13), (0.015, 0.015, 0.02), None, lambda n: C('light', emit=True),
                smooth=False)
    return {'name': 'status_beacon', 'dir': DIR, 'budget': (0, 200),
            'bones': [('reflector', rp, (0, 0, 0.18), 'root')],
            'parts': [('status_beacon_base', base, None, 'root'), ('dome', dome, None, 'root'),
                      ('reflector', rf, rp, 'reflector')],
            'empties': [],
            'actions': {'work': (F.spin('reflector', 3), W.LOOP, True), 'idle': F.IDLE},
            'footprint': (-0.1, 0.1, -0.1, 0.1), 'view': {'markers': False, 'grid': False}}


# ------------------------------------------------------------------ G7 belt_ramp

RAMP = [(-2.0, 0.8), (-1.5, 0.8), (1.5, 1.8), (2.0, 1.8)]


def ramp_eval(s):
    """Punkt (y, z) und Normale (ny, nz) nach Laufweg s auf der Rampe."""
    acc = 0.0
    for (y0, z0), (y1, z1) in zip(RAMP, RAMP[1:]):
        L = math.hypot(y1 - y0, z1 - z0)
        if s <= acc + L + 1e-9:
            f = (s - acc) / L
            dy, dz = (y1 - y0) / L, (z1 - z0) / L
            return (y0 + (y1 - y0) * f, z0 + (z1 - z0) * f), (-dz, dy)
        acc += L
    return RAMP[-1], (0.0, 1.0)


def ramp_len():
    return sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(RAMP, RAMP[1:]))


def belt_ramp():
    mb = K.MB()
    for (y0, z0), (y1, z1) in zip(RAMP, RAMP[1:]):
        L = math.hypot(y1 - y0, z1 - z0)
        ny, nz = -(z1 - z0) / L, (y1 - y0) / L
        for s in (-1, 1):
            a = (s * 0.56, y0 - ny * 0.07, z0 - nz * 0.07)
            b = (s * 0.56, y1 - ny * 0.07, z1 - nz * 0.07)
            beam(mb, a, b, 0.08, 0.2, 'blech', x_hint=(1, 0, 0))
            beam(mb, (s * 0.605, y0 + ny * 0.01, z0 + nz * 0.01), (s * 0.605, y1 + ny * 0.01, z1 + nz * 0.01),
                   0.01, 0.04, 'orange', x_hint=(1, 0, 0))
    for y, zt in ((-1.75, 0.63), (0.0, 1.13), (1.75, 1.63)):
        for s in (-1, 1):
            box(mb, (s * 0.56, y, zt / 2), (0.07, 0.07, zt), 'steel', 2, bevel=0)
        box(mb, (0, y, min(0.3, zt - 0.2)), (1.05, 0.05, 0.05), 'steel', 2, bevel=0)
    parts = [('belt_ramp_frame', mb, None, 'root')]
    bones = []
    L = ramp_len()
    for k in range(8):
        s = 0.25 + (L - 0.5) * k / 7
        (y, z), (ny, nz) = ramp_eval(s)
        c = (0.0, y - ny * 0.055, z - nz * 0.055)
        nme = 'roller_%d' % (k + 1)
        rb = K.MB()
        W.cylinder(rb, (-0.5, c[1], c[2]), (0.5, c[1], c[2]), 0.05, 6, 'roller', cap=False)
        bones.append((nme, c, (0.3, c[1], c[2]), 'root'))
        parts.append((nme, rb, c, nme))
    strip, acc = [], 0.0
    for i, (y, z) in enumerate(RAMP):
        if i:
            acc += math.hypot(y - RAMP[i - 1][0], z - RAMP[i - 1][1])
        strip.append(((-0.5, y, z), (0.5, y, z), acc))
    parts.append(('belt_surface', lambda: W.build_belt_surface('belt_surface', strip), None, 'root'))
    rolls = [F.spin('roller_%d' % (k + 1), -2) for k in range(8)]
    return {'name': 'belt_ramp', 'dir': DIR, 'budget': (0, 450), 'bones': bones, 'parts': parts,
            'empties': [('in', (0, -2, 0.8)), ('out_main', (0, 2, 1.8))],
            'actions': {'work': (F.combine(*rolls), W.LOOP, True), 'idle': F.IDLE},
            'footprint': (-1, 1, -2, 2), 'view': {'human': (1.6, 0)}}


# ------------------------------------------------------------------ G8 belt_lift

LZB, LZT, LR = 0.95, 5.55, 0.35        # untere/obere Umlenkung, Radius
LH = LZT - LZB


def lift_pos(s):
    """Umlaufbahn (Stadion in der YZ-Ebene): hinten (y = -r) hoch, oben nach vorn, vorn runter."""
    L = 2 * LH + TAU * LR
    s = s % L
    if s < LH:
        return Vector((0, -LR, LZB + s))
    s -= LH
    if s < math.pi * LR:
        th = math.pi - s / LR
        return Vector((0, LR * math.cos(th), LZT + LR * math.sin(th)))
    s -= math.pi * LR
    if s < LH:
        return Vector((0, LR, LZT - s))
    s -= LH
    th = -s / LR
    return Vector((0, LR * math.cos(th), LZB + LR * math.sin(th)))


def belt_lift():
    mb = K.MB()
    Ht = 6.2
    box(mb, (0, 0, 0.05), (1.9, 1.9, 0.1), 'concrete', 4, bevel=0)
    for x in (-0.85, 0.85):
        for y in (-0.85, 0.85):
            box(mb, (x, y, Ht / 2), (0.1, 0.1, Ht - 0.1), 'blech_dark', bevel=0)
    for z in (3.1, Ht - 0.05):
        for s in (-1, 1):
            box(mb, (0, s * 0.85, z), (1.8, 0.06, 0.06), 'signal' if z < 4 else 'blech_dark', 3, bevel=0)
            box(mb, (s * 0.85, 0, z), (0.06, 1.8, 0.06), 'signal' if z < 4 else 'blech_dark', 3, bevel=0)
    # Kette links und rechts (Geraden) + Umlenktrommeln
    for x in (-0.42, 0.42):
        for y in (-LR, LR):
            box(mb, (x, y, (LZB + LZT) / 2), (0.03, 0.04, LH), 'chain', bevel=0)
    for z in (LZB, LZT):
        W.cylinder(mb, (-0.46, 0, z), (0.46, 0, z), LR - 0.03, 6, 'blech', 2, cap=False)
    # Kopf mit Antrieb, Abwurfschurre zum Ausgang vorn
    box(mb, (0.62, 0, LZT), (0.2, 0.3, 0.3), 'orange', bevel=0)
    a, b = Vector((0, 0.45, 5.95)), Vector((0, 0.95, 5.85))
    KK.box_m(mb, K.frame_matrix((a + b) / 2, b - a, (1, 0, 0)), (0.8, (b - a).length, 0.04), 'steel', 4, bevel=0)
    mini_port(mb, (0, -1.0, Z), '-Y', w=0.8, hazard=False)
    mini_port(mb, (0, 1.0, 5.8), '+Y', w=0.8, hazard=False)
    parts = [('belt_lift_frame', mb, None, 'root')]
    bones = []
    L = 2 * LH + TAU * LR
    for k in range(6):
        p = lift_pos(L * k / 6)
        nme = 'bucket_%d' % (k + 1)
        bb = K.MB()
        poly = [(p.x - 0.35, p.y - 0.14, p.z - 0.1), (p.x - 0.35, p.y + 0.14, p.z - 0.1),
                (p.x - 0.35, p.y + 0.19, p.z + 0.1), (p.x - 0.35, p.y - 0.19, p.z + 0.1)]
        W.prism(bb, poly, (0.7, 0, 0), 'orange', 3)
        bones.append((nme, tuple(p), (p.x, p.y + 0.3, p.z), 'root'))
        parts.append((nme, bb, tuple(p), nme))

    def work(t):
        out = {}
        for k in range(6):
            s0 = L * k / 6
            d = lift_pos(s0 + t * L / 6) - lift_pos(s0)
            out['bucket_%d' % (k + 1)] = {'loc': (d.x, d.y, d.z)}
        return out
    return {'name': 'belt_lift', 'dir': DIR, 'budget': (0, 450), 'bones': bones, 'parts': parts,
            'empties': [('in', (0, -1, Z)), ('out_main', (0, 1, 5.8))],
            'actions': {'work': (work, W.LOOP, True), 'idle': F.IDLE},
            'footprint': (-1, 1, -1, 1), 'view': {'human': (1.6, 0)}}


# ------------------------------------------------------------------ Fern-Varianten

def belt_ramp_far():
    mb = K.MB()
    for (y0, z0), (y1, z1) in zip(RAMP, RAMP[1:]):
        beam(mb, (0, y0, z0 - 0.06), (0, y1, z1 - 0.06), 1.2, 0.12, 'belt_rubber', x_hint=(1, 0, 0))
    for y, zt in ((-1.75, 0.63), (0.0, 1.13), (1.75, 1.63)):
        box(mb, (0, y, zt / 2), (1.0, 0.1, zt), 'blech_dark', bevel=0)
    return {'name': 'belt_ramp_far', 'dir': DIR, 'budget': (0, 150), 'parts': [('belt_ramp_far', mb, None, None)],
            'footprint': (-1, 1, -2, 2), 'view': {'markers': False}}


F2 = (-2, 2, -2, 2)
P2 = ('box', (0, 0, 0.05), (3.9, 3.9, 0.1), 'concrete')
FAR = [
    F._far('merger', (-1, 1, -1, 1), [('cone', (0, -0.1, 0.3), (0, -0.1, 1.1), 0.9, 1.25, 4, 'blech'),
                                      ('box', (0, 0.62, 0.9), (1.4, 0.15, 0.15), 'orange')]),
    F._far('splitter_overflow', (-1, 1, -1, 1), [('box', (0, 0, 0.7), (1.1, 1.1, 0.2), 'blech'),
                                                 ('box', (0, -0.75, 0.75), (1.1, 0.5, 0.12), 'belt_rubber'),
                                                 ('box', (0, 0.25, 0.95), (0.06, 0.6, 0.3), 'orange'),
                                                 ('box', (-0.5, -0.86, 1.18), (0.68, 0.04, 0.36), 'white')]),
    F._far('glue_kitchen', F2, [P2, ('box', (0, 0, 3.5), (3.9, 3.9, 0.2), 'blech'),
                                ('box', (0, -1.9, 1.0), (3.9, 0.1, 1.8), 'blech'),
                                ('box', (-0.6, -0.3, 0.35), (1.6, 1.6, 0.5), 'brick'),
                                ('cyl', (-0.6, -0.3, 0.6), (-0.6, -0.3, 1.7), 0.8, 8, 'copper'),
                                ('box', (0.15, 1.95, 2.86), (2.9, 0.06, 0.5), 'white'),
                                ('box', (-1.0, 1.35, 0.75), (1.0, 1.2, 0.1), 'belt_rubber')]),
    F._far('nursery', F2, [P2, ('box', (0, -0.7, 0.75), (3.7, 2.4, 1.3), 'ice'), ('box', (0, -0.7, 1.7), (2.4, 2.4, 0.6), 'ice'),
                           ('box', (-1.0, 1.2, 1.1), (1.25, 0.25, 2.0), 'orange'),
                           ('box', (-1.0, 1.35, 0.75), (1.0, 1.2, 0.1), 'belt_rubber'),
                           ('box', (-0.05, 1.25, 0.45), (0.55, 0.55, 0.7), 'sack')]),
    F._far('bourse', (-3, 3, -3, 3), [('box', (0, 0, 0.05), (5.9, 5.9, 0.1), 'concrete'),
                                      ('box', (0, 0, 1.6), (4.9, 5.8, 2.7), 'white'),
                                      ('box', (0, 2.92, 2.45), (4.6, 0.08, 0.4), 'lcd'),
                                      ('box', (0, 2.56, 3.9), (2.9, 0.06, 0.5), 'navy'),
                                      ('cyl', (-0.9, -1.7, 2.95), (-0.9, -1.7, 3.4), 0.66, 6, 'blech'),
                                      ('cyl', (1.0, -1.7, 2.95), (1.0, -1.7, 3.4), 0.66, 6, 'blech'),
                                      ('cyl', (0.0, 0.3, 2.95), (0.0, 0.3, 3.4), 0.66, 6, 'blech')]),
    F._far('belt_lift', (-1, 1, -1, 1), [('box', (0, 0, 3.1), (1.7, 1.7, 6.2), 'blech_dark', 2),
                                         ('box', (0, 0, 3.1), (0.8, 1.0, 4.8), 'orange')]),
    belt_ramp_far,
]


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    W.run_all([merger, splitter_overflow, glue_kitchen, nursery, bourse, status_beacon, belt_ramp, belt_lift] + FAR,
              DIR, 'factory_g', cols=5, argv=_args)
    print('DONE')
