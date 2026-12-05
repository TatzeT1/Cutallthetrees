"""KAHLSCHLAG – Fahrzeuge Gruppe C nach den Referenzblaettern docs/art/ref/<ordner>/sheet.png (2026-12-05).
Eigene Arbeit, CC0, prozedural.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/fahrzeuge_c.py -- [noexport] [excavator] [logging_truck] [bulldozer]
Ohne Namen werden alle drei gebaut.

  excavator      Kettenbagger mit Faellgreifer -> assets/models/machines/harvester.glb (ersetzt den Radharvester
                 aus scripts/blender/machines.py; die Belegschaft spielt Drive/Idle/Reach/Grab/Cut/Lift).
                 Bones wie vorher: root, body, crane_base (jetzt der ganze Oberwagen), boom, stick, head, claw_l,
                 claw_r, saw; neu idler/sprocket/tread fuer die Ketten (statt wheel_*). Greifpunkt im Grab/Cut
                 wie vorher TREE_TARGET (2,4; 5,5; 1,0).
  logging_truck  Holz-Lkw mit Anhaenger (Gliederzug) -> assets/models/vehicles/logging_truck.glb; Bones/Teile wie
                 vorher (root, chassis, cab_pivot, spin_<f|d1|d2|t1|t2><l|r>; body, cab, load, wheel_*).
  bulldozer      Planierraupe mit offenem Ueberrollbuegel -> assets/models/vehicles/bulldozer.glb; Bones/Teile wie
                 vorher (blade_pivot, idler/sprocket/tread-Slides; body, blade, track_*, tread_*, idler_*,
                 sprocket_*); Schaekel-Punkt am Heck (0; -2,5; 1,25) wie CrewChains.MOUNT.

Konventionen wie scripts/blender/vehicles.py: Z-up, Front +Y (Godot -Z), Meter, Ursprung am Boden, senkrechte
Bones (rot[0] = Nicken um X, positiv hebt +Y; rot[1] = Gieren um Z; loc ueber V.L). Bau-Palette (256er).
"""

import json
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.'))))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'scripts', 'blender'))
import importlib  # noqa: E402

import kahl_kit as KK  # noqa: E402
import vehicles as V  # noqa: E402

importlib.reload(KK)
importlib.reload(V)
K = KK.K
B = KK.box
X = Vector((1, 0, 0))
Y = Vector((0, 1, 0))
Z = Vector((0, 0, 1))
TAU = 2 * math.pi
L, vb, smooth, beam, prism = V.L, V.vb, V.smooth, V.beam, V.prism

YEL, YEL_D, CREAM, GLASS = 'exc_yellow', 'exc_yellow_dark', 'cab_cream', 'glass_blue'
NAVY, NAVY_L, GREEN, GREEN_D, ORANGE = 'werk_navy', 'werk_navy_light', 'werk_green', 'werk_green_dark', 'werk_orange'
RED, BROWN, SEAT, WORN, AMBER = 'stripe_red', 'claw_brown', 'seat_brown', 'worn_grey', 'lamp_amber'
TRACK, PLATE = 'tire', 'werk_navy_light'


def b(mb, c, s, name, bevel=0.0, emit=False):
    B(mb, c, s, name, bevel=bevel, emit=emit)


def cyl(mb, a, c, r, sides, name, cap=True, cap_name=None, emit=False):
    KK.cyl(mb, a, c, r, sides, name, cap=cap, cap_name=cap_name, emit=emit)


def ram(mb_body, mb_rod, a, c, r, body_frac=0.62, rod_frac=0.55):
    """Hydraulikzylinder a->c: Rohr (navy) am Teil von a, Kolbenstange (Stahl) am Teil von c."""
    a, c = Vector(a), Vector(c)
    cyl(mb_body, a, a.lerp(c, body_frac), r, 6, NAVY)
    cyl(mb_rod, c, c.lerp(a, rod_frac), r * 0.5, 6, 'chrome', cap=False)
    cyl(mb_rod, c - X * r * 1.1, c + X * r * 1.1, r * 0.8, 6, NAVY)


# ------------------------------------------------------------------ Kettenlaufwerk (Bagger + Raupe)

class Track:
    """Gummi-Optik-Kettenband (statisch) + gleitende Plattenreihen oben/unten + Rad-Boegen (drehen)."""

    def __init__(self, x, yf, run, r, zc, w, n=12):
        self.x, self.r, self.zc, self.w, self.n, self.run = x, r, zc, w, n, run
        self.p = TAU * r / n
        self.yf = yf
        self.yr = yf - run * self.p
        self.yc = (self.yf + self.yr) / 2

    def oval(self, r, seg=7):
        pts = []
        for i in range(seg + 1):
            a = math.pi / 2 - math.pi * i / seg
            pts.append((self.yf + r * math.cos(a), self.zc + r * math.sin(a)))
        for i in range(seg + 1):
            a = -math.pi / 2 - math.pi * i / seg
            pts.append((self.yr + r * math.cos(a), self.zc + r * math.sin(a)))
        return pts

    def band(self, mb, side_name=NAVY):
        po, pi = self.oval(self.r), self.oval(self.r - 0.08)
        xa, xb = self.x - self.w / 2, self.x + self.w / 2
        n = len(po)
        for i in range(n):
            j = (i + 1) % n
            o0, o1, i0, i1 = po[i], po[j], pi[i], pi[j]
            ins = (self.x, (o0[0] + o1[0] + i0[0] + i1[0]) / 4, (o0[1] + o1[1] + i0[1] + i1[1]) / 4)
            A = [mb.vert((xa, p[0], p[1])) for p in (o0, o1, i1, i0)]
            Bv = [mb.vert((xb, p[0], p[1])) for p in (o0, o1, i1, i0)]
            mb.face([A[0], A[1], Bv[1], Bv[0]], KK.C(TRACK), inside=ins)
            mb.face([A[3], A[2], Bv[2], Bv[3]], KK.C(TRACK), inside=ins)
            mb.face(A, KK.C(side_name), inside=ins)
            mb.face(Bv, KK.C(side_name), inside=ins)

    def rollers(self, mb, k=4, rr=0.13, name=NAVY_L):
        s = 1 if self.x > 0 else -1
        for i in range(k):
            y = self.yr + (i + 1) * (self.yf - self.yr) / (k + 1)
            c = Vector((self.x, y, self.zc - self.r + 0.08 + rr))
            cyl(mb, c - X * self.w * 0.42, c + X * self.w * 0.42, rr, 8, NAVY)
            cyl(mb, c + X * s * self.w * 0.42, c + X * s * (self.w * 0.42 + 0.03), rr * 0.6, 6, name)

    def run_plates(self, top):
        mb = K.MB()
        z = self.zc + self.r + 0.03 if top else self.zc - self.r - 0.03
        for i in range(self.run):
            y = self.yr + (i + 0.5) * self.p
            K.add_box(mb, (self.x, y, z), (self.w + 0.04, self.p * 0.45, 0.07), KK.flat(PLATE))
        return mb

    def wheel(self, front, hub=NAVY_L, hub_r=0.24):
        mb = K.MB()
        c = Vector((self.x, self.yf if front else self.yr, self.zc))
        s = 1 if self.x > 0 else -1
        cyl(mb, c - X * self.w * 0.4, c + X * self.w * 0.4, self.r - 0.1, 10, NAVY)
        o = c + X * s * (self.w / 2)
        cyl(mb, o - X * s * 0.02, o + X * s * 0.04, hub_r, 8, hub, cap_name=NAVY)
        for k in range(4):
            a = k / 4 * TAU + 0.4
            K.add_box(mb, o + X * s * 0.05 + Vector((0, math.cos(a), math.sin(a))) * hub_r * 0.62,
                      (0.04, 0.07, 0.07), KK.flat(NAVY))
        d = TAU / self.n
        for j in range(self.n // 2):
            a = (math.pi / 2 - (j + 0.5) * d) if front else (-math.pi / 2 - (j + 0.5) * d)
            p = c + Vector((0, math.cos(a), math.sin(a))) * (self.r + 0.03)
            M = K.frame_matrix(p, Vector((0, -math.sin(a), math.cos(a))), x_hint=(1, 0, 0))
            K.add_box_mat(mb, M, (self.w + 0.04, self.p * 0.45, 0.07), KK.flat(PLATE))
        return mb

    def bones(self, side, parent):
        return [vb('idler_%s_pivot' % side, (self.x, self.yf, self.zc), parent, 0.25),
                vb('sprocket_%s_pivot' % side, (self.x, self.yr, self.zc), parent, 0.25),
                vb('tread_%s_top_slide' % side, (self.x, self.yc, self.zc + self.r), parent, 0.2),
                vb('tread_%s_bot_slide' % side, (self.x, self.yc, self.zc - self.r), parent, 0.2)]

    def parts(self, rig, side, prefix='', hub_front=NAVY_L, hub_rear=NAVY_L):
        rig.part(prefix + 'tread_%s_top' % side, self.run_plates(True), 'tread_%s_top_slide' % side)
        rig.part(prefix + 'tread_%s_bot' % side, self.run_plates(False), 'tread_%s_bot_slide' % side)
        rig.part(prefix + 'idler_' + side, self.wheel(True, hub_front), 'idler_%s_pivot' % side)
        rig.part(prefix + 'sprocket_' + side, self.wheel(False, hub_rear), 'sprocket_%s_pivot' % side)

    def anim(self, side, t):
        """t = zurueckgelegte Plattenteilungen (vorwaerts)."""
        return {'tread_%s_top_slide' % side: {'loc': L(0, t * self.p, 0)},
                'tread_%s_bot_slide' % side: {'loc': L(0, -t * self.p, 0)},
                'idler_%s_pivot' % side: {'rot': (-t * TAU / self.n, 0, 0)},
                'sprocket_%s_pivot' % side: {'rot': (-t * TAU / self.n, 0, 0)}}


# ------------------------------------------------------------------ 1) Bagger mit Faellgreifer

EX_TX, EX_TW, EX_R = 1.12, 0.62, 0.4
EX_TRACKS = {s: Track(s_x, 1.95, 15, EX_R, 0.06 + EX_R, EX_TW, 12)
             for s, s_x in (('l', -EX_TX), ('r', EX_TX))}
EX_SLEW = Vector((0, 0, 0.95))
P1 = Vector((0.32, 1.1, 1.55))       # Auslegerfuss
PK = Vector((0.32, 2.45, 4.0))       # Knick (nur Optik)
PB = Vector((0.32, 3.75, 3.85))      # Stielgelenk
PS = Vector((0.32, 4.2, 1.8))        # Stielende = Kopfaufhaengung
HEAD_DROP = 0.95                     # Greifmitte unter dem Stielende (Kopf haengend)
L1 = (PB - P1).yz.length
L2 = (PS - PB).yz.length
A1R = math.atan2(PB.z - P1.z, PB.y - P1.y)
A2R = math.atan2(PS.z - PB.z, PS.y - PB.y)
TREE_TARGET = Vector((2.4, 5.5, 1.0))
CLAW_X = 0.24
CLAW_CLOSE = 0.75


def ex_ik(t, tilt):
    """Greifmitte t (Welt), Kopfneigung tilt (0 = haengend, pi/2 = Greifer nach vorn) -> Pose."""
    t = Vector(t)
    rho = math.hypot(t.x, t.y)
    phi = math.atan2(t.y, t.x)
    yaw = phi - math.acos(max(-1.0, min(1.0, P1.x / rho)))
    cy, sy = math.cos(-yaw), math.sin(-yaw)
    th = Vector((t.x * cy - t.y * sy, t.x * sy + t.y * cy, t.z))       # im Oberwagen-Raum
    # Greifmitte -> Stielende (Kopf um tilt nach vorn gekippt)
    ps = th - Vector((0, math.sin(tilt), -math.cos(tilt))) * HEAD_DROP
    h, v = ps.y - P1.y, ps.z - P1.z
    D = min(math.hypot(h, v), L1 + L2 - 1e-3)
    a1 = math.atan2(v, h) + math.acos(max(-1, min(1, (L1 ** 2 + D * D - L2 ** 2) / (2 * L1 * D))))
    a2 = math.atan2(v - L1 * math.sin(a1), h - L1 * math.cos(a1))
    return {'crane_base': {'rot': (0, yaw, 0)}, 'boom': {'rot': (a1 - A1R, 0, 0)},
            'stick': {'rot': ((a2 - a1) - (A2R - A1R), 0, 0)}, 'head': {'rot': (tilt - (a2 - A2R), 0, 0)}}


def ex_pose(t, tilt=math.pi / 2, claws=0.0, saw=0.0):
    p = ex_ik(t, tilt)
    c = CLAW_CLOSE * claws
    p['claw_l'] = {'rot': (0, 0, c)}
    p['claw_r'] = {'rot': (0, 0, -c)}
    p['saw'] = {'rot': (0, 0, saw)}
    return p


def ex_undercarriage():
    mb = K.MB()
    for T in EX_TRACKS.values():
        T.band(mb)
        T.rollers(mb, 5, 0.11)
        s = 1 if T.x > 0 else -1
        # Laufwerksrahmen im Band (dunkel) + Seitenwange mit Rollenreihe
        b(mb, (T.x, T.yc, T.zc), (T.w * 0.7, T.yf - T.yr, 0.42), NAVY)
        b(mb, (T.x + s * (T.w / 2 - 0.02), T.yc, T.zc + 0.02), (0.05, T.yf - T.yr - 0.3, 0.3), NAVY_L)
        for k in range(2):
            y = T.yr + (k + 1) * (T.yf - T.yr) / 3
            cyl(mb, (T.x - T.w * 0.3, y, T.zc + T.r - 0.05), (T.x + T.w * 0.3, y, T.zc + T.r - 0.05), 0.07, 6, NAVY_L)
    # Mittelrahmen + Querjoch + Drehkranz
    b(mb, (0, 0, 0.6), (1.7, 2.4, 0.42), NAVY)
    b(mb, (0, 0, 0.52), (2.0, 1.0, 0.3), NAVY_L)
    cyl(mb, (0, 0, 0.8), EX_SLEW, 0.85, 12, NAVY_L)
    return mb


def ex_house(rod_boom):
    """Oberwagen (dreht mit crane_base): Haus, Gegengewicht, Kabine links, Auslegerfuss rechts."""
    mb = K.MB()
    z0 = EX_SLEW.z
    # Haus und Gegengewicht (Heck rund ueber Fasen)
    b(mb, (0, -1.2, z0 + 0.5), (2.5, 2.2, 0.98), YEL)
    b(mb, (0.5, 0.6, z0 + 0.5), (1.5, 1.4, 0.98), YEL)
    b(mb, (0, -1.98, z0 + 0.47), (2.5, 0.74, 0.9), YEL, bevel=0.45)
    b(mb, (0, -0.25, z0 + 0.02), (2.44, 3.0, 0.08), YEL_D)
    # rotes Band rundum (Seiten hinter der Kabine, Heck)
    for s in (-1, 1):
        y0 = -0.12 if s < 0 else 1.28
        b(mb, (s * 1.255, (y0 - 2.15) / 2, z0 + 0.42), (0.02, y0 + 2.15, 0.14), RED)
    b(mb, (0, -2.275, z0 + 0.42), (2.2, 0.02, 0.14), RED)
    # Motorhaube mit Lueftungsgittern, Auspuff, Tankdeckel
    b(mb, (0.3, -1.15, z0 + 1.1), (1.8, 1.7, 0.24), YEL)
    b(mb, (0.3, -1.15, z0 + 1.225), (1.5, 1.2, 0.02), NAVY)
    for k in range(4):
        b(mb, (0.3, -1.6 + k * 0.3, z0 + 1.24), (1.4, 0.06, 0.02), NAVY_L)
    for s in (-1, 1):
        for k in range(3):
            b(mb, (s * 1.262, -1.5 + k * 0.17, z0 + 0.7), (0.02, 0.08, 0.32), NAVY)
    cyl(mb, (0.95, -0.5, z0 + 1.2), (0.95, -0.5, z0 + 1.75), 0.08, 6, 'wood_dark', cap_name='black')
    b(mb, (-0.75, -1.0, z0 + 1.0), (0.3, 0.3, 0.08), NAVY_L)
    # Rueckleuchten
    for s in (-1, 1):
        b(mb, (s * 0.95, -2.28, z0 + 0.72), (0.18, 0.03, 0.1), 'red', emit=True)
    # Kabine links vorn: cremefarbener Rahmen, grosse blaue Scheiben
    cx, cy, cw, cd = -0.72, 0.68, 0.96, 1.3
    zc0, zc1 = z0 + 0.02, z0 + 2.0
    b(mb, (cx, cy, (zc0 + zc1) / 2), (cw - 0.08, cd - 0.08, zc1 - zc0 - 0.02), GLASS)
    for px in (-1, 1):
        for py in (-1, 1):
            b(mb, (cx + px * (cw / 2 - 0.05), cy + py * (cd / 2 - 0.05), (zc0 + zc1) / 2), (0.1, 0.1, zc1 - zc0), CREAM)
    b(mb, (cx, cy, zc0 + 0.36), (cw, cd, 0.72), CREAM)                    # Bruestung
    b(mb, (cx + 0.06, cy + cd / 2 - 0.03, zc0 + 1.3), (0.07, 0.04, 1.2), CREAM)  # Frontsprosse
    b(mb, (cx, cy - 0.15, zc0 + 1.3), (cw + 0.01, 0.08, 1.2), CREAM)      # Seitensprosse
    b(mb, (cx, cy, zc1 + 0.06), (cw + 0.1, cd + 0.12, 0.12), CREAM)       # Dach
    b(mb, (cx - 0.05, cy - 0.1, zc1 + 0.14), (0.6, 0.7, 0.04), CREAM)
    for s in (-1, 1):
        b(mb, (cx + s * 0.36, cy + cd / 2 + 0.02, zc1 + 0.06), (0.12, 0.05, 0.08), AMBER, emit=True)
    b(mb, (cx - cw / 2 - 0.08, cy + 0.45, zc0 + 1.15), (0.05, 0.1, 0.22), NAVY)   # Spiegel
    b(mb, (cx - cw / 2 - 0.04, cy + 0.45, zc0 + 1.1), (0.08, 0.04, 0.04), NAVY)
    # Auslegerbock + Zylinderrohr des Hubzylinders (Kolbenstange am Ausleger)
    b(mb, (P1.x, P1.y - 0.25, z0 + 0.35), (0.62, 0.7, 0.6), YEL_D)
    cyl(mb, P1 - X * 0.36, P1 + X * 0.36, 0.17, 8, NAVY)
    for s in (-1, 1):
        a = Vector((P1.x + s * 0.24, 1.32, z0 + 0.38))
        c = P1.lerp(PK, 0.5) + Vector((s * 0.24, 0, -0.22))
        ram(mb, rod_boom, a, c, 0.09)
    b(mb, (P1.x, 1.3, z0 + 0.38), (0.62, 0.18, 0.2), NAVY)
    return mb


def ex_boom(rod_stick):
    mb = K.MB()
    w, h = 0.4, 0.5
    beam(mb, P1, PK + (PK - P1).normalized() * 0.15, w, h, YEL, bevel=0)
    beam(mb, PK - (PB - PK).normalized() * 0.2, PB, w, h * 0.9, YEL, bevel=0)
    # Knickblech
    cyl(mb, PK - X * w * 0.52, PK + X * w * 0.52, 0.26, 8, YEL_D)
    cyl(mb, PB - X * 0.28, PB + X * 0.28, 0.16, 8, NAVY)
    cyl(mb, P1.lerp(PK, 0.5) - X * 0.34 + Vector((0, 0, -0.22)), P1.lerp(PK, 0.5) + X * 0.34 + Vector((0, 0, -0.22)),
        0.09, 6, NAVY)
    # Schlaeuche oben auf dem Ausleger
    for s in (-1, 1):
        a = P1 + Vector((s * 0.12, -0.15, 0.3))
        m = PK + Vector((s * 0.12, -0.1, 0.32))
        c = PB + Vector((s * 0.12, -0.35, 0.3))
        cyl(mb, a, m, 0.035, 4, 'black', cap=False)
        cyl(mb, m, c, 0.035, 4, 'black', cap=False)
    # Stielzylinder (Rohr am Ausleger, Kolbenstange am Stiel)
    st_top = PB + (PB - PS).normalized() * 0.55 + Vector((0, 0, 0.02))
    ram(mb, rod_stick, PK + Vector((0, -0.25, 0.4)), st_top, 0.1, 0.6, 0.5)
    return mb


def ex_stick():
    mb = K.MB()
    d = (PS - PB).normalized()
    top = PB - d * 0.62
    beam(mb, top, PS, 0.32, 0.38, YEL, bevel=0)
    beam(mb, PB.lerp(PS, 0.55), PS - d * 0.05, 0.34, 0.2, YEL_D, bevel=0)
    cyl(mb, PS - X * 0.22, PS + X * 0.22, 0.12, 8, NAVY)
    cyl(mb, top - X * 0.2, top + X * 0.2, 0.1, 6, NAVY)
    # Schlauch zum Kopf
    cyl(mb, PB + Vector((0.17, 0.05, 0.1)), PS + Vector((0.17, -0.12, 0.2)), 0.03, 4, 'black', cap=False)
    return mb


def ex_head():
    """Faellgreifer haengend (Ruhe): Rotator, gruener Kopf, innere Finger; Greifer/Saege eigene Teile."""
    mb = K.MB()
    cyl(mb, PS + Vector((0, 0, 0.02)), PS - Z * 0.22, 0.11, 8, NAVY)
    cyl(mb, PS - Z * 0.2, PS - Z * 0.3, 0.17, 8, NAVY_L)
    hc = PS - Z * 0.55
    b(mb, hc, (0.66, 0.52, 0.5), GREEN)
    b(mb, hc + Vector((0, 0, 0.27)), (0.5, 0.4, 0.06), GREEN_D)
    for s in (-1, 1):
        b(mb, hc + Vector((s * 0.34, 0, 0.05)), (0.03, 0.3, 0.3), GREEN_D)
        for k in (-1, 1):
            b(mb, hc + Vector((s * 0.355, k * 0.1, 0.17)), (0.03, 0.06, 0.06), YEL)
    # Saegekasten und innere Fingerpaare (fest)
    b(mb, hc + Vector((0, -0.2, -0.32)), (0.56, 0.16, 0.16), NAVY)
    for s in (-1, 1):
        for k, ln in ((0, 0.38), (1, 0.3)):
            a = hc + Vector((s * 0.09, 0.08 - k * 0.14, -0.25))
            c = a + Vector((s * 0.02, 0.02, -ln))
            beam(mb, a, c, 0.09, 0.1, BROWN, bevel=0, up=(1, 0, 0))
    return mb


def claw_pivot(side):
    return PS + Vector((side * CLAW_X, 0.02, -0.72))


def ex_claw(side):
    """Grosse Greiferschale, offen (Ruhe); Schliessen = Drehung um die Kopf-Laengsachse (Y)."""
    mb = K.MB()
    piv = claw_pivot(side)
    pts = [(0.0, 0.0), (0.24, -0.18), (0.28, -0.46), (0.12, -0.66), (-0.04, -0.7)]
    P = [piv + Vector((side * x, 0, z)) for x, z in pts]
    for i in range(len(P) - 1):
        beam(mb, P[i], P[i + 1], 0.22 - i * 0.025, 0.1, BROWN, bevel=0, up=(0, 1, 0))
    cyl(mb, piv - Y * 0.14, piv + Y * 0.14, 0.07, 6, NAVY)
    return mb


def ex_saw():
    mb = K.MB()
    piv = PS + Vector((0.22, -0.3, -0.88))
    cyl(mb, piv - Y * 0.05, piv + Y * 0.06, 0.09, 6, NAVY)
    M = K.frame_matrix(piv, -X, x_hint=(0, 0, 1))
    K.add_box_mat(mb, M, (0.12, 0.6, 0.03), KK.flat('chrome'), offset=(0, 0.3, 0))
    K.add_box_mat(mb, M, (0.14, 0.56, 0.015), KK.flat('black'), offset=(0, 0.32, 0))
    return mb, piv


def build_excavator():
    KK.use_big_palette()
    bones = [('root', (0, 0, 0), (0, 0, 0.5), None), vb('body', (0, 0, 0.6), 'root')]
    for side, T in EX_TRACKS.items():
        bones += T.bones(side, 'body')
    saw_mb, saw_piv = ex_saw()
    bones += [vb('crane_base', EX_SLEW, 'body'), vb('boom', P1, 'crane_base'), vb('stick', PB, 'boom'),
              vb('head', PS, 'stick', 0.2), vb('claw_l', claw_pivot(-1), 'head', 0.15),
              vb('claw_r', claw_pivot(1), 'head', 0.15), vb('saw', saw_piv, 'head', 0.15)]
    rig = V.Rig('harvester', bones)
    rod_boom, rod_stick = K.MB(), K.MB()
    rig.part('harvester_body', ex_undercarriage(), 'body')
    for side, T in EX_TRACKS.items():
        T.parts(rig, side, 'harvester_')
    rig.part('harvester_crane_base', ex_house(rod_boom), 'crane_base')
    boom = ex_boom(rod_stick)
    boom.extend(rod_boom)
    rig.part('harvester_boom', boom, 'boom')
    stick = ex_stick()
    stick.extend(rod_stick)
    rig.part('harvester_stick', stick, 'stick')
    rig.part('harvester_head', ex_head(), 'head')
    rig.part('harvester_claw_l', ex_claw(-1), 'claw_l')
    rig.part('harvester_claw_r', ex_claw(1), 'claw_r')
    rig.part('harvester_saw', saw_mb, 'saw')

    def tracks(t):
        out = {}
        for side, T in EX_TRACKS.items():
            out.update(T.anim(side, t))
        return out

    n = 24
    rig.act('Drive', n, lambda f: KK.merge(tracks(f / n * 2), {
        'body': {'loc': L(0, 0, 0.01 * math.sin(f / n * TAU * 2))},
        'crane_base': {'rot': (0.006 * math.sin(f / n * TAU * 2 + 0.7), 0, 0)}}))
    ni = 32
    rig.act('Idle', ni, lambda f: {'crane_base': V.idle_wobble(f, ni, 0.008, 0.005)})
    rest = {'crane_base': {'rot': (0, 0, 0)}}
    tgt = TREE_TARGET
    raised = tgt + Z * 1.8 - Vector((tgt.x, tgt.y, 0)).normalized() * 0.6
    swing = ex_pose(tgt + Z * 2.4 - Vector((tgt.x, tgt.y, 0)).normalized() * 1.2, math.pi / 4)
    rig.act('Reach', 48, lambda f: _blend([(0, rest), (20, swing), (36, ex_pose(raised)), (48, ex_pose(tgt))], f))
    rig.act('Grab', 16, lambda f: _blend([(0, ex_pose(tgt)), (10, ex_pose(tgt, claws=1.06)),
                                          (16, ex_pose(tgt, claws=1.0))], f))
    sweep = math.radians(100)
    rig.act('Cut', 20, lambda f: _blend([(0, ex_pose(tgt, claws=1.0)), (4, ex_pose(tgt, claws=1.0, saw=0.25)),
                                         (12, ex_pose(tgt, claws=1.0, saw=sweep)),
                                         (20, ex_pose(tgt, claws=1.0))], f))
    lift = tgt + Z * 2.0 - Vector((tgt.x, tgt.y, 0)).normalized() * 0.7
    rig.act('Lift', 40, lambda f: _blend([(0, ex_pose(tgt, claws=1.0)), (16, ex_pose(lift, math.radians(80), 1.0)),
                                          (40, ex_pose(lift, math.radians(10), 1.0))], f))
    rig.finish()
    return rig


def _blend(keys, f):
    """Glatte Interpolation zwischen Schluesselposen (Werte je Bone/Kanal komponentenweise)."""
    for (f0, p0), (f1, p1) in zip(keys, keys[1:]):
        if f0 <= f <= f1:
            u = smooth((f - f0) / (f1 - f0)) if f1 > f0 else 1.0
            out = {}
            for bn in set(p0) | set(p1):
                a, c = p0.get(bn, {}), p1.get(bn, {})
                out[bn] = {}
                for ch in set(a) | set(c):
                    va = a.get(ch, (0, 0, 0))
                    vc = c.get(ch, (0, 0, 0))
                    out[bn][ch] = tuple(x + (y - x) * u for x, y in zip(va, vc))
            return out
    return keys[-1][1]


# ------------------------------------------------------------------ 2) Holz-Lkw mit Anhaenger

LT_WR, LT_WW, LT_X = 0.55, 0.5, 1.0
LT_AX = {'f': 5.75, 'd1': 1.35, 'd2': 0.05, 't1': -4.4, 't2': -5.75}
LT_DECK = 1.25                     # Oberkante Ladeflaeche
LT_STAKE_TOP = 2.95
LT_TRUCK = (3.5, -0.8)             # Ladeflaeche Lkw (y vorn, hinten)
LT_TRAILER = (-1.55, -7.15)        # Ladeflaeche Anhaenger
LT_LOG_R = 0.27
LT_ROWS = ((-0.81, -0.27, 0.27, 0.81), (-0.54, 0.0, 0.54), (-0.27, 0.27))
TNAVY = NAVY
TGREEN, TGREEN_D = GREEN, GREEN_D


def lt_cab():
    """Fahrerhaus + stumpfe Motorhaube (Teil `cab`, am Bone cab_pivot)."""
    mb = K.MB()
    # Haube (leicht abfallende Nase)
    prism(mb, [(5.05, 1.0), (6.95, 1.0), (7.0, 1.78), (6.85, 1.96), (5.05, 2.06)], -0.92, 0.92, KK.flat(TNAVY))
    # Kuehlergrill (creme) mit Lamellen, Stossstange, Scheinwerfer
    b(mb, (0, 6.99, 1.45), (1.12, 0.06, 0.82), CREAM)
    for k in range(6):
        b(mb, (0, 7.03, 1.12 + k * 0.13), (0.92, 0.03, 0.05), 'werk_navy_light')
    b(mb, (0, 7.12, 0.82), (2.3, 0.26, 0.34), CREAM, bevel=0.25)
    for s in (-1, 1):
        b(mb, (s * 0.76, 6.98, 1.2), (0.26, 0.08, 0.24), 'light', emit=True)
        b(mb, (s * 0.76, 6.96, 1.2), (0.32, 0.06, 0.3), CREAM)
        # Kotfluegel vorn (Navy) + oranger Streifen auf der Haube
        b(mb, (s * 1.02, 5.75, 1.25), (0.42, 1.55, 0.12), TNAVY, bevel=0.3)
        b(mb, (s * 1.02, 6.45, 1.0), (0.42, 0.14, 0.42), TNAVY)
        b(mb, (s * 0.93, 6.0, 1.62), (0.02, 1.9, 0.14), ORANGE)
    # Fahrerhaus
    b(mb, (0, 4.32, 2.0), (2.3, 1.56, 2.0), TNAVY, bevel=0.12)
    b(mb, (0, 5.11, 2.5), (1.96, 0.04, 0.78), 'glass_dark')
    b(mb, (0, 5.12, 2.5), (0.06, 0.05, 0.78), TNAVY)
    for s in (-1, 1):
        b(mb, (s * 1.151, 4.62, 2.5), (0.03, 0.82, 0.72), 'glass_dark')
        b(mb, (s * 1.152, 4.3, 1.62), (0.02, 1.5, 0.14), ORANGE)
        b(mb, (s * 1.3, 5.0, 2.45), (0.1, 0.12, 0.46), TNAVY)              # Spiegel
        beam(mb, (s * 1.15, 4.95, 2.3), (s * 1.28, 5.0, 2.3), 0.04, 0.04, TNAVY, bevel=0)
        # Tank (creme) und Trittstufe
        cyl(mb, (s * 0.98, 3.62, 0.95), (s * 0.98, 4.7, 0.95), 0.27, 8, CREAM)
        b(mb, (s * 1.12, 4.95, 0.72), (0.26, 0.3, 0.05), NAVY_L)
    # Dach mit drei Positionsleuchten
    b(mb, (0, 4.3, 3.03), (2.2, 1.4, 0.08), TNAVY)
    for x in (-0.5, 0.0, 0.5):
        b(mb, (x, 5.0, 3.1), (0.16, 0.1, 0.08), AMBER, emit=True)
    # Auspuff rechts hinter dem Fahrerhaus (Chrom)
    cyl(mb, (1.02, 3.42, 1.1), (1.02, 3.42, 3.42), 0.09, 6, 'chrome', cap=False)
    cyl(mb, (1.02, 3.42, 3.42), (1.02, 3.42, 3.48), 0.11, 6, 'black')
    b(mb, (1.02, 3.42, 2.0), (0.26, 0.26, 0.6), CREAM)
    return mb


def lt_stakes(mb, y0, y1, n):
    for k in range(n):
        y = y0 + (y1 - y0) * (k + 0.5) / n
        b(mb, (0, y, LT_DECK - 0.12), (2.44, 0.2, 0.22), TGREEN_D)
        for s in (-1, 1):
            b(mb, (s * 1.15, y, (LT_DECK + LT_STAKE_TOP) / 2), (0.17, 0.17, LT_STAKE_TOP - LT_DECK), TGREEN)
            b(mb, (s * 1.15, y, LT_STAKE_TOP + 0.03), (0.2, 0.2, 0.06), TGREEN_D)


def lt_body():
    """Rahmen, Ladeflaechen, Rungen, Deichsel, Achsen, Kotfluegel, Rueckleuchten (Teil `body`)."""
    mb = K.MB()
    # Lkw: Rahmen (unter dem Fahrerhaus dunkel), Pritsche
    b(mb, (0, 2.3, 0.92), (0.95, 6.3, 0.3), TGREEN_D)
    b(mb, (0, (LT_TRUCK[0] + LT_TRUCK[1]) / 2, LT_DECK - 0.1), (2.4, LT_TRUCK[0] - LT_TRUCK[1], 0.2), TGREEN)
    lt_stakes(mb, LT_TRUCK[0], LT_TRUCK[1], 4)
    # Stirnwand hinter der Kabine
    b(mb, (0, LT_TRUCK[0] - 0.05, (LT_DECK + 2.6) / 2), (2.3, 0.08, 2.6 - LT_DECK), TGREEN_D)
    # Anhaenger: Rahmen, Ladeflaeche, Rungen
    b(mb, (0, -4.6, 0.95), (0.9, 5.3, 0.3), TGREEN_D)
    b(mb, (0, (LT_TRAILER[0] + LT_TRAILER[1]) / 2, LT_DECK - 0.1), (2.4, LT_TRAILER[0] - LT_TRAILER[1], 0.2), TGREEN)
    lt_stakes(mb, LT_TRAILER[0], LT_TRAILER[1], 4)
    # Deichsel mit Kette
    beam(mb, (0, -0.85, 0.85), (0, -2.1, 0.85), 0.14, 0.14, TNAVY, bevel=0)
    for k in range(4):
        y = -0.95 - k * 0.2
        b(mb, (0.22, y, 0.88), (0.04, 0.16, 0.08) if k % 2 else (0.08, 0.16, 0.04), NAVY_L)
    # Achsen, Kotfluegel
    for y in LT_AX.values():
        cyl(mb, (-0.8, y, LT_WR), (0.8, y, LT_WR), 0.08, 6, TNAVY)
    for s in (-1, 1):
        for yc, ln in ((0.7, 2.3), (-5.08, 2.35)):
            b(mb, (s * 1.0, yc, 1.2), (0.58, ln, 0.08), TGREEN_D)
            b(mb, (s * 1.0, yc - ln / 2, 0.85), (0.5, 0.04, 0.6), 'black')
        b(mb, (s * 0.9, -7.18, 1.0), (0.24, 0.04, 0.14), 'red', emit=True)
        b(mb, (s * 0.9, -0.88, 1.0), (0.2, 0.04, 0.12), 'red', emit=True)
        b(mb, (s * 0.5, -7.18, 1.0), (0.14, 0.04, 0.14), ORANGE)
    b(mb, (0, -7.16, 0.98), (2.3, 0.08, 0.2), TGREEN_D)
    b(mb, (0, -0.86, 0.98), (2.1, 0.08, 0.2), TGREEN_D)
    return mb


def lt_load():
    mb = K.MB()
    r = LT_LOG_R
    k = 0
    for y0, y1 in (LT_TRUCK, LT_TRAILER):
        for li, xs in enumerate(LT_ROWS):
            z = LT_DECK + r + li * r * 1.73
            for x in xs:
                rr = r * (0.93 + 0.07 * ((k * 7) % 3) / 2)
                dy = 0.1 * (((k * 5) % 3) - 1)
                cyl(mb, (x, y0 + 0.12 + dy, z - (r - rr)), (x, y1 - 0.12 + dy, z - (r - rr)), rr, 9, 'bark_light',
                    cap_name='debarked_end')
                k += 1
    return mb


def build_logging_truck():
    KK.use_big_palette()
    bones = [('root', (0, 0, 0), (0, 0, 0.5), None), vb('chassis', (0, 0, 1.2), 'root'),
             vb('cab_pivot', (0, 4.4, 1.4), 'chassis')]
    wheels = []
    for ax, y in LT_AX.items():
        for s, sn in ((-1, 'l'), (1, 'r')):
            wheels.append((ax + sn, s * LT_X, y))
            bones.append(vb('spin_' + ax + sn, (s * LT_X, y, LT_WR), 'root', 0.25))
    rig = V.Rig('logging_truck', bones)
    rig.part('body', lt_body(), 'chassis')
    rig.part('cab', lt_cab(), 'cab_pivot')
    rig.part('load', lt_load(), 'chassis')
    for nm, x, y in wheels:
        mb = K.MB()
        V.tyre(mb, (x, y, LT_WR), LT_WR, LT_WW, 10, 6, hub=CREAM)
        rig.part('wheel_' + nm, mb, 'spin_' + nm)
    spins = ['spin_' + w[0] for w in wheels]
    n = 24
    rig.act('Drive', n, lambda f: KK.merge(V.wheels_spin(spins, -TAU * f / n), {
        'chassis': {'loc': L(0, 0, 0.01 * math.sin(f / n * TAU * 2))},
        'cab_pivot': {'rot': (0.004 * math.sin(f / n * TAU * 2 + 0.8), 0, 0)}}))
    rig.act('Idle', n, lambda f: {'cab_pivot': V.idle_wobble(f, n, 0.008, 0.005)})
    rig.finish()
    return rig


# ------------------------------------------------------------------ 3) Planierraupe

DZ = {s: Track(s_x, 1.3, 13, 0.46, 0.52, 0.6, 12) for s, s_x in (('l', -1.22), ('r', 1.22))}
DZ_BP = Vector((0, -0.3, 0.62))     # Schild-Drehpunkt (Schubarme)
DZ_ARM_X = 1.64
DZ_EDGE = (2.86, 0.33)              # Schneidkante (y, z)


def dz_hull():
    mb = K.MB()
    # Unterbau zwischen den Ketten, Kettenabdeckungen
    b(mb, (0, -0.25, 0.95), (1.84, 3.5, 0.7), YEL_D)
    for s in (-1, 1):
        b(mb, (s * 0.95, -0.35, 1.36), (0.16, 3.2, 0.36), YEL)
        cyl(mb, (s * 0.95, DZ_BP.y, DZ_BP.z), (s * (DZ_ARM_X - 0.1), DZ_BP.y, DZ_BP.z), 0.1, 8, NAVY)
    # Motorhaube vorn: Grill (Navy-Lamellen), eckige Scheinwerfer, Seitenschlitze
    b(mb, (0, 0.95, 1.85), (1.5, 1.7, 0.9), YEL)
    b(mb, (0, 0.95, 2.31), (1.36, 1.56, 0.04), YEL_D)
    b(mb, (0, 1.81, 1.75), (0.9, 0.04, 0.6), NAVY)
    for k in range(5):
        b(mb, (0, 1.83, 1.51 + k * 0.12), (0.8, 0.03, 0.05), NAVY_L)
    for s in (-1, 1):
        b(mb, (s * 0.58, 1.81, 2.15), (0.2, 0.05, 0.18), CREAM)
        b(mb, (s * 0.58, 1.835, 2.15), (0.14, 0.02, 0.12), 'light', emit=True)
        for k in range(3):
            b(mb, (s * 0.755, 0.95 + (k - 1) * 0.17, 1.9), (0.02, 0.07, 0.38), NAVY)
    # Auspuff rechts vorn mit Kruemmer
    cyl(mb, (0.45, 1.25, 2.3), (0.45, 1.25, 2.95), 0.07, 6, NAVY)
    cyl(mb, (0.45, 1.25, 2.95), (0.45, 1.05, 3.08), 0.07, 6, NAVY, cap=False)
    cyl(mb, (0.45, 1.05, 3.08), (0.45, 0.98, 3.1), 0.08, 6, 'black')
    # Fahrerplatz: Bodenblech, Sitzkasten, Sitz (braun), Lenkrad, Armaturen
    b(mb, (0, -1.15, 1.45), (1.84, 1.9, 0.12), YEL_D)
    b(mb, (0, -1.6, 1.68), (1.9, 1.1, 0.36), YEL)
    b(mb, (0, -1.35, 1.92), (0.62, 0.58, 0.14), SEAT)
    b(mb, (0, -1.66, 2.22), (0.62, 0.14, 0.62), SEAT)
    b(mb, (0, 0.0, 1.75), (1.2, 0.18, 0.5), YEL_D)
    beam(mb, (0, -0.05, 1.9), (0, -0.4, 2.25), 0.06, 0.06, NAVY, bevel=0)
    M = K.frame_matrix(Vector((0, -0.45, 2.28)), Vector((0, -0.6, 1)), x_hint=(1, 0, 0))
    for k in range(6):
        a0, a1 = k / 6 * TAU, (k + 1) / 6 * TAU
        p0 = M @ Vector((math.cos(a0) * 0.18, 0, math.sin(a0) * 0.18))
        p1 = M @ Vector((math.cos(a1) * 0.18, 0, math.sin(a1) * 0.18))
        cyl(mb, p0, p1, 0.025, 4, NAVY, cap=False)
    # Ueberrollbuegel (Navy) mit gelbem Dach
    for x in (-0.86, 0.86):
        for y in (-2.08, -0.22):
            b(mb, (x, y, 2.4), (0.1, 0.1, 1.5), NAVY)
        b(mb, (x, -1.15, 3.1), (0.12, 2.0, 0.12), NAVY)
    for y in (-2.08, -0.22):
        b(mb, (0, y, 3.1), (1.84, 0.12, 0.12), NAVY)
    b(mb, (0, -1.15, 3.19), (1.74, 1.9, 0.06), YEL)
    b(mb, (-0.55, -1.9, 3.26), (0.1, 0.1, 0.08), AMBER, emit=True)
    # Heck: Kuehlergitter, Ruecklichter, Zugmaul (Schaekelpunkt 0; -2,5; 1,25)
    b(mb, (0, -2.13, 1.25), (1.84, 0.12, 0.7), YEL)
    b(mb, (0, -2.2, 1.28), (0.8, 0.03, 0.4), NAVY)
    for k in range(3):
        b(mb, (0, -2.22, 1.16 + k * 0.12), (0.7, 0.02, 0.05), NAVY_L)
    for s in (-1, 1):
        b(mb, (s * 0.7, -2.2, 1.45), (0.16, 0.04, 0.16), 'red', emit=True)
    b(mb, (0, -2.33, 1.25), (0.5, 0.3, 0.36), NAVY)
    b(mb, (0, -2.49, 1.25), (0.24, 0.03, 0.2), 'black')
    # Hubzylinder-Rohre an den Haubenseiten
    for s in (-1, 1):
        a, c = Vector((s * 0.82, 1.4, 2.1)), Vector((s * 0.82, 2.44, 1.3))
        cyl(mb, a, a.lerp(c, 0.6), 0.09, 6, NAVY)
        cyl(mb, a - X * s * 0.08, a + X * s * 0.08, 0.1, 6, NAVY_L)
    # abgestossene Kanten (Lack ab)
    for p, sz in (((0.76, 1.79, 2.28), (0.03, 0.05, 0.1)), ((-0.76, 0.2, 2.29), (0.02, 0.16, 0.04)),
                  ((0.0, -2.2, 1.59), (0.3, 0.03, 0.03)), ((0.96, -1.0, 1.54), (0.03, 0.2, 0.03))):
        b(mb, p, sz, WORN)
    return mb


def dz_guards():
    """Gelbe Seitenschutzbleche mit Bolzen ueber der Laufrollenreihe (am Kettenrahmen)."""
    mb = K.MB()
    for T in DZ.values():
        s = 1 if T.x > 0 else -1
        x = T.x + s * (T.w / 2 + 0.03)
        b(mb, (x, T.yc + 0.05, T.zc - 0.02), (0.06, 1.9, 0.34), YEL)
        b(mb, (x, T.yc + 0.05, T.zc + 0.17), (0.07, 1.9, 0.04), YEL_D)
        for k in range(3):
            cyl(mb, (x, T.yc - 0.75 + k * 0.8, T.zc - 0.02), (x + s * 0.05, T.yc - 0.75 + k * 0.8, T.zc - 0.02),
                0.05, 6, NAVY)
    return mb


def dz_blade():
    mb = K.MB()
    prof = [(2.8, 0.38), (2.64, 0.74), (2.6, 1.1), (2.68, 1.44)]
    for (y0, z0), (y1, z1) in zip(prof, prof[1:]):
        a, c = Vector((0, y0, z0)), Vector((0, y1, z1))
        d = c - a
        M = K.frame_matrix((a + c) / 2, d, x_hint=(1, 0, 0))
        KK.box_m(mb, M, (3.6, d.length + 0.06, 0.14), YEL, bevel=0, offset=(0, 0, -0.06))
    b(mb, (0, 2.8, 0.37), (3.62, 0.14, 0.08), 'chrome')
    b(mb, (0, 2.66, 1.47), (3.64, 0.18, 0.08), YEL_D)
    for s in (-1, 1):
        x0 = s * 1.78
        prism(mb, [(2.3, 0.4), (2.86, 0.33), (2.72, 1.5), (2.44, 1.5)], x0, x0 + s * 0.08, KK.flat(YEL))
        beam(mb, (s * DZ_ARM_X, DZ_BP.y, DZ_BP.z), (s * DZ_ARM_X, 2.5, 0.62), 0.2, 0.28, YEL, bevel=0)
        cyl(mb, (s * (DZ_ARM_X - 0.13), DZ_BP.y, DZ_BP.z), (s * (DZ_ARM_X + 0.13), DZ_BP.y, DZ_BP.z), 0.15, 8, NAVY)
        cyl(mb, (s * (DZ_ARM_X - 0.12), 2.42, 0.62), (s * (DZ_ARM_X + 0.12), 2.42, 0.62), 0.12, 8, NAVY)
        # Kolbenstange (bewegt sich mit dem Schild)
        a, c = Vector((s * 0.82, 1.4, 2.1)), Vector((s * 0.82, 2.44, 1.3))
        cyl(mb, c, c.lerp(a, 0.55), 0.05, 6, 'chrome', cap=False)
        cyl(mb, c + X * 0.1, c - X * 0.1, 0.09, 6, NAVY)
    b(mb, (0, 2.44, 0.95), (2.9, 0.14, 0.7), YEL_D)
    # Lackschaeden an Schneide und Ecken (Referenz: graue Flecken)
    for x, w in ((-1.55, 0.22), (-0.9, 0.12), (-0.2, 0.3), (0.55, 0.16), (1.2, 0.26), (1.7, 0.1)):
        b(mb, (x, 2.84, 0.47), (w, 0.02, 0.1), WORN)
    for s in (-1, 1):
        b(mb, (s * 1.8, 2.74, 1.43), (0.1, 0.06, 0.08), WORN)
        b(mb, (s * 1.86, 2.8, 0.46), (0.02, 0.1, 0.14), WORN)
    return mb


def dz_blade_down():
    dy, dz = DZ_EDGE[0] - DZ_BP.y, DZ_EDGE[1] - DZ_BP.z
    r, phi = math.hypot(dy, dz), math.atan2(dz, dy)
    return math.asin((0.005 - DZ_BP.z) / r) - phi


def build_bulldozer():
    KK.use_big_palette()
    bones = [('root', (0, 0, 0), (0, 0, 0.5), None), vb('chassis', (0, 0, 0.8), 'root'),
             vb('hull', (0, -0.4, 1.3), 'chassis'), vb('blade_pivot', DZ_BP, 'chassis')]
    for side, T in DZ.items():
        bones += T.bones(side, 'chassis')
    rig = V.Rig('bulldozer', bones)
    rig.part('body', dz_hull(), 'hull')
    rig.part('blade', dz_blade(), 'blade_pivot')
    guards = dz_guards()
    for side, T in DZ.items():
        mb = K.MB()
        T.band(mb)
        T.rollers(mb, 4, 0.12)
        sgn = 1 if T.x > 0 else -1
        b(mb, (T.x, T.yc, T.zc), (T.w * 0.7, T.yf - T.yr, 0.42), NAVY)
        if side == 'r':
            mb.extend(guards)
        rig.part('track_' + side, mb, 'chassis')
        T.parts(rig, side, '', YEL, NAVY_L)
        del sgn
    down = dz_blade_down()

    def tracks(t):
        out = {}
        for side, T in DZ.items():
            out.update(T.anim(side, t))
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
    rig.act('Idle', ni, lambda f: {'hull': V.idle_wobble(f, ni, 0.008, 0.005)})
    rig.finish()
    return rig


# ------------------------------------------------------------------ Main

MODELS = {
    'excavator': (build_excavator, 'machines/harvester.glb', 5800,
                  ['Cut', 'Drive', 'Grab', 'Idle', 'Lift', 'Reach']),
    'logging_truck': (build_logging_truck, 'vehicles/logging_truck.glb', 4700, ['Drive', 'Idle']),
    'bulldozer': (build_bulldozer, 'vehicles/bulldozer.glb', 3700, ['BladeDown', 'Drive', 'Idle', 'Push']),
}


def run(names, do_export=True):
    reps = {}
    for name in names:
        builder, rel, budget, anims = MODELS[name]
        rig = builder()
        rep = KK.report(rig.parts, budget, rig.arm)
        if do_export:
            path = os.path.join(ROOT, 'assets', 'models', rel)
            KK.export([rig.arm] + rig.parts, path)
            v = KK.verify_glb(path)
            rep['glb_animations'] = v['animations']
            rep['anims_ok'] = sorted(v['animations']) == sorted(anims)
        reps[name] = rep
        print('REPORT', name, json.dumps({k: rep[k] for k in rep if k != 'parts'}))
    return reps


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    _names = [a for a in _args if a in MODELS] or list(MODELS)
    run(_names, 'noexport' not in _args)
    print('DONE')
