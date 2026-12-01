"""Cut All the Trees – Modelle der neuen Produzenten-Leiter (CC0, eigene Arbeit).

Aenderungslog 2026-12-01 „Sci-Fi raus, neue Produzenten-Leiter“:
  - Tiere mit Firmen-Ausruestung (Mini-Warnweste in Signalorange mit Reflexstreifen, kleiner Bauhelm,
    Namensschild): termite (Trupp aus fuenf Termiten), woodpecker, squirrel, beaver
    -> assets/models/animals/<id>.glb (ein geskinntes Mesh je Tier, starre Gewichte je Knochen)
  - Kettenrodung (P10): Schiffs-Ankerkette (Einzelglied, 2-m-Segment, je mit _far) und Kettenschaekel
    mit Anbauplatte fuer das Heck des Bulldozers -> assets/models/chain/
  - Fahrzeuge statt Raumgleiter/Orbitalfaehre: seaplane (Wasserflugzeug), skycrane (Lasten-Hubschrauber)
    als Hero-Modelle mit _far -> assets/models/aircraft_hero/ (Konventionen wie vehicles_hero.py)

Aufruf (aus dem Repo-Wurzelverzeichnis, headless):
    blender -b --factory-startup -P scripts/blender/neue_stufen.py -- animals|chain|vehicles [nopreview]
Je Gruppe ein eigener Lauf (Tiere/Kette nutzen die 256er-Bau-Palette, Fahrzeuge die Kit-Palette).
Vorschaubilder: build/model_previews/<id>.png (nicht eingecheckt).
Konventionen: Blender Z-up, Front +Y (Godot -Z), Meter, Ursprung am Boden.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import kahl_kit as KK  # noqa: E402
import kahl_lowpoly as K  # noqa: E402

importlib.reload(KK)
import aircraft as A  # noqa: E402
import vehicles_hero as VH  # noqa: E402

K = KK.K
Z = Vector((0, 0, 1))
X = Vector((1, 0, 0))
TAU = 2 * math.pi
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(globals().get('__file__', 'x'))), '..', '..'))
PREV_DIR = os.path.join(ROOT, 'build', 'model_previews')
TMP = os.path.join(ROOT, 'build', 'tmp_neue_stufen')
FPS = 24
GEN = 'scripts/blender/neue_stufen.py'


# ------------------------------------------------------------------ allgemeine Helfer

def C(name, s=3, emit=False):
    return KK.C(name, s, emit)


def xf(mb, M):
    for i, v in enumerate(mb.v):
        mb.v[i] = M @ v
    return mb


def ell(mb, c, r, col, sub=1, tilt=0.0, rot=0.0, smooth=True):
    fn = col if callable(col) else KK.flat(col)
    K.add_shape(mb, K.ico(sub), Vector(c), r, None, fn, smooth=smooth, tilt=tilt, rot=rot)


def tube(mb, pts, radii, sides, col, s=3, cap=True, smooth=False):
    c = C(col, s)
    K.add_tube(mb, [Vector(p) for p in pts], radii, sides, lambda k, i: c, cap_cell=c if cap else None,
               cap_start_cell=c if cap else None, smooth=smooth)


def glb_json(path):
    return VH.glb_json(path)


def vec(v):
    return [round(float(x), 3) for x in v]


def bounds(objs):
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    pts = []
    for o in objs:
        if o.type != 'MESH':
            continue
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        pts += [ev.matrix_world @ v.co for v in me.vertices]
        ev.to_mesh_clear()
    mn = [min(p[i] for p in pts) for i in range(3)]
    mx = [max(p[i] for p in pts) for i in range(3)]
    return mn, mx


def tris_of(objs):
    return sum(K.tri_count(o) for o in objs if o.type == 'MESH')


def write_manifest(folder, models, header):
    path = os.path.join(ROOT, 'assets', 'models', folder, 'manifest.json')
    old = {}
    head = dict(header)
    if os.path.exists(path):
        with open(path, encoding='utf-8') as fh:
            js = json.load(fh)
        old = js.get('models', {})
        for k, v in js.items():
            if k != 'models':
                head.setdefault(k, v)
    old.update(models)
    head['models'] = dict(sorted(old.items()))
    with open(path, 'w', encoding='utf-8', newline='\n') as fh:
        json.dump(head, fh, indent=1, ensure_ascii=False)
    return path


# ------------------------------------------------------------------ Firmen-Ausruestung

def helmet(mb, c, r, h, col='signal', sides=8):
    """Bauhelm: Kegelstumpf-Kuppel, Krempe, Mittelgrat. c = Mitte der Helmunterkante."""
    c = Vector(c)
    KK.cyl(mb, c, c + Z * h, r, sides, col, r2=r * 0.6)
    KK.cyl(mb, c - Z * h * 0.1, c + Z * h * 0.08, r * 1.28, sides, col, base=2)
    KK.box(mb, c + Z * h * 0.72, (r * 0.28, r * 1.5, h * 0.55), col, base=4, bevel=0.3 if sides > 6 else 0.0)


def vest(mb, a, b, radii, sides=8, stripes=(0.5,), sw=0.14, col='orange'):
    """Warnweste als offener Schlauch von a nach b (Rumpf fuellt die Enden), Reflexstreifen als Ringe."""
    a, b = Vector(a), Vector(b)
    n = len(radii)
    pts = [a.lerp(b, i / (n - 1)) for i in range(n)]
    tube(mb, pts, radii, sides, col, cap=False)
    d = b - a
    for f in stripes:
        # Radius an der Stelle f (lineare Interpolation zwischen den Stuetzstellen)
        x = f * (n - 1)
        i = min(int(x), n - 2)
        r = radii[i] + (radii[i + 1] - radii[i]) * (x - i)
        p0, p1 = a + d * (f - sw / 2), a + d * (f + sw / 2)
        tube(mb, [p0, p1], [r * 1.045, r * 1.045], sides, 'stripe_white', cap=False)


def name_tag(mb, c, n, up, w, h, bar='navy', logo='red', small=False):
    """Namensschild: weisses Plaettchen, zwei Schriftzeilen, kleines Firmenlogo (small: eine Zeile, ohne Fase)."""
    n, up = Vector(n).normalized(), Vector(up).normalized()
    M = K.frame_matrix(Vector(c), n, x_hint=n.cross(up))
    t = min(w, h) * 0.18
    KK.box_m(mb, M, (w, t, h), 'white', 4, bevel=0.0 if small else 0.2)
    if small:
        KK.box_m(mb, M, (w * 0.5, t * 0.5, h * 0.18), bar, 3, bevel=0.0, offset=(w * 0.15, t * 0.55, 0))
        KK.box_m(mb, M, (h * 0.4, t * 0.5, h * 0.4), logo, 3, bevel=0.0, offset=(-w * 0.28, t * 0.55, 0))
        return
    KK.box_m(mb, M, (w * 0.55, t * 0.5, h * 0.14), bar, 3, bevel=0.0, offset=(w * 0.12, t * 0.55, h * 0.12))
    KK.box_m(mb, M, (w * 0.42, t * 0.5, h * 0.12), bar, 3, bevel=0.0, offset=(w * 0.05, t * 0.55, -h * 0.18))
    KK.box_m(mb, M, (h * 0.32, t * 0.5, h * 0.32), logo, 3, bevel=0.0, offset=(-w * 0.32, t * 0.55, h * 0.05))


# ------------------------------------------------------------------ Tier-Rig (ein Mesh, starre Gewichte)

class Rig:
    def __init__(self, name):
        self.name = name
        self.bones = [('root', (0, 0, 0), (0, 0.04, 0), None)]
        self.parts = []

    def bone(self, name, head, parent='root', fwd=(0, 1, 0), ln=0.04):
        h = Vector(head)
        self.bones.append((name, tuple(h), tuple(h + Vector(fwd).normalized() * ln), parent))

    def add(self, bone, mb):
        self.parts.append((bone, mb))

    def build(self):
        arm = KK.make_armature(self.name, self.bones)
        mb = K.MB()
        ranges = []
        for b, m in self.parts:
            s = len(mb.v)
            mb.extend(m)
            ranges.append((b, s, len(mb.v)))
        obj = KK.build(mb, self.name + '_mesh')
        assert len(obj.data.vertices) == len(mb.v), 'validate hat Vertices entfernt'
        for bn, _, _, _ in self.bones:
            obj.vertex_groups.new(name=bn)
        for b, s, e in ranges:
            obj.vertex_groups[b].add(list(range(s, e)), 1.0, 'REPLACE')
        obj.parent = arm
        mod = obj.modifiers.new('Armature', 'ARMATURE')
        mod.object = arm
        return arm, obj


def loop_act(arm, name, frames, fn):
    keys = [(1 + f, fn(f / frames)) for f in range(frames + 1)]
    return KK.make_action(arm, name, keys, linear=True)


def pose_at(arm, act, frame):
    """Pose einer Action an einem Frame (vorher anderer Frame, sonst wertet Blender nicht neu aus)."""
    bpy.context.scene.frame_set(frame + 1)
    KK.set_pose_from_action(arm, act, frame)
    bpy.context.view_layer.update()


def pulse(x, k=6):
    """Spitze bei x = 0 (mod 1), Breite ueber k."""
    return (0.5 + 0.5 * math.cos(TAU * x)) ** k


# ------------------------------------------------------------------ 1a) Termiten-Trupp

TERMITES = [  # (x, y, Gierwinkel, Vorarbeiter?)
    (0.0, 0.16, 0.0, True), (-0.22, 0.05, 0.22, False), (0.23, 0.04, -0.2, False),
    (-0.12, -0.24, 0.12, False), (0.13, -0.26, -0.1, False),
]
T_LEGS = [(0.014, 0.018), (0.0, 0.0), (-0.014, -0.02)]  # (y Ansatz an der Brust, y-Versatz Fuss)
T_PHASE = [0.0, 0.37, 0.71, 0.18, 0.55]
T_CHIP = (2, 4)  # diese Termiten tragen einen Holzspan im Maul


def termite_parts(i, foreman):
    """Arbeiter-Termite: heller, deutlich gegliederter Koerper (Kopf - Brust - Hinterleib), grosser Kopf mit
    dunklen Mandibeln und geknickten Fuehlern, sechs kurze Beine an der Brust, Warnweste als Band um die Brust."""
    body, head = K.MB(), K.MB()
    legs = {}
    ell(body, (0, -0.078, 0.05), (0.04, 0.066, 0.036),
        lambda n: C('cream', 3 + (1 if n.z > 0.5 else 0) - (1 if n.z < -0.5 else 0)))
    tube(body, [(0, -0.07, 0.05), (0, -0.062, 0.05)], [0.039, 0.039], 6, 'cream', 1, cap=False)  # Segmentfuge
    ell(body, (0, 0.0, 0.05), (0.022, 0.03, 0.022), 'cream', sub=0)                              # Brust
    vest(body, (0, -0.017, 0.05), (0, 0.017, 0.05), [0.026, 0.026], sides=6, stripes=(0.5,), sw=0.3)
    if foreman:
        name_tag(body, (-0.027, 0.0, 0.052), (-1, 0, 0), (0, 0, 1), 0.02, 0.014, logo='gold', small=True)
    ell(head, (0, 0.056, 0.058), (0.034, 0.036, 0.03), lambda n: C('wood_light', 4 if n.z > 0.4 else 3))
    for s in (-1, 1):
        tube(head, [(s * 0.016, 0.084, 0.048), (s * 0.019, 0.108, 0.045), (s * 0.004, 0.126, 0.044)],
             [0.007, 0.005, 0.003], 4, 'wood_dark', 2)
        tube(head, [(s * 0.017, 0.078, 0.076), (s * 0.03, 0.084, 0.108), (s * 0.046, 0.122, 0.114)],
             [0.0035, 0.0035, 0.0028], 3, 'wood_dark', 3)
    if foreman:
        helmet(head, (0, 0.054, 0.08), 0.03, 0.022, 'white', sides=6)
    if i in T_CHIP:
        M = Matrix.Translation((0.004, 0.124, 0.045)) @ Matrix.Rotation(0.5, 4, 'Z')
        KK.box_m(head, M, (0.045, 0.014, 0.008), 'wood_light', 5, bevel=0.0)
    for j, (y, dy) in enumerate(T_LEGS):
        for side, s in (('l', -1), ('r', 1)):
            m = K.MB()
            tube(m, [(s * 0.016, y, 0.044), (s * 0.04, y + dy, 0.06), (s * 0.054, y + dy * 1.6, 0.002)],
                 [0.005, 0.0045, 0.0035], 3, 'cream', 1)
            legs['leg%d%s' % (j, side)] = m
    return body, head, legs


def build_termite():
    rig = Rig('termite')
    for i, (px, py, yaw, foreman) in enumerate(TERMITES):
        M = Matrix.Translation((px, py, 0)) @ Matrix.Rotation(yaw, 4, 'Z')
        R = M.to_3x3()
        fwd = R @ Vector((0, 1, 0))
        body, head, legs = termite_parts(i, foreman)
        p = 't%d_' % i
        rig.bone(p + 'body', M @ Vector((0, 0.0, 0.05)), 'root', fwd, 0.03)
        rig.bone(p + 'head', M @ Vector((0, 0.03, 0.055)), p + 'body', fwd, 0.03)
        rig.add(p + 'body', xf(body, M))
        rig.add(p + 'head', xf(head, M))
        for ln, m in legs.items():
            j, side = int(ln[3]), ln[4]
            y = T_LEGS[j][0]
            s = -1 if side == 'l' else 1
            rig.bone(p + ln, M @ Vector((s * 0.016, y, 0.044)), p + 'body', fwd, 0.02)
            rig.add(p + ln, xf(m, M))
    arm, obj = rig.build()

    def idle(t):
        pose = {}
        for i in range(len(TERMITES)):
            ph = T_PHASE[i]
            p = 't%d_' % i
            pose[p + 'body'] = {'loc': (0, 0, 0.0015 * math.sin(TAU * (t + ph)))}
            pose[p + 'head'] = {'rot': (0.06 * math.sin(TAU * 2 * (t + ph)), 0, 0.28 * math.sin(TAU * (t + ph)))}
        return pose

    def walk(t):
        pose = {}
        for i in range(len(TERMITES)):
            p = 't%d_' % i
            ph = T_PHASE[i] * 0.2
            pose[p + 'body'] = {'loc': (0, 0, 0.003 * abs(math.sin(TAU * 2 * (t + ph)))),
                                'rot': (0, 0.05 * math.sin(TAU * 2 * (t + ph)), 0)}
            pose[p + 'head'] = {'rot': (0, 0, 0.08 * math.sin(TAU * 2 * (t + ph)))}
            for j in range(3):
                for side, s in (('l', -1), ('r', 1)):
                    setA = (j + (0 if side == 'l' else 1)) % 2 == 0
                    th = TAU * 2 * (t + ph) + (0 if setA else math.pi)
                    lift = 0.3 * max(0.0, math.cos(th))
                    pose[p + 'leg%d%s' % (j, side)] = {'rot': (0, -s * lift, -s * 0.38 * math.sin(th))}
        return pose

    def work(t):
        pose = {}
        for i in range(len(TERMITES)):
            p = 't%d_' % i
            ph = T_PHASE[i]
            chew = max(0.0, math.sin(TAU * 2 * (t + (0 if i == 0 else ph))))
            pose[p + 'body'] = {'loc': (0, 0.008 * chew, -0.002 * chew), 'rot': (-0.08 * chew, 0, 0)}
            pose[p + 'head'] = {'rot': (-0.32 * chew, 0, 0.1 * math.sin(TAU * 4 * (t + ph)))}
            for j in range(3):
                for side, s in (('l', -1), ('r', 1)):
                    pose[p + 'leg%d%s' % (j, side)] = {'rot': (0, 0, -s * 0.06 * chew)}
        return pose

    acts = [loop_act(arm, 'idle', 48, idle), loop_act(arm, 'walk', 24, walk), loop_act(arm, 'work', 24, work)]
    M0 = Matrix.Translation(TERMITES[0][:2] + (0,))
    KK.rest_pose(arm)
    mouth = KK.empty('mouth', M0 @ Vector((0, 0.128, 0.044)), arm, 't0_head')
    return dict(arm=arm, mesh=obj, acts=acts, mouth=mouth, hit=('work', 4), trunk_r=0.3,
                actions={
                    'idle': dict(loop=True, info='Trupp steht, Koepfe schauen sich versetzt um.'),
                    'walk': dict(loop=True, speed_mps=0.4, info='Dreifuss-Gang aller fuenf Termiten auf der Stelle.'),
                    'work': dict(loop=True, hit_frames=[4, 16],
                                 info='Alle nagen versetzt am Stamm vor dem Trupp (Vorarbeiter t0: Biss bei 4 und 16).'),
                },
                equipment='Je Termite eine Warnweste als oranges Band mit Reflexstreifen um die Brust; Vorarbeiter '
                          '(t0, vorn) mit weissem Helm und Namensschild; t2 und t4 tragen einen Holzspan im Maul.',
                scale_note='Stark ueberzeichnet (je Termite ca. 0,27 m statt 1 cm), damit der Trupp im Spiel lesbar ist.',
                description='Termiten-Trupp: fuenf Termiten in Keilformation, Blick +Y.')


# ------------------------------------------------------------------ 1b) Specht

WP_TILT = -0.4
WP_AXIS = Vector((0, -math.sin(WP_TILT), math.cos(WP_TILT)))
WP_FRONT = Vector((0, math.cos(WP_TILT), math.sin(WP_TILT)))


def build_woodpecker():
    rig = Rig('woodpecker')
    body, head, tail, legs, wings = K.MB(), K.MB(), K.MB(), {}, {}
    bc = Vector((0, -0.005, 0.15))
    ell(body, bc, (0.055, 0.055, 0.1), lambda n: C('white', 3) if n.y > 0.45 else C('black'), tilt=WP_TILT)
    vest(body, bc - WP_AXIS * 0.06, bc + WP_AXIS * 0.045, [0.05, 0.06, 0.055], sides=8, stripes=(0.5,), sw=0.14)
    name_tag(body, bc + WP_FRONT * 0.061 + WP_AXIS * 0.015, WP_FRONT, WP_AXIS, 0.036, 0.024)
    hc = Vector((0, 0.045, 0.265))

    def hcol(n):
        if n.z > 0.55:
            return C('black')
        return C('white', 4) if n.y > -0.25 else C('black')
    ell(head, hc, (0.042, 0.05, 0.044), hcol)
    ell(head, (0, 0.0, 0.29), (0.022, 0.032, 0.022), 'red', sub=1)  # roter Nackenfleck unter dem Helm
    KK.cyl(head, (0, 0.085, 0.262), (0, 0.165, 0.256), 0.016, 6, 'concrete', base=2, r2=0.002)
    for s in (-1, 1):
        ell(head, (s * 0.03, 0.075, 0.278), (0.008, 0.008, 0.008), 'black', sub=0)
        KK.box(head, (s * 0.034, 0.06, 0.25), (0.006, 0.04, 0.008), 'black', bevel=0.0)  # Bartstreif
    helmet(head, (0, 0.042, 0.296), 0.045, 0.04)
    for s, side in ((-1, 'l'), (1, 'r')):
        w = K.MB()
        ell(w, (s * 0.052, -0.03, 0.16), (0.016, 0.045, 0.085), 'black', tilt=WP_TILT)
        for k in range(3):
            p = Vector((s * 0.068, -0.03, 0.12)) + WP_AXIS * (0.03 * k) - WP_FRONT * 0.02
            KK.box(w, p, (0.004, 0.012, 0.008), 'white', 4, bevel=0.0)
        wings[side] = w
        lg = K.MB()
        tube(lg, [(s * 0.025, 0.0, 0.075), (s * 0.028, 0.02, 0.012)], [0.007, 0.006], 4, 'asphalt')
        for dx, dy in ((-0.01, 0.03), (0.01, 0.03), (0.0, -0.025)):
            KK.box(lg, (s * 0.028 + dx, 0.02 + dy / 2, 0.005), (0.007, abs(dy), 0.008), 'asphalt', bevel=0.0)
        legs[side] = lg
    a, b = Vector((0, -0.045, 0.085)), Vector((0, -0.11, 0.012))
    KK.box_m(tail, K.frame_matrix((a + b) / 2, b - a), (0.045, (b - a).length, 0.012), 'black', bevel=0.2)
    rig.bone('body', (0, 0, 0.085))
    rig.bone('head', (0, 0.03, 0.225), 'body')
    rig.bone('tail', (0, -0.045, 0.085), 'body')
    for s, side in ((-1, 'l'), (1, 'r')):
        rig.bone('wing_' + side, (s * 0.05, 0.0, 0.215), 'body')
        rig.bone('leg_' + side, (s * 0.025, 0.0, 0.075), 'root')
        rig.add('wing_' + side, wings[side])
        rig.add('leg_' + side, legs[side])
    rig.add('body', body)
    rig.add('head', head)
    rig.add('tail', tail)
    arm, obj = rig.build()

    def idle(t):
        look = 0.45 * math.sin(TAU * t) * (1 if math.sin(TAU * t) > 0 else 0.6)
        return {'body': {'loc': (0, 0, 0.002 * math.sin(TAU * 2 * t))},
                'head': {'rot': (0.05 * math.sin(TAU * 3 * t), 0, look)},
                'tail': {'rot': (0.08 * pulse(t * 2 - 0.3, 10), 0, 0)}}

    def walk(t):  # zwei Huepfer
        air = max(0.0, math.sin(TAU * 2 * t))
        return {'root': {'loc': (0, 0, 0.05 * air)},
                'body': {'rot': (-0.12 * air, 0, 0)},
                'head': {'rot': (0.1 * air, 0, 0)},
                'leg_l': {'rot': (-0.5 * air, 0, 0)}, 'leg_r': {'rot': (-0.5 * air, 0, 0)},
                'wing_l': {'rot': (0, -0.35 * air, 0)}, 'wing_r': {'rot': (0, 0.35 * air, 0)},
                'tail': {'rot': (0.15 * air, 0, 0)}}

    def work(t):  # drei Schlaege: Treffer bei Frame 1, 9, 17
        p = pulse(3 * t, 8)
        back = 1 - p
        return {'body': {'rot': (0.22, 0, 0)},
                'leg_l': {'rot': (0, 0, 0)}, 'leg_r': {'rot': (0, 0, 0)},
                'tail': {'rot': (-0.18, 0, 0)},
                'head': {'loc': (0, 0.03 * p - 0.012 * back, 0), 'rot': (-0.32 + 0.22 * back - 0.08 * p, 0, 0)},
                'wing_l': {'rot': (0, -0.05 * p, 0)}, 'wing_r': {'rot': (0, 0.05 * p, 0)}}

    acts = [loop_act(arm, 'idle', 48, idle), loop_act(arm, 'walk', 24, walk), loop_act(arm, 'work', 24, work)]
    KK.rest_pose(arm)
    mouth = KK.empty('mouth', (0, 0.165, 0.256), arm, 'head')
    return dict(arm=arm, mesh=obj, acts=acts, mouth=mouth, hit=('work', 1), trunk_r=0.25,
                actions={
                    'idle': dict(loop=True, info='Steht, schaut sich um, Schwanzzucken.'),
                    'walk': dict(loop=True, speed_mps=0.5, info='Zwei Huepfer auf der Stelle (Ursprung hebt sich).'),
                    'work': dict(loop=True, hit_frames=[1, 9, 17],
                                 info='Aufrecht mit Stuetzschwanz, hackt dreimal pro Zyklus in den Stamm (+Y). '
                                      'Der Spielcode darf das Modell am Stamm hoeher setzen (Stamm senkrecht vor dem Ursprung).'),
                },
                equipment='Warnweste mit Reflexstreifen, gelber Bauhelm (roter Nackenfleck schaut hervor), Namensschild auf der Brust.',
                scale_note='Leicht ueberzeichnet (0,34 m hoch, echter Schwarzspecht ca. 0,25 m).',
                description='Specht (Schwarz-Weiss, roter Nacken), Blick +Y.')


# ------------------------------------------------------------------ 1c) Eichhoernchen

SQ_TILT = 0.22
SQ_AXIS = Vector((0, math.cos(SQ_TILT), math.sin(SQ_TILT)))


def build_squirrel():
    rig = Rig('squirrel')
    body, head, tail = K.MB(), K.MB(), K.MB()
    arms, legs = {}, {}
    bc = Vector((0, -0.01, 0.12))

    def bcol(n):
        if n.z < -0.35 or (n.y > 0.65 and n.z < 0.25):
            return C('cream', 3)
        return C('rust', 4 if n.z > 0.6 else 3)
    ell(body, bc, (0.06, 0.11, 0.065), bcol, tilt=SQ_TILT)
    vest(body, bc - SQ_AXIS * 0.05, bc + SQ_AXIS * 0.06, [0.062, 0.07, 0.064], sides=8, stripes=(0.45,), sw=0.14)
    name_tag(body, bc + Vector((-0.07, 0.012, 0.004)), (-1, 0, 0), (0, 0, 1), 0.034, 0.022)
    name_tag(body, bc + Vector((0.07, 0.012, 0.004)), (1, 0, 0), (0, 0, 1), 0.034, 0.022)
    hc = Vector((0, 0.115, 0.18))
    ell(head, hc, (0.048, 0.055, 0.045), lambda n: C('cream', 3) if n.z < -0.3 else C('rust', 3))
    ell(head, (0, 0.16, 0.168), (0.026, 0.032, 0.024), lambda n: C('cream', 4) if n.z < -0.2 else C('rust', 4))
    ell(head, (0, 0.19, 0.176), (0.009, 0.007, 0.007), 'black', sub=0)
    KK.box(head, (0, 0.183, 0.151), (0.012, 0.006, 0.014), 'white', 4, bevel=0.0)
    for s in (-1, 1):
        ell(head, (s * 0.03, 0.146, 0.194), (0.009, 0.009, 0.01), 'black', sub=0)
        KK.cyl(head, (s * 0.045, 0.1, 0.205), (s * 0.062, 0.098, 0.262), 0.014, 5, 'rust', base=3, r2=0.002)
    helmet(head, (0, 0.11, 0.214), 0.042, 0.035)
    pts = [(0, -0.1, 0.12), (0, -0.17, 0.15), (0, -0.215, 0.24), (0, -0.185, 0.33), (0, -0.125, 0.365),
           (0, -0.075, 0.345)]
    rad = [0.025, 0.05, 0.065, 0.066, 0.05, 0.02]
    K.add_tube(tail, [Vector(p) for p in pts], rad, 8, lambda k, i: C('rust', 4 if k in (1, 2, 3) else 3),
               cap_cell=C('cream', 4), cap_start_cell=C('rust', 3), smooth=True)
    for s, side in ((-1, 'l'), (1, 'r')):
        a = K.MB()
        tube(a, [(s * 0.035, 0.07, 0.11), (s * 0.037, 0.088, 0.02)], [0.014, 0.011], 5, 'rust', 3)
        ell(a, (s * 0.037, 0.097, 0.012), (0.013, 0.02, 0.01), 'rust', sub=0)
        arms[side] = a
        lg = K.MB()
        ell(lg, (s * 0.045, -0.055, 0.085), (0.022, 0.05, 0.045), 'rust', sub=1)
        tube(lg, [(s * 0.046, -0.075, 0.07), (s * 0.046, -0.07, 0.012)], [0.012, 0.01], 5, 'rust', 2)
        KK.box(lg, (s * 0.046, -0.04, 0.009), (0.022, 0.075, 0.016), 'rust', 2, bevel=0.3)
        legs[side] = lg
    rig.bone('body', (0, -0.05, 0.1))
    rig.bone('head', (0, 0.09, 0.17), 'body')
    rig.bone('tail', (0, -0.1, 0.12), 'body')
    for s, side in ((-1, 'l'), (1, 'r')):
        rig.bone('arm_' + side, (s * 0.035, 0.07, 0.11), 'body')
        rig.bone('leg_' + side, (s * 0.045, -0.055, 0.095), 'body')
        rig.add('arm_' + side, arms[side])
        rig.add('leg_' + side, legs[side])
    rig.add('body', body)
    rig.add('head', head)
    rig.add('tail', tail)
    arm, obj = rig.build()

    def idle(t):
        return {'body': {'loc': (0, 0, 0.002 * math.sin(TAU * 2 * t))},
                'head': {'rot': (0.08 * math.sin(TAU * 4 * t) * pulse(t - 0.25, 4), 0, 0.35 * math.sin(TAU * t))},
                'tail': {'rot': (0.12 * math.sin(TAU * t), 0, 0.1 * math.sin(TAU * 2 * t))}}

    def walk(t):  # zwei Galoppspruenge
        s = math.sin(TAU * 2 * t)
        return {'root': {'loc': (0, 0, 0.03 * max(0.0, s))},
                'body': {'rot': (0.16 * s, 0, 0)},
                'head': {'rot': (-0.12 * s, 0, 0)},
                'arm_l': {'rot': (0.65 * s, 0, 0)}, 'arm_r': {'rot': (0.55 * s, 0, 0)},
                'leg_l': {'rot': (-0.6 * s, 0, 0)}, 'leg_r': {'rot': (-0.5 * s, 0, 0)},
                'tail': {'rot': (-0.25 * s, 0, 0)}}

    def work(t):  # aufgerichtet, nagt am Stamm; Biss bei Frame 1, 7, 13, 19
        nib = math.cos(TAU * 4 * t)
        return {'body': {'rot': (0.78, 0, 0)},
                'leg_l': {'rot': (-0.78, 0, 0)}, 'leg_r': {'rot': (-0.78, 0, 0)},
                'arm_l': {'rot': (0.58, 0, 0.1)}, 'arm_r': {'rot': (0.58, 0, -0.1)},
                'tail': {'rot': (-0.7 + 0.05 * math.sin(TAU * t), 0, 0)},
                'head': {'loc': (0, 0.006 * nib, 0), 'rot': (-0.7 + 0.1 * nib, 0, 0.12 * math.sin(TAU * 2 * t))}}

    acts = [loop_act(arm, 'idle', 48, idle), loop_act(arm, 'walk', 24, walk), loop_act(arm, 'work', 24, work)]
    KK.rest_pose(arm)
    mouth = KK.empty('mouth', (0, 0.186, 0.152), arm, 'head')
    return dict(arm=arm, mesh=obj, acts=acts, mouth=mouth, hit=('work', 1), trunk_r=0.25,
                actions={
                    'idle': dict(loop=True, info='Steht auf allen vieren, Schwanz wippt, Kopf zuckt.'),
                    'walk': dict(loop=True, speed_mps=1.2, info='Zwei Galoppspruenge auf der Stelle.'),
                    'work': dict(loop=True, hit_frames=[1, 7, 13, 19],
                                 info='Auf den Hinterbeinen, Vorderpfoten am Stamm (+Y), nagt in schnellen Bissen.'),
                },
                equipment='Warnweste mit Reflexstreifen, gelber Bauhelm (Ohren schauen seitlich heraus), Namensschilder an beiden Flanken.',
                scale_note='Leicht ueberzeichnet (Koerper+Schwanz 0,58 m, echt ca. 0,45 m).',
                description='Eichhoernchen (rotbraun, heller Bauch, buschiger Schwanz), Blick +Y.')


# ------------------------------------------------------------------ 1d) Biber (Profi)

def build_beaver():
    rig = Rig('beaver')
    body, head, tail = K.MB(), K.MB(), K.MB()
    arms, legs = {}, {}
    bc = Vector((0, 0.0, 0.22))
    ell(body, bc, (0.19, 0.32, 0.18), lambda n: C('wood', 3) if n.z < -0.45 else C('wood_dark', 4 if n.z > 0.6 else 3),
        sub=2, tilt=0.05)
    vest(body, (0, -0.17, 0.225), (0, 0.2, 0.23), [0.172, 0.198, 0.193, 0.16], sides=10, stripes=(0.3, 0.68), sw=0.09)
    name_tag(body, (-0.2, 0.08, 0.245), (-1, 0, 0), (0, 0, 1), 0.08, 0.05)
    name_tag(body, (0.2, 0.08, 0.245), (1, 0, 0), (0, 0, 1), 0.08, 0.05)
    # Profi-Abzeichen (Gold) auf dem Ruecken
    KK.box_m(body, K.frame_matrix((0, -0.03, 0.426), (0, 0, 1), x_hint=(1, 0, 0)), (0.07, 0.006, 0.07), 'gold', bevel=0.2)
    KK.box_m(body, K.frame_matrix((0, -0.03, 0.43), (0, 0, 1), x_hint=(1, 0, 0)), (0.035, 0.004, 0.035), 'orange',
             bevel=0.0)
    hc = Vector((0, 0.32, 0.28))
    ell(head, hc, (0.115, 0.125, 0.1), lambda n: C('wood', 3) if n.z < -0.5 else C('wood_dark', 3))
    ell(head, (0, 0.42, 0.252), (0.075, 0.06, 0.055), lambda n: C('wood', 4) if n.z < 0.3 else C('wood', 3))
    ell(head, (0, 0.472, 0.272), (0.026, 0.014, 0.018), 'black', sub=0)
    for s in (-1, 1):
        KK.box(head, (s * 0.013, 0.45, 0.2), (0.022, 0.014, 0.045), 'ochre', 4, bevel=0.2)  # orange Nagezaehne
        ell(head, (s * 0.068, 0.395, 0.315), (0.014, 0.012, 0.015), 'black', sub=0)
        ell(head, (s * 0.045, 0.47, 0.245), (0.003, 0.003, 0.003), 'cream', sub=0)
        # Kapselgehoerschutz am Helm
        KK.cyl(head, (s * 0.098, 0.3, 0.33), (s * 0.13, 0.3, 0.33), 0.042, 8, 'coral', base=3)
        KK.box(head, (s * 0.108, 0.3, 0.37), (0.012, 0.022, 0.06), 'asphalt', bevel=0.0)
    helmet(head, (0, 0.31, 0.368), 0.1, 0.075)
    KK.box(head, (0, 0.425, 0.4), (0.04, 0.02, 0.03), 'asphalt', bevel=0.2)
    KK.cyl(head, (0, 0.432, 0.4), (0, 0.446, 0.4), 0.014, 6, 'light', emit=True)  # Stirnlampe
    tube(tail, [(0, -0.27, 0.15), (0, -0.36, 0.105)], [0.055, 0.05], 8, 'wood_dark', 2)
    ell(tail, (0, -0.52, 0.06), (0.11, 0.18, 0.024), 'asphalt', tilt=0.2)
    for k in range(3):
        KK.box(tail, (0, -0.45 - k * 0.07, 0.083 - k * 0.014), (0.16 - k * 0.02, 0.006, 0.004), 'black', bevel=0.0)
    for s, side in ((-1, 'l'), (1, 'r')):
        a = K.MB()
        tube(a, [(s * 0.12, 0.2, 0.17), (s * 0.13, 0.235, 0.03)], [0.036, 0.03], 6, 'wood_dark', 3)
        ell(a, (s * 0.13, 0.255, 0.018), (0.035, 0.042, 0.018), 'wood_dark', sub=1)
        arms[side] = a
        lg = K.MB()
        ell(lg, (s * 0.14, -0.14, 0.15), (0.065, 0.12, 0.1), 'wood_dark', sub=1)
        tube(lg, [(s * 0.145, -0.17, 0.1), (s * 0.15, -0.16, 0.02)], [0.04, 0.034], 6, 'wood_dark', 2)
        KK.box(lg, (s * 0.15, -0.1, 0.014), (0.1, 0.2, 0.026), 'asphalt', bevel=0.3)
        legs[side] = lg
    rig.bone('body', (0, -0.14, 0.2))
    rig.bone('head', (0, 0.26, 0.28), 'body')
    rig.bone('tail', (0, -0.27, 0.15), 'body')
    for s, side in ((-1, 'l'), (1, 'r')):
        rig.bone('arm_' + side, (s * 0.12, 0.2, 0.17), 'body')
        rig.bone('leg_' + side, (s * 0.14, -0.14, 0.17), 'body')
        rig.add('arm_' + side, arms[side])
        rig.add('leg_' + side, legs[side])
    rig.add('body', body)
    rig.add('head', head)
    rig.add('tail', tail)
    arm, obj = rig.build()

    def idle(t):
        return {'body': {'loc': (0, 0, 0.004 * math.sin(TAU * 2 * t))},
                'head': {'rot': (0.05 * math.sin(TAU * 2 * t), 0, 0.3 * math.sin(TAU * t))},
                'tail': {'rot': (0.12 * pulse(t - 0.6, 12), 0, 0.05 * math.sin(TAU * t))}}

    def walk(t):  # Watscheln
        s = math.sin(TAU * t)
        return {'root': {'loc': (0, 0, 0.012 * abs(s))},
                'body': {'rot': (0, 0.07 * s, 0)},
                'arm_l': {'rot': (0.45 * s, 0, 0)}, 'arm_r': {'rot': (-0.45 * s, 0, 0)},
                'leg_l': {'rot': (-0.4 * s, 0, 0)}, 'leg_r': {'rot': (0.4 * s, 0, 0)},
                'head': {'rot': (0, -0.05 * s, 0.06 * s)},
                'tail': {'rot': (0.05, 0, 0.18 * s)}}

    def work(t):  # Aufgerichtet auf Hinterbeinen + Kelle, nagt; Biss bei Frame 1, 7, 13, 19
        nib = math.cos(TAU * 4 * t)
        return {'body': {'rot': (0.85, 0, 0)},
                'leg_l': {'rot': (-0.85, 0, 0)}, 'leg_r': {'rot': (-0.85, 0, 0)},
                'tail': {'rot': (-1.05, 0, 0)},
                'arm_l': {'rot': (0.55, 0, 0.12)}, 'arm_r': {'rot': (0.55, 0, -0.12)},
                'head': {'loc': (0, 0.012 * nib, 0),
                         'rot': (-0.72 + 0.08 * nib, 0.3 * math.sin(TAU * 2 * t), 0)}}

    acts = [loop_act(arm, 'idle', 48, idle), loop_act(arm, 'walk', 24, walk), loop_act(arm, 'work', 24, work)]
    KK.rest_pose(arm)
    mouth = KK.empty('mouth', (0, 0.458, 0.185), arm, 'head')
    return dict(arm=arm, mesh=obj, acts=acts, mouth=mouth, hit=('work', 1), trunk_r=0.35,
                actions={
                    'idle': dict(loop=True, info='Steht, schaut sich um, gelegentlicher Kellenzucker.'),
                    'walk': dict(loop=True, speed_mps=0.6, info='Watschelnder Kreuzgang auf der Stelle.'),
                    'work': dict(loop=True, hit_frames=[1, 7, 13, 19],
                                 info='Aufgerichtet auf Hinterbeinen und Kelle, nagt den Stamm (+Y) mit seitlich '
                                      'gekipptem Kopf um (Profi-Technik).'),
                },
                equipment='Profi-Ausstattung: Warnweste mit zwei Reflexstreifen, gelber Helm mit Kapselgehoerschutz '
                          'und Stirnlampe (emissiv), Namensschilder an beiden Flanken, Gold-Abzeichen auf dem Ruecken.',
                scale_note='Leicht ueberzeichnet (1,25 m inkl. Kelle, echt ca. 1,1 m).',
                description='Biber (dunkelbraun, orange Nagezaehne, schuppige Kelle), Blick +Y.')


ANIMALS = [('termite', build_termite, 2200), ('woodpecker', build_woodpecker, 2000),
           ('squirrel', build_squirrel, 2000), ('beaver', build_beaver, 3000)]


def preview_trunk(target, r, h=1.2):
    mb = K.MB()
    c = Vector((target.x, target.y + r, 0))
    KK.cyl(mb, c, c + Z * h, r, 12, 'wood', base=2)
    return KK.build(mb, '_prev_trunk')


def animal_preview(aid, h, mn, mx, work_target):
    os.makedirs(TMP, exist_ok=True)
    arm = h['arm']
    size = max(mx[i] - mn[i] for i in range(3))
    ctr = Vector([(mn[i] + mx[i]) / 2 for i in range(3)])
    w = size * 1.6
    res = (640, 480)
    shots = []

    def shot(tag, act, frame, yaw, label, elev=22, extra=None):
        if act:
            pose_at(arm, bpy.data.actions[act], frame)
        else:
            KK.rest_pose(arm)
        bpy.context.view_layer.update()
        yw = math.radians(yaw)
        el = math.radians(elev)
        up = Vector((-math.sin(yw) * math.sin(el), math.cos(yw) * math.sin(el), math.cos(el)))
        t = KK.title(label, ctr + up * (w * 0.75 * 0.4), w * 0.045, rot_z=yw)
        t.rotation_euler = (math.radians(90) - el, 0, yw)
        p = os.path.join(TMP, '_a_%s_%s.png' % (aid, tag))
        KK.render_view(ctr + Vector((0, 0.05 * size, 0)), w, res, p, elev_deg=elev, yaw_deg=yaw)
        KK.remove([t])
        shots.append(p)
    shot('rest', None, 1, 145, '%s  %d tris (Ruhe)' % (aid, h['tris']))
    shot('idle', 'idle', 13, 215, 'idle (hinten links)')
    shot('walk', 'walk', 7, 90, 'walk Frame 7')
    trunk = preview_trunk(work_target, h['trunk_r'])
    shot('work', 'work', h['hit'][1], 90, 'work Frame %d + Stamm' % h['hit'][1])
    shot('work2', 'work', h['hit'][1], 150, 'work Frame %d' % h['hit'][1], elev=15)
    KK.remove([trunk])
    shot('top', None, 1, 0, 'von oben', elev=80)
    KK.rest_pose(arm)
    out = os.path.join(PREV_DIR, aid + '.png')
    KK.grid_images(shots, out, 3, max_width=1920)
    return out


def run_animals(do_preview=True):
    KK.use_big_palette()
    out_dir = os.path.join(ROOT, 'assets', 'models', 'animals')
    os.makedirs(out_dir, exist_ok=True)
    models, summary, previews = {}, {}, []
    lineup = []
    for aid, builder, budget in ANIMALS:
        KK.clear_scene()
        h = builder()
        arm, obj, acts = h['arm'], h['mesh'], h['acts']
        KK.stash_actions(arm, acts)
        # Arbeitsziel = Lage des Mundes beim ersten Treffer
        pose_at(arm, bpy.data.actions[h['hit'][0]], h['hit'][1])
        dg = bpy.context.evaluated_depsgraph_get()
        dg.update()
        target = h['mouth'].evaluated_get(dg).matrix_world.translation.copy()
        KK.rest_pose(arm)
        wt = KK.empty('work_target', target, arm, 'root')
        empties = [h['mouth'], wt]
        h['tris'] = tris_of([obj])
        mn, mx = bounds([obj])
        path = os.path.join(out_dir, aid + '.glb')
        KK.export([arm, obj] + empties, path, animations=True)
        js = glb_json(path)
        anims = [a.get('name') for a in js.get('animations', [])]
        nodes = [n.get('name') for n in js.get('nodes', [])]
        acts_doc = {}
        for a in acts:
            f0, f1 = int(a.frame_range[0]), int(a.frame_range[1])
            d = {'frames': [f0, f1], 'seconds': round((f1 - f0) / FPS, 3)}
            d.update(h['actions'][a.name])
            acts_doc[a.name] = d
        models[aid] = {
            'file': aid + '.glb', 'tris': h['tris'], 'budget': budget, 'ok': h['tris'] <= budget,
            'size_xyz': [round(mx[i] - mn[i], 3) for i in range(3)], 'min_xyz': vec(mn), 'max_xyz': vec(mx),
            'origin': 'Boden, Mitte unter dem Tier (bzw. dem Trupp)', 'description': h['description'],
            'scale_note': h['scale_note'], 'equipment': h['equipment'],
            'armature': arm.name, 'mesh': obj.name,
            'bones': [b.name for b in arm.data.bones],
            'skinning': 'starr: jeder Vertex haengt zu 100 % an genau einem Knochen',
            'empties': {
                'mouth': {'bone': h['mouth'].parent_bone, 'pos': vec(h['mouth'].matrix_world.translation),
                          'info': 'Maul/Schnabelspitze (folgt der Animation): Spaene-Partikel'},
                'work_target': {'bone': 'root', 'pos': vec(target),
                                'info': 'Stammoberflaeche bei work (Mund beim ersten Treffer); Stammachse liegt '
                                        'um den Stammradius weiter in +Y'},
            },
            'actions': acts_doc,
            'glb': {'animations': anims, 'nodes': nodes, 'materials': [m.get('name') for m in js.get('materials', [])],
                    'images_embedded': bool(js.get('images'))},
        }
        summary[aid] = dict(tris=h['tris'], size=models[aid]['size_xyz'], anims=anims, target=vec(target))
        print('ANIMAL', aid, json.dumps(summary[aid]))
        if do_preview:
            previews.append(animal_preview(aid, h, mn, mx, target))
    header = {'generated_by': GEN, 'license': 'CC0',
              'coordinates': 'Blender-Koordinaten (Z oben, Blick +Y, rechts +X); in Godot: (x, z, -y).',
              'fps': FPS, 'root_motion': False, 'palette': 'build_palette (256x256, eingebettet)',
              'usage': 'Crew-Tiere der Produzenten P1-P4 (Aenderungslog 2026-12-01). Animationen idle/walk/work '
                       'laufen auf der Stelle; walk mit speed_mps.'}
    write_manifest('animals', models, header)
    if do_preview:
        previews.append(animal_lineup())
    return summary, previews


def animal_lineup():
    """Alle vier Tiere nebeneinander mit 1,8-m-Silhouette (Groessenvergleich)."""
    KK.clear_scene()
    objs = []
    x = -0.6
    for aid, _, _ in ANIMALS:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, 'assets', 'models', 'animals', aid + '.glb'))
        new = [o for o in bpy.data.objects if o not in before]
        for o in new:
            if o.parent is None:
                o.location.x += x
        x += 0.75 if aid != 'squirrel' else 0.9
        objs += new
    hm = KK.human(-1.5, 0.0, 0.0)
    out = os.path.join(PREV_DIR, 'animals_lineup.png')
    os.makedirs(TMP, exist_ok=True)
    p = os.path.join(TMP, '_lineup.png')
    KK.render_view(Vector((0.0, 0, 0.95)), 5.0, (1280, 640), p, elev_deg=12, yaw_deg=160)
    import shutil
    shutil.move(p, out)
    KK.remove(objs + [hm])
    return out


# ------------------------------------------------------------------ 2) Ankerkette + Schaekel

CH_D = 0.125                 # Stahlstaerke d (m)
CH_L, CH_W = 6 * CH_D, 3.6 * CH_D
CH_PITCH = 4 * CH_D          # Gliedteilung (Mitte zu Mitte)
CH_SEG_LINKS = 4


def _chain_cell(k, salt):
    h = (k * 2654435761 + salt * 40503) & 0xffff
    return C('rust', 2) if h % 100 < 14 else None


def chain_link(mb, center, vertical, segs=6, sides=6, stud=True, salt=0):
    """Stegkettenglied (Stadionform). vertical=False: Ebene XY (Breite X), True: Ebene YZ (Breite Z)."""
    rc = (CH_W - CH_D) / 2
    s = (CH_L - CH_W) / 2
    r = CH_D / 2
    cen, nrm = [], []
    for half, yc, a0 in ((0, s, 0.0), (1, -s, math.pi)):
        for k in range(segs + 1):
            a = a0 + math.pi * k / segs
            cen.append(Vector((rc * math.cos(a), yc + rc * math.sin(a), 0)))
            nrm.append(Vector((math.cos(a), math.sin(a), 0)))
    loc = K.MB()
    rings = []
    for p, u in zip(cen, nrm):
        rings.append([loc.vert(p + (u * math.cos(TAU * j / sides) + Z * math.sin(TAU * j / sides)) * r)
                      for j in range(sides)])
    n = len(rings)
    fl = KK.flat('steel', 2)
    for i in range(n):
        i2 = (i + 1) % n
        mid = (cen[i] + cen[i2]) / 2
        for j in range(sides):
            j2 = (j + 1) % sides
            loc.face([rings[i][j], rings[i][j2], rings[i2][j2], rings[i2][j]], (0, 0), False, inside=mid)
            idx = loc.f[-1][0]
            cell = _chain_cell(i * sides + j, salt) or fl(loc.normal(idx))
            loc.f[-1] = (idx, cell, False)
    if stud:
        KK.cyl(loc, (-(rc - r * 0.6), 0, 0), ((rc - r * 0.6), 0, 0), r * 0.62, 6, 'steel', base=1)
    M = Matrix.Translation(Vector(center))
    if vertical:
        M = M @ Matrix.Rotation(math.pi / 2, 4, 'Y')
    xf(loc, M)
    mb.extend(loc)


def chain_segment(far=False):
    mb = K.MB()
    for k in range(CH_SEG_LINKS):
        y = (k - (CH_SEG_LINKS - 1) / 2) * CH_PITCH
        if far:
            chain_link(mb, (0, y, 0), k % 2 == 1, segs=3, sides=4, stud=False, salt=k)
        else:
            chain_link(mb, (0, y, 0), k % 2 == 1, salt=k)
    return mb


SH_MOUNT_Z = 1.25
SH_BOW_Y = -0.52


def shackle():
    """Anbauplatte (Ursprung = Befestigungspunkt am Heck, +Y zeigt in den Bulldozer) mit Laschen, Bolzen und
    Bugelschaekel. Die Kette haengt am Empty chain_end."""
    mb = K.MB()
    KK.box(mb, (0, -0.025, 0), (0.56, 0.05, 0.34), 'steel', 2, bevel=0.15)
    for x in (-0.21, 0.21):
        for z in (-0.12, 0.12):
            KK.cyl(mb, (x, -0.05, z), (x, -0.075, z), 0.028, 6, 'steel', base=4)
    for s in (-1, 1):
        KK.box(mb, (s * 0.1, -0.15, 0), (0.045, 0.22, 0.17), 'steel', 3, bevel=0.2)
        KK.cyl(mb, (s * 0.135, -0.19, 0), (s * 0.165, -0.19, 0), 0.05, 8, 'steel', base=4)  # Mutter/Kopf
    # Warnmarkierung (gelb-schwarz) auf der Platte
    for k in range(4):
        KK.box(mb, (-0.21 + k * 0.14, -0.052, 0.155), (0.07, 0.006, 0.025), 'signal' if k % 2 == 0 else 'black',
               bevel=0.0)
    KK.cyl(mb, (-0.17, -0.19, 0), (0.17, -0.19, 0), 0.036, 8, 'steel', base=4)  # Bolzen
    rb, rt = 0.1, 0.04
    pts = [Vector((rb, -0.19, 0)), Vector((rb, -0.36, 0))]
    for k in range(1, 8):
        a = math.pi * k / 8
        pts.append(Vector((rb * math.cos(a), -0.36 - (abs(SH_BOW_Y) - 0.36) * math.sin(a), 0)))
    pts += [Vector((-rb, -0.36, 0)), Vector((-rb, -0.19, 0))]
    tube(mb, pts, [rt] * len(pts), 8, 'signal', 3, cap=True)
    for s in (-1, 1):  # Augen um den Bolzen
        KK.cyl(mb, (s * 0.075, -0.19, 0), (s * 0.125, -0.19, 0), 0.06, 8, 'signal', base=3)
    return mb


def run_chain(do_preview=True):
    KK.use_big_palette()
    out_dir = os.path.join(ROOT, 'assets', 'models', 'chain')
    os.makedirs(out_dir, exist_ok=True)
    models, summary, previews = {}, {}, []
    KK.clear_scene()
    built = {}
    specs = [
        ('anchor_chain_link', lambda: (lambda m: (chain_link(m, (0, 0, 0), False), m)[1])(K.MB()), 400,
         'Ein Stegkettenglied, flach (Ebene XY, Laenge entlang Y). Fuer MultiMesh entlang einer Kurve: Glied k im '
         'Abstand pitch_m, jedes zweite um 90 Grad um die Kettenrichtung gedreht.'),
        ('anchor_chain_link_far', lambda: (lambda m: (chain_link(m, (0, 0, 0), False, segs=3, sides=4,
                                                                  stud=False), m)[1])(K.MB()), 80,
         'Fern-Glied (ohne Steg, 4-kantig), sonst wie anchor_chain_link.'),
        ('anchor_chain_segment', lambda: chain_segment(False), 1200,
         'Vier Glieder (flach, hochkant, flach, hochkant) = 2,0 m; kachelt nahtlos entlang Y (Periode segment_m).'),
        ('anchor_chain_segment_far', lambda: chain_segment(True), 300, 'Fern-Variante des Segments.'),
        ('chain_shackle', shackle, 1200,
         'Anbauplatte mit Laschen, Bolzen und gelbem Buegelschaekel fuers Bulldozer-Heck. Ursprung = Plattenmitte '
         'auf der Heckflaeche, +Y zeigt in den Bulldozer, Schaekel nach -Y.'),
    ]
    objs = {}
    for mid, fn, budget, info in specs:
        mb = fn()
        o = KK.build(mb, mid)
        objs[mid] = o
        emp = []
        if mid == 'chain_shackle':
            emp.append(KK.empty('chain_end', (0, SH_BOW_Y - (CH_L - CH_W) / 2, 0)))
        path = os.path.join(out_dir, mid + '.glb')
        K.export_glb([o] + emp, path, animations=False)
        js = glb_json(path)
        mn, mx = bounds([o])
        t = K.tri_count(o)
        models[mid] = {'file': mid + '.glb', 'tris': t, 'budget': budget, 'ok': t <= budget,
                       'size_xyz': [round(mx[i] - mn[i], 3) for i in range(3)], 'min_xyz': vec(mn), 'max_xyz': vec(mx),
                       'info': info, 'empties': {e.name: vec(e.matrix_world.translation) for e in emp},
                       'glb': {'nodes': [n.get('name') for n in js.get('nodes', [])],
                               'materials': [m.get('name') for m in js.get('materials', [])]}}
        if mid.startswith('anchor_chain'):
            models[mid]['origin'] = 'Kettenachse, Mitte des Glieds bzw. Segments'
        if mid.startswith('anchor_chain_segment'):
            models[mid]['segment_m'] = round(CH_SEG_LINKS * CH_PITCH, 3)
        if mid == 'chain_shackle':
            models[mid]['origin'] = 'Befestigungspunkt (Plattenmitte auf der Heckflaeche)'
            models[mid]['mount'] = {
                'bulldozer': [0.0, -2.5, SH_MOUNT_Z], 'bulldozer_hero': [0.0, -2.5, SH_MOUNT_Z],
                'info': 'Lage des Ursprungs im Bulldozer-Modell (Blender-Koordinaten; Godot: (0, 1.25, 2.5)), '
                        'ueber dem Aufreisserzahn; Schaekel zeigt nach hinten (-Y).'}
            models[mid]['empties_info'] = {'chain_end': 'Mitte des ersten (hochkant haengenden) Kettenglieds; die Kette '
                                                        'laeuft von hier nach -Y'}
        summary[mid] = dict(tris=t, size=models[mid]['size_xyz'])
        print('CHAIN', mid, json.dumps(summary[mid]))
        built[mid] = (o, emp)
    header = {'generated_by': GEN, 'license': 'CC0',
              'coordinates': 'Blender-Koordinaten (Z oben, Kettenrichtung +Y); in Godot: (x, z, -y).',
              'palette': 'build_palette (256x256, eingebettet)',
              'chain': {'steel_d_m': CH_D, 'link_length_m': CH_L, 'link_width_m': CH_W, 'pitch_m': CH_PITCH,
                        'segment_m': CH_SEG_LINKS * CH_PITCH, 'links_per_segment': CH_SEG_LINKS,
                        'info': 'Schiffs-Ankerkette (Stegkette, Masse nach 6d/3,6d, leicht ueberzeichnet) fuer die '
                                'Kettenrodung P10 zwischen zwei Bulldozern.'}}
    write_manifest('chain', models, header)
    if do_preview:
        previews.append(chain_preview(objs, built))
    return summary, previews


def chain_preview(objs, built):
    os.makedirs(TMP, exist_ok=True)
    for o in bpy.data.objects:
        o.hide_render = True
    shots = []
    # 1) Segment dreimal gekachelt + Glied + Fern
    seg = objs['anchor_chain_segment']
    copies = []
    for k in (-1, 1):
        c = seg.copy()
        c.location.y = k * CH_SEG_LINKS * CH_PITCH
        bpy.context.scene.collection.objects.link(c)
        copies.append(c)
    for o in [seg] + copies:
        o.hide_render = False
    p = os.path.join(TMP, '_c_seg.png')
    t = KK.title('anchor_chain_segment x3 (%d tris je 2 m)' % K.tri_count(seg), (0, 0, 0.9), 0.25, rot_z=math.radians(145))
    KK.render_view(Vector((0, 0, 0)), 6.5, (960, 540), p, elev_deg=25, yaw_deg=120)
    KK.remove([t])
    shots.append(p)
    for o in [seg] + copies:
        o.hide_render = True
    # 2) Detail Glied nah + Fern
    lk, lf = objs['anchor_chain_link'], objs['anchor_chain_link_far']
    lf.location.x = 0.7
    for o in (lk, lf):
        o.hide_render = False
    p = os.path.join(TMP, '_c_link.png')
    KK.render_view(Vector((0.35, 0, 0)), 1.9, (960, 540), p, elev_deg=35, yaw_deg=150)
    shots.append(p)
    for o in (lk, lf):
        o.hide_render = True
    # 3) Schaekel am importierten Bulldozer-Heck mit erstem Glied
    sh, emp = built['chain_shackle']
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, 'assets', 'models', 'vehicles_hero', 'bulldozer_hero.glb'))
    dozer = [o for o in bpy.data.objects if o not in before]
    for o in dozer:
        if o.type == 'MESH' and o.name.startswith('driver'):
            o.hide_render = True
    sh.location = (0, -2.5, SH_MOUNT_Z)
    sh.hide_render = False
    bpy.context.view_layer.update()
    ce = sh.matrix_world @ Vector((0, SH_BOW_Y - (CH_L - CH_W) / 2, 0))
    mb = K.MB()
    for k in range(5):
        chain_link(mb, (0, ce.y - k * CH_PITCH, ce.z - k * 0.05), k % 2 == 0, salt=k)
    ch = KK.build(mb, '_prev_chain')
    p = os.path.join(TMP, '_c_dozer.png')
    KK.render_view(Vector((0, -3.3, 1.2)), 4.0, (960, 540), p, elev_deg=20, yaw_deg=-35)
    shots.append(p)
    p = os.path.join(TMP, '_c_dozer2.png')
    KK.render_view(Vector((0, -2.6, 1.0)), 7.5, (960, 540), p, elev_deg=30, yaw_deg=-140)
    shots.append(p)
    KK.remove(dozer + [ch])
    out = os.path.join(PREV_DIR, 'chain.png')
    KK.grid_images(shots, out, 2, max_width=1920)
    return out


# ------------------------------------------------------------------ 3a) Wasserflugzeug

S_PROP = Vector((0, 4.3, 2.45))
S_WING_Z = 3.45
S_FLOAT_X = 1.55


def seaplane_body():
    mb = K.MB()
    secs = [(4.15, 2.45, 0.32, 0.32), (3.95, 2.45, 0.64, 0.64), (3.3, 2.47, 0.68, 0.7), (2.6, 2.52, 0.7, 0.8),
            (2.0, 2.55, 0.72, 0.82), (0.0, 2.55, 0.72, 0.82), (-1.2, 2.6, 0.64, 0.74), (-3.0, 2.85, 0.42, 0.46),
            (-5.0, 3.1, 0.2, 0.25), (-5.9, 3.2, 0.09, 0.13)]
    rings = [A.sring(y, zc, rx, rz, 16, 2.2, 2.5) for y, zc, rx, rz in secs]

    def col(i, k, c, n):
        y = c.y
        a = -90 + 22.5 * (k + 0.5)
        if 2.0 < y < 2.6 and 15 < a < 165:
            return C('glass')
        if (0.15 < y < 2.0 or -1.1 < y < -0.1) and (15 < a < 58 or 122 < a < 165):
            return C('glass')
        if y > 3.3:
            return C('navy', 3 if n.z > -0.3 else 2)
        if k in (3, 12):
            return C('turq', 3)
        if k in (0, 1, 2, 13, 14, 15):
            return C('grey', 3 if k in (0, 15) else 4)
        return C('cream', 4 if n.z > 0.6 else 3)

    A.loft(mb, rings, col, smooth=True, cap0=(C('grey', 2), (0, 0.06, 0), (0, 1, 0)),
           cap1=(C('cream'), (0, -0.1, 0), (0, -1, 0)))
    for s in (-1, 1):  # Auspuffstutzen, Zylinderkoepfe des Sternmotors
        KK.cyl(mb, (s * 0.48, 3.5, 1.98), (s * 0.55, 3.0, 1.9), 0.07, 6, 'grey', base=1)
    for k in range(9):
        a = TAU * k / 9
        KK.box(mb, (0.5 * math.cos(a), 4.02, 2.45 + 0.5 * math.sin(a)), (0.14, 0.12, 0.14), 'grey', 2, bevel=0.3)

    def wcol(i, k, c, n):
        if abs(c.x) > 6.6:
            return C('coral', 4 if n.z > 0.6 else 3)
        return C('cream', 4 if n.z > 0.6 else (2 if n.z < -0.6 else 3))
    st = []
    for x in (-7.2, -6.6, -3.5, 3.5, 6.6, 7.2):
        ax = abs(x)
        chord = 2.1 if ax <= 3.5 else 2.1 - (ax - 3.5) / 3.7 * 0.35
        st.append(((x, 2.05 - (2.1 - chord) * 0.3, S_WING_Z + ax * 0.02), chord, 0.26 if ax <= 3.5 else 0.2))
    A.wing(mb, st, wcol)
    for s in (-1, 1):  # Fluegelstreben
        KK.cyl(mb, (s * 0.62, 1.2, 2.0), (s * 3.9, 1.6, S_WING_Z + 0.03), 0.055, 6, 'navy', cap=False)
        KK.cyl(mb, (s * 0.62, 0.8, 2.0), (s * 3.9, 0.45, S_WING_Z + 0.03), 0.055, 6, 'navy', cap=False)
    A.wing(mb, [((-2.4, -5.0, 3.15), 0.8, 0.1), ((0, -4.65, 3.15), 1.15, 0.12), ((2.4, -5.0, 3.15), 0.8, 0.1)],
           A.flat_fn('cream'))
    A.wing(mb, [((0, -4.3, 3.25), 1.55, 0.14), ((0, -5.25, 4.7), 0.85, 0.09)], A.flat_fn('turq'), thick_dir=(1, 0, 0))
    A.wing(mb, [((0, -4.6, 2.75), 0.9, 0.1), ((0, -5.2, 2.45), 0.6, 0.07)], A.flat_fn('turq'), thick_dir=(1, 0, 0))
    # Schwimmer
    fsecs = [(4.45, 0.8, 0.05, 0.05), (4.15, 0.62, 0.2, 0.2), (3.5, 0.47, 0.33, 0.34), (2.5, 0.4, 0.38, 0.4),
             (0.3, 0.4, 0.38, 0.4), (0.12, 0.46, 0.36, 0.36), (-2.0, 0.5, 0.3, 0.3), (-3.3, 0.58, 0.14, 0.16),
             (-3.55, 0.62, 0.05, 0.05)]

    for s in (-1, 1):
        x0 = s * S_FLOAT_X
        frings = [A.sring(y, zc, rx, rz, 12, 3.0, 1.6, xc=x0) for y, zc, rx, rz in fsecs]

        def fcol(i, k, c, n, x0=x0):
            if c.y > 3.6:
                return C('yellow')
            if n.z < -0.35:
                return C('navy', 3)
            if n.z > 0.6:
                return C('grey', 5)
            return C('grey', 4) if abs(c.z - 0.55) > 0.07 else C('yellow')
        A.loft(mb, frings, fcol, smooth=False, cap0=(C('yellow'), (0, 0.03, 0), (0, 1, 0)),
               cap1=(C('grey', 3), (0, -0.03, 0), (0, -1, 0)))
        for a, b in (((x0, 2.3, 0.78), (s * 0.55, 2.0, 1.95)), ((x0, -0.4, 0.82), (s * 0.55, -0.6, 1.95)),
                     ((x0, 2.3, 0.78), (s * 0.55, -0.6, 1.95))):
            KK.cyl(mb, a, b, 0.06, 6, 'navy', cap=False)
        KK.box(mb, (x0, -3.45, 0.5), (0.03, 0.24, 0.3), 'navy', 2, bevel=0.0)  # Wasserruder
        for y in (1.6, 0.4):  # Trittflaechen
            KK.box(mb, (x0, y, 0.82), (0.36, 0.5, 0.025), 'tire', bevel=0.0)
    for y, z in ((2.3, 0.8), (-0.4, 0.84)):  # Spreizrohre zwischen den Schwimmern
        KK.cyl(mb, (-S_FLOAT_X, y, z), (S_FLOAT_X, y, z), 0.055, 6, 'navy', cap=False)
    A.light(mb, (-7.25, 1.2, S_WING_Z + 0.2), 'red', 0.08)
    A.light(mb, (7.25, 1.2, S_WING_Z + 0.2), 'green', 0.08)
    A.light(mb, (0, -5.3, 4.72), 'red', 0.07)
    A.light(mb, (0, -5.95, 3.2), 'light', 0.07)
    return mb


def seaplane_prop():
    mb = K.MB()
    KK.cyl(mb, (0, -0.15, 0), (0, 0.38, 0), 0.3, 10, 'cream', r2=0.05, cap_name='cream')
    for k in range(3):
        a = TAU * k / 3
        d = (math.cos(a), 0, math.sin(a))
        A.blade(mb, (0, 0.05, 0), d, 1.3, 0.22, 0.06, 'navy', 3, pitch=0.35, start=0.12, tip='yellow', tip_len=0.16,
                x_hint=(0, 1, 0) if abs(d[2]) < 0.9 else (1, 0, 0))
    return mb


def hero_seaplane():
    KK.clear_scene()
    P = VH.KIT
    arm = KK.make_armature('seaplane', [('b_root', (0, 0, 0), (0, 1.0, 0), None),
                                        ('b_hull', (0, 0, 0.4), (0, 1.0, 0.4), 'b_root'),
                                        ('b_prop', tuple(S_PROP), tuple(S_PROP + Vector((0, 0.5, 0))), 'b_hull')])
    parts = []
    A.part(parts, arm, 'seaplane_body', seaplane_body(), 'b_hull')
    A.part(parts, arm, 'prop', seaplane_prop(), 'b_prop', S_PROP)
    body = bpy.data.objects['seaplane_body']
    tree = VH.body_tree([body])
    hip = Vector((-0.3, 1.75, 2.12))
    mb = K.MB()
    VH.box(mb, P, (0, 2.75, 2.72), (1.2, 0.14, 0.32), 'navy', 1)
    VH.box(mb, P, (0, 2.68, 2.9), (1.25, 0.3, 0.05), 'navy', 0)
    yc = Vector((-0.3, 2.38, 2.62))
    for x in (-0.3, 0.3):  # Steuerhoerner
        c = Vector((x, yc.y, yc.z))
        VH.cyl(mb, P, c, c + Vector((0, 0.3, 0)), 0.02, 4, 'grey', 1, cap=False)
        VH.box(mb, P, c, (0.26, 0.04, 0.05), 'navy', 2)
        for s in (-1, 1):
            VH.box(mb, P, c + Vector((s * 0.13, -0.01, 0.06)), (0.04, 0.04, 0.14), 'tire')
    VH.box(mb, P, (0.3, 1.5, 2.3), (0.42, 0.08, 0.55), 'navy', 1)  # leerer Copilotensitz
    for y in (0.4, -0.5):  # Fracht im Laderaum (Konzern-Kisten)
        VH.box(mb, P, (0.15, y, 1.98), (0.7, 0.6, 0.5), 'wood', 3, bevel=0.2)
        VH.box(mb, P, (0.15, y, 2.24), (0.72, 0.62, 0.04), 'coral', 3)
    zb = VH.top_z(tree, 0, -1.4)
    bpos = VH.beacon(mb, P, (0, -1.4, zb - 0.01), r=0.09, h=0.13, col='red')
    for s in (-1, 1):
        x0 = s * 1.7
        VH.cyl(mb, P, (x0, 1.5, VH.top_z(tree, x0, 1.5) - 0.005), (x0, 1.5, VH.top_z(tree, x0, 1.5) + 0.02), 0.07, 8,
               'grey', 2)
        for xa, xb, y in ((0.9, 3.4, 0.25), (3.5, 6.4, 0.32)):
            xm = s * (xa + xb) / 2
            VH.box(mb, P, (xm, y, VH.top_z(tree, xm, y) + 0.004), (xb - xa, 0.03, 0.012), 'navy', 2)
        # Festmacher-Klampen und Leine am Schwimmer
        VH.box(mb, P, (s * S_FLOAT_X, 3.2, 0.78), (0.08, 0.18, 0.06), 'grey', 2)
        VH.cyl(mb, P, (s * S_FLOAT_X, 3.2, 0.82), (s * S_FLOAT_X, 3.2, 0.9), 0.03, 6, 'grey', 4)
    for y, h in ((-0.8, 0.24), (-2.6, 0.32)):  # Antennen
        VH.box(mb, P, (0, y, VH.top_z(tree, 0, y) + h / 2 - 0.02), (0.025, 0.18, h), 'navy', 2)
    VH.box(mb, P, (0, -2.0, VH.top_z(tree, 0, -2.0) + 0.004), (0.1, 1.6, 0.012), 'turq', 3)
    # Tuer links (Rahmen) und Trittstufe
    VH.box(mb, P, (-0.72, -0.5, 2.25), (0.02, 1.0, 0.04), 'navy', 2)
    VH.box(mb, P, (-0.72, -0.5, 1.82), (0.02, 1.0, 0.04), 'navy', 2)
    VH.box(mb, P, (-0.82, -0.3, 1.55), (0.3, 0.4, 0.03), 'grey', 2)
    VH.cyl(mb, P, (-0.6, -0.3, 1.6), (-0.82, -0.3, 1.56), 0.025, 4, 'grey', 2, cap=False)
    VH.add_part(P, mb, 'hero_detail', arm, 'b_hull', parts)
    dm = K.MB()
    VH.driver(dm, P, hip, 0.95, [yc + Vector((-0.13, 0, 0.1)), yc + Vector((0.13, 0, 0.1))], vest='coral', hat='cream')
    VH.add_part(P, dm, 'driver', arm, 'b_hull', parts)
    emp = [KK.empty('beacon', bpos, arm, 'b_hull'), KK.empty('driver_seat', hip, arm, 'b_hull'),
           KK.empty('copilot_seat', (0.3, 1.75, 2.12), arm, 'b_hull'),
           KK.empty('exhaust', (0.55, 3.0, 1.9), arm, 'b_hull')]
    spin = [(f, {'b_prop': {'rot': (0, TAU * 4 * (f - 1) / 24, 0)}}) for f in range(1, 26)]
    bob = []
    for f in range(1, 50):
        t = (f - 1) / 48
        bob.append((f, {'b_hull': {'loc': (0, 0, 0.035 * math.sin(TAU * t)),
                                   'rot': (0.012 * math.sin(TAU * t + 1.3), 0.02 * math.sin(TAU * 2 * t + 0.4), 0)}}))
    acts = [VH.act_sel(arm, 'PropSpin', spin), VH.act_sel(arm, 'Idle', bob)]
    return dict(arm=arm, parts=parts, empties=emp, acts=acts, P=P, prev=('PropSpin', 2),
                notes={'driver': 'Pilot links mit Steuerhorn; rechts leerer Copilotensitz (Empty copilot_seat)',
                       'water': 'Kiel der Schwimmer auf z = 0; Wasserlinie bei Leergewicht ca. z = 0,35 m '
                                '(Spielcode setzt das Modell entsprechend tiefer ins Wasser)',
                       'actions': 'PropSpin keyt nur b_prop, Idle (Schaukeln auf dem Wasser) nur b_hull; beide '
                                  'lassen sich kombinieren'})


# ------------------------------------------------------------------ 3b) Lasten-Hubschrauber (Skycrane)

SC_ROTOR = Vector((0, 0.5, 6.2))
SC_TAIL = Vector((-0.42, -10.9, 6.6))
SC_WINCH = Vector((0, 0.5, 3.18))
SC_CABLE = 1.0
SC_DROP = 12.0


def skycrane_body():
    mb = K.MB()
    secs = [(9.95, 3.6, 0.25, 0.3), (9.6, 3.55, 0.78, 0.85), (9.0, 3.55, 1.08, 1.15), (8.0, 3.6, 1.18, 1.25),
            (6.8, 3.7, 1.18, 1.25), (5.9, 3.9, 1.0, 1.05), (5.0, 4.15, 0.8, 0.85), (3.5, 4.3, 0.76, 0.82),
            (-4.0, 4.4, 0.76, 0.82), (-6.0, 4.65, 0.55, 0.6), (-9.5, 5.15, 0.3, 0.36), (-11.6, 5.45, 0.18, 0.22)]
    rings = [A.sring(y, zc, rx, rz, 16, 2.2, 2.4) for y, zc, rx, rz in secs]

    def col(i, k, c, n):
        y, z = c.y, c.z
        a = -90 + 22.5 * (k + 0.5)
        if y > 8.0 and a > -20:
            return C('glass')                      # Frontkanzel
        if y > 8.6 and -70 < a < -20:
            return C('glass')                      # Kinnfenster
        if 6.8 < y < 8.0 and (10 < a < 70 or 110 < a < 170):
            return C('glass')                      # Seitenfenster
        if 5.9 < y < 6.8 and -60 < a < -15 and c.x < 0:
            return C('glass')                      # rueckwaertiges Windenfenster
        if y < 5.0 and (k in (4, 11)):
            return C('navy', 3)
        if n.z < -0.6:
            return C('grey', 2)
        return C('ochre', 4 if n.z > 0.6 else 3)

    A.loft(mb, rings, col, smooth=True, cap0=(C('ochre', 3), (0, 0.08, 0), (0, 1, 0)),
           cap1=(C('ochre'), (0, -0.1, 0), (0, -1, 0)))
    # Triebwerke, Getriebeverkleidung, Mast
    for s in (-1, 1):
        x = s * 0.62
        KK.cyl(mb, (x, 2.6, 5.25), (x, -1.4, 5.25), 0.46, 10, 'cream', base=3, cap_name='grey')
        KK.cyl(mb, (x, 2.75, 5.25), (x, 2.6, 5.25), 0.36, 10, 'tire', base=3)
        KK.cyl(mb, (x, -1.4, 5.25), (x, -1.75, 5.3), 0.32, 8, 'grey', base=1, r2=0.26)
    KK.box(mb, (0, 0.5, 5.1), (1.4, 2.6, 0.9), 'ochre', 3, bevel=0.45)
    KK.cyl(mb, (0, SC_ROTOR.y, 5.5), (0, SC_ROTOR.y, SC_ROTOR.z - 0.12), 0.22, 8, 'grey', base=2)
    # Leitwerk: Seitenflosse, einseitiges Hoehenleitwerk, Heckrotor-Getriebe
    A.wing(mb, [((0, -9.9, 5.1), 1.9, 0.24), ((0, -11.0, 7.7), 1.2, 0.16)], A.flat_fn('ochre'), thick_dir=(1, 0, 0))
    A.wing(mb, [((0.08, -10.95, 7.35), 0.95, 0.12), ((2.3, -11.2, 7.45), 0.65, 0.09)], A.flat_fn('cream'))
    KK.cyl(mb, (-0.05, SC_TAIL.y, SC_TAIL.z), (SC_TAIL.x + 0.12, SC_TAIL.y, SC_TAIL.z), 0.15, 8, 'grey', base=2)
    # Fahrwerk: lange Beine, Bugbeine vorn, breite Hauptbeine hinten
    for s in (-1, 1):
        wf = Vector((s * 1.75, 5.6, 0.45))
        KK.cyl(mb, wf + Z * 0.1, (s * 0.75, 5.6, 3.55), 0.1, 6, 'grey', base=2, cap=False)
        KK.cyl(mb, wf + Z * 0.25, (s * 0.8, 6.7, 3.05), 0.07, 6, 'grey', base=2, cap=False)
        KK.cyl(mb, wf + Vector((-s * 0.15, 0, 0)), wf + Vector((s * 0.2, 0, 0)), 0.06, 6, 'grey', base=1)
        KK.wheel(mb, wf, 0.45, 0.32, 12)
        wr = Vector((s * 3.0, -3.6, 0.5))
        KK.cyl(mb, wr + Z * 0.1, (s * 0.72, -3.6, 4.0), 0.12, 6, 'grey', base=2, cap=False)
        KK.cyl(mb, wr + Z * 0.15, (s * 0.72, -2.2, 4.0), 0.09, 6, 'grey', base=2, cap=False)
        KK.cyl(mb, wr + Z * 0.05, wr + Z * 0.5, 0.14, 8, 'navy', base=3)  # Federbein
        for dx in (-0.22, 0.22):
            KK.wheel(mb, wr + Vector((dx, 0, 0)), 0.5, 0.3, 12)
    # Winde unter dem Rumpf, Lastrahmen-Anschlaege
    KK.box(mb, SC_WINCH + Vector((0, 0, 0.18)), (0.8, 1.0, 0.36), 'grey', 2, bevel=0.3)
    KK.cyl(mb, SC_WINCH + Vector((-0.3, 0, 0.2)), SC_WINCH + Vector((0.3, 0, 0.2)), 0.16, 8, 'navy', base=3)
    for y in (2.6, -1.8):
        for s in (-1, 1):
            KK.box(mb, (s * 0.5, y, 3.52), (0.12, 0.3, 0.2), 'yellow', bevel=0.2)
    A.light(mb, (0, -11.7, 5.45), 'light', 0.08)
    A.light(mb, (-0.4, 9.2, 2.55), 'light', 0.12)
    A.light(mb, (2.3, -11.2, 7.5), 'green', 0.07)
    A.light(mb, (-0.25, -11.0, 7.75), 'red', 0.07)
    return mb


def skycrane_main_rotor():
    mb = K.MB()
    KK.cyl(mb, (0, 0, -0.18), (0, 0, 0.18), 0.5, 12, 'grey', base=3, cap_name='grey')
    KK.cyl(mb, (0, 0, 0.18), (0, 0, 0.45), 0.3, 10, 'ochre', r2=0.08)
    for k in range(6):
        a = TAU * k / 6
        d = Vector((math.cos(a), math.sin(a), 0))
        xh = Vector((-d.y, d.x, 0))
        KK.box_m(mb, K.frame_matrix((0, 0, 0), d, x_hint=xh), (0.32, 0.9, 0.18), 'grey', 2, bevel=0.4,
                 offset=(0, 0.75, 0))
        A.blade(mb, (0, 0, 0), d, 10.6, 0.62, 0.12, 'navy', 3, pitch=0.07, start=0.6, tip='yellow', tip_len=0.7,
                x_hint=xh)
    return mb


def skycrane_tail_rotor():
    mb = K.MB()
    KK.cyl(mb, (0.12, 0, 0), (-0.12, 0, 0), 0.16, 8, 'grey', base=3)
    KK.cyl(mb, (-0.12, 0, 0), (-0.26, 0, 0), 0.1, 6, 'ochre', r2=0.03)
    for k in range(4):
        a = TAU * k / 4 + 0.4
        d = (0, math.cos(a), math.sin(a))
        A.blade(mb, (-0.04, 0, 0), d, 1.95, 0.28, 0.06, 'navy', 3, pitch=0.12, start=0.12, tip='yellow', tip_len=0.25,
                x_hint=(1, 0, 0))
    return mb


def skycrane_cable():
    mb = K.MB()
    KK.cyl(mb, (0, 0, 0), (0, 0, -SC_CABLE), 0.028, 4, 'tire', base=3)
    return mb


def skycrane_hook():
    mb = K.MB()
    KK.box(mb, (0, 0, -0.22), (0.34, 0.24, 0.38), 'yellow', 3, bevel=0.3)
    KK.cyl(mb, (-0.18, 0, -0.18), (0.18, 0, -0.18), 0.09, 8, 'grey', base=2)
    KK.box(mb, (0, 0, -0.5), (0.1, 0.1, 0.2), 'grey', 2, bevel=0.2)
    pts = [(0, 0, -0.58), (0, 0, -0.72), (0, 0.07, -0.82), (0, 0.15, -0.76), (0, 0.15, -0.66)]
    tube(mb, pts, [0.045] * 5, 6, 'navy', 3)
    for k in range(2):  # Warnstreifen
        KK.box(mb, (0, 0.121, -0.12 - k * 0.16), (0.345, 0.005, 0.06), 'tire', bevel=0.0)
    return mb


def hero_skycrane():
    KK.clear_scene()
    P = VH.KIT
    hook_top = SC_WINCH - Z * SC_CABLE
    bones = [('b_root', (0, 0, 0), (0, 1.0, 0), None)]
    for bn, h in (('b_rotor_main', SC_ROTOR), ('b_rotor_tail', SC_TAIL), ('b_cable', SC_WINCH), ('b_hook', hook_top)):
        bones.append((bn, tuple(h), tuple(h + Vector((0, 0.5, 0))), 'b_root'))
    arm = KK.make_armature('skycrane', bones)
    parts = []
    A.part(parts, arm, 'skycrane_body', skycrane_body(), 'b_root')
    A.part(parts, arm, 'rotor_main', skycrane_main_rotor(), 'b_rotor_main', SC_ROTOR)
    A.part(parts, arm, 'rotor_tail', skycrane_tail_rotor(), 'b_rotor_tail', SC_TAIL)
    A.part(parts, arm, 'cable', skycrane_cable(), 'b_cable', SC_WINCH)
    A.part(parts, arm, 'hook', skycrane_hook(), 'b_hook', hook_top)
    body = bpy.data.objects['skycrane_body']
    tree = VH.body_tree([body])
    hip = Vector((0.45, 8.2, 2.88))
    mb = K.MB()
    VH.box(mb, P, (0, 9.1, 3.25), (1.6, 0.16, 0.36), 'navy', 1)
    VH.box(mb, P, (0, 9.0, 3.45), (1.7, 0.36, 0.05), 'navy', 0)
    VH.box(mb, P, (-0.45, 8.0, 2.72), (0.46, 0.5, 0.08), 'navy', 1)
    VH.box(mb, P, (-0.45, 7.77, 3.0), (0.46, 0.08, 0.55), 'navy', 1)
    VH.box(mb, P, (-0.3, 6.4, 2.75), (0.46, 0.08, 0.5), 'navy', 1)  # rueckwaertiger Windenfuehrer-Sitz
    stick = Vector((0.45, 8.6, 3.2))
    VH.cyl(mb, P, (0.45, 8.62, 2.62), stick, 0.022, 4, 'grey', 1, cap=False)
    VH.box(mb, P, stick + Z * 0.04, (0.05, 0.05, 0.1), 'tire')
    coll = Vector((0.18, 8.2, 3.05))
    VH.cyl(mb, P, (0.18, 7.95, 2.7), coll, 0.02, 4, 'grey', 1, cap=False)
    zt = VH.top_z(tree, 0, -2.6)
    bpos = VH.beacon(mb, P, (0, -2.6, zt - 0.01), r=0.12, h=0.16, col='red')
    for s in (-1, 1):  # Lufteinlassgitter, Handlaeufe
        for y in (2.3, 2.15, 2.0):
            VH.box(mb, P, (s * 0.62, y, 5.73), (0.5, 0.05, 0.03), 'grey', 4)
        VH.cyl(mb, P, (s * 0.7, -3.5, VH.top_z(tree, s * 0.7, -3.5) + 0.06),
               (s * 0.7, -5.5, VH.top_z(tree, s * 0.7, -5.5) + 0.06), 0.025, 4, 'grey', 4, cap=False)
    for y in (-4.0, -6.0, -8.0):  # Laufsteg auf dem Heckausleger
        VH.box(mb, P, (0, y, VH.top_z(tree, 0, y) + 0.005), (0.28, 0.6, 0.02), 'navy', 1)
    for y, h in ((-6.5, 0.3), (6.0, 0.25)):
        VH.box(mb, P, (0, y, VH.top_z(tree, 0, y) + h / 2 - 0.02), (0.03, 0.22, h), 'navy', 2)
    VH.box(mb, P, (0, 4.4, VH.top_z(tree, 0, 4.4) + 0.004), (0.12, 3.0, 0.012), 'navy', 3)
    VH.add_part(P, mb, 'hero_detail', arm, 'b_root', parts)
    dm = K.MB()
    VH.driver(dm, P, hip, 1.0, [coll + Z * 0.02, stick + Z * 0.03], vest='ochre', hat='cream')
    VH.add_part(P, dm, 'driver', arm, 'b_root', parts)
    emp = [KK.empty('beacon', bpos, arm, 'b_root'), KK.empty('driver_seat', hip, arm, 'b_root'),
           KK.empty('copilot_seat', (-0.45, 8.2, 2.88), arm, 'b_root'),
           KK.empty('exhaust_l', (-0.62, -1.75, 5.3), arm, 'b_root'),
           KK.empty('exhaust_r', (0.62, -1.75, 5.3), arm, 'b_root'),
           KK.empty('cargo_hook', hook_top + Vector((0, 0.12, -0.8)), arm, 'b_hook')]

    def spin(n, main, tail):
        return [(f, {'b_rotor_main': {'rot': (0, 0, TAU * main * (f - 1) / n)},
                     'b_rotor_tail': {'rot': (TAU * tail * (f - 1) / n, 0, 0)}}) for f in range(1, n + 2)]
    hook = [(f, {'b_cable': {'scale': (1, 1, 1 + SC_DROP / SC_CABLE * (f - 1) / 48)},
                 'b_hook': {'loc': (0, 0, -SC_DROP * (f - 1) / 48)}}) for f in (1, 49)]
    acts = [VH.act_sel(arm, 'RotorSpin', spin(24, 1, 6)), VH.act_sel(arm, 'Idle', spin(48, 0.5, 2)),
            VH.act_sel(arm, 'HookLower', hook)]
    return dict(arm=arm, parts=parts, empties=emp, acts=acts, P=P, prev=('HookLower', 9),
                notes={'driver': 'Pilot rechts mit Steuerknueppel (cyclic) und Pitchhebel; links Copilot (leer), '
                                 'dahinter rueckwaertiger Windenfuehrer-Sitz',
                       'hook': 'HookLower (48 Frames, linear): Haken senkt sich von 1,4 m ueber Grund um %.0f m '
                               '(Seil b_cable skaliert entlang Z, Haken b_hook verschiebt). Zwischenlaengen per '
                               'Zeit setzen; keyt nur b_cable/b_hook und laesst sich mit RotorSpin/Idle kombinieren. '
                               'Last am Empty cargo_hook anhaengen.' % SC_DROP,
                       'actions': 'RotorSpin/Idle keyen nur die Rotoren'})


VEHICLES = [('seaplane', hero_seaplane, VH.AIR_BUDGET), ('skycrane', hero_skycrane, VH.AIR_BUDGET)]
ACTION_DOC = {
    'PropSpin': 'Propeller dreht (24 Frames, Loop, nur b_prop)',
    'Idle': 'Wasserflugzeug: Schaukeln auf dem Wasser (48 Frames, nur b_hull); Skycrane: Rotoren im Leerlauf',
    'RotorSpin': 'Haupt- und Heckrotor im Flug (24 Frames, Loop, nur Rotor-Bones)',
    'HookLower': 'Lasthaken absenken (48 Frames, linear, nicht loopen)',
}


def run_vehicles(do_preview=True):
    folder = 'aircraft_hero'
    out_dir = os.path.join(ROOT, 'assets', 'models', folder)
    models, summary, previews = {}, {}, []
    os.makedirs(VH.TMP, exist_ok=True)
    for vid, builder, budget in VEHICLES:
        h = builder()
        arm, parts, emp = h['arm'], h['parts'], h['empties']
        KK.stash_actions(arm, h['acts'])
        KK.rest_pose(arm)
        glass_faces = VH.apply_glass(parts, h['P'])
        rep = KK.report(parts, budget, arm)
        hid = vid + '_hero'
        path = os.path.join(out_dir, hid + '.glb')
        KK.export([arm] + parts + emp, path)
        js = glb_json(path)
        far = VH.build_far(parts, hid + '_far')
        far_tris = K.tri_count(far)
        K.export_glb([far], os.path.join(out_dir, hid + '_far.glb'), animations=False)
        rep['far_tris'] = far_tris
        mats = {m.get('name'): m.get('alphaMode', 'OPAQUE') for m in js.get('materials', [])}
        anims = [a.get('name') for a in js.get('animations', [])]
        nodes = [n.get('name') for n in js.get('nodes', [])]
        fb = [vec(far.matrix_world @ Vector(c)) for c in far.bound_box]
        fmin = [min(c[i] for c in fb) for i in range(3)]
        fmax = [max(c[i] for c in fb) for i in range(3)]
        models[hid] = {
            'base_id': vid, 'base_model': None, 'file': hid + '.glb', 'far': hid + '_far',
            'tris': rep['tris'], 'budget': budget, 'size_xyz': rep['size_xyz'], 'min_xyz': rep['min_xyz'],
            'max_xyz': rep['max_xyz'],
            'origin': 'Bodenmitte, Front +Y in Blender = -Z in Godot',
            'empties': {e.name: vec(e.matrix_world.translation) for e in emp},
            'empty_bones': {e.name: e.parent_bone for e in emp},
            'actions': anims, 'new_actions': {a.name: ACTION_DOC.get(a.name, '') for a in h['acts']},
            'pivots': {b.name: vec(b.head_local) for b in arm.data.bones},
            'materials': mats, 'glass_faces': glass_faces, 'glass_alpha': VH.GLASS_ALPHA,
            'notes': h.get('notes', {}),
        }
        models[hid + '_far'] = {
            'base_id': vid, 'file': hid + '_far.glb', 'tris': far_tris, 'budget': VH.FAR_BUDGET,
            'size_xyz': [round(fmax[i] - fmin[i], 2) for i in range(3)], 'min_xyz': fmin, 'max_xyz': fmax,
            'empties': {}, 'actions': [], 'pivots': {hid + '_far': [0.0, 0.0, 0.0]},
        }
        checks = {'tris_ok': rep['tris'] <= budget, 'far_ok': far_tris <= VH.FAR_BUDGET,
                  'glass_blend': mats.get('glass') == 'BLEND', 'empties_in_glb': all(e.name in nodes for e in emp),
                  'actions_in_glb': all(a.name in anims for a in h['acts'])}
        summary[vid] = dict(tris=rep['tris'], far=far_tris, size=rep['size_xyz'], anims=anims, glass=glass_faces,
                            checks=checks)
        print('HERO', vid, json.dumps(summary[vid]))
        if do_preview:
            shots = VH.render_panels(vid, h, rep, far)
            far.hide_render = True
            for o in h['parts']:
                o.hide_render = False
            mn, mx = Vector(rep['min_xyz']), Vector(rep['max_xyz'])
            ctr = (mn + mx) / 2
            w = max(mx.x - mn.x, mx.y - mn.y) * 1.1
            for tag, yaw, el in (('front', 145, 22), ('side', 90, 8)):
                p = os.path.join(VH.TMP, '_h_%s_%s.png' % (vid, tag))
                KK.render_view(ctr, w, (640, 480), p, elev_deg=el, yaw_deg=yaw)
                shots.append(p)
            # Cockpit-Detail
            ds = bpy.data.objects['driver_seat'].matrix_world.translation
            p = os.path.join(VH.TMP, '_h_%s_cockpit.png' % vid)
            VH.preview_glass(True)
            KK.render_view(ds + Vector((0, 0.6, 0.5)), 4.0, (640, 480), p, elev_deg=30, yaw_deg=150)
            VH.preview_glass(False)
            shots.append(p)
            out = os.path.join(PREV_DIR, vid + '.png')
            KK.grid_images(shots, out, 3, max_width=1920)
            previews.append(out)
        KK.clear_scene()
    write_manifest(folder, models, {})
    return summary, previews


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    _prev = 'nopreview' not in _args
    os.makedirs(PREV_DIR, exist_ok=True)
    res = {}
    if 'animals' in _args:
        res['animals'] = run_animals(_prev)
    if 'chain' in _args:
        res['chain'] = run_chain(_prev)
    if 'vehicles' in _args:
        res['vehicles'] = run_vehicles(_prev)
    print('RESULT', json.dumps(res))
    print('DONE')
