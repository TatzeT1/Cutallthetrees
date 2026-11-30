"""KAHLSCHLAG - Ego-Hand, WERKSBRAEU-Buegelflasche und Bierkasten (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/hand_drinks.py -- [noexport] [nopreview]

Ausgabe:
    assets/models/tools/hands/hand_right.glb
    assets/models/tools/drinks/beer_bottle_full.glb, beer_bottle_empty.glb
    assets/models/props/drinks/beer_crate_full.glb, beer_crate_half.glb, beer_crate_empty.glb
    docs/art/preview_hand_drinks.png        (temporaer: build/tmp_hand_drinks/)

Allgemein: Meter, Blender Z-up (glTF/Godot Y-up), Front +Y (Godot -Z), EINE Palettentextur
`build_palette` (kahl_kit.use_big_palette), Low-Poly-Toon, keine Modifier ausser Armature.

HAND (hand_right.glb)
---------------------
Rechte Hand im Arbeitshandschuh mit Stulpe, Unterarm im Arbeitsjacken-Aermel (navy, Reflexstreifen).
Ein geskinntes Mesh `hand_right_mesh` (starre Gewichte = je Teil genau ein Bone) an der Armatur
`hand_right`. Bones: forearm (Wurzel, Drehpunkt am Ellbogen-Ende) > hand (Handgelenk) >
thumb_1..3, index_1..3, middle_1..3, ring_1..3, pinky_1..3 und grip_bone.
Ursprung = Griffpunkt der Haltepose hold_bottle (Flaschenachse auf Hoehe der Handmitte).
Empty `grip` haengt an grip_bone und wird in JEDER Action mitgefuehrt (eigene Keys je Pose):
    grip +Z = Gegenstand "oben" (entlang der Gegenstandsachse),
    grip +Y = vom Handteller weg (Gegenstand-Vorderseite, z.B. Etikett), grip +X = Y x Z.
    Der Spieler-Code setzt den Ursprung des Gegenstands einfach auf `grip` (Position UND Drehung).
    hold_bottle: Achse senkrecht, Flasche Durchmesser 7,5 cm, grip = Achse auf Handmitte.
    hold_glass:  Achse senkrecht, Durchmesser 5 cm, grip = Achse 1,2 cm ueber der Handmitte
                 (shot_glass.glb: Ursprung = Koerpermitte, 5 x 6 cm; hip_flask.glb: Ursprung =
                 Koerpermitte, 9 x 2,5 x 13 cm, flache Seiten +-Y -> eine flache Seite liegt am
                 Handteller, die Breite laeuft entlang der Finger).
    hold_cigarette: ABWEICHENDE ACHSE - bei der Zigarette ist die Laengsachse grip +Y (nicht +Z
                 wie bei Flasche/Glas/Flachmann). grip +Y zeigt zum Glutende (aus dem Handruecken
                 heraus, leicht zu den Fingerspitzen geneigt), -Y zum Filter (Handflaechenseite),
                 grip +Z = Fingerrichtung (zu den Fingerspitzen, senkrecht auf Y), +X = Y x Z.
                 grip liegt zwischen Zeige- und Mittelfinger (Grundglieder, 72 %), genau dort sitzt
                 der Ursprung von cigarette.glb (2,8 cm vom Filterende = 1/3).
Actions: idle (2-s-Atem-Loop, 48 Frames), hold_bottle, hold_cigarette, hold_glass (je statische
Pose, 2 gleiche Keys). Ruhepose (rest) = flache Hand, nur fuers Rigging.
Trinken: Die Flasche hat ihre eigene Action "drink" (Drehung um ihren Ursprung = grip). Damit die
Hand mitgeht, Hand an den root-Bone der Flasche haengen (Hand-Ursprung = Flaschen-Ursprung,
Hand um -90 Grad um Z gedreht, weil grip = Hand-Ursprung mit +90 Grad um Z) - so in der Vorschau.

FLASCHE (beer_bottle_full.glb / beer_bottle_empty.glb)
-----------------------------------------------------
0,5-l-Buegelflasche, 26,3 cm hoch, Koerper 7,5 cm, braunes Glas (voll dunkler, leer heller),
Papieretikett "WERKSBRAEU" mit Baumstumpf-Logo (Geometrie), roter Halsstreifen, weisser
Keramikkopf mit Gummiring, Drahtbuegel. Ursprung = Griffpunkt = Flaschenachse 7,5 cm ueber dem
Boden (passt auf `grip` von hold_bottle). Etikett zeigt nach +Y.
Voll: Bier (amber) im Hals sichtbar, wenn offen. Leer: Hals innen dunkel.
Bones: root (Ursprung) > bail (Hebel, Drehachse X durch die Halsnasen), stopper (Kopf, Scharnier
hinten am Mund). Empty `mouth` an der Oeffnung (am root-Bone, +Z = aus der Oeffnung heraus).
Actions: open (Buegel springt auf, Kopf klappt nach hinten, 0..12), drink (kippt 70 Grad mit dem
Hals zu -X = zum Spieler, wenn sie in der Hand sitzt; 0..29 = 1,2 s), set_down (aus 12 cm Hoehe
abgesetzt, endet in der Ruhe, 0..18). drink/set_down keyen NUR root, open NUR bail+stopper -
die Actions lassen sich also kombinieren (offen trinken, offen abstellen).

BIERKASTEN (beer_crate_full/half/empty.glb)
-------------------------------------------
Kunststoffkasten (signalgelb) 0,414 x 0,336 m, Stapelhoehe genau H = 0,30 m, Ursprung unten mittig.
4 x 5 Fachraster (Teilung 7,8 cm) mit halbhohen Stegen, Griffloecher an den Stirnseiten,
Konzernlogo (Baumstumpf im Kreis) + "WERKSBRAEU" + "TEIL DER FAMILIE" auf beiden Langseiten.
Stapeln: Ein Kasten steht mit seinem 6-mm-Fussring (z = 0) auf dem Rand des unteren (z = H);
eine 6 mm hohe Innenlippe am Rand (bis H + 0,006) greift in die Bodenaussparung des oberen
Kastens. Empty `place_top` = (0, 0, H): oberen Kasten mit seinem Ursprung dorthin setzen.
Flaschen: Kindobjekte `bottle_01..bottle_20` (halb: bottle_01..bottle_10), billige LOD-Flasche
ohne Schrift, Ursprung am Flaschenboden (steht auf dem Kastenboden z = 0,02).
"""

import json
import math
import os
import random
import struct
import sys

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, 'scripts', 'blender'))
import importlib  # noqa: E402

import kahl_kit as KK  # noqa: E402

importlib.reload(KK)
import tools_fp as TF  # noqa: E402  (Vorschau-Helfer: Hintergrund, Ego-Kamera; laedt KK neu)

KK.use_big_palette()
K = KK.K
C = KK.C
TMP = os.path.join(ROOT, 'build', 'tmp_hand_drinks')
D2R = math.radians


# ------------------------------------------------------------------ Geometrie-Helfer

def lathe(mb, prof, sides, cell_fn, center=(0, 0, 0), smooth=True, hard=(), phase=0.0):
    """Drehkoerper um eine senkrechte Achse. prof: [(r, z)] in Profil-Reihenfolge (Material links).
    r = 0 am Anfang/Ende -> Faecher. Normale = (dz, -dr) im Profil -> immer nach aussen.
    cell_fn(seg), smooth: bool oder fn(seg). hard: Profilindizes mit getrenntem Ring (harte Kante)."""
    cx, cy, cz = center

    def ring(r, z):
        if r < 1e-7:
            return [mb.vert((cx, cy, cz + z))] * sides
        return [mb.vert((cx + r * math.cos(2 * math.pi * k / sides + phase),
                         cy + r * math.sin(2 * math.pi * k / sides + phase), cz + z)) for k in range(sides)]
    r_in, r_out = [], []
    for i, (r, z) in enumerate(prof):
        a = ring(r, z)
        r_in.append(a)
        r_out.append(ring(r, z) if (i in hard and 0 < i < len(prof) - 1 and r > 1e-7) else a)
    for i in range(len(prof) - 1):
        (r0, z0), (r1, z1) = prof[i], prof[i + 1]
        nr, nz = z1 - z0, -(r1 - r0)
        A, B = r_out[i], r_in[i + 1]
        cell = cell_fn(i)
        sm = smooth(i) if callable(smooth) else smooth
        for k in range(sides):
            k2 = (k + 1) % sides
            ang = 2 * math.pi * (k + 0.5) / sides + phase
            n3 = Vector((nr * math.cos(ang), nr * math.sin(ang), nz)).normalized()
            if r0 < 1e-7:
                idx = [A[0], B[k], B[k2]]
            elif r1 < 1e-7:
                idx = [A[k], A[k2], B[0]]
            else:
                idx = [A[k], A[k2], B[k2], B[k]]
            c = sum((mb.v[j] for j in idx), Vector()) / len(idx)
            mb.face(idx, cell, sm, inside=c - n3 * 0.001)


def pix_rects(rows, px):
    """Pixelbild -> Rechtecke (zeichen, x0, y0, x1, y1), waagrechte Laeufe gleicher Zeichen
    zusammengefasst, horizontal zentriert, y nach oben ab 0."""
    out = []
    w, h = len(rows[0]), len(rows)
    for r, row in enumerate(rows):
        y1 = (h - r) * px
        c = 0
        while c < w:
            ch = row[c]
            if ch == '.':
                c += 1
                continue
            c2 = c
            while c2 + 1 < w and row[c2 + 1] == ch:
                c2 += 1
            out.append((ch, c * px - w * px / 2, y1 - px, (c2 + 1) * px - w * px / 2, y1))
            c = c2 + 1
    return out


def rects_cyl(mb, rects, radius, z_base, cells, angle_center=math.pi / 2, offset=0.0005):
    """Rechtecke (zeichen, x0, y0, x1, y1) um einen senkrechten Zylinder (Achse = Z) gewickelt,
    Mitte bei angle_center, von aussen lesbar (wie kahl_kit.add_text_cyl)."""
    R = radius + offset

    def P(x, z):
        a = angle_center + x / radius
        return mb.vert((math.cos(a) * R, math.sin(a) * R, z_base + z))
    for ch, x0, y0, x1, y1 in rects:
        n = max(1, int(abs(x1 - x0) / (radius * 0.35)) + 1)
        xs = [x0 + (x1 - x0) * i / n for i in range(n + 1)]
        for i in range(n):
            q = [P(xs[i], y0), P(xs[i + 1], y0), P(xs[i + 1], y1), P(xs[i], y1)]
            c = sum((mb.v[k] for k in q), Vector()) / 4
            mb.face(q, cells[ch], False, inside=Vector((0, 0, c.z)))


def rects_flat(mb, rects, M, cells, offset=0.0006):
    """Rechtecke flach in der lokalen XZ-Ebene von M, Blick nach lokal +Y (wie add_text_flat)."""
    n_out = (M.to_3x3() @ Vector((0, 1, 0))).normalized()
    for ch, x0, y0, x1, y1 in rects:
        q = [mb.vert(M @ Vector((-x, offset, z))) for x, z in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
        c = sum((mb.v[i] for i in q), Vector()) / 4
        mb.face(q, cells[ch], False, inside=c - n_out)


# Baumstumpf-Logo (eigene Pixelgrafik): L = Schnittflaeche hell, D = Jahresringe, B = Rinde
STUMP = [
    "...LLLLL...",
    ".LLDDDDDLL.",
    "LDDLLDLLDDL",
    ".LLDDDDDLL.",
    ".BLLLLLLLB.",
    ".BBBBBBBBB.",
    ".BBBBBBBBB.",
    "BBB.BBB.BBB",
]


def normal_check(obj):
    """Normalen-Pruefung je Insel: geschlossene Inseln -> wie viele Flaechen dreht
    recalc_face_normals um (soll 0 sein); offene Inseln mit >= 8 Flaechen (Etikettbaender, Logo-
    Scheiben) -> zeigt die Insel insgesamt vom Inselschwerpunkt weg? Einzelne Schrift-Quads
    (Kleinst-Inseln) liegen flach auf einer Oberflaeche und werden mitgezaehlt, aber nur
    ueber ihre Bauart (inside-Punkt) orientiert."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    bm.normal_update()
    before = [f.normal.copy() for f in bm.faces]
    seen, closed, open_bad, n_open, n_small = set(), set(), 0, 0, 0
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, isl = [f], []
        seen.add(f.index)
        while stack:
            g = stack.pop()
            isl.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        is_closed = all(len(e.link_faces) == 2 for g in isl for e in g.edges)
        if is_closed:
            closed.update(g.index for g in isl)
        elif len(isl) >= 8:
            n_open += 1
            ic = sum((g.calc_center_median() * g.calc_area() for g in isl), Vector()) / max(
                1e-12, sum(g.calc_area() for g in isl))
            score = sum((g.calc_center_median() - ic).dot(g.normal) * g.calc_area() for g in isl)
            if score < 0:
                open_bad += 1
        else:
            n_small += 1
    bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces if f.index in closed])
    bm.normal_update()
    fl = sum(1 for f in bm.faces if f.index in closed and f.normal.dot(before[f.index]) < 0)
    degenerate = sum(1 for f in bm.faces if f.calc_area() < 1e-9)
    bm.free()
    return {'flipped_closed': fl, 'open_islands': n_open, 'open_islands_inward': open_bad,
            'tiny_islands': n_small, 'degenerate': degenerate}


def skin(obj, arm, groups, no_deform=()):
    for b, ids in groups.items():
        vg = obj.vertex_groups.new(name=b)
        vg.add(ids, 1.0, 'REPLACE')
    obj.parent = arm
    mod = obj.modifiers.new('Armature', 'ARMATURE')
    mod.object = arm
    for bn in no_deform:
        arm.data.bones[bn].use_deform = False


def export_glb(objs, path, animations, keep_constant_bones=True):
    """Wie kahl_lowpoly.export_glb; keep_constant_bones=False laesst konstante Bone-Kanaele weg
    (so enthalten 'drink'/'set_down' keine Kanaele fuer Buegel/Kopf und 'open' keine fuer root)."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    kw = dict(filepath=path, export_format='GLB', use_selection=True, export_yup=True, export_apply=True)
    if animations:
        kw.update(export_animations=True, export_animation_mode='ACTIONS', export_force_sampling=True,
                  export_frame_range=False, export_nla_strips=False)
        if not keep_constant_bones:
            kw.update(export_optimize_animation_size=True, export_optimize_animation_keep_anim_armature=False)
    else:
        kw.update(export_animations=False)
    bpy.ops.export_scene.gltf(**kw)


def glb_info(path):
    """KK.verify_glb + Kanaele je Animation (Zielknoten) + Eltern der Empties + Skins."""
    info = KK.verify_glb(path)
    with open(path, 'rb') as fh:
        data = fh.read()
    ln = struct.unpack_from('<I', data, 12)[0]
    js = json.loads(data[20:20 + ln])
    nodes = js.get('nodes', [])
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get('children', []):
            parent[c] = i
    anims = {}
    for a in js.get('animations', []):
        tgt = sorted({nodes[ch['target']['node']].get('name') for ch in a['channels']})
        frames = 0
        for s in a['samplers']:
            frames = max(frames, js['accessors'][s['input']]['count'])
        anims[a['name']] = {'channels': len(a['channels']), 'nodes': tgt, 'samples': frames}
    info['anim_detail'] = anims
    info['skins'] = len(js.get('skins', []))
    info['parents'] = {nodes[i].get('name'): nodes[p].get('name') for i, p in parent.items()
                       if nodes[i].get('name') in ('grip', 'mouth', 'place_top') or
                       nodes[i].get('name', '').startswith('bottle_')}
    return info


def make_action_sparse(arm, name, keys, bones):
    """Wie KK.make_action, keyt aber nur `bones` (andere Bones bleiben beim Abspielen unberuehrt)."""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act
    for f, pose in keys:
        for b in bones:
            pb = arm.pose.bones[b]
            p = pose.get(b, {})
            pb.rotation_euler = p.get('rot', (0, 0, 0))
            pb.location = p.get('loc', (0, 0, 0))
            pb.keyframe_insert('rotation_euler', frame=f)
            pb.keyframe_insert('location', frame=f)
    act.frame_range = (keys[0][0], keys[-1][0])
    try:
        act.use_frame_range = True
    except Exception:
        pass
    return act


# ================================================================== HAND

# Kanonischer Hand-Raum: Handgelenk im Ursprung, Finger +Y, Handflaeche schaut nach -Z,
# Daumen auf der -X-Seite (rechte Hand, Handflaeche unten). Asset-Raum = um +90 Grad um Y gedreht
# (Handflaeche schaut nach -X, Daumen nach oben), verschoben, so dass die Flaschenachse von
# hold_bottle durch den Ursprung laeuft.
GRIP_CAN = Vector((0.0, 0.070, -0.057))


def A(x, y=None, z=None):
    if y is None:
        x, y, z = x
    return Vector((z - GRIP_CAN.z, y - GRIP_CAN.y, -x + GRIP_CAN.x))


FD = Vector((0.30, -0.85, -0.43)).normalized()   # Unterarm-Richtung (Handgelenk -> Ellbogen)
WRIST = A(0, 0, 0)

FINGERS = [  # name, Grundgelenk (kanonisch), Spreizung, Gliedlaengen, Radius (Handschuh)
    ('index', (-0.0275, 0.090, 0.002), -0.05, (0.043, 0.026, 0.022), 0.0100),
    ('middle', (-0.0090, 0.094, 0.003), 0.00, (0.047, 0.029, 0.023), 0.0102),
    ('ring', (0.0095, 0.091, 0.002), 0.05, (0.044, 0.027, 0.022), 0.0097),
    ('pinky', (0.0270, 0.083, 0.000), 0.11, (0.035, 0.021, 0.019), 0.0087),
]
THUMB_T0 = Vector((-0.021, 0.012, -0.013))
THUMB_T1 = Vector((-0.043, 0.041, -0.026))
THUMB_DIR2 = Vector((-0.22, 0.88, -0.30)).normalized()
THUMB_LEN = (0.031, 0.027)
THUMB_R = (0.0135, 0.0118, 0.0106)

PALM_RINGS = [  # (y, cx, cz, rx, rz) kanonisch
    (-0.030, 0.000, -0.001, 0.027, 0.019),
    (0.000, 0.000, -0.002, 0.033, 0.0195),
    (0.030, -0.002, -0.002, 0.041, 0.0195),
    (0.062, -0.001, -0.001, 0.0435, 0.0172),
    (0.088, 0.000, 0.000, 0.0425, 0.0142),
    (0.099, 0.000, 0.001, 0.036, 0.0105),
]


def hand_chains():
    chains = {}
    for name, kn, spread, lens, r in FINGERS:
        d = Vector((spread, 1.0, -0.04)).normalized()
        p = Vector(kn)
        pts = [p.copy()]
        for L in lens:
            p = p + d * L
            pts.append(p.copy())
        chains[name] = ([f'{name}_{i + 1}' for i in range(3)], [A(q) for q in pts], [r, r * 0.93, r * 0.86])
    t2 = THUMB_T1 + THUMB_DIR2 * THUMB_LEN[0]
    t3 = t2 + THUMB_DIR2 * THUMB_LEN[1]
    chains['thumb'] = (['thumb_1', 'thumb_2', 'thumb_3'], [A(q) for q in (THUMB_T0, THUMB_T1, t2, t3)],
                       list(THUMB_R))
    return chains


def finger_seg(mb, p0, p1, r0, r1, cell, tip=False):
    d = (p1 - p0).normalized()
    pts = [p0 - d * r0 * 0.5, p0, p1, p1 + d * r1 * (0.8 if tip else 0.5)]
    radii = [r0 * 0.62, r0, r1, r1 * (0.5 if tip else 0.62)]
    K.add_tube(mb, pts, radii, 8, lambda k, i: cell, smooth=True, cap_cell=cell, cap_start_cell=cell)


def build_hand_mesh(chains, name):
    mb = K.MB()
    groups = {}

    def grp(bone, start):
        groups.setdefault(bone, []).extend(range(start, len(mb.v)))
    # Unterarm: Handschuh-Stulpe, Aermel, Reflexstreifen
    s = len(mb.v)
    W, d = WRIST, FD
    K.add_tube(mb, [W - d * 0.012, W + d * 0.045, W + d * 0.085], [0.031, 0.037, 0.0425], 10,
               lambda k, i: C('glove_dark'), smooth=True, cap_start_cell=C('glove_dark'))
    K.add_tube(mb, [W + d * 0.072, W + d * 0.09, W + d * 0.20, W + d * 0.36], [0.046, 0.050, 0.0535, 0.058], 10,
               lambda k, i: C('navy', 2 if i == 0 else 3), smooth=True, cap_start_cell=C('navy', 1),
               cap_cell=C('navy', 1))
    K.add_tube(mb, [W + d * 0.13, W + d * 0.158], [0.0518, 0.0530], 10, lambda k, i: C('signal', 5), smooth=True)
    grp('forearm', s)
    # Handruecken/-teller (ovaler Loft, Handteller-Seite mit dunklem Lederbesatz)
    s = len(mb.v)
    sides = 10
    rings, cents = [], []
    for y, cx, cz, rx, rz in PALM_RINGS:
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            ring.append(mb.vert(A(cx + rx * math.cos(a), y, cz + rz * math.sin(a))))
        rings.append(ring)
        cents.append(A(cx, y, cz))

    def palm_cell(k):
        a = 2 * math.pi * (k + 0.5) / sides
        return C('glove_dark') if math.sin(a) < -0.3 else C('glove')
    for i in range(len(rings) - 1):
        ins = (cents[i] + cents[i + 1]) / 2
        for k in range(sides):
            k2 = (k + 1) % sides
            mb.face([rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]], palm_cell(k), True, inside=ins)
    for ring, cen, sgn in ((rings[0], cents[0], -1), (rings[-1], cents[-1], 1)):
        y = PALM_RINGS[0][0] if sgn < 0 else PALM_RINGS[-1][0]
        cx, cz = (PALM_RINGS[0] if sgn < 0 else PALM_RINGS[-1])[1:3]
        tip = mb.vert(A(cx, y + sgn * 0.006, cz))
        for k in range(sides):
            mb.face([ring[k], ring[(k + 1) % sides], tip], C('glove'), True, inside=cen - (mb.v[tip] - cen))
    # Naht/Klettlasche auf dem Handruecken
    Mh = K.frame_matrix(A(0.006, 0.006, 0.0205), FD * -1.0, x_hint=A(1, 0, 0) - A(0, 0, 0))
    K.add_box_mat(mb, Mh, (0.034, 0.016, 0.004), KK.flat('navy', 3), bevel=0.4)
    grp('hand', s)
    # Daumen und Finger
    for cname, (bones, pts, radii) in chains.items():
        for i, b in enumerate(bones):
            s = len(mb.v)
            r0 = radii[i]
            r1 = radii[i + 1] if i + 1 < len(radii) else radii[i] * 0.9
            finger_seg(mb, pts[i], pts[i + 1], r0, r1, C('glove'), tip=(i == len(bones) - 1))
            grp(b, s)
    obj = KK.build(mb, name)
    return obj, groups


def build_hand(tag=''):
    chains = hand_chains()
    bones = [('forearm', tuple(WRIST + FD * 0.30), tuple(WRIST), None),
             ('hand', tuple(WRIST), tuple(A(0, 0.088, 0)), 'forearm'),
             ('grip_bone', (0, 0, 0), (0, 0.03, 0), 'hand')]
    for cname, (bnames, pts, _) in chains.items():
        for i, b in enumerate(bnames):
            bones.append((b, tuple(pts[i]), tuple(pts[i + 1]), 'hand' if i == 0 else bnames[i - 1]))
    arm = KK.make_armature('hand_right' + tag, bones)
    mesh, groups = build_hand_mesh(chains, 'hand_right_mesh' + tag)
    skin(mesh, arm, groups, no_deform=('grip_bone',))
    grip = KK.empty('grip' + tag, (0, 0, 0), arm, 'grip_bone', size=0.04, rot=(0, 0, math.pi / 2))
    acts = hand_actions(arm, chains)
    KK.stash_actions(arm, acts)
    KK.rest_pose(arm)
    return arm, mesh, grip, acts


# ---------------- Posen

def rot_entry(arm, bone, rots):
    """rots: [(Achse im Ruhe-Armaturraum, Winkel)] -> {'rot': Euler XYZ im Bone-Raum}."""
    Mi = arm.data.bones[bone].matrix_local.to_3x3().inverted()
    q = Quaternion()
    for ax, ang in rots:
        q = q @ Quaternion((Mi @ Vector(ax)).normalized(), ang)
    return {'rot': tuple(q.to_euler('XYZ'))}


def hug_chain(pts, radii, center, R, toward, limits, step=D2R(1.0)):
    """Greif-Loeser in der XY-Ebene: jedes Glied dreht um Z (durch sein Gelenk), bis es den Zylinder
    (Mitte center, Radius R) beruehrt. toward = Drehsinn zum Gegenstand. Startet ein Glied schon im
    Gegenstand, wird es zurueckgedreht, bis es frei ist."""
    pts = [Vector(p) for p in pts]
    c = Vector((center[0], center[1], 0))

    def rot(p, base, a):
        dx, dy = p.x - base.x, p.y - base.y
        ca, sa = math.cos(a), math.sin(a)
        return Vector((base.x + dx * ca - dy * sa, base.y + dx * sa + dy * ca, p.z))

    def clear(p0, p1, r):
        m = 1e9
        for k in range(11):
            q = p0.lerp(p1, k / 10)
            m = min(m, math.hypot(q.x - c.x, q.y - c.y) - (R + r))
        return m
    angles = []
    for i in range(len(pts) - 1):
        base = pts[i]
        lo, hi = limits[i]

        def pen(a):
            q1 = rot(pts[i + 1], base, a)
            ext = base + (q1 - base) * 1.15
            return clear(base, ext, radii[i])
        a = 0.0
        if pen(a) < 0:
            while pen(a) < 0 and lo <= a - toward * step <= hi:
                a -= toward * step
        else:
            while lo <= a + toward * step <= hi and pen(a + toward * step) >= 0:
                a += toward * step
        for j in range(i + 1, len(pts)):
            pts[j] = rot(pts[j], base, a)
        angles.append(a)
    return angles


def apply_pose(arm, pose):
    for pb in arm.pose.bones:
        p = pose.get(pb.name, {})
        pb.rotation_euler = p.get('rot', (0, 0, 0))
        pb.location = p.get('loc', (0, 0, 0))
        pb.scale = (1, 1, 1)
    bpy.context.view_layer.update()


def hand_delta(arm):
    return arm.pose.bones['hand'].matrix @ arm.data.bones['hand'].matrix_local.inverted()


def finish_pose(arm, pose, grip_fn):
    """Setzt die Pose, rechnet die grip_bone-Pose aus (Zielmatrix im Armaturraum) und traegt sie ein."""
    pose = dict(pose)
    pose.pop('grip_bone', None)
    apply_pose(arm, pose)
    pb = arm.pose.bones['grip_bone']
    pb.matrix = grip_fn(arm)
    bpy.context.view_layer.update()
    pose['grip_bone'] = {'rot': tuple(pb.rotation_euler), 'loc': tuple(pb.location)}
    return pose


def grip_axes(z_dir, y_dir, pos):
    """Zielmatrix fuer grip_bone, so dass das Empty (Bone-Rotation @ Rz(90)) +Z=z_dir, +Y=y_dir hat."""
    z = z_dir.normalized()
    y = (y_dir - z * y_dir.dot(z)).normalized()
    x = y.cross(z)
    E = Matrix((x, y, z)).transposed()
    M = (E @ Matrix.Rotation(-math.pi / 2, 3, 'Z')).to_4x4()
    M.translation = pos
    return M


def wrap_pose(arm, chains, center, r_item, pinky_fixed=None):
    pose = {}
    lim_f = [(D2R(-15), D2R(95)), (D2R(0), D2R(110)), (D2R(0), D2R(90))]
    for cname, (bones, pts, radii) in chains.items():
        if cname == 'thumb':
            angs = hug_chain(pts, radii, center, r_item + 0.0008, -1,
                             [(D2R(-40), D2R(100)), (D2R(-90), D2R(40)), (D2R(-90), D2R(40))])
        elif cname == 'pinky' and pinky_fixed:
            angs = [D2R(a) for a in pinky_fixed]
        else:
            angs = hug_chain(pts, radii, center, r_item + 0.0008, +1, lim_f)
        for b, a in zip(bones, angs):
            pose[b] = rot_entry(arm, b, [((0, 0, 1), a)])
    return pose


def curl_pose(arm, curls, spreads=None, thumb=(0, 0, 0)):
    """curls: {finger: (a1, a2, a3) Grad} um Ruhe-Z (Beugen), spreads: {finger: Grad} um Ruhe-X."""
    pose = {}
    spreads = spreads or {}
    for f, angs in curls.items():
        for i, a in enumerate(angs):
            rots = [((0, 0, 1), D2R(a))]
            if i == 0 and f in spreads:
                rots.append(((1, 0, 0), D2R(spreads[f])))
            pose[f'{f}_{i + 1}'] = rot_entry(arm, f'{f}_{i + 1}', rots)
    for i, a in enumerate(thumb):
        pose[f'thumb_{i + 1}'] = rot_entry(arm, f'thumb_{i + 1}', [((0, 0, 1), D2R(a))])
    return pose


GLASS_C = (0.0125, 0.0)      # Achse des Schnapsglases (Asset-XY) in hold_glass
GLASS_Z = 0.012
BOTTLE_R = 0.0375
GLASS_R = 0.025


def hand_actions(arm, chains):
    if arm.animation_data:
        arm.animation_data.action = None
    # hold_bottle: Ursprung = grip, Drehung = Ruhe (Empty +Y = -X Asset = vom Handteller weg)
    p_bottle = wrap_pose(arm, chains, (0.0, 0.0), BOTTLE_R)
    p_bottle = finish_pose(arm, p_bottle, lambda a: hand_delta(a) @ grip_axes(
        Vector((0, 0, 1)), Vector((-1, 0, 0)), Vector((0, 0, 0))))
    # hold_glass
    p_glass = wrap_pose(arm, chains, GLASS_C, GLASS_R, pinky_fixed=(70, 75, 50))
    p_glass = finish_pose(arm, p_glass, lambda a: hand_delta(a) @ grip_axes(
        Vector((0, 0, 1)), Vector((-1, 0, 0)), Vector((GLASS_C[0], GLASS_C[1], GLASS_Z))))
    # hold_cigarette: Handruecken nach oben gedreht, Zeige-/Mittelfinger gestreckt und leicht
    # gespreizt, Ring-/kleiner Finger eingerollt
    p_cig = curl_pose(arm, {'index': (6, 10, 6), 'middle': (8, 12, 6), 'ring': (55, 70, 40),
                            'pinky': (62, 75, 45)}, spreads={'index': 7, 'middle': -5}, thumb=(18, 12, 10))
    p_cig['hand'] = rot_entry(arm, 'hand', [((0, 1, 0), D2R(-78)), ((0, 0, 1), D2R(-12))])
    p_cig['forearm'] = rot_entry(arm, 'forearm', [((1, 0, 0), D2R(-6))])

    def cig_grip(a):
        pbs = a.pose.bones
        p = (pbs['index_1'].head.lerp(pbs['index_1'].tail, 0.72) +
             pbs['middle_1'].head.lerp(pbs['middle_1'].tail, 0.72)) / 2
        D = hand_delta(a).to_3x3()
        back = (D @ Vector((1, 0, 0))).normalized()
        fwd = (pbs['middle_1'].tail - pbs['middle_1'].head).normalized()
        # Zigarette: Laengsachse = grip +Y (Glutende), grip +Z = Fingerrichtung
        y = (back + fwd * 0.25).normalized()
        z = (fwd - y * fwd.dot(y)).normalized()
        return grip_axes(z, y, p)
    p_cig = finish_pose(arm, p_cig, cig_grip)
    # idle: entspannt halb offen, Handruecken leicht nach oben; Atem-Loop
    idle_a = curl_pose(arm, {'index': (24, 32, 16), 'middle': (30, 40, 20), 'ring': (36, 46, 24),
                             'pinky': (42, 52, 28)}, spreads={'index': 3, 'pinky': -4}, thumb=(8, 10, 8))
    idle_a['hand'] = rot_entry(arm, 'hand', [((0, 1, 0), D2R(-35))])
    idle_b = curl_pose(arm, {'index': (27, 36, 18), 'middle': (33, 44, 22), 'ring': (39, 50, 26),
                             'pinky': (45, 56, 30)}, spreads={'index': 3, 'pinky': -4}, thumb=(10, 12, 9))
    idle_b['hand'] = rot_entry(arm, 'hand', [((0, 1, 0), D2R(-35)), ((1, 0, 0), D2R(1.5))])
    idle_b['forearm'] = rot_entry(arm, 'forearm', [((1, 0, 0), D2R(1.2)), ((0, 0, 1), D2R(0.6))])
    hd = lambda a: hand_delta(a) @ grip_axes(Vector((0, 0, 1)), Vector((-1, 0, 0)), Vector((0, 0, 0)))  # noqa
    idle_a = finish_pose(arm, idle_a, hd)
    idle_b = finish_pose(arm, idle_b, hd)
    KK.rest_pose(arm)
    acts = [KK.make_action(arm, 'idle', [(0, idle_a), (24, idle_b), (48, idle_a)]),
            KK.make_action(arm, 'hold_bottle', [(0, p_bottle), (12, p_bottle)]),
            KK.make_action(arm, 'hold_cigarette', [(0, p_cig), (12, p_cig)]),
            KK.make_action(arm, 'hold_glass', [(0, p_glass), (12, p_glass)])]
    return acts


# ================================================================== FLASCHE

ZG = 0.075          # Griffpunkt ueber dem Flaschenboden
BOTTLE_PROF = [(0.0, 0.0), (0.0325, 0.0), (0.0375, 0.006), (0.0375, 0.150), (0.0340, 0.168), (0.0262, 0.184),
               (0.0172, 0.199), (0.0146, 0.232), (0.0166, 0.234), (0.0168, 0.246), (0.0140, 0.248),
               (0.0, 0.243)]
LABEL_R = 0.0381
HINGE = (0.0, -0.0135, 0.2465)
LUG_Z = 0.236


def build_bottle(full, tag=''):
    z0 = -ZG
    arm = KK.make_armature('beer_bottle' + tag, [
        ('root', (0, 0, 0), (0, 0.05, 0), None),
        ('bail', (0, 0, z0 + LUG_Z), (0, 0.02, z0 + LUG_Z), 'root'),
        ('stopper', (0, HINGE[1], z0 + HINGE[2]), (0, HINGE[1] + 0.02, z0 + HINGE[2]), 'root')])
    mb = K.MB()
    groups = {}

    def grp(bone, start):
        groups.setdefault(bone, []).extend(range(start, len(mb.v)))
    glass = 'bottle_brown' if full else 'bottle_brown_light'
    n = len(BOTTLE_PROF) - 1
    s = len(mb.v)
    lathe(mb, [(r, z + z0) for r, z in BOTTLE_PROF], 10,
          lambda i: (C('beer') if full else C('char')) if i == n - 1 else C(glass),
          smooth=lambda i: 2 <= i <= 6, hard={2, 7})
    # Etikett (Papier), Halsstreifen, Goldlinien, Schrift, Logo
    lathe(mb, [(LABEL_R, z0 + 0.092), (LABEL_R, z0 + 0.152)], 18, lambda i: C('paper'), smooth=True)
    lathe(mb, [(0.0177, z0 + 0.201), (0.0168, z0 + 0.215)], 10, lambda i: C('label_red'), smooth=True)
    stripes = [('G', -0.05, 0.0503, 0.05, 0.0525)]
    rects_cyl(mb, stripes, LABEL_R, z0 + 0.0955, {'G': C('label_gold')}, offset=0.0006)
    KK.add_text_cyl(mb, 'WERKSBRÄU', (0, 0), LABEL_R + 0.0002, z0 + 0.1025, 0.0098, C('label_red'))
    rects_cyl(mb, pix_rects(STUMP, 0.0021), LABEL_R, z0 + 0.1225,
              {'L': C('wood_light', 4), 'D': C('wood', 2), 'B': C('wood_dark', 3)}, offset=0.0006)
    # Halsnasen (Drahtlager)
    for sx in (-1, 1):
        KK.box(mb, (sx * 0.0178, 0, z0 + LUG_Z), (0.003, 0.004, 0.004), 'steel', base=5, bevel=0.0)
    grp('root', s)
    # Hebel (Buegel), geschlossen hinten am Hals nach unten
    s = len(mb.v)
    lever = [(0.0185, 0, LUG_Z), (0.0195, -0.010, 0.224), (0.019, -0.019, 0.208), (0.012, -0.0235, 0.201),
             (0.0, -0.0245, 0.200)]
    lever = lever + [(-x, y, z) for x, y, z in reversed(lever[:-1])]
    K.add_tube(mb, [(x, y, z + z0) for x, y, z in lever], [0.0011] * len(lever), 3,
               lambda k, i: C('chrome'), smooth=False)
    grp('bail', s)
    # Keramikkopf mit Gummiring + Drahtbuegel ueber dem Kopf
    s = len(mb.v)
    cap = [(0.0, 0.2478), (0.0155, 0.2478), (0.0158, 0.2505), (0.0152, 0.258), (0.0108, 0.2628), (0.0, 0.2635)]
    lathe(mb, [(r, z + z0) for r, z in cap], 8,
          lambda i: C('coral', 2) if i < 2 else C('white', 4), smooth=lambda i: i >= 2, hard={2})
    wire = [(0.0172, -0.0135, 0.2465), (0.0168, -0.003, 0.2545), (0.0112, 0.0, 0.2640), (0.0, 0.0, 0.2652)]
    wire = wire + [(-x, y, z) for x, y, z in reversed(wire[:-1])]
    K.add_tube(mb, [(x, y, z + z0) for x, y, z in wire], [0.0009] * len(wire), 3, lambda k, i: C('chrome'),
               smooth=False)
    grp('stopper', s)
    name = 'beer_bottle_full' if full else 'beer_bottle_empty'
    obj = KK.build(mb, name + tag)
    skin(obj, arm, groups)
    mouth = KK.empty('mouth' + tag, (0, 0, z0 + 0.248), arm, 'root', size=0.03)
    if arm.animation_data:
        arm.animation_data.action = None
    acts = bottle_actions(arm)
    KK.stash_actions(arm, acts)
    KK.rest_pose(arm)
    return arm, obj, mouth, acts


def bottle_actions(arm):
    def bs(bail, stop, stop_loc=(0, 0, 0)):
        return {'bail': {'rot': (D2R(bail), 0, 0)}, 'stopper': {'rot': (D2R(stop), 0, 0), 'loc': stop_loc}}
    open_keys = [(0, bs(0, 0)), (2, bs(-25, 14)), (5, bs(-118, 95, (0, -0.004, 0.002))),
                 (8, bs(-104, 162, (0, -0.008, -0.002))), (10, bs(-110, 148, (0, -0.008, -0.002))),
                 (12, bs(-108, 152, (0, -0.008, -0.002)))]
    a_open = make_action_sparse(arm, 'open', open_keys, ['bail', 'stopper'])

    def rt(tilt, loc=(0, 0, 0), roll=0.0):
        return {'root': {'rot': (D2R(roll), D2R(tilt), 0), 'loc': loc}}
    drink_keys = [(0, rt(0)), (5, rt(-38)), (9, rt(-70)), (15, rt(-72)), (20, rt(-68)), (25, rt(-15)),
                  (29, rt(0))]
    a_drink = make_action_sparse(arm, 'drink', drink_keys, ['root'])
    set_keys = [(0, rt(-9, (0.0, 0.0, 0.12), 3)), (8, rt(-3, (0.0, 0.0, 0.03), 1)), (12, rt(0, (0, 0, 0.004))),
                (14, rt(1.5, (0, 0, 0))), (16, rt(-0.6, (0, 0, 0))), (18, rt(0))]
    a_set = make_action_sparse(arm, 'set_down', set_keys, ['root'])
    return [a_open, a_drink, a_set]


# ================================================================== BIERKASTEN

OX, OY, H, T = 0.207, 0.168, 0.30, 0.012
FOOT_H, FLOOR_TOP, PITCH = 0.008, 0.020, 0.078
HOLE_Y, HOLE_Z0, HOLE_Z1 = 0.06, H - 0.068, H - 0.030


def bottle_lod_mesh(name):
    mb = K.MB()
    prof = [(0.0, 0.0), (0.0370, 0.0), (0.0375, 0.095), (0.0375, 0.150), (0.0260, 0.184), (0.0155, 0.205),
            (0.0160, 0.240), (0.0120, 0.2625), (0.0, 0.2625)]
    cells = [C('bottle_brown'), C('bottle_brown'), C('paper'), C('bottle_brown'), C('bottle_brown'),
             C('label_red'), C('white', 4), C('white', 5)]
    lathe(mb, prof, 7, lambda i: cells[i], smooth=lambda i: 1 <= i <= 4, hard={6})
    return KK.build(mb, name)


def crate_mesh(name):
    mb = K.MB()
    Y = 'signal'
    zw = (FOOT_H + H) / 2
    hw = H - FOOT_H
    # Langseiten (+-Y), volle Laenge
    for sy in (-1, 1):
        KK.box(mb, (0, sy * (OY - T / 2), zw), (2 * OX, T, hw), Y, bevel=0.2)
    # Stirnseiten (+-X) mit Griffloch
    iy = OY - T
    for sx in (-1, 1):
        x = sx * (OX - T / 2)
        KK.box(mb, (x, 0, (FOOT_H + HOLE_Z0) / 2), (T, 2 * iy, HOLE_Z0 - FOOT_H), Y, bevel=0.2)
        KK.box(mb, (x, 0, (HOLE_Z1 + H) / 2), (T + 0.004, 2 * iy, H - HOLE_Z1), Y, base=4, bevel=0.35)
        for sy in (-1, 1):
            yc = sy * (HOLE_Y + iy) / 2
            KK.box(mb, (x, yc, (HOLE_Z0 + HOLE_Z1) / 2), (T, iy - HOLE_Y, HOLE_Z1 - HOLE_Z0), Y, bevel=0.2)
    # Fussring (aussen 6 mm, z 0..FOOT_H) = Auflage auf dem Rand des unteren Kastens
    for sy in (-1, 1):
        KK.box(mb, (0, sy * (OY - 0.003), FOOT_H / 2), (2 * OX, 0.006, FOOT_H), Y, base=2, bevel=0.0)
    for sx in (-1, 1):
        KK.box(mb, (sx * (OX - 0.003), 0, FOOT_H / 2), (0.006, 2 * OY - 0.012, FOOT_H), Y, base=2, bevel=0.0)
    # Boden
    KK.box(mb, (0, 0, (FOOT_H + FLOOR_TOP) / 2), (2 * (OX - T) + 0.002, 2 * (OY - T) + 0.002, FLOOR_TOP - FOOT_H),
           Y, base=2, bevel=0.0)
    # Innenlippe oben (innere 5 mm der Wand, H .. H+0.006)
    lx, ly = OX - T, OY - T
    for sy in (-1, 1):
        KK.box(mb, (0, sy * (ly + 0.0025), H + 0.003), (2 * (lx + 0.005), 0.005, 0.006), Y, base=4, bevel=0.0)
    for sx in (-1, 1):
        KK.box(mb, (sx * (lx + 0.0025), 0, H + 0.003), (0.005, 2 * ly, 0.006), Y, base=4, bevel=0.0)
    # Aussenbaender oben/unten und senkrechte Rippen
    for z0, z1 in ((H - 0.032, H - 0.002), (FOOT_H + 0.001, FOOT_H + 0.026)):
        zc, zh = (z0 + z1) / 2, z1 - z0
        for sy in (-1, 1):
            KK.box(mb, (0, sy * (OY + 0.0015), zc), (2 * OX + 0.006, 0.003, zh), Y, base=4, bevel=0.3)
        for sx in (-1, 1):
            KK.box(mb, (sx * (OX + 0.0015), 0, zc), (0.003, 2 * OY, zh), Y, base=4, bevel=0.3)
    zr0, zr1 = FOOT_H + 0.026, H - 0.032
    for sy in (-1, 1):
        for xr in (-0.178, 0.178):
            KK.box(mb, (xr, sy * (OY + 0.0012), (zr0 + zr1) / 2), (0.014, 0.0024, zr1 - zr0), Y, base=3, bevel=0.3)
    for sx in (-1, 1):
        for yr in (-0.112, 0.112):
            KK.box(mb, (sx * (OX + 0.0012), yr, (zr0 + HOLE_Z0) / 2), (0.0024, 0.014, HOLE_Z0 - zr0), Y, base=3,
                   bevel=0.3)
    # Fachstege (halbe Hoehe)
    for k in range(1, 5):
        KK.box(mb, (-OX + T + k * PITCH, 0, FLOOR_TOP + 0.065), (0.003, 2 * (OY - T), 0.13), Y, base=2, bevel=0.0)
    for j in range(1, 4):
        KK.box(mb, (0, -OY + T + j * PITCH, FLOOR_TOP + 0.065), (2 * (OX - T), 0.003, 0.13), Y, base=2, bevel=0.0)
    # Konzernlogo + Schrift auf beiden Langseiten
    for side in (1, -1):
        Ms = Matrix.Rotation(0 if side > 0 else math.pi, 4, 'Z') @ Matrix.Translation((0, OY, 0))
        n_out = (Ms.to_3x3() @ Vector((0, 1, 0)))
        cz, rr = 0.192, 0.048
        a = Ms @ Vector((0, 0.0, cz))
        b = Ms @ Vector((0, 0.0032, cz))
        rings = K.add_tube(mb, [a, b], [rr, rr], 18, lambda k, i: C('navy', 2), smooth=False)
        K.add_disc(mb, rings[-1], b, a, [(0.86, C('cream', 5))], C('navy', 3))
        rects_flat(mb, pix_rects(STUMP, 0.0062), Ms @ Matrix.Translation((0, 0.0032, cz - 0.026)),
                   {'L': C('cream', 6), 'D': C('ochre', 3), 'B': C('crate_yellow')}, offset=0.0006)
        KK.add_text_flat(mb, 'WERKSBRÄU', Ms @ Matrix.Translation((0, 0.0, 0.088)), 0.03, C('navy', 3),
                         offset=0.0006)
        KK.add_text_flat(mb, 'TEIL DER FAMILIE', Ms @ Matrix.Translation((0, 0.0, 0.052)), 0.0105, C('navy', 3),
                         offset=0.0006)
        del n_out
    return KK.build(mb, name)


CRATE_HALF = [0, 1, 2, 3, 4, 5, 6, 10, 11, 15]   # welche Faecher im halben Kasten belegt sind


def build_crate(variant, tag='', lod_mesh=None):
    crate = crate_mesh('beer_crate' + tag)
    if lod_mesh is None:
        lod = bottle_lod_mesh('beer_bottle_lod' + tag)
        lod_mesh = lod.data
        bpy.data.objects.remove(lod, do_unlink=True)
    slots = []
    for j in range(4):
        for i in range(5):
            slots.append((-OX + T + PITCH / 2 + i * PITCH, -OY + T + PITCH / 2 + j * PITCH))
    use = list(range(20)) if variant == 'full' else (CRATE_HALF if variant == 'half' else [])
    bottles = []
    for n, si in enumerate(use):
        o = bpy.data.objects.new('bottle_%02d%s' % (n + 1, tag), lod_mesh)
        bpy.context.scene.collection.objects.link(o)
        o.parent = crate
        o.location = (slots[si][0], slots[si][1], FLOOR_TOP)
        o.rotation_euler = (0, 0, D2R((si * 47) % 360))
        bottles.append(o)
    top = KK.empty('place_top' + tag, (0, 0, H), size=0.08)
    top.parent = crate
    bpy.context.view_layer.update()
    return crate, bottles, top


# ================================================================== Export

def run_export():
    out = {}
    hands = os.path.join(ROOT, 'assets', 'models', 'tools', 'hands')
    drinks = os.path.join(ROOT, 'assets', 'models', 'tools', 'drinks')
    props = os.path.join(ROOT, 'assets', 'models', 'props', 'drinks')
    files = []
    # Hand
    KK.clear_scene()
    arm, mesh, grip, acts = build_hand()
    rep = KK.report([mesh], 2500, arm)
    rep.update(normal_check(mesh))
    p = os.path.join(hands, 'hand_right.glb')
    export_glb([arm, mesh, grip], p, True)
    rep['glb'] = glb_info(p)
    out['hand_right'] = rep
    files.append(p)
    # Flaschen
    for full in (True, False):
        KK.clear_scene()
        arm, obj, mouth, acts = build_bottle(full)
        rep = KK.report([obj], 700, arm)
        rep.update(normal_check(obj))
        p = os.path.join(drinks, obj.name + '.glb')
        export_glb([arm, obj, mouth], p, True, keep_constant_bones=False)
        rep['glb'] = glb_info(p)
        out[obj.name] = rep
        files.append(p)
    # Kaesten
    for variant in ('full', 'half', 'empty'):
        KK.clear_scene()
        crate, bottles, top = build_crate(variant)
        rep = KK.report([crate] + bottles, 6000)
        rep.update(normal_check(crate))
        rep['bottle_lod_tris'] = K.tri_count(bottles[0]) if bottles else None
        rep['crate_tris'] = K.tri_count(crate)
        p = os.path.join(props, 'beer_crate_%s.glb' % variant)
        export_glb([crate] + bottles + [top], p, False)
        rep['glb'] = glb_info(p)
        out['beer_crate_' + variant] = rep
        files.append(p)
    for k, v in out.items():
        print('REPORT', k, json.dumps(v))
    return out


# ================================================================== Vorschau

def prev_cigarette(name):
    mb = K.MB()
    r = 0.004
    K.add_tube(mb, [(0, 0, -0.030), (0, 0, -0.006)], [r, r], 8, lambda k, i: C('filter'), smooth=True,
               cap_start_cell=C('filter'))
    K.add_tube(mb, [(0, 0, -0.006), (0, 0, 0.050)], [r, r], 8, lambda k, i: C('paper'), smooth=True)
    K.add_tube(mb, [(0, 0, 0.050), (0, 0, 0.054)], [r, r * 0.9], 8, lambda k, i: C('ash'), smooth=True,
               cap_cell=C('ember', emit=True))
    return KK.build(mb, name)


def prev_shotglass(name):
    mb = K.MB()
    lathe(mb, [(0, -0.030), (0.022, -0.030), (0.025, 0.030), (0.022, 0.030), (0.020, 0.012), (0, 0.012)], 12,
          lambda i: C('schnapps') if i == 4 else C('ice'), smooth=False)
    return KK.build(mb, name)


def import_item(path):
    """Echtes Hand-Objekt (GLB) importieren -> (alle Objekte, [(Wurzelobjekt, Ausgangsmatrix)]).
    Die Wurzeln werden spaeter mit grip @ Ausgangsmatrix auf den Griffpunkt gesetzt."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == 'ARMATURE' and o.animation_data:
            o.animation_data.action = None
            for pb in o.pose.bones:
                pb.location, pb.rotation_quaternion, pb.rotation_euler = (0, 0, 0), (1, 0, 0, 0), (0, 0, 0)
    bpy.context.view_layer.update()
    tops = [(o, o.matrix_world.copy()) for o in new if o.parent is None]
    return new, tops


def place_at(obj, M):
    loc, rot, _ = M.decompose()
    obj.matrix_world = Matrix.Translation(loc) @ rot.to_matrix().to_4x4()


M_FP = Matrix.Translation((0.10, 0.35, -0.075)) @ Matrix.Rotation(D2R(-8), 4, 'Z')


def run_preview():
    os.makedirs(TMP, exist_ok=True)
    KK.clear_scene()
    harm, hmesh, hgrip, hacts = build_hand('_p')
    act = {a.name.split('.')[0]: a for a in hacts}
    b_full, bf_mesh, _, bf_acts = build_bottle(True, '_pf')
    b_empty, be_mesh, _, be_acts = build_bottle(False, '_pe')
    bf_act = {a.name.split('.')[0]: a for a in bf_acts}
    be_act = {a.name.split('.')[0]: a for a in be_acts}
    cig = import_item(os.path.join(ROOT, 'assets', 'models', 'tools', 'smoking', 'cigarette.glb'))
    shot = import_item(os.path.join(ROOT, 'assets', 'models', 'tools', 'drinks', 'shot_glass.glb'))
    flask = import_item(os.path.join(ROOT, 'assets', 'models', 'tools', 'drinks', 'hip_flask.glb'))
    all_prev = [harm, hmesh, b_full, bf_mesh, b_empty, be_mesh] + [o for it in (cig, shot, flask) for o in it[0]]

    def hide_all():
        for o in all_prev:
            o.hide_render = True

    def show(*objs):
        for o in objs:
            o.hide_render = False
    shots = []
    back = TF.build_backdrop()

    def fp_shot(label, pose, frame=6, item=None, bottle=None, bottle_pose=None, hand_extra=None):
        hide_all()
        show(harm, hmesh)
        harm.matrix_world = M_FP @ (hand_extra or Matrix())
        KK.set_pose_from_action(harm, act[pose], frame)
        bpy.context.view_layer.update()
        G = hgrip.matrix_world.copy()
        if item is not None:
            objs, tops = item
            show(*objs)
            for o, M0 in tops:
                o.matrix_world = G @ M0
        if bottle is not None:
            arm_b, mesh_b, acts_b = bottle
            show(arm_b, mesh_b)
            place_at(arm_b, G)
            if bottle_pose:
                KK.set_pose_from_action(arm_b, acts_b[bottle_pose[0]], bottle_pose[1])
            else:
                KK.rest_pose(arm_b)
        bpy.context.view_layer.update()
        t = KK.title(label, (0, 1.2, 0.40), 0.04)
        p = os.path.join(TMP, '_fp_%02d.png' % len(shots))
        TF.fp_render(p)
        KK.remove([t])
        shots.append(p)

    fp_shot('hold_bottle + beer_bottle_full', 'hold_bottle', bottle=(b_full, bf_mesh, bf_act))
    # Trinken: Hand haengt am root-Bone der Flasche (Drehung um grip, -70 Grad um Flaschen-Y)
    Rg = Matrix.Rotation(math.pi / 2, 4, 'Z')
    Rb = Matrix.Rotation(D2R(-70), 4, 'Y')
    fp_shot('drink (Frame 12, offen) - Hand folgt dem root-Bone', 'hold_bottle',
            bottle=(b_full, bf_mesh, bf_act), bottle_pose=('open', 12), hand_extra=Rg @ Rb @ Rg.inverted())
    fp_shot('hold_cigarette', 'hold_cigarette', item=cig)
    fp_shot('hold_glass + shot_glass.glb', 'hold_glass', item=shot)
    fp_shot('hold_glass + hip_flask.glb', 'hold_glass', item=flask)
    fp_shot('idle (Atem-Loop)', 'idle', frame=24)
    KK.remove(back)
    # Hand-Produktansicht mit Flasche (hold_bottle), von rechts hinten oben
    hide_all()
    show(harm, hmesh, b_full, bf_mesh)
    harm.matrix_world = Matrix()
    KK.set_pose_from_action(harm, act['hold_bottle'], 6)
    bpy.context.view_layer.update()
    place_at(b_full, hgrip.matrix_world)
    KK.rest_pose(b_full)
    t = KK.title('hand_right: hold_bottle (Handschuh, Aermel)', (0.05, 0.0, 0.26), 0.022, rot_z=D2R(60))
    p = os.path.join(TMP, '_hand_prod.png')
    KK.render_view((0.06, -0.04, 0.02), 0.62, (1280, 720), p, elev_deg=22, yaw_deg=60)
    KK.remove([t])
    shots.append(p)
    # Flaschen: voll zu, voll offen, leer zu, leer offen
    hide_all()
    b_full2, bf2_mesh, _, bf2_acts = build_bottle(True, '_pf2')
    b_empty2, be2_mesh, _, be2_acts = build_bottle(False, '_pe2')
    all_prev += [b_full2, bf2_mesh, b_empty2, be2_mesh]
    bf2 = {a.name.split('.')[0]: a for a in bf2_acts}
    be2 = {a.name.split('.')[0]: a for a in be2_acts}
    for o, x in ((b_full, 0.15), (b_full2, 0.05), (b_empty, -0.05), (b_empty2, -0.15)):
        o.matrix_world = Matrix.Translation((x, 0, 0))
        KK.rest_pose(o)
    show(b_full, bf_mesh, b_full2, bf2_mesh, b_empty, be_mesh, b_empty2, be2_mesh)
    for o, a in ((b_full2, bf2['open']), (b_empty2, be2['open'])):
        o.animation_data.action = a
        try:
            o.animation_data.action_slot = a.slots[0]
        except Exception:
            pass
    bpy.context.scene.frame_set(12)
    t = KK.title('beer_bottle_full (zu / open)     beer_bottle_empty (zu / open)', (0, 0.0, 0.215), 0.016,
                 rot_z=D2R(180))
    p = os.path.join(TMP, '_bottles.png')
    KK.render_view((0, 0, 0.065), 0.56, (1280, 720), p, elev_deg=10, yaw_deg=180)
    KK.remove([t])
    shots.append(p)
    # Etikett-Nahaufnahme + drink/set_down-Posen
    for o in (b_full2, b_empty2):
        o.animation_data.action = None
    hide_all()
    show(b_full, bf_mesh, b_full2, bf2_mesh, b_empty, be_mesh)
    b_full.matrix_world = Matrix.Translation((0.0, 0, 0))
    b_full2.matrix_world = Matrix.Translation((0.27, 0.0, 0))
    b_empty.matrix_world = Matrix.Translation((-0.15, 0.0, 0))
    KK.rest_pose(b_full)
    KK.set_pose_from_action(b_full2, bf2['drink'], 12)
    KK.set_pose_from_action(b_empty, be_act['set_down'], 4)
    t = KK.title('drink (F12)            Etikett            set_down (F4)', (0.05, 0.0, 0.24), 0.014,
                 rot_z=D2R(180))
    p = os.path.join(TMP, '_label.png')
    KK.render_view((0.06, 0, 0.085), 0.72, (1280, 720), p, elev_deg=6, yaw_deg=180)
    KK.remove([t])
    shots.append(p)
    hide_all()
    # Kaesten: voll, halb, leer, Stapel aus 2, Mensch 1,8 m
    lod = bottle_lod_mesh('prev_lod')
    lm = lod.data
    bpy.data.objects.remove(lod, do_unlink=True)
    crates = []
    for i, (v, x) in enumerate((('full', -1.05), ('half', -0.55), ('empty', -0.05))):
        c, bs, top = build_crate(v, '_c%d' % i, lm)
        c.location = (x, 0, 0)
        crates.append(c)
    c1, _, top1 = build_crate('full', '_s1', lm)
    c1.location = (0.55, 0, 0)
    bpy.context.view_layer.update()
    c2, _, _ = build_crate('full', '_s2', lm)
    c2.matrix_world = top1.matrix_world.copy()   # Stapeln: Ursprung des oberen auf place_top
    hum = KK.human(1.15, 0.1, 0.0)
    ttl = KK.title('beer_crate full / half / empty, Stapel (place_top), Mensch 1,8 m', (0.1, 0.0, 1.95), 0.08,
                   rot_z=D2R(160))
    p = os.path.join(TMP, '_crates.png')
    KK.render_view((0.05, 0.0, 0.95), 3.4, (1280, 720), p, elev_deg=14, yaw_deg=160)
    shots.append(p)
    KK.remove([hum, ttl])
    # Nahaufnahme Stapel + voller Kasten
    for c in crates[1:]:
        c.hide_render = True
        for ch in c.children:
            ch.hide_render = True
    crates[0].location = (0.0, 0, 0)
    bpy.context.view_layer.update()
    p = os.path.join(TMP, '_crate_close.png')
    KK.render_view((0.3, 0.0, 0.3), 1.35, (1280, 720), p, elev_deg=28, yaw_deg=150)
    shots.append(p)
    out = os.path.join(ROOT, 'docs', 'art', 'preview_hand_drinks.png')
    KK.grid_images(shots, out, 2, max_width=2048)
    return out


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    if 'noexport' not in _args:
        run_export()
    if 'nopreview' not in _args:
        print('PREVIEW', run_preview())
    print('DONE')
