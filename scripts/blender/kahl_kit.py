"""KAHLSCHLAG – gemeinsames Kit fuer die Asset-Generatoren (Fahrzeuge, Flugzeuge, Raumschiffe,
Gebaeude, Werkzeuge).

- EINE gemeinsame Palettentextur `kit_palette` (64x64, siehe kahl_lowpoly.Palette)
- Rig-Helfer: Armature + Objekte an Bones gehaengt, Actions per Bone-Pose, NLA-Stash
  (so exportiert der glTF-Exporter jede Action als eigene Animation mit genau ihrem Namen)
- Export-, Report- und Vorschau-Helfer (3/4-Frontansicht, "front"-Pfeil, 1,8-m-Silhouette)

Konventionen: Blender Z-up, Front/Nase/Arbeitsende entlang +Y (wird in Godot -Z),
Masse in Metern. Alles prozedural aus Code, keine Fremd-Assets (CC0).
"""

import math
import os
import zipfile

import bpy
from mathutils import Matrix, Vector

import importlib
import kahl_lowpoly as K

importlib.reload(K)

# Zeilen 0..6: Farbfamilien in 8 Helligkeitsstufen (Spalte 3 = Basis). Zeile 7: Einzelfarben.
PAL = K.Palette('kit_palette', [
    ('ochre', 'f4a259'), ('coral', 'ff6b5a'), ('turq', '2ec4b6'), ('cream', 'fff3d6'),
    ('navy', '1f2a44'), ('grey', '9aa3ad'), ('wood', '9c6b3e'),
], [
    ('green', '4caf50'), ('tire', '2f3036'), ('glass', '9fd8ef'), ('steel', 'd9dee3'),
    ('light', 'fff9e0'), ('red', 'ff4040'), ('glow', 'ff9f1c'), ('yellow', 'ffd23f'),
])
FAMILIES = [n for n, _ in PAL.families]
FPS = 24
Z = Vector((0, 0, 1))
GRID = 8  # Zellen pro Texturkante (8 = 64x64-Kit-Palette, 16 = 256x256-Bau-Palette)


class BigPalette:
    """256x256-Palette mit 16x16 Zellen (je 16 px).
    Zeilen 0..15 = Farbfamilien: Spalten 0..7 = 8 Helligkeitsstufen (3 = Basis),
    Spalten 8..15 = frei fuer Einzelfarben (singles werden der Reihe nach verteilt)."""

    def __init__(self, name, families, singles):
        assert len(families) <= 16 and len(singles) <= 128
        self.name = name
        self.families = families
        self.fam = {n: i for i, (n, _) in enumerate(families)}
        self.singles = singles
        self.misc = {n: (i // 8, 8 + i % 8) for i, (n, _) in enumerate(singles)}

    def has_family(self, name):
        return name in self.fam

    def cell(self, name, s=3):
        if name in self.fam:
            return (self.fam[name], max(0, min(7, int(round(s)))))
        return self.misc[name]

    def build_image(self):
        size, cs = 256, 16
        img = bpy.data.images.get(self.name)
        if img is not None and tuple(img.size) != (size, size):
            bpy.data.images.remove(img)
            img = None
        if img is None:
            img = bpy.data.images.new(self.name, size, size, alpha=False)
        import numpy as np
        px = np.ones((size, size, 4), dtype=np.float32)
        px[..., :3] = 1.0
        for n, h in self.families:
            r = self.fam[n]
            for c in range(8):
                px[r * cs:(r + 1) * cs, c * cs:(c + 1) * cs, :3] = K.shade_rgb(K.hex2rgb(h), K.SHADES[c])
        for n, h in self.singles:
            r, c = self.misc[n]
            px[r * cs:(r + 1) * cs, c * cs:(c + 1) * cs, :3] = K.hex2rgb(h)
        img.pixels[:] = px.ravel()
        return img


# Bau-/Siedlungs-Palette (Fundament-, Holzhaus- und Stadt-Set): sRGB-Hex
BIG_FAMILIES = [
    ('concrete', 'a9aba7'), ('steel', '6f7a85'), ('signal', 'f2c230'), ('rust', 'c4622d'),
    ('wood_light', 'd19a5b'), ('wood', 'a0683a'), ('wood_dark', '6b4423'), ('white', 'f2efe8'),
    ('roof', 'd04a3a'), ('ochre', 'f4a259'), ('coral', 'ff6b5a'), ('turq', '2ec4b6'),
    ('cream', 'fff3d6'), ('navy', '1f2a44'), ('green', '5cb85c'), ('asphalt', '43464d'),
]
BIG_SINGLES = [
    ('glass', '9fd8ef'), ('glass_dark', '5a8fb0'), ('light', 'fff9e0'), ('red', 'ff4040'),
    ('glow', 'ff9f1c'), ('black', '17181c'), ('road_white', 'f5f5f0'), ('road_yellow', 'ffd23f'),
    ('grass', '7cc45a'), ('leaf', '4caf50'), ('water', '4fb3d9'), ('pink', 'f7a1b5'),
    ('blue', '3b7dd8'), ('purple', '8e6cc9'), ('tire', '2f3036'), ('chrome', 'd9dee3'),
    # Ergaenzt (Feierabend-Set). Neue Eintraege nur ANHAENGEN, sonst verschieben sich die Zellen.
    ('bottle_brown', '7a3f12'), ('bottle_brown_light', 'a8611f'), ('bottle_green', '3f7a3a'),
    ('beer', 'e8a317'), ('foam', 'fbf6e6'), ('copper', 'c27a3e'), ('copper_light', 'e0a06a'),
    ('stainless', 'c9ced4'), ('char', '242424'), ('char_grey', '3a3a3c'), ('ember', 'ff6a1a'),
    ('ember_hot', 'ffb02e'), ('barley', 'e3c169'), ('barley_green', '9cc45a'), ('straw', 'f0d98c'),
    ('soil', '6e4a2f'), ('soil_dark', '4a3220'), ('skin', 'e8b48f'), ('glove', 'd9a441'),
    ('glove_dark', 'a8782a'), ('paper', 'f4efe2'), ('tobacco', 'b5793f'), ('filter', 'e0a35a'),
    ('ash', '9a9894'), ('label_red', 'c8322d'), ('label_gold', 'd8b04a'), ('schnapps', 'f3ecd2'),
    ('crate_yellow', 'f5c518'), ('cork', 'c49a6c'), ('rubber', '2b2b2e'), ('ice', 'd8f1fa'),
    ('flame', 'ffd23f'),
    # Ergaenzt (Werk-Kit: Werk, Gueter, Strom, Gelaende, Gadgets, Kulisse). Nur ANHAENGEN.
    ('blech', '5f7488'), ('blech_light', '8aa0b4'), ('blech_dark', '3e4d5c'), ('orange', 'ff7a1a'),
    ('orange_dark', 'c85a0e'), ('gold', 'e3b23c'), ('gold_light', 'f7dc7a'), ('gold_dark', 'a87a1c'),
    ('coal', '1e1e22'), ('coal_light', '3a3a40'), ('container_red', 'b5382f'), ('container_blue', '2f5d8a'),
    ('container_green', '3f7d5a'), ('cardboard', 'c9a46c'), ('cardboard_dark', '9c7a48'), ('bark', '5b3a24'),
    ('bark_light', '7a5236'), ('debarked', 'e8cf9a'), ('debarked_end', 'f2dfb4'), ('chips', 'dcb67c'),
    ('pellet', 'a87a48'), ('sack', 'e9e2cf'), ('seal_red', 'b8202a'), ('doc', 'f3ead2'),
    ('tarp_blue', '3c7fc0'), ('tarp_green', '4f8a4a'), ('plastic_green', '6cc04a'), ('plastic_dark', '3d8a35'),
    ('pot_black', '26272b'), ('fence_grey', 'c3c8cc'), ('lacquer', '8a3b1c'), ('lacquer_shine', 'd07a42'),
    ('steam', 'e8eef2'), ('soot', '2b2725'), ('brick', 'a94a32'), ('brick_dark', '7f3424'),
    ('tower', 'c9c5bb'), ('tower_dark', 'a39f95'), ('insulator', 'e9e9e4'), ('solar', '233a66'),
    ('sunset_orange', 'ff8c42'), ('sunset_pink', 'ff5e78'), ('sunset_purple', '6c4a9e'), ('sunset_yellow', 'ffd166'),
    ('cake', 'f6e3c6'), ('cake_choc', '5a3420'), ('candle', 'ff4f6d'), ('chalk', '2e3b33'),
    ('chalk_white', 'eef0ea'), ('screen', '1c2a33'), ('lcd', '7fe07a'), ('coffee', '4a2c1c'),
    ('ribbon', 'd62828'), ('chain', '8f969c'), ('belt_rubber', '2a2b2e'), ('roller', 'b9c0c7'),
    ('stripe_white', 'f4f4f0'), ('stripe_red', 'd8352a'), ('gas_blue', '7fb3d5'), ('oil', '24211e'),
    # Werks-Gruen der Referenzblaetter 2026-12-04 (Annahme, Saegewerk, Lager, Verkauf, Rueckezug); angehaengt,
    # damit die Zellen aller frueheren Farben gleich bleiben
    ('werk_green', '2f6e40'), ('werk_green_dark', '22512f'), ('werk_green_light', '3f8a52'),
    ('werk_orange', 'f07a1e'), ('werk_navy', '27324d'), ('werk_navy_light', '3a4a6e'),
    # Baumaschinen-Gelb und Kabinenfarben der Referenzblaetter Bagger/Planierraupe/Holz-Lkw (2026-12-05); angehaengt
    ('exc_yellow', 'f2a42a'), ('exc_yellow_dark', 'c7841c'), ('cab_cream', 'efe6d0'), ('glass_blue', '2f5f9c'),
    ('claw_brown', '8a5533'), ('seat_brown', '7a4528'), ('worn_grey', '6f7a8a'), ('lamp_amber', 'ffb43a'),
    # Teleporter-Leuchtfarben (Basis-Assets A1, 2026-12-05); angehaengt
    ('cyan_glow', '4fe3e8'), ('cyan_dim', '1e8a96'),
    # Kasino-Dealer "Risk Officer" (Referenzblatt 2026-12-06: Weste Teal, Messing); angehaengt
    ('teal', '1b6f6b'), ('brass', 'b5943b'),
]

_MATS = {}


def use_big_palette():
    """Schaltet das Kit auf die 256x256-Bau-Palette um (vor dem ersten build()-Aufruf aufrufen)."""
    global PAL, GRID, FAMILIES
    PAL = BigPalette('build_palette', BIG_FAMILIES, BIG_SINGLES)
    GRID = 16
    FAMILIES = [n for n, _ in BIG_FAMILIES]
    _MATS.clear()


def mats():
    """[normales Material, emissives Material, billboard_face] – alle nutzen dieselbe Palettentextur.
    Flaechen mit Slot 2 bekommen das Material "billboard_face" (fuer spaetere Texte im Spiel)."""
    if not _MATS or _MATS['m'].name not in bpy.data.materials:
        img = PAL.build_image()
        img.pack()
        _MATS['m'] = K.make_material('kit_mat', img)
        _MATS['e'] = K.make_material('kit_mat_emit', img, emissive=True)
        _MATS['b'] = K.make_material('billboard_face', img)
    return [_MATS['m'], _MATS['e'], _MATS['b']]


def C(name, s=3, emit=False):
    """Palettenzelle. emit=True -> Flaeche bekommt das emissive Material (Slot 1)."""
    cell = PAL.cell(name, s) if PAL.has_family(name) else PAL.cell(name)
    if emit is True or emit == 1:
        return (cell[0], cell[1], 1)
    if emit == 2 or emit == 'billboard':
        return (cell[0], cell[1], 2)
    return cell


def flat(name, base=3, emit=False):
    """cell_fn(normal): Oberseiten eine Stufe heller, Unterseiten eine dunkler."""
    def fn(n):
        if not PAL.has_family(name):
            return C(name, emit=emit)
        return C(name, base + (1 if n.z > 0.6 else 0) - (1 if n.z < -0.6 else 0), emit)
    return fn


def box(mb, center, size, name, base=3, bevel=0.25, rot=0.0, emit=False):
    K.add_box(mb, center, size, flat(name, base, emit), rot=rot, bevel=bevel)


def box_m(mb, M, size, name, base=3, bevel=0.25, offset=(0, 0, 0), emit=False):
    K.add_box_mat(mb, M, size, flat(name, base, emit), bevel, offset)


def cyl(mb, a, b, r, sides, name, cap=True, base=3, cap_name=None, emit=False, r2=None):
    """Zylinder/Kegelstumpf von a nach b."""
    cell = C(name, base, emit)
    capc = C(cap_name or name, base + 1 if PAL.has_family(cap_name or name) else 3, emit)
    K.add_tube(mb, [a, b], [r, r if r2 is None else r2], sides, lambda k, i: cell,
               cap_cell=capc if cap else None, cap_start_cell=capc if cap else None)


def wheel(mb, center, radius, width, sides=12, tire='tire', hub='grey', axis='X'):
    """Rad mit Reifen, Felge und Profilkante. Achse X (Standard) oder Y."""
    c = Vector(center)
    ax = Vector((1, 0, 0)) if axis == 'X' else Vector((0, 1, 0))
    h = ax * width / 2
    # Reifen mit leicht gerundeter Lauffläche (3 Ringe)
    pts = [c - h, c - h * 0.6, c + h * 0.6, c + h]
    K.add_tube(mb, pts, [radius * 0.9, radius, radius, radius * 0.9], sides, lambda k, i: C(tire),
               ref_up=(0, 0, 1) if axis == 'X' else (1, 0, 0))
    # Felgenscheiben (eingelassen)
    for s in (-1, 1):
        o = c + h * s * 1.0
        n0 = len(mb.f)
        ring = K.add_tube(mb, [o, o - h * s * 0.25], [radius * 0.9, radius * 0.55], sides,
                          lambda k, i: C(tire, 0), ref_up=(0, 0, 1) if axis == 'X' else (1, 0, 0))
        # Felgen-Mulde: add_tube orientiert vom Achsmittelpunkt weg, die sichtbare Seite der Mulde zeigt
        # aber zur Achse/nach aussen -> umdrehen (sonst fehlt die Radflanke mit Rueckseiten-Culling).
        for j in range(n0, len(mb.f)):
            idx, cell, sm = mb.f[j]
            mb.f[j] = (list(reversed(idx)), cell, sm)
        K.add_disc(mb, ring[-1], o - h * s * 0.25, c, [(0.55, C(hub, 3))], C(hub, 5))


def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.armatures, bpy.data.actions, bpy.data.curves, bpy.data.cameras,
                 bpy.data.lights):
        for d in list(coll):
            coll.remove(d)


def build(mb, name, collection=None):
    """Baut das Mesh aus einem kahl_lowpoly.MB. UVs = Mitte der Palettenzelle (passend zu GRID).
    Zelle (row, col, slot): slot 0 = kit_mat, 1 = kit_mat_emit, 2 = billboard_face.
    Nur tatsaechlich benutzte Materialien landen am Mesh."""
    old = bpy.data.objects.get(name)
    if old is not None:
        bpy.data.objects.remove(old, do_unlink=True)
    oldm = bpy.data.meshes.get(name)
    if oldm is not None:
        bpy.data.meshes.remove(oldm)
    all_mats = mats()
    used = sorted({(c[2] if len(c) == 3 else 0) for _, c, _ in mb.f})
    slot_of = {s: i for i, s in enumerate(used)}
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(p) for p in mb.v], [], [f[0] for f in mb.f])
    uv = mesh.uv_layers.new(name='UVMap')
    for s in used:
        mesh.materials.append(all_mats[s])
    for poly in mesh.polygons:
        idx, cell, sm = mb.f[poly.index]
        slot = cell[2] if len(cell) == 3 else 0
        u, v = (cell[1] + 0.5) / GRID, (cell[0] + 0.5) / GRID
        for li in poly.loop_indices:
            uv.data[li].uv = (u, v)
        poly.use_smooth = sm
        poly.material_index = slot_of[slot]
    mesh.validate(clean_customdata=False)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    (collection or bpy.context.scene.collection).objects.link(obj)
    return obj


# ------------------------------------------------------------------ Rig

def make_armature(name, bones):
    """bones: Liste (name, head, tail, parent). Bone-Kopf = Drehpunkt."""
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
    """pose: {bone: {'rot': (x,y,z) rad, 'loc': (x,y,z) in Bone-Raum, 'scale': (x,y,z)}}.
    Achtung: loc/rot sind im lokalen Bone-Raum (Bone-Y = Richtung head->tail)."""
    for pb in arm.pose.bones:
        p = pose.get(pb.name, {})
        pb.rotation_euler = p.get('rot', (0, 0, 0))
        pb.location = p.get('loc', (0, 0, 0))
        pb.scale = p.get('scale', (1, 1, 1))
        pb.keyframe_insert('rotation_euler', frame=frame)
        pb.keyframe_insert('location', frame=frame)
        pb.keyframe_insert('scale', frame=frame)


def make_action(arm, name, keys, linear=False, constant_bones=()):
    """keys: Liste (frame, pose-dict). linear=True fuer nahtlose Loops (Raeder/Rotoren)."""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act
    for f, pose in keys:
        key_pose(arm, f, pose)
    for fc in fcurves(act):
        const = any(f'"{b}"' in fc.data_path for b in constant_bones)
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
    for pb in arm.pose.bones:
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)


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


def rest_pose(arm):
    if arm.animation_data:
        arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)
    bpy.context.view_layer.update()


def spin_keys(bone_axes, frames=24, turns=1.0, steps=4):
    """Lineare Dreh-Loop-Keys. bone_axes: {bone: (axis_index, sign*speed_factor)}.
    Ergibt nahtlose Loops (Startpose == Endpose modulo 2pi)."""
    keys = []
    for i in range(steps + 1):
        f = 1 + frames * i / steps
        pose = {}
        for b, (ax, fac) in bone_axes.items():
            r = [0.0, 0.0, 0.0]
            r[ax] = 2 * math.pi * turns * fac * i / steps
            pose[b] = {'rot': tuple(r)}
        keys.append((f, pose))
    return keys


def merge(d1, d2):
    out = {k: dict(v) for k, v in d1.items()}
    for k, v in d2.items():
        out.setdefault(k, {}).update(v)
    return out


# ------------------------------------------------------------------ Report / Export

def report(parts, budget, arm=None):
    bpy.context.view_layer.update()
    tris = sum(K.tri_count(o) for o in parts if o.type == 'MESH')
    pts = [o.matrix_world @ Vector(c) for o in parts if o.type == 'MESH' for c in o.bound_box]
    return {'tris': tris, 'budget': budget, 'ok': tris <= budget, 'parts': [o.name for o in parts],
            'size_xyz': [round(max(p[i] for p in pts) - min(p[i] for p in pts), 2) for i in range(3)],
            'min_xyz': [round(min(p[i] for p in pts), 2) for i in range(3)],
            'max_xyz': [round(max(p[i] for p in pts), 2) for i in range(3)],
            'actions': [t.name for t in arm.animation_data.nla_tracks] if arm and arm.animation_data else []}


def export(objs, path, animations=True):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    K.export_glb(objs, path, animations=animations)


def verify_glb(path):
    """Liest das GLB zurueck: Animationsnamen, Node-Namen, Textur eingebettet?"""
    import json
    import struct
    with open(path, 'rb') as fh:
        data = fh.read()
    ln = struct.unpack_from('<I', data, 12)[0]
    js = json.loads(data[20:20 + ln])
    return {'animations': [a.get('name') for a in js.get('animations', [])],
            'nodes': [n.get('name') for n in js.get('nodes', [])],
            'images_embedded': all('bufferView' in im for im in js.get('images', [])) and bool(js.get('images')),
            'materials': [m.get('name') for m in js.get('materials', [])]}


def zip_dir(files, zip_path):
    os.makedirs(os.path.dirname(zip_path), exist_ok=True)
    with zipfile.ZipFile(zip_path, 'w', zipfile.ZIP_DEFLATED) as z:
        for f in files:
            z.write(f, os.path.basename(f))
    return zip_path


# ------------------------------------------------------------------ Vorschau

def _plain_mat(name, rgb):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.diffuse_color = (*rgb, 1)
        try:
            m.use_nodes = True
            b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
            b.inputs['Base Color'].default_value = (*rgb, 1)
        except Exception:
            pass
    return m


def preview_helpers(length, x=0.0, ground_z=0.0, front_y=None, label_size=None, human_x=None):
    """Erzeugt einen Pfeil am Boden, der nach +Y zeigt, mit Text "front", optional eine 1,8-m-
    Silhouette bei human_x. Gibt die erzeugten Objekte zurueck (zum Loeschen nach dem Rendern)."""
    out = []
    L = max(1.0, length * 0.35)
    fy = front_y if front_y is not None else length * 0.5 + 0.3
    w = L * 0.18
    mb = K.MB()
    pts = [(x - w * 0.4, fy, 0), (x + w * 0.4, fy, 0), (x + w * 0.4, fy + L * 0.65, 0), (x + w, fy + L * 0.65, 0),
           (x, fy + L, 0), (x - w, fy + L * 0.65, 0), (x - w * 0.4, fy + L * 0.65, 0)]
    idx = [mb.vert((p[0], p[1], ground_z + 0.02)) for p in pts]
    mb.f.append((idx, (0, 0), False))
    me = bpy.data.meshes.new('prev_arrow')
    me.from_pydata([tuple(v) for v in mb.v], [], [f[0] for f in mb.f])
    ob = bpy.data.objects.new('prev_arrow', me)
    me.materials.append(_plain_mat('prev_arrow_mat', (0.9, 0.15, 0.1)))
    bpy.context.scene.collection.objects.link(ob)
    out.append(ob)
    cu = bpy.data.curves.new('prev_front', 'FONT')
    cu.body = 'front'
    cu.size = label_size or L * 0.3
    cu.align_x = 'CENTER'
    t = bpy.data.objects.new('prev_front', cu)
    # steht aufrecht und schaut zur Standard-Vorschaukamera (yaw 145 deg)
    t.location = (x + w * 1.5 + cu.size * 1.2, fy + L * 0.5, ground_z + 0.03)
    t.rotation_euler = (math.radians(90), 0, math.radians(145))
    cu.materials.append(_plain_mat('prev_arrow_mat', (0.9, 0.15, 0.1)))
    bpy.context.scene.collection.objects.link(t)
    out.append(t)
    if human_x is not None:
        out.append(human(human_x, 0.0, ground_z))
    return out


def human(x, y, z=0.0, height=1.8):
    """Stilisierte 1,8-m-Silhouette (Kopf, Rumpf, Beine) in Dunkelgrau."""
    mb = K.MB()
    s = height / 1.8
    cell = (0, 0)
    for a, b, r in (((x - 0.1 * s, y, z), (x - 0.1 * s, y, z + 0.85 * s), 0.08 * s),
                    ((x + 0.1 * s, y, z), (x + 0.1 * s, y, z + 0.85 * s), 0.08 * s),
                    ((x, y, z + 0.82 * s), (x, y, z + 1.5 * s), 0.19 * s),
                    ((x - 0.27 * s, y, z + 0.8 * s), (x - 0.25 * s, y, z + 1.45 * s), 0.06 * s),
                    ((x + 0.27 * s, y, z + 0.8 * s), (x + 0.25 * s, y, z + 1.45 * s), 0.06 * s)):
        K.add_tube(mb, [a, b], [r, r], 8, lambda k, i: cell, cap_cell=cell, cap_start_cell=cell)
    K.add_shape(mb, K.ico(1), (x, y, z + 1.66 * s), (0.12 * s,) * 3, None, lambda n: cell, smooth=True)
    me = bpy.data.meshes.new('prev_human')
    me.from_pydata([tuple(v) for v in mb.v], [], [f[0] for f in mb.f])
    ob = bpy.data.objects.new('prev_human', me)
    me.materials.append(_plain_mat('prev_human_mat', (0.18, 0.2, 0.25)))
    bpy.context.scene.collection.objects.link(ob)
    return ob


def remove(objs):
    for o in objs:
        if o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)


def render_view(center, ortho_w, res, path, elev_deg=22, yaw_deg=145, persp=False, lens=50):
    """3/4-Frontansicht: yaw 145 deg = Kamera vorne rechts (Front zeigt nach +Y)."""
    import kahl_preview as P
    importlib.reload(P)
    cam = P.setup_scene(*res)
    if persp:
        cam.data.type = 'PERSP'
    P.render_panel(cam, center, ortho_w, res, path, elev_deg=elev_deg, yaw_deg=yaw_deg)
    return path


def grid_images(paths, out_path, cols, labels=None, max_width=2400):
    """Setzt Einzelbilder (gleiche Groesse) zu einem Raster zusammen."""
    import numpy as np
    import kahl_preview as P
    ims = []
    for p in paths:
        im = bpy.data.images.load(p, check_existing=False)
        w, h = im.size
        ims.append(np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4))
        bpy.data.images.remove(im)
    h, w = ims[0].shape[:2]
    rows = (len(ims) + cols - 1) // cols
    canvas = np.ones((rows * h, cols * w, 4), dtype=np.float32)
    canvas[..., :3] = P.BG
    for i, a in enumerate(ims):
        r, c = divmod(i, cols)
        y0 = (rows - 1 - r) * h  # Blender-Pixel beginnen unten
        canvas[y0:y0 + a.shape[0], c * w:c * w + a.shape[1]] = a
    out = bpy.data.images.new('grid_out', canvas.shape[1], canvas.shape[0], alpha=False)
    out.pixels[:] = canvas.ravel()
    if canvas.shape[1] > max_width:
        out.scale(max_width, int(canvas.shape[0] * max_width / canvas.shape[1]))
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    out.filepath_raw = out_path
    out.file_format = 'PNG'
    out.save()
    bpy.data.images.remove(out)
    for p in paths:
        try:
            os.remove(p)
        except OSError:
            pass
    return out_path


def title(text, loc, size, rot_z=0.0):
    """Beschriftung fuer Vorschau-Panels (nur Vorschau, nicht exportiert)."""
    cu = bpy.data.curves.new('prev_title', 'FONT')
    cu.body = text
    cu.size = size
    cu.align_x = 'CENTER'
    t = bpy.data.objects.new('prev_title', cu)
    t.location = loc
    t.rotation_euler = (math.radians(90), 0, rot_z)
    cu.materials.append(_plain_mat('prev_title_mat', (0.08, 0.09, 0.1)))
    bpy.context.scene.collection.objects.link(t)
    return t


# ------------------------------------------------------------------ Empties (Andockpunkte)

def empty(name, loc, arm=None, bone=None, size=0.05, rot=(0, 0, 0)):
    """Empty als Andockpunkt (grip, mouth, smoke, place_*, in_*, out_*). Wird als glTF-Node exportiert.
    Optional per Bone-Parenting an eine Armatur gehaengt (folgt dann den Animationen).
    Beim Export mit in die Objektliste geben!"""
    old = bpy.data.objects.get(name)
    if old is not None:
        bpy.data.objects.remove(old, do_unlink=True)
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'PLAIN_AXES'
    e.empty_display_size = size
    e.location = Vector(loc)
    e.rotation_euler = rot
    bpy.context.scene.collection.objects.link(e)
    bpy.context.view_layer.update()
    if arm is not None and bone is not None:
        attach(e, arm, bone)
    return e


# ------------------------------------------------------------------ Blockschrift (eigene 5x7-Pixelschrift)
# Selbst gezeichnet (CC0), keine Fremd-Schriftdatei. '#' = gesetztes Pixel, Zeile 0 = oben.
# Umlaute: Punkte in der obersten Zeile, eine Leerzeile Abstand, der Buchstabe darunter gestaucht.

FONT5x7 = {
    'A': [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    'B': ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
    'C': [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
    'D': ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
    'E': ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
    'F': ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
    'G': [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".####"],
    'H': ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    'I': ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "#####"],
    'J': ["..###", "...#.", "...#.", "...#.", "...#.", "#..#.", ".##.."],
    'K': ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
    'L': ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
    'M': ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
    'N': ["#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"],
    'O': [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    'P': ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
    'Q': [".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#"],
    'R': ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
    'S': [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
    'T': ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
    'U': ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    'V': ["#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.."],
    'W': ["#...#", "#...#", "#...#", "#.#.#", "#.#.#", "##.##", "#...#"],
    'X': ["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"],
    'Y': ["#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."],
    'Z': ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"],
    'Ä': [".#.#.", ".....", ".###.", "#...#", "#####", "#...#", "#...#"],
    'Ö': [".#.#.", ".....", ".###.", "#...#", "#...#", "#...#", ".###."],
    'Ü': [".#.#.", ".....", "#...#", "#...#", "#...#", "#...#", ".###."],
    '0': [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
    '1': ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
    '2': [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
    '3': ["####.", "....#", "....#", ".###.", "....#", "....#", "####."],
    '4': ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
    '5': ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
    '6': [".###.", "#....", "#....", "####.", "#...#", "#...#", ".###."],
    '7': ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."],
    '8': [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
    '9': [".###.", "#...#", "#...#", ".####", "....#", "....#", ".###."],
    '.': [".....", ".....", ".....", ".....", ".....", ".##..", ".##.."],
    ',': [".....", ".....", ".....", ".....", ".##..", "..#..", ".#..."],
    '-': [".....", ".....", ".....", ".###.", ".....", ".....", "....."],
    '–': [".....", ".....", ".....", "#####", ".....", ".....", "....."],
    '!': ["..#..", "..#..", "..#..", "..#..", "..#..", ".....", "..#.."],
    ' ': [".....", ".....", ".....", ".....", ".....", ".....", "....."],
    '*': [".....", "#.#.#", ".###.", "#####", ".###.", "#.#.#", "....."],
    '%': ["##...", "##..#", "...#.", "..#..", ".#...", "#..##", "...##"],
    '/': ["....#", "....#", "...#.", "..#..", ".#...", "#....", "#...."],
    ':': [".....", ".##..", ".##..", ".....", ".##..", ".##..", "....."],
    '+': [".....", "..#..", "..#..", "#####", "..#..", "..#..", "....."],
}


def text_rects(text, height=1.0, spacing=1, align='CENTER'):
    """Zerlegt Text in Rechtecke (x0, y0, x1, y1); y nach oben, Grundlinie y=0, Versalhoehe = height.
    Waagrechte Pixel-Laeufe werden zusammengefasst (wenig Dreiecke).
    Gibt (rects, breite) zurueck. align: LEFT (x ab 0) oder CENTER (um x=0)."""
    px = height / 7.0
    rects = []
    x = 0
    for ch in text.upper():
        g = FONT5x7.get(ch, FONT5x7[' '])
        for r, row in enumerate(g):
            y1 = (7 - r) * px
            c = 0
            while c < 5:
                if row[c] == '#':
                    c2 = c
                    while c2 + 1 < 5 and row[c2 + 1] == '#':
                        c2 += 1
                    rects.append(((x + c) * px, y1 - px, (x + c2 + 1) * px, y1))
                    c = c2 + 1
                else:
                    c += 1
        x += 5 + spacing
    width = (x - spacing) * px if text else 0.0
    if align == 'CENTER':
        h = width / 2
        rects = [(a - h, b, c - h, d) for a, b, c, d in rects]
    return rects, width


def add_text_flat(mb, text, M, height, cell, spacing=1, offset=0.0005, align='CENTER'):
    """Text als flache Quads in der lokalen XZ-Ebene der Matrix M: Text schaut nach lokal +Y und ist
    von dort richtig lesbar (Leserichtung = lokal -X, oben = lokal +Z). M = Identitaet -> Schild an
    einer Front, die nach +Y zeigt. offset hebt ihn gegen Z-Fighting ab.
    Ein Pixel-Lauf = 2 Dreiecke. Gibt die Textbreite zurueck."""
    rects, width = text_rects(text, height, spacing, align)
    n_out = (M.to_3x3() @ Vector((0, 1, 0))).normalized()
    for x0, y0, x1, y1 in rects:
        q = [mb.vert(M @ Vector((-x, offset, z))) for x, z in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
        c = sum((mb.v[i] for i in q), Vector()) / 4
        mb.face(q, cell, False, inside=c - n_out)
    return width


def add_text_cyl(mb, text, center, radius, z_base, height, cell, angle_center=math.pi / 2, spacing=1,
                 offset=0.0005):
    """Text um einen senkrechten Zylinder (Achse Z durch center) gewickelt, z.B. Flaschenetikett.
    angle_center: Winkel der Textmitte (pi/2 = Seite +Y, also vorne). Von aussen lesbar."""
    rects, width = text_rects(text, height, spacing, 'CENTER')
    cx, cy = center[0], center[1]
    R = radius + offset

    def P(x, z):
        a = angle_center + x / radius  # von aussen gesehen nach rechts lesen
        return mb.vert((cx + math.cos(a) * R, cy + math.sin(a) * R, z_base + z))
    for x0, y0, x1, y1 in rects:
        n = max(1, int(abs(x1 - x0) / (radius * 0.35)) + 1)
        xs = [x0 + (x1 - x0) * i / n for i in range(n + 1)]
        for i in range(n):
            q = [P(xs[i], y0), P(xs[i + 1], y0), P(xs[i + 1], y1), P(xs[i], y1)]
            c = sum((mb.v[k] for k in q), Vector()) / 4
            mb.face(q, cell, False, inside=Vector((cx, cy, c.z)))
    return width
