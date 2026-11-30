"""KAHLSCHLAG – Gebaeude (CC0, eigene Arbeit), prozedural mit dem gemeinsamen Kit.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup -P scripts/blender/buildings.py -- assets/models/buildings docs/art
Optionen nach den Pfaden: noexport, nopreview, nozip.

Erzeugt site_office, garage_hangar (Animation "DoorOpen"), helipad, windsock (Animation "Flutter",
Loop), fuel_station, log_yard (Stapel pile_1..pile_3 als eigene Objekte) und watchtower.
Blender ist Z-up, Eingang/Front zeigt nach +Y (in Godot -Z), Masse in Metern, Ursprung am Boden.
"""

import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import kahl_lowpoly as K  # noqa: E402
import kahl_kit as KK  # noqa: E402

importlib.reload(K)
importlib.reload(KK)

C, box, cyl, build, flat = KK.C, KK.box, KK.cyl, KK.build, KK.flat
Z = Vector((0, 0, 1))


# ------------------------------------------------------------------ eigene Helfer

def prism(mb, poly, ext, name, base=3):
    """Ebenes konvexes Polygon `poly` (3D-Punkte), um Vektor `ext` extrudiert."""
    poly = [Vector(p) for p in poly]
    ext = Vector(ext)
    a = [mb.vert(p) for p in poly]
    b = [mb.vert(p + ext) for p in poly]
    c = sum(poly, Vector()) / len(poly) + ext / 2
    fn = flat(name, base)

    def emit(idx):
        mb.face(idx, (0, 0), False, inside=c)
        mb.f[-1] = (mb.f[-1][0], fn(mb.normal(mb.f[-1][0])), False)

    emit(a)
    emit(b)
    n = len(a)
    for i in range(n):
        j = (i + 1) % n
        emit([a[i], a[j], b[j], b[i]])


def beam(mb, a, b, w, d, name, base=3, x_hint=(1, 0, 0)):
    """Rechteckiger Balken von a nach b (ohne Fase, 12 Dreiecke)."""
    a, b = Vector(a), Vector(b)
    M = K.frame_matrix((a + b) / 2, b - a, x_hint)
    KK.box_m(mb, M, (w, (b - a).length, d), name, base, bevel=0)


def reverse_from(mb, start):
    """Dreht die Flaechen ab Index `start` um (Innenseite sichtbar machen)."""
    for i in range(start, len(mb.f)):
        idx, cell, sm = mb.f[i]
        mb.f[i] = (idx[::-1], cell, sm)


def static_root(name, parts):
    root = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(root)
    for p in parts:
        mw = p.matrix_world.copy()
        p.parent = root
        p.matrix_world = mw
    return root


# ------------------------------------------------------------------ 1) Baucontainer-Buero

def build_site_office():
    mb = K.MB()
    HX, HY, H = 3.0, 1.25, 2.6
    # Korpus (etwas eingerueckt, Rahmen + Eckbeschlaege definieren die exakte Aussenkontur)
    box(mb, (0, 0, H / 2), (5.86, 2.36, 2.46), 'ochre', bevel=0.04)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(mb, (sx * 2.92, sy * 1.17, H / 2), (0.16, 0.16, 2.44), 'grey', 2, bevel=0)
            for z in (0.09, H - 0.09):
                box(mb, (sx * (HX - 0.09), sy * (HY - 0.09), z), (0.18, 0.18, 0.18), 'grey', 1, bevel=0)
    for z in (0.1, H - 0.1):
        for sy in (-1, 1):
            box(mb, (0, sy * 1.17, z), (5.66, 0.14, 0.16), 'grey', 2, bevel=0)
        for sx in (-1, 1):
            box(mb, (sx * 2.92, 0, z), (0.14, 2.16, 0.16), 'grey', 2, bevel=0)
    # Sicken (Rueckseite, Stirnseiten, Front zwischen Tuer/Fenstern)
    for i in range(11):
        x = -2.5 + 0.5 * i
        if 0.4 < x < 1.6:
            continue  # Platz fuer das hintere Fenster
        box(mb, (x, -1.2, H / 2), (0.18, 0.06, 2.2), 'ochre', 2, bevel=0)
    for sx in (-1, 1):
        for y in (-0.6, 0.0, 0.6):
            box(mb, (sx * 2.95, y, H / 2), (0.06, 0.18, 2.2), 'ochre', 2, bevel=0)
    for x in (-2.7, -1.0, 0.9, 2.7):
        box(mb, (x, 1.2, H / 2), (0.18, 0.06, 2.2), 'ochre', 2, bevel=0)
    # Tuer (2,05 m) mit Zarge und Griff
    box(mb, (-1.9, 1.2, 1.35), (1.15, 0.06, 2.25), 'cream', bevel=0)
    box(mb, (-1.9, 1.23, 1.37), (0.95, 0.06, 2.05), 'navy', bevel=0.2)
    box(mb, (-1.55, 1.27, 1.32), (0.14, 0.05, 0.05), 'steel', bevel=0)
    # Fenster vorne + hinten
    for x, y, s in ((0.0, 1.2, 1), (1.8, 1.2, 1), (1.0, -1.2, -1)):
        box(mb, (x, y, 1.55), (1.3 if s > 0 else 1.0, 0.06, 1.0), 'cream', bevel=0)
        box(mb, (x, y + s * 0.02, 1.55), (1.1 if s > 0 else 0.8, 0.06, 0.8), 'glass', bevel=0)
        box(mb, (x, y + s * 0.06, 1.02), (1.4 if s > 0 else 1.1, 0.14, 0.06), 'navy', bevel=0)
    # Klimageraet hinten
    box(mb, (-1.5, -1.45, 1.9), (0.8, 0.45, 0.6), 'grey', 4, bevel=0.2)
    box(mb, (-1.5, -1.68, 1.9), (0.55, 0.04, 0.4), 'navy', bevel=0)
    # Treppe mit Podest und Handlauf
    box(mb, (-1.9, 1.7, 0.17), (1.2, 0.9, 0.34), 'grey', 2, bevel=0.1)
    box(mb, (-1.9, 2.35, 0.09), (1.2, 0.45, 0.18), 'grey', 2, bevel=0.1)
    cyl(mb, (-2.45, 2.5, 0.18), (-2.45, 2.5, 1.2), 0.035, 5, 'steel', cap=False)
    cyl(mb, (-2.45, 1.3, 0.34), (-2.45, 1.3, 1.34), 0.035, 5, 'steel', cap=False)
    cyl(mb, (-2.45, 2.55, 1.2), (-2.45, 1.28, 1.36), 0.04, 5, 'steel')
    # Satellitenschuessel auf dem Dach
    cyl(mb, (1.9, -0.6, H), (1.9, -0.6, H + 0.45), 0.04, 5, 'grey', cap=False)
    d = Vector((0, 0.55, 0.83)).normalized()
    c = Vector((1.9, -0.6, H + 0.5))
    K.add_tube(mb, [c - d * 0.05, c + d * 0.16], [0.06, 0.45], 10, lambda k, i: C('cream', 2),
               cap_cell=C('cream', 4), cap_start_cell=C('cream', 2))
    cyl(mb, c + d * 0.16, c + d * 0.55, 0.02, 4, 'grey', cap=False)
    box(mb, c + d * 0.57, (0.08, 0.08, 0.08), 'navy', bevel=0)
    # Firmen-Fahnenmast (Fahne ohne Text)
    fx, fy = 3.6, 0.9
    box(mb, (fx, fy, 0.1), (0.4, 0.4, 0.2), 'grey', 2, bevel=0.2)
    cyl(mb, (fx, fy, 0.2), (fx, fy, 6.0), 0.05, 6, 'steel')
    K.add_shape(mb, K.ico(0), (fx, fy, 6.07), (0.09,) * 3, None, lambda n: C('yellow'), smooth=False)
    box(mb, (fx + 0.37, fy + 0.056, 5.45), (0.75, 0.03, 0.9), 'coral', bevel=0.2, rot=0.15)
    box(mb, (fx + 1.11, fy + 0.057, 5.45), (0.75, 0.03, 0.9), 'coral', 2, bevel=0.2, rot=-0.15)
    o = build(mb, 'site_office_body')
    return {'name': 'site_office', 'budget': 1500, 'parts': [o], 'root': static_root('site_office', [o]),
            'view': ((0.4, 0, 2.2), 10.5), 'human_x': -4.0, 'front_y': 3.1}


# ------------------------------------------------------------------ 2) Garage / Hangar

def build_garage_hangar():
    W, D, HW = 20.0, 15.0, 6.0
    fy = D / 2 - 0.2  # Mitte der Frontwand
    mb = K.MB()
    # Bodenplatte + Parkmarkierungen
    box(mb, (0, 0, 0.05), (W + 0.4, D + 0.4, 0.1), 'grey', 2, bevel=0.3)
    for x in (-2.4, 2.4):
        box(mb, (x, 0.5, 0.105), (0.18, 9.0, 0.02), 'yellow', bevel=0)
    # Waende
    box(mb, (0, -fy, HW / 2), (W, 0.4, HW), 'cream', bevel=0.25)
    for sx in (-1, 1):
        box(mb, (sx * (W / 2 - 0.2), 0, HW / 2), (0.4, D, HW), 'cream', bevel=0.25)
        box(mb, (sx * 8.5, fy, HW / 2), (3.0, 0.4, HW), 'cream', bevel=0.25)
    box(mb, (0, fy, 5.55), (14.0, 0.4, 0.9), 'cream', bevel=0.25)
    # Sockel und Eckpfeiler (Akzentfarbe)
    box(mb, (0, -fy - 0.05, 0.4), (W - 0.2, 0.4, 0.8), 'turq', 2, bevel=0)
    for sx in (-1, 1):
        box(mb, (sx * (W / 2 - 0.15), 0, 0.4), (0.4, D - 0.2, 0.8), 'turq', 2, bevel=0)
        box(mb, (sx * 8.5, fy + 0.05, 0.4), (3.0, 0.4, 0.8), 'turq', 2, bevel=0)
        for sy in (-1, 1):
            box(mb, (sx * (W / 2 - 0.25), sy * (D / 2 - 0.25), 3.05), (0.6, 0.6, 6.1), 'turq', bevel=0.25)
        box(mb, (sx * 7.15, fy + 0.05, 3.0), (0.3, 0.5, 6.0), 'turq', 4, bevel=0)
    # Giebel vorne/hinten
    for y0, e in ((fy - 0.2, 0.4), (-fy - 0.2, 0.4)):
        prism(mb, [(-W / 2, y0, HW), (W / 2, y0, HW), (0, y0, 6.75)], (0, e, 0), 'cream')
    # Dach (zwei Pultflaechen) + First
    a = math.atan2(0.9, 10.6)
    L = math.hypot(10.6, 0.9)
    for s in (-1, 1):
        M = Matrix.Translation((s * 5.3, 0, 5.95 + 0.45 + 0.08)) @ Matrix.Rotation(s * a, 4, 'Y')
        KK.box_m(mb, M, (L + 0.1, D + 0.8, 0.3), 'coral', 2, bevel=0.3)
    box(mb, (0, 0, 6.88), (0.7, D + 0.9, 0.22), 'navy', bevel=0.3)
    # Dachlueftungen
    for s in (-1, 1):
        for y in (-4.5, 0.0, 4.5):
            x = s * 4.5
            z = 6.95 - abs(x) * math.tan(a)
            cyl(mb, (x, y, z - 0.2), (x, y, z + 0.22), 0.38, 8, 'grey', base=4)
            K.add_tube(mb, [(x, y, z + 0.22), (x, y, z + 0.43)], [0.5, 0.08], 8, lambda k, i: C('navy', 4),
                       cap_start_cell=C('navy', 2))
    # Seitenfenster
    for sx in (-1, 1):
        for y in (-4.5, 0.0, 4.5):
            box(mb, (sx * (W / 2 + 0.02), y, 4.3), (0.06, 3.0, 1.1), 'navy', bevel=0)
            box(mb, (sx * (W / 2 + 0.05), y, 4.3), (0.06, 2.7, 0.85), 'glass', bevel=0)
    # Personaltuer rechts vorne, Rolltorkasten
    box(mb, (8.5, D / 2 + 0.02, 1.15), (1.2, 0.06, 2.3), 'navy', 2, bevel=0)
    box(mb, (8.5, D / 2 + 0.05, 1.1), (1.0, 0.06, 2.1), 'coral', bevel=0.2)
    box(mb, (8.15, D / 2 + 0.1, 1.05), (0.12, 0.05, 0.05), 'steel', bevel=0)
    box(mb, (0, 7.55, 5.15), (14.6, 0.7, 0.75), 'navy', bevel=0.5)
    # Licht ueber dem Tor
    box(mb, (0, 7.95, 5.62), (1.2, 0.2, 0.18), 'light', bevel=0, emit=True)
    body = build(mb, 'hangar_body')

    # Rolltor: eigenes Objekt "door", Drehpunkt oben im Torkasten
    dz = 5.15
    mb = K.MB()
    box(mb, (0, 7.4, 2.6), (14.0, 0.1, 5.0), 'ochre', bevel=0)
    for i in range(11):
        z = 0.45 + i * 0.44
        box(mb, (0, 7.46, z), (13.9, 0.06, 0.16), 'ochre', 2 if i % 2 else 1, bevel=0)
        box(mb, (0, 7.34, z), (13.9, 0.06, 0.16), 'ochre', 2, bevel=0)
    box(mb, (0, 7.4, 0.2), (14.0, 0.22, 0.2), 'navy', bevel=0)
    for x in (-5.0, 5.0):
        box(mb, (x, 7.53, 0.5), (0.5, 0.08, 0.12), 'steel', bevel=0)
    door = build(mb, 'door')

    arm = KK.make_armature('garage_hangar', [('root', (0, 0, 0), (0, 0, 1), None),
                                              ('door_bone', (0, 7.4, dz), (0, 7.4, dz + 0.5), 'root')])
    KK.attach(body, arm, 'root')
    KK.attach(door, arm, 'door_bone')
    # Bone-Y zeigt nach Welt +Z: Skalierung in Bone-Y staucht das Tor nach oben in den Kasten
    closed = {'door_bone': {'scale': (1, 1, 1)}}
    opened = {'door_bone': {'scale': (1, 0.035, 1)}}
    act = KK.make_action(arm, 'DoorOpen', [(1, closed), (6, closed), (54, opened), (60, opened)])
    KK.stash_actions(arm, [act])
    return {'name': 'garage_hangar', 'budget': 2500, 'parts': [body, door], 'arm': arm,
            'view': ((0, 0, 3.0), 30), 'human_x': 11.6, 'front_y': 8.3,
            'panels': [('closed', None, 1), ('DoorOpen', 'DoorOpen', 60)]}


# ------------------------------------------------------------------ 3) Hubschrauberlandeplatz

def build_helipad():
    mb = K.MB()
    R, sides = 8.0, 24
    top = 0.32
    rings = K.add_tube(mb, [(0, 0, 0), (0, 0, 0.24), (0, 0, top)], [R, R, R - 0.15], sides,
                       lambda k, i: C('grey', 2 if i == 0 else 3), phase=math.pi / sides)
    K.add_disc(mb, rings[-1], (0, 0, top), (0, 0, -1),
               [(0.96, C('grey', 4)), (0.9, C('yellow')), (0.7, C('grey', 4)), (0.64, C('cream', 4))],
               C('grey', 4))
    # "H" aus flachen, eingelegten Platten (keine Schrift)
    for sx in (-1, 1):
        box(mb, (sx * 1.6, 0, top + 0.005), (0.8, 5.0, 0.03), 'cream', bevel=0)
    box(mb, (0, 0, top + 0.005), (2.4, 0.8, 0.03), 'cream', bevel=0)
    # Randbefeuerung
    n = 16
    for i in range(n):
        ang = 2 * math.pi * (i + 0.5) / n
        box(mb, (math.cos(ang) * (R - 0.42), math.sin(ang) * (R - 0.42), top + 0.04), (0.24, 0.24, 0.12),
            'glow', bevel=0, rot=ang, emit=True)
    o = build(mb, 'helipad_body')
    return {'name': 'helipad', 'budget': 800, 'parts': [o], 'root': static_root('helipad', [o]),
            'view': ((0, 0, 0.3), 22), 'human_x': 9.0, 'front_y': 8.4}


# ------------------------------------------------------------------ 4) Windsack

def build_windsock():
    PZ = 4.8
    mb = K.MB()
    box(mb, (0, 0, 0.1), (0.6, 0.6, 0.2), 'grey', 2, bevel=0.2)
    cyl(mb, (0, 0, 0.2), (0, 0, 5.1), 0.06, 6, 'steel', cap=True)
    cyl(mb, (0, 0, PZ - 0.08), (0, 0, PZ + 0.08), 0.1, 6, 'navy', cap=True)
    pole = build(mb, 'pole')

    mb = K.MB()
    box(mb, (0.08, 0, PZ), (0.18, 0.06, 0.06), 'navy', bevel=0)
    xs = [0.16, 0.55, 0.95, 1.35, 1.75]
    rs = [0.32, 0.28, 0.23, 0.19, 0.15]
    zs = [0.0, -0.04, -0.1, -0.18, -0.28]
    pts = [(x, 0, PZ + dz) for x, dz in zip(xs, zs)]
    K.add_tube(mb, pts, rs, 8, lambda k, i: C('coral', 3) if i % 2 == 0 else C('cream', 3), ref_up=(0, 0, 1))
    start = len(mb.f)
    K.add_tube(mb, pts, [r * 0.97 for r in rs], 8,
               lambda k, i: C('coral', 1) if i % 2 == 0 else C('cream', 1), ref_up=(0, 0, 1))
    reverse_from(mb, start)
    sock = build(mb, 'sock')

    arm = KK.make_armature('windsock', [('root', (0, 0, 0), (0, 0, 1), None),
                                         ('sock_bone', (0, 0, PZ), (0.5, 0, PZ), 'root')])
    KK.attach(pole, arm, 'root')
    KK.attach(sock, arm, 'sock_bone')
    # Bone entlang Welt +X: lokales Z = Welt Z (Gieren um den Mast), lokales X = Welt -Y (Nicken)
    keys = []
    N = 48
    for f in range(N + 1):
        t = 2 * math.pi * f / N
        yaw = 0.14 * math.sin(t) + 0.05 * math.sin(3 * t + 1.0)
        pitch = 0.05 * math.sin(2 * t + 0.4) + 0.03 * math.sin(4 * t)
        roll = 0.12 * math.sin(2 * t + 2.0)
        sl = 1.0 + 0.04 * math.sin(3 * t + 0.7)
        keys.append((f, {'sock_bone': {'rot': (pitch, roll, yaw), 'scale': (1 + 0.03 * math.sin(4 * t), sl, 1)}}))
    act = KK.make_action(arm, 'Flutter', keys, linear=True)
    KK.stash_actions(arm, [act])
    return {'name': 'windsock', 'budget': 300, 'parts': [pole, sock], 'arm': arm,
            'view': ((0.5, 0, 2.6), 8.5), 'human_x': -1.2, 'front_y': 1.0,
            'panels': [('Flutter', 'Flutter', 12)]}


# ------------------------------------------------------------------ 5) Tankstelle

def build_fuel_station():
    mb = K.MB()
    box(mb, (0, 0, 0.075), (4.0, 2.8, 0.15), 'grey', 2, bevel=0.3)
    # Tank auf Gestell (Schwerkraft-Tank)
    tx0, tx1, tz, tr, ty = -1.7, 1.1, 2.15, 0.8, -0.35
    K.add_tube(mb, [(tx0, ty, tz), (tx0 + 0.12, ty, tz), (tx1 - 0.12, ty, tz), (tx1, ty, tz)],
               [tr * 0.82, tr, tr, tr * 0.82], 14, lambda k, i: C('coral', 3 if i == 1 else 2),
               cap_cell=C('coral', 2), cap_start_cell=C('coral', 2), ref_up=(0, 0, 1))
    for x in (tx0 + 0.55, tx1 - 0.55):
        cyl(mb, (x - 0.07, ty, tz), (x + 0.07, ty, tz), tr + 0.03, 14, 'cream', cap=False)
    box(mb, (-0.3, ty + tr - 0.02, tz), (0.9, 0.08, 0.55), 'cream', 4, bevel=0)  # leere Plakette
    cyl(mb, (-0.3, ty, tz + tr - 0.05), (-0.3, ty, tz + tr + 0.12), 0.25, 8, 'grey', base=4)
    cyl(mb, (0.6, ty, tz + tr - 0.05), (0.6, ty, tz + 1.25), 0.05, 6, 'steel', cap=False)
    K.add_tube(mb, [(0.6, ty, tz + 1.25), (0.6, ty, tz + 1.4)], [0.11, 0.02], 6, lambda k, i: C('navy', 3),
               cap_start_cell=C('navy', 2))
    # Gestell
    for x in (-1.3, 0.7):
        for y in (-1.0, 0.3):
            box(mb, (x, ty + (y + 0.35), 0.8), (0.16, 0.16, 1.3), 'grey', 1, bevel=0)
        box(mb, (x, ty, 1.48), (0.24, 1.6, 0.18), 'grey', 1, bevel=0)
        K.add_tube(mb, [(x - 0.1, ty, tz), (x + 0.1, ty, tz)], [tr + 0.02, tr + 0.02], 14,
                   lambda k, i: C('grey', 1), ref_up=(0, 0, 1))
        beam(mb, (x, ty - 0.65, 0.3), (x, ty + 0.65, 1.35), 0.07, 0.07, 'grey', 2)
    for y in (-1.0, 0.3):
        beam(mb, (-1.3, ty + y + 0.35, 0.35), (0.7, ty + y + 0.35, 1.3), 0.07, 0.07, 'grey', 2, x_hint=(0, 1, 0))
    # Leiter am Tankende
    for y in (ty - 0.22, ty + 0.22):
        beam(mb, (tx1 + 0.35, y, 0.15), (tx1 + 0.05, y, tz + tr + 0.3), 0.06, 0.06, 'steel', x_hint=(0, 1, 0))
    for i in range(6):
        f = (i + 1) / 7
        z = 0.15 + f * (tz + tr + 0.15)
        x = tx1 + 0.35 - f * 0.3
        box(mb, (x, ty, z), (0.05, 0.44, 0.05), 'steel', bevel=0)
    # Zapfsaeule vorne rechts
    px, py = 1.15, 0.8
    box(mb, (px, py, 0.95), (0.7, 0.5, 1.6), 'turq', bevel=0.2)
    box(mb, (px, py, 1.9), (0.8, 0.6, 0.3), 'cream', bevel=0.3)
    box(mb, (px, py + 0.26, 1.35), (0.45, 0.04, 0.3), 'glass', bevel=0)
    box(mb, (px, py + 0.26, 0.6), (0.5, 0.04, 0.5), 'turq', 4, bevel=0)
    box(mb, (px + 0.38, py + 0.05, 1.05), (0.08, 0.18, 0.3), 'navy', bevel=0)
    K.add_tube(mb, [(px + 0.4, py + 0.05, 1.0), (px + 0.65, py + 0.15, 0.6), (px + 0.6, py + 0.25, 0.3),
                    (px + 0.42, py + 0.15, 0.85)], [0.04] * 4, 5, lambda k, i: C('tire'))
    # Rohr vom Tank zur Saeule
    cyl(mb, (0.3, ty, tz - tr), (0.3, ty, 0.35), 0.05, 6, 'steel', cap=False)
    cyl(mb, (0.3, ty, 0.35), (px, py - 0.1, 0.35), 0.05, 6, 'steel', cap=False)
    # Anfahrschutz
    for x in (px - 0.65, px + 0.65):
        cyl(mb, (x, py + 0.55, 0.15), (x, py + 0.55, 1.0), 0.08, 8, 'yellow')
        cyl(mb, (x, py + 0.55, 0.55), (x, py + 0.55, 0.7), 0.085, 8, 'navy', cap=False)
    o = build(mb, 'fuel_station_body')
    return {'name': 'fuel_station', 'budget': 1000, 'parts': [o], 'root': static_root('fuel_station', [o]),
            'view': ((0, 0, 1.6), 7.0), 'human_x': -2.6, 'front_y': 1.7}


# ------------------------------------------------------------------ 6) Holzlagerplatz

def log_pile(rng, rows=(5, 4, 3, 2), length=6.0):
    mb = K.MB()
    r0 = 0.29
    for ri, cnt in enumerate(rows):
        z = r0 + ri * 2 * r0 * 0.87
        for j in range(cnt):
            y = (j - (cnt - 1) / 2) * 2 * r0
            r = r0 * rng.uniform(0.86, 1.0)
            x0 = -length / 2 + rng.uniform(-0.2, 0.2)
            x1 = length / 2 + rng.uniform(-0.2, 0.2)
            bark = rng.choice((1, 2, 2, 3))
            K.add_tube(mb, [(x0, y, z), (x1, y, z)], [r, r], 8,
                       lambda k, i, b=bark: C('wood', b - (1 if k % 3 == 0 else 0)),
                       cap_cell=C('wood', 6), cap_start_cell=C('wood', 6), phase=rng.uniform(0, 1),
                       ref_up=(0, 0, 1))
    return mb


def build_log_yard():
    W, D = 25.0, 15.0
    hx, hy = W / 2 - 0.1, D / 2 - 0.1
    mb = K.MB()
    box(mb, (0, 0, 0.02), (W - 0.2, D - 0.2, 0.04), 'wood', 5, bevel=0)
    # Zaun: Pfosten + zwei Latten, Tor-Oeffnung vorne (x -3..3)
    gate = 3.0
    posts = []
    for i in range(11):
        posts.append((-hx + i * (2 * hx) / 10, -hy))
    for i in range(1, 6):
        for sx in (-1, 1):
            posts.append((sx * hx, -hy + i * (2 * hy) / 6))
    for i in range(5):
        x = hx - i * (hx - gate) / 4
        posts += [(x, hy), (-x, hy)]
    for x, y in posts:
        box(mb, (x, y, 0.8), (0.18, 0.18, 1.6), 'wood', 2, bevel=0)
    for z in (0.6, 1.25):
        box(mb, (0, -hy, z), (2 * hx, 0.08, 0.14), 'wood', 3, bevel=0)
        for sx in (-1, 1):
            box(mb, (sx * hx, 0, z), (0.08, 2 * hy, 0.14), 'wood', 3, bevel=0)
            box(mb, (sx * (gate + hx) / 2, hy, z), (hx - gate, 0.08, 0.14), 'wood', 3, bevel=0)
    # Torpfosten + offene Torfluegel (nach aussen geschwenkt)
    for sx in (-1, 1):
        box(mb, (sx * gate, hy, 1.0), (0.26, 0.26, 2.0), 'navy', bevel=0.2)
        box(mb, (sx * gate, hy, 2.05), (0.34, 0.34, 0.1), 'coral', bevel=0)
        ang = sx * math.radians(80)
        hinge = Vector((sx * (gate - 0.18), hy + 0.18, 0))
        dirv = Vector((-sx * math.cos(math.radians(80)), math.sin(math.radians(80)), 0))
        wl = 2.8
        M = Matrix.Translation(hinge) @ Matrix.Rotation(-ang, 4, 'Z')
        for z in (0.45, 1.35):
            KK.box_m(mb, M, (wl, 0.08, 0.14), 'coral', bevel=0, offset=(-sx * wl / 2, 0, z))
        for xo in (0.05, wl - 0.05):
            KK.box_m(mb, M, (0.1, 0.1, 1.3), 'coral', 2, bevel=0, offset=(-sx * xo, 0, 0.9))
        e1 = hinge + dirv * 0.05 + Z * 0.45
        e2 = hinge + dirv * (wl - 0.05) + Z * 1.35
        beam(mb, e1, e2, 0.07, 0.07, 'cream', x_hint=(0, 0, 1))
    body = build(mb, 'log_yard_body')
    parts = [body]
    rng = random.Random(11)
    for i, px in enumerate((-8.0, 0.0, 8.0)):
        o = build(log_pile(rng), 'pile_%d' % (i + 1))
        o.location = (px, -3.6, 0)
        parts.append(o)
    bpy.context.view_layer.update()
    return {'name': 'log_yard', 'budget': 3000, 'parts': parts, 'root': static_root('log_yard', parts),
            'view': ((0, 0, 0.5), 33), 'human_x': 13.6, 'front_y': 8.6}


# ------------------------------------------------------------------ 7) Waldwachturm

def build_watchtower():
    mb = K.MB()
    PZ = 9.0   # Plattform-Unterkante
    b, t = 2.0, 1.35
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(mb, (sx * b, sy * b, 0.15), (0.5, 0.5, 0.3), 'grey', 3, bevel=0.2)
            beam(mb, (sx * b, sy * b, 0.0), (sx * t, sy * t, PZ), 0.26, 0.26, 'wood', 2)
    # Ringriegel und Kreuzverbaende
    def at(z):
        return b + (t - b) * z / PZ
    for z in (4.5, PZ - 0.2):
        h = at(z)
        for s in (-1, 1):
            box(mb, (0, s * h, z), (2 * h + 0.2, 0.14, 0.18), 'wood', 3, bevel=0)
            box(mb, (s * h, 0, z), (0.14, 2 * h + 0.2, 0.18), 'wood', 3, bevel=0)
    for z0, z1 in ((0.4, 4.5), (4.5, PZ - 0.2)):
        h0, h1 = at(z0), at(z1)
        for s in (-1, 1):
            for d in (-1, 1):
                beam(mb, (-d * h0, s * (h0 + 0.03), z0), (d * h1, s * (h1 + 0.03), z1), 0.1, 0.1, 'wood', 4,
                     x_hint=(0, 1, 0))
                beam(mb, (s * (h0 + 0.03), -d * h0, z0), (s * (h1 + 0.03), d * h1, z1), 0.1, 0.1, 'wood', 4,
                     x_hint=(1, 0, 0))
    # Plattform, Bruestung (vorne Luecke fuer die Leiter)
    box(mb, (0, 0, PZ + 0.13), (3.5, 3.5, 0.26), 'wood', 4, bevel=0.2)
    DZ = PZ + 0.26
    rh = 1.0
    for s in (-1, 1):
        box(mb, (0, -1.68, DZ + rh / 2), (3.4, 0.1, rh), 'wood', 3, bevel=0.15) if s < 0 else None
        box(mb, (s * 1.68, 0, DZ + rh / 2), (0.1, 3.4, rh), 'wood', 3, bevel=0.15)
        box(mb, (s * 1.08, 1.68, DZ + rh / 2), (1.24, 0.1, rh), 'wood', 3, bevel=0.15)
    for s in (-1, 1):
        box(mb, (0, s * 1.68, DZ + rh + 0.04), (3.56, 0.18, 0.08), 'wood', 1, bevel=0) if s < 0 else None
        box(mb, (s * 1.68, 0, DZ + rh + 0.04), (0.18, 3.56, 0.08), 'wood', 1, bevel=0)
        box(mb, (s * 1.08, 1.68, DZ + rh + 0.04), (1.24, 0.18, 0.08), 'wood', 1, bevel=0)
    # Dachpfosten + Pyramidendach
    RZ = 11.1
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(mb, (sx * 1.6, sy * 1.6, (DZ + RZ) / 2), (0.16, 0.16, RZ - DZ), 'wood', 2, bevel=0)
    K.add_tube(mb, [(0, 0, RZ), (0, 0, RZ + 0.15), (0, 0, 11.9)], [2.8, 2.8, 0.05], 4,
               lambda k, i: C('coral', 3 if i == 1 else 2), phase=math.pi / 4, cap_start_cell=C('coral', 1),
               cap_cell=C('coral', 2))
    box(mb, (0, 0, 11.95), (0.12, 0.12, 0.1), 'navy', bevel=0)
    # Leiter (angelehnt, vorne +Y)
    lb, lt = Vector((0, 3.0, 0.04)), Vector((0, 1.78, DZ))
    for x in (-0.3, 0.3):
        beam(mb, lb + Vector((x, 0, 0)), lt + Vector((x, 0, 0)), 0.07, 0.1, 'wood', 1, x_hint=(1, 0, 0))
        beam(mb, lt + Vector((x, -0.02, 0)), lt + Vector((x, -0.06, 1.1)), 0.07, 0.07, 'wood', 1)
    n = 28
    for i in range(1, n):
        p = lb.lerp(lt, i / n)
        box(mb, (0, p.y, p.z), (0.6, 0.06, 0.06), 'wood', 3, bevel=0)
    o = build(mb, 'watchtower_body')
    return {'name': 'watchtower', 'budget': 1500, 'parts': [o], 'root': static_root('watchtower', [o]),
            'view': ((0, 0, 6.2), 20), 'human_x': 3.4, 'front_y': 3.4}


BUILDERS = [build_site_office, build_garage_hangar, build_helipad, build_windsock, build_fuel_station,
            build_log_yard, build_watchtower]


# ------------------------------------------------------------------ Main

def run(out_dir, prev_dir, do_export=True, do_preview=True, do_zip=True):
    root_dir = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
    tmp = os.path.join(root_dir, 'build', 'tmp_buildings')
    os.makedirs(tmp, exist_ok=True)
    os.makedirs(out_dir, exist_ok=True)
    reps, shots, glbs = {}, [], []
    for builder in BUILDERS:
        KK.clear_scene()
        info = builder()
        name = info['name']
        arm = info.get('arm')
        r = KK.report(info['parts'], info['budget'], arm)
        path = os.path.join(out_dir, name + '.glb')
        if do_export:
            if arm:
                KK.rest_pose(arm)
                KK.export([arm] + info['parts'], path)
            else:
                KK.export([info['root']] + info['parts'], path, animations=False)
            r['glb'] = KK.verify_glb(path)
            glbs.append(path)
        reps[name] = r
        print('REPORT', name, r)
        if do_preview:
            (cx, cy, cz), w = info['view']
            ext = max(r['size_xyz'][0], r['size_xyz'][1])
            helpers = KK.preview_helpers(min(ext, 12), x=cx, front_y=info['front_y'], human_x=info['human_x'])
            for label, act_name, frame in info.get('panels', [(None, None, 1)]):
                if arm is not None:
                    if act_name:
                        KK.set_pose_from_action(arm, bpy.data.actions[act_name], frame)
                    else:
                        KK.rest_pose(arm)
                ttl = name + (' / ' + label if label else '')
                hz = cz + w * 0.37
                tobj = KK.title(ttl, (cx, cy, hz), w * 0.045, rot_z=math.radians(145))
                pth = os.path.join(tmp, '_b_%02d.png' % len(shots))
                KK.render_view((cx, cy, cz), w, (800, 640), pth)
                KK.remove([tobj])
                shots.append(pth)
            KK.remove(helpers)
    if do_preview:
        prev = os.path.join(prev_dir, 'preview_buildings.png')
        KK.grid_images(shots, prev, 4)
    if do_zip and do_export:
        lic = os.path.join(tmp, 'LICENSE.txt')
        with open(lic, 'w', encoding='utf-8') as fh:
            fh.write('KAHLSCHLAG buildings asset pack\n\n'
                     'site_office, garage_hangar, helipad, windsock, fuel_station, log_yard, watchtower\n'
                     '(.glb models and preview image)\n\n'
                     'Own original work, generated procedurally with scripts/blender/buildings.py.\n'
                     'No third-party assets are included.\n\n'
                     'License: CC0 1.0 Universal (Public Domain Dedication)\n'
                     'https://creativecommons.org/publicdomain/zero/1.0/\n')
        files = glbs + [lic]
        prev = os.path.join(prev_dir, 'preview_buildings.png')
        if os.path.exists(prev):
            files.append(prev)
        KK.zip_dir(files, os.path.join(root_dir, 'build', 'asset_packs', 'buildings.zip'))
    return reps


if __name__ == '__main__' and '--' in sys.argv:
    _args = sys.argv[sys.argv.index('--') + 1:]
    _out = os.path.abspath(_args[0]) if _args else os.path.abspath('assets/models/buildings')
    _prev = os.path.abspath(_args[1]) if len(_args) > 1 and _args[1] not in ('noexport', 'nopreview', 'nozip') \
        else os.path.abspath('docs/art')
    run(_out, _prev, 'noexport' not in _args, 'nopreview' not in _args, 'nozip' not in _args)
    print('DONE')
