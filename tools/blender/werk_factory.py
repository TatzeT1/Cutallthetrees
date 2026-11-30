"""KAHLSCHLAG – Paket A: Werksmaschinen fuer den Fabrik-Planer (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_factory.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/factory/<id>.glb (+ <id>_far.glb), manifest.json, Einzelvorschauen
docs/art/werk/factory/<id>.png und den Bogen docs/art/preview_werk_factory.png.

Raster: 1 Feld = 2 x 2 m. Ursprung = Mitte der Grundflaeche unten. Front = +Y.
Oeffnungen auf Bandhoehe 0,8 m, Empty genau in der Mitte der Oeffnung, auf der Feldgrenze:
  Eingang HINTEN (-Y), Hauptausgang VORN (+Y), Nebenprodukt RECHTS (+X).
  Bei 2 Feldern Breite liegt die Bearbeitungslinie auf der linken Feldspalte (x = -1),
  der Nebenprodukt-Ausgang auf der vorderen Feldreihe (y = +1) -> jede Oeffnung sitzt mittig auf einem Feld.
Actions: work (Schleife 48 Frames = 2 s), idle (Stillstand).
"""

import math
import os
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import werk_common as W  # noqa: E402

importlib.reload(W)
K, KK, C, box = W.K, W.KK, W.C, W.box
Z = W.BELT_Z
DIR = 'factory'
TAU = 2 * math.pi


def spin(bone, turns, axis=1):
    """Pose-Funktion: Bone dreht `turns` volle Umdrehungen pro Loop um seine Y-Achse."""
    def fn(t):
        r = [0.0, 0.0, 0.0]
        r[axis] = TAU * turns * t
        return {bone: {'rot': tuple(r)}}
    return fn


def combine(*fns):
    def fn(t):
        out = {}
        for f in fns:
            for k, v in f(t).items():
                out.setdefault(k, {}).update(v)
        return out
    return fn


def still(t):
    return {}


IDLE = (still, W.LOOP, True)


# ------------------------------------------------------------------ Baender

ROLLER_Y = [-0.833 + k * 0.333 for k in range(6)]


def belt_frame(mb, y0=-1.0, y1=1.0, z=Z, legs=True):
    """Bandrahmen geradeaus (laeuft entlang Y), Breite 1,2 m, Oberkante Band = z."""
    L = y1 - y0
    yc = (y0 + y1) / 2
    for s in (-1, 1):
        box(mb, (s * 0.56, yc, z - 0.07), (0.08, L, 0.2), 'blech', bevel=0)
        box(mb, (s * 0.605, yc, z + 0.01), (0.01, L * 0.98, 0.04), 'orange', bevel=0)
    if legs:
        for y in (y0 + 0.25, y1 - 0.25):
            for s in (-1, 1):
                box(mb, (s * 0.56, y, (z - 0.17) / 2), (0.07, 0.07, z - 0.17), 'steel', 2, bevel=0)
            box(mb, (0, y, 0.3), (1.05, 0.05, 0.05), 'steel', 2, bevel=0)


def roller_mb(y, z=Z - 0.055, r=0.05, half=0.5, axis='X', x=0.0):
    mb = K.MB()
    if axis == 'X':
        W.cylinder(mb, (x - half, y, z), (x + half, y, z), r, 6, 'roller', cap_name='steel')
    else:
        W.cylinder(mb, (y - half, x, z), (y + half, x, z), r, 6, 'roller', cap_name='steel')
    return mb


def belt_straight():
    mb = K.MB()
    belt_frame(mb)
    parts = [('belt_straight_frame', mb, None, 'root')]
    bones = []
    for k, y in enumerate(ROLLER_Y):
        n = 'roller_%d' % (k + 1)
        bones.append((n, (0, y, Z - 0.055), (0.3, y, Z - 0.055), 'root'))
        parts.append((n, roller_mb(y), (0, y, Z - 0.055), n))
    strip = [((-0.5, -1.0, Z), (0.5, -1.0, Z), 0.0), ((-0.5, 1.0, Z), (0.5, 1.0, Z), 2.0)]
    parts.append(('belt_surface', lambda: W.build_belt_surface('belt_surface', strip), None, 'root'))
    rolls = [spin('roller_%d' % (k + 1), -2) for k in range(6)]
    return {'name': 'belt_straight', 'dir': DIR, 'budget': (0, 300), 'bones': bones, 'parts': parts,
            'empties': [('in', (0, -1, Z)), ('out_main', (0, 1, Z))],
            'actions': {'work': (combine(*rolls), W.LOOP, True), 'idle': IDLE},
            'footprint': (-1, 1, -1, 1), 'view': {'human': (1.6, 0)}}


def curve_pt(r, th):
    """Kurve von hinten (0,-1) nach rechts (1,0): Mittelpunkt (1,-1)."""
    return Vector((1 + r * math.cos(th), -1 + r * math.sin(th), 0))


def arc_rail(mb, r0, r1, z0, z1, ths, name, top):
    """Gebogene Wange: je Segment ein Ringsegment-Quader mit radialen Enden."""
    for i in range(len(ths) - 1):
        ta, tb = ths[i], ths[i + 1]
        pts = [curve_pt(r, t) for t, r in ((ta, r0), (ta, r1), (tb, r1), (tb, r0))]
        lo = [mb.vert((p.x, p.y, z0)) for p in pts]
        hi = [mb.vert((p.x, p.y, z1)) for p in pts]
        c = sum(pts, Vector()) / 4
        c.z = (z0 + z1) / 2
        mb.face(hi, C(top, 4) if KK.PAL.has_family(top) else C(top), False, inside=c)
        mb.face(lo, C(name, 2) if KK.PAL.has_family(name) else C(name), False, inside=c)
        for k in range(4):
            k2 = (k + 1) % 4
            mb.face([lo[k], lo[k2], hi[k2], hi[k]], C(name), False, inside=c)


def belt_curve():
    mb = K.MB()
    n = 4
    ths = [math.pi - (math.pi / 2) * i / n for i in range(n + 1)]
    # Seitenwangen als exakte Ringsegmente (enden radial auf der Feldgrenze)
    for r0, r1, top in ((1.52, 1.6, 'orange'), (0.4, 0.48, 'blech')):
        arc_rail(mb, r0, r1, Z - 0.17, Z + 0.03, ths, 'blech', top)
    for th in (math.pi - 0.3, math.pi / 2 + 0.3):
        for r in (0.44, 1.56):
            p = curve_pt(r, th)
            box(mb, (p.x, p.y, (Z - 0.17) / 2), (0.07, 0.07, Z - 0.17), 'steel', 2, bevel=0)
        a, b = curve_pt(0.44, th), curve_pt(1.56, th)
        W.beam(mb, (a.x, a.y, 0.3), (b.x, b.y, 0.3), 0.05, 0.05, 'steel', 2, x_hint=(0, 0, 1))
    parts = [('belt_curve_frame', mb, None, 'root')]
    bones = []
    for k in range(6):
        th = math.pi - (math.pi / 2) * (k + 0.5) / 6
        c = curve_pt(1.0, th)
        c.z = Z - 0.055
        d = Vector((math.cos(th), math.sin(th), 0))   # radial = Rollenachse
        nme = 'roller_%d' % (k + 1)
        rb = K.MB()
        W.cylinder(rb, c - d * 0.5, c + d * 0.5, 0.05, 6, 'roller', cap=False)
        bones.append((nme, tuple(c), tuple(c + d * 0.3), 'root'))
        parts.append((nme, rb, tuple(c), nme))
    strip = []
    m = 8
    for i in range(m + 1):
        th = math.pi - (math.pi / 2) * i / m
        L, R = curve_pt(1.5, th), curve_pt(0.5, th)
        strip.append(((L.x, L.y, Z), (R.x, R.y, Z), (math.pi / 2) * i / m))
    parts.append(('belt_surface', lambda: W.build_belt_surface('belt_surface', strip), None, 'root'))
    rolls = [spin('roller_%d' % (k + 1), 2) for k in range(6)]
    return {'name': 'belt_curve', 'dir': DIR, 'budget': (0, 300), 'bones': bones, 'parts': parts,
            'empties': [('in', (0, -1, Z)), ('out_main', (1, 0, Z), 'root')],
            'actions': {'work': (combine(*rolls), W.LOOP, True), 'idle': IDLE},
            'footprint': (-1, 1, -1, 1)}


# ------------------------------------------------------------------ gemeinsame Maschinenteile

def lane_x(fx):
    """Bearbeitungslinie: 2 Felder breit -> x = -1, 1 Feld breit -> x = 0."""
    return -1.0 if abs(fx - 2.0) < 1e-6 else 0.0


def ports(mb, fx, fy, inp=True, main=True, side=True, w=0.9, h=0.7, chute=0.0, side_y=None):
    """Standard-Oeffnungen + Empties fuer eine Maschine mit Grundflaeche [-fx, fx] x [-fy, fy]."""
    lx = lane_x(fx)
    sy = side_y if side_y is not None else (1.0 if fy >= 2 - 1e-6 else 0.0)
    em = []
    if inp:
        W.port(mb, (lx, -fy, Z), '-Y', w, h, chute=chute)
        em.append(('in', (lx, -fy, Z)))
    if main:
        W.port(mb, (lx, fy, Z), '+Y', w, h, chute=chute)
        em.append(('out_main', (lx, fy, Z)))
    if side:
        W.port(mb, (fx, sy, Z), '+X', w, h, chute=chute)
        em.append(('out_side', (fx, sy, Z)))
    return em


def control_panel(mb, x, y, facing='+Y', h=1.1):
    """Bedienpult auf Saeule: Gehaeuse, Bildschirm, Not-Aus, zwei Leuchttaster."""
    rz = {'+Y': 0.0, '-Y': math.pi, '+X': -math.pi / 2, '-X': math.pi / 2}[facing]
    M = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(rz, 4, 'Z')
    KK.box_m(mb, M, (0.12, 0.12, h), 'blech_dark', bevel=0, offset=(0, 0, h / 2))
    Mt = M @ Matrix.Translation((0, 0, h + 0.12)) @ Matrix.Rotation(-0.5, 4, 'X')
    KK.box_m(mb, Mt, (0.5, 0.12, 0.34), 'blech', bevel=0)
    KK.box_m(mb, Mt, (0.3, 0.02, 0.18), 'screen', bevel=0, offset=(-0.06, 0.06, 0.03))
    KK.box_m(mb, Mt, (0.22, 0.021, 0.04), 'lcd', bevel=0, offset=(-0.06, 0.061, 0.05), emit=True)
    KK.box_m(mb, Mt, (0.06, 0.04, 0.06), 'red', bevel=0, offset=(0.17, 0.07, 0.07), emit=True)
    KK.box_m(mb, Mt, (0.04, 0.03, 0.04), 'green', bevel=0, offset=(0.17, 0.065, -0.05), emit=True)
    KK.box_m(mb, Mt, (0.04, 0.03, 0.04), 'signal', bevel=0, offset=(0.11, 0.065, -0.05), emit=True)


def motor(mb, a, b, r=0.16, name='blech_dark'):
    """Elektromotor mit Kuehlrippen-Ringen und Klemmenkasten."""
    a, b = Vector(a), Vector(b)
    W.cylinder(mb, a, b, r, 8, name)
    d = (b - a)
    for k in (0.25, 0.5, 0.75):
        p = a + d * k
        W.cylinder(mb, p - d.normalized() * 0.02, p + d.normalized() * 0.02, r * 1.08, 8, 'blech', cap=False)
    m = a + d * 0.5
    box(mb, (m.x, m.y, m.z + r + 0.05), (0.14, 0.14, 0.1), 'orange', bevel=0)


def posts_roof(mb, x0, x1, y0, y1, z_back, z_front, name='blech_dark', roof='blech_light', post=0.16):
    """Hallenstuetzen an den Ecken + Pultdach (hinten z_back, vorne z_front)."""
    for x in (x0 + post / 2, x1 - post / 2):
        for y, zt in ((y0 + post / 2, z_back), (y1 - post / 2, z_front)):
            box(mb, (x, y, (zt + 0.1) / 2), (post, post, zt - 0.1), name, bevel=0)
            box(mb, (x, y, 0.12), (post + 0.1, post + 0.1, 0.04), 'steel', 2, bevel=0)
    L = math.hypot(y1 - y0, z_back - z_front)
    a = math.atan2(z_back - z_front, y1 - y0)
    Mr = Matrix.Translation((((x0 + x1) / 2), (y0 + y1) / 2, (z_back + z_front) / 2)) @ Matrix.Rotation(-a, 4, 'X')
    KK.box_m(mb, Mr, (x1 - x0, L * 0.995, 0.12), roof, bevel=0, offset=(0, 0, 0.06))
    n = max(2, int((x1 - x0) / 0.8))
    for k in range(1, n):
        KK.box_m(mb, Mr, (0.05, L * 0.99, 0.05), 'blech', bevel=0,
                 offset=(x0 + (x1 - x0) * k / n - (x0 + x1) / 2, 0, 0.14))
    box(mb, ((x0 + x1) / 2, y1 - post / 2, z_front - 0.1), (x1 - x0, post, 0.2), 'orange', bevel=0)
    box(mb, ((x0 + x1) / 2, y0 + post / 2, z_back - 0.1), (x1 - x0, post, 0.2), name, bevel=0)


def floor_hazard(mb, x0, x1, y0, y1, z=0.105):
    """Warnstreifen-Rahmen am Boden um einen Gefahrenbereich."""
    W.hazard_bar(mb, ((x0 + x1) / 2, y0, z), (x1 - x0, 0.08, 0.01), 'X')
    W.hazard_bar(mb, ((x0 + x1) / 2, y1, z), (x1 - x0, 0.08, 0.01), 'X')
    W.hazard_bar(mb, (x0, (y0 + y1) / 2, z), (0.08, y1 - y0, 0.01), 'Y')
    W.hazard_bar(mb, (x1, (y0 + y1) / 2, z), (0.08, y1 - y0, 0.01), 'Y')


def log_mb(mb, a, b, r, bark=True, sides=7):
    W.cylinder(mb, a, b, r, sides, 'bark' if bark else 'debarked', cap_name='debarked_end')


def plank_stack(mb, x, y, z, nx=3, nz=4, L=1.6, axis='Y'):
    for i in range(nz):
        for j in range(nx):
            if axis == 'Y':
                box(mb, (x - (nx - 1) * 0.11 + j * 0.22, y, z + 0.035 + i * 0.075), (0.2, L, 0.06),
                    'wood_light', 3 + (i + j) % 2, bevel=0)
            else:
                box(mb, (x, y - (nx - 1) * 0.11 + j * 0.22, z + 0.035 + i * 0.075), (L, 0.2, 0.06),
                    'wood_light', 3 + (i + j) % 2, bevel=0)


def static_belt(mb, a, b, z=Z, width=1.0, legs=True):
    """Kurzes, starres Bandstueck (Rahmen + dunkle Bandflaeche) von a nach b (XY)."""
    a, b = Vector((a[0], a[1], z)), Vector((b[0], b[1], z))
    d = (b - a)
    side = Vector((0, 0, 1)).cross(d.normalized())
    KK.box_m(mb, K.frame_matrix((a + b) / 2 - Vector((0, 0, 0.02)), d, side), (width, d.length, 0.04),
             'belt_rubber', bevel=0)
    for s in (-1, 1):
        o = side * s * (width / 2 + 0.04)
        KK.box_m(mb, K.frame_matrix((a + b) / 2 + o - Vector((0, 0, 0.07)), d, side), (0.08, d.length, 0.2),
                 'blech', bevel=0)
        KK.box_m(mb, K.frame_matrix((a + b) / 2 + o * 1.06 + Vector((0, 0, 0.01)), d, side),
                 (0.01, d.length * 0.98, 0.04), 'orange', bevel=0)
    if legs:
        for t in (0.2, 0.8):
            p = a.lerp(b, t)
            for s in (-1, 1):
                q = p + side * s * (width / 2 + 0.04)
                box(mb, (q.x, q.y, (z - 0.17) / 2), (0.07, 0.07, z - 0.17), 'steel', 2, bevel=0)


# ------------------------------------------------------------------ Weiche, Bruecke

def splitter():
    mb = K.MB()
    belt_frame(mb, -1.0, -0.55, legs=False)
    for s in (-1, 1):
        box(mb, (s * 0.56, -0.8, (Z - 0.17) / 2), (0.07, 0.07, Z - 0.17), 'steel', 2, bevel=0)
    # Verteilerkopf: quadratische Wanne mit Drehteller
    box(mb, (0, 0, Z - 0.12), (1.1, 1.1, 0.2), 'blech', bevel=0)
    box(mb, (0, 0, Z - 0.015), (1.0, 1.0, 0.03), 'steel', 4, bevel=0)
    W.cylinder(mb, (0, 0, Z - 0.01), (0, 0, Z + 0.005), 0.42, 10, 'steel', 5)
    for x, y in ((-0.5, -0.5), (0.5, -0.5), (-0.5, 0.5), (0.5, 0.5)):
        box(mb, (x, y, Z + 0.06), (0.1, 0.1, 0.12), 'orange', bevel=0)
        box(mb, (x, y, (Z - 0.22) / 2), (0.08, 0.08, Z - 0.22), 'steel', 2, bevel=0)
    # drei Ausgangs-Rutschen (vorn, links, rechts)
    for d in ((0, 1), (-1, 0), (1, 0)):
        dv = Vector((d[0], d[1], 0))
        sv = Vector((-d[1], d[0], 0))
        c = dv * 0.775
        L = 0.45
        box(mb, (c.x, c.y, Z - 0.03), (abs(d[0]) * L + abs(d[1]) * 1.0, abs(d[1]) * L + abs(d[0]) * 1.0, 0.04),
            'steel', 3, bevel=0)
        for s in (-1, 1):
            q = c + sv * s * 0.54
            box(mb, (q.x, q.y, Z + 0.02), (abs(d[0]) * L + abs(d[1]) * 0.06, abs(d[1]) * L + abs(d[0]) * 0.06, 0.14),
                'blech', bevel=0)
    box(mb, (0, 0, Z - 0.32), (0.3, 0.3, 0.2), 'orange', bevel=0)   # Stellmotor
    fl = K.MB()
    W.cylinder(fl, (0, 0, Z), (0, 0, Z + 0.32), 0.05, 6, 'steel', 4)
    M = Matrix.Translation((0, 0, Z + 0.16))
    KK.box_m(fl, M, (0.04, 0.3, 0.26), 'orange', bevel=0, offset=(0, 0.15, 0))
    for k in range(4):
        KK.box_m(fl, M, (0.045, 0.08, 0.26), 'signal' if k % 2 == 0 else 'black', 4 if k % 2 == 0 else 3,
                 bevel=0, offset=(0, 0.34 + k * 0.08, 0))
    strip = [((-0.5, -1.0, Z), (0.5, -1.0, Z), 0.0), ((-0.5, -0.55, Z), (0.5, -0.55, Z), 0.45)]
    parts = [('splitter_frame', mb, None, 'root'), ('flap', fl, (0, 0, Z), 'flap'),
             ('belt_surface', lambda: W.build_belt_surface('belt_surface', strip), None, 'root')]

    def work(t):
        # Klappe: geradeaus -> links -> geradeaus -> rechts (je 0,5 s), weiche Uebergaenge
        seq = [0.0, 0.7, 0.0, -0.7, 0.0]
        u = t * 4
        k = min(3, int(u))
        f = W.smooth((u - k) * 2.5)
        a = seq[k] + (seq[k + 1] - seq[k]) * f
        return {'flap': {'rot': (0, a, 0)}}
    return {'name': 'splitter', 'dir': DIR, 'budget': (0, 450),
            'bones': [('flap', (0, 0, Z), (0, 0, Z + 0.3), 'root')], 'parts': parts,
            'empties': [('in', (0, -1, Z)), ('out_main', (0, 1, Z)), ('out_left', (-1, 0, Z)),
                        ('out_side', (1, 0, Z))],
            'actions': {'work': (work, W.LOOP, False), 'idle': IDLE}, 'footprint': (-1, 1, -1, 1)}


def bridge():
    mb = K.MB()
    belt_frame(mb, legs=True)
    ZU = 1.8
    for x in (-0.86, 0.86):
        for y in (-0.86, 0.86):
            box(mb, (x, y, (ZU - 0.2) / 2), (0.1, 0.1, ZU - 0.2), 'blech_dark', bevel=0)
            W.hazard_bar(mb, (x, y, 1.0), (0.11, 0.11, 0.6), 'Z', n=5)
        box(mb, (x, 0, ZU - 0.25), (0.1, 1.82, 0.1), 'blech_dark', bevel=0)
    for s in (-1, 1):
        box(mb, (0, s * 0.56, ZU - 0.07), (2.0, 0.08, 0.2), 'blech', bevel=0)
        box(mb, (0, s * 0.605, ZU + 0.01), (1.96, 0.01, 0.04), 'orange', bevel=0)
    for x in (-0.6, 0.6):
        box(mb, (x, 0, ZU - 0.17), (0.06, 1.08, 0.04), 'steel', 2, bevel=0)
    for y in (-0.6, 0.0, 0.6):
        W.cylinder(mb, (-0.5, y, Z - 0.055), (0.5, y, Z - 0.055), 0.05, 6, 'roller', cap=False)
    for x in (-0.66, 0.0, 0.66):
        W.cylinder(mb, (x, -0.5, ZU - 0.055), (x, 0.5, ZU - 0.055), 0.05, 6, 'roller', cap=False)
    lo = [((-0.5, -1.0, Z), (0.5, -1.0, Z), 0.0), ((-0.5, 1.0, Z), (0.5, 1.0, Z), 2.0)]
    up = [((-1.0, 0.5, ZU), (-1.0, -0.5, ZU), 0.0), ((1.0, 0.5, ZU), (1.0, -0.5, ZU), 2.0)]
    parts = [('bridge_frame', mb, None, 'root'),
             ('belt_surface', lambda: W.build_belt_surface('belt_surface', lo), None, 'root'),
             ('belt_surface_upper', lambda: W.build_belt_surface('belt_surface_upper', up), None, 'root')]
    return {'name': 'bridge', 'dir': DIR, 'budget': (0, 600), 'parts': parts,
            'empties': [('in', (0, -1, Z)), ('out_main', (0, 1, Z)), ('in_upper', (-1, 0, ZU)),
                        ('out_upper', (1, 0, ZU))], 'footprint': (-1, 1, -1, 1)}


# ------------------------------------------------------------------ Annahme, Rampe

def intake():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    # Kippkante hinten: Betonsockel mit Radabweisern (Lkw setzt von hinten zurueck)
    box(mb, (0, -1.8, 0.35), (3.8, 0.3, 0.5), 'concrete', 3, bevel=0)
    W.hazard_bar(mb, (0, -1.8, 0.61), (3.8, 0.3, 0.02), 'X', n=16)
    for x in (-1.2, 1.2):
        box(mb, (x, -1.93, 0.2), (0.5, 0.1, 0.2), 'rubber', bevel=0)
    # Trichter (umgekehrter Pyramidenstumpf) auf vier Stuetzen, Innen- und Aussenhaut
    ztop, zbot = 1.6, 1.05
    top = [(-1.7, -1.6), (1.7, -1.6), (1.7, 0.2), (-1.7, 0.2)]
    bot = [(-0.45, -0.95), (0.45, -0.95), (0.45, -0.45), (-0.45, -0.45)]
    for k in range(4):
        k2 = (k + 1) % 4
        T = [mb.vert((x, y, ztop)) for x, y in (top[k], top[k2])]
        B = [mb.vert((x, y, zbot)) for x, y in (bot[k], bot[k2])]
        mb.face([T[0], T[1], B[1], B[0]], C('blech', 2), False, inside=(0, -0.7, 0.0))
        T = [mb.vert((x, y, ztop)) for x, y in (top[k], top[k2])]
        B = [mb.vert((x, y, zbot)) for x, y in (bot[k], bot[k2])]
        mb.face([T[0], T[1], B[1], B[0]], C('blech_dark'), False, inside=(0, -0.7, 2.6))
    for y in (-1.6, 0.2):
        W.hazard_bar(mb, (0, y, ztop + 0.04), (3.5, 0.1, 0.08), 'X', n=14)
    for x in (-1.7, 1.7):
        W.hazard_bar(mb, (x, -0.7, ztop + 0.04), (0.1, 1.9, 0.08), 'Y', n=8)
    for x in (-1.55, 1.55):
        for y in (-1.45, 0.05):
            box(mb, (x, y, ztop / 2 + 0.05), (0.14, 0.14, ztop - 0.1), 'blech_dark', bevel=0)
    W.beam(mb, (-1.55, 0.05, 0.6), (1.55, 0.05, 0.6), 0.08, 0.08, 'steel', 2)
    box(mb, (0, -0.7, 0.98), (0.6, 0.6, 0.14), 'orange', bevel=0)
    static_belt(mb, (0, -0.95), (0, 0.5))
    static_belt(mb, (-1.9, 1.0), (1.9, 1.0))
    static_belt(mb, (-1.0, 1.5), (-1.0, 1.9), legs=False)
    W.port(mb, (-1.0, 2.0, Z), '+Y', 0.9, 0.7)
    W.port(mb, (-2.0, 1.0, Z), '-X', 0.9, 0.7)
    W.port(mb, (2.0, 1.0, Z), '+X', 0.9, 0.7)
    em = [('out_main', (-1.0, 2.0, Z)), ('out_left', (-2.0, 1.0, Z)), ('out_side', (2.0, 1.0, Z))]
    # Waage-Anzeige: Saeule mit Display (Ziffernsegmente, keine Schrift), zum Fahrer hin gedreht
    box(mb, (1.5, -1.35, 1.0), (0.1, 0.1, 1.9), 'blech_dark', bevel=0)
    Md = Matrix.Translation((1.5, -1.35, 2.15)) @ Matrix.Rotation(math.radians(160), 4, 'Z')
    KK.box_m(mb, Md, (0.7, 0.14, 0.34), 'blech', bevel=0)
    for side in (1, -1):
        KK.box_m(mb, Md, (0.6, 0.02, 0.24), 'screen', bevel=0, offset=(0, side * 0.07, 0))
        for k in range(4):
            for ox, oz, sx, sz in ((0, 0.08, 0.07, 0.015), (0, 0.0, 0.07, 0.015), (0, -0.08, 0.07, 0.015),
                                   (-0.035, 0.04, 0.015, 0.07), (0.035, -0.04, 0.015, 0.07)):
                KK.box_m(mb, Md, (sx, 0.022, sz), 'lcd', bevel=0,
                         offset=(-0.18 + k * 0.12 + ox, side * 0.072, oz), emit=True)
    W.lamp(mb, (1.5, -1.35, 2.32))
    control_panel(mb, -1.75, -1.2, '+X')
    gr = K.MB()
    for k in range(9):
        box(gr, (-1.6 + k * 0.4, -0.7, ztop + 0.1), (0.05, 1.8, 0.08), 'steel', 3, bevel=0)
    for y in (-1.3, -0.7, -0.1):
        box(gr, (0, y, ztop + 0.12), (3.3, 0.05, 0.05), 'steel', 2, bevel=0)
    for i, (x, y) in enumerate(((-0.6, -0.9), (0.3, -0.5), (0.8, -1.1))):
        log_mb(gr, (x - 0.5, y, ztop + 0.25 + 0.02 * i), (x + 0.5, y + 0.2, ztop + 0.27), 0.11)
    piv = (0, -0.7, ztop + 0.1)

    def work(t):
        a = 0.012 * math.sin(TAU * 12 * t)
        return {'grate': {'loc': (0, a, 0), 'rot': (0.004 * math.sin(TAU * 12 * t + 1), 0, 0)}}
    return {'name': 'intake', 'dir': DIR, 'budget': (1500, 3000),
            'bones': [('grate', piv, (piv[0], piv[1], piv[2] + 0.3), 'root')],
            'parts': [('intake_body', mb, None, 'root'), ('grate', gr, piv, 'grate')],
            'empties': em, 'actions': {'work': (work, W.LOOP, True), 'idle': IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0)}}


def dock():
    mb = K.MB()
    W.plinth(mb, -2, 2, -1, 1)
    wy0, wy1 = -0.95, -0.65
    wc = (wy0 + wy1) / 2
    W.panel_box(mb, (-1.6, wc, 1.75), (0.7, 0.3, 3.3), axis_faces=('+Y',))
    W.panel_box(mb, (1.6, wc, 1.75), (0.7, 0.3, 3.3), axis_faces=('+Y',))
    W.panel_box(mb, (0, wc, 3.05), (2.5, 0.3, 0.7), axis_faces=('+Y',))
    box(mb, (0, wy0 + 0.02, 1.35), (2.5, 0.04, 2.5), 'blech_dark', bevel=0)
    for x in (-1.25, 1.25):
        box(mb, (x, wy1 + 0.04, 1.4), (0.1, 0.1, 2.6), 'orange', bevel=0)
    W.cylinder(mb, (-1.3, wy1 + 0.18, 2.6), (1.3, wy1 + 0.18, 2.6), 0.2, 8, 'blech', 4, cap_name='orange')
    box(mb, (0, 0.15, 3.45), (3.9, 1.7, 0.12), 'blech_light', bevel=0)
    box(mb, (0, 0.97, 3.35), (3.9, 0.06, 0.28), 'orange', bevel=0)
    for x in (-1.85, 1.85):
        W.beam(mb, (x, wy1, 2.9), (x, 0.9, 3.38), 0.08, 0.08, 'blech_dark')
    for x in (-0.9, 0.9):
        box(mb, (x, 0.3, 3.36), (0.5, 0.2, 0.06), 'light', bevel=0, emit=True)
    box(mb, (0, 0.15, 0.6), (3.6, 1.6, 1.0), 'concrete', 3, bevel=0)
    box(mb, (0, 0.15, 1.12), (3.6, 1.6, 0.04), 'steel', 2, bevel=0)
    W.hazard_bar(mb, (0, 0.92, 1.12), (3.6, 0.06, 0.05), 'X', n=18)
    for x in (-1.3, 1.3):
        box(mb, (x, 0.93, 0.75), (0.4, 0.14, 0.45), 'rubber', bevel=0)
        for z in (0.62, 0.88):
            box(mb, (x, 0.995, z), (0.36, 0.01, 0.04), 'black', bevel=0)
    W.lamp(mb, (1.75, 0.9, 3.52))
    control_panel(mb, -1.6, 0.45, '+Y', h=0.2)
    box(mb, (-1.6, 0.45, 0.65), (0.2, 0.2, 1.1), 'concrete', 3, bevel=0)
    W.port(mb, (-1.0, -1.0, Z), '-Y', 0.9, 0.7)
    # Torabdichtung (Gummipolster oben und seitlich), Ampel, Anfahrschutz, Treppe, Palette mit Kartons
    box(mb, (0, wy1 + 0.2, 2.85), (2.9, 0.4, 0.3), 'rubber', bevel=0)
    for x in (-1.4, 1.4):
        box(mb, (x, wy1 + 0.2, 1.65), (0.2, 0.4, 2.1), 'rubber', bevel=0)
        for z in (1.0, 1.8, 2.5):
            box(mb, (x, wy1 + 0.41, z), (0.21, 0.02, 0.08), 'signal', 4, bevel=0)
    for k, col in enumerate(('red', 'green')):
        W.lathe(mb, W.axis_M((1.6, wy1, 2.3 - k * 0.22), (0, 1, 0)), [(0, 0), (0.08, 0), (0.08, 0.05), (0, 0.06)], 8,
                [C('black'), C('black'), C(col, emit=True)])
    box(mb, (1.6, wy1 - 0.02, 2.19), (0.24, 0.04, 0.5), 'black', bevel=0)
    for x in (-1.75, 1.75):
        W.cylinder(mb, (x, 0.75, 1.14), (x, 0.75, 1.9), 0.06, 8, 'signal', 4, cap_name='black')
        for z in (1.35, 1.65):
            W.lathe(mb, (x, 0.75, z), [(0.062, 0), (0.062, 0.1)], 8, C('black'))
    # Palette mit Kartons auf dem Podest
    box(mb, (0.95, 0.0, 1.2), (0.8, 0.6, 0.12), 'wood', 2, bevel=0)
    for i, (dx, dy, dz) in enumerate(((-0.2, -0.12, 0), (0.2, -0.12, 0), (-0.2, 0.15, 0), (0.2, 0.15, 0),
                                      (0.0, 0.0, 0.3))):
        box(mb, (0.95 + dx, dy, 1.41 + dz), (0.38, 0.26, 0.3), 'cardboard', 3, bevel=0)
        box(mb, (0.95 + dx, dy, 1.41 + dz + 0.151), (0.38, 0.05, 0.002), 'cardboard_dark', bevel=0)
    # Wandleuchten + Sicken auf der Rueckseite
    for x in (-1.6, 1.6):
        box(mb, (x, wy0 - 0.02, 1.75), (0.04, 0.02, 3.0), 'blech_dark', bevel=0)
    lv = K.MB()
    box(lv, (0, 0.55, 1.15), (1.8, 0.7, 0.05), 'steel', 4, bevel=0)
    for k in range(7):
        box(lv, (-0.75 + k * 0.25, 0.55, 1.18), (0.03, 0.66, 0.012), 'steel', 2, bevel=0)
    W.hazard_bar(lv, (0, 0.91, 1.15), (1.8, 0.04, 0.06), 'X', n=10)
    door = K.MB()
    top = 2.45
    for k in range(10):
        z = 0.12 + (top - 0.12) * (k + 0.5) / 10
        box(door, (0, wy1 + 0.1, z), (2.4, 0.05, (top - 0.12) / 10 * 0.95), 'blech_light', 3 + k % 2, bevel=0)
    box(door, (0, wy1 + 0.13, 0.16), (2.4, 0.05, 0.08), 'rubber', bevel=0)
    for x in (-0.6, 0.6):
        box(door, (x, wy1 + 0.135, 1.0), (0.3, 0.02, 0.15), 'glass_dark', bevel=0)
    dp = (0, wy1 + 0.1, top)
    lp = (0, 0.2, 1.15)

    def work(t):
        # Tor faehrt in 0,5 s hoch, Ladebruecke senkt sich, Rest der Schleife offen
        u = W.smooth(min(1.0, t * 4))
        return {'roll_door': {'scale': (1, 1 - 0.93 * u, 1)}, 'leveler': {'rot': (0, -0.12 * u, 0)}}

    def opened(t):
        return {'roll_door': {'scale': (1, 0.07, 1)}, 'leveler': {'rot': (0, -0.12, 0)}}
    return {'name': 'dock', 'dir': DIR, 'budget': (1500, 3000),
            'bones': [('roll_door', dp, (0, dp[1], top - 0.5), 'root'),
                      ('leveler', lp, (0.3, 0.2, 1.15), 'root')],
            'parts': [('dock_body', mb, None, 'root'), ('roll_door', door, dp, 'roll_door'),
                      ('leveler', lv, lp, 'leveler')],
            'empties': [('in', (-1.0, -1.0, Z)), ('truck', (0, 1.0, 1.15))],
            'actions': {'work': (work, W.LOOP, False), 'idle': IDLE, 'open': (opened, W.LOOP, True)},
            'footprint': (-2, 2, -1, 1), 'view': {'human': (2.6, 0)}}


# ------------------------------------------------------------------ Bearbeitungsmaschinen (2 x 2 Felder)

def left_inlet(mb, kind):
    """Zweiter Eingang LINKS HINTEN (Empty in_2 bei (-2, -1, 0.8)): Klappe/Schacht + Trichter obendrauf.
    kind: 'glue' (Leimtrichter mit Tropfen-Symbol), 'feed' (Zutaten-Schacht), 'chips' (Spaene-Trichter)."""
    p = (-2.0, -1.0, Z)
    W.port(mb, p, '-X', 0.8, 0.6, chute=0.45)
    # Trichter ueber dem Schacht (umgekehrter Kegelstumpf, 6-eckig) auf zwei Stuetzen
    col = {'glue': 'ochre', 'feed': 'blech', 'chips': 'blech'}[kind]
    hx, hy = -1.5, -1.0
    W.lathe(mb, (hx, hy, 0), [(0, 1.18), (0.14, 1.18), (0.42, 1.75), (0.46, 1.8), (0.38, 1.8), (0.1, 1.24),
                              (0, 1.24)], 6, [C('blech_dark'), C(col, 3), C('orange'), C('orange', 4),
                                               C('black'), C('black')])
    W.pipe(mb, [(hx, hy, 1.2), (hx, hy, Z + 0.32)], 0.1, 'blech', 3, sides=6, cap=False)
    for dy in (-0.3, 0.3):
        box(mb, (hx, hy + dy, 0.75), (0.06, 0.06, 1.3), 'steel', 2, bevel=0)
    if kind == 'glue':
        # Leimtopf-Symbol: ockerfarbener Tropfen auf weisser Plakette am Trichter (nach -X)
        box(mb, (-2.0 + 0.04, hy, 1.45), (0.03, 0.42, 0.5), 'white', 4, bevel=0)
        drop = []
        for k in range(10):
            a = math.pi * k / 9
            drop.append((-1.978, hy + math.cos(a) * 0.13, 1.36 - math.sin(a) * 0.13))
        drop.append((-1.978, hy, 1.66))
        W.prism(mb, drop, (-0.012, 0, 0), 'ochre', 3)
        W.lathe(mb, W.axis_M((hx, hy, 1.82), (0, 0, 1)), [(0.3, 0), (0.3, 0.04)], 6, C('ochre', 5))
    elif kind == 'chips':
        for k in range(5):
            K.add_shape(mb, K.OCTA, (hx - 0.15 + 0.08 * k, hy + (0.1 if k % 2 else -0.1), 1.78),
                        (0.09, 0.07, 0.04), None, lambda n: C('chips'), smooth=False, rot=k)
    else:
        # Zutaten: je ein Haeufchen Asche, Kohle und ein Setzling im Trichterrand
        K.add_shape(mb, K.OCTA, (hx - 0.12, hy - 0.12, 1.75), (0.12, 0.12, 0.06), None, lambda n: C('ash'),
                    smooth=False)
        K.add_shape(mb, K.OCTA, (hx + 0.12, hy - 0.05, 1.76), (0.1, 0.1, 0.07), None, lambda n: C('coal'),
                    smooth=False)
        W.cylinder(mb, (hx, hy + 0.18, 1.72), (hx, hy + 0.18, 1.95), 0.015, 4, 'green', 2)
        K.add_shape(mb, K.OCTA, (hx, hy + 0.18, 1.97), (0.06, 0.06, 0.04), None, lambda n: C('green', 4),
                    smooth=False)
    return [('in_2', p)]


def blade_mb(c, r, teeth=32, th=0.03):
    """Kreissaegeblatt in der YZ-Ebene (Achse X) mit Zaehnen, Nabe und Flansch."""
    mb = K.MB()
    c = Vector(c)
    poly = []
    for k in range(teeth):
        a0 = TAU * k / teeth
        a1 = TAU * (k + 0.6) / teeth
        poly.append(c + Vector((0, math.cos(a0) * r * 0.9, math.sin(a0) * r * 0.9)))
        poly.append(c + Vector((0, math.cos(a1) * r, math.sin(a1) * r)))
    W.prism(mb, [p - Vector((th / 2, 0, 0)) for p in poly], (th, 0, 0), 'steel', 5)
    W.cylinder(mb, c - Vector((0.05, 0, 0)), c + Vector((0.05, 0, 0)), r * 0.25, 8, 'orange')
    W.cylinder(mb, c - Vector((0.09, 0, 0)), c + Vector((0.09, 0, 0)), r * 0.08, 6, 'steel', 2)
    # Dehnungsschlitze als dunkle Striche auf beiden Seiten
    for k in range(4):
        a = TAU * k / 4 + 0.3
        p = c + Vector((0, math.cos(a), math.sin(a))) * r * 0.62
        for s in (-1, 1):
            Mx = K.frame_matrix(p + Vector((s * (th / 2 + 0.002), 0, 0)), Vector((0, -math.sin(a), math.cos(a))),
                                (1, 0, 0))
            KK.box_m(mb, Mx, (0.004, r * 0.25, 0.012), 'black', bevel=0)
    return mb


def sawmill():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    em = ports(mb, 2, 2)
    posts_roof(mb, -1.95, 1.95, -1.95, 1.95, 3.6, 3.2)
    # Schild "SÄGEWERK" an der Traufe vorn
    W.sign(mb, 'SÄGEWERK', (0.4, 1.96, 3.42), 0.26, '+Y', bg='white', fg=('navy', 3), border='orange')
    # Rueckwand halbhoch mit Eingang
    W.panel_box(mb, (0.45, -1.9, 1.0), (2.9, 0.1, 1.8), axis_faces=('+Y', '-Y'))
    box(mb, (-1.0, -1.9, 1.5), (1.1, 0.1, 0.8), 'blech', bevel=0)
    # Saegetisch entlang der Linie x = -1
    box(mb, (-1.0, 0.0, Z - 0.05), (1.0, 3.7, 0.1), 'steel', 3, bevel=0)
    box(mb, (-1.0, 0.0, Z - 0.002), (0.06, 1.5, 0.01), 'black', bevel=0)   # Schlitz
    for x in (-1.45, -0.55):
        for y in (-1.6, -0.6, 0.6, 1.6):
            box(mb, (x, y, (Z - 0.1) / 2 + 0.05), (0.08, 0.08, Z - 0.2), 'blech_dark', bevel=0)
    for y in (-1.55, -1.25, -0.95, 0.95, 1.25, 1.55):
        W.cylinder(mb, (-1.45, y, Z + 0.01), (-0.55, y, Z + 0.01), 0.04, 6, 'roller', cap=False)
    floor_hazard(mb, -1.6, -0.4, -0.9, 0.9)
    # Saegeschutz: Spaltkeil + Haube (orange) an Schwenkarm
    for dy, dz in ((0, 1.55),):
        box(mb, (-1.0, 0.0, dz), (0.24, 1.5, 0.16), 'orange', bevel=0)
        W.hazard_bar(mb, (-1.0, 0.0, dz - 0.09), (0.25, 1.5, 0.02), 'Y', n=10)
    for y in (-0.7, 0.7):
        box(mb, (-1.0, y, 1.2), (0.2, 0.06, 0.6), 'orange', 2, bevel=0)
    W.beam(mb, (-1.0, 0, 1.63), (0.3, 0, 2.2), 0.12, 0.12, 'blech_dark')
    box(mb, (0.35, 0, 1.35), (0.18, 0.18, 2.5), 'blech_dark', bevel=0)
    # Antrieb unter dem Tisch: Motor + Keilriemen
    motor(mb, (-0.2, 0.0, 0.42), (0.5, 0.0, 0.42), 0.2)
    W.beam(mb, (-0.25, 0, 0.42), (-0.95, 0, Z), 0.06, 0.08, 'black', x_hint=(1, 0, 0))
    # Stamm im Einlauf (berindet) und Bretter im Auslauf
    log_mb(mb, (-1.0, -1.75, Z + 0.24), (-1.0, -0.45, Z + 0.24), 0.23)
    for k in range(3):
        box(mb, (-1.15 + k * 0.15, 1.1, Z + 0.07), (0.12, 1.2, 0.12), 'wood_light', 3 + k % 2, bevel=0)
    # Spaene: Absaugrohr -> Zyklon -> Rutsche rechts zum Nebenausgang
    W.pipe(mb, [(-0.6, 0.2, 1.3), (-0.2, 0.2, 2.6), (1.25, 0.6, 2.6), (1.25, 0.6, 2.25)], 0.12, 'blech', 3, sides=8)
    W.lathe(mb, (1.25, 0.6, 0), [(0, 1.55), (0.12, 1.55), (0.3, 1.9), (0.3, 2.3), (0.36, 2.32), (0.36, 2.4),
                                  (0, 2.4)], 8, [C('blech', 2), C('blech'), C('blech', 4), C('orange'), C('orange'),
                                                 C('blech', 4)])
    for x, y in ((1.0, 0.35), (1.5, 0.35), (1.0, 0.85), (1.5, 0.85)):
        box(mb, (x, y, 1.0), (0.06, 0.06, 1.8), 'steel', 2, bevel=0)
    # Rutsche (schraeg, offen nach oben) vom Zyklon zum Ausgang x = 2, y = +1
    a, b = Vector((1.25, 0.75, 1.45)), Vector((1.8, 1.0, Z + 0.15))
    d = b - a
    Mx = K.frame_matrix((a + b) / 2, d, (0, 1, 0))
    KK.box_m(mb, Mx, (0.6, d.length, 0.04), 'steel', 4, bevel=0, offset=(0, 0, -0.1))
    for s in (-1, 1):
        KK.box_m(mb, Mx, (0.04, d.length, 0.22), 'orange', bevel=0, offset=(s * 0.3, 0, 0))
    for k in range(5):
        p = a.lerp(b, 0.15 + k * 0.17)
        K.add_shape(mb, K.OCTA, (p.x, p.y + 0.0, p.z - 0.02), (0.09, 0.07, 0.04), None,
                    lambda n: C('chips'), smooth=False)
    K.add_shape(mb, K.ico(1), (1.55, 1.55, 0.18), (0.4, 0.3, 0.14), None, lambda n: C('chips'), smooth=False)
    control_panel(mb, 0.0, 1.55, '+Y')
    W.lamp(mb, (-1.87, 1.87, 3.25))
    # Saegeblatt
    piv = (-1.0, 0.0, Z - 0.05)
    blade = blade_mb(piv, 0.62)
    return {'name': 'sawmill', 'dir': DIR, 'budget': (1500, 3000),
            'bones': [('saw', piv, (piv[0] + 0.3, piv[1], piv[2]), 'root')],
            'parts': [('sawmill_body', mb, None, 'root'), ('saw_blade', blade, piv, 'saw')],
            'empties': em, 'actions': {'work': (spin('saw', -6), W.LOOP, True), 'idle': IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0)}}


def chair_mb(mb, x, y, z, s=1.0, rot=0.0, col='wood_light'):
    """Stuhl-Silhouette: Sitz, vier Beine, Lehne mit drei Sprossen."""
    M = Matrix.Translation((x, y, z)) @ Matrix.Rotation(rot, 4, 'Z') @ Matrix.Scale(s, 4)
    KK.box_m(mb, M, (0.45, 0.45, 0.05), col, 4, bevel=0, offset=(0, 0, 0.45))
    for sx in (-1, 1):
        for sy in (-1, 1):
            KK.box_m(mb, M, (0.05, 0.05, 0.43), col, 2, bevel=0, offset=(sx * 0.19, sy * 0.19, 0.215))
        KK.box_m(mb, M, (0.05, 0.05, 0.5), col, 3, bevel=0, offset=(sx * 0.19, -0.2, 0.72))
    KK.box_m(mb, M, (0.43, 0.05, 0.1), col, 3, bevel=0, offset=(0, -0.2, 0.92))
    for k in range(3):
        KK.box_m(mb, M, (0.04, 0.03, 0.3), col, 2, bevel=0, offset=(-0.1 + k * 0.1, -0.2, 0.71))


def carpentry():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    em = ports(mb, 2, 2)
    em += left_inlet(mb, 'glue')
    posts_roof(mb, -1.95, 1.95, -1.95, 1.95, 3.3, 3.0, roof='blech')
    # Rueckwand voll, rechte Wand mit Fensterband
    W.panel_box(mb, (0.45, -1.9, 1.7), (2.9, 0.1, 3.2), axis_faces=('+Y', '-Y'))
    box(mb, (-1.0, -1.9, 2.25), (1.1, 0.1, 2.1), 'blech', bevel=0)
    box(mb, (1.9, -0.6, 1.0), (0.1, 2.5, 1.8), 'blech', bevel=0)
    box(mb, (1.9, -0.6, 2.3), (0.08, 2.5, 0.6), 'glass', bevel=0)
    for y in (-1.8, -0.6, 0.6):
        box(mb, (1.9, y, 2.3), (0.1, 0.06, 0.62), 'blech_dark', bevel=0)
    # Hobelmaschine an der Linie x = -1
    box(mb, (-1.0, -1.2, 0.55), (0.9, 0.9, 0.9), 'blech', bevel=0)
    box(mb, (-1.0, -1.2, 1.03), (1.0, 1.0, 0.06), 'steel', 4, bevel=0)
    box(mb, (-1.0, -1.2, 1.2), (0.95, 0.35, 0.28), 'orange', bevel=0)
    W.hazard_bar(mb, (-1.0, -1.02, 1.2), (0.96, 0.02, 0.08), 'X', n=8)
    box(mb, (-0.5, -1.2, 0.75), (0.1, 0.3, 0.3), 'red', bevel=0, emit=True)
    # Werkbank (Holzplatte) mit Schraubstock und Werkzeug
    box(mb, (-1.0, 0.3, Z + 0.07), (1.1, 1.3, 0.08), 'wood_light', 4, bevel=0)
    for x in (-1.45, -0.55):
        for y in (-0.25, 0.85):
            box(mb, (x, y, (Z + 0.03) / 2 + 0.05), (0.08, 0.08, Z - 0.07), 'wood', 3, bevel=0)
    box(mb, (-1.0, 0.3, 0.3), (1.0, 1.2, 0.04), 'wood', 2, bevel=0)
    box(mb, (-0.48, 0.0, Z + 0.17), (0.12, 0.2, 0.12), 'blech_dark', bevel=0)
    box(mb, (-1.3, 0.6, Z + 0.13), (0.3, 0.05, 0.04), 'orange', bevel=0)     # Hammergriff
    box(mb, (-1.17, 0.6, Z + 0.14), (0.05, 0.12, 0.06), 'steel', 2, bevel=0)
    # Halbfertiges Stuhlteil auf der Bank
    box(mb, (-1.0, 0.25, Z + 0.135), (0.45, 0.45, 0.05), 'wood_light', 5, bevel=0)
    # Fertiger Stuhl auf Palette im Auslauf
    box(mb, (-1.0, 1.4, 0.16), (0.9, 0.7, 0.12), 'wood', 2, bevel=0)
    chair_mb(mb, -1.0, 1.4, 0.22, 1.0)
    # Bretterstapel hinten rechts, Spaeneabsaugung
    plank_stack(mb, 1.1, -1.25, 0.1, nx=3, nz=5, L=1.0, axis='Y')
    box(mb, (1.1, -1.25, 0.11), (0.8, 1.1, 0.04), 'wood_dark', 3, bevel=0)
    W.pipe(mb, [(-1.0, -1.2, 1.35), (-1.0, -1.2, 2.7), (1.4, -0.4, 2.7), (1.4, 0.7, 2.7), (1.4, 0.7, 1.4)],
           0.1, 'blech', 3, sides=6)
    W.lathe(mb, (1.4, 0.7, 0), [(0, 0.1), (0.35, 0.1), (0.35, 1.3), (0.2, 1.45), (0, 1.45)], 8,
            [C('blech', 2), C('turq'), C('blech', 4), C('blech', 4)])
    control_panel(mb, 0.0, 1.55, '+Y')
    W.lamp(mb, (-1.87, 1.87, 3.05))
    # Roboterarm (eigenes Objekt "arm"), Sockel fest
    W.cylinder(mb, (0.3, 0.0, 0.1), (0.3, 0.0, 0.5), 0.3, 10, 'blech_dark')
    W.hazard_bar(mb, (0.3, 0.0, 0.105), (0.9, 0.9, 0.01), 'X', n=8)
    arm = K.MB()
    bx, by, bz = 0.3, 0.0, 0.5
    W.cylinder(arm, (bx, by, bz), (bx, by, bz + 0.25), 0.25, 10, 'orange')
    W.cylinder(arm, (bx - 0.18, by, bz + 0.45), (bx + 0.18, by, bz + 0.45), 0.13, 8, 'orange', 2)
    p0 = Vector((bx, by, bz + 0.45))
    p1 = p0 + Vector((-0.55, 0.15, 0.75))
    p2 = p1 + Vector((-0.65, 0.1, -0.35))
    W.beam(arm, p0, p1, 0.16, 0.2, 'orange', 3, x_hint=(0, 1, 0))
    W.cylinder(arm, p1 - Vector((0, 0.13, 0)), p1 + Vector((0, 0.13, 0)), 0.11, 8, 'blech_dark')
    W.beam(arm, p1, p2, 0.12, 0.14, 'orange', 4, x_hint=(0, 1, 0))
    W.cylinder(arm, p2, p2 + Vector((0, 0, -0.18)), 0.07, 8, 'blech_dark')
    for s in (-1, 1):
        box(arm, (p2.x + s * 0.06, p2.y, p2.z - 0.27), (0.03, 0.08, 0.14), 'steel', 2, bevel=0)
    box(arm, (bx, by - 0.24, bz + 0.12), (0.2, 0.04, 0.1), 'signal', 4, bevel=0)
    piv = (bx, by, bz)

    def work(t):
        a = 0.75 * math.sin(TAU * t)
        return {'arm': {'rot': (0, a, 0)}, 'planer': {'rot': (0, TAU * 4 * t, 0)}}
    planer = K.MB()
    pp = (-1.0, -1.2, 1.07)
    W.cylinder(planer, (pp[0] - 0.4, pp[1], pp[2]), (pp[0] + 0.4, pp[1], pp[2]), 0.07, 6, 'roller', cap_name='steel')
    return {'name': 'carpentry', 'dir': DIR, 'budget': (1500, 3000),
            'bones': [('arm', piv, (bx, by, bz + 0.3), 'root'), ('planer', pp, (pp[0] + 0.3, pp[1], pp[2]), 'root')],
            'parts': [('carpentry_body', mb, None, 'root'), ('arm', arm, piv, 'arm'),
                      ('planer_roller', planer, pp, 'planer')],
            'empties': em, 'actions': {'work': (work, W.LOOP, True), 'idle': IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0)}}


def paint():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    em = ports(mb, 2, 2, chute=0.0)
    x0, x1, y0, y1, h = -1.9, 1.5, -1.9, 1.9, 2.8
    # Kabine: Waende einzeln (Front mit Sichtfenster-Oeffnung), Dach
    W.panel_box(mb, ((x0 + x1) / 2, y0 + 0.05, h / 2 + 0.1), (x1 - x0, 0.1, h), axis_faces=('-Y',))
    W.panel_box(mb, (x0 + 0.05, 0, h / 2 + 0.1), (0.1, y1 - y0, h), axis_faces=('-X',))
    W.panel_box(mb, (x1 - 0.05, 0, h / 2 + 0.1), (0.1, y1 - y0, h), axis_faces=('+X',))
    # Front: um das Fenster (x 0.0..1.3, z 1.0..2.1) herum
    fy = y1 - 0.05
    box(mb, (-0.95, fy, h / 2 + 0.1), (1.9, 0.1, h), 'blech', bevel=0)
    box(mb, (0.65, fy, 0.55), (1.3, 0.1, 0.9), 'blech', bevel=0)
    box(mb, (0.65, fy, 2.5), (1.3, 0.1, 0.8), 'blech', bevel=0)
    box(mb, (1.4, fy, h / 2 + 0.1), (0.2, 0.1, h), 'blech', bevel=0)
    for z in (1.0, 2.1):
        box(mb, (0.65, fy + 0.04, z), (1.44, 0.06, 0.07), 'orange', bevel=0)
    for x in (-0.03, 0.65, 1.33):
        box(mb, (x, fy + 0.04, 1.55), (0.07, 0.06, 1.17), 'orange', bevel=0)
    box(mb, (0.65, fy - 0.3, 1.0), (1.3, 0.5, 0.04), 'blech_dark', bevel=0)   # Fensterbank innen
    # Innenraum dunkel (Rueckseite der Front-/Seitenwaende sieht man durchs Fenster)
    box(mb, ((x0 + x1) / 2, 0, 0.12), (x1 - x0 - 0.2, y1 - y0 - 0.2, 0.02), 'blech_dark', bevel=0)
    # Dach + Filterkaesten + Abluft
    box(mb, ((x0 + x1) / 2, 0, h + 0.15), (x1 - x0 + 0.1, y1 - y0 + 0.02, 0.1), 'blech_light', bevel=0)
    for x in (-1.2, 0.4):
        box(mb, (x, -0.8, h + 0.45), (0.9, 1.2, 0.5), 'blech', bevel=0)
        for k in range(4):
            box(mb, (x - 0.3 + k * 0.2, -0.19, h + 0.45), (0.1, 0.02, 0.4), 'blech_dark', bevel=0)
    W.cylinder(mb, (1.0, 0.9, h + 0.2), (1.0, 0.9, h + 1.3), 0.22, 8, 'blech', 4, cap=False)
    W.cylinder(mb, (1.0, 0.9, h + 1.3), (1.0, 0.9, h + 1.4), 0.3, 8, 'orange')
    # Schild "EDELHOLZ" ueber dem Fenster
    W.sign(mb, 'EDELHOLZ', (-0.3, y1 + 0.0, 2.55), 0.22, '+Y', bg='white', fg=('lacquer_shine',), border='gold')
    # Tuer rechts (y -1.4..-0.5), Dose "EDEL-BEIZE" daneben
    box(mb, (x1 + 0.01, -0.95, 1.1), (0.04, 0.9, 2.0), 'blech_light', bevel=0)
    box(mb, (x1 + 0.04, -0.6, 1.1), (0.04, 0.04, 0.2), 'steel', 2, bevel=0)
    box(mb, (x1 + 0.02, -0.95, 1.7), (0.03, 0.4, 0.3), 'glass_dark', bevel=0)
    box(mb, (x1 + 0.25, -0.95, 0.12), (0.5, 1.0, 0.04), 'steel', 2, bevel=0)   # Gitterrost vor der Tuer
    cx, cy = 1.75, -0.2
    W.lathe(mb, (cx, cy, 0.1), [(0, 0), (0.17, 0), (0.17, 0.36), (0.155, 0.38), (0, 0.38)], 10,
            [C('steel', 2), C('gold'), C('steel', 4), C('steel', 5)])
    box(mb, (cx, cy, 0.5), (0.02, 0.26, 0.02), 'steel', 2, bevel=0)  # Henkel
    KK.add_text_cyl(mb, 'EDEL-BEIZE', (cx, cy), 0.17, 0.27, 0.05, C('lacquer'), angle_center=math.radians(60))
    W.lathe(mb, (cx, cy, 0.1), [(0.171, 0.06), (0.171, 0.24)], 10, C('lacquer_shine'))
    # Innen: Bandrollen + lackiertes Moebel (Schrank-Silhouette) auf der Linie x = -1
    for y in (-1.4, -0.9, -0.4, 0.1, 0.6, 1.1):
        W.cylinder(mb, (-1.45, y, Z - 0.05), (-0.55, y, Z - 0.05), 0.05, 6, 'roller', cap=False)
    box(mb, (-1.5, 0, Z - 0.1), (0.06, 3.4, 0.12), 'blech_dark', bevel=0)
    box(mb, (-0.5, 0, Z - 0.1), (0.06, 3.4, 0.12), 'blech_dark', bevel=0)
    box(mb, (-1.0, 0.3, Z + 0.45), (0.6, 0.45, 0.9), 'lacquer', bevel=0)
    box(mb, (-1.0, 0.53, Z + 0.45), (0.02, 0.02, 0.8), 'black', bevel=0)
    for x in (1.0,):
        for k in range(2):
            W.cylinder(mb, (x - 0.3 + k * 0.45, 1.3, 0.1), (x - 0.3 + k * 0.45, 1.3, 0.75), 0.2, 8,
                       'lacquer' if k == 0 else 'gold', cap_name='steel')
    # Spruehduese an Laufschiene (Schiene fest, Wagen + Duese = "nozzle")
    box(mb, (-0.3, 0.3, 2.35), (2.6, 0.12, 0.12), 'steel', 3, bevel=0)
    W.pipe(mb, [(1.0, 0.3, 2.35), (1.35, 0.3, 2.35), (1.35, -0.2, 0.9)], 0.03, 'black', sides=4, cap=False)
    nz = K.MB()
    npx, npy, npz = -1.0, 0.3, 2.35
    box(nz, (npx, npy, npz - 0.1), (0.22, 0.2, 0.1), 'orange', bevel=0)
    box(nz, (npx, npy, npz - 0.4), (0.08, 0.08, 0.5), 'blech_dark', bevel=0)
    W.cylinder(nz, (npx, npy, npz - 0.65), (npx, npy - 0.05, npz - 0.82), 0.045, 6, 'steel', 4)
    W.lathe(nz, axis_M_spray(npx, npy - 0.05, npz - 0.82),
            [(0.02, 0), (0.16, 0.3), (0, 0.32)], 6, [C('lacquer_shine', emit=True), C('lacquer_shine', emit=True)])
    piv = (npx, npy, npz)

    def work(t):
        return {'nozzle': {'loc': (0, 0.55 + 0.55 * math.sin(TAU * t), 0)}}
    return {'name': 'paint', 'dir': DIR, 'budget': (1500, 3000),
            'bones': [('nozzle', piv, (npx + 0.3, npy, npz), 'root')],
            'parts': [('paint_body', mb, None, 'root'), ('nozzle', nz, piv, 'nozzle')],
            'empties': em, 'actions': {'work': (work, W.LOOP, True), 'idle': IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0), 'frame': 7}}


def axis_M_spray(x, y, z):
    return W.axis_M((x, y, z), (0, -0.25, -1))


def pulp():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    em = ports(mb, 2, 2)
    vx, vy = -0.9, -0.5
    # Bottich (Holzdauben-Optik: Stahlband), Stoffsuppe innen
    W.lathe(mb, (vx, vy, 0.1), [(0, 0), (0.9, 0), (0.95, 0.1), (0.95, 1.35), (1.02, 1.38), (1.02, 1.45),
                                 (0.9, 1.45), (0.9, 0.2), (0, 0.2)], 12,
            [C('blech_dark'), C('blech'), C('blech', 4), C('orange'), C('orange', 4), C('blech', 2),
             C('blech_dark'), C('blech_dark')])
    W.lathe(mb, (vx, vy, 0.1), [(0.9, 1.15), (0, 1.15)], 12, C('paper'))
    for z in (0.45, 0.9):
        W.lathe(mb, (vx, vy, z), [(0.955, 0), (0.955, 0.06)], 12, C('steel', 2))
    # Bruecke mit Getriebemotor ueber dem Bottich
    for s in (-1, 1):
        box(mb, (vx + s * 1.0, vy, 1.15), (0.12, 0.12, 2.1), 'blech_dark', bevel=0)
    box(mb, (vx, vy, 2.25), (2.1, 0.24, 0.16), 'orange', bevel=0)
    box(mb, (vx, vy, 2.48), (0.4, 0.35, 0.3), 'blech', bevel=0)
    motor(mb, (vx + 0.2, vy, 2.5), (vx + 0.6, vy, 2.5), 0.12)
    # Zulaufband von hinten (steigt zum Bottichrand)
    a, b = Vector((-1.0, -1.82, Z)), Vector((-1.0, -1.3, 1.6))
    d = b - a
    Mx = K.frame_matrix((a + b) / 2, d, (1, 0, 0))
    KK.box_m(mb, Mx, (0.8, d.length, 0.06), 'belt_rubber', bevel=0)
    for s in (-1, 1):
        KK.box_m(mb, Mx, (0.06, d.length, 0.2), 'blech', bevel=0, offset=(s * 0.43, 0, 0.04))
    # Langsieb vorn (x = -1, y 0.6..1.95): Siebtisch mit Papierbahn, Trockenzylinder
    box(mb, (-1.0, 1.15, Z - 0.08), (1.0, 1.4, 0.12), 'blech', bevel=0)
    box(mb, (-1.0, 1.15, Z - 0.01), (0.9, 1.4, 0.02), 'paper', bevel=0)
    for x in (-1.45, -0.55):
        for y in (0.6, 1.7):
            box(mb, (x, y, (Z - 0.14) / 2 + 0.05), (0.08, 0.08, Z - 0.24), 'blech_dark', bevel=0)
    W.pipe(mb, [(vx, vy + 0.9, 1.05), (vx, 0.6, Z + 0.05)], 0.08, 'blech', 3, sides=6, cap=False)
    # Dampfkessel rechts + Dampfrohr zum Schornstein
    W.cylinder(mb, (0.6, -0.2, 0.75), (1.6, -0.2, 0.75), 0.45, 10, 'blech', cap_name='blech_dark')
    for x in (0.75, 1.45):
        box(mb, (x, -0.2, 0.25), (0.2, 0.7, 0.3), 'blech_dark', bevel=0)
    W.lathe(mb, W.axis_M((1.1, 0.26, 0.95), (0, 1, 0)), [(0, 0), (0.09, 0), (0.09, 0.03), (0, 0.03)], 8,
            [C('steel', 5), C('steel', 4), C('white')])
    W.pipe(mb, [(1.1, -0.2, 1.2), (1.1, -0.2, 1.7), (vx + 0.6, -0.2, 1.7), (vx + 0.6, vy, 1.6)], 0.07,
           'steel', 4, sides=6)
    W.pipe(mb, [(1.4, -0.2, 1.2), (1.4, -0.2, 1.5), (1.4, -1.35, 1.5)], 0.09, 'steel', 3, sides=6)
    # Schornstein hinten rechts (7,5 m) mit Ringen
    cx, cy, H = 1.4, -1.4, 7.5
    W.cylinder(mb, (cx, cy, 0.1), (cx, cy, H), 0.3, 10, 'blech', 3, cap=False, r2=0.24)
    W.lathe(mb, (cx, cy, 0.1), [(0.45, 0), (0.45, 0.6), (0.3, 0.7)], 10, C('concrete', 3))
    for z, col in ((2.5, 'orange'), (5.0, 'orange'), (H - 0.35, 'black')):
        W.lathe(mb, (cx, cy, z), [(0.33 - z * 0.008, 0), (0.33 - z * 0.008, 0.25)], 10, C(col))
    W.lathe(mb, (cx, cy, H), [(0.24, 0), (0.3, 0), (0.3, 0.12), (0.18, 0.12), (0.18, -0.4)], 10,
            [C('black'), C('black'), C('soot'), C('soot')])
    for k in range(8):
        box(mb, (cx + 0.27, cy, 0.9 + k * 0.6), (0.04, 0.3, 0.03), 'steel', 2, bevel=0)   # Steigeisen
    # Schlamm-Ablauf rechts (Nebenausgang): Rinne mit brauner Bruehe
    box(mb, (1.6, 1.0, Z - 0.12), (0.7, 0.8, 0.12), 'blech', bevel=0)
    box(mb, (1.6, 1.0, Z - 0.05), (0.6, 0.7, 0.02), 'soil', bevel=0)
    W.pipe(mb, [(vx + 0.7, vy + 0.6, 0.4), (1.0, 1.0, 0.4), (1.3, 1.0, Z - 0.05)], 0.07, 'blech_dark', sides=6)
    control_panel(mb, 0.4, 1.6, '+Y')
    W.lamp(mb, (-1.0, vy, 2.33 + 0.0))
    st = K.MB()
    piv = (vx, vy, 1.3)
    W.cylinder(st, (vx, vy, 0.45), (vx, vy, 2.17), 0.05, 6, 'steel', 4)
    for k in range(3):
        a = TAU * k / 3
        d = Vector((math.cos(a), math.sin(a), 0))
        for z in (0.6, 1.05):
            Mx = K.frame_matrix(Vector((vx, vy, z)) + d * 0.4, d, (0, 0, 1))
            KK.box_m(st, Mx, (0.04, 0.7, 0.14), 'orange', 3 if z < 1 else 4, bevel=0)
    W.lathe(st, (vx, vy, 1.9), [(0.08, 0), (0.08, 0.1)], 8, C('orange'))
    dr = K.MB()
    dp = (-1.0, 1.55, Z + 0.25)
    W.cylinder(dr, (-1.45, 1.55, Z + 0.25), (-0.55, 1.55, Z + 0.25), 0.24, 10, 'steel', 4, cap_name='orange')
    return {'name': 'pulp', 'dir': DIR, 'budget': (1500, 3000),
            'bones': [('stirrer', piv, (vx, vy, 1.6), 'root'), ('dryer', dp, (-0.7, 1.55, Z + 0.25), 'root')],
            'parts': [('pulp_body', mb, None, 'root'), ('stirrer', st, piv, 'stirrer'), ('dryer', dr, dp, 'dryer')],
            'empties': em + [('smoke', (cx, cy, H + 0.12))],
            'actions': {'work': (combine(spin('stirrer', 1), spin('dryer', -3)), W.LOOP, True), 'idle': IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0), 'width': 10.5, 'center': (0, 0, 3.4)}}


def print_shop():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    em = ports(mb, 2, 2)
    em += left_inlet(mb, 'feed')
    posts_roof(mb, -1.95, 1.95, -1.95, 1.95, 3.2, 3.2, roof='blech_light')
    W.panel_box(mb, (0.45, -1.9, 1.0), (2.9, 0.1, 1.8), axis_faces=('+Y', '-Y'))
    box(mb, (-1.0, -1.9, 1.55), (1.1, 0.1, 0.7), 'blech', bevel=0)
    # Abwickelrolle (Papier) hinten
    for x in (-1.6, -0.4):
        box(mb, (x, -1.35, 0.6), (0.1, 0.25, 1.0), 'orange', bevel=0)
    W.cylinder(mb, (-1.55, -1.35, 0.95), (-0.45, -1.35, 0.95), 0.32, 10, 'paper', cap_name='doc')
    W.cylinder(mb, (-1.65, -1.35, 0.95), (-0.35, -1.35, 0.95), 0.05, 6, 'steel', 2)
    # Druckwerk: zwei Seitenrahmen
    for x in (-1.65, -0.35):
        W.prism(mb, [(x - 0.06, -1.0, 0.1), (x - 0.06, 0.6, 0.1), (x - 0.06, 0.6, 1.0), (x - 0.06, 0.2, 1.65),
                     (x - 0.06, -0.6, 1.65), (x - 0.06, -1.0, 1.1)], (0.12, 0, 0), 'blech', 3)
        box(mb, (x + (0.07 if x > -1 else -0.07), -0.2, 0.7), (0.02, 1.2, 0.1), 'orange', bevel=0)
    for x in (-1.65, -0.35):
        W.hazard_bar(mb, (x, -0.2, 0.15), (0.14, 1.5, 0.08), 'Y', n=10)
    # Farbwerk (Wannen oben)
    for y, col in ((-0.75, 'container_blue'), (0.35, 'seal_red')):
        box(mb, (-1.0, y, 1.55), (1.2, 0.25, 0.16), 'steel', 3, bevel=0)
        box(mb, (-1.0, y, 1.64), (1.1, 0.2, 0.02), col, bevel=0)
    # Papierbahn (duenne Streifen zwischen Rolle und Walzen)
    for a, b in (((-1.35, 0.97 - 0.32), (-0.9, 1.43 - 0.18)), ((-0.9, 1.25 + 0.18), (-0.4, 0.95 - 0.18)),
                 ((-0.4, 0.77 + 0.0), (0.1, 1.25 - 0.18)), ((0.1, 1.07), (0.75, Z + 0.15))):
        pa, pb = Vector((-1.0, a[0], a[1])), Vector((-1.0, b[0], b[1]))
        Mx = K.frame_matrix((pa + pb) / 2, pb - pa, (1, 0, 0))
        KK.box_m(mb, Mx, (1.0, (pb - pa).length, 0.01), 'paper', bevel=0)
    # Auslage mit Stapel Urkunden
    box(mb, (-1.0, 1.25, Z - 0.05), (1.0, 1.2, 0.1), 'steel', 4, bevel=0)
    for x in (-1.45, -0.55):
        for y in (0.75, 1.75):
            box(mb, (x, y, (Z - 0.1) / 2 + 0.05), (0.07, 0.07, Z - 0.2), 'blech_dark', bevel=0)
    for k in range(6):
        box(mb, (-1.0 + (k % 2) * 0.01, 1.3, Z + 0.015 + k * 0.025), (0.62, 0.45, 0.022), 'doc', 3, bevel=0)
    box(mb, (-1.0, 1.3, Z + 0.165), (0.12, 0.12, 0.01), 'seal_red', bevel=0)
    # Stempel-Portal ueber der Auslage
    for x in (-1.55, -0.45):
        box(mb, (x, 1.3, 1.35), (0.1, 0.12, 1.1), 'orange', bevel=0)
    box(mb, (-1.0, 1.3, 1.95), (1.25, 0.2, 0.14), 'orange', 4, bevel=0)
    box(mb, (-1.0, 1.3, 2.1), (0.3, 0.3, 0.2), 'blech_dark', bevel=0)
    # Farbfaesser + Leitstand rechts, Fehldruck-Tonne am Nebenausgang
    for i, (x, y, col) in enumerate(((0.7, -1.3, 'container_blue'), (1.25, -1.3, 'seal_red'),
                                     (0.7, -0.75, 'black'))):
        W.cylinder(mb, (x, y, 0.1), (x, y, 0.95), 0.25, 8, col, cap_name='steel')
    box(mb, (1.1, 0.2, 0.55), (0.9, 0.5, 0.9), 'blech', bevel=0)
    Mt = Matrix.Translation((1.1, 0.05, 1.12)) @ Matrix.Rotation(math.radians(180), 4, 'Z') @ \
        Matrix.Rotation(-0.35, 4, 'X')
    KK.box_m(mb, Mt, (0.8, 0.3, 0.06), 'blech_dark', bevel=0)
    KK.box_m(mb, Mt, (0.5, 0.02, 0.3), 'screen', bevel=0, offset=(0, 0.1, 0.2))
    KK.box_m(mb, Mt, (0.4, 0.021, 0.04), 'lcd', bevel=0, offset=(0, 0.111, 0.25), emit=True)
    W.lathe(mb, (1.5, 1.0, 0.1), [(0, 0), (0.3, 0), (0.33, 0.7), (0.3, 0.72), (0, 0.72)], 10,
            [C('blech_dark'), C('blech'), C('blech', 4), C('doc')])
    box(mb, (1.75, 1.0, Z - 0.05), (0.5, 0.6, 0.04), 'steel', 3, bevel=0)
    W.lamp(mb, (-1.87, 1.87, 3.25))
    # Etikett-Feld fuer die Zutat (eigenes Objekt, eigenes Material billboard_face -> Farbe im Spiel tauschen)
    box(mb, (-1.93, -0.35, 1.05), (0.06, 0.06, 0.95), 'steel', 2, bevel=0)
    box(mb, (-1.96, -0.35, 1.55), (0.03, 0.5, 0.36), 'blech_dark', bevel=0)
    zf = K.MB()
    box(zf, (-1.98, -0.35, 1.55), (0.012, 0.42, 0.28), 'white', 4, bevel=0, emit=2)
    parts = [('print_body', mb, None, 'root'), ('zutat_field', zf, (-1.98, -0.35, 1.55), 'root')]
    bones = []
    for k, (y, z) in enumerate(((-0.9, 1.25), (-0.4, 0.95), (0.1, 1.25))):
        n = 'roller_%d' % (k + 1)
        rb = K.MB()
        W.cylinder(rb, (-1.6, y, z), (-0.4, y, z), 0.18, 10, 'steel', 4 if k != 1 else 2, cap_name='orange')
        for xx in (-1.45, -0.55):
            W.cylinder(rb, (xx - 0.02, y, z), (xx + 0.02, y, z), 0.19, 10, 'orange', cap=False)
        bones.append((n, (-1.0, y, z), (-0.7, y, z), 'root'))
        parts.append((n, rb, (-1.0, y, z), n))
    sp = K.MB()
    spz = 1.85
    W.cylinder(sp, (-1.0, 1.3, spz), (-1.0, 1.3, spz - 0.5), 0.06, 6, 'steel', 4)
    box(sp, (-1.0, 1.3, spz - 0.55), (0.5, 0.4, 0.1), 'orange', bevel=0)
    box(sp, (-1.0, 1.3, spz - 0.63), (0.46, 0.36, 0.06), 'seal_red', bevel=0)
    bones.append(('stamp', (-1.0, 1.3, spz), (-1.0, 1.3, spz - 0.3), 'root'))
    parts.append(('stamp', sp, (-1.0, 1.3, spz), 'stamp'))

    def work(t):
        out = {'roller_1': {'rot': (0, -TAU * 3 * t, 0)}, 'roller_2': {'rot': (0, TAU * 3 * t, 0)},
               'roller_3': {'rot': (0, -TAU * 3 * t, 0)}}
        ph = (t * 2) % 1.0
        d = 0.42 * (W.smooth(ph / 0.3) if ph < 0.3 else (1 - W.smooth((ph - 0.4) / 0.3) if ph > 0.4 else 1.0))
        out['stamp'] = {'loc': (0, d, 0)}
        return out
    return {'name': 'print', 'dir': DIR, 'budget': (1500, 3000), 'bones': bones, 'parts': parts,
            'empties': em, 'actions': {'work': (work, W.LOOP, True), 'idle': IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0), 'frame': 8}}


def debarker():
    mb = K.MB()
    W.plinth(mb, -1, 1, -2, 2)
    em = ports(mb, 1, 2, w=0.8, side_y=1.0)
    DZ, R = 1.15, 0.72
    # Grundrahmen mit vier Laufrollen unter den Laufringen
    for x in (-0.75, 0.75):
        box(mb, (x, 0, 0.2), (0.14, 3.6, 0.2), 'blech_dark', bevel=0)
    for y in (-1.0, 1.0):
        box(mb, (0, y, 0.2), (1.6, 0.16, 0.2), 'blech_dark', bevel=0)
        for s in (-1, 1):
            p = Vector((s * 0.5, y, 0.45))
            W.cylinder(mb, p - Vector((0, 0.1, 0)), p + Vector((0, 0.1, 0)), 0.16, 8, 'steel', 2)
            box(mb, (s * 0.5, y, 0.3), (0.12, 0.26, 0.2), 'orange', bevel=0)
    # Einlauf-Schurre hinten (vom Eingang in die Trommel)
    a, b = Vector((0, -1.85, Z)), Vector((0, -1.5, DZ - 0.25))
    d = b - a
    Mx = K.frame_matrix((a + b) / 2, d, (1, 0, 0))
    KK.box_m(mb, Mx, (0.8, d.length, 0.04), 'steel', 4, bevel=0, offset=(0, 0, -0.1))
    for s in (-1, 1):
        KK.box_m(mb, Mx, (0.04, d.length, 0.4), 'blech', bevel=0, offset=(s * 0.42, 0, 0.05))
    # Auslauf-Schurre vorn
    a, b = Vector((0, 1.55, DZ - 0.3)), Vector((0, 1.95, Z))
    d = b - a
    Mx = K.frame_matrix((a + b) / 2, d, (1, 0, 0))
    KK.box_m(mb, Mx, (0.8, d.length, 0.04), 'steel', 4, bevel=0, offset=(0, 0, -0.1))
    # Rinden-Trichter unter der Trommel -> Auswurf rechts (x = 1, y = +1)
    box(mb, (0.15, 0.6, 0.45), (1.2, 1.6, 0.06), 'blech', 2, bevel=0)
    box(mb, (0.15, 0.6, 0.47), (1.1, 1.5, 0.02), 'bark', bevel=0)
    for k in range(9):
        K.add_shape(mb, K.OCTA, (-0.3 + (k % 3) * 0.3 + 0.3, 0.2 + (k // 3) * 0.35, 0.52),
                    (0.14, 0.08, 0.05), None, lambda n: C('bark_light'), smooth=False, rot=k * 0.7)
    a, b = Vector((0.5, 1.0, 0.75)), Vector((0.97, 1.0, Z + 0.1))
    box(mb, (0.72, 1.0, Z - 0.15), (0.5, 0.8, 0.06), 'steel', 3, bevel=0)
    # Antrieb: Motor mit Ritzel seitlich
    motor(mb, (0.55, -0.3, 0.55), (0.55, 0.3, 0.55), 0.17)
    box(mb, (0.55, 0, 0.32), (0.4, 0.7, 0.14), 'blech_dark', bevel=0)
    # Schutzhaube ueber der Trommelmitte (Warnfarbe)
    for s in (-1, 1):
        box(mb, (s * 0.85, -1.6, 1.0), (0.12, 0.12, 1.8), 'blech_dark', bevel=0)
    box(mb, (0, -1.6, 1.95), (1.85, 0.14, 0.14), 'orange', bevel=0)
    W.hazard_bar(mb, (0, -1.6, 2.06), (1.85, 0.15, 0.06), 'X', n=12)
    W.lamp(mb, (0.8, -1.6, 2.02))
    control_panel(mb, -0.75, 1.7, '+Y', h=0.9)
    # Trommel (eigenes Objekt "drum"): offener Zylinder mit Laufringen, Laengsrippen, Zahnkranz
    dr = K.MB()
    y0, y1 = -1.5, 1.5
    n = 12
    rings = W.lathe(dr, W.axis_M((0, y0, DZ), (0, 1, 0)), [(R, 0), (R, y1 - y0)], n, C('blech', 3))
    W.lathe(dr, W.axis_M((0, y1, DZ), (0, -1, 0)), [(R - 0.05, 0), (R - 0.05, y1 - y0)], n, C('black'))
    for yy in (y0, y1):
        W.lathe(dr, W.axis_M((0, yy, DZ), (0, 1, 0)), [(R - 0.05, 0), (R + 0.02, 0)] if yy == y0 else
                [(R + 0.02, 0), (R - 0.05, 0)], n, C('orange'))
    for yy in (-1.0, 1.0):
        W.lathe(dr, W.axis_M((0, yy - 0.1, DZ), (0, 1, 0)), [(R + 0.06, 0), (R + 0.06, 0.2)], n, C('steel', 4))
    W.lathe(dr, W.axis_M((0, -0.15, DZ), (0, 1, 0)), [(R + 0.1, 0), (R + 0.1, 0.3)], 24, C('blech_dark'))
    for k in range(n):
        a = TAU * (k + 0.5) / n
        p = Vector((math.cos(a) * (R + 0.02), 0, DZ + math.sin(a) * (R + 0.02)))
        Mx = K.frame_matrix(p, (0, 1, 0), (math.cos(a), 0, math.sin(a)))
        if k % 2 == 0:
            KK.box_m(dr, Mx, (0.04, 2.6, 0.05), 'blech_dark', bevel=0)
    # Staemme in der Trommel (sichtbar an den Enden)
    log_mb(dr, (-0.15, -1.3, DZ - 0.4), (-0.1, 1.2, DZ - 0.45), 0.18)
    log_mb(dr, (0.2, -1.2, DZ - 0.45), (0.15, 1.3, DZ - 0.4), 0.16, bark=False)
    piv = (0, 0, DZ)
    return {'name': 'debarker', 'dir': DIR, 'budget': (1500, 3000),
            'bones': [('drum', piv, (0, 0.3, DZ), 'root')],
            'parts': [('debarker_body', mb, None, 'root'), ('drum', dr, piv, 'drum')],
            'empties': em, 'actions': {'work': (spin('drum', 1), W.LOOP, True), 'idle': IDLE},
            'footprint': (-1, 1, -2, 2), 'view': {'human': (1.6, 0)}}


def pellet():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    em = ports(mb, 2, 2)
    em += left_inlet(mb, 'chips')
    sx, sy = 0.9, -0.85
    # Silo mit Kegelboden auf vier Beinen, Dachkegel, Leiter
    W.lathe(mb, (sx, sy, 0), [(0, 1.1), (0.18, 1.1), (0.95, 1.9), (0.95, 4.6), (1.0, 4.65), (0.3, 5.0),
                              (0, 5.05)], 12,
            [C('steel', 2), C('blech', 2), C('blech', 4), C('orange'), C('blech_light'), C('blech_light')])
    for k in range(4):
        a = TAU * k / 4 + math.pi / 4
        px, py = sx + math.cos(a) * 0.82, sy + math.sin(a) * 0.82
        box(mb, (px, py, 1.15), (0.12, 0.12, 2.1), 'blech_dark', bevel=0)
    for z in (2.6, 3.6):
        W.lathe(mb, (sx, sy, z), [(0.96, 0), (0.96, 0.06)], 12, C('blech_dark'))
    for k in range(9):
        box(mb, (sx + 0.98, sy, 2.0 + k * 0.3), (0.04, 0.36, 0.03), 'steel', 2, bevel=0)
    for s in (-1, 1):
        box(mb, (sx + 0.98, sy + s * 0.18, 3.25), (0.04, 0.04, 2.5), 'steel', 2, bevel=0)
    # "KLIMANEUTRAL*" auf dem Silo (nach vorn)
    KK.add_text_cyl(mb, 'KLIMANEUTRAL*', (sx, sy), 0.955, 3.0, 0.18, C('green', 2), angle_center=math.radians(105))
    W.lathe(mb, (sx, sy, 2.9), [(0.952, 0), (0.952, 0.38)], 12, C('white'))
    # Zufuehrung: Hammermuehle am Eingang + Steigrohr aufs Silo
    box(mb, (-1.0, -1.35, 0.7), (0.9, 0.8, 1.2), 'blech', bevel=0)
    box(mb, (-1.0, -1.35, 1.36), (0.7, 0.6, 0.12), 'orange', bevel=0)
    W.pipe(mb, [(-1.0, -1.35, 1.4), (-1.0, -1.35, 5.3), (sx, sy, 5.3), (sx, sy, 5.02)], 0.1, 'blech', 4, sides=6)
    # Presse (Gehaeuse, Matrize) an der Linie x = -1
    box(mb, (-1.0, 0.15, 0.6), (0.9, 0.9, 1.0), 'blech', bevel=0)
    W.cylinder(mb, (-1.0, 0.15, 1.1), (-1.0, 0.15, 1.3), 0.38, 10, 'steel', 3)
    for s in (-1, 1):
        box(mb, (-1.0 + s * 0.38, 0.15, 1.9), (0.1, 0.16, 1.6), 'orange', bevel=0)
    box(mb, (-1.0, 0.15, 2.75), (0.9, 0.3, 0.2), 'orange', 4, bevel=0)
    box(mb, (-1.0, 0.15, 3.0), (0.35, 0.35, 0.3), 'blech_dark', bevel=0)
    W.pipe(mb, [(sx, sy, 1.1), (sx, sy, 0.9), (-0.3, 0.15, 0.9), (-0.55, 0.15, 0.9)], 0.08, 'blech', 3, sides=6)
    W.hazard_bar(mb, (-1.0, 0.61, 0.6), (0.9, 0.02, 0.1), 'X', n=8)
    # Sackabfuellung vorn: Fuellstutzen, Sack auf Waage, Rollenbahn zum Ausgang
    box(mb, (-1.0, 1.25, 1.75), (0.5, 0.5, 0.3), 'blech', bevel=0)
    W.cylinder(mb, (-1.0, 1.25, 1.6), (-1.0, 1.25, 1.35), 0.1, 6, 'steel', 4)
    W.pipe(mb, [(-1.0, 0.6, 1.0), (-1.0, 1.0, 1.75)], 0.07, 'blech', 3, sides=6)
    box(mb, (-1.0, 1.45, Z - 0.05), (1.0, 1.0, 0.1), 'steel', 3, bevel=0)
    for y in (1.05, 1.35, 1.65):
        W.cylinder(mb, (-1.45, y, Z + 0.02), (-0.55, y, Z + 0.02), 0.04, 6, 'roller', cap=False)
    for x in (-1.45, -0.55):
        box(mb, (x, 1.45, (Z - 0.1) / 2 + 0.05), (0.07, 0.07, Z - 0.2), 'blech_dark', bevel=0)
    W.lathe(mb, (-1.0, 1.3, Z + 0.06), [(0, 0), (0.26, 0), (0.28, 0.2), (0.26, 0.45), (0.12, 0.55),
                                         (0.1, 0.62), (0, 0.62)], 8,
            [C('sack'), C('sack'), C('green', 3), C('sack'), C('sack'), C('sack')])
    # Waage-Display am Fuellstutzen
    box(mb, (-0.55, 1.25, 1.75), (0.14, 0.3, 0.2), 'screen', bevel=0)
    box(mb, (-0.475, 1.25, 1.77), (0.01, 0.2, 0.06), 'lcd', bevel=0, emit=True)
    # Zyklon (Staub) rechts vorn -> Nebenausgang
    W.lathe(mb, (1.3, 1.0, 0), [(0, 1.0), (0.08, 1.0), (0.35, 1.7), (0.35, 2.4), (0, 2.45)], 8,
            [C('blech', 2), C('blech'), C('blech', 4), C('blech', 4)])
    for x, y in ((1.05, 0.75), (1.55, 0.75), (1.05, 1.25), (1.55, 1.25)):
        box(mb, (x, y, 0.9), (0.06, 0.06, 1.6), 'steel', 2, bevel=0)
    W.pipe(mb, [(1.3, 1.0, 1.0), (1.3, 1.0, Z + 0.1), (1.75, 1.0, Z + 0.1)], 0.08, 'blech_dark', sides=6)
    W.pipe(mb, [(-0.55, 0.15, 0.95), (0.5, 0.6, 2.2), (1.3, 1.0, 2.2)], 0.07, 'blech', 3, sides=6)
    control_panel(mb, 0.2, 1.6, '+Y')
    W.lamp(mb, (-1.0, 0.15, 3.15))
    pr = K.MB()
    pz = 2.65
    W.cylinder(pr, (-1.0, 0.15, pz), (-1.0, 0.15, pz - 0.7), 0.08, 8, 'steel', 5)
    W.cylinder(pr, (-1.0, 0.15, pz - 0.7), (-1.0, 0.15, pz - 1.0), 0.3, 10, 'orange', cap_name='steel')
    W.hazard_bar(pr, (-1.0, 0.15 + 0.3, pz - 0.85), (0.4, 0.02, 0.1), 'X', n=4)
    piv = (-1.0, 0.15, pz)

    def work(t):
        ph = (t * 4) % 1.0
        d = 0.22 * (math.sin(math.pi * ph) ** 2)
        return {'press': {'loc': (0, d, 0)}}
    return {'name': 'pellet', 'dir': DIR, 'budget': (1500, 3000),
            'bones': [('press', piv, (-1.0, 0.15, pz - 0.3), 'root')],
            'parts': [('pellet_body', mb, None, 'root'), ('press', pr, piv, 'press')],
            'empties': em, 'actions': {'work': (work, W.LOOP, True), 'idle': IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0), 'width': 8.5, 'center': (0, 0, 2.4)}}


# ------------------------------------------------------------------ Fern-Varianten (<= 150 Dreiecke)

def _far(name, fp, items):
    """items: ('box', center, size, color) | ('cyl', a, b, r, sides, color) | ('cone', a, b, r, r2, sides, color)."""
    def build():
        mb = K.MB()
        for it in items:
            if it[0] == 'box':
                box(mb, it[1], it[2], it[3], 3 if len(it) < 5 else it[4], bevel=0)
            elif it[0] == 'cyl':
                W.cylinder(mb, it[1], it[2], it[3], it[4], it[5])
            elif it[0] == 'cone':
                W.cylinder(mb, it[1], it[2], it[3], it[5], it[6], r2=it[4])
        return {'name': name + '_far', 'dir': DIR, 'budget': (0, 150), 'parts': [(name + '_far', mb, None, None)],
                'footprint': fp, 'view': {'markers': False}}
    return build


F2 = (-2, 2, -2, 2)
P2 = ('box', (0, 0, 0.05), (3.9, 3.9, 0.1), 'concrete')
FAR = [
    _far('belt_straight', (-1, 1, -1, 1), [('box', (0, 0, 0.75), (1.2, 2.0, 0.12), 'belt_rubber'),
                                           ('box', (0, 0, 0.35), (1.0, 1.6, 0.6), 'blech_dark')]),
    _far('belt_curve', (-1, 1, -1, 1), [('box', (0.2, -0.2, 0.75), (1.4, 1.4, 0.12), 'belt_rubber'),
                                        ('box', (0.2, -0.2, 0.35), (1.0, 1.0, 0.6), 'blech_dark')]),
    _far('splitter', (-1, 1, -1, 1), [('box', (0, 0, 0.7), (1.1, 1.1, 0.2), 'blech'),
                                      ('box', (0, -0.75, 0.75), (1.1, 0.5, 0.12), 'belt_rubber'),
                                      ('box', (0, 0.2, 0.95), (0.1, 0.5, 0.3), 'orange')]),
    _far('bridge', (-1, 1, -1, 1), [('box', (0, 0, 0.75), (1.2, 2.0, 0.12), 'belt_rubber'),
                                    ('box', (0, 0, 1.75), (2.0, 1.2, 0.12), 'belt_rubber'),
                                    ('box', (-0.86, 0, 0.8), (0.1, 1.8, 1.6), 'blech_dark'),
                                    ('box', (0.86, 0, 0.8), (0.1, 1.8, 1.6), 'blech_dark')]),
    _far('intake', F2, [P2, ('cone', (0, -0.7, 1.0), (0, -0.7, 1.65), 0.5, 1.75, 4, 'blech_dark'),
                        ('box', (0, -1.8, 0.35), (3.8, 0.3, 0.5), 'signal'),
                        ('box', (0, 1.0, 0.7), (3.9, 1.1, 0.2), 'belt_rubber'),
                        ('box', (1.75, -1.35, 1.1), (0.15, 0.15, 2.2), 'blech')]),
    _far('dock', (-2, 2, -1, 1), [('box', (0, -0.8, 1.75), (3.9, 0.3, 3.3), 'blech'),
                                  ('box', (0, -0.6, 1.35), (2.4, 0.1, 2.4), 'blech_light'),
                                  ('box', (0, 0.15, 0.6), (3.6, 1.6, 1.0), 'concrete'),
                                  ('box', (0, 0.15, 3.45), (3.9, 1.7, 0.12), 'orange')]),
    _far('sawmill', F2, [P2, ('box', (0, 0, 3.4), (3.9, 3.9, 0.2), 'blech_light'),
                         ('box', (0, -1.9, 1.0), (3.9, 0.1, 1.8), 'blech'),
                         ('box', (-1.0, 0, 0.75), (1.0, 3.7, 0.1), 'steel'),
                         ('box', (-1.0, 0, 1.0), (0.05, 1.2, 0.9), 'steel', 5),
                         ('box', (1.25, 0.6, 1.8), (0.6, 0.6, 1.6), 'blech'),
                         ('box', (0, 1.9, 3.2), (3.9, 0.12, 0.3), 'orange')]),
    _far('carpentry', F2, [P2, ('box', (0, 0, 3.2), (3.9, 3.9, 0.2), 'blech'),
                           ('box', (0, -1.9, 1.7), (3.9, 0.1, 3.2), 'blech'),
                           ('box', (-1.0, -1.2, 0.6), (0.9, 0.9, 1.0), 'blech'),
                           ('box', (0.0, 0.0, 0.9), (0.6, 0.4, 1.4), 'orange'),
                           ('box', (1.1, -1.2, 0.3), (0.8, 1.1, 0.4), 'wood_light')]),
    _far('paint', F2, [P2, ('box', (-0.2, 0, 1.5), (3.4, 3.8, 2.8), 'blech'),
                       ('box', (-0.2, 0, 3.15), (3.5, 3.85, 0.1), 'blech_light'),
                       ('box', (0.65, 1.9, 1.55), (1.3, 0.04, 1.1), 'screen'),
                       ('box', (-0.3, 1.92, 2.55), (1.6, 0.04, 0.4), 'white'),
                       ('cyl', (1.0, 0.9, 2.9), (1.0, 0.9, 4.2), 0.25, 6, 'orange')]),
    _far('pulp', F2, [P2, ('cyl', (-0.95, -0.5, 0.1), (-0.95, -0.5, 1.55), 0.95, 8, 'blech'),
                      ('cyl', (1.4, -1.4, 0.1), (1.4, -1.4, 7.6), 0.3, 6, 'blech'),
                      ('box', (1.1, -0.2, 0.75), (1.0, 0.9, 0.9), 'blech'),
                      ('box', (-1.0, 1.2, 0.7), (1.0, 1.4, 0.2), 'paper'),
                      ('box', (-0.95, -0.5, 2.3), (2.1, 0.25, 0.3), 'orange')]),
    _far('print', F2, [P2, ('box', (0, 0, 3.1), (3.9, 3.9, 0.2), 'blech_light'),
                       ('box', (0, -1.9, 1.0), (3.9, 0.1, 1.8), 'blech'),
                       ('box', (-1.0, -0.2, 0.9), (1.3, 1.6, 1.5), 'blech'),
                       ('box', (-1.0, 1.25, 1.4), (1.2, 0.2, 1.2), 'orange'),
                       ('box', (1.0, -1.0, 0.5), (1.0, 0.9, 0.8), 'container_blue')]),
    _far('debarker', (-1, 1, -2, 2), [('box', (0, 0, 0.05), (1.9, 3.9, 0.1), 'concrete'),
                                      ('cyl', (0, -1.5, 1.15), (0, 1.5, 1.15), 0.72, 8, 'blech'),
                                      ('box', (0, 0, 0.25), (1.6, 3.6, 0.3), 'blech_dark'),
                                      ('box', (0, -1.6, 1.95), (1.85, 0.15, 0.15), 'orange')]),
    _far('pellet', F2, [P2, ('cyl', (0.9, -0.85, 1.1), (0.9, -0.85, 4.7), 0.95, 8, 'blech'),
                        ('cone', (0.9, -0.85, 4.7), (0.9, -0.85, 5.05), 1.0, 0.05, 8, 'blech_light'),
                        ('box', (-1.0, 0.15, 1.5), (0.9, 0.9, 2.9), 'orange'),
                        ('box', (-1.0, -1.35, 0.7), (0.9, 0.8, 1.2), 'blech'),
                        ('box', (-1.0, 1.45, 0.75), (1.0, 1.0, 0.1), 'steel')]),
]


def factory_hall_far():
    """Hallendach fuer die Hubschrauber-Ansicht: 32 x 24 m, Sheddach mit vier Oberlicht-Reihen."""
    mb = K.MB()
    Lx, Ly, H = 32.0, 24.0, 6.0
    box(mb, (0, 0, H / 2), (Lx - 0.06, Ly - 0.06, H), 'blech', 3, bevel=0)
    box(mb, (0, 0, 0.6), (Lx - 0.02, Ly - 0.02, 1.2), 'concrete', 3, bevel=0)
    n = 4
    d = Ly / n
    for k in range(n):
        y0 = -Ly / 2 + k * d
        # Sheddach-Zahn: flache Seite nach vorn (+Y) abfallend, Glasseite steil nach hinten
        W.prism(mb, [(-Lx / 2 + 0.03, max(y0, -Ly / 2 + 0.03), H), (-Lx / 2 + 0.03, y0 + d - 0.03, H),
                     (-Lx / 2 + 0.03, max(y0, -Ly / 2 + 0.03), H + 2.2)], (Lx - 0.06, 0, 0), 'blech_light', 3)
        yg = max(y0, -Ly / 2 + 0.03) - 0.01
        quad(mb, [(-Lx / 2 + 0.3, yg, H + 0.2), (Lx / 2 - 0.3, yg, H + 0.2),
                  (Lx / 2 - 0.3, yg, H + 2.0), (-Lx / 2 + 0.3, yg, H + 2.0)],
             C('glass_dark'), (0, y0 + 1, H + 1))
    # Tore vorn, Fensterband, Schornstein, Lueftungskaesten
    for x in (-10.0, 0.0, 10.0):
        quad(mb, [(x - 2.0, Ly / 2 - 0.01, 0.1), (x + 2.0, Ly / 2 - 0.01, 0.1), (x + 2.0, Ly / 2 - 0.01, 4.4),
                  (x - 2.0, Ly / 2 - 0.01, 4.4)], C('blech_light', 4), (x, 0, 2))
        quad(mb, [(x - 2.2, Ly / 2 - 0.0, 4.4), (x + 2.2, Ly / 2 - 0.0, 4.4), (x + 2.2, Ly / 2 - 0.0, 4.7),
                  (x - 2.2, Ly / 2 - 0.0, 4.7)], C('orange'), (x, 0, 2))
    for s in (-1, 1):
        quad(mb, [(s * (Lx / 2 - 0.01), -10, 4.6), (s * (Lx / 2 - 0.01), 10, 4.6), (s * (Lx / 2 - 0.01), 10, 5.4),
                  (s * (Lx / 2 - 0.01), -10, 5.4)], C('glass_dark'), (0, 0, 5))
    W.cylinder(mb, (12.0, -8.0, 0), (12.0, -8.0, 16.0), 0.8, 8, 'blech', 2, cap=False, r2=0.65)
    W.cylinder(mb, (12.0, -8.0, 15.4), (12.0, -8.0, 16.0), 0.7, 8, 'orange', cap=False)
    for x in (-8.0, 4.0):
        box(mb, (x, 6.0, H + 0.5), (2.0, 2.0, 1.0), 'blech_dark', bevel=0)
    return {'name': 'factory_hall_far', 'dir': DIR, 'budget': (0, 300), 'parts': [('factory_hall_far', mb, None, None)],
            'empties': [('smoke', (12.0, -8.0, 16.0))], 'footprint': (-16, 16, -12, 12),
            'view': {'markers': False, 'grid': False}}


def quad(mb, pts, cell, inside):
    W.quad(mb, pts, cell, inside)


FAR_BUILDERS = FAR + [factory_hall_far]


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    W.run_all([belt_straight, belt_curve, splitter, bridge, intake, dock, sawmill, carpentry, paint, pulp,
               print_shop, debarker, pellet] + FAR_BUILDERS, DIR, 'factory', cols=5, argv=_args)
    print('DONE')
