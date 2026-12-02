"""Cut All the Trees - Gym-Kit: Betriebs-Fitnessstudio des Konzerns ("Mitarbeiter-Wellbeing-Programm").
Eigene Arbeit, prozedural, CC0.

Aufruf (aus dem Repo-Wurzelverzeichnis, NUR headless):
    blender -b --factory-startup -P scripts/blender/gym_kit.py -- assets/models/gym docs/art [noexport] [nopreview]

Erzeugt in assets/models/gym/ (glTF binary, gemeinsame Palettentextur `build_palette`) + manifest.json:
  gym_hall          Wellblech-Halle 12 x 8 m, offene Tuer, Gummiboden, Spiegelwand (Material "mirror"),
                    Motivationsplakate (nur Formen), Deckenventilator (Action "spin"), Getraenkeautomat mit
                    Bierflaschen, Raucherecke mit Aschenbecher-Staender direkt neben dem Laufband-Platz,
                    Stellplaetze "slot_<geraet>" fuer die Geraete
  gym_hall_far      Fernmodell der Halle (<= 400 Dreiecke)
  gym_bench_press   Hantelbank mit Langhantel (bench_press_down / bench_press_up), Scheiben 5/10/20 kg als
                    eigene Objekte (plate_<kg>kg_l/_r)
  gym_dumbbell_rack Hantelablage mit Kurzhanteln (curl)
  gym_treadmill     Laufband (Band-Material "belt_surface" mit UV-Laufrichtung, belt_run), Display als Form
  gym_pullup_bar    Klimmzugstange mit Tritt
  gym_punching_bag  Boxsack am Staender (swing)
  gym_chop_stump    Holzhack-Trainingsstumpf mit Axt (chop_training) - Trainingsgeraet aus einem gefaellten Baum
Vorschau: docs/art/preview_gym.png (aussen, innen, Grundriss mit col_-Boxen, Fernmodell, alle Geraete).

Konventionen (wie Werk-/Stadt-Kit): Meter, Blender Z-up, Front entlang +Y (in Godot -Z), Ursprung unten
mittig. Bewegte Teile per Bone-Parenting an einer Armatur, Actions als NLA-Strips (glTF-Animationen mit
genau ihrem Namen). Empties:
  use_spot     Spielerposition; lokal +Y (Godot -Z) = Blickrichtung des Spielers
  camera_use   Kamera waehrend der Uebung; lokal +Y (Godot -Z) = Blickrichtung der Kamera
  grip_l/_r    Griffpunkte der Haende, foot_l/_r Fusspunkte (links/rechts aus Sicht des Spielers)
  col_*        Kollisionsquader (Anzeige CUBE): Location = Quadermitte, Scale = halbe Ausdehnung, nur um Z
               gedreht -> WallBoxes.add(pos.x, pos.z, scale.x, scale.z, rotation.y)
Alle Werte stehen zusaetzlich in Godot-Koordinaten (x, y oben, z = -Blender-y) in manifest.json.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

_HERE = os.path.dirname(os.path.abspath(globals().get('__file__', '.')))
ROOT = os.path.abspath(os.path.join(_HERE, '..', '..'))
sys.path.insert(0, _HERE)
sys.path.insert(0, os.path.join(ROOT, 'tools', 'blender'))
import importlib  # noqa: E402

import werk_common as WC  # noqa: E402  (stellt kahl_kit auf die 256er-Bau-Palette um)

importlib.reload(WC)
KK = WC.KK
K = WC.K
C, flat = KK.C, KK.flat

OUT_DIR = os.path.join(ROOT, 'assets', 'models', 'gym')
ART = os.path.join(ROOT, 'docs', 'art')
TMP = os.path.join(ROOT, 'build', 'tmp_gym')
FPS = 24

# Halle
HW, HD = 12.0, 8.0          # Aussenmasse X, Y
X0, X1, Y0, Y1 = -HW / 2, HW / 2, -HD / 2, HD / 2
WT = 0.12                   # Wandstaerke (Wellblech aussen bis Innenverkleidung)
ZE, ZR = 3.2, 4.2           # Traufe, First
SLAB = 0.1                  # Bodenplatte
FLOOR = 0.12                # Oberkante Gummiboden
DOOR = (2.9, 4.1, 2.3)
FAN_Z = ZE - 0.45           # Drehpunkt des Ventilator-Rotors      # Tuer in der Front (y = Y1): x von, x bis, Hoehe ueber Boden

# Stellplaetze der Geraete in der Halle: (x, y, yaw) - yaw dreht die Geraete-Front (+Y)
SLOTS = {
    'slot_treadmill': (4.3, -1.5, math.pi),
    'slot_bench_press': (-1.4, 0.6, 0.0),
    'slot_dumbbell_rack': (-2.4, -3.45, 0.0),
    'slot_pullup_bar': (-4.9, 1.2, -math.pi / 2),
    'slot_punching_bag': (1.4, 1.9, 0.0),
    'slot_chop_stump': (1.3, -1.6, 0.0),
}
ASHTRAY = (5.25, -1.3)      # direkt neben dem Laufband


# ------------------------------------------------------------------ Geometrie-Helfer

def bx(mb, x0, x1, y0, y1, z0, z1, name, base=3, emit=False):
    KK.box(mb, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), name, base,
           bevel=0, emit=emit)


def cbox(mb, center, size, name, base=3, rot=0.0, bevel=0.0, emit=False):
    KK.box(mb, center, size, name, base, bevel=bevel, rot=rot, emit=emit)


def quad(mb, pts, name, base=3, inside=None, emit=False):
    idx = [mb.vert(p) for p in pts]
    mb.face(idx, (0, 0), False, inside=inside)
    mb.f[-1] = (mb.f[-1][0], flat(name, base, emit)(mb.normal(mb.f[-1][0])), False)


def cyl(mb, a, b, r, sides, name, base=3, cap=True, r2=None, cap_name=None):
    WC.cylinder(mb, a, b, r, sides, name, base, cap=cap, r2=r2, cap_name=cap_name)


def beam(mb, a, b, w, d, name, base=3, x_hint=(1, 0, 0)):
    WC.beam(mb, a, b, w, d, name, base, x_hint)


def look_rot(pos, target, up=(0, 0, 1)):
    """Euler, bei dem lokal +Y von pos auf target zeigt (= Godot -Z, Kamera-Blickrichtung)."""
    y = (Vector(target) - Vector(pos)).normalized()
    x = y.cross(Vector(up)).normalized()
    z = x.cross(y)
    return Matrix((x, y, z)).transposed().to_euler()


def yaw_rot(yaw):
    return (0.0, 0.0, yaw)


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def keyed(keys, t):
    """keys: [(t, loc, rot)] -> (loc, rot) mit weicher Interpolation."""
    if t <= keys[0][0]:
        return keys[0][1], keys[0][2]
    for (ta, la, ra), (tb, lb, rb) in zip(keys, keys[1:]):
        if t <= tb:
            s = smooth((t - ta) / max(1e-6, tb - ta))
            return (tuple(a + (b - a) * s for a, b in zip(la, lb)), tuple(a + (b - a) * s for a, b in zip(ra, rb)))
    return keys[-1][1], keys[-1][2]


def mirror_material():
    m = bpy.data.materials.get('mirror')
    if m is not None:
        return m
    m = bpy.data.materials.new('mirror')
    m.diffuse_color = (0.78, 0.87, 0.93, 1.0)
    try:
        m.use_nodes = True
    except Exception:
        pass
    b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value = (0.82, 0.88, 0.92, 1.0)
    b.inputs['Metallic'].default_value = 1.0
    b.inputs['Roughness'].default_value = 0.04
    return m


def mirror_object(name, x0, x1, z0, z1, y):
    """Spiegelflaeche (Material "mirror", UV 0..1 ueber die Flaeche), schaut nach +Y."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([(x0, y, z0), (x0, y, z1), (x1, y, z1), (x1, y, z0)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new(name='UVMap')
    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv = ((co.x - x0) / (x1 - x0), (co.z - z0) / (z1 - z0))
    me.materials.append(mirror_material())
    me.update()
    assert me.polygons[0].normal.y > 0.9
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def wall_basis(side):
    """Aussenwand: (Ursprung aussen, u-Richtung, Aussen-Normale, Laenge)."""
    if side == 'front':
        return Vector((X0, Y1, 0)), Vector((1, 0, 0)), Vector((0, 1, 0)), HW
    if side == 'back':
        return Vector((X1, Y0, 0)), Vector((-1, 0, 0)), Vector((0, -1, 0)), HW
    if side == 'left':
        return Vector((X0, Y0, 0)), Vector((0, 1, 0)), Vector((-1, 0, 0)), HD
    return Vector((X1, Y1, 0)), Vector((0, -1, 0)), Vector((1, 0, 0)), HD


def corrugated_wall(mb, side, z0, z1, openings=(), step=0.15, depth=0.05, name='blech', base=3):
    """Wellblech aussen als Zickzack-Band (nur Aussenseite). openings: [(u0, u1, zt)] = Luecke bis zt."""
    o, u, n, L = wall_basis(side)
    us = [i * step for i in range(int(round(L / step)) + 1)]
    for a, b, _ in openings:
        us += [a, b]
    us = sorted(set(round(v, 4) for v in us))
    inside_dir = -n
    for j in range(len(us) - 1):
        ua, ub = us[j], us[j + 1]
        if ub - ua < 1e-4:
            continue
        za = z0
        mid = (ua + ub) / 2
        for a, b, zt in openings:
            if a < mid < b:
                za = zt
        oa = n * (depth if j % 2 else 0.0)
        ob = n * (depth if (j + 1) % 2 else 0.0)
        pa, pb = o + u * ua + oa, o + u * ub + ob
        quad(mb, [pa + Vector((0, 0, za)), pb + Vector((0, 0, za)), pb + Vector((0, 0, z1)),
                  pa + Vector((0, 0, z1))], name, base if j % 2 == 0 else base - 1,
             inside=o + u * mid + inside_dir * 1.0 + Vector((0, 0, (za + z1) / 2)))


def inner_wall(mb, side, z0, z1, openings=(), split=1.2):
    """Innenverkleidung: unten OSB (wood_light), oben weiss; schaut nach innen."""
    o, u, n, L = wall_basis(side)
    p0 = o - n * WT
    cuts = [0.0, L] + [a for a, _, _ in openings] + [b for _, b, _ in openings]
    cuts = sorted(set(cuts))
    for ua, ub in zip(cuts, cuts[1:]):
        mid = (ua + ub) / 2
        zb = z0
        for a, b, zt in openings:
            if a < mid < b:
                zb = zt
        # Innenwand endet an den Nachbarwaenden (Ecken innen)
        ua2 = max(ua, WT) if ua == 0.0 else ua
        ub2 = min(ub, L - WT) if ub == L else ub
        for za, zc, nm, bs in ((zb, max(zb, split), 'wood_light', 3), (max(zb, split), z1, 'white', 2)):
            if zc - za < 1e-3:
                continue
            pa, pb = p0 + u * ua2, p0 + u * ub2
            quad(mb, [pa + Vector((0, 0, za)), pb + Vector((0, 0, za)), pb + Vector((0, 0, zc)),
                      pa + Vector((0, 0, zc))], nm, bs, inside=p0 + u * mid + n * 1.0 + Vector((0, 0, (za + zc) / 2)))
    # Laibungen der Oeffnungen
    for a, b, zt in openings:
        for uu, s in ((a, 1), (b, -1)):
            pa, pb = o + u * uu + n * 0.06, o + u * uu - n * WT
            quad(mb, [pa + Vector((0, 0, z0)), pb + Vector((0, 0, z0)), pb + Vector((0, 0, zt)),
                      pa + Vector((0, 0, zt))], 'white', 3, inside=o + u * (uu - s * 0.5) + Vector((0, 0, 1)))
        pa, pb = o + u * a + n * 0.06, o + u * b + n * 0.06
        qa, qb = o + u * a - n * WT, o + u * b - n * WT
        quad(mb, [pa + Vector((0, 0, zt)), pb + Vector((0, 0, zt)), qb + Vector((0, 0, zt)), qa + Vector((0, 0, zt))],
             'white', 3, inside=o + u * ((a + b) / 2) + Vector((0, 0, zt + 0.5)))


def wall_box(mb, side, u, z, su, sz, depth_out, depth_in, name, base=3, emit=False):
    """Quader auf einer Wand: u entlang, von depth_out (aussen, +) bis -depth_in (innen)."""
    o, uu, n, _ = wall_basis(side)
    c = o + uu * u + n * ((depth_out - depth_in) / 2) + Vector((0, 0, z))
    th = depth_out + depth_in
    if abs(n.x) > 0.5:
        cbox(mb, c, (th, su, sz), name, base, emit=emit)
    else:
        cbox(mb, c, (su, th, sz), name, base, emit=emit)


def window(mb, side, u, z, w=1.1, h=0.6):
    wall_box(mb, side, u, z, w + 0.12, h + 0.12, 0.09, WT + 0.02, 'white', 4)
    wall_box(mb, side, u, z, w, h, 0.1, WT + 0.03, 'glass')
    wall_box(mb, side, u, z, 0.05, h, 0.12, WT + 0.05, 'white', 5)


def wall_frame(side, u, z, depth):
    """Matrix fuer Formen an einer Wand-Innenseite (Plakate): lokal x = rechts aus Sicht des Betrachters,
    y = Wandnormale nach innen, z = oben; Ursprung auf der Innenflaeche + depth."""
    o, uu, n, _ = wall_basis(side)
    nin = -n
    right = (-nin).cross(Vector((0, 0, 1)))
    p = o + uu * u - n * WT + nin * depth + Vector((0, 0, z))
    M = Matrix((right, nin, Vector((0, 0, 1)))).transposed().to_4x4()
    M.translation = p
    return M


def pbox(mb, M, cx, cz, sx, sz, name, base=3, d=0.012, layer=0, rot=0.0):
    """Flacher Quader auf einem Plakat (cx, cz in Plakat-Koordinaten), layer hebt ihn ab."""
    R = Matrix.Rotation(rot, 4, 'Y')
    Mx = M @ Matrix.Translation((cx, d / 2 + layer * 0.012, cz)) @ R
    KK.box_m(mb, Mx, (sx, d, sz), name, base, bevel=0)


def ptri(mb, M, pts, name, base=3, layer=0, d=0.012):
    y = layer * 0.012
    poly = [M @ Vector((x, y, z)) for x, z in pts]
    ext = (M.to_3x3() @ Vector((0, d, 0)))
    WC.prism(mb, poly, ext, name, base)


def thumbs_up(mb, M, cx, cz, s=1.0, layer=2):
    pbox(mb, M, cx, cz, 0.13 * s, 0.11 * s, 'skin', layer=layer)
    pbox(mb, M, cx - 0.045 * s, cz + 0.095 * s, 0.045 * s, 0.1 * s, 'skin', layer=layer)
    pbox(mb, M, cx + 0.085 * s, cz - 0.01 * s, 0.05 * s, 0.11 * s, 'turq', 2, layer=layer)   # Aermel


def poster(mb, side, u, z, variant):
    """Motivationsplakat ohne Text: 0 = Baum durchgestrichen + Daumen hoch, 1 = Balken steigen + Daumen,
    2 = Baumstumpf mit Stern + Daumen."""
    M = wall_frame(side, u, z, 0.0)
    pbox(mb, M, 0, 0, 0.78, 1.08, 'turq', 3, d=0.015)
    pbox(mb, M, 0, 0.04, 0.66, 0.84, 'cream', 4, layer=1)
    pbox(mb, M, 0, -0.45, 0.66, 0.08, 'navy', 3, layer=1)        # Fussleiste (statt Slogan)
    if variant == 0:
        pbox(mb, M, 0, 0.0, 0.07, 0.22, 'wood_dark', 3, layer=2)
        ptri(mb, M, [(-0.2, 0.08), (0.2, 0.08), (0, 0.42)], 'green', 3, layer=2)
        pbox(mb, M, 0, 0.13, 0.06, 0.66, 'red', layer=3, rot=math.radians(40))
        thumbs_up(mb, M, 0.2, -0.27)
    elif variant == 1:
        for i, h in enumerate((0.16, 0.3, 0.48)):
            pbox(mb, M, -0.2 + i * 0.16, -0.24 + h / 2, 0.11, h, 'signal', 3, layer=2)
        ptri(mb, M, [(0.16, 0.36), (0.3, 0.36), (0.28, 0.48)], 'red', 3, layer=2)
        thumbs_up(mb, M, -0.18, 0.28)
    else:
        pbox(mb, M, 0, -0.14, 0.3, 0.16, 'wood', 3, layer=2)
        pbox(mb, M, 0, -0.05, 0.3, 0.03, 'debarked', 3, layer=3)
        ptri(mb, M, [(-0.1, 0.12), (0.1, 0.12), (0, 0.3)], 'gold', 3, layer=2)
        ptri(mb, M, [(-0.1, 0.24), (0.1, 0.24), (0, 0.06)], 'gold', 3, layer=2)
        thumbs_up(mb, M, 0.2, 0.3, 0.9)


def beer_bottle(mb, x, y, z, s=1.0, sides=6):
    cyl(mb, (x, y, z), (x, y, z + 0.15 * s), 0.032 * s, sides, 'bottle_brown', cap=False)
    cyl(mb, (x, y, z + 0.15 * s), (x, y, z + 0.2 * s), 0.032 * s, sides, 'bottle_brown_light', r2=0.013 * s,
        cap=False)
    cyl(mb, (x, y, z + 0.2 * s), (x, y, z + 0.24 * s), 0.013 * s, sides, 'label_gold', cap=True)


# ------------------------------------------------------------------ Modellbau (Build -> Pruefen -> Export)

def g3(v):
    """Blender -> Godot (x, z, -y)."""
    return [round(v[0], 3), round(v[2], 3), round(-v[1], 3)]


def col_box(name, center, half, yaw=0.0):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'CUBE'
    e.empty_display_size = 1.0
    e.location = Vector(center)
    e.rotation_euler = (0, 0, yaw)
    e.scale = Vector(half)
    bpy.context.scene.collection.objects.link(e)
    return e


def build_model(spec, do_export=True, do_preview=True):
    """spec: name, budget, parts [(name, mb|callable, pivot, bone)], bones [(name, head, parent)],
    empties [(name, loc, bone, rot)], cols [(name, center, half, yaw)], actions {name: (fn, frames, loop)},
    extra (dict fuers Manifest), view (Vorschau)."""
    KK.clear_scene()
    name = spec['name']
    acts_spec = spec.get('actions') or {}
    arm = None
    if acts_spec or spec.get('bones'):
        bones = [('root', (0, 0, 0), (0, 0, 1), None)]
        for bn, head, parent in spec.get('bones', []):
            h = Vector(head)
            bones.append((bn, tuple(h), tuple(h + Vector((0, 0.2, 0))), parent or 'root'))
        arm = KK.make_armature(name + '_rig', bones)
    parts, mbs = [], {}
    for pname, mb, pivot, bone in spec['parts']:
        if callable(mb):
            o = mb()
        else:
            o = WC._build_part(pname, mb, pivot)
            mbs[pname] = mb
        if arm is not None:
            KK.attach(o, arm, bone or 'root')
        parts.append(o)
    empties = []
    for ename, loc, bone, rot in spec.get('empties', []):
        e = KK.empty(ename, loc, arm if (arm and bone) else None, bone if arm else None, rot=rot or (0, 0, 0))
        empties.append(e)
    cols = [col_box(*c) for c in spec.get('cols', [])]
    acts = []
    for aname, (fn, frames, loop) in acts_spec.items():
        keys = [(1 + f, fn(f / frames)) for f in range(frames + 1)]
        acts.append(KK.make_action(arm, aname, keys, linear=True))
    if arm is not None and acts:
        KK.stash_actions(arm, acts)
    if arm is not None:
        KK.rest_pose(arm)
    bpy.context.view_layer.update()
    r = KK.report(parts, spec['budget'], arm)
    r['part_tris'] = {o.name: K.tri_count(o) for o in parts}
    r['checks'] = {o.name: WC.mesh_checks(o, None) for o in parts if o.name in mbs}
    mn, mx = Vector(r['min_xyz']), Vector(r['max_xyz'])
    man = {
        'tris': r['tris'], 'budget': spec['budget'],
        'size': [round(mx.x - mn.x, 2), round(mx.z - mn.z, 2), round(mx.y - mn.y, 2)],
        'aabb_min': [round(mn.x, 2), round(mn.z, 2), round(-mx.y, 2)],
        'aabb_max': [round(mx.x, 2), round(mx.z, 2), round(-mn.y, 2)],
        'origin': 'unten mittig (Boden = y 0)',
        'parts': {o.name: {'tris': K.tri_count(o), 'bone': o.parent_bone or None,
                           'materials': [m.name for m in o.data.materials]} for o in parts},
        'empties': {},
        'col': [],
        'actions': [{'name': a.name, 'frames': int(acts_spec[a.name][1]), 'fps': FPS,
                     'loop': bool(acts_spec[a.name][2])} for a in acts],
    }
    for e in empties:
        mw = e.matrix_world
        fwd = (mw.to_3x3() @ Vector((0, 1, 0))).normalized()
        man['empties'][e.name] = {'pos': g3(mw.translation), 'forward': g3(fwd),
                                  'bone': e.parent_bone or None}
    for c in cols:
        man['col'].append({'name': c.name, 'center': g3(c.location),
                           'half': [round(c.scale.x, 3), round(c.scale.z, 3), round(c.scale.y, 3)],
                           'yaw': round(c.rotation_euler.z, 4)})
    man.update(spec.get('extra', {}))
    if do_export:
        os.makedirs(OUT_DIR, exist_ok=True)
        path = os.path.join(OUT_DIR, name + '.glb')
        objs = ([arm] if arm else []) + parts + empties + cols
        KK.export(objs, path, animations=bool(acts))
        r['glb'] = KK.verify_glb(path)
        r['glb'].pop('nodes', None)
        r['glb_bytes'] = os.path.getsize(path)
    if do_preview and spec.get('view') is not None:
        r['preview'] = render_model(spec, arm, empties, r)
    print('REPORT', name, json.dumps({k: v for k, v in r.items() if k != 'parts'}))
    return r, man


def _markers(empties, size):
    out = []
    for e in empties:
        mb = K.MB()
        K.add_shape(mb, K.OCTA, e.matrix_world.translation, (size,) * 3, None, lambda nn: (0, 0), smooth=False)
        me = bpy.data.meshes.new('prev_mark')
        me.from_pydata([tuple(v) for v in mb.v], [], [f[0] for f in mb.f])
        ob = bpy.data.objects.new('prev_mark', me)
        me.materials.append(KK._plain_mat('prev_mark_mat', (1.0, 0.1, 0.6)))
        bpy.context.scene.collection.objects.link(ob)
        out.append(ob)
    return out


def render_model(spec, arm, empties, r):
    os.makedirs(TMP, exist_ok=True)
    v = spec['view']
    mn, mx = Vector(r['min_xyz']), Vector(r['max_xyz'])
    ctr = (mn + mx) / 2
    width = v.get('width', max(mx.x - mn.x, mx.y - mn.y, (mx.z - mn.z) * 1.2) * 1.6)
    center = v.get('center', tuple(ctr))
    helpers = []
    if v.get('human'):
        helpers.append(KK.human(v['human'][0], v['human'][1], 0.0))
    act = v.get('action')
    if arm is not None and act:
        KK.set_pose_from_action(arm, bpy.data.actions[act], v.get('frame', 13))
    bpy.context.view_layer.update()
    if v.get('markers', True):
        helpers += _markers(empties, max(0.02, width * 0.008))
    label = '%s  (%d tris)%s' % (spec['name'], r['tris'], ('  ' + act) if act else '')
    t = KK.title(label, (center[0], center[1], center[2] + width * 0.34), width * 0.032,
                 rot_z=math.radians(v.get('yaw', 145)))
    out = os.path.join(TMP, 'p_%s.png' % spec['name'])
    try:
        bpy.context.scene.display.shading.show_backface_culling = True
    except Exception:
        pass
    KK.render_view(center, width, (800, 640), out, elev_deg=v.get('elev', 24), yaw_deg=v.get('yaw', 145))
    KK.remove(helpers + [t])
    if arm is not None:
        KK.rest_pose(arm)
    return out


# ------------------------------------------------------------------ Halle

def hall_parts():
    mb = K.MB()          # Hauptteil: Boden, Rueck-/Seitenwaende, Ausstattung
    front = K.MB()       # Frontwand mit Tuer (eigenes Objekt, im Spiel ausblendbar)
    roof = K.MB()        # Dach (eigenes Objekt, im Spiel ausblendbar)
    # Bodenplatte + Gummiboden + Stufe vor der Tuer
    bx(mb, X0 - 0.15, X1 + 0.15, Y0 - 0.15, Y1 + 0.15, 0, SLAB, 'concrete', 3)
    bx(mb, X0 + WT, X1 - WT, Y0 + WT, Y1 - WT, SLAB, FLOOR, 'rubber')
    for x in (-3.0, 0.0, 3.0):   # Stossfugen der Gummimatten
        bx(mb, x - 0.012, x + 0.012, Y0 + WT, Y1 - WT, FLOOR, FLOOR + 0.002, 'char_grey')
    bx(mb, DOOR[0] - 0.3, DOOR[1] + 0.3, Y1, Y1 + 0.7, 0, SLAB, 'concrete', 4)
    # Waende: Rueckseite + Seiten (Wellblech bis Traufe, Giebel glatt), Front eigenes Objekt
    for side in ('back', 'left', 'right'):
        corrugated_wall(mb, side, 0.0, ZE)
        inner_wall(mb, side, FLOOR, ZE)
    door_open = [(DOOR[0] - X0, DOOR[1] - X0, FLOOR + DOOR[2])]
    corrugated_wall(front, 'front', 0.0, ZE, door_open)
    inner_wall(front, 'front', FLOOR, ZE, door_open)
    # Giebeldreiecke (x = +-6): aussen blech, innen weiss
    for sx in (-1, 1):
        xo, xi = sx * (HW / 2), sx * (HW / 2 - WT)
        quad(mb, [(xo, Y0, ZE), (xo, Y1, ZE), (xo, 0, ZR)], 'blech', 2, inside=(0, 0, ZE + 0.3))
        quad(mb, [(xi, Y0 + WT, ZE), (xi, Y1 - WT, ZE), (xi, 0, ZR - 0.1)], 'white', 2,
             inside=(sx * 10, 0, ZE + 0.3))
        for y in (-2.0, 0.0, 2.0):   # Rippen am Giebel
            zt = ZR - (ZR - ZE) * abs(y) / (HD / 2) - 0.08
            bx(mb, xo - 0.03, xo + 0.03, y - 0.04, y + 0.04, ZE, zt, 'blech', 4)
    # Wandecken + Sockel + Traufenblech (orange Kante wie Konzern-CI)
    for x in (X0, X1):
        for y in (Y0, Y1):
            bx(mb, x - 0.07, x + 0.07, y - 0.07, y + 0.07, 0, ZE + 0.05, 'white', 4)
    bx(mb, X0, X1, Y0 - 0.06, Y0, 0.0, 0.25, 'concrete', 2)            # Sockel
    bx(front, X0, DOOR[0], Y1, Y1 + 0.06, 0.0, 0.25, 'concrete', 2)
    bx(front, DOOR[1], X1, Y1, Y1 + 0.06, 0.0, 0.25, 'concrete', 2)
    # Fenster (Oberlichter) hinten und vorn
    for u in (3.0, 6.0, 9.0):
        window(mb, 'back', u, 2.65, 1.2, 0.55)
    for u in (3.0, 6.0):
        window(front, 'front', u, 2.0, 1.2, 0.8)
    # Tuer: Zarge, Tuerblatt um 180 Grad aufgeklappt an der Aussenwand, Vordach, Schild (Piktogramm)
    dx0, dx1, dh = DOOR
    for x in (dx0 - 0.04, dx1 + 0.04):
        bx(front, x - 0.05, x + 0.05, Y1 - WT - 0.01, Y1 + 0.08, 0.0, FLOOR + dh + 0.05, 'orange', 3)
    bx(front, dx0 - 0.09, dx1 + 0.09, Y1 - WT - 0.01, Y1 + 0.08, FLOOR + dh, FLOOR + dh + 0.1, 'orange', 3)
    bx(front, dx1 + 0.1, dx1 + 0.1 + (dx1 - dx0) - 0.04, Y1 + 0.08, Y1 + 0.13, FLOOR + 0.02, FLOOR + dh - 0.02,
       'orange', 4)
    bx(front, dx1 + 0.98, dx1 + 1.06, Y1 + 0.13, Y1 + 0.17, FLOOR + 1.0, FLOOR + 1.08, 'chrome')
    cz = FLOOR + dh + 0.28
    M = Matrix.Translation(((dx0 + dx1) / 2, Y1 + 0.5, cz)) @ Matrix.Rotation(math.radians(-10), 4, 'X')
    KK.box_m(front, M, (dx1 - dx0 + 0.9, 1.0, 0.06), 'orange', 3, bevel=0)
    for x in (dx0 - 0.3, dx1 + 0.3):
        beam(front, (x, Y1 + 0.05, cz + 0.32), (x, Y1 + 0.9, cz + 0.05), 0.04, 0.04, 'steel', 3)
    # Schild links der Tuer: Hantel-Piktogramm (keine Schrift)
    sy = Y1 + 0.07
    xc, zc = 1.85, 1.95
    bx(front, xc - 0.65, xc + 0.65, Y1 + 0.03, sy, zc - 0.32, zc + 0.32, 'white', 4)
    bx(front, xc - 0.65, xc + 0.65, Y1 + 0.03, sy + 0.01, zc - 0.32, zc - 0.26, 'turq', 3)
    bx(front, xc - 0.36, xc + 0.36, sy, sy + 0.03, zc - 0.02, zc + 0.02, 'navy')
    for s in (-1, 1):
        bx(front, xc + s * 0.24 - 0.045, xc + s * 0.24 + 0.045, sy, sy + 0.035, zc - 0.15, zc + 0.15, 'navy')
        bx(front, xc + s * 0.34 - 0.03, xc + s * 0.34 + 0.03, sy, sy + 0.035, zc - 0.1, zc + 0.1, 'navy')
    # Dach: zwei Wellblech-Platten mit Rippen
    ov, th = 0.35, 0.08
    a = math.atan2(ZR - ZE, HD / 2)
    for s in (-1, 1):
        e = (s * (HD / 2 + ov), ZE - (ZR - ZE) * ov / (HD / 2))
        rr = (0.0, ZR)
        mid = ((e[0] + rr[0]) / 2, (e[1] + rr[1]) / 2)
        L = math.hypot(e[0] - rr[0], e[1] - rr[1]) + 0.04
        Mr = Matrix.Translation((0, mid[0], mid[1])) @ Matrix.Rotation(-s * a, 4, 'X')
        KK.box_m(roof, Mr, (HW + 2 * ov, L, th), 'blech_dark', 3, bevel=0, offset=(0, 0, th / 2))
        n = 13
        for i in range(n):
            x = X0 - ov + 0.2 + (HW + 2 * ov - 0.4) * i / (n - 1)
            KK.box_m(roof, Mr, (0.07, L, 0.05), 'blech', 3, bevel=0, offset=(x, 0, th + 0.02))
        # Traufkante
        KK.box_m(roof, Mr, (HW + 2 * ov, 0.08, 0.14), 'orange', 3, bevel=0, offset=(0, s * (L / 2 - 0.04), 0.05))
    KK.box(roof, (0, 0, ZR + th + 0.05), (HW + 2 * ov + 0.04, 0.3, 0.12), 'blech', 2, bevel=0)
    # Tragwerk innen: Binder + Firstpfette, Leuchten
    for x in (-4.0, 0.0, 4.0):
        bx(mb, x - 0.06, x + 0.06, Y0 + WT, Y1 - WT, ZE - 0.16, ZE, 'steel', 3)
        bx(mb, x - 0.05, x + 0.05, -0.05, 0.05, ZE, ZR - 0.05, 'steel', 3)
    bx(mb, X0 + WT, X1 - WT, -0.07, 0.07, ZR - 0.2, ZR - 0.06, 'steel', 2)
    for x in (-4.0, 4.0):
        for y in (-2.0, 2.0):
            bx(mb, x - 0.01, x + 0.01, y - 0.01, y + 0.01, ZE - 0.5, ZE - 0.16, 'steel', 2)
            bx(mb, x - 0.7, x + 0.7, y - 0.12, y + 0.12, ZE - 0.6, ZE - 0.5, 'white', 4)
            bx(mb, x - 0.65, x + 0.65, y - 0.07, y + 0.07, ZE - 0.63, ZE - 0.6, 'light', emit=True)
    # Deckenventilator: Stange + Motor statisch, Rotor an Bone "fan"
    fz = FAN_Z
    cyl(mb, (0, 0, ZR - 0.2), (0, 0, fz + 0.12), 0.025, 6, 'chrome', cap=False)
    cyl(mb, (0, 0, fz + 0.02), (0, 0, fz + 0.14), 0.13, 8, 'white', 4)
    rot = K.MB()
    cyl(rot, (0, 0, fz - 0.06), (0, 0, fz + 0.02), 0.09, 8, 'white', 3)
    for i in range(4):
        ang = i * math.pi / 2
        c = Vector((math.cos(ang) * 0.42, math.sin(ang) * 0.42, fz - 0.02))
        Mb = Matrix.Translation(c) @ Matrix.Rotation(ang, 4, 'Z') @ Matrix.Rotation(math.radians(10), 4, 'X')
        KK.box_m(rot, Mb, (0.62, 0.14, 0.015), 'wood', 3, bevel=0)
    # Spiegelwand: Rahmen (Spiegel = eigenes Objekt)
    mx0, mx1, mz0, mz1 = -5.6, 0.4, FLOOR + 0.35, FLOOR + 2.15
    yi = Y0 + WT
    bx(mb, mx0 - 0.05, mx1 + 0.05, yi, yi + 0.02, mz0 - 0.05, mz1 + 0.05, 'chrome')
    bx(mb, mx0 - 0.05, mx1 + 0.05, yi, yi + 0.08, mz0 - 0.08, mz0 - 0.04, 'chrome', 4)   # Ablage
    # Plakate
    poster(mb, 'right', HD / 2 - 1.0, FLOOR + 1.65, 0)   # u entlang rechter Wand von +Y nach -Y
    poster(mb, 'right', HD / 2 - 2.6, FLOOR + 1.65, 1)
    poster(mb, 'left', HD / 2 - 1.6, FLOOR + 1.65, 2)       # u entlang linker Wand von -Y: y = -1.6
    # Getraenkeautomat (links vorn, Front nach +X): Bier statt Wasser
    vx, vy = X0 + WT + 0.4, 3.0
    vz = FLOOR
    bx(mb, vx - 0.38, vx + 0.38, vy - 0.45, vy + 0.45, vz, vz + 1.95, 'container_red')
    bx(mb, vx + 0.38, vx + 0.4, vy - 0.4, vy + 0.15, vz + 0.55, vz + 1.75, 'glass')
    bx(mb, vx + 0.38, vx + 0.41, vy - 0.42, vy + 0.17, vz + 1.75, vz + 1.79, 'white', 4)
    bx(mb, vx + 0.38, vx + 0.41, vy - 0.42, vy + 0.17, vz + 0.51, vz + 0.55, 'white', 4)
    bx(mb, vx + 0.38, vx + 0.4, vy - 0.42, vy + 0.42, vz + 1.82, vz + 1.92, 'light', emit=True)   # Leuchtband
    for k, zz in enumerate((0.62, 0.98, 1.34)):
        bx(mb, vx - 0.3, vx + 0.36, vy - 0.4, vy + 0.15, vz + zz - 0.02, vz + zz, 'chrome', 3)
        for j in range(4):
            beer_bottle(mb, vx + 0.22, vy - 0.33 + j * 0.135, vz + zz, s=1.1)
    bx(mb, vx + 0.38, vx + 0.41, vy + 0.22, vy + 0.38, vz + 1.0, vz + 1.45, 'navy')    # Tastenfeld
    for j in range(3):
        bx(mb, vx + 0.41, vx + 0.43, vy + 0.25 + j * 0.045, vy + 0.28 + j * 0.045, vz + 1.3, vz + 1.33, 'signal', 4)
    bx(mb, vx + 0.41, vx + 0.43, vy + 0.27, vy + 0.33, vz + 1.12, vz + 1.18, 'lcd', emit=True)
    bx(mb, vx + 0.36, vx + 0.41, vy - 0.35, vy + 0.1, vz + 0.18, vz + 0.36, 'black')          # Ausgabe
    # Raucherecke neben dem Laufband: Aschenbecher-Staender + Bodenmarkierung
    ax_, ay_ = ASHTRAY
    for (x0, x1, y0, y1) in ((4.8, 5.75, -1.9, -1.86), (4.8, 5.75, -0.74, -0.7), (4.8, 4.84, -1.9, -0.7),
                             (5.71, 5.75, -1.9, -0.7)):
        bx(mb, x0, x1, y0, y1, FLOOR, FLOOR + 0.004, 'signal', 4)
    cyl(mb, (ax_, ay_, FLOOR), (ax_, ay_, FLOOR + 0.04), 0.2, 8, 'steel', 2)
    cyl(mb, (ax_, ay_, FLOOR + 0.04), (ax_, ay_, FLOOR + 0.92), 0.03, 6, 'chrome', cap=False)
    cyl(mb, (ax_, ay_, FLOOR + 0.92), (ax_, ay_, FLOOR + 1.02), 0.13, 8, 'steel', 3, r2=0.16)
    cyl(mb, (ax_, ay_, FLOOR + 1.0), (ax_, ay_, FLOOR + 1.025), 0.14, 8, 'ash', 3)
    for i, ang in enumerate((0.3, 1.9, 3.4, 4.6)):
        c = Vector((ax_ + math.cos(ang) * 0.07, ay_ + math.sin(ang) * 0.07, FLOOR + 1.035))
        cbox(mb, c, (0.06, 0.012, 0.012), 'filter' if i % 2 else 'paper', rot=ang + 0.6)
    # Wandhaken mit Handtuch neben dem Laufband (Schweiss trifft Rauch)
    bx(mb, X1 - WT - 0.03, X1 - WT, -2.7, -2.2, FLOOR + 1.3, FLOOR + 1.9, 'white', 5)
    return mb, front, roof, rot


def spec_hall():
    mb, front, roof, rot = hall_parts()
    yi = Y0 + WT + 0.005
    empties = [(n, (x, y, FLOOR), None, yaw_rot(yaw)) for n, (x, y, yaw) in SLOTS.items()]
    empties += [
        ('door_open', ((DOOR[0] + DOOR[1]) / 2, Y1 - WT / 2, FLOOR), None, yaw_rot(math.pi)),
        ('spawn_inside', ((DOOR[0] + DOOR[1]) / 2, Y1 - 1.0, FLOOR), None, yaw_rot(math.pi)),
        ('vending_use', (X0 + WT + 1.2, 3.0, FLOOR), None, yaw_rot(math.pi / 2)),
        ('vending_out', (X0 + WT + 0.78, 2.88, FLOOR + 0.27), None, None),
        ('ashtray_use', (ASHTRAY[0] - 0.5, ASHTRAY[1], FLOOR), None, yaw_rot(-math.pi / 2)),
        ('ashtray_top', (ASHTRAY[0], ASHTRAY[1], FLOOR + 1.03), None, None),
        ('fan_center', (0, 0, FAN_Z), None, None),
    ]
    t = 0.1
    cols = [
        ('col_wall_back', (0, Y0 + WT / 2, ZE / 2), (HW / 2, WT / 2 + t, ZE / 2), 0.0),
        ('col_wall_left', (X0 + WT / 2, 0, ZE / 2), (WT / 2 + t, HD / 2, ZE / 2), 0.0),
        ('col_wall_right', (X1 - WT / 2, 0, ZE / 2), (WT / 2 + t, HD / 2, ZE / 2), 0.0),
        ('col_wall_front_l', ((X0 + DOOR[0]) / 2, Y1 - WT / 2, ZE / 2), ((DOOR[0] - X0) / 2, WT / 2 + t, ZE / 2), 0.0),
        ('col_wall_front_r', ((DOOR[1] + X1) / 2, Y1 - WT / 2, ZE / 2), ((X1 - DOOR[1]) / 2, WT / 2 + t, ZE / 2),
         0.0),
        ('col_vending', (X0 + WT + 0.4, 3.0, FLOOR + 0.98), (0.42, 0.47, 0.98), 0.0),
        ('col_ashtray', (ASHTRAY[0], ASHTRAY[1], FLOOR + 0.5), (0.2, 0.2, 0.5), 0.0),
    ]
    mirror = (lambda: mirror_object('gym_hall_mirror', -5.6, 0.4, FLOOR + 0.35, FLOOR + 2.15, yi))
    walk = [{'name': 'floor', 'center': g3(((X0 + X1) / 2, (Y0 + Y1) / 2, FLOOR)),
             'half': [HW / 2 - WT, HD / 2 - WT], 'yaw': 0.0, 'y0': FLOOR, 'y1': FLOOR},
            {'name': 'door_step', 'center': g3(((DOOR[0] + DOOR[1]) / 2, Y1 + 0.35, SLAB)),
             'half': [(DOOR[1] - DOOR[0]) / 2 + 0.3, 0.35], 'yaw': 0.0, 'y0': SLAB, 'y1': FLOOR}]
    return {
        'name': 'gym_hall', 'budget': 4000,
        'bones': [('fan', (0, 0, FAN_Z), None)],
        'parts': [('gym_hall', mb, None, 'root'), ('gym_hall_front', front, None, 'root'),
                  ('gym_hall_roof', roof, None, 'root'), ('gym_hall_mirror', mirror, None, 'root'),
                  ('fan_rotor', rot, (0, 0, FAN_Z), 'fan')],
        'empties': empties, 'cols': cols,
        'actions': {'spin': (lambda t: {'fan': {'rot': (0, 0, 2 * math.pi * t)}}, 24, True)},
        'extra': {
            'walk': walk,
            'doors': [{'name': 'door_open', 'center': g3(((DOOR[0] + DOOR[1]) / 2, Y1 - WT / 2, FLOOR + DOOR[2] / 2)),
                       'width': round(DOOR[1] - DOOR[0], 2), 'height': DOOR[2], 'open': True}],
            'notes': ('Halle 12 x 8 m, Boden (Gummi) bei y 0.12. Objekte gym_hall_front (Frontwand mit Tuer) und '
                      'gym_hall_roof (Dach) sind getrennt, damit sie bei Innenkamera ausgeblendet werden koennen. '
                      'slot_* = Stellplaetze der Geraete-GLBs (Geraet mit Ursprung auf das Empty, Drehung uebernehmen). '
                      'Spiegel: eigenes Objekt gym_hall_mirror mit Material "mirror" (metallic 1, roughness 0.04), '
                      'UV 0..1 ueber die Flaeche - im Spiel z.B. durch eine Reflexion ersetzen. '
                      'Getraenkeautomat: nur Bier. Raucherecke direkt neben slot_treadmill (gelbe Bodenmarkierung).'),
        },
        'view': None,
    }


def spec_hall_far():
    mb = K.MB()
    bx(mb, X0, X1, Y0, Y1, 0, ZE, 'blech', 3)
    for sx in (-1, 1):
        x = sx * HW / 2
        quad(mb, [(x, Y0, ZE), (x, Y1, ZE), (x, 0, ZR)], 'blech', 2, inside=(0, 0, ZE + 0.3))
    a = math.atan2(ZR - ZE, HD / 2)
    ov, th = 0.35, 0.08
    for s in (-1, 1):
        e = (s * (HD / 2 + ov), ZE - (ZR - ZE) * ov / (HD / 2))
        mid = (e[0] / 2, (e[1] + ZR) / 2)
        L = math.hypot(e[0], e[1] - ZR) + 0.04
        Mr = Matrix.Translation((0, mid[0], mid[1])) @ Matrix.Rotation(-s * a, 4, 'X')
        KK.box_m(mb, Mr, (HW + 2 * ov, L, th), 'blech_dark', 3, bevel=0, offset=(0, 0, th / 2))
        for i in range(5):
            x = X0 + 1.0 + (HW - 2.0) * i / 4
            KK.box_m(mb, Mr, (0.1, L, 0.05), 'blech', 3, bevel=0, offset=(x, 0, th + 0.02))
        KK.box_m(mb, Mr, (HW + 2 * ov, 0.08, 0.14), 'orange', 3, bevel=0, offset=(0, s * (L / 2 - 0.04), 0.05))
    bx(mb, DOOR[0], DOOR[1], Y1, Y1 + 0.03, FLOOR, FLOOR + DOOR[2], 'black')
    bx(mb, DOOR[1] + 0.1, DOOR[1] + 1.26, Y1, Y1 + 0.05, FLOOR, FLOOR + DOOR[2], 'orange', 4)
    bx(mb, DOOR[0] - 0.5, DOOR[1] + 0.5, Y1, Y1 + 0.05, FLOOR + DOOR[2] + 0.6, FLOOR + DOOR[2] + 1.2, 'white', 4)
    for u in (-3.0, 0.0):
        bx(mb, u - 0.6, u + 0.6, Y1, Y1 + 0.03, 1.6, 2.4, 'glass')
    for u in (-3.0, 0.0, 3.0):
        bx(mb, u - 0.6, u + 0.6, Y0 - 0.03, Y0, 2.38, 2.92, 'glass')
    bx(mb, X0 - 0.15, X1 + 0.15, Y0 - 0.15, Y1 + 0.15, 0, SLAB, 'concrete', 3)
    return {'name': 'gym_hall_far', 'budget': 400, 'parts': [('gym_hall_far', mb, None, None)],
            'extra': {'notes': 'Fernmodell von gym_hall (gleicher Ursprung, gleiche Masse).'},
            'view': {'center': (0, 0, 1.6), 'width': 17.5, 'elev': 22, 'yaw': 145, 'markers': False}}


# ------------------------------------------------------------------ Geraete

def spec_bench_press():
    mb = K.MB()
    # Bank (laeuft entlang Y, Kopfende mit Ablage bei +Y)
    bx(mb, -0.04, 0.04, -0.78, 0.3, 0.0, 0.07, 'steel', 3)
    for y in (-0.72, 0.24):
        bx(mb, -0.25, 0.25, y - 0.04, y + 0.04, 0.0, 0.05, 'steel', 2)
        bx(mb, -0.03, 0.03, y - 0.03, y + 0.03, 0.05, 0.38, 'steel', 3)
    cbox(mb, (0, -0.22, 0.43), (0.3, 1.18, 0.1), 'navy', 3, bevel=0.3)
    # Ablage-Pfosten mit J-Haken
    for s in (-1, 1):
        x = s * 0.52
        bx(mb, x - 0.035, x + 0.035, 0.39, 0.46, 0.0, 1.26, 'signal', 3)
        bx(mb, x - 0.04, x + 0.04, 0.1, 0.75, 0.0, 0.06, 'steel', 2)
        bx(mb, x - 0.03, x + 0.03, 0.3, 0.39, 1.02, 1.06, 'steel', 4)
        bx(mb, x - 0.03, x + 0.03, 0.3, 0.33, 1.06, 1.12, 'steel', 4)
        bx(mb, x - 0.04, x + 0.04, 0.38, 0.47, 1.26, 1.29, 'black')
    bx(mb, -0.52, 0.52, 0.4, 0.45, 0.06, 0.12, 'steel', 3)
    bx(mb, -0.52, 0.52, 0.4, 0.45, 1.2, 1.25, 'steel', 3)
    # Langhantel an Bone "bar" (Ruhe = in der Ablage)
    by, bz = 0.35, 1.09
    bar = K.MB()
    cyl(bar, (-1.0, by, bz), (1.0, by, bz), 0.015, 8, 'chrome', cap=True)
    for s in (-1, 1):
        cyl(bar, (s * 0.6, by, bz), (s * 1.0, by, bz), 0.027, 8, 'chrome', 4, cap=True)
        cyl(bar, (s * 0.6, by, bz), (s * 0.63, by, bz), 0.045, 8, 'steel', 3, cap=True)
        for x in (0.12, 0.3):
            cyl(bar, (s * (x - 0.05), by, bz), (s * (x + 0.05), by, bz), 0.018, 8, 'char_grey', cap=False)
    # Gewichtsscheiben als eigene Objekte (am Bone "bar"), aussen kleiner werdend
    plates = []
    pdef = [('20kg', 0.225, 0.05, 'blue'), ('10kg', 0.17, 0.04, 'green'), ('5kg', 0.12, 0.03, 'red')]
    for side, s in (('l', 1), ('r', -1)):      # liegend, Kopf +Y: linke Hand bei +X
        x = 0.635
        for tag, rad, th, col in pdef:
            pm = K.MB()
            cyl(pm, (s * x, by, bz), (s * (x + th), by, bz), rad, 12, col, 3, cap=True)
            cyl(pm, (s * (x - 0.004), by, bz), (s * (x + th + 0.004), by, bz), 0.05, 8, 'chrome', 3, cap=True)
            plates.append(('plate_%s_%s' % (tag, side), pm, (s * (x + th / 2), by, bz), 'bar'))
            x += th + 0.004
    lift, chest = (0, 0, 0), (0, -0.23, -0.4)

    def down(t):
        s = smooth(t)
        return {'bar': {'loc': tuple(a + (b - a) * s for a, b in zip(lift, chest))}}

    def up(t):
        s = smooth(t)
        return {'bar': {'loc': tuple(a + (b - a) * s for a, b in zip(chest, lift))}}
    empties = [
        ('use_spot', (0, -0.3, 0.48), None, yaw_rot(0.0)),
        ('camera_use', (0.95, -1.1, 1.6), None, look_rot((0.95, -1.1, 1.6), (0, 0.1, 0.85))),
        ('grip_l', (0.28, by, bz), 'bar', None),
        ('grip_r', (-0.28, by, bz), 'bar', None),
        ('foot_l', (0.3, -0.68, 0.0), None, None),
        ('foot_r', (-0.3, -0.68, 0.0), None, None),
        ('sleeve_l', (1.0, by, bz), 'bar', None),
        ('sleeve_r', (-1.0, by, bz), 'bar', None),
    ]
    return {
        'name': 'gym_bench_press', 'budget': 1500,
        'bones': [('bar', (0, by, bz), None)],
        'parts': [('gym_bench_press', mb, None, 'root'), ('barbell', bar, (0, by, bz), 'bar')] + plates,
        'empties': empties,
        'cols': [('col_bench', (0, -0.18, 0.6), (0.62, 0.62, 0.6), 0.0)],
        'actions': {'bench_press_down': (down, 24, False), 'bench_press_up': (up, 24, False)},
        'extra': {'notes': ('Spieler liegt auf der Bank (use_spot, Kopf Richtung Front/+Y Blender). '
                            'bench_press_down: Stange aus der Ablage zur Brust, bench_press_up: zurueck in die Ablage '
                            '(Ruhepose = Ablage). Scheiben plate_<kg>_l/_r sind eigene Mesh-Objekte am Bone "bar" '
                            '(einzeln ein-/ausblendbar; innen 20 kg, dann 10 kg, aussen 5 kg). Stange 20 kg.'),
                  'plates_kg': {'plate_20kg': 20, 'plate_10kg': 10, 'plate_5kg': 5}, 'bar_kg': 20},
        'view': {'width': 3.6, 'center': (0, -0.1, 0.75), 'action': 'bench_press_down', 'frame': 13},
    }


def dumbbell(mb, c, axis, hr, hl, gl, col):
    c = Vector(c)
    ax = Vector(axis).normalized()
    cyl(mb, c - ax * (gl / 2 + 0.01), c + ax * (gl / 2 + 0.01), 0.016, 6, 'chrome', cap=False)
    for s in (-1, 1):
        a = c + ax * s * gl / 2
        cyl(mb, a, a + ax * s * hl, hr, 6, col, 3, cap=True)


def spec_dumbbell_rack():
    mb = K.MB()
    W = 1.6
    for s in (-1, 1):
        x = s * (W / 2 - 0.04)
        beam(mb, (x, -0.25, 0.0), (x, -0.1, 0.9), 0.06, 0.06, 'signal', 3)
        beam(mb, (x, 0.25, 0.0), (x, 0.05, 0.5), 0.06, 0.06, 'signal', 3)
        bx(mb, x - 0.04, x + 0.04, -0.3, 0.3, 0.0, 0.05, 'steel', 2)
    tiers = [(0.08, 0.48), (-0.13, 0.86)]      # (y, z) der Ablageschienen
    for y, z in tiers:
        for dy in (-0.09, 0.09):
            beam(mb, (-W / 2, y + dy, z), (W / 2, y + dy, z), 0.04, 0.03, 'steel', 3, x_hint=(0, 1, 0))
    # untere Reihe: 5 schwere, obere Reihe: 4 + das Uebungspaar (Mitte)
    lower = [(-0.64, 0.085), (-0.32, 0.08), (0.0, 0.075), (0.32, 0.07), (0.64, 0.065)]
    for x, hr in lower:
        dumbbell(mb, (x, tiers[0][0], tiers[0][1] + hr + 0.015), (0, 1, 0), hr, 0.09, 0.12, 'char_grey')
    upper = [(-0.66, 0.05), (-0.42, 0.052), (0.42, 0.058), (0.66, 0.06)]
    for x, hr in upper:
        dumbbell(mb, (x, tiers[1][0], tiers[1][1] + hr + 0.015), (0, 1, 0), hr, 0.07, 0.12, 'char_grey')
    hr = 0.055
    zr = tiers[1][1] + hr + 0.015
    rest = {'l': Vector((0.12, tiers[1][0], zr)), 'r': Vector((-0.12, tiers[1][0], zr))}
    parts = [('gym_dumbbell_rack', mb, None, 'root')]
    for side in ('l', 'r'):
        dm = K.MB()
        dumbbell(dm, rest[side], (0, 1, 0), hr, 0.07, 0.12, 'coral')
        parts.append(('dumbbell_' + side, dm, tuple(rest[side]), 'db_' + side))
    # Uebung: Spieler steht bei y 0.95 mit Blick zur Ablage (-Y); links = +X
    py = 0.95

    def hand(side, th):
        x = 0.24 if side == 'l' else -0.24
        el = Vector((x, py - 0.02, 1.12))
        return el + Vector((0, -math.sin(th), -math.cos(th))) * 0.3

    def curl(t):
        pose = {}
        for side, t0 in (('l', 0.0), ('r', 0.5)):
            u = (t - t0) * 2
            th = math.sin(math.pi * max(0.0, min(1.0, u))) * 2.3 if 0.0 <= u <= 1.0 else 0.0
            d = hand(side, th) - rest[side]
            pose['db_' + side] = {'loc': tuple(d), 'rot': (0, 0, math.pi / 2)}
        return pose
    empties = [
        ('use_spot', (0, py, 0.0), None, yaw_rot(math.pi)),
        ('camera_use', (0.75, 2.35, 1.75), None, look_rot((0.75, 2.35, 1.75), (0, 0.6, 1.05))),
        ('grip_l', tuple(rest['l']), 'db_l', None),
        ('grip_r', tuple(rest['r']), 'db_r', None),
        ('foot_l', (0.14, py, 0.0), None, None),
        ('foot_r', (-0.14, py, 0.0), None, None),
    ]
    return {
        'name': 'gym_dumbbell_rack', 'budget': 1500,
        'bones': [('db_l', tuple(rest['l']), None), ('db_r', tuple(rest['r']), None)],
        'parts': parts, 'empties': empties,
        'cols': [('col_rack', (0, 0, 0.47), (0.84, 0.32, 0.47), 0.0)],
        'actions': {'curl': (curl, 48, True)},
        'extra': {'notes': ('Spieler steht auf use_spot mit Blick zur Ablage. curl: das Paar dumbbell_l/_r liegt in der '
                            'Ruhepose mittig oben in der Ablage und ist waehrend der Action in den Haenden (abwechselnd '
                            'links/rechts, 2 s Loop). grip_* haengen an den Hanteln.')},
        'view': {'width': 3.4, 'center': (0, 0.45, 0.8), 'action': 'curl', 'frame': 13, 'yaw': 120},
    }


def spec_treadmill():
    mb = K.MB()
    # Laeufer schaut nach +Y (Konsole vorn). Band: Oberseite laeuft nach -Y.
    bx(mb, -0.4, 0.4, -0.95, 0.62, 0.0, 0.05, 'asphalt', 2)
    for s in (-1, 1):
        bx(mb, min(s * 0.28, s * 0.4), max(s * 0.28, s * 0.4), -0.95, 0.62, 0.05, 0.2, 'asphalt', 3)
        bx(mb, s * 0.33 - 0.05, s * 0.33 + 0.05, -0.95, 0.62, 0.2, 0.21, 'turq', 3)
    bx(mb, -0.4, 0.4, 0.62, 0.95, 0.0, 0.28, 'asphalt', 3)       # Motorhaube
    bx(mb, -0.38, 0.38, 0.62, 0.93, 0.28, 0.3, 'turq', 4)
    for s in (-1, 1):
        beam(mb, (s * 0.38, 0.85, 0.28), (s * 0.36, 0.74, 1.2), 0.06, 0.05, 'steel', 3)
        beam(mb, (s * 0.38, 0.78, 1.02), (s * 0.38, 0.25, 1.02), 0.04, 0.04, 'chrome', 3, x_hint=(0, 0, 1))
        bx(mb, s * 0.38 - 0.025, s * 0.38 + 0.025, 0.25, 0.32, 0.98, 1.06, 'black')
    # Konsole + Display (nur Formen: Balken, Herz-Taste)
    M = Matrix.Translation((0, 0.76, 1.24)) @ Matrix.Rotation(math.radians(35), 4, 'X')
    KK.box_m(mb, M, (0.82, 0.3, 0.08), 'asphalt', 3, bevel=0)
    KK.box_m(mb, M, (0.4, 0.18, 0.01), 'screen', 3, bevel=0, offset=(0, 0.01, 0.045))
    for i, h in enumerate((0.04, 0.07, 0.1, 0.13)):
        KK.box_m(mb, M, (0.05, h, 0.008), 'lcd', emit=True, bevel=0, offset=(-0.12 + i * 0.07, -0.07 + h / 2 + 0.01, 0.052))
    KK.box_m(mb, M, (0.06, 0.05, 0.02), 'red', bevel=0, offset=(0.28, 0.02, 0.05))
    KK.box_m(mb, M, (0.06, 0.05, 0.02), 'green', bevel=0, offset=(-0.28, 0.02, 0.05))
    # Getraenkehalter mit Bierflasche (Gag)
    cyl(mb, (0.3, 0.58, 1.0), (0.3, 0.58, 1.07), 0.045, 8, 'black', cap=False)
    beer_bottle(mb, 0.3, 0.58, 0.99, s=0.9)
    # Rollen an Bones (drehen in belt_run)
    rf, rb = (0, 0.62, 0.13), (0, -0.95, 0.13)
    parts = [('gym_treadmill', mb, None, 'root')]
    for nm, p in (('roller_front', rf), ('roller_back', rb)):
        rm = K.MB()
        cyl(rm, (-0.27, p[1], p[2]), (0.27, p[1], p[2]), 0.065, 8, 'roller', cap=True)
        bx(rm, -0.24, -0.2, p[1] - 0.012, p[1] + 0.012, p[2] + 0.055, p[2] + 0.07, 'signal', 3)
        parts.append((nm, rm, p, nm))
    strip = [((-0.26, 0.62, 0.205), (0.26, 0.62, 0.205), 0.0), ((-0.26, -0.15, 0.205), (0.26, -0.15, 0.205), 0.77),
             ((-0.26, -0.95, 0.205), (0.26, -0.95, 0.205), 1.57)]
    parts.append(('belt', lambda: WC.build_belt_surface('belt', strip), None, 'root'))
    turns = 2.0

    def run(t):
        a = 2 * math.pi * turns * t
        return {'roller_front': {'rot': (a, 0, 0)}, 'roller_back': {'rot': (a, 0, 0)}}
    speed = round(2 * math.pi * 0.065 * turns, 3)
    empties = [
        ('use_spot', (0, -0.15, 0.205), None, yaw_rot(0.0)),
        ('camera_use', (1.7, -0.6, 1.55), None, look_rot((1.7, -0.6, 1.55), (0, 0.05, 1.0))),
        ('grip_l', (-0.38, 0.5, 1.02), None, None),
        ('grip_r', (0.38, 0.5, 1.02), None, None),
        ('foot_l', (-0.1, -0.15, 0.205), None, None),
        ('foot_r', (0.1, -0.15, 0.205), None, None),
        ('cup_holder', (0.3, 0.58, 0.99), None, None),
    ]
    return {
        'name': 'gym_treadmill', 'budget': 1500,
        'bones': [('roller_front', rf, None), ('roller_back', rb, None)],
        'parts': parts, 'empties': empties,
        'cols': [('col_treadmill', (0, 0.0, 0.62), (0.42, 0.97, 0.62), 0.0)],
        'actions': {'belt_run': (run, 24, True)},
        'extra': {'belt': {'object': 'belt', 'material': 'belt_surface', 'uv_v': 'Meter in Laufrichtung der Oberseite '
                           '(v = 0 an der Konsole, waechst nach hinten), Textur 1x je Meter, u = quer 0..1',
                           'speed_mps': speed,
                           'scroll': 'uv1_offset.y -= speed_mps * delta (Oberseite laeuft vom Laeufer weg nach hinten)'},
                  'notes': ('belt_run dreht die Rollen (2 Umdrehungen/s); das Band selbst per UV-Scroll bewegen. '
                            'Getraenkehalter mit Bierflasche (cup_holder).')},
        'view': {'width': 3.2, 'center': (0, 0, 0.75), 'action': 'belt_run', 'frame': 7},
    }


def spec_pullup_bar():
    mb = K.MB()
    for s in (-1, 1):
        x = s * 0.68
        bx(mb, x - 0.04, x + 0.04, -0.04, 0.04, 0.0, 2.38, 'signal', 3)
        bx(mb, x - 0.045, x + 0.045, -0.55, 0.55, 0.0, 0.06, 'steel', 2)
        beam(mb, (x, -0.5, 0.06), (x, -0.03, 0.85), 0.05, 0.05, 'steel', 3)
        beam(mb, (x, 0.5, 0.06), (x, 0.03, 0.85), 0.05, 0.05, 'steel', 3)
        bx(mb, x - 0.05, x + 0.05, -0.05, 0.05, 2.38, 2.42, 'black')
    cyl(mb, (-0.72, 0, 2.3), (0.72, 0, 2.3), 0.02, 8, 'chrome', cap=True)
    for s in (-1, 1):
        cyl(mb, (s * 0.2, 0, 2.3), (s * 0.42, 0, 2.3), 0.027, 8, 'black', cap=True)
    cbox(mb, (0, 0.0, 0.11), (0.6, 0.42, 0.22), 'rubber', bevel=0.2)
    bx(mb, -0.28, 0.28, -0.19, 0.19, 0.22, 0.225, 'char_grey')
    empties = [
        ('use_spot', (0, 0.0, 0.22), None, yaw_rot(0.0)),
        ('camera_use', (0.0, 2.0, 1.75), None, look_rot((0.0, 2.0, 1.75), (0, 0, 1.85))),
        ('grip_l', (-0.3, 0, 2.3), None, None),
        ('grip_r', (0.3, 0, 2.3), None, None),
        ('foot_l', (-0.12, 0.0, 0.22), None, None),
        ('foot_r', (0.12, 0.0, 0.22), None, None),
    ]
    return {
        'name': 'gym_pullup_bar', 'budget': 1500,
        'parts': [('gym_pullup_bar', mb, None, None)], 'empties': empties,
        'cols': [('col_post_l', (-0.68, 0, 1.2), (0.07, 0.56, 1.2), 0.0),
                 ('col_post_r', (0.68, 0, 1.2), (0.07, 0.56, 1.2), 0.0)],
        'extra': {'notes': ('Freistehend, Stange auf 2,30 m. use_spot/foot_* auf dem Tritt (0,22 m); zwischen den '
                            'Pfosten ist frei begehbar. Keine Action (Bewegung kommt vom Spieler).')},
        'view': {'width': 3.9, 'center': (0, 0.2, 1.3)},
    }


def spec_punching_bag():
    mb = K.MB()
    bx(mb, -0.35, 0.35, -0.9, -0.05, 0.0, 0.07, 'asphalt', 3)
    for s in (-1, 1):
        cyl(mb, (s * 0.22, -0.7, 0.07), (s * 0.22, -0.7, 0.3), 0.02, 6, 'chrome', cap=True)
        cyl(mb, (s * 0.22, -0.7, 0.07), (s * 0.22, -0.7, 0.13), 0.17, 10, 'blue', 3, cap=True)
    bx(mb, -0.045, 0.045, -0.47, -0.38, 0.07, 2.45, 'signal', 3)
    beam(mb, (0, -0.47, 1.4), (0, -0.88, 0.07), 0.05, 0.05, 'steel', 3)
    bx(mb, -0.04, 0.04, -0.47, 0.22, 2.38, 2.46, 'signal', 3)
    bx(mb, -0.05, 0.05, 0.13, 0.2, 2.32, 2.38, 'steel', 4)
    hook = (0, 0.16, 2.32)
    bag = K.MB()
    cyl(bag, (0, 0.16, 2.32), (0, 0.16, 2.12), 0.008, 4, 'chain', cap=False)
    for s in (-1, 1):
        beam(bag, (0, 0.16, 2.12), (s * 0.13, 0.16, 1.72), 0.012, 0.012, 'chain', 3)
    cyl(bag, (0, 0.16, 0.66), (0, 0.16, 1.72), 0.19, 10, 'label_red', 3, cap=True, cap_name='black')
    for z in (0.78, 1.6):
        cyl(bag, (0, 0.16, z - 0.03), (0, 0.16, z + 0.03), 0.195, 10, 'black', cap=False)

    def swing(t):
        ax = -0.28 * math.sin(2 * math.pi * 2 * t) * (1 - t) ** 2
        ay = 0.06 * math.sin(2 * math.pi * 3 * t) * (1 - t) ** 2
        return {'bag': {'rot': (ax, ay, 0)}}
    empties = [
        ('use_spot', (0, 0.85, 0.0), None, yaw_rot(math.pi)),
        ('camera_use', (1.15, 1.75, 1.7), None, look_rot((1.15, 1.75, 1.7), (0, 0.16, 1.2))),
        ('grip_l', (0.08, 0.36, 1.3), 'bag', None),
        ('grip_r', (-0.08, 0.36, 1.18), 'bag', None),
        ('foot_l', (0.16, 0.85, 0.0), None, None),
        ('foot_r', (-0.16, 0.95, 0.0), None, None),
    ]
    return {
        'name': 'gym_punching_bag', 'budget': 1500,
        'bones': [('bag', hook, None)],
        'parts': [('gym_punching_bag', mb, None, 'root'), ('bag', bag, hook, 'bag')],
        'empties': empties,
        'cols': [('col_bag_stand', (0, -0.33, 0.6), (0.36, 0.6, 0.6), 0.0)],
        'actions': {'swing': (swing, 48, False)},
        'extra': {'notes': ('swing: Ausschwingen nach einem Treffer (startet und endet in Ruhe, 2 s). grip_l/_r = '
                            'Trefferpunkte der Faeuste vorne am Sack (haengen am Bone "bag").')},
        'view': {'width': 3.7, 'center': (0, -0.05, 1.3), 'action': 'swing', 'frame': 7},
    }


def spec_chop_stump():
    mb = K.MB()
    bx(mb, -0.75, 0.75, -0.7, 0.75, 0.0, 0.03, 'rubber')                   # Trainingsmatte
    bx(mb, -0.75, 0.75, 0.72, 0.75, 0.03, 0.035, 'turq', 3)
    # Stumpf eines gefaellten Baums: Rinde, Wurzelanlaeufe, frische Schnittflaeche mit Jahresringen
    r, h = 0.42, 0.56
    rings = K.add_tube(mb, [(0, 0, 0.03), (0, 0, h * 0.5), (0, 0, h)], [r * 1.12, r, r * 0.97], 10,
                       lambda k, i: C('bark', 3) if (k + i) % 3 else C('bark_light', 3), phase=0.2)
    K.add_disc(mb, rings[-1], (0, 0, h), (0, 0, 0), [(0.92, C('debarked_end', 3)), (0.7, C('debarked', 3)),
                                                    (0.45, C('debarked_end', 3)), (0.22, C('debarked', 3))],
               C('chips', 3))
    for i in range(5):
        ang = 0.5 + i * 2 * math.pi / 5
        c = Vector((math.cos(ang) * (r + 0.06), math.sin(ang) * (r + 0.06), 0.1))
        Mw = Matrix.Translation(c) @ Matrix.Rotation(ang, 4, 'Z') @ Matrix.Rotation(math.radians(30), 4, 'Y')
        KK.box_m(mb, Mw, (0.2, 0.14, 0.12), 'bark', 2, bevel=0)
    # Gag: Fitness-Armband um den Stumpf (Band + leuchtendes Display), Schweissband in Konzernfarbe
    cyl(mb, (0, 0, 0.32), (0, 0, 0.38), r * 1.015, 10, 'rubber', cap=False)
    Md = Matrix.Translation((0, r + 0.01, 0.35))
    KK.box_m(mb, Md, (0.12, 0.03, 0.08), 'black', bevel=0)
    KK.box_m(mb, Md, (0.08, 0.01, 0.05), 'lcd', emit=True, bevel=0, offset=(0, 0.016, 0))
    cyl(mb, (0, 0, 0.47), (0, 0, 0.51), r * 0.985, 10, 'turq', 3, cap=False)
    # Holzspaene + Scheit auf der Matte
    for i, (x, y, a) in enumerate(((0.55, 0.3, 0.4), (-0.5, 0.45, 1.3), (0.4, -0.5, 2.2), (-0.6, -0.3, 0.9),
                                   (0.6, 0.55, 2.8))):
        cbox(mb, (x, y, 0.045), (0.12, 0.04, 0.02), 'chips', 3, rot=a)
    cbox(mb, (-0.45, 0.05, 0.1), (0.14, 0.4, 0.14), 'debarked', 3, rot=0.3)
    # Axt (Bone "axe" an den Haenden = Stielende)
    H = Vector((0, 0.06, 0.62))
    E = Vector((0, 0.74, 0.99))
    d = (E - H).normalized()
    p = Vector((0, d.z, -d.y))      # senkrecht zum Stiel, zeigt nach unten ins Holz
    axe = K.MB()
    beam(axe, H - d * 0.03, E, 0.034, 0.03, 'wood_light', 3, x_hint=(1, 0, 0))
    Mh = K.frame_matrix(H + p * 0.07, p, (1, 0, 0))
    KK.box_m(axe, Mh, (0.034, 0.17, 0.085), 'steel', 3, bevel=0)
    KK.box_m(axe, Mh, (0.022, 0.03, 0.11), 'chrome', 3, bevel=0, offset=(0, 0.095, 0))
    KK.box_m(axe, Mh, (0.04, 0.05, 0.07), 'steel', 2, bevel=0, offset=(0, -0.1, 0))
    KK.box_m(axe, K.frame_matrix(E - d * 0.06, d, (1, 0, 0)), (0.04, 0.12, 0.036), 'black', bevel=0)
    rest = ((0, 0, 0), (0, 0, 0))
    keys = [(0.0, (0, 0, 0), (0, 0, 0)), (0.12, (0, 0.06, 0.1), (-0.25, 0, 0)),
            (0.5, (0, 0.25, 0.93), (-2.35, 0, 0)), (0.62, (0, 0.27, 0.98), (-2.45, 0, 0)),
            (0.74, rest[0], rest[1]), (0.8, (0, 0, 0.012), (0.02, 0, 0)), (0.86, rest[0], rest[1]),
            (1.0, rest[0], rest[1])]

    def chop(t):
        loc, rot = keyed(keys, t)
        return {'axe': {'loc': loc, 'rot': rot}}
    empties = [
        ('use_spot', (0, 1.08, 0.0), None, yaw_rot(math.pi)),
        ('camera_use', (1.35, 2.0, 1.8), None, look_rot((1.35, 2.0, 1.8), (0, 0.35, 0.75))),
        ('grip_l', tuple(E - d * 0.04), 'axe', None),
        ('grip_r', tuple(E - d * 0.3), 'axe', None),
        ('foot_l', (0.2, 1.1, 0.0), None, None),
        ('foot_r', (-0.2, 1.05, 0.0), None, None),
        ('impact', (0, 0.05, h), None, None),
    ]
    return {
        'name': 'gym_chop_stump', 'budget': 1500,
        'bones': [('axe', tuple(E), None)],
        'parts': [('gym_chop_stump', mb, None, 'root'), ('training_axe', axe, tuple(E), 'axe')],
        'empties': empties,
        'cols': [('col_stump', (0, 0, 0.3), (0.5, 0.5, 0.3), 0.0)],
        'actions': {'chop_training': (chop, 48, True)},
        'extra': {'notes': ('Trainingsgeraet aus einem gefaellten Baum: Stumpf mit Fitness-Armband und Schweissband. '
                            'chop_training: Axt aus dem Holz ziehen, ausholen, zuschlagen (Treffer bei Frame ~37 '
                            'am Empty "impact"), Ruhe = Axt steckt im Stumpf. Bone-Drehpunkt = Haende (Stielende).'),
                  'impact_frame': 37},
        'view': {'width': 3.8, 'center': (0, 0.45, 1.15), 'action': 'chop_training', 'frame': 22, 'yaw': 125},
    }


SPECS = [spec_hall, spec_hall_far, spec_bench_press, spec_dumbbell_rack, spec_treadmill, spec_pullup_bar,
         spec_punching_bag, spec_chop_stump]


# ------------------------------------------------------------------ Gesamtvorschau (Import der GLBs)

def import_glb(name, loc=(0, 0, 0), yaw=0.0):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT_DIR, name + '.glb'))
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.animation_data:
            o.animation_data.action = None
        if o.type == 'ARMATURE':
            for pb in o.pose.bones:
                pb.location = (0, 0, 0)
                pb.rotation_quaternion = (1, 0, 0, 0)
                pb.rotation_euler = (0, 0, 0)
                pb.scale = (1, 1, 1)
    holder = bpy.data.objects.new('hold_' + name, None)
    bpy.context.scene.collection.objects.link(holder)
    for o in new:
        if o.parent is None:
            o.parent = holder
    holder.location = Vector(loc)
    holder.rotation_euler = (0, 0, yaw)
    bpy.context.view_layer.update()
    return holder, new


def col_outlines(objs, z=None):
    """Vorschau: rote Umrisse der col_-Quader (oben)."""
    mb = K.MB()
    for o in objs:
        if o.type != 'EMPTY' or not o.name.startswith('col_'):
            continue
        mw = o.matrix_world
        pts = [mw @ Vector((x, y, 1.0)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        for a, b in zip(pts, pts[1:] + pts[:1]):
            zz = z if z is not None else a.z
            beam(mb, (a.x, a.y, zz), (b.x, b.y, zz), 0.03, 0.1, 'red', x_hint=(0, 0, 1))
    me = bpy.data.meshes.new('prev_cols')
    me.from_pydata([tuple(v) for v in mb.v], [], [f[0] for f in mb.f])
    ob = bpy.data.objects.new('prev_cols', me)
    me.materials.append(KK._plain_mat('prev_col_mat', (0.95, 0.1, 0.1)))
    bpy.context.scene.collection.objects.link(ob)
    return ob


def overview_shots():
    KK.clear_scene()
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    shots = []
    hall, hall_objs = import_glb('gym_hall')
    dev = {}
    for slot, (x, y, yaw) in SLOTS.items():
        nm = 'gym_' + slot[5:]
        dev[nm] = import_glb(nm, (x, y, FLOOR), yaw)
    alls = [o for o in bpy.data.objects]
    try:
        bpy.context.scene.display.shading.show_backface_culling = True
    except Exception:
        pass
    # 1 aussen
    hum = KK.human(6.2, 6.0)
    t = KK.title('gym_hall  aussen', (0, 0, 6.6), 0.55, rot_z=math.radians(145))
    p = os.path.join(TMP, 'o_1.png')
    KK.render_view((0.5, 1.0, 1.8), 17.0, (800, 640), p, elev_deg=20, yaw_deg=150)
    shots.append(p)
    KK.remove([t, hum])
    # 2 innen (Dach + Front ausgeblendet)
    hidden = [o for o in alls if o.name.startswith(('gym_hall_roof', 'gym_hall_front'))]
    for o in hidden:
        o.hide_render = True
    t = KK.title('gym_hall  innen (Dach/Front ausgeblendet)', (0, -3.0, 5.4), 0.42, rot_z=math.radians(172))
    hum = KK.human(3.5, 2.6, FLOOR)
    p = os.path.join(TMP, 'o_2.png')
    KK.render_view((0.0, -0.3, 1.0), 13.5, (800, 640), p, elev_deg=48, yaw_deg=172)
    shots.append(p)
    KK.remove([t])
    # 3 Grundriss mit col_-Boxen
    cols = col_outlines(alls, z=ZR + 0.5)
    t = KK.title('Grundriss: col_-Boxen (rot)', (0, Y1 + 0.6, ZR + 0.6), 0.45, rot_z=0.0)
    t.rotation_euler = (0, 0, math.pi)
    p = os.path.join(TMP, 'o_3.png')
    KK.render_view((0, 0.2, 0.5), 14.0, (800, 640), p, elev_deg=89.9, yaw_deg=180.0)
    shots.append(p)
    KK.remove([t, cols, hum])
    for o in hidden:
        o.hide_render = False
    # 4 Innenraum nah: Laufband + Raucherecke
    for o in hidden:
        o.hide_render = True
    t = KK.title('Laufband + Raucherecke', (4.6, -1.2, 3.1), 0.22, rot_z=math.radians(200))
    hum = KK.human(4.3, -1.35, FLOOR + 0.2)
    p = os.path.join(TMP, 'o_4.png')
    KK.render_view((4.6, -1.4, 1.1), 4.2, (800, 640), p, elev_deg=26, yaw_deg=200)
    shots.append(p)
    KK.remove([t, hum])
    for o in hidden:
        o.hide_render = False
    # 5 Spiegelwand + Automat
    for o in hidden:
        o.hide_render = True
    t = KK.title('Spiegelwand, Automat, Plakat', (-3.2, -1.0, 3.4), 0.28, rot_z=math.radians(160))
    p = os.path.join(TMP, 'o_5.png')
    KK.render_view((-3.0, -0.5, 1.2), 7.5, (800, 640), p, elev_deg=22, yaw_deg=155)
    shots.append(p)
    KK.remove([t])
    for o in hidden:
        o.hide_render = False
    return shots


def run(argv):
    global OUT_DIR, ART
    pos = [a for a in argv if '=' not in a and a not in ('noexport', 'nopreview')]
    if len(pos) >= 1:
        OUT_DIR = os.path.abspath(os.path.join(ROOT, pos[0]))
    if len(pos) >= 2:
        ART = os.path.abspath(os.path.join(ROOT, pos[1]))
    do_export = 'noexport' not in argv
    do_preview = 'nopreview' not in argv
    os.makedirs(TMP, exist_ok=True)
    reports, manifest, panels = {}, {}, {}
    for fn in SPECS:
        spec = fn()
        r, man = build_model(spec, do_export, do_preview)
        reports[spec['name']] = r
        manifest[spec['name']] = man
        if r.get('preview'):
            panels[spec['name']] = r['preview']
    summary = {n: (r['tris'], r['budget'], r['ok'], {k: v for k, v in r['checks'].items() if any(v.values())})
               for n, r in reports.items()}
    print('SUMMARY', json.dumps(summary))
    if do_export:
        data = {'generated_by': 'scripts/blender/gym_kit.py', 'license': 'CC0',
                'axes': 'Godot-Koordinaten: x rechts, y oben, z = -Blender-y; Front der Modelle = -Z',
                'palette': 'build_palette (256x256, kahl_kit.BIG_FAMILIES/BIG_SINGLES)',
                'empty_conventions': {
                    'use_spot': 'Spielerposition, forward = Blickrichtung',
                    'camera_use': 'Kamera waehrend der Uebung, forward = Blickrichtung (Node -Z)',
                    'grip_l/grip_r/foot_l/foot_r': 'Griff-/Fusspunkte, links/rechts aus Sicht des Spielers',
                    'col_*': 'Kollisionsquader: center/half/yaw -> WallBoxes.add(center.x, center.z, half.x, half.z, yaw)'},
                'models': dict(sorted(manifest.items()))}
        with open(os.path.join(OUT_DIR, 'manifest.json'), 'w', encoding='utf-8') as fh:
            json.dump(data, fh, indent=1, ensure_ascii=False)
    if do_preview and do_export:
        over = overview_shots()
        order = over[:3] + [panels['gym_hall_far']] + over[3:5] + [
            panels[n] for n in ('gym_bench_press', 'gym_dumbbell_rack', 'gym_treadmill', 'gym_pullup_bar',
                                'gym_punching_bag', 'gym_chop_stump')]
        KK.grid_images(order, os.path.join(ART, 'preview_gym.png'), 4, max_width=2800)
    with open(os.path.join(TMP, 'report.json'), 'w', encoding='utf-8') as fh:
        json.dump(reports, fh, indent=1, default=str)
    return reports


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    run(_args)
    print('DONE')
