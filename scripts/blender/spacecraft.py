"""KAHLSCHLAG – Raumfahrzeuge (CC0, eigene Arbeit): Raumgleiter und Orbital-Shuttle mit Ringstation.

Aufruf (vom Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python scripts/blender/spacecraft.py
Ausgabe:
    assets/models/spacecraft/space_glider.glb, assets/models/spacecraft/orbital_shuttle.glb,
    docs/art/preview_spacecraft.png, build/asset_packs/spacecraft.zip

Blender ist Z-up, Nase entlang +Y (in Godot -Z), Meter. Jedes Teil ist ein eigenes Mesh-Objekt an einem
Bone; jede Animation ist eine Action, die nur ihre eigenen Bones keyt (in stummen NLA-Spuren abgelegt).
Alle Bones zeigen entlang +Y (Bone-Raum == Weltachsen), Ausnahme: Solar-Bones zeigen radial nach aussen
(Drehung um Bone-Y = Drehung um die Mastachse).
"""

import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib  # noqa: E402

import kahl_kit as KK  # noqa: E402
import kahl_lowpoly as K  # noqa: E402

importlib.reload(KK)
K = KK.K

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'models', 'spacecraft')
PREV = os.path.join(ROOT, 'docs', 'art', 'preview_spacecraft.png')
TMP = os.path.join(ROOT, 'build', 'tmp_spacecraft')
ZIP = os.path.join(ROOT, 'build', 'asset_packs', 'spacecraft.zip')
C = KK.C
Z = Vector((0, 0, 1))


# ------------------------------------------------------------------ Geometrie-Helfer

def _recolor_last(mb, cell_fn, *args):
    idx = mb.f[-1][0]
    mb.f[-1] = (idx, cell_fn(mb.normal(idx), *args), False)


def _face_dir(mb, idx, cell, want):
    """Flaeche so orientieren, dass die Normale in Richtung `want` zeigt."""
    n = K.newell([mb.v[i] for i in idx])
    if n.dot(Vector(want)) < 0:
        idx = list(reversed(idx))
    mb.f.append((list(idx), cell, False))


def _se(t, exp):
    """Superellipse-Punkt (cx, cz) fuer Winkel t."""
    c, s = math.cos(t), math.sin(t)
    return (math.copysign(abs(c) ** (2 / exp), c), math.copysign(abs(s) ** (2 / exp), s))


def loft(mb, secs, n, cell_fn, exp=3.0, x0=0.0, bulge=0.15):
    """Rumpf-Loft entlang Y. secs: (y, halbe Breite, z unten, z oben, z-Kappung oder None).
    Querschnitt = Superellipse (chunky, abgerundet). cell_fn(normal, segment_index)."""
    rings, cents = [], []
    for y, hw, zb, zt, clip in secs:
        zc, hz = (zb + zt) / 2, (zt - zb) / 2
        ring = []
        for k in range(n):
            cx, cz = _se(2 * math.pi * k / n, exp)
            z = zc + hz * cz
            if clip is not None:
                z = min(z, clip)
            ring.append(mb.vert((x0 + hw * cx, y, z)))
        rings.append(ring)
        cents.append(Vector((x0, y, zc)))
    for i in range(len(rings) - 1):
        ins = (cents[i] + cents[i + 1]) / 2
        for k in range(n):
            k2 = (k + 1) % n
            mb.face([rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]], (0, 0), False, inside=ins)
            _recolor_last(mb, cell_fn, i)
    for ring, c, sgn, si in ((rings[0], cents[0], -1, 0), (rings[-1], cents[-1], 1, len(rings) - 2)):
        hw = secs[0][1] if sgn < 0 else secs[-1][1]
        tip = mb.vert(c + Vector((0, sgn * hw * bulge, 0)))
        for k in range(n):
            mb.face([ring[k], ring[(k + 1) % n], tip], (0, 0), False, inside=c - Vector((0, sgn * 0.5, 0)))
            _recolor_last(mb, cell_fn, si)
    return rings


def slab(mb, M, poly, thick, cell_fn, inset=None):
    """Gefaste Platte: konvexes Polygon (lokal XY, CCW) mit Dicke entlang lokal Z, transformiert mit M."""
    h = thick / 2
    d = inset if inset is not None else h * 0.8
    P = [Vector((p[0], p[1])) for p in poly]
    m = len(P)
    inner = []
    for i in range(m):
        a, b, c = P[i - 1], P[i], P[(i + 1) % m]
        e1, e2 = (b - a).normalized(), (c - b).normalized()
        n1, n2 = Vector((-e1.y, e1.x)), Vector((-e2.y, e2.x))
        nb = (n1 + n2).normalized()
        inner.append(b + nb * (d / max(0.4, nb.dot(n1))))
    layers = [(inner, -h), (P, -h * 0.3), (P, h * 0.3), (inner, h)]
    rings = [[mb.vert(M @ Vector((p.x, p.y, z))) for p in pts] for pts, z in layers]
    cen = sum(P, Vector((0, 0))) / m
    ctr = M @ Vector((cen.x, cen.y, 0))
    for r in range(3):
        for i in range(m):
            i2 = (i + 1) % m
            mb.face([rings[r][i], rings[r][i2], rings[r + 1][i2], rings[r + 1][i]], (0, 0), False, inside=ctr)
            _recolor_last(mb, cell_fn)
    for ring in (rings[0], rings[3]):
        mb.face(list(ring), (0, 0), False, inside=ctr)
        _recolor_last(mb, cell_fn)


def tube(mb, pts, radii, sides, cell, cap_end=None, cap_start=None):
    K.add_tube(mb, pts, radii, sides, lambda k, i: cell, cap_cell=cap_end, cap_start_cell=cap_start)


def by_z(top, side, bottom):
    """cell_fn(normal): Oberseite / Seiten / Unterseite."""
    def fn(n, *a):
        if n.z > 0.55:
            return top
        if n.z < -0.55:
            return bottom
        return side
    return fn


def mirror_poly(poly):
    return [(-x, y) for x, y in reversed(poly)]


# ------------------------------------------------------------------ Rig-Helfer (nur eigene Bones keyen)

def make_action_sel(arm, name, keys, linear=False):
    """keys: [(frame, {bone: {'rot','loc','scale'}})]; keyt nur die genannten Bones/Kanaele."""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act
    for f, pose in keys:
        for bn, p in pose.items():
            pb = arm.pose.bones[bn]
            if 'rot' in p:
                pb.rotation_euler = p['rot']
                pb.keyframe_insert('rotation_euler', frame=f)
            if 'loc' in p:
                pb.location = p['loc']
                pb.keyframe_insert('location', frame=f)
            if 'scale' in p:
                pb.scale = p['scale']
                pb.keyframe_insert('scale', frame=f)
    for fc in KK.fcurves(act):
        for kp in fc.keyframe_points:
            kp.interpolation = 'LINEAR' if linear else 'BEZIER'
    act.frame_range = (keys[0][0], keys[-1][0])
    try:
        act.use_frame_range = True
    except Exception:
        pass
    return act


def apply_pose(arm, pose):
    if arm.animation_data:
        arm.animation_data.action = None
    for bn, p in pose.items():
        pb = arm.pose.bones[bn]
        pb.rotation_euler = p.get('rot', (0, 0, 0))
        pb.location = p.get('loc', (0, 0, 0))
        pb.scale = p.get('scale', (1, 1, 1))
    bpy.context.view_layer.update()


def ybone(name, head, parent, length=0.6):
    h = Vector(head)
    return (name, tuple(h), tuple(h + Vector((0, length, 0))), parent)


# ------------------------------------------------------------------ 1) Raumgleiter (18 m)

G_NOZ_Y = -8.9          # Ende der Duesen (Rumpf reicht von -9.0 bis +9.0)
G_ENG = [(-1.85, 2.05), (1.85, 2.05)]   # (x, z) der Triebwerke
G_GEAR = {  # name: (hinge, strut length, fold angle about X)
    'gear_nose': ((0.0, 5.0, 1.5), 1.25, math.radians(-90)),
    'gear_left': ((-2.9, -4.4, 1.62), 1.37, math.radians(90)),
    'gear_right': ((2.9, -4.4, 1.62), 1.37, math.radians(90)),
}
SKI_T = 0.25


def glider_body():
    mb = K.MB()
    cream, coral, navy = C('cream', 3), C('coral', 3), C('navy', 3)

    def fus(n, i):
        fam = 'coral' if i in (3, 8, 9) else ('navy' if i == 0 else 'cream')
        if n.z < -0.6:
            return C('grey', 4) if fam == 'cream' else C(fam, 2)
        return C(fam, 4 if n.z > 0.6 else 3)

    secs = [(-8.3, 1.35, 1.55, 2.95, None), (-7.4, 1.6, 1.35, 3.25, None), (-3.0, 1.75, 1.22, 3.42, None),
            (-1.2, 1.76, 1.22, 3.43, None), (-0.5, 1.76, 1.22, 3.43, None), (2.0, 1.7, 1.24, 3.36, None),
            (4.4, 1.48, 1.32, 3.16, None), (6.4, 1.15, 1.45, 2.88, None), (7.0, 1.02, 1.52, 2.8, None),
            (8.3, 0.6, 1.75, 2.48, None), (9.0, 0.2, 1.98, 2.2, None)]
    loft(mb, secs, 16, fus, exp=2.6, bulge=0.4)
    # Cockpit-Haube
    loft(mb, [(2.1, 0.35, 3.0, 3.35, None), (3.0, 0.8, 2.95, 3.95, None), (4.6, 0.9, 2.85, 4.05, None),
              (5.9, 0.62, 2.7, 3.55, None), (6.6, 0.2, 2.6, 2.95, None)], 12,
         lambda n, i: C('glass'), exp=2.2, bulge=0.6)
    # Rueckenhoecker hinter der Haube
    loft(mb, [(-5.5, 0.3, 3.0, 3.45, None), (-2.0, 0.6, 3.0, 3.75, None), (1.0, 0.7, 3.0, 3.78, None),
              (2.4, 0.45, 3.0, 3.5, None)], 10, lambda n, i: C('turq', 4 if n.z > 0.6 else 3), exp=2.4)
    # Deltafluegel
    wing = [(1.2, -7.7), (7.6, -7.5), (7.9, -6.1), (1.2, 2.3)]
    wfn = by_z(C('turq', 4), C('turq', 2), C('turq', 1))
    M = Matrix.Translation((0, 0, 1.9))
    slab(mb, M, wing, 0.5, wfn)
    slab(mb, M, mirror_poly(wing), 0.5, wfn)
    # hochgezogene Winglets (koralle) an den Fluegelspitzen
    for s in (-1, 1):
        Mw = Matrix.Translation((s * 7.75, 0, 2.05)) @ Matrix.Rotation(s * math.radians(-12), 4, 'Y') \
            @ Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
        slab(mb, Mw, [(-7.6, 0.0), (-5.9, 0.0), (-6.9, 1.6), (-7.8, 1.6)], 0.28,
             by_z(C('coral', 4), C('coral', 3), C('coral', 2)))
    # Triebwerksgondeln, Duesen, Leitwerk
    for x, z in G_ENG:
        s = 1 if x > 0 else -1
        tube(mb, [(x, -8.25, z), (x, -7.6, z), (x, -4.2, z), (x, -2.6, z)], [0.9, 1.0, 1.0, 0.72], 12,
             C('navy', 3), cap_end=C('navy', 0))
        tube(mb, [(x, -8.3, z), (x, -8.25, z)], [0.8, 0.9], 12, C('coral', 3))
        K.add_tube(mb, [(x, -8.3, z), (x, G_NOZ_Y, z)], [0.72, 0.9], 12, lambda k, i: C('grey', 3))
        rr = K.add_tube(mb, [(x, G_NOZ_Y, z), (x, G_NOZ_Y + 0.05, z)], [0.9, 0.78], 12, lambda k, i: C('grey', 5))
        K.add_disc(mb, rr[-1], (x, G_NOZ_Y + 0.4, z), (x, G_NOZ_Y + 2, z), [(0.6, C('tire'))], C('navy', 0))
        # Seitenleitwerk auf der Gondel, leicht nach aussen gekippt
        Mf = Matrix.Translation((x, 0, z + 0.7)) @ Matrix.Rotation(s * math.radians(-14), 4, 'Y') \
            @ Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
        slab(mb, Mf, [(-8.2, 0.0), (-5.0, 0.0), (-7.0, 2.5), (-8.4, 2.5)], 0.32,
             by_z(C('coral', 4), C('coral', 3), C('coral', 2)))
    # Positionslichter (emissiv) an den Winglet-Wurzeln
    rng = random.Random(1)
    for s, col in ((-1, 'red'), (1, 'green')):
        K.add_shape(mb, K.ico(0), (s * 7.95, -6.0, 1.95), (0.16, 0.16, 0.16), rng,
                    lambda n, col=col: C(col, emit=True), smooth=False)
    # Fahrwerksschaechte (dunkle Platten unter dem Rumpf / Fluegel)
    for name, (h, L, ang) in G_GEAR.items():
        hx, hy, hz = h
        dy = -L if ang < 0 else L
        KK.box(mb, (hx, hy + dy / 2, hz - 0.2 if name == 'gear_nose' else 1.66), (0.7, abs(dy) + 1.1, 0.06),
               'navy', base=1, bevel=0.3)
    return mb


def glider_strut(h, L):
    mb = K.MB()
    hx, hy, hz = h
    KK.box(mb, (hx, hy, hz - L / 2), (0.26, 0.3, L), 'grey', base=2, bevel=0.3)
    KK.cyl(mb, (hx - 0.2, hy, hz), (hx + 0.2, hy, hz), 0.2, 8, 'navy')
    return mb


def glider_ski(h, L):
    mb = K.MB()
    hx, hy, hz = h
    zb = hz - L  # Oberkante Kufe
    KK.box(mb, (hx, hy, zb - SKI_T / 2), (0.5, 1.8, SKI_T), 'coral', base=3, bevel=0.45)
    KK.cyl(mb, (hx - 0.17, hy, zb + 0.02), (hx + 0.17, hy, zb + 0.02), 0.16, 6, 'navy')
    return mb


def glider_exhaust(x, z):
    mb = K.MB()
    y0 = G_NOZ_Y + 0.25
    K.add_tube(mb, [(x, y0, z), (x, y0 - 0.5, z), (x, y0 - 1.5, z), (x, y0 - 2.4, z)], [0.66, 0.74, 0.5, 0.12],
               10, lambda k, i: C('glow', emit=True), cap_cell=C('glow', emit=True))
    K.add_tube(mb, [(x, y0 - 0.1, z), (x, y0 - 1.0, z), (x, y0 - 3.1, z)], [0.4, 0.42, 0.06], 8,
               lambda k, i: C('light', emit=True), cap_cell=C('light', emit=True))
    return mb


def build_glider():
    KK.clear_scene()
    bones = [('root', (0, 0, 0), (0, 0.8, 0), None)]
    for name, (h, L, ang) in G_GEAR.items():
        bones.append(ybone(name, h, 'root'))
        bones.append(ybone(name.replace('gear', 'ski'), (h[0], h[1], h[2] - L), name))
    for side, (x, z) in zip(('left', 'right'), G_ENG):
        bones.append(ybone('exhaust_' + side, (x, G_NOZ_Y + 0.25, z), 'root'))
    arm = KK.make_armature('space_glider', bones)
    parts = []

    def part(name, mb, bone):
        o = KK.build(mb, name)
        KK.attach(o, arm, bone)
        parts.append(o)

    part('glider_body', glider_body(), 'root')
    for name, (h, L, ang) in G_GEAR.items():
        part(name, glider_strut(h, L), name)
        part(name.replace('gear', 'ski'), glider_ski(h, L), name.replace('gear', 'ski'))
    for side, (x, z) in zip(('left', 'right'), G_ENG):
        part('exhaust_' + side, glider_exhaust(x, z), 'exhaust_' + side)

    def gear_pose(t):  # t=0 eingefahren, 1 ausgefahren
        p = {}
        for name, (h, L, ang) in G_GEAR.items():
            a = ang * (1 - t)
            p[name] = {'rot': (a, 0, 0)}
            p[name.replace('gear', 'ski')] = {'rot': (-a, 0, 0)}
        return p

    def thrust_pose(f):
        p = {}
        for i, side in enumerate(('left', 'right')):
            ph = 2 * math.pi * f / 24 + i * 0.9
            ph2 = 2 * math.pi * 3 * f / 24 + i * 1.7
            sl = 1.0 + 0.22 * math.sin(ph) + 0.06 * math.sin(ph2)
            sw = 1.0 + 0.07 * math.sin(ph + 0.6)
            p['exhaust_' + side] = {'scale': (sw, sl, sw)}
        return p

    acts = [make_action_sel(arm, 'Thrust', [(f, thrust_pose(f)) for f in range(0, 25, 2)], linear=True),
            make_action_sel(arm, 'GearDown', [(1, gear_pose(0.0)), (8, gear_pose(0.15)), (22, gear_pose(1.0)),
                                              (28, gear_pose(1.0))])]
    KK.stash_actions(arm, acts)
    KK.rest_pose(arm)
    previews = [('rest+thrust', thrust_pose(5), 145), ('gear up + thrust, rear view', KK.merge(gear_pose(0.0), thrust_pose(5)), -35)]
    return arm, parts, acts, previews


# ------------------------------------------------------------------ 2) Orbital-Shuttle + Ringstation

SB = 7.4            # Unterkante Shuttle-Rumpf
S_HW, S_ZT = 2.4, 4.5
BAY_CLIP = SB + 3.2
BAY_Y0, BAY_Y1 = -6.5, 6.0
R_MAJ, R_MIN, R_Z = 13.2, 1.8, 3.6   # Ring: 30 m Aussendurchmesser
SOLAR = [math.radians(a) for a in (45, 135, 225, 315)]
SOL_R0, SOL_R1 = 16.0, 24.0
EXP_S = 3.0


def shuttle_body():
    mb = K.MB()

    def hull(n, i):
        if n.z < -0.55:
            return C('navy', 2)
        if i >= 10:
            return C('navy', 3)
        if n.z > 0.85 and 3 <= i <= 4:
            return C('navy', 1)   # Laderaumboden
        if i == 1:
            return C('coral', 3)
        return C('cream', 4 if n.z > 0.6 else 3)

    zt = SB + S_ZT
    secs = [(-11.0, 2.05, SB + 0.4, SB + 4.1, None), (-10.6, 2.3, SB + 0.1, SB + 4.4, None),
            (-10.0, S_HW, SB, zt, None), (-6.6, S_HW, SB, zt, None), (BAY_Y0, S_HW, SB, zt, BAY_CLIP),
            (BAY_Y1, S_HW, SB, zt, BAY_CLIP), (BAY_Y1 + 0.1, S_HW, SB, zt, None), (7.6, 2.3, SB + 0.05, SB + 4.3, None),
            (9.6, 1.85, SB + 0.35, SB + 3.75, None), (11.1, 1.15, SB + 0.85, SB + 2.95, None),
            (11.6, 0.85, SB + 1.1, SB + 2.65, None), (12.4, 0.25, SB + 1.6, SB + 2.1, None)]
    loft(mb, secs, 20, hull, exp=EXP_S, bulge=0.5)
    rng = random.Random(2)
    # Cockpitfenster
    K.add_shape(mb, K.ico(1), (0, 9.4, SB + 3.55), (1.25, 0.95, 0.42), rng, lambda n: C('glass'), smooth=False)
    # Deltafluegel: oben creme, unten navy (Hitzeschild), Vorderkante koralle
    wing = [(2.0, -10.6), (8.6, -10.4), (8.8, -8.4), (2.0, 4.0)]
    wfn = by_z(C('cream', 4), C('coral', 3), C('navy', 2))
    M = Matrix.Translation((0, 0, SB + 0.45))
    slab(mb, M, wing, 0.6, wfn)
    slab(mb, M, mirror_poly(wing), 0.6, wfn)
    # Seitenleitwerk
    Mf = Matrix.Translation((0, 0, 0)) @ Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    slab(mb, Mf, [(-11.1, SB + 3.9), (-6.8, SB + 3.9), (-9.8, SB + 8.6), (-11.7, SB + 8.6)], 0.5,
         by_z(C('turq', 4), C('turq', 3), C('turq', 2)))
    # OMS-Gondeln
    for s in (-1, 1):
        tube(mb, [(s * 1.45, -11.2, SB + 4.0), (s * 1.45, -9.5, SB + 4.25), (s * 1.45, -7.0, SB + 4.25)],
             [0.55, 0.7, 0.4], 10, C('cream', 3), cap_end=C('cream', 4), cap_start=C('grey', 2))
    # Haupttriebwerke
    for x, z, r in ((0, SB + 3.1, 0.95), (-1.15, SB + 1.45, 0.85), (1.15, SB + 1.45, 0.85)):
        tube(mb, [(x, -10.7, z), (x, -11.2, z)], [r * 0.55, r * 0.55], 8, C('grey', 2))
        rr = K.add_tube(mb, [(x, -11.2, z), (x, -12.0, z), (x, -12.6, z)], [r * 0.6, r * 0.82, r], 12,
                        lambda k, i: C('grey', 4))
        K.add_disc(mb, rr[-1], (x, -11.7, z), (x, -10, z), [(0.8, C('tire'))], C('navy', 0))
    # Laderaum: Seitenwaende + Fracht (sichtbar bei offenen Klappen)
    for s in (-1, 1):
        KK.box(mb, (s * 2.15, (BAY_Y0 + BAY_Y1) / 2, BAY_CLIP + 0.12), (0.22, BAY_Y1 - BAY_Y0, 0.3), 'grey',
               base=3, bevel=0.3)
    tube(mb, [(0.25, -5.6, BAY_CLIP + 0.55), (0.25, 0.8, BAY_CLIP + 0.55)], [0.55, 0.55], 12, C('coral', 3),
         cap_end=C('cream', 4), cap_start=C('cream', 4))
    KK.box(mb, (0.0, 3.2, BAY_CLIP + 0.42), (1.6, 2.6, 0.8), 'turq', base=3, bevel=0.3)
    KK.box(mb, (0.0, 3.2, BAY_CLIP + 0.86), (0.9, 1.6, 0.12), 'navy', base=2, bevel=0.3)
    # Andockluke unten
    tube(mb, [(0, 0.0, SB + 0.3), (0, 0.0, SB - 0.25)], [1.3, 1.25], 12, C('grey', 3), cap_end=C('grey', 2))
    return mb


def _door_arcs(side, steps=6, th=0.14):
    zc, hz = SB + S_ZT / 2, S_ZT / 2
    t0 = math.asin(((BAY_CLIP - zc) / hz) ** (EXP_S / 2))
    out, inn = [], []
    for j in range(steps + 1):
        t = t0 + (math.pi / 2 - t0) * j / steps
        cx, cz = _se(t, EXP_S)
        x, z = side * S_HW * cx, zc + hz * cz
        out.append((x, z))
        inn.append((x * (1 - th / S_HW), zc + (z - zc) * (1 - th / hz)))
    return out, inn


def bay_door(side):
    """Gebogene Klappe von der Scharnierkante (aussen) bis zur Mittellinie."""
    mb = K.MB()
    out, inn = _door_arcs(side)
    y0, y1 = BAY_Y0 + 0.05, BAY_Y1 - 0.05
    zc = SB + S_ZT / 2
    A = [[mb.vert((x, y, z)) for x, z in out] for y in (y0, y1)]
    B = [[mb.vert((x, y, z)) for x, z in inn] for y in (y0, y1)]
    m = len(out)
    for j in range(m - 1):
        mid = Vector(((out[j][0] + out[j + 1][0]) / 2, 0, (out[j][1] + out[j + 1][1]) / 2 - zc))
        top = C('cream', 5 if j >= m - 3 else 4)
        _face_dir(mb, [A[0][j], A[0][j + 1], A[1][j + 1], A[1][j]], top, mid)
        _face_dir(mb, [B[0][j], B[0][j + 1], B[1][j + 1], B[1][j]], C('grey', 2), -mid)
        for e, wy in ((0, -1), (1, 1)):
            _face_dir(mb, [A[e][j], A[e][j + 1], B[e][j + 1], B[e][j]], C('cream', 2), (0, wy, 0))
    for j, wx in ((0, side), (m - 1, -side)):
        _face_dir(mb, [A[0][j], A[1][j], B[1][j], B[0][j]], C('cream', 2), (wx, 0, 0))
    # Radiator-Streifen auf der Innenseite (sichtbar wenn offen)
    return mb


def door_hinge(side):
    out, _ = _door_arcs(side)
    return (out[0][0], BAY_Y0, out[0][1])


def station_body():
    mb = K.MB()
    # Torus-Ring
    seg, sides = 40, 10
    rings = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        c = Vector((R_MAJ * math.cos(a), R_MAJ * math.sin(a), R_Z))
        rad = Vector((math.cos(a), math.sin(a), 0))
        rings.append([mb.vert(c + (rad * math.cos(2 * math.pi * k / sides) + Z * math.sin(2 * math.pi * k / sides))
                              * R_MIN) for k in range(sides)])
    for i in range(seg):
        i2 = (i + 1) % seg
        a = 2 * math.pi * (i + 0.5) / seg
        c = Vector((R_MAJ * math.cos(a), R_MAJ * math.sin(a), R_Z))
        rad = Vector((math.cos(a), math.sin(a), 0))
        band = i % 5 == 0
        for k in range(sides):
            k2 = (k + 1) % sides
            mb.face([rings[i][k], rings[i][k2], rings[i2][k2], rings[i2][k]], (0, 0), False, inside=c)
            n = mb.normal(mb.f[-1][0])
            outward = n.dot(rad)
            if band:
                cell = C('turq', 4 if n.z > 0.5 else (2 if n.z < -0.5 else 3))
            elif outward > 0.75 and abs(n.z) < 0.4 and i % 2 == 1:
                cell = C('glass')
            elif n.z > 0.5:
                cell = C('cream', 4)
            elif n.z < -0.5:
                cell = C('grey', 3)
            elif outward < -0.3:
                cell = C('grey', 4)
            else:
                cell = C('cream', 3)
            mb.f[-1] = (mb.f[-1][0], cell, False)
    # Nabe
    tube(mb, [(0, 0, 0.9), (0, 0, 1.6), (0, 0, 5.4), (0, 0, 6.3)], [2.2, 3.0, 3.0, 2.4], 16, C('cream', 3),
         cap_start=C('grey', 2), cap_end=C('cream', 4))
    for z in (2.6, 4.4):
        tube(mb, [(0, 0, z - 0.3), (0, 0, z + 0.3)], [3.15, 3.15], 16, C('turq', 3))
    tube(mb, [(0, 0, 0.9), (0, 0, 0.09)], [0.9, 0.35], 8, C('grey', 2), cap_end=C('coral', 3))
    # Speichen
    for a in (0, 90, 180, 270):
        d = Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
        tube(mb, [d * 2.9 + Z * R_Z, d * (R_MAJ - R_MIN + 0.3) + Z * R_Z], [0.6, 0.6], 8, C('grey', 4))
        tube(mb, [d * 6.8 + Z * R_Z, d * 7.6 + Z * R_Z], [0.8, 0.8], 8, C('coral', 3))
    # Andockadapter zum Shuttle
    tube(mb, [(0, 0, 6.2), (0, 0, SB - 0.3)], [1.0, 1.0], 12, C('grey', 3))
    tube(mb, [(0, 0, SB - 0.6), (0, 0, SB - 0.2)], [1.45, 1.45], 12, C('turq', 3))
    # Solarmasten
    for a in SOLAR:
        d = Vector((math.cos(a), math.sin(a), 0))
        tube(mb, [d * (R_MAJ + R_MIN - 0.4) + Z * R_Z, d * SOL_R0 + Z * R_Z], [0.4, 0.3], 8, C('grey', 3),
             cap_end=C('navy', 3))
    return mb


def solar_panel(a):
    mb = K.MB()
    d = Vector((math.cos(a), math.sin(a), 0))
    t = Vector((-math.sin(a), math.cos(a), 0))
    head = d * SOL_R0 + Z * R_Z
    M = K.frame_matrix(head, d, x_hint=t)
    tube(mb, [head, head + d * (SOL_R1 - SOL_R0)], [0.14, 0.14], 6, C('steel'), cap_end=C('grey', 3))
    n = 3
    L = (SOL_R1 - SOL_R0 - 0.4) / n
    for j in range(n):
        yc = 0.4 + L * (j + 0.5)
        KK.box_m(mb, M, (3.4, L - 0.25, 0.1), 'navy', base=2, bevel=0.3, offset=(0, yc, 0))
        KK.box_m(mb, M, (3.6, 0.16, 0.16), 'grey', base=4, bevel=0.3, offset=(0, yc - L / 2 + 0.06, 0))
    KK.box_m(mb, M, (3.6, 0.16, 0.16), 'grey', base=4, bevel=0.3, offset=(0, SOL_R1 - SOL_R0, 0))
    return mb


def build_shuttle():
    KK.clear_scene()
    bones = [('root', (0, 0, 0), (0, 0.8, 0), None), ybone('station', (0, 0, R_Z), 'root'),
             ybone('shuttle', (0, 0, SB), 'root'),
             ybone('bay_left', door_hinge(-1), 'shuttle', 1.0), ybone('bay_right', door_hinge(1), 'shuttle', 1.0)]
    for i, a in enumerate(SOLAR):
        d = Vector((math.cos(a), math.sin(a), 0))
        h = d * SOL_R0 + Z * R_Z
        bones.append(('solar_%d' % (i + 1), tuple(h), tuple(h + d * 1.0), 'station'))
    arm = KK.make_armature('orbital_shuttle', bones)
    parts = []

    def part(name, mb, bone):
        o = KK.build(mb, name)
        KK.attach(o, arm, bone)
        parts.append(o)

    part('station', station_body(), 'station')
    part('shuttle', shuttle_body(), 'shuttle')
    part('bay_left', bay_door(-1), 'bay_left')
    part('bay_right', bay_door(1), 'bay_right')
    for i, a in enumerate(SOLAR):
        part('solar_%d' % (i + 1), solar_panel(a), 'solar_%d' % (i + 1))

    OPEN = math.radians(165)

    def bay_pose(t):
        return {'bay_left': {'rot': (0, -OPEN * t, 0)}, 'bay_right': {'rot': (0, OPEN * t, 0)}}

    def solar_pose(u):
        return {'solar_%d' % (i + 1): {'rot': (0, 2 * math.pi * u, 0)} for i in range(len(SOLAR))}

    acts = [make_action_sel(arm, 'BayOpen', [(1, bay_pose(0)), (6, bay_pose(0.06)), (36, bay_pose(1.0)),
                                             (40, bay_pose(1.0))]),
            make_action_sel(arm, 'SolarRotate', [(1 + 12 * i, solar_pose(i / 8)) for i in range(9)], linear=True)]
    KK.stash_actions(arm, acts)
    KK.rest_pose(arm)
    previews = [('closed', {}, 145), ('bay open + solar', KK.merge(bay_pose(1.0), solar_pose(0.12)), 145)]
    return arm, parts, acts, previews


# ------------------------------------------------------------------ Main

LICENSE = """spacecraft asset pack (space_glider.glb, orbital_shuttle.glb, preview_spacecraft.png)

Own original work, generated procedurally from code (scripts/blender/spacecraft.py).
No third-party assets, textures or meshes were used.

License: CC0 1.0 Universal (Public Domain Dedication)
https://creativecommons.org/publicdomain/zero/1.0/

To the extent possible under law, the author has waived all copyright and related or
neighboring rights to these works. You can copy, modify, distribute and use them,
even for commercial purposes, all without asking permission.
"""


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TMP, exist_ok=True)
    shots, results = [], {}
    for name, builder, budget, w, ctr, hx in (
            ('space_glider', build_glider, 5000, 27.0, (0, -1.2, 2.6), 6.5),
            ('orbital_shuttle', build_shuttle, 9000, 58.0, (0, 0, 7.0), None)):
        arm, parts, acts, previews = builder()
        rep = KK.report(parts, budget, arm)
        path = os.path.join(OUT, name + '.glb')
        KK.export([arm] + parts, path)
        ver = KK.verify_glb(path)
        results[name] = (rep, ver)
        print('REPORT', name, rep)
        print('VERIFY', name, ver)
        L = rep['size_xyz'][1]
        helpers = KK.preview_helpers(min(L, 26), front_y=rep['max_xyz'][1] + 0.5, human_x=hx)
        for label, pose, yaw in previews:
            KK.rest_pose(arm)
            apply_pose(arm, pose)
            for h in helpers:   # Vorschau-Etikett "front" zur jeweiligen Kamera drehen (sonst in der Heckansicht gespiegelt)
                if h.type == 'FONT':
                    h.rotation_euler = (math.radians(90), 0, math.radians(yaw))
            p = os.path.join(TMP, '%s_%d.png' % (name, len(shots)))
            KK.render_view(ctr, w, (1000, 760), p, yaw_deg=yaw)
            shots.append(p)
        KK.rest_pose(arm)
        KK.remove(helpers)
    KK.grid_images(shots, PREV, 2)
    lic = os.path.join(TMP, 'LICENSE.txt')
    with open(lic, 'w', encoding='utf-8') as fh:
        fh.write(LICENSE)
    KK.zip_dir([os.path.join(OUT, 'space_glider.glb'), os.path.join(OUT, 'orbital_shuttle.glb'), PREV, lic], ZIP)
    for name, (rep, ver) in results.items():
        print('SUMMARY', name, 'tris', rep['tris'], '/', rep['budget'], 'size', rep['size_xyz'], 'min',
              rep['min_xyz'], 'max', rep['max_xyz'], 'anims', ver['animations'], 'img', ver['images_embedded'])
        print('NODES', name, ver['nodes'])
    print('DONE')


if __name__ == '__main__':
    main()
