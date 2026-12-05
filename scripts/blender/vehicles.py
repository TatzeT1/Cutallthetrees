"""KAHLSCHLAG – Bodenfahrzeuge (CC0, eigene Arbeit): Pickup, Planierraupe, Holztransporter, Forwarder.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python scripts/blender/vehicles.py -- [noexport] [nopreview]
Erzeugt assets/models/vehicles/{pickup,bulldozer,logging_truck,forwarder}.glb,
docs/art/preview_vehicles.png und build/asset_packs/vehicles.zip.

Konventionen: Blender Z-up, Front entlang +Y (wird in Godot -Z), Meter, Ursprung am Boden
mittig zwischen den Raedern. Jedes bewegliche Teil ist ein eigenes Mesh-Objekt an einem Bone.
Alle Bones zeigen senkrecht nach oben (Bone-Y = Welt-Z, Bone-X = Welt-X, Bone-Z = Welt -Y):
  rot[0] = Nicken um Welt-X (positiv hebt +Y), rot[1] = Gieren um Welt-Z, loc = L(dx, dy, dz).
"""

import json
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import kahl_kit as KK  # noqa: E402

importlib.reload(KK)
K = KK.K
C = KK.C
B = KK.box
Z = Vector((0, 0, 1))
X = Vector((1, 0, 0))
TAU = 2 * math.pi

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(globals().get('__file__', 'x'))), '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'models', 'vehicles')
PREV = os.path.join(ROOT, 'docs', 'art', 'preview_vehicles.png')
TMP = os.path.join(ROOT, 'build', 'tmp_vehicles')
ZIP = os.path.join(ROOT, 'build', 'asset_packs', 'vehicles.zip')


# ------------------------------------------------------------------ Helfer

def L(dx=0.0, dy=0.0, dz=0.0):
    """Welt-Verschiebung -> lokale Bone-Location fuer senkrechte Bones."""
    return (dx, dz, -dy)


def vb(name, head, parent, ln=0.3):
    h = tuple(float(v) for v in head)
    return (name, h, (h[0], h[1], h[2] + ln), parent)


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


class Rig:
    def __init__(self, name, bones):
        KK.clear_scene()
        self.name = name
        self.arm = KK.make_armature(name, bones)
        self.parts = []
        self.acts = []

    def part(self, name, mb, bone):
        o = KK.build(mb, name)
        KK.attach(o, self.arm, bone)
        self.parts.append(o)
        return o

    def act(self, name, n, fn):
        """Pro Frame gesampelte Action (lineare Keys) -> exakt, nahtlos bei Loops."""
        a = KK.make_action(self.arm, name, [(f, fn(f)) for f in range(n + 1)], linear=True)
        self.acts.append(a)
        return a

    def finish(self):
        KK.stash_actions(self.arm, self.acts)
        KK.rest_pose(self.arm)


def _face(mb, idx, inside, cell_fn):
    mb.face(idx, (0, 0), False, inside=inside)
    mb.f[-1] = (mb.f[-1][0], cell_fn(mb.normal(mb.f[-1][0])), False)


def prism(mb, prof, x0, x1, cell_fn):
    """Konvexes Profil in der YZ-Ebene [(y, z), ...] entlang X von x0 bis x1 extrudiert."""
    a = [mb.vert((x0, y, z)) for y, z in prof]
    b = [mb.vert((x1, y, z)) for y, z in prof]
    n = len(prof)
    ins = ((x0 + x1) / 2, sum(p[0] for p in prof) / n, sum(p[1] for p in prof) / n)
    _face(mb, a, ins, cell_fn)
    _face(mb, b, ins, cell_fn)
    for i in range(n):
        j = (i + 1) % n
        _face(mb, [a[i], a[j], b[j], b[i]], ins, cell_fn)


def beam(mb, a, b, w, h, name, base=3, bevel=0.25, up=(0, 0, 1)):
    """Bevelter Balken von a nach b (Breite w quer, Hoehe h)."""
    a, b = Vector(a), Vector(b)
    d = b - a
    side = d.cross(Vector(up))
    if side.length < 1e-6:
        side = Vector((1, 0, 0))
    M = K.frame_matrix((a + b) / 2, d, x_hint=side.normalized())
    KK.box_m(mb, M, (w, d.length, h), name, base, bevel)


def tyre(mb, c, r, w, sides=12, lugs=0, hub='grey'):
    """Rad mit Achse X; optional Stollen (abwechselnd links/rechts versetzt)."""
    c = Vector(c)
    KK.wheel(mb, c, r, w, sides, hub=hub)
    for k in range(lugs):
        a = (k + 0.5) / lugs * TAU
        rad = Vector((0, math.cos(a), math.sin(a)))
        tan = Vector((0, -math.sin(a), math.cos(a)))
        s = 1 if k % 2 else -1
        M = K.frame_matrix(c + X * (s * w * 0.17) + rad * r, tan, x_hint=(1, 0, 0))
        K.add_box_mat(mb, M, (w * 0.64, r * 0.22, r * 0.11), lambda n: C('tire'))


def wheels_spin(names, angle):
    return {n: {'rot': (angle, 0, 0)} for n in names}


def idle_wobble(f, n, amp_z=0.006, amp_r=0.004, cycles=4):
    t = f / n * TAU
    return {'loc': L(0, 0, amp_z * math.sin(t * cycles)),
            'rot': (amp_r * 0.5 * math.sin(t * cycles + 1.3), 0, amp_r * math.sin(t * cycles * 0.5))}


# ------------------------------------------------------------------ 1) Pickup

PU_WR, PU_WW = 0.42, 0.32
PU_WZ = PU_WR * 1.056  # Radmitte (Stollen stehen auf z = 0)
PU_W = {'fl': (-0.86, 1.6), 'fr': (0.86, 1.6), 'rl': (-0.86, -1.5), 'rr': (0.86, -1.5)}


def pickup_body():
    mb = K.MB()
    # Leiterrahmen, Achsen
    B(mb, (0, 0.0, 0.64), (1.1, 4.7, 0.22), 'navy', bevel=0.2)
    for y in (1.6, -1.5):
        KK.cyl(mb, (-0.72, y, PU_WR), (0.72, y, PU_WR), 0.07, 6, 'navy', base=2)
        B(mb, (0, y, 0.55), (0.5, 0.3, 0.2), 'navy', base=2)  # Differential
    # Motorhaube (Profil mit schraeger Front)
    prism(mb, [(1.0, 0.86), (2.5, 0.86), (2.58, 1.16), (2.42, 1.3), (1.0, 1.36)], -0.92, 0.92,
          KK.flat('turq'))
    B(mb, (0, 1.75, 1.36), (1.2, 1.1, 0.08), 'turq', base=4, bevel=0.3)  # Hutze
    # Kabine unten + Glaskuppel mit schraeger Scheibe
    B(mb, (0, 0.25, 1.1), (1.9, 1.5, 0.52), 'turq', bevel=0.22)

    def cab_fn(n):
        if n.y > 0.3:
            return C('glass')
        return C('cream', 4 if n.z > 0.6 else 3)
    prism(mb, [(-0.52, 1.34), (1.0, 1.34), (0.56, 1.9), (-0.52, 1.9)], -0.86, 0.86, cab_fn)
    for s in (-1, 1):
        x0 = s * 0.86
        prism(mb, [(-0.4, 1.42), (0.86, 1.42), (0.52, 1.82), (-0.4, 1.82)], x0, x0 + s * 0.02,
              lambda n: C('glass'))
        B(mb, (s * 0.875, 0.2, 1.62), (0.04, 0.12, 0.44), 'cream', bevel=0)  # B-Saeule
    B(mb, (0, -0.53, 1.64), (1.3, 0.04, 0.32), 'glass', bevel=0)  # Heckscheibe
    B(mb, (0, 0.02, 1.93), (1.78, 1.18, 0.1), 'turq', base=4, bevel=0.3)  # Dach
    # Ladeflaeche: ebener Boden (Oberkante z = 1.01), Seitenwaende, Heckklappe
    B(mb, (0, -1.5, 0.95), (1.8, 2.12, 0.12), 'navy', base=4, bevel=0.1)
    for s in (-1, 1):
        B(mb, (s * 0.87, -1.5, 1.22), (0.14, 2.12, 0.56), 'turq', bevel=0.22)
        B(mb, (s * 0.87, -1.5, 1.52), (0.18, 2.16, 0.06), 'cream', bevel=0.3)
        B(mb, (s * 0.945, -1.5, 1.08), (0.02, 2.0, 0.08), 'coral', bevel=0)
        B(mb, (s * 0.955, 0.25, 1.08), (0.02, 1.4, 0.08), 'coral', bevel=0)
    B(mb, (0, -2.5, 1.22), (1.88, 0.12, 0.56), 'turq', bevel=0.22)
    B(mb, (0, -2.52, 1.52), (1.9, 0.16, 0.06), 'cream', bevel=0.3)
    # Kotfluegel-Verbreiterungen, Schweller
    for s in (-1, 1):
        for y in (1.6, -1.5):
            B(mb, (s * 0.97, y, 0.96), (0.2, 1.04, 0.14), 'navy', bevel=0.4)
        B(mb, (s * 0.9, 0.05, 0.8), (0.14, 2.0, 0.12), 'navy', base=2, bevel=0.3)
        B(mb, (s * 1.0, 0.78, 1.45), (0.08, 0.06, 0.18), 'navy')  # Spiegel
    # Front: Stossstange, Grill, Scheinwerfer
    B(mb, (0, 2.53, 0.8), (1.96, 0.26, 0.3), 'navy', bevel=0.3)
    B(mb, (0, 2.54, 1.04), (1.1, 0.08, 0.22), 'navy', base=1, bevel=0)
    for s in (-1, 1):
        B(mb, (s * 0.66, 2.54, 1.08), (0.32, 0.08, 0.14), 'light', bevel=0, emit=True)
    # Heck: Stossstange, Ruecklichter
    B(mb, (0, -2.62, 0.8), (1.9, 0.18, 0.22), 'navy', bevel=0.3)
    for s in (-1, 1):
        B(mb, (s * 0.87, -2.57, 1.3), (0.13, 0.04, 0.24), 'red', bevel=0, emit=True)
    # Ueberrollbuegel
    yb = -0.8
    for s in (-1, 1):
        KK.cyl(mb, (s * 0.78, yb, 1.5), (s * 0.78, yb, 2.08), 0.05, 6, 'grey', base=5)
        KK.cyl(mb, (s * 0.78, yb, 2.06), (s * 0.78, -1.5, 1.5), 0.04, 6, 'grey', base=5)
    KK.cyl(mb, (-0.8, yb, 2.08), (0.8, yb, 2.08), 0.05, 6, 'grey', base=5)
    # Lichtleiste auf dem Dach
    B(mb, (0, 0.42, 2.03), (1.42, 0.14, 0.12), 'navy', bevel=0.3)
    for x in (-0.51, -0.17, 0.17, 0.51):
        B(mb, (x, 0.5, 2.03), (0.28, 0.04, 0.08), 'light', bevel=0, emit=True)
    return mb


def build_pickup():
    bones = [('root', (0, 0, 0), (0, 0, 0.5), None), vb('chassis', (0, 0, 0.9), 'root')]
    for k, (x, y) in PU_W.items():
        c = (x, y, PU_WZ)
        if k[0] == 'f':
            bones.append(vb('steer_' + k, c, 'root', 0.3))
            bones.append(vb('spin_' + k, c, 'steer_' + k, 0.2))
        else:
            bones.append(vb('spin_' + k, c, 'root', 0.2))
    rig = Rig('pickup', bones)
    rig.part('body', pickup_body(), 'chassis')
    for k, (x, y) in PU_W.items():
        mb = K.MB()
        tyre(mb, (x, y, PU_WZ), PU_WR, PU_WW, 12, 12, hub='cream')
        rig.part('wheel_' + k, mb, 'spin_' + k)
    spins = ['spin_' + k for k in PU_W]
    n = 24
    rig.act('Drive', n, lambda f: KK.merge(wheels_spin(spins, -2 * TAU * f / n),
                                           {'chassis': {'loc': L(0, 0, 0.012 * math.sin(f / n * TAU * 2)),
                                                        'rot': (0.004 * math.sin(f / n * TAU), 0, 0)}}))
    rig.act('Idle', n, lambda f: {'chassis': idle_wobble(f, n)})
    rig.finish()
    return rig


# ------------------------------------------------------------------ 2) Planierraupe

DZ_R = 0.46                       # Kettenradius aussen (Band)
DZ_N = 12                         # Platten pro Umlauf am Rad -> Teilung
DZ_P = TAU * DZ_R / DZ_N          # Plattenteilung
DZ_RUN = 13                       # Platten im geraden Trum
DZ_YF = 1.3
DZ_YR = DZ_YF - DZ_RUN * DZ_P
DZ_ZC = 0.06 + DZ_R               # Bandunterkante 0.06, Stollen reichen bis z = 0
DZ_TX = 1.22
DZ_TW = 0.6
DZ_BP = Vector((0, -0.3, 0.62))   # Schild-Drehpunkt (Schubarme)
DZ_ARM_X = 1.64


def track_oval(r, seg=7):
    pts = []
    for i in range(seg + 1):
        a = math.pi / 2 - math.pi * i / seg
        pts.append((DZ_YF + r * math.cos(a), DZ_ZC + r * math.sin(a)))
    for i in range(seg + 1):
        a = -math.pi / 2 - math.pi * i / seg
        pts.append((DZ_YR + r * math.cos(a), DZ_ZC + r * math.sin(a)))
    return pts


def track_frame(x):
    """Statisches Kettenband (Gummi-Optik) + Laufwerksrahmen + Laufrollen."""
    mb = K.MB()
    po, pi = track_oval(DZ_R), track_oval(DZ_R - 0.09)
    xa, xb = x - DZ_TW / 2, x + DZ_TW / 2
    n = len(po)
    for i in range(n):
        j = (i + 1) % n
        o0, o1, i0, i1 = po[i], po[j], pi[i], pi[j]
        ins = (x, (o0[0] + o1[0] + i0[0] + i1[0]) / 4, (o0[1] + o1[1] + i0[1] + i1[1]) / 4)
        A = [mb.vert((xa, p[0], p[1])) for p in (o0, o1, i1, i0)]
        Bv = [mb.vert((xb, p[0], p[1])) for p in (o0, o1, i1, i0)]
        mb.face([A[0], A[1], Bv[1], Bv[0]], C('tire'), inside=ins)
        mb.face([A[3], A[2], Bv[2], Bv[3]], C('tire'), inside=ins)
        mb.face(A, C('navy', 1), inside=ins)
        mb.face(Bv, C('navy', 1), inside=ins)
    yc = (DZ_YF + DZ_YR) / 2
    B(mb, (x, yc, DZ_ZC), (0.46, DZ_YF - DZ_YR - 0.2, 0.44), 'grey', base=2, bevel=0.2)
    for k in range(4):
        y = DZ_YR + (k + 1) * (DZ_YF - DZ_YR) / 5
        KK.cyl(mb, (x - 0.26, y, DZ_ZC - 0.24), (x + 0.26, y, DZ_ZC - 0.24), 0.12, 8, 'grey', base=4)
    return mb


def tread_run(x, top):
    mb = K.MB()
    z = DZ_ZC + DZ_R + 0.03 if top else DZ_ZC - DZ_R - 0.03
    for i in range(DZ_RUN):
        y = DZ_YR + (i + 0.5) * DZ_P
        K.add_box(mb, (x, y, z), (DZ_TW + 0.04, DZ_P * 0.42, 0.06), KK.flat('grey', 2))
    return mb


def track_wheel(x, front):
    """Leitrad (vorn) bzw. Turas (hinten) inkl. der Kettenplatten im Bogen."""
    mb = K.MB()
    yc = DZ_YF if front else DZ_YR
    c = Vector((x, yc, DZ_ZC))
    KK.cyl(mb, c - X * 0.25, c + X * 0.25, DZ_R - 0.1, 10, 'grey', base=3)
    s = 1 if x > 0 else -1
    o = c + X * s * (DZ_TW / 2)
    KK.cyl(mb, o - X * s * 0.02, o + X * s * 0.05, 0.3, 10, 'ochre' if not front else 'grey', base=3,
           cap_name='navy')
    for k in range(3):
        a = k / 3 * TAU + 0.3
        K.add_box(mb, o + X * s * 0.06 + Vector((0, math.cos(a), math.sin(a))) * 0.18, (0.05, 0.09, 0.09),
                  KK.flat('navy', 2))
    d = TAU / DZ_N
    for j in range(DZ_N // 2):
        a = (math.pi / 2 - (j + 0.5) * d) if front else (-math.pi / 2 - (j + 0.5) * d)
        p = c + Vector((0, math.cos(a), math.sin(a))) * (DZ_R + 0.03)
        M = K.frame_matrix(p, Vector((0, -math.sin(a), math.cos(a))), x_hint=(1, 0, 0))
        K.add_box_mat(mb, M, (DZ_TW + 0.04, DZ_P * 0.42, 0.06), KK.flat('grey', 2))
    return mb


def dozer_hull():
    mb = K.MB()
    yc = (DZ_YF + DZ_YR) / 2
    B(mb, (0, -0.2, 1.12), (1.9, 3.7, 0.86), 'yellow', bevel=0.2)
    for s in (-1, 1):
        B(mb, (s * DZ_TX, yc, 1.1), (0.74, DZ_YF - DZ_YR + 0.7, 0.08), 'ochre', bevel=0.3)
        KK.cyl(mb, (s * 0.95, DZ_BP.y, DZ_BP.z), (s * (DZ_ARM_X - 0.1), DZ_BP.y, DZ_BP.z), 0.1, 8, 'navy', base=2)
    # Motorhaube, Grill, Auspuff
    B(mb, (0, 0.72, 1.84), (1.5, 1.9, 0.62), 'yellow', bevel=0.25)
    B(mb, (0, 1.69, 1.8), (1.3, 0.06, 0.5), 'navy', base=2, bevel=0)
    for k in range(4):
        B(mb, (0, 1.72, 1.62 + k * 0.12), (1.2, 0.04, 0.04), 'navy', base=4, bevel=0)
    KK.cyl(mb, (0.42, 1.1, 2.15), (0.42, 1.1, 2.8), 0.07, 6, 'grey', base=4, cap=False)
    KK.cyl(mb, (0.42, 1.1, 2.8), (0.42, 1.1, 2.86), 0.09, 6, 'tire')
    # Kabine mit Ueberrollkaefig
    B(mb, (0, -1.0, 1.82), (1.5, 1.5, 0.44), 'yellow', bevel=0.25)
    B(mb, (0, -1.0, 2.38), (1.34, 1.34, 0.68), 'glass', bevel=0.08)
    for x in (-0.78, 0.78):
        for y in (-1.78, -0.22):
            KK.cyl(mb, (x, y, 1.98), (x, y, 2.98), 0.06, 6, 'navy', base=3)
        KK.cyl(mb, (x, -1.78, 2.95), (x, -0.22, 2.95), 0.05, 6, 'navy', base=3)
    B(mb, (0, -1.0, 3.03), (1.72, 1.76, 0.12), 'yellow', base=4, bevel=0.3)
    KK.cyl(mb, (-0.55, -1.5, 3.09), (-0.55, -1.5, 3.2), 0.07, 6, 'glow', emit=True)
    for s in (-1, 1):
        B(mb, (s * 0.55, -0.12, 2.98), (0.18, 0.06, 0.1), 'light', bevel=0, emit=True)
        B(mb, (s * 0.5, 1.73, 2.0), (0.16, 0.05, 0.1), 'light', bevel=0, emit=True)
        B(mb, (s * 0.65, -2.52, 1.45), (0.14, 0.04, 0.14), 'red', bevel=0, emit=True)
    # Heck: Gegengewicht + Aufreisserzahn
    B(mb, (0, -2.25, 1.1), (1.7, 0.5, 0.8), 'navy', base=2, bevel=0.25)
    beam(mb, (0, -2.5, 1.0), (0, -2.75, 0.2), 0.2, 0.26, 'grey', base=2)
    # Hubzylinder (Rohr, fest)
    for s in (-1, 1):
        a, b = Vector((s * 0.62, 1.55, 2.0)), Vector((s * 0.62, 2.42, 1.25))
        KK.cyl(mb, a, a.lerp(b, 0.62), 0.09, 6, 'navy', base=2)
    return mb


def dozer_blade():
    mb = K.MB()
    prof = [(2.8, 0.38), (2.64, 0.74), (2.6, 1.1), (2.68, 1.44)]
    for (y0, z0), (y1, z1) in zip(prof, prof[1:]):
        a, b = Vector((0, y0, z0)), Vector((0, y1, z1))
        d = b - a
        M = K.frame_matrix((a + b) / 2, d, x_hint=(1, 0, 0))
        KK.box_m(mb, M, (3.6, d.length + 0.06, 0.14), 'yellow', bevel=0.15, offset=(0, 0, -0.06))
    B(mb, (0, 2.8, 0.37), (3.62, 0.12, 0.08), 'steel', bevel=0)
    for s in (-1, 1):
        x0 = s * 1.78
        prism(mb, [(2.48, 0.4), (2.84, 0.36), (2.72, 1.46), (2.48, 1.46)], x0, x0 + s * 0.07,
              KK.flat('ochre'))
        # Schubarm vom Drehpunkt zur Schildrueckseite
        beam(mb, (s * DZ_ARM_X, DZ_BP.y, DZ_BP.z), (s * DZ_ARM_X, 2.5, 0.62), 0.18, 0.26, 'ochre', base=2)
        KK.cyl(mb, (s * (DZ_ARM_X - 0.12), DZ_BP.y, DZ_BP.z), (s * (DZ_ARM_X + 0.12), DZ_BP.y, DZ_BP.z),
               0.14, 8, 'navy', base=3)
        # Kolbenstange (bewegt sich mit dem Schild)
        a, b = Vector((s * 0.62, 1.55, 2.0)), Vector((s * 0.62, 2.42, 1.25))
        KK.cyl(mb, b, b.lerp(a, 0.55), 0.05, 6, 'steel', cap=False)
        KK.cyl(mb, b + X * 0.1, b - X * 0.1, 0.08, 6, 'navy', base=2)
    B(mb, (0, 2.46, 0.95), (2.9, 0.14, 0.7), 'ochre', base=2, bevel=0.2)
    return mb


def blade_down_angle():
    """Winkel (rot X), bei dem die Schneidkante (y 2.8, z 0.33) den Boden beruehrt."""
    dy, dz = 2.86 - DZ_BP.y, 0.33 - DZ_BP.z
    r, phi = math.hypot(dy, dz), math.atan2(dz, dy)
    return math.asin((0.005 - DZ_BP.z) / r) - phi


def build_bulldozer():
    yc = (DZ_YF + DZ_YR) / 2
    bones = [('root', (0, 0, 0), (0, 0, 0.5), None), vb('chassis', (0, 0, 0.8), 'root'),
             vb('hull', (0, -0.4, 1.3), 'chassis'), vb('blade_pivot', DZ_BP, 'chassis')]
    for side, x in (('l', -DZ_TX), ('r', DZ_TX)):
        bones += [vb('idler_%s_pivot' % side, (x, DZ_YF, DZ_ZC), 'chassis', 0.25),
                  vb('sprocket_%s_pivot' % side, (x, DZ_YR, DZ_ZC), 'chassis', 0.25),
                  vb('tread_%s_top_slide' % side, (x, yc, DZ_ZC + DZ_R), 'chassis', 0.2),
                  vb('tread_%s_bot_slide' % side, (x, yc, DZ_ZC - DZ_R), 'chassis', 0.2)]
    rig = Rig('bulldozer', bones)
    rig.part('body', dozer_hull(), 'hull')
    rig.part('blade', dozer_blade(), 'blade_pivot')
    for side, x in (('l', -DZ_TX), ('r', DZ_TX)):
        rig.part('track_' + side, track_frame(x), 'chassis')
        rig.part('tread_%s_top' % side, tread_run(x, True), 'tread_%s_top_slide' % side)
        rig.part('tread_%s_bot' % side, tread_run(x, False), 'tread_%s_bot_slide' % side)
        rig.part('idler_' + side, track_wheel(x, True), 'idler_%s_pivot' % side)
        rig.part('sprocket_' + side, track_wheel(x, False), 'sprocket_%s_pivot' % side)

    down = blade_down_angle()

    def tracks(t):
        """t = zurueckgelegte Plattenteilungen (vorwaerts)."""
        out = {}
        for side in 'lr':
            out['tread_%s_top_slide' % side] = {'loc': L(0, t * DZ_P, 0)}
            out['tread_%s_bot_slide' % side] = {'loc': L(0, -t * DZ_P, 0)}
            out['idler_%s_pivot' % side] = {'rot': (-t * TAU / DZ_N, 0, 0)}
            out['sprocket_%s_pivot' % side] = {'rot': (-t * TAU / DZ_N, 0, 0)}
        return out

    n = 12
    rig.act('Drive', n, lambda f: KK.merge(tracks(f / n), {
        'hull': {'loc': L(0, 0, 0.008 * math.sin(f / n * TAU * 2))}}))
    nb = 18
    rig.act('BladeDown', nb, lambda f: {'blade_pivot': {'rot': (down * smooth(f / nb), 0, 0)}})
    npu = 24

    def push(f):
        t = f / npu
        lurch = 0.09 * math.sin(t * TAU) ** 2 if t < 0.5 else 0.0
        return KK.merge(tracks(t), {
            'blade_pivot': {'rot': (down, 0, 0)},
            'chassis': {'loc': L(0, lurch, 0), 'rot': (lurch * 0.08, 0, 0)},
            'hull': {'loc': L(0, 0, 0.01 * math.sin(t * TAU * 4))}})
    rig.act('Push', npu, push)
    ni = 24
    rig.act('Idle', ni, lambda f: {'hull': idle_wobble(f, ni, 0.008, 0.005)})
    rig.finish()
    return rig


# ------------------------------------------------------------------ 3) Holztransporter

LT_WR, LT_WW, LT_X = 0.55, 0.5, 1.0
LT_AX = {'f': 5.7, 'd1': 2.7, 'd2': 1.4, 't1': -4.4, 't2': -5.7}


def truck_cab():
    mb = K.MB()
    prism(mb, [(5.1, 1.0), (6.92, 1.0), (7.0, 1.72), (6.82, 2.04), (5.1, 2.16)], -0.86, 0.86,
          KK.flat('coral'))
    B(mb, (0, 6.98, 1.45), (1.2, 0.08, 0.62), 'steel', bevel=0)
    for k in range(5):
        B(mb, (0, 7.02, 1.2 + k * 0.12), (1.1, 0.04, 0.04), 'grey', base=1, bevel=0)
    B(mb, (0, 7.08, 0.85), (2.36, 0.26, 0.3), 'steel', bevel=0.3)
    for s in (-1, 1):
        B(mb, (s * 0.86, 6.96, 1.38), (0.26, 0.1, 0.2), 'light', bevel=0, emit=True)
        B(mb, (s * 1.02, 5.7, 1.2), (0.6, 1.5, 0.12), 'navy', bevel=0.4)
        beam(mb, (s * 1.02, 6.42, 1.2), (s * 1.02, 6.7, 0.85), 0.6, 0.1, 'navy', bevel=0.3)
    # Kabine
    B(mb, (0, 4.3, 2.05), (2.3, 1.7, 1.9), 'coral', bevel=0.18)
    B(mb, (0, 5.16, 2.45), (1.96, 0.06, 0.74), 'glass', bevel=0)
    for s in (-1, 1):
        B(mb, (s * 1.16, 4.62, 2.45), (0.04, 0.84, 0.7), 'glass', bevel=0)
        B(mb, (s * 1.165, 4.3, 1.62), (0.03, 1.66, 0.16), 'cream', bevel=0)
        B(mb, (s * 1.34, 5.0, 2.4), (0.08, 0.1, 0.42), 'navy')
        KK.cyl(mb, (s * 1.05, 3.32, 1.15), (s * 1.05, 3.32, 3.45), 0.09, 6, 'steel', cap=False)
        KK.cyl(mb, (s * 1.05, 3.32, 3.45), (s * 1.05, 3.32, 3.5), 0.1, 6, 'tire')
        KK.cyl(mb, (s * 0.95, 3.6, 0.9), (s * 0.95, 4.9, 0.9), 0.3, 10, 'steel', cap_name='grey')
    B(mb, (0, 5.18, 2.98), (2.2, 0.26, 0.1), 'cream', bevel=0.3)
    for x in (-0.4, 0.0, 0.4):
        B(mb, (x, 5.0, 3.05), (0.14, 0.1, 0.07), 'glow', bevel=0, emit=True)
    return mb


def truck_body():
    mb = K.MB()
    # Zugmaschinen-Rahmen, Sattelplatte, Kotfluegel, Achsen
    B(mb, (0, 3.9, 0.92), (0.9, 6.0, 0.28), 'navy', bevel=0.2)
    B(mb, (0, 1.95, 1.18), (1.4, 1.3, 0.12), 'grey', base=2, bevel=0.2)
    for s in (-1, 1):
        B(mb, (s * 1.0, 2.05, 1.22), (0.62, 2.5, 0.08), 'navy', bevel=0.4)
        B(mb, (s * 1.0, 0.72, 0.82), (0.56, 0.04, 0.6), 'tire', bevel=0)
        B(mb, (s * 1.0, -5.05, 1.24), (0.62, 2.5, 0.08), 'grey', base=2, bevel=0.4)
        B(mb, (s * 1.0, -6.4, 0.84), (0.56, 0.04, 0.6), 'tire', bevel=0)
    for y in LT_AX.values():
        KK.cyl(mb, (-0.8, y, LT_WR), (0.8, y, LT_WR), 0.08, 6, 'navy', base=2)
    # Schutzgitter hinter der Kabine
    for x in (-1.0, 1.0):
        B(mb, (x, 3.28, 2.2), (0.12, 0.12, 2.0), 'navy', bevel=0.3)
    for z in (1.6, 2.3, 3.1):
        B(mb, (0, 3.28, z), (2.1, 0.08, 0.08), 'navy', base=4, bevel=0)
    # Nachlaeufer: Schwanenhals, Laengstraeger, Rungenbaenke
    B(mb, (0, 1.7, 1.42), (1.2, 1.5, 0.26), 'grey', bevel=0.25)
    B(mb, (0, -2.6, 1.2), (0.9, 8.4, 0.36), 'grey', bevel=0.2)
    for y in (0.9, -2.6, -6.1):
        B(mb, (0, y, 1.5), (2.6, 0.3, 0.26), 'navy', bevel=0.25)
        for s in (-1, 1):
            B(mb, (s * 1.22, y, 2.42), (0.14, 0.16, 1.66), 'ochre', bevel=0.3)
            B(mb, (s * 1.22, y, 3.28), (0.18, 0.2, 0.08), 'ochre', base=4, bevel=0.3)
    B(mb, (0, -6.85, 1.05), (2.3, 0.1, 0.14), 'navy', bevel=0)
    for s in (-1, 1):
        B(mb, (s * 1.0, -6.91, 1.05), (0.2, 0.04, 0.12), 'red', bevel=0, emit=True)
        B(mb, (s * 1.1, 0.75, 1.02), (0.14, 0.04, 0.1), 'red', bevel=0, emit=True)
    return mb


def truck_load():
    mb = K.MB()
    r = 0.28
    z0 = 1.63 + r
    layers = [(-0.84, -0.28, 0.28, 0.84), (-0.56, 0.0, 0.56), (-0.28, 0.28)]
    k = 0
    for li, xs in enumerate(layers):
        z = z0 + li * r * 1.73
        for x in xs:
            rr = r * (0.94 + 0.06 * ((k * 7) % 3) / 2)
            dy = 0.12 * (((k * 5) % 3) - 1)
            KK.cyl(mb, (x, 1.1 + dy, z - (r - rr)), (x, -6.9 + dy, z - (r - rr)), rr, 10, 'wood', base=3,
                   cap_name='cream')
            k += 1
    return mb


def build_logging_truck():
    bones = [('root', (0, 0, 0), (0, 0, 0.5), None), vb('chassis', (0, 0, 1.2), 'root'),
             vb('cab_pivot', (0, 4.4, 1.4), 'chassis')]
    wheels = []
    for ax, y in LT_AX.items():
        for s, sn in ((-1, 'l'), (1, 'r')):
            nm = ax + sn
            wheels.append((nm, s * LT_X, y))
            bones.append(vb('spin_' + nm, (s * LT_X, y, LT_WR), 'root', 0.25))
    rig = Rig('logging_truck', bones)
    rig.part('body', truck_body(), 'chassis')
    rig.part('cab', truck_cab(), 'cab_pivot')
    rig.part('load', truck_load(), 'chassis')
    for nm, x, y in wheels:
        mb = K.MB()
        tyre(mb, (x, y, LT_WR), LT_WR, LT_WW, 12, 0, hub='grey')
        rig.part('wheel_' + nm, mb, 'spin_' + nm)
    spins = ['spin_' + w[0] for w in wheels]
    n = 24
    rig.act('Drive', n, lambda f: KK.merge(wheels_spin(spins, -TAU * f / n), {
        'chassis': {'loc': L(0, 0, 0.01 * math.sin(f / n * TAU * 2))},
        'cab_pivot': {'rot': (0.004 * math.sin(f / n * TAU * 2 + 0.8), 0, 0)}}))
    rig.act('Idle', n, lambda f: {'cab_pivot': idle_wobble(f, n, 0.008, 0.005)})
    rig.finish()
    return rig


# ------------------------------------------------------------------ 4) Forwarder
# Neu nach docs/art/ref/forwarder/sheet.png (2026-12-04): Werks-Gruen mit orangen Streifen, Navy-Rahmen und
# -Kran, acht Raeder (zwei Bogies je Wagen), Rungenkorb mit Ladung (Teil `load`, am Bone chassis).
# Nutzt die 256er-Bau-Palette (wie die Werksteile); Bone-/Node-Namen wie vorher, neu: spin_bl/br.

FW_WR, FW_WW, FW_X = 0.6, 0.55, 1.12
FW_WZ = FW_WR * 1.056
FW_W = {'fl': (-FW_X, 3.25), 'fr': (FW_X, 3.25), 'bl': (-FW_X, 1.88), 'br': (FW_X, 1.88),
        'ml': (-FW_X, -1.6), 'mr': (FW_X, -1.6), 'rl': (-FW_X, -2.97), 'rr': (FW_X, -2.97)}
FW_P0 = Vector((0, 0.45, 1.25))      # Drehkranz
FW_P1 = Vector((0, 0.45, 2.6))       # Auslegergelenk
FW_L1, FW_L2 = 2.2, 2.0
FW_GRIP = 0.85                       # Greifpunkt unter dem Stielende
FW_LOG_R, FW_LOG_LEN = 0.2, 3.4
FW_DECK = 1.42                       # Oberkante Rungenbaenke
FW_LOAD_R = 0.18                     # Ladung: Stammradius
FW_LOAD_ROWS = ((-0.76, -0.38, 0.0, 0.38, 0.76), (-0.57, -0.19, 0.19, 0.57), (-0.38, 0.0, 0.38))
FW_LOAD_TOP = FW_DECK + 2 * FW_LOAD_R + (len(FW_LOAD_ROWS) - 1) * FW_LOAD_R * 1.75
FW_LOG_BUNK = Vector((0, -2.1, FW_LOAD_TOP + FW_LOG_R))
FW_LOG_GROUND = Vector((2.9, -1.2, FW_LOG_R))
FW_CLAW = 0.62                       # Schliesswinkel der Greiferschalen
FG, FG_D, FO, FN, FN_L = 'werk_green', 'werk_green_dark', 'werk_orange', 'werk_navy', 'werk_navy_light'


def fw_ik(t):
    """Stielende-Ziel t -> (yaw, a1, a2) absolute Winkel; Ruherichtung des Krans = -Y."""
    d = Vector(t) - FW_P1
    yaw = math.atan2(d.x, -d.y)
    h = math.hypot(d.x, d.y)
    v = d.z
    D = min(math.hypot(h, v), FW_L1 + FW_L2 - 1e-3)
    a1 = math.atan2(v, h) + math.acos(max(-1, min(1, (FW_L1 ** 2 + D * D - FW_L2 ** 2) / (2 * FW_L1 * D))))
    a2 = math.atan2(v - FW_L1 * math.sin(a1), h - FW_L1 * math.cos(a1))
    return yaw, a1, a2


FW_REST_T = Vector((0, -3.3, 3.55))
_, FW_A1, FW_A2 = fw_ik(FW_REST_T)


def fw_points():
    dirv = Vector((0, -1, 0))
    pb = FW_P1 + (dirv * math.cos(FW_A1) + Z * math.sin(FW_A1)) * FW_L1
    ps = pb + (dirv * math.cos(FW_A2) + Z * math.sin(FW_A2)) * FW_L2
    return pb, ps


def fw_crane_pose(t, claw):
    yaw, a1, a2 = fw_ik(t)
    c = FW_CLAW * claw
    return {'slew': {'rot': (0, yaw, 0)},
            'boom': {'rot': (-(a1 - FW_A1), 0, 0)},
            'stick': {'rot': (-((a2 - a1) - (FW_A2 - FW_A1)), 0, 0)},
            'grapple_hang': {'rot': ((a2 - FW_A2), 0, 0)},
            'rotator': {'rot': (0, -yaw, 0)},
            'claw_l_pivot': {'rot': (0, 0, c)},
            'claw_r_pivot': {'rot': (0, 0, -c)}}


def forwarder_body():
    mb = K.MB()
    # Vorderwagen: Rahmen, Motorhaube (schraege Nase), Grill, Scheinwerfer, orange Seitenstreifen
    B(mb, (0, 2.55, 0.92), (1.1, 3.0, 0.5), FN, bevel=0)
    prism(mb, [(2.45, 1.1), (3.98, 1.1), (4.05, 1.42), (3.88, 1.82), (2.45, 1.98)], -0.86, 0.86, KK.flat(FG))
    for s in (-1, 1):
        B(mb, (s * 0.86, 3.25, 1.2), (0.14, 1.4, 0.16), FG_D, bevel=0)
    B(mb, (0, 4.03, 1.38), (1.1, 0.08, 0.42), 'black', bevel=0)
    for z in (1.27, 1.38, 1.49):
        B(mb, (0, 4.075, z), (0.9, 0.02, 0.04), FN_L, bevel=0)
    for s in (-1, 1):
        B(mb, (s * 0.58, 3.98, 1.68), (0.24, 0.08, 0.1), 'light', bevel=0, emit=True)
        # orange Pfeilstreifen auf der Haube
        beam(mb, (s * 0.865, 2.6, 1.3), (s * 0.865, 3.85, 1.62), 0.02, 0.1, FO, bevel=0)
        beam(mb, (s * 0.865, 2.6, 1.3), (s * 0.865, 2.5, 1.85), 0.02, 0.1, FO, bevel=0)
    # Kabine: gruener Rahmen, grosse blaue Scheiben, Dach mit Arbeitsscheinwerfern, Rundumleuchte
    B(mb, (0, 1.82, 1.55), (1.62, 1.36, 0.5), FG, bevel=0.2)
    B(mb, (0, 1.82, 2.27), (1.4, 1.26, 0.94), 'glass_dark', bevel=0.05)
    for x in (-0.72, 0.72):
        for y in (1.16, 2.48):
            B(mb, (x, y, 2.27), (0.12, 0.12, 0.94), FG, bevel=0)
        B(mb, (x * 1.12, 1.82, 1.6), (0.04, 1.2, 0.1), FO, bevel=0)
    B(mb, (0, 1.82, 2.8), (1.62, 1.5, 0.14), FG, bevel=0.25)
    B(mb, (0, 1.82, 2.9), (1.3, 1.2, 0.08), FG_D, bevel=0)
    for s in (-1, 1):
        B(mb, (s * 0.52, 2.58, 2.84), (0.18, 0.06, 0.1), 'light', bevel=0, emit=True)
    KK.cyl(mb, (-0.5, 1.3, 2.94), (-0.5, 1.3, 3.06), 0.07, 6, 'glow', emit=True)
    KK.cyl(mb, (0.6, 1.0, 1.4), (0.6, 1.0, 2.6), 0.07, 6, FN, cap=False)
    KK.cyl(mb, (0.6, 1.0, 2.6), (0.6, 1.0, 2.66), 0.09, 6, 'tire')
    # Knickgelenk, Hinterwagen, Bogie-Schwingen, Achsen, Ruecklichter
    KK.cyl(mb, (0, 0.85, 0.65), (0, 0.85, 1.25), 0.26, 8, FN)
    B(mb, (0, -1.6, 0.98), (1.25, 4.6, 0.55), FN, bevel=0)
    for s in (-1, 1):
        B(mb, (s * 0.78, -2.28, FW_WZ), (0.18, 1.8, 0.3), FN_L, bevel=0)
        B(mb, (s * 0.78, 2.56, FW_WZ), (0.18, 1.7, 0.3), FN_L, bevel=0)
        B(mb, (s * 0.55, -3.9, 1.05), (0.16, 0.04, 0.12), 'red', bevel=0, emit=True)
    B(mb, (0, -3.88, 0.85), (0.8, 0.12, 0.3), FN, bevel=0)
    for y in (2.56, -2.28):
        KK.cyl(mb, (-0.9, y, FW_WZ), (0.9, y, FW_WZ), 0.09, 6, FN)
    # Rungenbaenke + Rungen (navy mit orangen Kappen)
    for y in (-0.55, -1.6, -2.65, -3.7):
        B(mb, (0, y, FW_DECK - 0.1), (2.3, 0.2, 0.2), FN, bevel=0)
        for s in (-1, 1):
            B(mb, (s * 1.08, y, FW_DECK + 0.55), (0.11, 0.13, 1.1), FN, bevel=0)
            B(mb, (s * 1.08, y, FW_DECK + 1.16), (0.12, 0.14, 0.14), FO, bevel=0)
    # Stirngitter
    for x in (-1.0, 1.0):
        B(mb, (x, -0.2, 2.05), (0.12, 0.12, 1.4), FN, bevel=0)
    B(mb, (0, -0.2, 2.72), (2.12, 0.12, 0.12), FN, bevel=0)
    for x in (-0.5, 0.0, 0.5):
        B(mb, (x, -0.2, 2.0), (0.06, 0.06, 1.3), FN_L, bevel=0)
    # Kransockel
    KK.cyl(mb, FW_P0 - Z * 0.05, FW_P0 + Z * 0.08, 0.42, 10, FN)
    return mb


def fw_load():
    """Volle Ladung im Rungenkorb (drei Lagen Stamme, versetzt); eigenes Teil `load`."""
    mb = K.MB()
    r = FW_LOAD_R
    for i, row in enumerate(FW_LOAD_ROWS):
        z = FW_DECK + r + i * r * 1.75
        for k, x in enumerate(row):
            y0 = -0.45 - 0.08 * ((k + i) % 2)
            KK.cyl(mb, (x, y0, z), (x, y0 - FW_LOG_LEN, z), r, 7, 'bark_light', cap_name='debarked_end')
    return mb


def fw_column():
    mb = K.MB()
    KK.cyl(mb, FW_P0 + Z * 0.08, FW_P0 + Z * 0.25, 0.34, 10, FN)
    B(mb, ((FW_P0 + FW_P1) / 2) + Z * 0.08, (0.42, 0.46, FW_P1.z - FW_P0.z), FN, bevel=0)
    B(mb, ((FW_P0 + FW_P1) / 2) + Z * 0.08 + Vector((0, 0.24, 0)), (0.14, 0.06, 0.9), FO, bevel=0)
    KK.cyl(mb, FW_P1 - X * 0.3, FW_P1 + X * 0.3, 0.16, 8, FN_L)
    return mb


def fw_boom():
    mb = K.MB()
    pb, _ = fw_points()
    beam(mb, FW_P1, pb, 0.3, 0.36, FN, bevel=0)
    KK.cyl(mb, pb - X * 0.24, pb + X * 0.24, 0.13, 8, FN_L)
    a = FW_P1.lerp(pb, 0.2) + Z * 0.26
    KK.cyl(mb, a, FW_P1.lerp(pb, 0.72) + Z * 0.24, 0.07, 6, FO)
    return mb


def fw_stick():
    mb = K.MB()
    pb, ps = fw_points()
    beam(mb, pb, ps, 0.24, 0.28, FN, bevel=0)
    beam(mb, pb.lerp(ps, 0.7), ps, 0.17, 0.2, FN_L, bevel=0)
    KK.cyl(mb, pb.lerp(ps, 0.1) + Z * 0.2, pb.lerp(ps, 0.6) + Z * 0.18, 0.055, 6, FO)
    KK.cyl(mb, ps - X * 0.16, ps + X * 0.16, 0.09, 6, FN)
    return mb


def fw_grapple():
    mb = K.MB()
    _, ps = fw_points()
    KK.cyl(mb, ps, ps - Z * 0.3, 0.06, 6, FN)
    return mb


def fw_rotator():
    mb = K.MB()
    _, ps = fw_points()
    KK.cyl(mb, ps - Z * 0.28, ps - Z * 0.42, 0.13, 8, FN_L)
    B(mb, ps - Z * 0.52, (0.5, 0.5, 0.18), FO, bevel=0)
    return mb


def claw_pivot(side):
    _, ps = fw_points()
    return ps + Vector((side * 0.12, 0, -0.55))


def fw_claw(side):
    """Greiferschale, geoeffnet modelliert (Ruhepose); Schliessen = Drehung um die Y-Achse."""
    mb = K.MB()
    piv = claw_pivot(side)
    closed = [(0.0, 0.0), (-0.24, -0.26), (-0.17, -0.52), (0.03, -0.6)]
    op = FW_CLAW
    pts = []
    for x, z in closed:
        x *= side
        ang = op * side
        xr = x * math.cos(ang) + z * math.sin(ang)
        zr = -x * math.sin(ang) + z * math.cos(ang)
        pts.append(piv + Vector((xr, 0, zr)))
    for i in range(3):
        beam(mb, pts[i], pts[i + 1], 0.42, 0.07, FN if i < 2 else FN_L, base=3, bevel=0.2, up=(1, 0, 0))
    KK.cyl(mb, piv - Vector((0, 0.24, 0)), piv + Vector((0, 0.24, 0)), 0.06, 6, FO)
    return mb


def fw_log():
    mb = K.MB()
    c = FW_LOG_BUNK
    h = Vector((0, FW_LOG_LEN / 2, 0))
    KK.cyl(mb, c - h, c + h, FW_LOG_R, 8, 'bark_light', cap_name='debarked_end')
    return mb


def build_forwarder():
    KK.use_big_palette()   # Werks-Palette (letztes Fahrzeug im Lauf, die anderen bleiben auf der Kit-Palette)
    pb, ps = fw_points()
    bones = [('root', (0, 0, 0), (0, 0, 0.5), None), vb('chassis', (0, -0.5, 0.9), 'root'),
             vb('front', (0, 1.8, 1.2), 'chassis')]
    for k, (x, y) in FW_W.items():
        bones.append(vb('spin_' + k, (x, y, FW_WZ), 'root', 0.25))
    bones += [vb('slew', FW_P0, 'chassis'), vb('boom', FW_P1, 'slew'), vb('stick', pb, 'boom'),
              vb('grapple_hang', ps, 'stick', 0.2), vb('rotator', ps - Z * 0.3, 'grapple_hang', 0.15),
              vb('claw_l_pivot', claw_pivot(-1), 'rotator', 0.15), vb('claw_r_pivot', claw_pivot(1), 'rotator', 0.15),
              vb('log_carry', FW_LOG_BUNK, 'chassis', 0.3)]
    rig = Rig('forwarder', bones)
    body = forwarder_body()
    rig.part('body', body, 'chassis')
    for k, (x, y) in FW_W.items():
        mb = K.MB()
        tyre(mb, (x, y, FW_WZ), FW_WR, FW_WW, 10, 8, hub=FO)
        rig.part('wheel_' + k, mb, 'spin_' + k)
    rig.part('crane_column', fw_column(), 'slew')
    rig.part('crane_boom', fw_boom(), 'boom')
    rig.part('crane_stick', fw_stick(), 'stick')
    rig.part('grapple_link', fw_grapple(), 'grapple_hang')
    rig.part('grapple', fw_rotator(), 'rotator')
    rig.part('claw_l', fw_claw(-1), 'claw_l_pivot')
    rig.part('claw_r', fw_claw(1), 'claw_r_pivot')
    rig.part('log', fw_log(), 'log_carry')
    rig.part('load', fw_load(), 'chassis')
    arm = rig.arm
    spins = ['spin_' + k for k in FW_W]
    rest = fw_crane_pose(FW_REST_T, 0.0)
    n = 24
    rig.act('Drive', n, lambda f: KK.merge(rest, KK.merge(wheels_spin(spins, -TAU * f / n), {
        'chassis': {'loc': L(0, 0, 0.012 * math.sin(f / n * TAU * 2)), 'rot': (0.005 * math.sin(f / n * TAU), 0, 0)}})))
    rig.act('Idle', n, lambda f: KK.merge(rest, {'front': idle_wobble(f, n, 0.008, 0.005)}))

    # ---- Load: Kran greift den Stamm neben der Maschine und legt ihn in den Rungenkorb
    def cyl_of(t):
        d = Vector(t) - FW_P1
        return (math.atan2(d.x, -d.y), math.hypot(d.x, d.y), Vector(t).z)

    def from_cyl(c):
        th, h, z = c
        return Vector((FW_P1.x + math.sin(th) * h, FW_P1.y - math.cos(th) * h, z))

    at_log = FW_LOG_GROUND + Z * FW_GRIP
    in_bunk = FW_LOG_BUNK + Z * FW_GRIP
    wps = [(0, FW_REST_T, 0.0), (22, at_log + Z * 1.3, 0.0), (34, at_log, 0.0), (42, at_log, 1.0),
           (58, at_log + Z * 1.5, 1.0), (80, in_bunk + Z * 0.7, 1.0), (92, in_bunk, 1.0), (98, in_bunk, 0.0),
           (120, FW_REST_T, 0.0)]
    GRAB, RELEASE = 42, 92
    NL = wps[-1][0]

    def target_at(f):
        for (f0, t0, c0), (f1, t1, c1) in zip(wps, wps[1:]):
            if f0 <= f <= f1:
                u = smooth((f - f0) / (f1 - f0))
                a, b = cyl_of(t0), cyl_of(t1)
                th = a[0] + (b[0] - a[0]) * u
                return from_cyl((th, a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u)), c0 + (c1 - c0) * u
        return FW_REST_T, 0.0

    pb_rot = arm.pose.bones['rotator']
    grip_local = pb_rot.bone.matrix_local.inverted() @ (ps - Z * FW_GRIP)
    poses = {}
    for f in range(NL + 1):
        t, claw = target_at(f)
        pose = fw_crane_pose(t, claw)
        for bn, p in pose.items():
            arm.pose.bones[bn].rotation_euler = p['rot']
        bpy.context.view_layer.update()
        grip = pb_rot.matrix @ grip_local
        if f < GRAB:
            logp = FW_LOG_GROUND
        elif f < RELEASE:
            logp = grip
        else:
            logp = FW_LOG_BUNK
        dv = logp - FW_LOG_BUNK
        pose['log_carry'] = {'loc': L(dv.x, dv.y, dv.z)}
        poses[f] = pose
    KK.rest_pose(arm)
    rig.act('Load', NL, lambda f: poses[f])
    rig.finish()
    return rig


# ------------------------------------------------------------------ Main

VEHICLES = [
    # name, builder, budget, preview action pose (action, frame) fuer Zeile 2
    ('pickup', build_pickup, 3000, ('steer', 0)),
    # bulldozer und logging_truck baut seit 2026-12-05 tools/blender/fahrzeuge_c.py nach den Referenzblaettern;
    # die alten Generatoren oben bleiben nur als Basis fuer vehicles_hero.py.
    ('forwarder', build_forwarder, 4500, ('Load', 66)),
]
REQ_ANIMS = {'pickup': ['Drive', 'Idle'], 'bulldozer': ['Drive', 'BladeDown', 'Push', 'Idle'],
             'logging_truck': ['Drive', 'Idle'], 'forwarder': ['Drive', 'Load', 'Idle']}

LICENSE = """KAHLSCHLAG ground vehicles (pickup, bulldozer, logging_truck, forwarder)

License: CC0 1.0 Universal (Public Domain Dedication)
https://creativecommons.org/publicdomain/zero/1.0/

These models, their palette texture and the preview image are my own original works,
generated procedurally from code (scripts/blender/vehicles.py). No third-party assets were used.
To the extent possible under law, the author has waived all copyright and related or
neighboring rights to these works.
"""


def preview_panels(name, rig, rep, mode):
    """Zwei Panels: Ruhepose mit Pfeil/Silhouette und eine Aktionspose."""
    os.makedirs(TMP, exist_ok=True)
    arm = rig.arm
    mn, mx = Vector(rep['min_xyz']), Vector(rep['max_xyz'])
    length = mx.y - mn.y
    hx = mx.x + 1.0
    helpers = KK.preview_helpers(min(length, 9.0), front_y=mx.y + 0.3)
    helpers.append(KK.human(hx, mn.y + 0.6))
    ttl = KK.title(name, (0, mn.y + length * 0.15, mx.z + 0.6 + length * 0.06), 0.35 + length * 0.04,
                   rot_z=math.radians(145))
    ctr = Vector(((mn.x + hx) / 2, (mn.y + mx.y) / 2 + length * 0.12, mx.z * 0.5))
    w = length * 1.3 + 2.0
    out = []
    p = os.path.join(TMP, '_v_%s_rest.png' % name)
    KK.rest_pose(arm)
    KK.render_view(ctr, w, (800, 620), p, elev_deg=24, yaw_deg=145)
    out.append(p)
    act_name, frame = mode
    load = bpy.data.objects.get('load')
    if act_name == 'steer':
        KK.rest_pose(arm)
        for k in ('steer_fl', 'steer_fr'):
            arm.pose.bones[k].rotation_euler = (0, 0.45, 0)
        bpy.context.view_layer.update()
        label = 'pickup: steering'
    elif act_name == 'noload':
        KK.rest_pose(arm)
        load.hide_render = True
        label = 'logging_truck: load hidden'
    else:
        KK.set_pose_from_action(arm, bpy.data.actions[act_name], frame)
        label = '%s: %s' % (name, act_name)
    ttl.data.body = label
    p = os.path.join(TMP, '_v_%s_act.png' % name)
    KK.render_view(ctr, w, (800, 620), p, elev_deg=24, yaw_deg=145)
    out.append(p)
    if load:
        load.hide_render = False
    if arm.animation_data:
        arm.animation_data.action = None
    KK.rest_pose(arm)
    KK.remove(helpers + [ttl])
    return out


def run(do_export=True, do_preview=True, only=None):
    os.makedirs(OUT, exist_ok=True)
    reps = {}
    rest_shots, act_shots = [], []
    for name, builder, budget, mode in VEHICLES:
        if only and name not in only:
            continue
        rig = builder()
        rep = KK.report(rig.parts, budget, rig.arm)
        path = os.path.join(OUT, name + '.glb')
        if do_export:
            KK.export([rig.arm] + rig.parts, path)
            v = KK.verify_glb(path)
            rep['glb_animations'] = v['animations']
            rep['glb_nodes'] = v['nodes']
            rep['image_embedded'] = v['images_embedded']
            rep['anims_ok'] = sorted(v['animations']) == sorted(REQ_ANIMS[name])
        reps[name] = rep
        print('REPORT', name, json.dumps(rep))
        if do_preview:
            a, b = preview_panels(name, rig, rep, mode)
            rest_shots.append(a)
            act_shots.append(b)
    if do_preview and rest_shots:
        KK.grid_images(rest_shots + act_shots, PREV, len(rest_shots), max_width=3200)
    if do_export and do_preview and not only:
        os.makedirs(TMP, exist_ok=True)
        lic = os.path.join(TMP, 'LICENSE.txt')
        with open(lic, 'w', encoding='utf-8') as fh:
            fh.write(LICENSE)
        KK.zip_dir([os.path.join(OUT, n + '.glb') for n, *_ in VEHICLES] + [PREV, lic], ZIP)
    os.makedirs(TMP, exist_ok=True)
    with open(os.path.join(TMP, 'report.json'), 'w') as fh:
        json.dump(reps, fh, indent=1)
    return reps


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    _only = [a for a in _args if a in ('pickup', 'forwarder')]
    run('noexport' not in _args, 'nopreview' not in _args, _only or None)
    print('DONE')
