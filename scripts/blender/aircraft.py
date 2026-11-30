"""KAHLSCHLAG - Luftfahrzeuge (CC0, eigene Arbeit): Hubschrauber, Buschflugzeug, Fracht-Jet.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python scripts/blender/aircraft.py -- [noexport] [nopreview]
Ausgabe: assets/models/aircraft/{helicopter,small_plane,cargo_jet}.glb, docs/art/preview_aircraft.png,
build/asset_packs/aircraft.zip.

Konventionen: Blender Z-up, Nase entlang +Y (in Godot -Z), Meter, Ursprung = Bodenmitte (Fahrwerk auf z=0).
Jeder Rotor/Propeller/Fan existiert genau EINMAL als eigenes Objekt; sein Ursprung liegt exakt auf der
Nabe, seine Drehachse ist sauber ausgerichtet (Hauptrotor Z, Heckrotor X, Propeller/Fans Y) und seine
Weltrotation in Ruhe ist die Identitaet. Alle Bones zeigen entlang +Y mit Roll 0 (Bone-Raum = Weltachsen),
damit Rotation um Bone-X/Y/Z direkt Welt-X/Y/Z entspricht.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib  # noqa: E402

import kahl_kit as KK  # noqa: E402
import kahl_lowpoly as K  # noqa: E402

importlib.reload(KK)

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'models', 'aircraft')
PREV = os.path.join(ROOT, 'docs', 'art', 'preview_aircraft.png')
TMP = os.path.join(ROOT, 'build', 'tmp_aircraft')
ZIP = os.path.join(ROOT, 'build', 'asset_packs', 'aircraft.zip')
C = KK.C


# ------------------------------------------------------------------ Geometrie-Helfer

def sring(y, zc, rx, rz, sides, nt=2.0, nb=2.0, xc=0.0):
    """Superellipsen-Ring senkrecht zu Y. k=0 liegt unten, Winkel steigt Richtung +X, dann oben."""
    pts = []
    for k in range(sides):
        a = 2 * math.pi * k / sides - math.pi / 2
        c, s = math.cos(a), math.sin(a)
        n = nt if s >= 0 else nb
        x = xc + rx * math.copysign(abs(c) ** (2 / n), c)
        z = zc + rz * math.copysign(abs(s) ** (2 / n), s)
        pts.append(Vector((x, y, z)))
    return pts


def oface(mb, idx, cell, nhint, smooth=False):
    idx = list(idx)
    if mb.normal(idx).dot(Vector(nhint)) < 0:
        idx.reverse()
    mb.f.append((idx, cell, smooth))


def _cell(c, ctr, nrm):
    return c(ctr, nrm) if callable(c) else c


def loft(mb, rings, color_fn, smooth=False, cap0=None, cap1=None):
    """Verbindet gleich lange Ringe. color_fn(i, k, ctr, nrm) -> Zelle. Wicklung global konsistent
    (bestimmt am Ringpaar mit dem groessten Radius, das nach aussen zeigen muss).
    cap0/cap1: (zelle oder fn(ctr,nrm), tip_offset, normal_hint)."""
    idx = [[mb.vert(p) for p in r] for r in rings]
    cents = [sum(r, Vector()) / len(r) for r in rings]
    n = len(rings[0])

    def rad(i):
        return sum((p - cents[i]).length for p in rings[i])

    best = max(range(len(rings) - 1), key=lambda i: rad(i) + rad(i + 1))
    q = [idx[best][0], idx[best][1], idx[best + 1][1], idx[best + 1][0]]
    c = sum((mb.v[j] for j in q), Vector()) / 4
    flip = mb.normal(q).dot(c - (cents[best] + cents[best + 1]) / 2) < 0
    for i in range(len(rings) - 1):
        for k in range(n):
            k2 = (k + 1) % n
            q = [idx[i][k], idx[i][k2], idx[i + 1][k2], idx[i + 1][k]]
            if flip:
                q.reverse()
            ctr = sum((mb.v[j] for j in q), Vector()) / 4
            nrm = mb.normal(q)
            mb.f.append((q, color_fn(i, k, ctr, nrm), smooth))
    for cap, ri in ((cap0, 0), (cap1, len(rings) - 1)):
        if cap is None:
            continue
        cell, tip, nh = cap
        t = mb.vert(cents[ri] + Vector(tip))
        for k in range(n):
            f = [idx[ri][k], idx[ri][(k + 1) % n], t]
            ctr = sum((mb.v[j] for j in f), Vector()) / 3
            oface(mb, f, _cell(cell, ctr, mb.normal(f)), nh)


AIRFOIL = [(0, 0), (0.07, 0.36), (0.3, 0.5), (0.7, 0.3), (1.0, 0.04), (1.0, -0.04), (0.7, -0.16),
           (0.3, -0.3), (0.07, -0.24)]


def airfoil(le, chord, t, thick_dir=(0, 0, 1), chord_dir=(0, -1, 0)):
    le, cd, td = Vector(le), Vector(chord_dir), Vector(thick_dir)
    return [le + cd * chord * f + td * t * h for f, h in AIRFOIL]


def wing(mb, stations, color_fn, thick_dir=(0, 0, 1), smooth=False, cap_cell=None):
    """stations: [(le_point, chord, thickness)] entlang der Spannweite."""
    rings = [airfoil(le, ch, t, thick_dir) for le, ch, t in stations]
    a = Vector(stations[0][0]) - Vector(stations[1][0])
    b = Vector(stations[-1][0]) - Vector(stations[-2][0])
    cc = cap_cell or (lambda ctr, n: color_fn(0, 0, ctr, n))
    loft(mb, rings, color_fn, smooth, cap0=(cc, a.normalized() * 0.02, a), cap1=(cc, b.normalized() * 0.02, b))


def flat_fn(name, base=3):
    f = KK.flat(name, base)
    return lambda i, k, c, n: f(n)


def blade(mb, origin, direction, length, width, thick, name, base=3, pitch=0.0, start=0.0, tip=None,
          tip_len=0.0, x_hint=(0, 0, 1)):
    """Rotorblatt als gefaster Quader entlang direction (ab Abstand start), optional farbige Spitze."""
    M = K.frame_matrix(origin, direction, x_hint=x_hint) @ Matrix.Rotation(pitch, 4, 'Y')
    body = length - tip_len
    KK.box_m(mb, M, (width, body, thick), name, base, bevel=0.45, offset=(0, start + body / 2, 0))
    if tip:
        KK.box_m(mb, M, (width * 1.02, tip_len, thick * 1.05), tip, 3, bevel=0.45,
                 offset=(0, start + body + tip_len / 2, 0))


def light(mb, p, col, r=0.12, sub=0):
    K.add_shape(mb, K.ico(sub), p, (r, r, r), None, lambda n, col=col: C(col, emit=True), smooth=True)


# ------------------------------------------------------------------ Rig-Helfer

def rig(name, heads, L=0.5):
    """Alle Bones zeigen entlang +Y, Roll 0 -> Bone-Achsen == Weltachsen. Bone-Namen mit Praefix 'b_',
    damit Node-Namen der Rotor-Objekte im GLB eindeutig bleiben."""
    bones = [('b_root', (0, 0, 0), (0, L * 2, 0), None)]
    for bn, h in heads.items():
        bones.append((bn, tuple(h), (h[0], h[1] + L, h[2]), 'b_root'))
    return KK.make_armature(name, bones)


def part(parts, arm, name, mb, bone, origin=(0, 0, 0)):
    o = KK.build(mb, name)
    o.location = Vector(origin)
    bpy.context.view_layer.update()
    KK.attach(o, arm, bone)
    parts.append(o)
    return o


def spin_action(arm, name, frames, spins):
    """spins: {bone: (achsen_index, umdrehungen_pro_loop)} - lineare Keys auf jedem Frame, nahtlos."""
    keys = []
    for f in range(frames + 1):
        pose = {}
        for b, (ax, turns) in spins.items():
            r = [0.0, 0.0, 0.0]
            r[ax] = 2 * math.pi * turns * f / frames
            pose[b] = {'rot': tuple(r)}
        keys.append((f, pose))
    return KK.make_action(arm, name, keys, linear=True)


# ------------------------------------------------------------------ 1) Hubschrauber

H_ROTOR = Vector((0, 0.0, 3.85))
H_TAIL = Vector((0.43, -7.25, 3.0))


def heli_body():
    mb = K.MB()
    secs = [(4.3, 1.55, 0.3, 0.32), (4.1, 1.6, 0.62, 0.66), (3.6, 1.7, 0.95, 0.95), (2.8, 1.8, 1.15, 1.1),
            (2.6, 1.82, 1.17, 1.12), (1.0, 1.85, 1.2, 1.15), (0.8, 1.85, 1.2, 1.15), (-0.8, 1.87, 1.17, 1.12),
            (-1.4, 1.92, 1.1, 1.05), (-2.2, 2.1, 0.8, 0.78), (-2.9, 2.25, 0.5, 0.5), (-5.0, 2.4, 0.34, 0.34),
            (-7.35, 2.55, 0.2, 0.22)]
    rings = [sring(y, zc, rx, rz, 20, 2.0, 2.3) for y, zc, rx, rz in secs]
    glass, coral, cream = C('glass'), C('coral'), C('cream')

    def col(i, k, c, n):
        y, z, ax = c.y, c.z, abs(c.x)
        if 2.8 < y < 4.15 and 1.85 < z < 2.85:
            return glass                                # Frontscheibe
        if 3.6 < y < 4.15 and 1.0 < z < 1.55 and ax > 0.25:
            return glass                                # Kinnfenster
        if (1.0 < y < 2.6 or -0.8 < y < 0.8) and ax > 0.75 and 1.75 < z < 2.7:
            return glass                                # grosse Kabinenfenster / Schiebetuer
        if y > 4.15:
            return C('coral', 3)
        if y < -2.2:
            return C('coral', 3) if n.z < -0.25 else C('cream', 4 if n.z > 0.6 else 3)
        if z < 1.3:
            return C('coral', 2 if n.z < -0.6 else 3)
        if 1.3 <= z < 1.5:
            return C('navy', 3)
        return C('cream', 4 if n.z > 0.6 else 3)

    loft(mb, rings, col, smooth=True, cap0=(coral, (0, 0.12, 0), (0, 1, 0)),
         cap1=(C('coral'), (0, -0.1, 0), (0, -1, 0)))
    # Triebwerksverkleidung oben, Auspuff, Mast
    KK.box(mb, (0, -0.7, 3.12), (1.35, 3.0, 0.7), 'coral', bevel=0.5)
    KK.box(mb, (0, 0.2, 3.5), (0.8, 1.2, 0.3), 'cream', bevel=0.5)
    for s in (-1, 1):
        KK.cyl(mb, (s * 0.55, -1.9, 3.2), (s * 0.62, -2.4, 3.3), 0.16, 8, 'grey', base=1)
    KK.cyl(mb, (0, 0, 3.6), (0, 0, 3.78), 0.16, 8, 'grey', base=2)
    # Seitenleitwerk, Hoehenleitwerk, Unterfinne
    wing(mb, [((0, -6.55, 2.45), 1.2, 0.2), ((0, -7.25, 3.75), 0.75, 0.12)], flat_fn('coral'), thick_dir=(1, 0, 0))
    wing(mb, [((0, -6.75, 2.45), 0.9, 0.16), ((0, -7.1, 1.95), 0.5, 0.1)], flat_fn('coral'), thick_dir=(1, 0, 0))
    wing(mb, [((-1.1, -5.9, 2.42), 0.55, 0.1), ((0, -5.8, 2.42), 0.65, 0.12), ((1.1, -5.9, 2.42), 0.55, 0.1)],
         flat_fn('cream'))
    # Getriebegehaeuse Heckrotor (Nabe sitzt auf H_TAIL)
    KK.cyl(mb, (0.05, H_TAIL.y, H_TAIL.z), (H_TAIL.x - 0.14, H_TAIL.y, H_TAIL.z), 0.13, 8, 'grey', base=2)
    # Kufen
    for s in (-1, 1):
        x = s * 1.15
        K.add_tube(mb, [(x, -1.9, 0.09), (x, 1.9, 0.09), (x, 2.45, 0.22), (x, 2.7, 0.48)], [0.085] * 4, 6,
                   lambda k, i: C('navy', 3), cap_cell=C('navy', 4), cap_start_cell=C('navy', 4))
        for y in (-1.1, 1.3):
            KK.cyl(mb, (x, y, 0.09), (s * 1.05, y, 0.6), 0.07, 6, 'navy', cap=False)
            KK.cyl(mb, (s * 1.05, y, 0.6), (s * 0.55, y, 0.92), 0.07, 6, 'navy', cap=False)
    # Winde mit Haken unter dem Bauch
    KK.box(mb, (0, -0.25, 0.66), (0.5, 0.6, 0.25), 'grey', base=2, bevel=0.4)
    KK.cyl(mb, (0, -0.25, 0.54), (0, -0.25, 0.36), 0.025, 4, 'tire', cap=False)
    KK.box(mb, (0, -0.25, 0.33), (0.18, 0.12, 0.1), 'yellow', bevel=0.3)
    hk = [(0, -0.25, 0.3), (0, -0.25, 0.2), (0, -0.2, 0.14), (0, -0.13, 0.17), (0, -0.12, 0.23)]
    K.add_tube(mb, hk, [0.03] * len(hk), 5, lambda k, i: C('yellow'), cap_cell=C('yellow'))
    # Lichter
    light(mb, (0, -7.0, 3.82), 'red', 0.09)
    light(mb, (0, 0.4, 0.66), 'red', 0.09)
    light(mb, (0, 3.75, 1.02), 'light', 0.12)
    return mb


def heli_main_rotor():
    mb = K.MB()
    KK.cyl(mb, (0, 0, -0.12), (0, 0, 0.12), 0.3, 10, 'grey', base=3, cap_name='grey')
    KK.cyl(mb, (0, 0, 0.12), (0, 0, 0.3), 0.18, 8, 'coral', r2=0.06)
    for s in (-1, 1):
        KK.box_m(mb, K.frame_matrix((0, 0, 0.0), (s, 0, 0), x_hint=(0, 1, 0)), (0.3, 0.7, 0.14), 'grey', 2,
                 bevel=0.4, offset=(0, 0.45, 0))
        blade(mb, (0, 0, 0.0), (s, 0, 0), 5.25, 0.42, 0.08, 'navy', 3, pitch=0.06, start=0.4, tip='coral',
              tip_len=0.55, x_hint=(0, 1, 0))
    return mb


def heli_tail_rotor():
    mb = K.MB()
    KK.cyl(mb, (-0.12, 0, 0), (0.12, 0, 0), 0.12, 8, 'grey', base=3)
    KK.cyl(mb, (0.12, 0, 0), (0.24, 0, 0), 0.08, 6, 'coral', r2=0.03)
    for s in (-1, 1):
        blade(mb, (0.04, 0, 0), (0, 0, s), 0.82, 0.2, 0.05, 'navy', 3, pitch=0.12, start=0.08, tip='coral',
              tip_len=0.18, x_hint=(0, 1, 0))
    return mb


def build_helicopter():
    KK.clear_scene()
    arm = rig('helicopter', {'b_rotor_main': H_ROTOR, 'b_rotor_tail': H_TAIL})
    parts = []
    part(parts, arm, 'helicopter_body', heli_body(), 'b_root')
    part(parts, arm, 'rotor_main', heli_main_rotor(), 'b_rotor_main', H_ROTOR)
    part(parts, arm, 'rotor_tail', heli_tail_rotor(), 'b_rotor_tail', H_TAIL)
    acts = [spin_action(arm, 'RotorSpin', 24, {'b_rotor_main': (2, 2), 'b_rotor_tail': (0, 6)}),
            spin_action(arm, 'Idle', 48, {'b_rotor_main': (2, 1), 'b_rotor_tail': (0, 3)})]
    KK.stash_actions(arm, acts)
    return arm, parts


# ------------------------------------------------------------------ 2) Buschflugzeug

P_PROP = Vector((0, 4.68, 1.55))
P_WING_Z = 2.5


def plane_body():
    mb = K.MB()
    secs = [(4.45, 1.55, 0.36, 0.36), (4.3, 1.55, 0.52, 0.52), (3.6, 1.55, 0.6, 0.62), (2.8, 1.6, 0.66, 0.72),
            (2.05, 1.62, 0.68, 0.8), (1.85, 1.62, 0.68, 0.8), (0.95, 1.62, 0.68, 0.8), (0.75, 1.62, 0.67, 0.79),
            (-0.3, 1.66, 0.6, 0.72), (-2.5, 1.82, 0.34, 0.42), (-4.2, 1.98, 0.13, 0.2)]
    rings = [sring(y, zc, rx, rz, 16, 2.2, 2.5) for y, zc, rx, rz in secs]

    def col(i, k, c, n):
        y = c.y
        a = -90 + 22.5 * (k + 0.5)
        if 2.05 < y < 2.8 and 15 < a < 165:
            return C('glass')
        if (0.95 < y < 1.85 or -0.3 < y < 0.75) and (12 < a < 60 or 120 < a < 168):
            return C('glass')
        if y > 3.6:
            return C('cream', 3)
        if k in (3, 12):
            return C('navy', 3)
        if k in (0, 1, 2, 13, 14, 15):
            return C('cream', 2 if k in (0, 15) else 3)
        return C('ochre', 4 if n.z > 0.6 else 3)

    loft(mb, rings, col, smooth=True, cap0=(C('grey', 2), (0, 0.05, 0), (0, 1, 0)),
         cap1=(C('ochre'), (0, -0.15, 0), (0, -1, 0)))
    # Auspuff
    for s in (-1, 1):
        KK.cyl(mb, (s * 0.45, 3.4, 1.05), (s * 0.5, 3.0, 0.98), 0.07, 6, 'grey', base=1)
    # Hochdecker-Fluegel mit farbigen Spitzen
    def wcol(i, k, c, n):
        if abs(c.x) > 4.9:
            return C('coral', 4 if n.z > 0.6 else 3)
        return C('cream', 4 if n.z > 0.6 else (2 if n.z < -0.6 else 3))
    st = []
    for x in (-5.5, -4.9, -3.0, 3.0, 4.9, 5.5):
        ax = abs(x)
        chord = 1.7 if ax <= 3 else 1.7 - (ax - 3) / 2.5 * 0.3
        st.append(((x, 1.95 - (1.7 - chord) * 0.3, P_WING_Z + ax * 0.025), chord, 0.24 if ax <= 3 else 0.2))
    wing(mb, st, wcol)
    # Fluegelstreben (V) zur Rumpfunterkante
    for s in (-1, 1):
        root = (s * 0.6, 1.1, 1.1)
        KK.cyl(mb, root, (s * 3.2, 1.65, P_WING_Z + 0.02), 0.05, 6, 'navy', cap=False)
        KK.cyl(mb, root, (s * 3.2, 0.6, P_WING_Z + 0.02), 0.05, 6, 'navy', cap=False)
    # Leitwerk
    wing(mb, [((-1.75, -3.35, 1.95), 0.65, 0.09), ((0, -3.1, 1.95), 0.95, 0.12), ((1.75, -3.35, 1.95), 0.65, 0.09)],
         flat_fn('cream'))
    wing(mb, [((0, -2.85, 1.95), 1.35, 0.13), ((0, -3.75, 3.1), 0.75, 0.08)], flat_fn('coral'), thick_dir=(1, 0, 0))
    # Fahrwerk: Bugrad und Hauptraeder (dicke Ballonreifen)
    KK.cyl(mb, (0, 3.5, 0.4), (0, 3.45, 1.0), 0.06, 6, 'navy', cap=False)
    for s in (-1, 1):
        KK.cyl(mb, (s * 0.16, 3.5, 0.4), (s * 0.06, 3.5, 0.62), 0.04, 4, 'navy', cap=False)
    KK.wheel(mb, (0, 3.5, 0.32), 0.32, 0.26, 12)
    for s in (-1, 1):
        KK.cyl(mb, (s * 1.12, 0.95, 0.4), (s * 0.5, 0.95, 0.98), 0.07, 6, 'navy', cap=False)
        KK.cyl(mb, (s * 1.12, 0.95, 0.4), (s * 0.5, 0.45, 0.98), 0.05, 6, 'navy', cap=False)
        KK.wheel(mb, (s * 1.25, 0.95, 0.4), 0.4, 0.34, 12)
    # Frachtbehaelter unter dem Bauch
    pod = [(1.85, 0.66, 0.1, 0.06), (1.6, 0.66, 0.3, 0.2), (1.1, 0.64, 0.42, 0.26), (-1.0, 0.66, 0.42, 0.26),
           (-1.6, 0.7, 0.28, 0.18), (-1.9, 0.73, 0.08, 0.06)]
    def pcol(i, k, c, n):
        return C('turq', 2 if n.z < -0.6 else (4 if n.z > 0.6 else 3)) if i != 2 or k % 2 else C('turq', 1)
    loft(mb, [sring(y, zc, rx, rz, 10, 2.5, 2.5) for y, zc, rx, rz in pod], pcol, smooth=False,
         cap0=(C('turq', 4), (0, 0.03, 0), (0, 1, 0)), cap1=(C('turq', 2), (0, -0.03, 0), (0, -1, 0)))
    for y in (1.0, -0.9):
        KK.box(mb, (0, y, 0.9), (0.12, 0.12, 0.12), 'navy', bevel=0.2)
    # Lichter: links rot, rechts gruen, Heck weiss
    light(mb, (-5.55, 1.15, P_WING_Z + 0.14), 'red', 0.08)
    light(mb, (5.55, 1.15, P_WING_Z + 0.14), 'green', 0.08)
    light(mb, (0, -3.95, 3.1), 'red', 0.07)
    light(mb, (0, -4.43, 1.98), 'light', 0.07)
    return mb


def plane_prop():
    mb = K.MB()
    KK.cyl(mb, (0, -0.15, 0), (0, 0.32, 0), 0.3, 10, 'coral', r2=0.05, cap_name='coral')
    for s in (-1, 1):
        blade(mb, (0, 0.05, 0), (0, 0, s), 0.85, 0.2, 0.06, 'navy', 3, pitch=0.35, start=0.12, tip='yellow',
              tip_len=0.15, x_hint=(1, 0, 0))
    return mb


def build_small_plane():
    KK.clear_scene()
    arm = rig('small_plane', {'b_prop': P_PROP})
    parts = []
    part(parts, arm, 'small_plane_body', plane_body(), 'b_root')
    part(parts, arm, 'prop', plane_prop(), 'b_prop', P_PROP)
    acts = [spin_action(arm, 'PropSpin', 24, {'b_prop': (1, 4)})]
    KK.stash_actions(arm, acts)
    return arm, parts


# ------------------------------------------------------------------ 3) Fracht-Jet

J_ENG_X = 8.6
J_ENG_Z = 5.55
J_FAN_Y = 5.0
J_HINGE = Vector((0, -8.0, 1.55))
J_SECS = [(19.75, 4.32, 0.55, 0.55), (19.55, 4.36, 1.45, 1.4), (18.8, 4.45, 2.2, 2.15), (17.5, 4.55, 2.7, 2.7),
          (16.3, 4.6, 2.9, 2.9), (15.0, 4.6, 3.0, 3.0), (-8.0, 4.6, 3.0, 3.0), (-11.5, 5.2, 2.75, 2.45),
          (-15.0, 5.7, 2.2, 1.8), (-18.0, 6.35, 1.25, 0.95), (-19.8, 6.7, 0.5, 0.36)]
J_NB = 3.2
J_RAMP_W = 1.9


def jet_body():
    mb = K.MB()
    rings = [sring(y, zc, rx, rz, 24, 2.2, J_NB) for y, zc, rx, rz in J_SECS]

    def col(i, k, c, n):
        y = c.y
        a = -90 + 15 * (k + 0.5)
        if i == 2 and (20 < a < 75 or 105 < a < 160):
            return C('glass')
        if i == 2 and 75 < a < 105:
            return C('navy', 3)
        if i == 3 and (20 < a < 50 or 130 < a < 160):
            return C('glass')
        if -15 < y < -8 and abs(c.x) < J_RAMP_W + 0.2 and n.z < -0.3:
            return C('navy', 0)                         # Laderaum hinter der Rampe
        if y > 19.5:
            return C('grey', 4)
        if k in (5, 18):
            return C('turq', 3)
        if k in (4, 19):
            return C('coral', 3)
        if k <= 3 or k >= 20:
            return C('grey', 4 if k not in (0, 23) else 3)
        return C('cream', 4 if n.z > 0.6 else 3)

    loft(mb, rings, col, smooth=True, cap0=(C('grey', 4), (0, 0.25, 0), (0, 1, 0)),
         cap1=(C('cream', 3), (0, -0.2, 0), (0, -1, 0)))
    # Fluegel-Rumpf-Uebergang und Hochdecker-Fluegel (leichte Anhedrale)
    KK.box(mb, (0, 0.6, 7.55), (3.0, 9.0, 0.9), 'cream', bevel=0.6)

    def wcol(i, k, c, n):
        if abs(c.x) > 18.6:
            return C('turq', 4 if n.z > 0.6 else 3)
        return C('cream', 4 if n.z > 0.6 else (2 if n.z < -0.6 else 3))
    st = []
    for x in (-20, -18.6, -J_ENG_X, -2.0, 2.0, J_ENG_X, 18.6, 20):
        ax = abs(x)
        t = max(0.0, (ax - 2.0) / 18.0)
        st.append(((x, 3.6 - 2.3 * t, 8.0 - 0.6 * t), 6.0 - 3.6 * t, 0.85 - 0.5 * t))
    wing(mb, st, wcol)
    # Leitwerk (T-Leitwerk)
    wing(mb, [((0, -12.6, 7.0), 6.6, 0.6), ((0, -16.9, 13.4), 3.2, 0.36)], flat_fn('turq'), thick_dir=(1, 0, 0))
    KK.box(mb, (0, -18.0, 13.25), (0.5, 2.4, 0.5), 'coral', bevel=0.5)
    st = []
    for x in (-7.5, -6.6, 0, 6.6, 7.5):
        t = abs(x) / 7.5
        st.append(((x, -16.6 - 1.6 * t, 13.55), 3.4 - 1.7 * t, 0.42 - 0.2 * t))
    wing(mb, st, lambda i, k, c, n: C('coral') if abs(c.x) > 6.6 else KK.flat('cream')(n))
    # Triebwerksgondeln mit Pylon
    for s in (-1, 1):
        x = s * J_ENG_X
        prof = [(4.55, 1.06), (5.5, 1.12), (5.66, 1.26), (5.5, 1.42), (4.5, 1.47), (1.5, 1.4), (0.0, 1.17),
                (-0.5, 0.98)]
        rings = [sring(y, J_ENG_Z, r, r, 16, xc=x) for y, r in prof]

        def ncol(i, k, c, n):
            return [C('navy', 1), C('cream', 5), C('cream', 4), C('turq', 3), C('turq', 3), C('turq', 3),
                    C('grey', 2)][i] if not (i == 4 and k in (3, 4, 11, 12)) else C('coral', 3)
        loft(mb, rings, ncol, smooth=True, cap0=(C('navy', 0), (0, -0.02, 0), (0, 1, 0)),
             cap1=(C('grey', 1), (0, -0.9, 0), (0, -1, 0)))
        KK.box(mb, (x, 2.0, 7.05), (0.45, 3.6, 0.9), 'grey', base=4, bevel=0.5)
    # Fahrwerksgondeln und Raeder
    for s in (-1, 1):
        x = s * 2.85
        sp = [(4.8, 1.75, 0.25, 0.25), (4.2, 1.6, 0.85, 0.95), (3.0, 1.55, 0.95, 1.0), (-3.0, 1.55, 0.95, 1.0),
              (-4.2, 1.6, 0.85, 0.95), (-4.8, 1.75, 0.25, 0.25)]
        loft(mb, [sring(y, zc, rx, rz, 12, 2.2, 2.6, xc=x) for y, zc, rx, rz in sp],
             lambda i, k, c, n: C('grey', 4 if n.z > 0.6 else 3), smooth=True,
             cap0=(C('grey', 3), (0, 0.05, 0), (0, 1, 0)), cap1=(C('grey', 3), (0, -0.05, 0), (0, -1, 0)))
        for y in (-1.5, 1.5):
            KK.wheel(mb, (s * 3.1, y, 0.75), 0.75, 0.55, 12)
    for s in (-1, 1):
        KK.wheel(mb, (s * 0.38, 16.0, 0.55), 0.55, 0.4, 12)
    KK.cyl(mb, (0, 16.0, 0.55), (0, 16.0, 1.9), 0.13, 6, 'navy', cap=False)
    KK.cyl(mb, (-0.6, 16.0, 0.55), (0.6, 16.0, 0.55), 0.09, 6, 'grey', base=2)
    # Bullaugen-Fenster
    for s in (-1, 1):
        for y in (13.7, 12.5, 11.3, 10.1):
            KK.box(mb, (s * 2.93, y, 5.5), (0.14, 0.55, 0.65), 'glass', bevel=0.3)
        KK.box(mb, (s * 2.96, 7.6, 3.9), (0.1, 1.3, 2.2), 'grey', base=4, bevel=0.2)  # Tuer
    # Lichter
    light(mb, (-20.1, 1.0, 7.45), 'red', 0.18)
    light(mb, (20.1, 1.0, 7.45), 'green', 0.18)
    light(mb, (0, 2.0, 8.5), 'red', 0.2)
    light(mb, (0, -16.0, 1.25 + 4.2), 'red', 0.16)
    light(mb, (0, 16.3, 1.0), 'light', 0.2)
    light(mb, (0, -19.95, 6.7), 'light', 0.14)
    return mb


def ramp_bottom_z(sec, x):
    y, zc, rx, rz = sec
    return zc - rz * max(0.0, 1 - abs(x / rx) ** J_NB) ** (1 / J_NB)


def jet_ramp():
    """Heckrampe als gekruemmte Schale, Ursprung = Scharnier (vordere Unterkante). Wird lokal um den
    Scharnierpunkt modelliert (Welt-Positionen minus J_HINGE)."""
    mb = K.MB()
    secs = [s for s in J_SECS if -15.01 < s[0] < -7.99]
    xs = [J_RAMP_W * (2 * i / 6 - 1) for i in range(7)]
    outer, inner = [], []
    for sec in secs:
        o = [mb.vert(Vector((x, sec[0], ramp_bottom_z(sec, x) - 0.06)) - J_HINGE) for x in xs]
        n = [mb.vert(Vector((x, sec[0], ramp_bottom_z(sec, x) + 0.22)) - J_HINGE) for x in xs]
        outer.append(o)
        inner.append(n)
    down = Vector((0, 0, -1))
    for si in range(len(secs) - 1):
        for i in range(6):
            q = [outer[si][i], outer[si][i + 1], outer[si + 1][i + 1], outer[si + 1][i]]
            oface(mb, q, C('grey', 3 if i not in (0, 5) else 2), down)
            q = [inner[si][i], inner[si][i + 1], inner[si + 1][i + 1], inner[si + 1][i]]
            oface(mb, q, C('yellow') if i in (0, 5) else C('grey', 5 if i % 2 else 4), Vector((0, 0, 1)))
        for i, sx in ((0, -1), (6, 1)):
            q = [outer[si][i], outer[si + 1][i], inner[si + 1][i], inner[si][i]]
            oface(mb, q, C('yellow'), Vector((sx, 0, 0)))
    for si, sy in ((0, 1), (len(secs) - 1, -1)):
        for i in range(6):
            q = [outer[si][i], outer[si][i + 1], inner[si][i + 1], inner[si][i]]
            oface(mb, q, C('yellow') if si else C('grey', 2), Vector((0, sy, 0.0)))
    return mb


def jet_fan():
    mb = K.MB()
    KK.cyl(mb, (0, -0.3, 0), (0, 0.45, 0), 0.36, 12, 'cream', r2=0.06, cap_name='cream', base=4)
    nb = 12
    for b in range(nb):
        a = 2 * math.pi * b / nb
        d = Vector((math.cos(a), 0, math.sin(a)))
        M = K.frame_matrix((0, 0, 0), d, x_hint=(0, 1, 0)) @ Matrix.Rotation(0.55, 4, 'Y')
        K.add_box_mat(mb, M, (0.34, 0.68, 0.05), lambda n: C('steel'), 0.0, (0, 0.33 + 0.34, 0))
    return mb


def ramp_open_angle(ramp_obj):
    """Winkel (rad, um +X) so dass das Rampenende knapp ueber dem Boden liegt."""
    vs = [Vector(v.co) for v in ramp_obj.data.vertices]
    for d in range(0, 600):
        a = math.radians(d * 0.1)
        R = Matrix.Rotation(a, 3, 'X')
        if min((R @ v).z for v in vs) + J_HINGE.z <= 0.04:
            return a
    return math.radians(30)


def build_cargo_jet():
    KK.clear_scene()
    fl = Vector((-J_ENG_X, J_FAN_Y, J_ENG_Z))
    fr = Vector((J_ENG_X, J_FAN_Y, J_ENG_Z))
    arm = rig('cargo_jet', {'b_fan_left': fl, 'b_fan_right': fr, 'b_ramp': J_HINGE}, L=1.0)
    parts = []
    part(parts, arm, 'cargo_jet_body', jet_body(), 'b_root')
    part(parts, arm, 'fan_left', jet_fan(), 'b_fan_left', fl)
    part(parts, arm, 'fan_right', jet_fan(), 'b_fan_right', fr)
    ramp = part(parts, arm, 'ramp', jet_ramp(), 'b_ramp', J_HINGE)
    ang = ramp_open_angle(ramp)
    acts = [spin_action(arm, 'FanSpin', 24, {'b_fan_left': (1, 3), 'b_fan_right': (1, 3)})]
    keys = []
    for f in range(49):
        t = f / 48
        e = t * t * (3 - 2 * t)
        keys.append((f, {'b_ramp': {'rot': (ang * e, 0, 0)}}))
    acts.append(KK.make_action(arm, 'RampOpen', keys, linear=True))
    KK.stash_actions(arm, acts)
    print('RAMP_OPEN_DEG', round(math.degrees(ang), 2))
    return arm, parts


# ------------------------------------------------------------------ Pruefung nach Export

def check_reimport(path, spins):
    """Importiert das GLB in eine leere Szene und prueft je Rotor-Node: Anzahl, Ursprung (Welt),
    lokale Bounding-Box-Mitte quer zur Drehachse (muss ~0 sein = Nabe im Ursprung), Ruherotation."""
    KK.clear_scene()
    bpy.ops.import_scene.gltf(filepath=path)
    for o in bpy.data.objects:
        if o.type == 'ARMATURE':
            if o.animation_data:
                o.animation_data.action = None
            for pb in o.pose.bones:
                pb.location = (0, 0, 0)
                pb.rotation_quaternion = (1, 0, 0, 0)
                pb.rotation_euler = (0, 0, 0)
    bpy.context.view_layer.update()
    res = {}
    for nm, ax in spins.items():
        objs = [o for o in bpy.data.objects if o.name == nm or o.name.startswith(nm + '.')]
        o = bpy.data.objects.get(nm)
        if o is None:
            res[nm] = {'count': 0}
            continue
        vs = [Vector(v.co) for v in o.data.vertices]
        lo = [min(v[i] for v in vs) for i in range(3)]
        hi = [max(v[i] for v in vs) for i in range(3)]
        ctr = [(lo[i] + hi[i]) / 2 for i in range(3)]
        cross = [ctr[i] for i in range(3) if i != ax]
        mw = o.matrix_world
        rot = mw.to_quaternion()
        res[nm] = {'count': len(objs), 'world_origin': [round(x, 3) for x in mw.translation],
                   'local_bbox_center': [round(x, 3) for x in ctr],
                   'hub_offset_cross_axis': round(max(abs(c) for c in cross), 4),
                   'world_rot_angle_deg': round(math.degrees(rot.angle), 3),
                   'spin_axis': 'XYZ'[ax]}
    return res


# ------------------------------------------------------------------ Main

SPECS = [
    ('helicopter', build_helicopter, 4000, ['RotorSpin', 'Idle'], {'rotor_main': 2, 'rotor_tail': 0},
     dict(ctr=(0, -0.6, 1.7), w=15.5, length=12.0, human_x=2.4, front_y=5.0)),
    ('small_plane', build_small_plane, 3500, ['PropSpin'], {'prop': 1},
     dict(ctr=(0, 0.6, 1.2), w=13.0, length=9.0, human_x=2.6, front_y=5.4)),
    ('cargo_jet', build_cargo_jet, 8000, ['FanSpin', 'RampOpen'], {'fan_left': 1, 'fan_right': 1, 'ramp': 0},
     dict(ctr=(0, 1.5, 4.5), w=47.0, length=40.0, human_x=5.0, front_y=20.5)),
]


def run(do_export=True, do_preview=True):
    os.makedirs(TMP, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    out = {}
    shots = []
    for name, builder, budget, anims, spins, pv in SPECS:
        arm, parts = builder()
        r = KK.report(parts, budget, arm)
        path = os.path.join(OUT, name + '.glb')
        if do_export:
            KK.export([arm] + parts, path)
            v = KK.verify_glb(path)
            r['glb'] = {'animations': v['animations'], 'images_embedded': v['images_embedded'],
                        'node_counts': {n: v['nodes'].count(n) for n in spins},
                        'anims_ok': sorted(v['animations']) == sorted(anims)}
        out[name] = r
        print('REPORT', name, json.dumps(r))
        if do_preview:
            hp = KK.preview_helpers(pv['length'], front_y=pv['front_y'], human_x=pv['human_x'])
            KK.rest_pose(arm)
            p = os.path.join(TMP, f'_a_{name}.png')
            KK.render_view(pv['ctr'], pv['w'], (900, 680), p, elev_deg=20, yaw_deg=145)
            shots.append(p)
            if name == 'cargo_jet':
                KK.set_pose_from_action(arm, bpy.data.actions['RampOpen'], 48)
                p = os.path.join(TMP, f'_a_{name}_ramp.png')
                KK.render_view((0, -11.0, 4.0), 34.0, (900, 680), p, elev_deg=13, yaw_deg=22)
                shots.append(p)
                KK.rest_pose(arm)
            KK.remove(hp)
    if do_preview:
        KK.grid_images(shots, PREV, 2)
    if do_export:
        checks = {}
        for name, _b, _bu, _a, spins, _pv in SPECS:
            checks[name] = check_reimport(os.path.join(OUT, name + '.glb'), spins)
        print('PIVOTS', json.dumps(checks))
        lic = os.path.join(TMP, 'LICENSE.txt')
        with open(lic, 'w', encoding='utf-8') as fh:
            fh.write('KAHLSCHLAG aircraft pack (helicopter, small_plane, cargo_jet)\n\n'
                     'License: CC0 1.0 Universal (Public Domain Dedication)\n'
                     'https://creativecommons.org/publicdomain/zero/1.0/\n\n'
                     'Own original work, generated procedurally with Blender from '
                     'scripts/blender/aircraft.py. No third-party assets are included.\n')
        files = [os.path.join(OUT, n + '.glb') for n, *_ in SPECS] + [lic]
        if os.path.exists(PREV):
            files.append(PREV)
        KK.zip_dir(files, ZIP)
    return out


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    run('noexport' not in _args, 'nopreview' not in _args)
    print('DONE')
