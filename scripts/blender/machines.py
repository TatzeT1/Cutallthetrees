"""KAHLSCHLAG – Maschinen (CC0, eigene Arbeit): Harvester und Drohne, prozedural, mit Animationen.

Aufruf:
    blender -b --factory-startup -P scripts/blender/machines.py -- assets/models/machines docs/art
Blender ist Z-up mit Fahrtrichtung +Y; der glTF-Export macht daraus +Y-up mit Fahrtrichtung -Z.
Jedes Teil ist ein eigenes Mesh-Objekt, das an einem Bone haengt (Rigid-Binding ueber Bone-Parenting).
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

importlib.reload(K)

PAL = K.Palette('machine_palette', [
    ('orange', 'f4a259'), ('coral', 'ff6b5a'), ('chassis', '4a4e57'), ('teal', '2ec4b6'),
    ('cream', 'fff3d6'), ('metal', '9aa3ad'), ('tire', '2f3036'),
], [
    ('glass', '9fd8ef'), ('laser', 'ff2a2a'), ('light_red', 'ff4040'), ('light_green', '3dff6e'),
    ('light_white', 'fff9e0'), ('saw', 'd9dee3'), ('warn', 'ffd23f'), ('black', '17181c'),
])
Z = Vector((0, 0, 1))
FPS = 24


def flat(fam, base=3):
    """Flaechenfarbe nach Normale: oben heller, unten dunkler (wirkt gut mit Toon-Licht)."""
    def fn(n):
        if not PAL.has_family(fam):
            return PAL.cell(fam)
        return PAL.cell(fam, base + (1 if n.z > 0.6 else 0) - (1 if n.z < -0.6 else 0))
    return fn


def cyl(mb, a, b, r, sides, fam, cap=True, base=3):
    cell = PAL.cell(fam, base) if PAL.has_family(fam) else PAL.cell(fam)
    capc = PAL.cell(fam, base + 1) if PAL.has_family(fam) else PAL.cell(fam)
    K.add_tube(mb, [a, b], [r, r], sides, lambda k, i: cell, cap_cell=capc if cap else None,
               cap_start_cell=capc if cap else None)


# ------------------------------------------------------------------ Rig-Helfer

def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.armatures, bpy.data.actions, bpy.data.curves, bpy.data.cameras,
                 bpy.data.lights):
        for d in list(coll):
            coll.remove(d)


def make_armature(name, bones):
    """bones: Liste (name, head, tail, parent)."""
    data = bpy.data.armatures.new(name + '_rig')
    arm = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    arm.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = data.edit_bones
    for bn, head, tail, parent in bones:
        b = eb.new(bn)
        b.head = Vector(head)
        b.tail = Vector(tail)
        b.roll = 0.0
        if parent:
            b.parent = eb[parent]
            b.use_connect = False
    bpy.ops.object.mode_set(mode='OBJECT')
    for pb in arm.pose.bones:
        pb.rotation_mode = 'XYZ'
    return arm


def attach(obj, arm, bone):
    mw = obj.matrix_world.copy()
    obj.parent = arm
    obj.parent_type = 'BONE'
    obj.parent_bone = bone
    bpy.context.view_layer.update()
    obj.matrix_world = mw


def fcurves(act):
    try:
        return list(act.fcurves)
    except AttributeError:
        out = []
        for layer in act.layers:
            for strip in layer.strips:
                for cb in strip.channelbags:
                    out += list(cb.fcurves)
        return out


def key_pose(arm, frame, pose):
    for pb in arm.pose.bones:
        p = pose.get(pb.name, {})
        pb.rotation_euler = p.get('rot', (0, 0, 0))
        pb.location = p.get('loc', (0, 0, 0))
        pb.scale = p.get('scale', (1, 1, 1))
        pb.keyframe_insert('rotation_euler', frame=frame)
        pb.keyframe_insert('location', frame=frame)
        pb.keyframe_insert('scale', frame=frame)


def make_action(arm, name, keys, linear=False, constant_scale_bones=()):
    """keys: Liste (frame, pose-dict)."""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act
    for f, pose in keys:
        key_pose(arm, f, pose)
    for fc in fcurves(act):
        const = any(f'"{b}"' in fc.data_path for b in constant_scale_bones) and fc.data_path.endswith('scale')
        for kp in fc.keyframe_points:
            kp.interpolation = 'CONSTANT' if const else ('LINEAR' if linear else 'BEZIER')
    act.frame_range = (keys[0][0], keys[-1][0])
    try:
        act.use_frame_range = True
    except Exception:
        pass
    return act


def stash_actions(arm, actions):
    ad = arm.animation_data
    ad.action = None
    for act in actions:
        tr = ad.nla_tracks.new()
        tr.name = act.name
        st = tr.strips.new(act.name, int(act.frame_range[0]), act)
        try:
            if getattr(st, 'action_slot', None) is None and len(act.slots):
                st.action_slot = act.slots[0]
        except Exception:
            pass
        tr.mute = True


def merge(d1, d2):
    out = {k: dict(v) for k, v in d1.items()}
    for k, v in d2.items():
        out.setdefault(k, {}).update(v)
    return out


# ------------------------------------------------------------------ Harvester

WHEEL_R, WHEEL_W = 0.62, 0.5
WHEELS = {'wheel_fl': (-1.25, 3.0), 'wheel_fr': (1.25, 3.0), 'wheel_ml': (-1.25, 1.68),
          'wheel_mr': (1.25, 1.68), 'wheel_rl': (-1.25, -2.75), 'wheel_rr': (1.25, -2.75)}
P0 = Vector((0.85, 0.3, 1.78))   # Drehkranz (Yaw)
P1 = Vector((0.85, 0.3, 2.85))   # Auslegergelenk
L1, L2 = 3.6, 3.4                # Ausleger (boom), Stiel (stick)
A1_REST, A2_REST = math.radians(30), math.radians(-70)
HEAD_LEN = 0.95
TREE_TARGET = Vector((2.4, 5.5, 1.0))  # Greifpunkt am Baum: ~6 m vom Ursprung, 1 m hoch


def crane_rest_points():
    pb = P1 + Vector((0, math.cos(A1_REST), math.sin(A1_REST))) * L1
    ps = pb + Vector((0, math.cos(A2_REST), math.sin(A2_REST))) * L2
    return pb, ps


def build_wheel(name, x, y, side):
    mb = K.MB()
    c = Vector((x, y, WHEEL_R))
    ax = Vector((1, 0, 0))
    hw = WHEEL_W / 2
    prof = [(-hw, WHEEL_R * 0.78), (-hw + 0.05, WHEEL_R * 0.97), (hw - 0.05, WHEEL_R * 0.97), (hw, WHEEL_R * 0.78)]
    rings = K.add_tube(mb, [c + ax * px for px, _ in prof], [r for _, r in prof], 14,
                       lambda k, i: PAL.cell('tire', 3 if i == 1 else 2), ref_up=(0, 0, 1))
    outer = rings[-1] if side > 0 else rings[0]
    inner = rings[0] if side > 0 else rings[-1]
    co = c + ax * hw * side
    K.add_disc(mb, outer, co, c, [(0.9, PAL.cell('tire', 2)), (0.82, PAL.cell('metal', 3)),
                                 (0.5, PAL.cell('orange', 3)), (0.3, PAL.cell('orange', 4))],
               PAL.cell('metal', 4), sink=0.08, axis=ax * side)
    ci = c - ax * hw * side
    K.add_disc(mb, inner, ci, c, [(0.6, PAL.cell('chassis', 2))], PAL.cell('chassis', 1))
    # Stollen (chunky Profil, Chevron)
    for k in range(14):
        a = (k + 0.5) / 14 * 2 * math.pi
        rad = Vector((0, math.cos(a), math.sin(a)))
        for s in (-1, 1):
            off = c + ax * (s * hw * 0.45 + (0.04 if k % 2 else -0.04)) + rad * (WHEEL_R * 0.97 + 0.03)
            M = K.frame_matrix(off, Vector((0, -math.sin(a), math.cos(a))), x_hint=(1, 0, 0))
            M = M @ Matrix.Rotation(s * 0.45, 4, 'Z')
            K.add_box_mat(mb, M, (0.2, 0.09, 0.08), lambda n: PAL.cell('tire', 2))
    return mb


def build_body():
    mb = K.MB()
    bev = 0.35
    # Fahrgestell
    K.add_box(mb, (0, 0.0, 1.05), (2.0, 7.2, 0.6), flat('chassis'), bevel=bev)
    K.add_box(mb, (0, 3.62, 0.95), (2.2, 0.3, 0.45), flat('chassis', 2), bevel=bev)
    K.add_box(mb, (0, -3.68, 1.05), (2.2, 0.3, 0.5), flat('chassis', 2), bevel=bev)
    cyl(mb, (0, -0.75, 1.15), (0, -0.25, 1.15), 0.42, 8, 'chassis', base=2)
    # Achsen
    for y in (3.0, 1.68, -2.75):
        cyl(mb, (-1.05, y, WHEEL_R), (1.05, y, WHEEL_R), 0.13, 6, 'chassis', base=1)
    # Motorhaube hinten
    K.add_box(mb, (0, -2.3, 1.95), (2.3, 2.8, 1.25), flat('orange'), bevel=bev)
    K.add_box(mb, (0, -2.3, 2.64), (2.0, 2.4, 0.16), flat('coral'), bevel=0.4)
    for i in range(4):
        K.add_box(mb, (0, -3.72, 1.6 + i * 0.18), (1.6, 0.06, 0.08), flat('chassis', 1))
    K.add_box(mb, (0, -3.71, 2.02), (1.9, 0.04, 1.0), flat('chassis', 2))
    cyl(mb, (-0.75, -1.35, 2.5), (-0.75, -1.35, 3.35), 0.09, 6, 'metal')
    cyl(mb, (-0.75, -1.35, 3.35), (-0.75, -1.35, 3.42), 0.12, 6, 'black', cap=True)
    # Warnstreifen hinten
    for i in range(5):
        K.add_box(mb, (-0.8 + i * 0.4, -3.85, 1.05), (0.2, 0.04, 0.3), flat('warn' if i % 2 == 0 else 'black'))
    # Vorderwagen-Deck
    K.add_box(mb, (0, 1.8, 1.6), (2.3, 3.6, 0.36), flat('orange'), bevel=bev)
    # Kotfluegel
    for x in (-1.25, 1.25):
        K.add_box(mb, (x, 2.34, 1.52), (0.62, 2.9, 0.14), flat('coral'), bevel=0.4)
        K.add_box(mb, (x, -2.75, 1.52), (0.62, 1.55, 0.14), flat('coral'), bevel=0.4)
    # Kabine
    cx, cy = -0.35, 2.1
    K.add_box(mb, (cx, cy, 2.25), (1.5, 1.8, 0.95), flat('cream'), bevel=0.3)
    for px in (-0.7, 0.7):
        for py in (-0.85, 0.85):
            K.add_box(mb, (cx + px, cy + py, 3.05), (0.12, 0.12, 0.75), flat('cream', 2))
    K.add_box(mb, (cx, cy + 0.9, 3.05), (1.3, 0.05, 0.68), lambda n: PAL.cell('glass'))
    K.add_box(mb, (cx, cy - 0.9, 3.05), (1.3, 0.05, 0.68), lambda n: PAL.cell('glass'))
    K.add_box(mb, (cx - 0.75, cy, 3.05), (0.05, 1.6, 0.68), lambda n: PAL.cell('glass'))
    K.add_box(mb, (cx + 0.75, cy, 3.05), (0.05, 1.6, 0.68), lambda n: PAL.cell('glass'))
    K.add_box(mb, (cx, cy, 3.5), (1.75, 2.05, 0.2), flat('coral'), bevel=0.45)
    # Rundumleuchte
    cyl(mb, (cx + 0.5, cy - 0.6, 3.6), (cx + 0.5, cy - 0.6, 3.72), 0.1, 6, 'warn')
    # Trittstufen
    for i in range(2):
        K.add_box(mb, (-1.12, 1.3, 1.25 - i * 0.3), (0.12, 0.5, 0.05), flat('chassis', 2))
    # Drehkranz-Sockel
    cyl(mb, P0 - Z * 0.02, P0 + Z * 0.06, 0.62, 10, 'chassis', base=2)
    return mb


def build_headlights():
    mb = K.MB()
    for x in (-0.9, 0.2):
        K.add_box(mb, (x, 3.08, 3.52), (0.22, 0.08, 0.12), lambda n: PAL.cell('light_white'))
    for x in (-0.9, 0.9):
        K.add_box(mb, (x, -3.73, 2.45), (0.2, 0.06, 0.12), lambda n: PAL.cell('light_red'))
    return mb


def build_crane_base():
    mb = K.MB()
    cyl(mb, P0 + Z * 0.06, P0 + Z * 0.22, 0.5, 10, 'chassis', base=3)
    K.add_box(mb, (P0.x, P0.y, (P0.z + P1.z) / 2 + 0.1), (0.62, 0.7, P1.z - P0.z), flat('orange'), bevel=0.35)
    cyl(mb, P1 - Vector((0.42, 0, 0)), P1 + Vector((0.42, 0, 0)), 0.2, 8, 'chassis', base=2)
    # Hydraulikzylinder zum Ausleger (fest am Sockel, zeigt schraeg nach vorn)
    a = P0 + Vector((0, 0.35, 0.45))
    b = P1 + Vector((0, 1.3, 0.5))
    cyl(mb, a, a.lerp(b, 0.6), 0.1, 6, 'chassis', base=2)
    cyl(mb, a.lerp(b, 0.55), b, 0.06, 6, 'metal')
    return mb


def build_boom():
    mb = K.MB()
    d = Vector((0, math.cos(A1_REST), math.sin(A1_REST)))
    M = K.frame_matrix(P1, d)
    K.add_box_mat(mb, M, (0.4, L1 + 0.3, 0.5), flat('orange'), bevel=0.35, offset=(0, L1 / 2, 0))
    K.add_box_mat(mb, M, (0.42, 0.8, 0.06), flat('coral'), offset=(0, L1 * 0.55, 0.26))
    pb, _ = crane_rest_points()
    cyl(mb, pb - Vector((0.3, 0, 0)), pb + Vector((0.3, 0, 0)), 0.17, 8, 'chassis', base=2)
    # Schlauch-Optik
    cyl(mb, M @ Vector((0.22, 0.4, 0.1)), M @ Vector((0.22, L1 - 0.3, 0.1)), 0.04, 4, 'black', cap=False)
    return mb


def build_stick():
    mb = K.MB()
    pb, ps = crane_rest_points()
    d = Vector((0, math.cos(A2_REST), math.sin(A2_REST)))
    M = K.frame_matrix(pb, d)
    K.add_box_mat(mb, M, (0.32, L2 + 0.1, 0.38), flat('orange', 4), bevel=0.35, offset=(0, L2 / 2, 0))
    K.add_box_mat(mb, M, (0.34, 0.6, 0.05), flat('coral'), offset=(0, L2 * 0.35, 0.2))
    # Teleskop-Innenteil
    K.add_box_mat(mb, M, (0.24, 0.9, 0.28), flat('metal'), offset=(0, L2 - 0.2, 0))
    cyl(mb, ps - Vector((0.2, 0, 0)), ps + Vector((0.2, 0, 0)), 0.12, 6, 'chassis', base=2)
    return mb


def head_frame():
    """Kopf haengt senkrecht unter dem Stielende, Front zeigt in Kranrichtung (+Y)."""
    _, ps = crane_rest_points()
    return ps


def build_head():
    mb = K.MB()
    ps = head_frame()
    # Rotator + Haengeglied
    cyl(mb, ps - Z * 0.05, ps - Z * 0.3, 0.13, 6, 'chassis', base=2)
    hc = ps - Z * 0.75
    K.add_box(mb, hc, (0.75, 0.6, 0.9), flat('orange'), bevel=0.35)
    K.add_box(mb, hc + Vector((0, -0.31, 0.12)), (0.6, 0.04, 0.4), flat('coral'))
    # Vorschubwalzen
    for x in (-0.24, 0.24):
        cyl(mb, hc + Vector((x, 0.36, -0.3)), hc + Vector((x, 0.36, 0.3)), 0.13, 8, 'chassis', base=2)
    # Saegekasten unten
    K.add_box(mb, hc + Vector((0, 0.0, -0.52)), (0.7, 0.55, 0.16), flat('chassis', 2), bevel=0.3)
    return mb


CLAW_PIVOT = {'claw_l': -0.3, 'claw_r': 0.3}


def build_claw(name):
    mb = K.MB()
    ps = head_frame()
    side = -1 if name == 'claw_l' else 1
    piv = ps + Vector((CLAW_PIVOT[name], 0.32, -0.55))
    # geoeffnete Ruhelage: drei Segmente, Bogen nach vorn-aussen
    pts = [piv]
    ang = math.radians(25) * side  # 0 = gerade nach vorn
    for i, seg in enumerate((0.26, 0.24, 0.2)):
        d = Vector((math.sin(ang), math.cos(ang), 0))
        pts.append(pts[-1] + d * seg)
        ang -= math.radians(42) * side
    for i in range(3):
        a, b = pts[i], pts[i + 1]
        M = K.frame_matrix((a + b) / 2, b - a, x_hint=(0, 0, 1))
        K.add_box_mat(mb, M, (0.22 - i * 0.04, (b - a).length + 0.06, 0.09), flat('chassis' if i < 2 else 'metal'),
                      bevel=0.3)
    cyl(mb, piv - Z * 0.14, piv + Z * 0.14, 0.07, 6, 'metal')
    return mb, piv


def build_saw():
    mb = K.MB()
    ps = head_frame()
    piv = ps + Vector((0.2, -0.12, -1.27))
    cyl(mb, piv - Z * 0.06, piv + Z * 0.08, 0.1, 6, 'chassis', base=1)
    # Schwert in Ruhelage seitlich eingeklappt (+X)
    M = K.frame_matrix(piv, Vector((1, 0, 0)), x_hint=(0, -1, 0))
    K.add_box_mat(mb, M, (0.15, 0.95, 0.04), lambda n: PAL.cell('saw'), offset=(0, 0.5, 0), bevel=0.4)
    K.add_box_mat(mb, M, (0.17, 0.9, 0.02), lambda n: PAL.cell('black'), offset=(0, 0.52, 0))
    return mb, piv


def solve_crane(target_head_pivot):
    """2-Gelenk-IK in der Kranebene. Gibt (yaw, boom_delta, stick_delta, head_delta) zurueck."""
    t = Vector(target_head_pivot)
    d = t - P1
    yaw = math.atan2(-d.x, d.y)
    h = math.hypot(d.x, d.y)
    v = d.z
    D = math.hypot(h, v)
    D = min(D, L1 + L2 - 1e-3)
    a1 = math.atan2(v, h) + math.acos(max(-1, min(1, (L1 * L1 + D * D - L2 * L2) / (2 * L1 * D))))
    a2 = math.atan2(v - L1 * math.sin(a1), h - L1 * math.cos(a1))
    boom = a1 - A1_REST
    stick = (a2 - a1) - (A2_REST - A1_REST)
    head = -(a2 - A2_REST)
    return yaw, boom, stick, head


def crane_pose(target, claws_closed=0.0, saw=0.0, head_tilt=0.0, body=None):
    yaw, boom, stick, head = solve_crane(target)
    close = math.radians(62) * claws_closed
    pose = {
        'crane_base': {'rot': (0, yaw, 0)},
        'boom': {'rot': (boom, 0, 0)},
        'stick': {'rot': (stick, 0, 0)},
        'head': {'rot': (head + head_tilt, 0, 0)},
        'claw_l': {'rot': (0, close, 0)},
        'claw_r': {'rot': (0, -close, 0)},
        'saw': {'rot': (0, saw, 0)},
    }
    if body:
        pose['body'] = body
    return pose


def head_pivot_for(grab_point, yaw_from=P1):
    """Stielende so legen, dass die Greifer (vor und unter dem Pivot) den Greifpunkt umfassen."""
    g = Vector(grab_point)
    fwd = Vector((g.x - yaw_from.x, g.y - yaw_from.y, 0)).normalized()
    return g - fwd * 0.42 + Z * 0.55


def build_harvester():
    clear_scene()
    img = PAL.build_image()
    mat = K.make_material('machine_palette', img)
    emat = K.make_material('machine_emissive', img, emissive=True)
    pb, ps = crane_rest_points()
    bones = [('root', (0, 0, 0), (0, 0, 0.6), None), ('body', (0, 0, 0.9), (0, 0, 1.5), 'root')]
    for wn, (x, y) in WHEELS.items():
        bones.append((wn, (x, y, WHEEL_R), (x, y, WHEEL_R + 0.4), 'root'))
    bones += [
        ('crane_base', tuple(P0), tuple(P1), 'body'),
        ('boom', tuple(P1), tuple(pb), 'crane_base'),
        ('stick', tuple(pb), tuple(ps), 'boom'),
        ('head', tuple(ps), tuple(ps - Z * HEAD_LEN), 'stick'),
    ]
    claw_meshes = {}
    for cn in ('claw_l', 'claw_r'):
        m, piv = build_claw(cn)
        claw_meshes[cn] = m
        bones.append((cn, tuple(piv), tuple(piv - Z * 0.3), 'head'))
    saw_mesh, saw_piv = build_saw()
    bones.append(('saw', tuple(saw_piv), tuple(saw_piv - Z * 0.25), 'head'))
    arm = make_armature('harvester', bones)

    parts = []

    def part(name, mb, bone, materials=None):
        o = mb.build(name, materials or mat)
        attach(o, arm, bone)
        parts.append(o)
        return o

    part('harvester_body', build_body(), 'body')
    part('harvester_lights', build_headlights(), 'body', materials=emat)
    for wn, (x, y) in WHEELS.items():
        part('harvester_' + wn, build_wheel(wn, x, y, 1 if x > 0 else -1), wn)
    part('harvester_crane_base', build_crane_base(), 'crane_base')
    part('harvester_boom', build_boom(), 'boom')
    part('harvester_stick', build_stick(), 'stick')
    part('harvester_head', build_head(), 'head')
    for cn, m in claw_meshes.items():
        part('harvester_' + cn, m, cn)
    part('harvester_saw', saw_mesh, 'saw')

    # ---------------- Animationen
    acts = []
    wheels_spin = lambda a: {wn: {'rot': (a, 0, 0)} for wn in WHEELS}  # noqa: E731
    # Drive: 1 Radumdrehung pro Sekunde (~14 km/h), Loop
    acts.append(make_action(arm, 'Drive', [
        (0, merge(wheels_spin(0.0), {'body': {'loc': (0, 0.0, 0)}})),
        (6, merge(wheels_spin(-math.pi / 2), {'body': {'loc': (0, 0.02, 0), 'rot': (0, 0.006, 0)}})),
        (12, merge(wheels_spin(-math.pi), {'body': {'loc': (0, 0.0, 0)}})),
        (18, merge(wheels_spin(-1.5 * math.pi), {'body': {'loc': (0, 0.02, 0), 'rot': (0, -0.006, 0)}})),
        (24, merge(wheels_spin(-2 * math.pi), {'body': {'loc': (0, 0.0, 0)}})),
    ], linear=True))
    # Idle: Motor-Wackeln, Loop
    idle = []
    for i in range(9):
        f = i * 4
        idle.append((f, {'body': {'loc': (0, 0.012 * math.sin(i * 1.7) if 0 < i < 8 else 0, 0),
                                  'rot': (0.004 * math.sin(i * 2.3) if 0 < i < 8 else 0, 0,
                                          0.006 * math.sin(i * 1.3) if 0 < i < 8 else 0)}}))
    acts.append(make_action(arm, 'Idle', idle))
    rest = crane_pose(head_frame(), 0.0)
    rest['crane_base'] = {'rot': (0, 0, 0)}
    rest['boom'] = {'rot': (0, 0, 0)}
    rest['stick'] = {'rot': (0, 0, 0)}
    rest['head'] = {'rot': (0, 0, 0)}
    tgt = head_pivot_for(TREE_TARGET)
    raised = tgt + Z * 1.6 - (tgt - P1).normalized() * 0.3
    mid = (P1 + tgt) / 2 + Z * 2.2
    # Reach: einschwenken, ausfahren, absenken (Greifer offen)
    yaw_t = solve_crane(tgt)[0]
    swing = crane_pose(mid, 0.0)
    swing['crane_base'] = {'rot': (0, yaw_t * 0.7, 0)}
    acts.append(make_action(arm, 'Reach', [(0, rest), (20, swing), (36, crane_pose(raised, 0.0)),
                                           (48, crane_pose(tgt, 0.0))]))
    # Grab: Greifer schliessen
    acts.append(make_action(arm, 'Grab', [(0, crane_pose(tgt, 0.0)), (10, crane_pose(tgt, 1.05)),
                                          (16, crane_pose(tgt, 1.0))]))
    # Cut: Schwert schwenkt durch den Stamm und zurueck
    saw_through = math.radians(-115)
    acts.append(make_action(arm, 'Cut', [(0, crane_pose(tgt, 1.0, 0.0)), (4, crane_pose(tgt, 1.0, math.radians(-20))),
                                         (12, crane_pose(tgt, 1.0, saw_through)),
                                         (20, crane_pose(tgt, 1.0, 0.0))]))
    # Lift: anheben und Stamm kippen
    lift = tgt + Z * 2.2 - (tgt - P1).normalized() * 0.6
    acts.append(make_action(arm, 'Lift', [(0, crane_pose(tgt, 1.0)), (16, crane_pose(lift, 1.0, 0, math.radians(10))),
                                          (40, crane_pose(lift, 1.0, 0, math.radians(80)))]))
    stash_actions(arm, acts)
    for pb_ in arm.pose.bones:
        pb_.rotation_euler = (0, 0, 0)
        pb_.location = (0, 0, 0)
        pb_.scale = (1, 1, 1)
    return arm, parts, acts


# ------------------------------------------------------------------ Drohne

ROTORS = {'rotor_fl': (-0.45, 0.45), 'rotor_fr': (0.45, 0.45), 'rotor_rl': (-0.45, -0.45), 'rotor_rr': (0.45, -0.45)}
RING_R = 0.28
D_Z = 0.62       # Hoehe des Rumpfs ueber Grund (Kufen stehen auf z=0)
ROTOR_Z = 0.78


def build_drone_body():
    mb = K.MB()
    rng = random.Random(7)
    c = Vector((0, 0, D_Z))
    K.add_shape(mb, K.ico(1), c, (0.34, 0.42, 0.2), rng, flat('teal'), smooth=True)
    K.add_shape(mb, K.ico(1), c + Z * 0.12, (0.27, 0.32, 0.14), rng, flat('cream'), smooth=True)
    # Visier / Kamera-Auge vorn
    K.add_shape(mb, K.ico(0), c + Vector((0, 0.36, 0.02)), (0.16, 0.08, 0.1), rng, lambda n: PAL.cell('glass'),
                smooth=True)
    K.add_shape(mb, K.ico(0), c + Vector((0, 0.43, 0.02)), (0.055, 0.03, 0.055), rng, lambda n: PAL.cell('black'),
                smooth=False)
    # Arme, Motoren, Schutzringe
    for rn, (x, y) in ROTORS.items():
        hub = Vector((x, y, ROTOR_Z - 0.06))
        a = c + Vector((x * 0.35, y * 0.35, 0.02))
        cyl(mb, a, hub - Z * 0.02, 0.045, 4, 'cream')
        cyl(mb, hub - Z * 0.1, hub + Z * 0.04, 0.075, 6, 'teal', base=2)
        ring_pts = []
        for k in range(13):
            ang = k / 12 * 2 * math.pi
            ring_pts.append(Vector((x + RING_R * math.cos(ang), y + RING_R * math.sin(ang), ROTOR_Z - 0.02)))
        K.add_tube(mb, ring_pts, [0.03] * 13, 3, lambda k, i: PAL.cell('teal', 4 if k == 1 else 3),
                   ref_up=(0, 0, 1))
        cyl(mb, hub - Z * 0.02, Vector((x * 0.62, y * 0.62, ROTOR_Z - 0.04)), 0.02, 4, 'teal', cap=False)
    # Landekufen
    for x in (-0.22, 0.22):
        cyl(mb, (x, -0.3, 0.04), (x, 0.3, 0.04), 0.035, 6, 'chassis', base=3)
        for y in (-0.15, 0.15):
            cyl(mb, (x, y, 0.04), (x * 0.7, y * 0.8, D_Z - 0.12), 0.025, 4, 'chassis', base=3, cap=False)
    # Laser-Emitter unten
    cyl(mb, c - Z * 0.16, c - Z * 0.26, 0.07, 8, 'chassis', base=2)
    cyl(mb, c - Z * 0.26, c - Z * 0.31, 0.035, 6, 'laser', cap=True)
    return mb


def build_rotor(x, y):
    mb = K.MB()
    hub = Vector((x, y, ROTOR_Z))
    cyl(mb, hub - Z * 0.03, hub + Z * 0.04, 0.035, 6, 'cream')
    for s in (-1, 1):
        M = K.frame_matrix(hub, Vector((s, 0, 0)), x_hint=(0, 1, 0)) @ Matrix.Rotation(s * 0.18, 4, 'Y')
        K.add_box_mat(mb, M, (0.07, 0.22, 0.015), flat('cream'), offset=(0, 0.13, 0), bevel=0.5)
    return mb


def build_drone():
    clear_scene()
    img = PAL.build_image()
    mat = K.make_material('machine_palette', img)
    emat = K.make_material('machine_emissive', img, emissive=True)
    c = Vector((0, 0, D_Z))
    lights = {'light_left': ((-0.37, 0.0, D_Z + 0.02), 'light_red'),
              'light_right': ((0.37, 0.0, D_Z + 0.02), 'light_green'),
              'light_tail': ((0.0, -0.44, D_Z + 0.06), 'light_white')}
    bones = [('root', (0, 0, 0), (0, 0, 0.3), None), ('body', tuple(c), tuple(c + Z * 0.3), 'root')]
    for rn, (x, y) in ROTORS.items():
        bones.append((rn, (x, y, ROTOR_Z), (x, y, ROTOR_Z + 0.15), 'body'))
    for ln, (p, _) in lights.items():
        bones.append((ln, p, tuple(Vector(p) + Z * 0.08), 'body'))
    glow_p = c - Z * 0.33
    bones.append(('laser_glow', tuple(glow_p), tuple(glow_p - Z * 0.1), 'body'))
    arm = make_armature('drone', bones)
    parts = []

    def part(name, mb, bone, materials=None):
        o = mb.build(name, materials or mat)
        attach(o, arm, bone)
        parts.append(o)
        return o

    part('drone_body', build_drone_body(), 'body')
    for rn, (x, y) in ROTORS.items():
        part('drone_' + rn, build_rotor(x, y), rn)
    rng = random.Random(3)
    for ln, (p, col) in lights.items():
        mb = K.MB()
        K.add_shape(mb, K.ico(0), p, (0.04, 0.04, 0.04), rng, lambda n, col=col: PAL.cell(col), smooth=True)
        part('drone_' + ln, mb, ln, materials=emat)
    mb = K.MB()
    K.add_shape(mb, K.ico(1), glow_p, (0.09, 0.09, 0.12), rng, lambda n: PAL.cell('laser'), smooth=True)
    cyl(mb, glow_p, glow_p - Z * 0.5, 0.02, 4, 'laser', cap=True)
    part('drone_laser_glow', mb, 'laser_glow', materials=emat)

    def spin(f, turns_per_loop=4, loop=24, fly=False):
        a = 2 * math.pi * turns_per_loop * f / loop
        out = {}
        for i, rn in enumerate(ROTORS):
            s = 1 if i in (0, 3) else -1  # gegenlaeufig
            out[rn] = {'rot': (0, s * a, 0)}
        return out

    OFF = (0.01, 0.01, 0.01)

    def blink(f):
        return {'light_left': {'scale': (1, 1, 1) if (f % 24) < 4 else OFF},
                'light_right': {'scale': (1, 1, 1) if (f % 24) < 4 else OFF},
                'light_tail': {'scale': (1, 1, 1) if 12 <= (f % 24) < 15 else OFF},
                'laser_glow': {'scale': OFF}}

    acts = []
    keys = []
    for f in range(0, 25):
        p = merge(spin(f), blink(f))
        p['body'] = {'loc': (0, 0.035 * math.sin(f / 24 * 2 * math.pi), 0),
                     'rot': (0.02 * math.sin(f / 24 * 2 * math.pi + 1), 0, 0)}
        keys.append((f, p))
    acts.append(make_action(arm, 'Hover', keys, linear=True,
                            constant_scale_bones=('light_left', 'light_right', 'light_tail')))
    keys = []
    for f in range(0, 25):
        p = merge(spin(f), blink(f))
        p['body'] = {'loc': (0, 0.02 * math.sin(f / 24 * 2 * math.pi), 0),
                     'rot': (math.radians(-15) + 0.015 * math.sin(f / 24 * 4 * math.pi), 0,
                             0.01 * math.sin(f / 24 * 2 * math.pi))}
        keys.append((f, p))
    acts.append(make_action(arm, 'Fly', keys, linear=True,
                            constant_scale_bones=('light_left', 'light_right', 'light_tail')))
    keys = []
    for f in range(0, 25):
        p = merge(spin(f), blink(f))
        if f < 2:
            g, rec = 0.01, 0.0
        elif f < 6:
            g, rec = 0.01 + (f - 2) / 4 * 1.2, (f - 2) / 4
        elif f < 16:
            g, rec = 1.2 - (f - 6) * 0.02, max(0.0, 1 - (f - 6) / 6)
        else:
            g, rec = max(0.01, 1.0 * (1 - (f - 16) / 6)), 0.0
        p['laser_glow'] = {'scale': (g, g, g)}
        # Rueckstoss: nach hinten (-Y Welt = +Z Bone) und Nase leicht hoch
        p['body'] = {'loc': (0, 0.03 * rec, 0.07 * rec), 'rot': (math.radians(6) * rec, 0, 0)}
        keys.append((f, p))
    acts.append(make_action(arm, 'Fire', keys, linear=True,
                            constant_scale_bones=('light_left', 'light_right', 'light_tail')))
    stash_actions(arm, acts)
    for pb_ in arm.pose.bones:
        pb_.rotation_euler = (0, 0, 0)
        pb_.location = (0, 0, 0)
        pb_.scale = (1, 1, 1)
    return arm, parts, acts


# ------------------------------------------------------------------ Main

def report(arm, parts):
    tris = sum(K.tri_count(o) for o in parts)
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in parts for c in o.bound_box]
    return {'tris': tris, 'parts': len(parts),
            'size_xyz': [round(max(p[i] for p in pts) - min(p[i] for p in pts), 2) for i in range(3)],
            'min_z': round(min(p.z for p in pts), 3),
            'actions': [a.name for a in bpy.data.actions]}


def set_pose_from_action(arm, act, frame):
    ad = arm.animation_data
    for tr in ad.nla_tracks:
        tr.mute = True
    ad.action = act
    try:
        if len(act.slots):
            ad.action_slot = act.slots[0]
    except Exception:
        pass
    bpy.context.scene.frame_set(frame)


def run(out_dir, do_export=True, do_preview=True, tmp=None, prev_dir=None):
    import kahl_preview as P
    importlib.reload(P)
    os.makedirs(out_dir, exist_ok=True)
    prev_dir = prev_dir or out_dir
    os.makedirs(prev_dir, exist_ok=True)
    tmp = tmp or prev_dir
    reps = {}
    shots = []
    for name, builder, budget in (('harvester', build_harvester, 6000), ('drone', build_drone, 1500)):
        arm, parts, acts = builder()
        r = report(arm, parts)
        r['budget'] = budget
        r['ok'] = r['tris'] <= budget
        reps[name] = r
        print('REPORT', name, r)
        # harvester.glb baut seit 2026-12-05 tools/blender/fahrzeuge_c.py (Kettenbagger nach Referenzblatt);
        # der Radharvester hier bleibt nur als Basis fuer vehicles_hero.py (harvester_hero).
        if do_export and name != 'harvester':
            K.export_glb([arm] + parts, os.path.join(out_dir, name + '.glb'), animations=True)
        if do_preview:
            cam = P.setup_scene(1200, 900)
            if name == 'harvester':
                views = [('Idle', 0, 'rest'), ('Grab', 16, 'Grab'), ('Lift', 40, 'Lift')]
                w, ctr = 12.5, (0.8, 1.4, 2.2)
            else:
                views = [('Hover', 0, 'Hover'), ('Fly', 8, 'Fly'), ('Fire', 6, 'Fire')]
                w, ctr = 2.2, (0, 0, 0.5)
            for act_name, frame, label in views:
                act = bpy.data.actions[act_name]
                set_pose_from_action(arm, act, frame)
                pth = os.path.join(tmp, f'_m_{name}_{act_name}.png')
                P.render_panel(cam, ctr, w, (800, 640), pth, elev_deg=24, yaw_deg=140)
                shots.append(pth)
            arm.animation_data.action = None
    if do_preview:
        rows = []
        import numpy as np
        for i in range(0, len(shots), 3):
            ims = []
            for p in shots[i:i + 3]:
                im = bpy.data.images.load(p, check_existing=False)
                w_, h_ = im.size
                ims.append(np.array(im.pixels[:], dtype=np.float32).reshape(h_, w_, 4))
                bpy.data.images.remove(im)
            row = np.concatenate(ims, axis=1)
            rp = os.path.join(tmp, f'_m_row{i}.png')
            out = bpy.data.images.new('row', row.shape[1], row.shape[0], alpha=False)
            out.pixels[:] = row.ravel()
            out.filepath_raw = rp
            out.file_format = 'PNG'
            out.save()
            bpy.data.images.remove(out)
            rows.append(rp)
        P.stitch_vertical(rows, os.path.join(prev_dir, 'preview_machines.png'))
        for p in shots:
            try:
                os.remove(p)
            except OSError:
                pass
    return reps


if __name__ == '__main__' and '--' in sys.argv:
    _args = sys.argv[sys.argv.index('--') + 1:]
    _prev = os.path.abspath(_args[1]) if len(_args) > 1 and _args[1] not in ('noexport', 'nopreview') else None
    run(os.path.abspath(_args[0]), 'noexport' not in _args, 'nopreview' not in _args, prev_dir=_prev)
    print('DONE')
