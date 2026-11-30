"""KAHLSCHLAG – Werkzeug-Leiter, Teil B (CC0, eigene Arbeit): Fuchsschwanz, Beil, Spaltaxt, Kettensaege.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/ladder_tools_b.py -- [noexport] [nopreview] [handsaw ...]
Erzeugt assets/models/tools/ladder/{handsaw,hatchet,splitting_axe,chainsaw}.glb und
docs/art/preview_ladder_tools_b.png.

Konventionen (wie scripts/blender/tools_fp.py): Meter, Blender Z-up (glTF Y-up), Arbeitsende entlang +Y,
oben +Z, Ursprung = Griffpunkt der rechten Hand. Eine gemeinsame 256x256-Palette (`build_palette`).
Jede Datei: Armatur mit Bone `root` im Griffpunkt (Bewegung des ganzen Werkzeugs), Actions bei 24 fps:
  idle    48 Frames, nahtloser Atem-/Schwank-Loop
  strike  10 Frames (0,4 s), Start == Ende
  inspect 36 Frames (1,5 s): anheben, zur Kamera drehen, zurueck
handsaw        Blatt 55 cm, Zahnreihe unten (-Z), geschlossener Holz-Pistolengriff mit 3 Schrauben.
               strike = Saegezug: nach vorn (+Y) schieben und zurueckziehen. Empty `hit` (Zahnreihe Mitte).
hatchet        Beil, Kopf mit Schneide nach -X. Lederschlaufe durch das Loch am Stielende haengt am Bone
               `loop` (pendelt). strike = Ausholen, schneller Hieb. Empty `hit` (Schneide).
splitting_axe  Keilkopf (Wangen dunkler), gelb-schwarzer Kunststoffstiel. strike = schwerer Hieb.
               Empty `hit`.
chainsaw       Geometrie und Kette aus tools_fp.py (umgefaerbt auf die grosse Palette, ohne Logo).
               Bones: root > body > chain_* (Kette, geskinnt), cord (Seil, skaliert entlang Bone-Y),
               pull_handle (Zuggriff, faehrt entlang Bone-Y). Empties `exhaust` (Auspuff-Auslass, am
               Bone body, Abgas zeigt nach +Y) und `hit` (Schwert-Unterseite).
               Actions: idle (Motor aus), start (Seilzug 40 cm, 30 Frames), idle_running (8 Frames, Kette
               laeuft genau eine Gliedteilung), strike (10 Frames, Kette eine Teilung), inspect.
Die Faust in der Vorschau ist nur ein Vorschau-Requisit und wird nicht exportiert.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

_HERE = os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.'))))
ROOT = os.path.abspath(os.path.join(_HERE, '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'scripts', 'blender'))
import importlib  # noqa: E402

import kahl_kit as KK  # noqa: E402
import tools_fp as TF  # noqa: E402  (laedt KK neu -> danach erst auf die grosse Palette umschalten)

KK.use_big_palette()
K = KK.K
C = KK.C

FPS = 24
IDLE_N = 48
STRIKE_N = 10
INSPECT_N = 36


# ------------------------------------------------------------------ allgemeine Helfer

def seg_box(mb, a, b, size_xz, name, base=3, bevel=0.35, over=0.0):
    """Gefaster Quader von Punkt a nach Punkt b (Laengsachse = lokal Y), Querschnitt size_xz (X, Z)."""
    a, b = Vector(a), Vector(b)
    d = b - a
    M = K.frame_matrix((a + b) / 2, d, x_hint=(1, 0, 0))
    KK.box_m(mb, M, (size_xz[0], d.length + over, size_xz[1]), name, base=base, bevel=bevel)


def sway_keys(n, bone_fn):
    """Lineare Keys alle 2 Frames, bone_fn(phase 0..2pi) -> pose-dict. Nahtlos (Frame n == Frame 0)."""
    keys = []
    for f in range(0, n + 1, 2):
        keys.append((f, bone_fn(2 * math.pi * f / n)))
    keys[-1] = (n, bone_fn(0.0))
    return keys


def root_sway(ph, amp=1.0):
    return {'loc': (0.0012 * amp * math.sin(ph), 0.0, 0.0028 * amp * math.sin(ph)),
            'rot': (0.010 * amp * math.sin(ph + 0.6), 0.008 * amp * math.sin(ph + 1.7), 0.006 * amp * math.sin(ph))}


def flipped_faces(obj):
    """Anzahl Flaechen, deren Normale nach recalc_face_normals umklappt (0 = alle zeigen nach aussen)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    before = [f.normal.copy() for f in bm.faces]
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    n = sum(1 for f, v in zip(bm.faces, before) if f.normal.dot(v) < 0)
    bm.free()
    return n


def rig_single(name, mesh_obj, extra_bones=()):
    arm = KK.make_armature(name, [('root', (0, 0, 0), (0, 0.1, 0), None)] + list(extra_bones))
    KK.attach(mesh_obj, arm, 'root')
    for b in arm.data.bones:
        b.use_deform = False
    return arm


# ------------------------------------------------------------------ 6. Fuchsschwanz

SAW_D = Vector((0, 0.3, 1)).normalized()     # Achse des hinteren Griffholms (unten -> oben)


def build_handsaw():
    KK.clear_scene()
    mb = K.MB()
    # Blatt: Trapez, Ruecken faellt zur Spitze hin ab
    y0, y1, zb = 0.075, 0.625, -0.085
    TF.prism(mb, Matrix(), [(y0, zb), (y1, zb), (y1, -0.022), (y0, 0.045)], 0.0022,
             lambda n, k: C('stainless') if k == 'side' else C('steel', 5))
    # Zahnreihe unten (-Z): geschlossener Zickzack-Streifen, Zaehne leicht zur Spitze geneigt (Stossschnitt)
    nt, ty0, ty1 = 42, 0.09, 0.62
    p = (ty1 - ty0) / nt
    zbase, ztip, hw = zb + 0.003, zb - 0.0095, 0.0017
    for i in range(nt):
        ty = ty0 + (i + 0.72) * p
        tip = (mb.vert((-hw * 0.6, ty, ztip)), mb.vert((hw * 0.6, ty, ztip)))
        cen = Vector((0, ty0 + (i + 0.5) * p, (zbase + ztip) / 2 + 0.002))
        a = (mb.vert((-hw, ty0 + i * p, zbase)), mb.vert((hw, ty0 + i * p, zbase)))
        b = (mb.vert((-hw, ty0 + (i + 1) * p, zbase)), mb.vert((hw, ty0 + (i + 1) * p, zbase)))
        dark, lite = C('steel', 2), C('steel', 4)
        mb.face([a[0], b[0], tip[0]], lite, False, inside=cen)
        mb.face([a[1], b[1], tip[1]], lite, False, inside=cen)
        mb.face([a[0], tip[0], tip[1], a[1]], dark, False, inside=cen)
        mb.face([b[0], b[1], tip[1], tip[0]], dark, False, inside=cen)
        mb.face([a[0], a[1], b[1], b[0]], dark, False, inside=cen)
    # Geschlossener Pistolengriff (Holz), Griffholm im Ursprung
    gb, gt = -SAW_D * 0.068, SAW_D * 0.062
    K.add_tube(mb, [gb, -SAW_D * 0.05, SAW_D * 0.045, gt], [0.0155, 0.0165, 0.0165, 0.0155], 8,
               lambda k, i: C('wood', 4 if math.cos(2 * math.pi * k / 8) > 0.3 else 3), smooth=True)
    ft, fb = Vector((0, 0.112, 0.066)), Vector((0, 0.118, -0.078))
    seg_box(mb, gt + Vector((0, -0.008, 0.002)), ft + Vector((0, 0.01, 0)), (0.026, 0.024), 'wood', base=3,
            over=0.0)                                                    # oberer Bogen
    seg_box(mb, Vector((0, 0.108, 0.072)), Vector((0, 0.115, -0.084)), (0.027, 0.05), 'wood', base=2,
            bevel=0.3)                                                   # vordere Wange (klemmt das Blatt)
    seg_box(mb, fb, gb + Vector((0, 0.004, -0.004)), (0.026, 0.024), 'wood', base=3)   # unterer Bogen
    seg_box(mb, gb + Vector((0, 0.012, -0.004)), gb + Vector((0, -0.034, -0.03)), (0.026, 0.026), 'wood',
            base=2, bevel=0.45)                                          # Horn hinten unten
    seg_box(mb, gt + Vector((0, 0.008, -0.004)), gt + Vector((0, -0.026, 0.012)), (0.025, 0.022), 'wood',
            base=4, bevel=0.45)                                          # Daumenauflage oben
    # 3 Schrauben (Messing) durch Wange und Blatt
    for (sy, sz) in ((0.104, 0.040), (0.122, -0.010), (0.104, -0.058)):
        KK.cyl(mb, (-0.0155, sy, sz), (0.0155, sy, sz), 0.0062, 6, 'label_gold', cap_name='label_gold')
    obj = KK.build(mb, 'handsaw_mesh')
    arm = rig_single('handsaw', obj)
    hit = KK.empty('hit', (0, 0.36, ztip), arm, 'root')
    acts = [
        KK.make_action(arm, 'idle', sway_keys(IDLE_N, lambda ph: {'root': root_sway(ph)}), linear=True),
        KK.make_action(arm, 'strike', [
            (0, {}),
            (2, {'root': {'loc': (0, 0.06, -0.006), 'rot': (-0.03, 0, 0.0)}}),
            (5, {'root': {'loc': (0, 0.15, -0.016), 'rot': (-0.06, 0.02, 0.0)}}),
            (8, {'root': {'loc': (0, 0.04, -0.004), 'rot': (-0.015, 0, 0.0)}}),
            (10, {})]),
        KK.make_action(arm, 'inspect', [
            (0, {}),
            (9, {'root': {'loc': (-0.04, 0.04, 0.07), 'rot': (0.22, -0.30, 0.80)}}),
            (18, {'root': {'loc': (-0.045, 0.04, 0.075), 'rot': (0.28, -0.50, 0.88)}}),
            (27, {'root': {'loc': (-0.04, 0.04, 0.07), 'rot': (0.20, -0.26, 0.76)}}),
            (36, {})]),
    ]
    KK.stash_actions(arm, acts)
    return arm, [obj], [hit]


# ------------------------------------------------------------------ 7. Beil

def build_hatchet():
    KK.clear_scene()
    mb = K.MB()
    top = 0.272
    table = [(-0.078, 0.0185, 0.0145), (-0.07, 0.0205, 0.016), (-0.056, 0.0182, 0.0142), (-0.03, 0.0165, 0.013),
             (0.06, 0.0155, 0.012), (0.16, 0.0148, 0.0115), (0.23, 0.016, 0.0122), (top, 0.0168, 0.0128)]
    ys = [-0.078, -0.07, -0.056, -0.03, 0.06, 0.16, 0.23, top]
    rings = [(0.0, y, 0.0, *TF.ring_at(table, y)) for y in ys]

    def hcell(i, k):
        if i == 0:
            return C('wood_light', 2)
        return C('wood_light', 4 if math.sin(2 * math.pi * k / 8) > 0.3 else 3)
    TF.oval_tube(mb, rings, 8, hcell, cap_start=C('wood_light', 1), cap_end=C('wood_light', 2))
    KK.box(mb, (0, top + 0.002, 0), (0.022, 0.004, 0.0035), 'steel', base=4, bevel=0.0)
    # Messing-Oese im Loch am Stielende (Schlaufe laeuft hindurch)
    KK.cyl(mb, (-0.0225, -0.06, 0), (0.0225, -0.06, 0), 0.0058, 6, 'wood_dark', base=1, cap_name='black')
    # Kopf: lackiert dunkel, blank geschliffene Schneide nach -X
    secs = [dict(x=0.030, ylo=0.217, yhi=0.255, h=0.011),
            dict(x=0.025, ylo=0.214, yhi=0.258, h=0.0145),
            dict(x=0.000, ylo=0.212, yhi=0.260, h=0.0155),
            dict(x=-0.020, ylo=0.215, yhi=0.257, h=0.0125),
            dict(x=-0.045, ylo=0.207, yhi=0.265, h=0.0082),
            dict(x=-0.068, ylo=0.194, yhi=0.277, h=0.0046),
            dict(x=-0.084, ylo=0.186, yhi=0.284, h=0.0021),
            dict(x=-0.092, ylo=0.183, yhi=0.287, h=0.0007)]
    last = len(secs) - 2

    def head_cell(s, i):
        end = i in (6, 13)
        if s == -1:
            return C('steel', 4)
        if s == -2 or s == last:
            return C('chrome')
        if s == last - 1:
            return C('steel', 6) if not end else C('steel', 5)
        return C('asphalt', 2 if end else 3)
    TF.loft_head(mb, secs, 7, head_cell)
    obj = KK.build(mb, 'hatchet_mesh')
    # Lederschlaufe (eigenes Objekt am Bone loop)
    lm = K.MB()
    path = [(-0.006, -0.06, 0.0), (-0.024, -0.06, 0.0), (-0.03, -0.07, -0.025), (-0.03, -0.088, -0.07),
            (-0.018, -0.104, -0.11), (0.0, -0.11, -0.122), (0.018, -0.104, -0.11), (0.03, -0.088, -0.07),
            (0.03, -0.07, -0.025), (0.024, -0.06, 0.0), (0.006, -0.06, 0.0)]
    K.add_tube(lm, path, [0.0042] * len(path), 6,
               lambda k, i: C('rust', 1 if k in (0, 3) else 2), smooth=True,
               cap_cell=C('wood_dark', 2), cap_start_cell=C('wood_dark', 2))
    # Knoten / Klemmhuelse unter der Oese
    KK.box(lm, (0.0, -0.074, -0.036), (0.068, 0.014, 0.012), 'wood_dark', base=2, bevel=0.45)
    loop = KK.build(lm, 'hatchet_loop')
    arm = KK.make_armature('hatchet', [('root', (0, 0, 0), (0, 0.1, 0), None),
                                       ('loop', (0, -0.06, 0), (0, -0.01, 0), 'root')])
    KK.attach(obj, arm, 'root')
    KK.attach(loop, arm, 'loop')
    for b in arm.data.bones:
        b.use_deform = False
    hit = KK.empty('hit', (-0.092, 0.235, 0), arm, 'root')

    def idle_pose(ph):
        return {'root': root_sway(ph), 'loop': {'rot': (0.06 * math.sin(ph - 1.2), 0, 0.05 * math.sin(ph - 0.4))}}
    acts = [
        KK.make_action(arm, 'idle', sway_keys(IDLE_N, idle_pose), linear=True),
        KK.make_action(arm, 'strike', [
            (0, {}),
            (3, {'root': {'loc': (0.02, -0.03, 0.03), 'rot': (0.40, 0.05, -0.55)}, 'loop': {'rot': (-0.35, 0, 0.3)}}),
            (6, {'root': {'loc': (-0.03, 0.07, -0.025), 'rot': (-0.40, -0.05, 0.80)},
                 'loop': {'rot': (0.55, 0, -0.6)}}),
            (8, {'root': {'loc': (-0.02, 0.04, -0.015), 'rot': (-0.22, -0.03, 0.45)}, 'loop': {'rot': (-0.3, 0, 0.35)}}),
            (10, {})]),
        KK.make_action(arm, 'inspect', [
            (0, {}),
            (9, {'root': {'loc': (-0.09, 0.0, 0.05), 'rot': (0.55, 0.30, 0.40)}, 'loop': {'rot': (-0.35, 0, 0.2)}}),
            (18, {'root': {'loc': (-0.095, 0.0, 0.055), 'rot': (0.60, 0.55, 0.50)}, 'loop': {'rot': (-0.6, 0, -0.15)}}),
            (27, {'root': {'loc': (-0.09, 0.0, 0.05), 'rot': (0.55, 0.25, 0.38)}, 'loop': {'rot': (-0.5, 0, 0.1)}}),
            (36, {})]),
    ]
    KK.stash_actions(arm, acts)
    return arm, [obj, loop], [hit]


# ------------------------------------------------------------------ 8. Spaltaxt

def build_splitting_axe():
    KK.clear_scene()
    mb = K.MB()
    top = 0.80
    table = [(-0.075, 0.024, 0.019), (-0.066, 0.028, 0.022), (-0.054, 0.0255, 0.020), (0.17, 0.0225, 0.0178),
             (0.21, 0.0205, 0.0162), (0.40, 0.0192, 0.0152), (0.60, 0.0205, 0.016), (top, 0.0225, 0.0172)]
    ys = [-0.075, -0.066, -0.054]
    y = -0.044
    rib = []
    while y < 0.165:
        ys.append(y)
        rib.append(len(ys) - 1)
        y += 0.021
    ys += [0.17, 0.21, 0.40, 0.60, 0.70, top]
    rings = []
    for i, yy in enumerate(ys):
        rx, rz = TF.ring_at(table, yy)
        f = 1.08 if (i in rib and rib.index(i) % 2 == 0) else 1.0
        rings.append((0.0, yy, 0.0, rx * f, rz * f))
    grip_end = ys.index(0.17)

    def hcell(i, k):
        if i < grip_end:
            return C('black') if i % 2 else C('rubber')        # schwarze Griffzone mit Rillen
        if i == grip_end:
            return C('black')
        return C('signal', 4 if math.sin(2 * math.pi * k / 8) > 0.3 else 3)
    TF.oval_tube(mb, rings, 8, hcell, cap_start=C('black'), cap_end=C('black'))
    # schwarzer Ueberschlagschutz unter dem Kopf und Ring am Griffende der gelben Zone
    TF.oval_tube(mb, [(0, 0.615, 0, 0.0215, 0.0168), (0, 0.635, 0, 0.0245, 0.019), (0, 0.735, 0, 0.0245, 0.019)],
                 8, lambda i, k: C('black') if i else C('rubber'), cap_start=C('rubber'))
    TF.oval_tube(mb, [(0, 0.20, 0, 0.0212, 0.0168), (0, 0.205, 0, 0.0225, 0.0178), (0, 0.235, 0, 0.0205, 0.016),
                      (0, 0.24, 0, 0.0195, 0.0154)], 8, lambda i, k: C('black'))
    # Keilkopf: breiter Keil, Stahl, dunklere Wangen, blanke Schneide
    secs = [dict(x=0.062, ylo=0.738, yhi=0.802, h=0.022),
            dict(x=0.054, ylo=0.732, yhi=0.808, h=0.030),
            dict(x=0.020, ylo=0.728, yhi=0.812, h=0.034),
            dict(x=-0.015, ylo=0.726, yhi=0.814, h=0.033),
            dict(x=-0.055, ylo=0.720, yhi=0.820, h=0.026),
            dict(x=-0.095, ylo=0.708, yhi=0.832, h=0.016),
            dict(x=-0.124, ylo=0.698, yhi=0.842, h=0.0075),
            dict(x=-0.143, ylo=0.692, yhi=0.848, h=0.0026),
            dict(x=-0.150, ylo=0.690, yhi=0.850, h=0.0008)]
    last = len(secs) - 2

    def head_cell(s, i):
        end = i in (6, 13)
        if s == -1:
            return C('steel', 4)                     # Schlagbahn (Nacken)
        if s == -2 or s == last:
            return C('chrome')
        if s == last - 1:
            return C('steel', 6 if not end else 5)
        if s == 0:
            return C('steel', 3)
        return C('steel', 2 if end else 1)           # dunkle Wangen
    TF.loft_head(mb, secs, 7, head_cell)
    obj = KK.build(mb, 'splitting_axe_mesh')
    arm = rig_single('splitting_axe', obj)
    hit = KK.empty('hit', (-0.15, 0.77, 0), arm, 'root')
    acts = [
        KK.make_action(arm, 'idle', sway_keys(IDLE_N, lambda ph: {'root': root_sway(ph, 0.8)}), linear=True),
        KK.make_action(arm, 'strike', [
            (0, {}),
            (4, {'root': {'loc': (0.01, -0.02, 0.05), 'rot': (0.42, 0.08, -0.22)}}),
            (6, {'root': {'loc': (-0.02, 0.09, -0.06), 'rot': (-0.60, -0.10, 0.38)}}),
            (8, {'root': {'loc': (-0.02, 0.085, -0.058), 'rot': (-0.55, -0.08, 0.34)}}),
            (10, {})]),
        KK.make_action(arm, 'inspect', [
            (0, {}),
            (10, {'root': {'loc': (-0.04, -0.05, -0.06), 'rot': (0.34, 0.35, 0.36)}}),
            (19, {'root': {'loc': (-0.045, -0.055, -0.055), 'rot': (0.38, 0.60, 0.42)}}),
            (27, {'root': {'loc': (-0.04, -0.05, -0.06), 'rot': (0.34, 0.30, 0.34)}}),
            (36, {})]),
    ]
    KK.stash_actions(arm, acts)
    return arm, [obj], [hit]


# ------------------------------------------------------------------ 9. Kettensaege (aus tools_fp.py)

PITCH, NOSE_LINKS, RC, YN, ZC = TF.PITCH, TF.NOSE_LINKS, TF.RC, TF.YN, TF.ZC
STARTER = Vector((-0.066, 0.13, -0.11))
ROPE_A = STARTER + Vector((-0.024, -0.035, 0.035))
PULL_D = Vector((-0.55, -0.42, 0.72)).normalized()
CORD_L0 = 0.045
PULL_LEN = 0.40
EXHAUST = Vector((0.04, 0.352, -0.068))


def chain_link(mb, pos, tan, nor):
    M = Matrix((Vector((1, 0, 0)), tan, nor)).transposed().to_4x4()
    M.translation = pos
    TF.prism(mb, M, [(0.011, -0.006), (0.011, 0.004), (-0.011, 0.004), (-0.011, -0.006)], 0.017,
             lambda n, k: C('concrete', 3) if k == 1 else C('concrete', 1), skip_bottom=True)
    TF.prism(mb, M, [(0.004, 0.004), (0.004, 0.0095), (-0.002, 0.0095), (-0.008, 0.004)], 0.011,
             lambda n, k: C('chrome') if k in (1, 2) else C('concrete', 4), skip_bottom=True)


def build_chain():
    mb = K.MB()
    groups = {}
    for g, pos, tan, nor in TF.chain_path():
        v0 = len(mb.v)
        chain_link(mb, pos, tan, nor)
        groups.setdefault(g, []).extend(range(v0, len(mb.v)))
    obj = KK.build(mb, 'chain')
    for g, ids in groups.items():
        obj.vertex_groups.new(name=g).add(ids, 1.0, 'REPLACE')
    return obj


def build_saw_body():
    """tools_fp.build_saw_body, umgefaerbt (grey -> concrete, steel -> chrome), ohne Seil und Zuggriff."""
    mb = K.MB()
    prism = TF.prism
    KK.box(mb, (0, 0.18, -0.115), (0.13, 0.30, 0.15), 'ochre', bevel=0.35)
    KK.box(mb, (0, 0.165, -0.035), (0.112, 0.235, 0.05), 'cream', bevel=0.5)
    KK.box(mb, (0, 0.205, -0.004), (0.07, 0.10, 0.02), 'cream', base=4, bevel=0.5)
    KK.box(mb, (0, 0.18, -0.188), (0.122, 0.285, 0.022), 'navy', base=2, bevel=0.4)
    for s in (-1, 1):
        KK.box(mb, (s * 0.064, 0.255, -0.095), (0.008, 0.11, 0.022), 'coral', bevel=0.0)
    KK.box(mb, (0.072, 0.275, -0.125), (0.026, 0.11, 0.095), 'navy', base=3, bevel=0.45)
    for k in range(3):
        KK.box(mb, (0.086, 0.245 + k * 0.025, -0.125), (0.006, 0.012, 0.06), 'navy', base=1, bevel=0.0)
    KK.cyl(mb, STARTER, STARTER + Vector((-0.022, 0, 0)), 0.058, 10, 'cream', base=3, cap_name='cream')
    for a in range(30, 360, 120):
        r = math.radians(a)
        p = STARTER + Vector((-0.024, math.cos(r) * 0.032, math.sin(r) * 0.032))
        KK.box(mb, p, (0.006, 0.012, 0.012), 'ochre', base=2, bevel=0.0)
    KK.cyl(mb, STARTER + Vector((-0.02, 0, 0)), STARTER + Vector((-0.03, 0, 0)), 0.016, 8, 'navy', base=2)
    # Seil-Austrittsoese
    KK.cyl(mb, ROPE_A - PULL_D * 0.006, ROPE_A + PULL_D * 0.004, 0.007, 6, 'navy', base=1, cap_name='black')
    KK.cyl(mb, (-0.035, 0.07, -0.012), (-0.035, 0.07, 0.004), 0.018, 8, 'coral', cap_name='coral')
    KK.cyl(mb, (0.035, 0.07, -0.012), (0.035, 0.07, 0.0), 0.014, 8, 'navy', base=2, cap_name='navy')
    loop = [(0, 0.115, -0.05), (0, 0.085, -0.008), (0, 0.045, 0.0), (0, -0.045, 0.0), (0, -0.088, -0.012),
            (0, -0.112, -0.055), (0, -0.112, -0.115), (0, -0.09, -0.16), (0, -0.04, -0.172), (0, 0.04, -0.172)]
    TF.smooth_tube(mb, loop, 0.0175, 8, 'ochre', base=3)
    TF.oval_tube(mb, [(0, -0.058, 0, 0.0205, 0.0205), (0, -0.052, 0, 0.0215, 0.0215), (0, 0.052, 0, 0.0215, 0.0215),
                      (0, 0.058, 0, 0.0205, 0.0205)], 10, lambda i, k: C('navy', 2 if i != 1 else 3))
    KK.box(mb, (0, 0.03, -0.026), (0.012, 0.035, 0.018), 'coral', base=3, bevel=0.0)
    KK.box(mb, (0, -0.005, 0.022), (0.012, 0.03, 0.008), 'cream', base=4, bevel=0.0)
    fh = [(-0.068, 0.235, -0.13), (-0.075, 0.24, -0.06), (-0.07, 0.245, 0.0), (-0.042, 0.25, 0.04),
          (0.0, 0.252, 0.05), (0.042, 0.25, 0.04), (0.07, 0.245, 0.0), (0.075, 0.24, -0.06), (0.07, 0.235, -0.1)]
    TF.smooth_tube(mb, fh, 0.0145, 8, 'navy', base=2)
    Mh = K.frame_matrix((0, 0.315, -0.01), (0, 0.25, 1.0), x_hint=(1, 0, 0))
    K.add_box_mat(mb, Mh, (0.13, 0.085, 0.012), KK.flat('coral'), bevel=0.45, offset=(0, 0.035, 0))
    for s in (-1, 1):
        KK.box(mb, (s * 0.06, 0.31, -0.04), (0.012, 0.03, 0.05), 'coral', base=2, bevel=0.0)
    for z in (-0.17, -0.148):
        for x in (0.03, -0.03):
            prism(mb, Matrix.Translation((x, 0.332, z)), [(0.0, -0.008), (0.018, 0.0), (0.0, 0.008)], 0.01,
                  lambda n, k: C('concrete', 2))
    # Auspuff vorn rechts, Auslass-Lamellen zeigen nach +Y
    KK.box(mb, (0.04, 0.338, -0.065), (0.04, 0.02, 0.03), 'concrete', base=3, bevel=0.0)
    for k in range(2):
        KK.box(mb, (0.04, 0.349, -0.07 + k * 0.012), (0.03, 0.003, 0.004), 'navy', base=1, bevel=0.0)
    hb = RC - 0.002
    pts = [(0.25, ZC + hb)]
    for i in range(9):
        a = math.pi / 2 - math.pi * i / 8
        pts.append((YN + hb * math.cos(a), ZC + hb * math.sin(a)))
    pts.append((0.25, ZC - hb))
    prism(mb, Matrix(), pts, 0.011, lambda n, k: C('concrete', 3) if k == 'side' else C('concrete', 4))
    for s in (-1, 1):
        KK.box(mb, (s * 0.0057, 0.55, ZC), (0.0015, 0.36, 0.016), 'ochre', base=3, bevel=0.0)
        KK.cyl(mb, (s * 0.0055, YN, ZC), (s * 0.0072, YN, ZC), 0.012, 6, 'concrete', base=5, cap_name='chrome')
    return mb


def build_chainsaw():
    KK.clear_scene()
    phi, p_in, p_out = TF.junction_pivots()
    grip = ROPE_A + PULL_D * CORD_L0
    bones = [('root', (0, 0, 0), (0, 0.1, 0), None),
             ('body', (0, 0, 0), (0, 0.1, 0), 'root'),
             ('chain_top', (0, YN, ZC + RC), (0, YN + 0.05, ZC + RC), 'body'),
             ('chain_nose', (0, YN, ZC), (0, YN + 0.05, ZC), 'body'),
             ('chain_bottom', (0, YN, ZC - RC), (0, YN + 0.05, ZC - RC), 'body'),
             ('chain_in', (0, *p_in), (0, p_in[0] + 0.05, p_in[1]), 'body'),
             ('chain_out', (0, *p_out), (0, p_out[0] + 0.05, p_out[1]), 'body'),
             ('cord', tuple(ROPE_A), tuple(ROPE_A + PULL_D * CORD_L0), 'body'),
             ('pull_handle', tuple(grip), tuple(grip + PULL_D * 0.05), 'body')]
    arm = KK.make_armature('chainsaw', bones)
    body = KK.build(build_saw_body(), 'chainsaw_body')
    KK.attach(body, arm, 'body')
    chain = build_chain()
    chain.parent = arm
    chain.modifiers.new('Armature', 'ARMATURE').object = arm
    # Seil: duenner Schlauch entlang PULL_D, skaliert mit dem Bone cord
    cm = K.MB()
    K.add_tube(cm, [ROPE_A - PULL_D * 0.004, ROPE_A + PULL_D * CORD_L0], [0.0032, 0.0032], 5,
               lambda k, i: C('cream', 5), cap_cell=C('cream', 4), cap_start_cell=C('cream', 4))
    cord = KK.build(cm, 'pull_cord')
    KK.attach(cord, arm, 'cord')
    # T-Zuggriff
    hm = K.MB()
    Mg = K.frame_matrix(grip, (0, 1, 0.25), x_hint=(1, 0, 0))
    K.add_box_mat(hm, Mg, (0.02, 0.062, 0.02), KK.flat('coral'), bevel=0.5)
    K.add_box_mat(hm, Mg, (0.012, 0.012, 0.012), KK.flat('navy', 2), bevel=0.0, offset=(0.0, 0.0, -0.012))
    handle = KK.build(hm, 'pull_grip')
    KK.attach(handle, arm, 'pull_handle')
    for b in arm.data.bones:
        if not b.name.startswith('chain_'):
            b.use_deform = False
    exhaust = KK.empty('exhaust', EXHAUST, arm, 'body')
    hit = KK.empty('hit', (0, 0.55, ZC - RC - 0.01), arm, 'body')
    parts = [body, chain, cord, handle]
    rng = random.Random(11)

    def jitter(n, amp_l, amp_r):
        seq = [(tuple(rng.uniform(-1, 1) * amp_l for _ in range(3)), tuple(rng.uniform(-1, 1) * a for a in amp_r))
               for _ in range(n)]
        return seq + [seq[0]]

    def chain_pose(t):
        return {'chain_top': {'loc': (0, PITCH * t, 0)}, 'chain_bottom': {'loc': (0, -PITCH * t, 0)},
                'chain_nose': {'rot': (-math.pi / NOSE_LINKS * t, 0, 0)},
                'chain_in': {'rot': (phi * t, 0, 0)}, 'chain_out': {'rot': (phi * t, 0, 0)}}

    def pull(e):
        return {'cord': {'scale': (1, (CORD_L0 + e) / CORD_L0, 1)}, 'pull_handle': {'loc': (0, e, 0)}}

    acts = []
    # idle: Motor aus, ruhiges Schwanken
    acts.append(KK.make_action(arm, 'idle', sway_keys(IDLE_N, lambda ph: {'root': root_sway(ph, 1.2)}),
                               linear=True))
    # start: Seilzug (30 Frames)
    jt = jitter(16, 0.0018, (0.010, 0.004, 0.007))
    keys = [(0, {}),
            (3, KK.merge(pull(0.12), {'root': {'loc': (-0.004, 0, 0.004), 'rot': (0.0, 0.015, 0.02)}})),
            (6, KK.merge(pull(PULL_LEN), {'root': {'loc': (-0.014, -0.004, 0.016), 'rot': (0.03, 0.06, 0.07)}})),
            (7, KK.merge(pull(PULL_LEN), {'root': {'loc': (-0.012, -0.003, 0.014), 'rot': (0.025, 0.05, 0.06)}})),
            (11, KK.merge(pull(0.03), {'root': {'loc': (0.004, 0.0, -0.004), 'rot': (-0.01, -0.02, -0.02)}})),
            (12, {})]
    for f in range(14, 29, 2):  # Motor springt an: Vibration klingt auf idle_running-Niveau ab
        lo, ro = jt[f - 14]
        fade = 1.0 - 0.6 * (f - 14) / 14
        keys.append((f, {'body': {'loc': tuple(v * fade for v in lo), 'rot': tuple(v * fade for v in ro)}}))
    keys.append((30, {}))
    acts.append(KK.make_action(arm, 'start', keys))
    # idle_running: 8 Frames, Kette genau eine Teilung, Vibration
    n = 8
    jt = jitter(n, 0.0008, (0.0045, 0.002, 0.0035))
    keys = []
    for f in range(n + 1):
        lo, ro = jt[f]
        keys.append((f, KK.merge({'body': {'loc': lo, 'rot': ro}}, chain_pose(f / n))))
    acts.append(KK.make_action(arm, 'idle_running', keys, linear=True))
    # strike: 10 Frames, ins Holz druecken und zurueck, starke Vibration, Kette eine Teilung
    jt = jitter(STRIKE_N, 0.0022, (0.011, 0.005, 0.008))
    keys = []
    for f in range(STRIKE_N + 1):
        t = f / STRIKE_N
        s = math.sin(math.pi * t) ** 1.5
        lo, ro = jt[f]
        keys.append((f, KK.merge({'root': {'loc': (0, 0.06 * s, -0.035 * s), 'rot': (-0.10 * s, 0.03 * s, 0)},
                                  'body': {'loc': lo, 'rot': ro}}, chain_pose(t))))
    acts.append(KK.make_action(arm, 'strike', keys, linear=True))
    # inspect: anheben, Schwert seitlich zur Kamera drehen
    acts.append(KK.make_action(arm, 'inspect', [
        (0, {}),
        (10, {'root': {'loc': (-0.03, 0.06, 0.06), 'rot': (0.18, 0.25, 0.45)}}),
        (19, {'root': {'loc': (-0.035, 0.06, 0.065), 'rot': (0.24, 0.45, 0.52)}}),
        (27, {'root': {'loc': (-0.03, 0.06, 0.06), 'rot': (0.16, 0.20, 0.42)}}),
        (36, {})]))
    KK.stash_actions(arm, acts)
    return arm, parts, [exhaust, hit]


# ------------------------------------------------------------------ Vorschau / Main

def hand_frame(ydir, zdir):
    y = Vector(ydir).normalized()
    z = Vector(zdir)
    z = (z - y * z.dot(y)).normalized()
    x = y.cross(z)
    return Matrix((x, y, z)).transposed().to_4x4()


FP = {
    'handsaw': dict(grip=(0.22, 0.40, -0.17), yaw=0.30, pitch=0.05, roll=0.0, r=0.0165,
                    hand=hand_frame(-SAW_D, (1, 0, 0)), arm=(0.4, -0.8, -0.45)),
    'hatchet': dict(grip=(0.21, 0.36, -0.15), yaw=0.40, pitch=0.55, roll=-0.30, r=0.016, hand=Matrix(),
                    arm=(0.45, -0.75, -0.5)),
    'splitting_axe': dict(grip=(0.20, 0.38, -0.14), yaw=0.40, pitch=0.45, roll=-0.30, r=0.0225, hand=Matrix(),
                          arm=(0.45, -0.75, -0.5)),
    'chainsaw': dict(grip=(0.30, 0.52, -0.045), yaw=0.75, pitch=-0.10, roll=0.30, r=0.0215, hand=Matrix(),
                     arm=(0.5, -0.8, -0.35)),
}
PRODUCT = {'handsaw': dict(elev=22, yaw=60), 'hatchet': dict(elev=25, yaw=120),
           'splitting_axe': dict(elev=50, yaw=120), 'chainsaw': dict(elev=28, yaw=125)}
BUDGET = {'handsaw': 1200, 'hatchet': 1000, 'splitting_axe': 1000, 'chainsaw': 2200}
BUILDERS = {'handsaw': build_handsaw, 'hatchet': build_hatchet, 'splitting_axe': build_splitting_axe,
            'chainsaw': build_chainsaw}


def run(do_export=True, do_preview=True, only=None):
    out_dir = os.path.join(ROOT, 'assets', 'models', 'tools', 'ladder')
    tmp = os.path.join(ROOT, 'build', 'tmp_ladder_tools_b')
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(tmp, exist_ok=True)
    fp_shots, prod_shots, extra_shots, reps = [], [], [], {}
    for name in ('handsaw', 'hatchet', 'splitting_axe', 'chainsaw'):
        if only and name not in only:
            continue
        arm, parts, empties = BUILDERS[name]()
        rep = KK.report(parts, BUDGET[name], arm)
        rep['flipped'] = {o.name: flipped_faces(o) for o in parts}
        rep['bones'] = [b.name for b in arm.data.bones]
        rep['empties'] = [e.name for e in empties]
        rep['ranges'] = {a.name: tuple(a.frame_range) for a in bpy.data.actions}
        path = os.path.join(out_dir, name + '.glb')
        if do_export:
            KK.export([arm] + parts + empties, path, animations=True)
            rep['glb'] = KK.verify_glb(path)
        reps[name] = rep
        print('REPORT', name, rep)
        if do_preview:
            KK.rest_pose(arm)
            c = [(rep['min_xyz'][i] + rep['max_xyz'][i]) / 2 for i in range(3)]
            w = max(rep['size_xyz']) * 1.45
            pv = PRODUCT[name]
            p = os.path.join(tmp, f'_prod_{name}.png')
            KK.render_view(c, w, (1280, 720), p, elev_deg=pv['elev'], yaw_deg=pv['yaw'])
            prod_shots.append(p)
            fp = FP[name]
            M = TF.tool_matrix(Vector(fp['grip']), fp['yaw'], fp['pitch'], fp['roll'])
            if name == 'chainsaw':
                KK.set_pose_from_action(arm, bpy.data.actions['idle_running'], 2)
            arm.matrix_world = M
            bpy.context.view_layer.update()
            extra = TF.build_hand(fp['r'], M @ fp['hand'], fp['arm']) + TF.build_backdrop()
            p = os.path.join(tmp, f'_fp_{name}.png')
            TF.fp_render(p)
            fp_shots.append(p)
            if name == 'chainsaw':
                # start-Mittelpose (Seil 40 cm heraus), Ego-Ansicht
                KK.set_pose_from_action(arm, bpy.data.actions['start'], 6)
                bpy.context.view_layer.update()
                p = os.path.join(tmp, '_fp_chainsaw_start.png')
                TF.fp_render(p)
                extra_shots.append(p)
            KK.remove(extra)
            arm.matrix_world = Matrix()
            bpy.context.view_layer.update()
            if name == 'chainsaw':
                KK.set_pose_from_action(arm, bpy.data.actions['start'], 6)
                bpy.context.view_layer.update()
                p = os.path.join(tmp, '_prod_chainsaw_start.png')
                KK.render_view((-0.12, 0.22, 0.04), 1.25, (1280, 720), p, elev_deg=22, yaw_deg=-125)
                extra_shots.append(p)
                KK.rest_pose(arm)
    if do_preview and fp_shots:
        out = os.path.join(ROOT, 'docs', 'art', 'preview_ladder_tools_b.png' if not only
                           else '_preview_ladder_tools_b_partial.png')
        KK.grid_images(fp_shots + prod_shots + extra_shots, out, 4 if len(fp_shots) == 4 else len(fp_shots),
                       max_width=2560)
    return reps


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    _only = [a for a in _args if a in BUILDERS]
    run('noexport' not in _args, 'nopreview' not in _args, _only or None)
    print('DONE')
