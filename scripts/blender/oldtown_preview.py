"""Vorschau fuer das Altstadt-Kit (wird von oldtown_kit.py aufgerufen, nur headless).

- preview_oldtown.png: Gassen-Ensemble (krumme Gasse mit Haeusern, Marktplatz, Rathaus, Tor, Kapelle)
  aus Augenhoehe (zwei Blicke) und von oben.
- preview_oldtown_kit.png: alle Modelle einzeln (3/4-Ansicht).
"""

import math
import os
import random

import bpy
from mathutils import Matrix, Vector

import kahl_kit as KK
import kahl_lowpoly as K
import kahl_preview as P

CURVE_R = 6.0


# ------------------------------------------------------------------ Gassenkette

PIECES = {
    'lane_straight_2m': ('straight', 2.0, 0, 0.0),
    'lane_straight_4m': ('straight', 4.0, 0, 0.0),
    'lane_slope_4m_4pct': ('straight', 4.0, 0, 0.16),
    'lane_slope_4m_8pct': ('straight', 4.0, 0, 0.32),
    'lane_stairs_4m': ('straight', 4.0, 0, 1.0),
}
for _d in (15, 30, 45):
    PIECES['lane_curve_%d_l' % _d] = ('curve', CURVE_R * math.radians(_d), 1, 0.0)
    PIECES['lane_curve_%d_r' % _d] = ('curve', CURVE_R * math.radians(_d), -1, 0.0)


def local_eval(kind, sgn, s):
    if kind == 'curve':
        a = s / CURVE_R
        if sgn > 0:
            return Vector((-CURVE_R + CURVE_R * math.cos(a), CURVE_R * math.sin(a))), a
        return Vector((CURVE_R - CURVE_R * math.cos(a), CURVE_R * math.sin(a))), -a
    return Vector((0.0, s)), 0.0


def rot2(v, a):
    c, s = math.cos(a), math.sin(a)
    return Vector((v.x * c - v.y * s, v.x * s + v.y * c))


class Chain:
    def __init__(self, start, yaw, names):
        self.items = []
        p, y, z = Vector(start), yaw, 0.0
        self.s_total = 0.0
        for n in names:
            kind, L, sgn, rise = PIECES[n]
            self.items.append((n, p.copy(), y, z, kind, L, sgn, rise, self.s_total))
            lp, lh = local_eval(kind, sgn, L)
            p = p + rot2(lp, y)
            y = y + lh
            z = z + rise
            self.s_total += L
        self.end = (p, y, z)

    def at(self, s):
        for (n, p, y, z, kind, L, sgn, rise, s0) in self.items:
            if s <= s0 + L + 1e-6:
                ls = max(0.0, s - s0)
                lp, lh = local_eval(kind, sgn, ls)
                return p + rot2(lp, y), y + lh, z + rise * ls / L
        p, y, z = self.end
        return p, y, z


# ------------------------------------------------------------------ Szene

class Scene:
    def __init__(self, meshes):
        self.meshes = meshes
        self.objs = []

    def put(self, name, x, y, z=0.0, yaw=0.0):
        me = self.meshes[name]
        ob = bpy.data.objects.new('ens_%s_%d' % (name, len(self.objs)), me)
        ob.location = (x, y, z)
        ob.rotation_euler = (0, 0, yaw)
        bpy.context.scene.collection.objects.link(ob)
        self.objs.append(ob)
        return ob

    def clear(self):
        KK.remove(self.objs)
        self.objs = []


def ground(size=140):
    mb = K.MB()
    h = size / 2
    idx = [mb.vert(p) for p in ((-h, -h, -0.06), (h, -h, -0.06), (h, h, -0.06), (-h, h, -0.06))]
    mb.face(idx, KK.C('grass'), False, inside=(0, 0, -1))
    return KK.build(mb, 'prev_ground')


def line_houses(sc, chain, side, names, man, s0=0.3, s_end=None, gap_rng=None, start_gap=0.0):
    """Haeuser entlang einer Gassenkette (side +1 rechts, -1 links), Front zur Gasse."""
    rng = gap_rng or random.Random(1)
    s = s0 + start_gap
    s_end = chain.s_total if s_end is None else s_end
    placed = []
    for n in names:
        m = man['models'][n]
        W = m['width']
        D = m['depth']
        if s + W > s_end:
            break
        sc_ = s + W / 2
        p, h, z = chain.at(sc_)
        r = Vector((math.cos(h), math.sin(h)))
        front = max(D / 2, m.get('glass_front_y', 0.0))
        c = p + r * side * (2.05 + front)
        yaw = h + (math.pi / 2 if side > 0 else -math.pi / 2)
        sc.put(n, c.x, c.y, z, yaw)
        placed.append((n, c, yaw, z, W, D, sc_))
        s += W + rng.uniform(0.0, 0.25)
    return placed


def put_chain(sc, chain):
    for (n, p, y, z, *_r) in chain.items:
        sc.put(n, p.x, p.y, z, y)


def build_ensemble(sc, man):
    rng = random.Random(7)
    # Marktplatz 12 x 12 aus 4x4-Kacheln, Mitte mit Faecherpflaster
    for i in (-1, 0, 1):
        for j in (-1, 0, 1):
            sc.put('plaza_4x4_fan' if (i, j) == (0, 0) else 'plaza_4x4', i * 4, j * 4, 0, rng.choice((0, math.pi / 2)))
    sc.put('oldtown_fountain', 0, 0)
    sc.put('oldtown_stall_fruit', -3.6, 2.6, 0, math.pi * 0.08)
    sc.put('oldtown_stall_wood', 3.4, -2.8, 0, math.pi * 1.05)
    sc.put('oldtown_stall_cloth', -3.8, -2.4, 0, -math.pi * 0.55)
    sc.put('prop_cart', 2.6, 3.2, 0, -0.7)
    sc.put('prop_lantern_post', -5.4, 5.4)
    sc.put('prop_lantern_post', 5.4, -5.4)
    sc.put('prop_flower_tub', 1.4, -1.9)
    sc.put('prop_bench_wood', -1.2, -4.8, 0, math.pi)
    # Rathaus an der Suedkante (Front nach +Y zum Platz)
    sc.put('oldtown_townhall', -3.0, -6.0 - 4.5 - 0.5)
    for k in range(3):
        sc.put('plaza_4x4', -12 + k * 4 + 2, -8.0, 0) if False else None
    # Wirtshaus an der Ostkante (Front nach -X)
    sc.put('oldtown_tavern_open', 6.0 + 0.55 + 4.5, -0.5, 0, math.pi / 2)
    sc.put('prop_barrel', 6.6, 4.6)
    sc.put('prop_barrel', 7.2, 4.3, 0, 0.5)
    sc.put('prop_crate', 6.8, -5.6, 0, 0.3)
    # Gasse A nach Norden: krumm, ansteigend, Treppe, endet am Stadttor
    A = Chain((0, 6), 0.0, ['lane_straight_4m', 'lane_curve_15_l', 'lane_straight_4m', 'lane_curve_30_r',
                            'lane_slope_4m_8pct', 'lane_straight_2m', 'lane_curve_15_r', 'lane_stairs_4m',
                            'lane_straight_4m', 'lane_curve_30_l', 'lane_straight_4m', 'lane_straight_2m'])
    put_chain(sc, A)
    left = ['oldtown_house_01', 'oldtown_house_07', 'oldtown_house_03', 'oldtown_house_08_open', 'oldtown_house_02',
            'oldtown_house_10', 'oldtown_house_05']
    right = ['oldtown_house_san_02', 'oldtown_house_04', 'oldtown_house_09', 'oldtown_house_06',
             'oldtown_house_01_open', 'oldtown_house_san_01', 'oldtown_house_07']
    pl = line_houses(sc, A, -1, left, man, s0=0.2, s_end=A.s_total - 6.5, gap_rng=random.Random(3))
    pr = line_houses(sc, A, 1, right, man, s0=0.0, s_end=A.s_total - 6.5, gap_rng=random.Random(4))
    # Waescheleinen quer ueber die Gasse
    for s, L in ((7.0, 4), (17.5, 4), (27.0, 4)):
        p, h, z = A.at(s)
        sc.put('prop_clothesline_%dm' % L, p.x, p.y, z + 5.6, h + 0.0)
    # Kleinkram an den Hauswaenden
    for s, nm in ((3.0, 'prop_flower_tub'), (11.0, 'prop_barrel'), (14.5, 'prop_planter_stone'),
                  (22.0, 'prop_woodpile_small'), (25.0, 'prop_flower_tub')):
        p, h, z = A.at(s)
        r = Vector((math.cos(h), math.sin(h)))
        side = 1 if int(s) % 2 else -1
        c = p + r * side * 1.55
        sc.put(nm, c.x, c.y, z, h + (math.pi / 2 if side < 0 else -math.pi / 2))
    p, h, z = A.at(9.0)
    sc.put('prop_lantern_wall', *(p + Vector((math.cos(h), math.sin(h))) * 2.05), z + 3.2, h + math.pi / 2)
    p, h, z = A.at(4.5)
    sc.put('prop_cat_lying', *(p + Vector((math.cos(h), math.sin(h))) * -1.7), z + 0.0, h)
    # Stadttor am Ende
    p, h, z = A.end
    d = Vector((-math.sin(h), math.cos(h)))
    c = p + d * 3.0
    sc.put('oldtown_gate', c.x, c.y, z, h)
    for sx in (-1, 1):
        q = c + Vector((math.cos(h), math.sin(h))) * sx * (3.2 + 4.5 + 4.0)
        sc.put('oldtown_wall_8m', q.x, q.y, z, h)
    # Gasse B nach Westen zur Kapelle
    B = Chain((-6, 0), math.pi / 2, ['lane_straight_4m', 'lane_curve_30_r', 'lane_straight_4m', 'lane_curve_15_l',
                                     'lane_curve_15_l', 'lane_straight_2m'])
    put_chain(sc, B)
    line_houses(sc, B, 1, ['oldtown_house_05', 'oldtown_house_02', 'oldtown_house_09'], man, s0=0.3,
                gap_rng=random.Random(5))
    line_houses(sc, B, -1, ['oldtown_house_04', 'oldtown_house_10'], man, s0=0.3,
                gap_rng=random.Random(6))
    p, h, z = B.end
    d = Vector((-math.sin(h), math.cos(h)))
    c = p + d * (5.0 + 0.95 + 0.3)
    sc.put('oldtown_chapel', c.x, c.y, z, h + math.pi)
    sc.put('plaza_4x4', *(p + d * 2.0), z, h)
    p, h, z = B.at(3.0)
    sc.put('prop_lantern_post', *(p + Vector((math.cos(h), math.sin(h))) * 1.6), z)
    # Gasse C (Treppengasse) Richtung Sued-West hinter dem Rathaus
    return A, B, pl, pr


def persp(cam, loc, target, lens):
    cam.data.type = 'PERSP'
    cam.data.lens = lens
    cam.data.sensor_fit = 'HORIZONTAL'
    cam.data.clip_end = 600
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()


def render_ensemble(meshes, man, prev_dir, tmp):
    sc = Scene(meshes)
    g = ground()
    A, B, pl, pr = build_ensemble(sc, man)
    shots = []
    cam = P.setup_scene(1600, 900)
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1600, 900
    # Augenhoehe 1: vom Marktplatz in die krumme Gasse
    persp(cam, (-0.3, 3.0, 1.7), (-2.0, 16.0, 4.8), 22)
    pth = os.path.join(tmp, '_ens_eye1.png')
    bpy.context.scene.render.filepath = pth
    bpy.ops.render.render(write_still=True)
    shots.append(pth)
    # Augenhoehe 2: aus der Gasse zurueck auf Platz, Rathaus und Turm
    p, h, z = A.at(12.0)
    persp(cam, (p.x, p.y, z + 1.7), (-1.5, -8.0, 7.5), 18)
    pth = os.path.join(tmp, '_ens_eye2.png')
    bpy.context.scene.render.filepath = pth
    bpy.ops.render.render(write_still=True)
    shots.append(pth)
    # Von oben
    cam.data.type = 'ORTHO'
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1600, 1200
    cam.data.ortho_scale = 92
    cam.location = (-8.0, 14.0, 200)
    cam.rotation_euler = (0, 0, 0)
    pth = os.path.join(tmp, '_ens_top.png')
    bpy.context.scene.render.filepath = pth
    bpy.ops.render.render(write_still=True)
    shots.append(pth)
    sc.clear()
    KK.remove([g])
    out = os.path.join(prev_dir, 'preview_oldtown.png')
    P.stitch_vertical(shots, out, max_width=1600)
    return out


def render_kit(meshes, man, prev_dir, tmp):
    names = [n for n in man['models'] if not n.endswith('_open') or n in ('oldtown_house_01_open',
                                                                          'oldtown_tavern_open')]
    names = [n for n in names if not n.endswith('_far') or n in ('oldtown_house_04_far', 'oldtown_townhall_far')]
    shots = []
    sc = Scene(meshes)
    for n in names:
        m = man['models'][n]
        mn, mx = Vector(m['min_xyz']), Vector(m['max_xyz'])
        c = (mn + mx) / 2
        ext = max(mx.x - mn.x, mx.y - mn.y, (mx.z - mn.z) * 1.15, 1.0)
        sc.put(n, 0, 0, 0)
        w = ext * 1.35
        t = KK.title('%s  %d' % (n.replace('oldtown_', ''), m['tris']), (c.x, c.y, c.z + w * 0.36), w * 0.05,
                     rot_z=math.radians(145))
        pth = os.path.join(tmp, '_k_%03d.png' % len(shots))
        KK.render_view((c.x, c.y, c.z), w, (420, 360), pth, elev_deg=20, yaw_deg=145)
        KK.remove([t])
        sc.clear()
        shots.append(pth)
    out = os.path.join(prev_dir, 'preview_oldtown_kit.png')
    KK.grid_images(shots, out, 8, max_width=3360)
    return out


def render_all(meshes, man, prev_dir):
    tmp = os.path.join(os.path.dirname(prev_dir), '..', 'build', 'tmp_oldtown')
    tmp = os.path.abspath(tmp)
    os.makedirs(tmp, exist_ok=True)
    os.makedirs(prev_dir, exist_ok=True)
    a = render_ensemble(meshes, man, prev_dir, tmp)
    b = render_kit(meshes, man, prev_dir, tmp)
    if os.environ.get('OLDTOWN_DETAIL'):
        render_detail(meshes, man, tmp)
    print('PREVIEW', a, b)


def render_detail(meshes, man, tmp):
    sc = Scene(meshes)
    shots = []
    for n, yaw, el in (('oldtown_house_04', 150, 15), ('oldtown_house_06', 210, 15),
                       ('oldtown_house_san_01', 145, 10), ('oldtown_tavern_open', 160, 12),
                       ('oldtown_townhall', 150, 18), ('oldtown_house_10', 215, 25)):
        m = man['models'][n]
        mn, mx = Vector(m['min_xyz']), Vector(m['max_xyz'])
        c = (mn + mx) / 2
        sc.put(n, 0, 0, 0)
        pth = os.path.join(tmp, '_d_%02d.png' % len(shots))
        KK.render_view((c.x, c.y, c.z), max(mx.z - mn.z, mx.x - mn.x) * 1.15, (900, 900), pth, elev_deg=el, yaw_deg=yaw)
        sc.clear()
        shots.append(pth)
    KK.grid_images(shots, os.path.join(tmp, 'detail.png'), 3, max_width=2700)
