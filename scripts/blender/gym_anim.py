"""Cut All the Trees - Gym-Animationen der Spielfigur (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Root, nur headless):
    blender -b --factory-startup -P scripts/blender/gym_anim.py -- [outdir] [artdir] [nopreview]
Standard: outdir = assets/models/character, artdir = docs/art.

Ergebnis:
- `player_gym.glb`: Armatur "player" (dasselbe Skelett wie `player.glb` aus `character_kit.py`), ein
  winziges Hilfs-Mesh (damit der Import ein Skeleton3D baut) und sechs Actions je Gym-Geraet
  (`gym_bench`, `gym_curl`, `gym_jog`, `gym_pullup`, `gym_punch`, `gym_chop`). Das Spiel haengt die
  Animationen an die Figur aus `player.glb` (Spuren nach Bone-Namen, `src/world/gym_figure.gd`).
- `manifest_gym.json`: Actions (Frames, Loop, Takt zum Geraet, Hinweise).
- `docs/art/preview_gym_anim.png`: je Action zwei Phasen mit dem Geraet aus `assets/models/gym/`
  (Haende per IK-Constraint an den Griffen wie im Spiel).

Die Posen benutzen die Konventionen aus `character_kit.py` (Grad um die Armatur-Achsen im Ruhe-Rahmen
des Bones, `@hips` = Hueftversatz in m). Takt und Phasen passen zu den Actions der Geraete
(`scripts/blender/gym_kit.py`): Hantelbank 2 s (Ablage -> Brust -> Ablage), Kurzhanteln 2 s
(links 0-1 s, rechts 1-2 s), Hackstumpf 2 s (Treffer Frame 37), Boxsack 2 s mit zwei Schlaegen
(Treffer Frame 9 links, 33 rechts; der Sack schwingt je Treffer), Laufband 16 Frames je Doppelschritt
(passend zu 0,82 m/s Bandtempo), Klimmzug 2,5 s. Haende an Griffen korrigiert das Spiel per IK;
die Ellbogen-/Knierichtung kommt aus diesen Actions.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib  # noqa: E402

import character_kit as CK  # noqa: E402
import kahl_kit as KK  # noqa: E402

importlib.reload(CK)
FPS = CK.FPS
ROOT = CK.ROOT
sym = CK.sym


def lerp(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ Hantelbank (liegend)
# Figur liegt auf dem Ruecken: "vorn" (+Y der Figur) zeigt zur Decke, Kopf Richtung Ablage.

def bench_pose(t):
    b = smooth(1 - abs(1 - 2 * t))          # 0 = Ablage (Arme gestreckt), 1 = Stange an der Brust
    breath = math.sin(2 * math.pi * t)
    p = {'spine': (3 + 4 * b, 0, 0), 'chest': (2 + 3 * b + 0.8 * breath, 0, 0), 'head': (-10 + 3 * b, 0, 0)}
    sym(p, 'upperarm', lerp((112, -10, 0), (22, -68, 0), b))
    sym(p, 'forearm', lerp((6, 0, 0), (112, 0, 0), b))
    sym(p, 'wrist', (-22, 0, 0))
    sym(p, 'thigh', (-18, -16, 0))
    sym(p, 'shin', (-98 - 4 * b, 0, 0))
    sym(p, 'foot', (26, 0, 0))
    return p


# ------------------------------------------------------------------ Kurzhanteln (stehend)

def curl_pose(t):
    p = CK.stand_pose()
    sway = 0.0
    for side, t0, sg in (('l', 0.0, -1.0), ('r', 0.5, 1.0)):
        u = (t - t0) * 2
        k = math.sin(math.pi * u) if 0.0 <= u <= 1.0 else 0.0
        bend = math.degrees(k * 2.3)
        p['upperarm_' + side] = (4 + 12 * k, -4 * sg, 0)
        p['forearm_' + side] = (8 + bend, 0, 0)
        p['wrist_' + side] = (-14 * k, 0, 0)
        sway += sg * k
    p['spine'] = (2 + 2.5 * abs(sway), 0, 0)
    p['chest'] = (1.5 * abs(sway), -2.5 * sway, 4 * sway)
    p['head'] = (-3, 0, -2 * sway)
    x, y, z = p['@hips']
    p['@hips'] = (x, y, z - 0.006 * abs(sway))
    return p


# ------------------------------------------------------------------ Laufband

def jog_pose(t):
    c = math.cos(2 * math.pi * t)
    p = CK.gait(t, amp=21, bias=6, knee=72, arm=30, elbow=78, lean=-7, twist=7, extra=0.03 * abs(c))
    p['head'] = (5, 0, p['head'][2])
    return p


# ------------------------------------------------------------------ Klimmzug

def pullup_pose(t):
    u = 0.5 - 0.5 * math.cos(2 * math.pi * t)  # 0 = haengen, 1 = Kinn ueber der Stange
    e = smooth(u)
    p = {'spine': (4 - 10 * e, 0, 0), 'chest': (3 - 6 * e, 0, 0), 'head': (16 - 10 * e, 0, 0)}
    sym(p, 'upperarm', lerp((168, -14, 0), (28, -62, 0), e))
    sym(p, 'forearm', lerp((8, 0, 0), (132, 0, 0), e))
    sym(p, 'wrist', (-8, 0, 0))
    kick = math.sin(2 * math.pi * t)
    p['thigh_l'] = (14 + 14 * e + 3 * kick, 4, 0)
    p['thigh_r'] = (10 + 14 * e + 3 * kick, -4, 0)
    p['shin_l'] = (-70 - 12 * e, 0, 0)
    p['shin_r'] = (-82 - 12 * e, 0, 0)
    sym(p, 'foot', (-32, 0, 0))
    p['@hips'] = (0, 0.02 * kick, 0.10 + 0.40 * e)
    return p


# ------------------------------------------------------------------ Boxsack

def punch_keys():
    def guard(load=0.0, side='l', bob=0.0):
        sg = 1.0 if side == 'r' else -1.0
        p = {'hips': (0, 0, -16 + 6 * load * sg), 'spine': (-6, 0, 4 * load * sg),
             'chest': (-4, 0, 3 * load * sg), 'head': (10, 0, 12)}
        sym(p, 'upperarm', (34, -14, 6))
        sym(p, 'forearm', (126, 0, 0))
        sym(p, 'wrist', (-16, 0, 0))
        CK.stance(p, 12 + 3 * bob, wide=9)
        return p

    def jab(ext=1.0):
        p = guard(0.0, 'l')
        p['hips'] = (0, 0, -20 * ext - 16 * (1 - ext))
        p['chest'] = (-6, 0, -10 * ext)
        p['upperarm_l'] = lerp((34, 14, -6), (84, -2, 0), ext)
        p['forearm_l'] = lerp((126, 0, 0), (6, 0, 0), ext)
        p['wrist_l'] = (-6, 0, 0)
        p['head'] = (10, 0, 12 + 8 * ext)
        return p

    def cross(ext=1.0):
        p = guard(0.0, 'r')
        p['hips'] = (0, 0, -16 + 30 * ext)
        p['spine'] = (-8, 0, 10 * ext)
        p['chest'] = (-6, 0, 14 * ext)
        p['upperarm_r'] = lerp((34, -14, 6), (84, 4, 0), ext)
        p['forearm_r'] = lerp((126, 0, 0), (6, 0, 0), ext)
        p['wrist_r'] = (-6, 0, 0)
        p['head'] = (10, 0, 12 - 16 * ext)
        p['thigh_r'] = (-4, -9, 0)
        p['foot_r'] = (-22, 0, 0)
        return CK.ground(p)
    return [(1, guard()), (5, guard(0.6, 'r', 1.0)), (9, jab()), (13, jab(0.35)), (19, guard(0, 'l', 0.6)),
            (25, guard()), (29, guard(0.7, 'l', 1.0)), (33, cross()), (38, cross(0.3)), (45, guard(0, 'r', 0.6)),
            (49, guard())]


# ------------------------------------------------------------------ Hackstumpf

def chop_keys():
    def low(d=0.0):
        p = {'spine': (-28 - d, 0, 0), 'chest': (-8, 0, 0), 'head': (20, 0, 0)}
        sym(p, 'upperarm', (40 - d, 0, 20))
        sym(p, 'forearm', (10, 0, 0))
        sym(p, 'wrist', (-36, 0, 0))
        return CK.stance(p, 14 + d)

    def pull():
        p = {'spine': (-16, 0, 0), 'chest': (-4, 0, 0), 'head': (14, 0, 0)}
        sym(p, 'upperarm', (58, 0, 22))
        sym(p, 'forearm', (26, 0, 0))
        sym(p, 'wrist', (-20, 0, 0))
        return CK.stance(p, 8)

    def windup(lift=174, back=2, elbow=6, toes=0.09):
        # Ueber Kopf: Arme lang, Fersen leicht hoch (die Axt des Geraets steht hier auf ~2,1 m).
        p = {'spine': (back, 0, 0), 'chest': (3, 0, 0), 'head': (-12, 0, 0)}
        sym(p, 'upperarm', (lift, 0, 8))
        sym(p, 'forearm', (elbow, 0, 0))
        sym(p, 'wrist', (24, 0, 0))
        CK.stance(p, 0)
        sym(p, 'foot', (-28 * toes / 0.05, 0, 0))
        x, y, z = p['@hips']
        p['@hips'] = (x, y, z + toes)
        return p
    f = lambda t: 1 + 48 * t  # noqa: E731
    return [(f(0.0), low()), (f(0.12), pull()), (f(0.3), windup(120, 0, 38, 0.0)), (f(0.5), windup()),
            (f(0.62), windup(178, 3, 4, 0.10)), (f(0.74), low(0)), (f(0.8), low(4)), (f(0.86), low()), (f(1.0), low())]


ACTIONS = [
    # name, keys, loop, Geraet, Hinweis, Richtwerte
    ('gym_bench', CK.sampled(bench_pose, 48, 12), True, 'gym_bench_press',
     'Bankdruecken liegend: Frame 1 Ablage, 25 Brust, 49 Ablage (= bench_press_down + bench_press_up).', {}),
    ('gym_curl', CK.sampled(curl_pose, 48, 16), True, 'gym_dumbbell_rack',
     'Bizeps-Curls im Wechsel (links 0-1 s, rechts 1-2 s), wie die Action curl des Geraets.', {}),
    ('gym_jog', CK.sampled(jog_pose, 16, 8), True, 'gym_treadmill',
     'Lockerer Dauerlauf auf der Stelle; Doppelschritt 0,667 s passend zu 0,82 m/s Bandtempo.', {'speed_mps': 0.82}),
    ('gym_pullup', CK.sampled(pullup_pose, 60, 16), True, 'gym_pullup_bar',
     'Klimmzug 2,5 s: Huefte hebt sich um 0,10-0,50 m ueber den Ursprung (Tritt), Beine angewinkelt.', {}),
    ('gym_punch', punch_keys(), True, 'gym_punching_bag',
     'Links-Rechts-Kombination aus der Deckung; Treffer bei Frame 9 (links) und 33 (rechts).',
     {'hit_frames': [9, 33]}),
    ('gym_chop', chop_keys(), True, 'gym_chop_stump',
     'Axt aus dem Holz ziehen, ausholen, zuschlagen; Treffer Frame 37 wie chop_training.', {'hit_frame': 37}),
]

# Lage der Figur im Geraet (Blender-Koordinaten des Geraets): Ort und Matrix der Ausrichtung,
# wie `src/world/gym_figure.gd` sie setzt.
ROT_PI = Matrix.Rotation(math.pi, 3, 'Z')
LYING = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))
PLACE = {
    'gym_bench': ((0.0, -1.4, 0.6), LYING),
    'gym_curl': ((0.0, 0.95, 0.0), ROT_PI),
    'gym_jog': ((0.0, -0.15, 0.205), Matrix.Identity(3)),
    'gym_pullup': ((0.0, 0.0, 0.22), Matrix.Identity(3)),
    'gym_punch': ((0.0, 0.85, 0.0), ROT_PI),
    'gym_chop': ((0.0, 1.08, 0.0), ROT_PI),
}
DEVICE_ACTION = {'gym_bench': None, 'gym_curl': 'curl', 'gym_chop': 'chop_training', 'gym_punch': 'swing',
                 'gym_jog': 'belt_run', 'gym_pullup': None}
IK_HANDS = ('gym_bench', 'gym_curl', 'gym_chop', 'gym_pullup')


def build():
    arm, outfits, em, base_acts = CK.build_all()
    ad = arm.animation_data
    for tr in list(ad.nla_tracks):
        ad.nla_tracks.remove(tr)
    for a in base_acts:
        bpy.data.actions.remove(a)
    acts = [CK.make_action(arm, n, keys) for n, keys, _, _, _, _ in ACTIONS]
    KK.stash_actions(arm, acts)
    CK.reset_pose(arm)
    # Hilfs-Mesh: ein Dreieck an der Huefte, damit der glTF-Export eine Skin (Skeleton3D) schreibt.
    me = bpy.data.meshes.new('gym_anim_skin')
    me.from_pydata([(0, 0, 0.95), (0.01, 0, 0.95), (0, 0.01, 0.95)], [], [(0, 1, 2)])
    dummy = bpy.data.objects.new('gym_anim_skin', me)
    bpy.context.scene.collection.objects.link(dummy)
    for n, _, _, _ in CK.BONES:
        vg = dummy.vertex_groups.new(name=n)
        if n == 'hips':
            vg.add([0, 1, 2], 1.0, 'REPLACE')
    dummy.parent = arm
    dummy.modifiers.new('Armature', 'ARMATURE').object = arm
    return arm, outfits, em, acts, dummy


def write_manifest(out_dir, glb_info):
    actions = {}
    for n, keys, loop, dev, info, extra in ACTIONS:
        f0, f1 = keys[0][0], keys[-1][0]
        d = {'frames': [f0, f1], 'seconds': round((f1 - f0) / FPS, 3), 'loop': loop, 'device': dev, 'info': info}
        d.update(extra)
        actions[n] = d
    man = {
        'generated_by': 'scripts/blender/gym_anim.py',
        'license': 'CC0',
        'model': 'player_gym.glb',
        'skeleton': 'wie player.glb (character_kit.py, Armatur "player", 18 Bones)',
        'fps': FPS,
        'root_motion': False,
        'usage': 'Nur Animationen: Spuren per Bone-Name an das Skeleton3D der Figur aus player.glb haengen. '
                 'Lage der Figur je Geraet und IK der Haende: src/world/gym_figure.gd.',
        'actions': actions,
        'glb': glb_info,
    }
    with open(os.path.join(out_dir, 'manifest_gym.json'), 'w', encoding='utf-8', newline='\n') as fh:
        json.dump(man, fh, indent=1, ensure_ascii=False)
        fh.write('\n')
    return man


# ------------------------------------------------------------------ Vorschau

def import_device(name):
    path = os.path.join(ROOT, 'assets', 'models', 'gym', name + '.glb')
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    return new


def device_pose(new, act_name, frame):
    for o in new:
        if o.type != 'ARMATURE' or not o.animation_data:
            continue
        if act_name is None:
            o.animation_data.action = None
            for pb in o.pose.bones:
                pb.location = (0, 0, 0)
                pb.rotation_quaternion = (1, 0, 0, 0)
            continue
        act = next((a for a in bpy.data.actions if a.name.startswith(act_name)), None)
        if act is not None:
            KK.set_pose_from_action(o, act, frame)


def bench_bar(new, t):
    """Hantelbank: Stange wie bench_press_down/_up (Ablage -> Brust -> Ablage)."""
    b = smooth(1 - abs(1 - 2 * t))
    for o in new:
        if o.type == 'ARMATURE' and 'bar' in o.pose.bones:
            if o.animation_data:
                o.animation_data.action = None
            o.pose.bones['bar'].location = (0, 0, 0)
            bpy.context.view_layer.update()
            pb = o.pose.bones['bar']
            target = Vector((0, -0.23 * b, -0.4 * b))  # im Armatur-Raum
            pb.location = pb.bone.matrix_local.to_3x3().inverted() @ target


def add_hand_ik(arm, new):
    cons = []
    for side in ('l', 'r'):
        grip = next((o for o in new if o.name.startswith('grip_' + side)), None)
        if grip is None:
            continue
        c = arm.pose.bones['forearm_' + side].constraints.new('IK')
        c.target = grip
        c.chain_count = 2
        cons.append((arm.pose.bones['forearm_' + side], c))
    return cons


def render_previews(arm, outfits, acts, art_dir):
    tmp = os.path.join(art_dir, '_gym_tmp')
    os.makedirs(tmp, exist_ok=True)
    by = {a.name: a for a in acts}
    for j, o in enumerate(outfits):
        o.hide_render = j != 0
    devices = {}
    for n, _, _, dev, _, _ in ACTIONS:
        devices[n] = import_device(dev)
    plan = [('gym_bench', 1, 25), ('gym_curl', 13, 37), ('gym_jog', 1, 9), ('gym_pullup', 1, 31),
            ('gym_punch', 9, 33), ('gym_chop', 31, 37)]
    paths = []
    for name, *frames in plan:
        loc, rot = PLACE[name]
        arm.matrix_world = Matrix.Translation(loc) @ rot.to_4x4()
        for other, objs in devices.items():
            for o in objs:
                o.hide_render = other != name
        cons = add_hand_ik(arm, devices[name]) if name in IK_HANDS else []
        for fr in frames:
            if name == 'gym_bench':
                bench_bar(devices[name], (fr - 1) / 48)
            else:
                device_pose(devices[name], DEVICE_ACTION[name], fr)
            KK.set_pose_from_action(arm, by[name], fr)
            bpy.context.view_layer.update()
            yaw = {'gym_bench': 120, 'gym_pullup': 205, 'gym_jog': 110}.get(name, 150)
            center = {'gym_bench': (0, -0.4, 0.75), 'gym_pullup': (0, 0, 1.6)}.get(name, (0, 0.5, 1.0))
            p = os.path.join(tmp, 'g%02d.png' % len(paths))
            KK.render_view(center, 3.0, (420, 470), p, elev_deg=16, yaw_deg=yaw)
            paths.append(p)
        for pb, c in cons:
            pb.constraints.remove(c)
    out = KK.grid_images(paths, os.path.join(art_dir, 'preview_gym_anim.png'), cols=4)
    try:
        os.rmdir(tmp)
    except OSError:
        pass
    return out


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    flags = {a for a in argv if a in ('nopreview',)}
    pos = [a for a in argv if a not in flags]
    out_dir = os.path.abspath(pos[0]) if len(pos) > 0 else os.path.join(ROOT, 'assets', 'models', 'character')
    art_dir = os.path.abspath(pos[1]) if len(pos) > 1 else os.path.join(ROOT, 'docs', 'art')
    bpy.context.scene.render.fps = FPS
    arm, outfits, em, acts, dummy = build()
    path = os.path.join(out_dir, 'player_gym.glb')
    KK.export([arm, dummy], path, animations=True)
    glb_info = KK.verify_glb(path)
    glb_info['bytes'] = os.path.getsize(path)
    write_manifest(out_dir, glb_info)
    print('GYM_ANIM_GLB', json.dumps(glb_info))
    if 'nopreview' not in flags:
        print('GYM_ANIM_PREVIEW', render_previews(arm, outfits, acts, art_dir))


if __name__ == '__main__':
    main()
