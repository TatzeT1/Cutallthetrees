"""Cut All the Trees – Hero-Varianten der eigenen Fahrzeuge fuer die Verfolgerkamera (CC0, eigene Arbeit).

Beim Einsteigen sieht die Third-Person-Kamera die Fahrzeuge gross, schraeg von hinten oben (~35 Grad).
Dieses Skript baut die zehn eigenen Fahrzeuge mit den BESTEHENDEN Generatoren (vehicles.py, machines.py,
aircraft.py, spacecraft.py; IDs, Masse, Ursprung, Bones, Empties und Actions bleiben gleich) und ergaenzt:
  - Details fuer Sicht von oben/hinten: Rueckleuchten mit Gehaeuse, Auspuff, Schmutzfaenger, Dachtraeger,
    Rundumleuchte (Empty "beacon"), Spanngurte auf Ladeflaechen, Antennen, Wartungsklappen ...
  - Fahrer-Silhouette (Empty "driver_seat") und sichtbares Lenkrad/Steuer durch die Scheibe
  - Glas als eigenes, leicht transparentes Material "glass" (alphaMode BLEND im GLB)
  - Bodenfahrzeuge: Actions "bounce" (Federung) und "steer" (Lenkeinschlag vorn, Frame 0 = voll links,
    Mitte = geradeaus, Ende = voll rechts; dreht auch das Lenkrad); Harvester "grab_tree", Forwarder
    "load_logs"; Pick-up mit 20 Stamm-Slots "log_slot_00".."log_slot_19" (wie die FleetView-Pritsche)
  - je Modell ein statisches "_far"-LOD (<= 600 Dreiecke, konvexe Huellen der groessten Bauteile)
Neue Actions keyen nur ihre eigenen Bones (lassen sich zu Drive/Idle dazuspielen).

Aufruf (aus dem Repo-Wurzelverzeichnis, nur headless):
    blender -b --factory-startup -P scripts/blender/vehicles_hero.py -- [nopreview] [pickup harvester ...]
Ausgabe: assets/models/{vehicles,aircraft,spacecraft}_hero/<id>_hero.glb + <id>_hero_far.glb + manifest.json,
         docs/art/preview_vehicles_hero.png
Konventionen wie die Basis-Generatoren: Blender Z-up, Front +Y (Godot -Z), Meter, Ursprung am Boden.
"""

import json
import math
import os
import struct
import sys
from collections import Counter, defaultdict

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import kahl_kit as KK  # noqa: E402
import kahl_lowpoly as K  # noqa: E402

importlib.reload(KK)
import aircraft as A  # noqa: E402
import machines as M  # noqa: E402
import spacecraft as SC  # noqa: E402
import vehicles as V  # noqa: E402

K = KK.K
Z = Vector((0, 0, 1))
X = Vector((1, 0, 0))
TAU = 2 * math.pi
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(globals().get('__file__', 'x'))), '..', '..'))
PREV = os.path.join(ROOT, 'docs', 'art', 'preview_vehicles_hero.png')
TMP = os.path.join(ROOT, 'build', 'tmp_vehicles_hero')
GROUND_BUDGET, AIR_BUDGET, FAR_BUDGET = 6000, 8000, 600
GLASS_ALPHA = 0.42
PREVIEW_ELEV = 35.0


def L(dx=0.0, dy=0.0, dz=0.0):
    """Welt-Verschiebung -> lokale Location fuer senkrechte Bones (Bone-Y = Welt-Z)."""
    return (dx, dz, -dy)


# ------------------------------------------------------------------ Palette (Kit oder Maschinen-Palette)

MACH_MAP = {'navy': 'chassis', 'grey': 'metal', 'steel': 'saw', 'yellow': 'warn', 'glow': 'warn',
            'red': 'light_red', 'light': 'light_white', 'ochre': 'orange', 'turq': 'teal', 'green': 'light_green',
            'wood': 'orange'}


class Pal:
    """Farbzellen in der Palette des jeweiligen Modells (Harvester nutzt die Maschinen-Palette)."""

    def __init__(self, kind):
        self.kind = kind

    def _name(self, name):
        return name if self.kind == 'kit' else MACH_MAP.get(name, name)

    def fam(self, name):
        n = self._name(name)
        return KK.PAL.has_family(n) if self.kind == 'kit' else M.PAL.has_family(n)

    def c(self, name, s=3, emit=False):
        n = self._name(name)
        if self.kind == 'kit':
            return KK.C(n, s, emit)
        cell = M.PAL.cell(n, s) if M.PAL.has_family(n) else M.PAL.cell(n)
        return (cell[0], cell[1], 1) if emit else cell

    def flat(self, name, base=3, emit=False):
        def fn(n):
            if not self.fam(name):
                return self.c(name, emit=emit)
            return self.c(name, base + (1 if n.z > 0.6 else 0) - (1 if n.z < -0.6 else 0), emit)
        return fn

    def build(self, mb, name):
        if self.kind == 'kit':
            return KK.build(mb, name)
        mats = [bpy.data.materials['machine_palette'], bpy.data.materials['machine_emissive']]
        return mb.build(name, mats)

    def glass_uv(self):
        if self.kind == 'kit':
            r, c = KK.PAL.cell('glass')[:2]
            return ((c + 0.5) / KK.GRID, (r + 0.5) / KK.GRID)
        return K.cell_uv(M.PAL.cell('glass'))


KIT, MACH = Pal('kit'), Pal('machine')


# ------------------------------------------------------------------ Primitive (palettenneutral)

def box(mb, P, c, size, name, base=3, bevel=0.0, emit=False, rot=0.0):
    K.add_box(mb, c, size, P.flat(name, base, emit), rot=rot, bevel=bevel)


def boxm(mb, P, Mx, size, name, base=3, bevel=0.0, emit=False, offset=(0, 0, 0)):
    K.add_box_mat(mb, Mx, size, P.flat(name, base, emit), bevel, offset)


def cyl(mb, P, a, b, r, sides, name, base=3, cap=True, emit=False, r2=None, cap_name=None):
    cell = P.c(name, base, emit)
    cn = cap_name or name
    capc = P.c(cn, base + 1 if P.fam(cn) else 3, emit)
    K.add_tube(mb, [Vector(a), Vector(b)], [r, r if r2 is None else r2], sides, lambda k, i: cell,
               cap_cell=capc if cap else None, cap_start_cell=capc if cap else None)


def beam(mb, P, a, b, w, h, name, base=3, xh=None, emit=False):
    """Quader von a nach b; Breite w entlang xh (Standard: waagrecht quer), Dicke h."""
    a, b = Vector(a), Vector(b)
    d = b - a
    if xh is None:
        side = d.cross(Z)
        xh = side.normalized() if side.length > 1e-6 else X
    Mx = K.frame_matrix((a + b) / 2, d, x_hint=xh)
    boxm(mb, P, Mx, (w, d.length, h), name, base, 0.0, emit)


def strap(mb, P, pts, w, t, name='ochre', base=4):
    """Spanngurt als Kette flacher Quader (Breite w entlang Welt-Y)."""
    for a, b in zip(pts, pts[1:]):
        beam(mb, P, a, b, w, t, name, base, xh=(0, 1, 0))


def ball(mb, P, c, r, name, base=3, sub=1, emit=False, sz=1.0):
    cell_fn = P.flat(name, base, emit)
    K.add_shape(mb, K.ico(sub), Vector(c), (r, r, r * sz), None, cell_fn, smooth=True)


def tilt_n(deg):
    """Lenkrad-Normale (zeigt zum Fahrer): deg = Winkel gegen die Senkrechte, nach hinten geneigt."""
    a = math.radians(deg)
    return Vector((0, -math.sin(a), math.cos(a)))


def rim_point(c, n, r, theta):
    v = n.cross(X).normalized()
    return Vector(c) + (X * math.cos(theta) + v * math.sin(theta)) * r


def steering_wheel(mb, P, c, n, r=0.17, segs=10, column=0.35, spokes=True, name='navy'):
    """Lenkrad (Ring + Nabe + Lenksaeule entlang -n). Dreht um seine Normale n."""
    c, n = Vector(c), Vector(n).normalized()
    pts = [rim_point(c, n, r, TAU * k / segs) for k in range(segs)]
    for k in range(segs):
        cyl(mb, P, pts[k], pts[(k + 1) % segs], 0.022, 4, name, base=1, cap=False)
    cyl(mb, P, c - n * 0.01, c + n * 0.04, r * 0.28, 6, name, base=2)
    if spokes:
        for th in (0.0, math.pi):
            beam(mb, P, c, rim_point(c, n, r * 0.95, th), 0.03, 0.02, name, base=2, xh=n.cross(X))
    if column:
        cyl(mb, P, c - n * 0.01, c - n * column, 0.03, 4, 'grey', base=1, cap=False)


def driver(mb, P, hip, s=1.0, hands=None, vest='yellow', hat='ochre', head_sub=1, astro=False, seat=True):
    """Sitzende Fahrer-Silhouette mit Blick nach +Y: Oberschenkel, Rumpf (Warnweste), Kopf, Helm, Arme.
    hands: (linke, rechte) Handposition (z.B. am Lenkradkranz); sonst Haende auf den Knien."""
    hip = Vector(hip)
    skin = ('coral', 6)
    if seat:
        box(mb, P, hip + Vector((0, -0.2 * s, 0.17 * s)), (0.46 * s, 0.08 * s, 0.36 * s), 'navy', 1)
        box(mb, P, hip + Vector((0, 0.08 * s, -0.06 * s)), (0.46 * s, 0.5 * s, 0.08 * s), 'navy', 1)
    box(mb, P, hip + Vector((0, 0.2 * s, 0.03 * s)), (0.36 * s, 0.42 * s, 0.14 * s), 'navy', 2)
    box(mb, P, hip + Vector((0, -0.02 * s, 0.29 * s)), (0.4 * s, 0.24 * s, 0.46 * s), vest, 3, bevel=0.2)
    head = hip + Vector((0, 0.0, 0.66 * s))
    if astro:
        ball(mb, P, head, 0.15 * s, 'cream', 4, sub=head_sub)
        box(mb, P, head + Vector((0, 0.1 * s, 0.01 * s)), (0.2 * s, 0.08 * s, 0.11 * s), 'navy', 1)
    else:
        ball(mb, P, head, 0.1 * s, *skin, sub=head_sub, sz=1.12)
        cyl(mb, P, head + Vector((0, 0, 0.035 * s)), head + Vector((0, 0, 0.13 * s)), 0.122 * s, 8, hat,
            base=3, r2=0.07 * s)
        cyl(mb, P, head + Vector((0, 0.03 * s, 0.03 * s)), head + Vector((0, 0.03 * s, 0.05 * s)), 0.15 * s, 8,
            hat, base=2)
    sh = [hip + Vector((sx * 0.19 * s, -0.02 * s, 0.47 * s)) for sx in (-1, 1)]
    if hands is None:
        hands = [hip + Vector((sx * 0.16 * s, 0.36 * s, 0.14 * s)) for sx in (-1, 1)]
    for a, h in zip(sh, hands):
        h = Vector(h)
        el = a.lerp(h, 0.5) - Z * 0.09 * s
        beam(mb, P, a, el, 0.09 * s, 0.09 * s, vest, 2)
        beam(mb, P, el, h, 0.075 * s, 0.075 * s, 'navy', 2)
        box(mb, P, h, (0.07 * s, 0.07 * s, 0.07 * s), *skin)


def beacon(mb, P, base, r=0.1, h=0.17, col='glow'):
    """Rundumleuchte (Sockel + Kuppel, emissiv). Gibt die Kuppelmitte fuer das Empty "beacon" zurueck."""
    base = Vector(base)
    cyl(mb, P, base, base + Z * 0.04, r * 1.2, 8, 'navy', base=2)
    cyl(mb, P, base + Z * 0.04, base + Z * (0.04 + h), r, 8, col, emit=True, r2=r * 0.72)
    return base + Z * (0.04 + h * 0.5)


def taillight(mb, P, c, w, h, lenses=(('red', 0.6), ('glow', 0.4)), facing=-1):
    """Rueckleuchte: dunkles Gehaeuse + emissive Glaeser (von oben nach unten), Front zeigt nach facing*Y."""
    c = Vector(c)
    box(mb, P, c, (w + 0.04, 0.05, h + 0.04), 'navy', 2)
    z = c.z + h / 2
    for col, frac in lenses:
        hh = h * frac
        box(mb, P, (c.x, c.y + facing * 0.03, z - hh / 2), (w, 0.02, hh * 0.88), col, emit=True)
        z -= hh


def roof_rack(mb, P, x, y0, y1, z, bars=3):
    for s in (-1, 1):
        box(mb, P, (s * x, (y0 + y1) / 2, z), (0.05, y1 - y0, 0.04), 'grey', 2)
        for y in (y0 + 0.06, y1 - 0.06):
            box(mb, P, (s * x, y, z - 0.04), (0.07, 0.07, 0.05), 'navy', 2)
    for i in range(bars):
        y = y0 + 0.08 + (y1 - y0 - 0.16) * i / max(1, bars - 1)
        box(mb, P, (0, y, z + 0.03), (2 * x + 0.06, 0.05, 0.03), 'grey', 4)


def work_light(mb, P, c, facing=-1):
    c = Vector(c)
    box(mb, P, c, (0.2, 0.08, 0.11), 'navy', 2)
    box(mb, P, c + Vector((0, facing * 0.045, 0)), (0.16, 0.02, 0.08), 'light', emit=True)


# ------------------------------------------------------------------ Rig-Helfer

def edit_bones(arm, new=(), reparent=None):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm.data.edit_bones
    for name, head, tail, parent in new:
        b = eb.new(name)
        b.head, b.tail, b.roll = Vector(head), Vector(tail), 0.0
        if parent:
            b.parent = eb[parent]
            b.use_connect = False
    for child, parent in (reparent or {}).items():
        eb[child].use_connect = False
        eb[child].parent = eb[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    for pb in arm.pose.bones:
        pb.rotation_mode = 'XYZ'


def up_bone(name, head, parent, ln=0.3):
    h = Vector(head)
    return (name, tuple(h), tuple(h + Z * ln), parent)


def axis_bone(name, head, axis, parent, ln=0.2):
    h = Vector(head)
    return (name, tuple(h), tuple(h + Vector(axis).normalized() * ln), parent)


def act_sel(arm, name, keys, interp='LINEAR'):
    """Action, die nur die genannten Bones/Kanaele keyt (kombinierbar mit Drive/Idle)."""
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
            kp.interpolation = interp
    act.frame_range = (keys[0][0], keys[-1][0])
    try:
        act.use_frame_range = True
    except Exception:
        pass
    KK.rest_pose(arm)
    return act


def strip_channels(act, bones):
    """Entfernt die Kanaele der genannten Bones aus einer bestehenden Action (Ebenen-Konflikte vermeiden)."""
    try:
        bags = [cb for lay in act.layers for st in lay.strips for cb in st.channelbags]
    except AttributeError:
        bags = []
    n = 0
    for cb in bags:
        for fc in list(cb.fcurves):
            if any('"%s"' % b in fc.data_path for b in bones):
                cb.fcurves.remove(fc)
                n += 1
    return n


def bounce_keys(bone, amp, pitch, n=24):
    """Federung: zwei gedaempfte Schwinger, Start/Ende in Ruhe (nahtloser Loop)."""
    keys = []
    for f in range(n + 1):
        t = f / n
        env = math.sin(math.pi * t) ** 2
        z = -amp * math.sin(TAU * 2 * t) * env
        p = pitch * math.sin(TAU * 2 * t + 0.9) * env
        keys.append((f, {bone: {'loc': L(0, 0, z), 'rot': (p, 0, 0)}}))
    return keys


def steer_keys(steer_bones, wheel_bone, max_ang=0.5, ratio=3.2, n=24):
    """Frame 0 = voll links, n/2 = geradeaus, n = voll rechts (Spiel setzt die Zeit je Einschlag)."""
    keys = []
    for f in range(n + 1):
        a = max_ang * (1 - 2 * f / n)
        pose = {b: {'rot': (0, a, 0)} for b in steer_bones}
        if wheel_bone:
            pose[wheel_bone] = {'rot': (0, a * ratio, 0)}
        keys.append((f, pose))
    return keys


def add_part(P, mb, name, arm, bone, parts):
    o = P.build(mb, name)
    KK.attach(o, arm, bone)
    parts.append(o)
    return o


def body_tree(objs):
    bpy.context.view_layer.update()
    verts, polys = [], []
    for o in objs:
        mw = o.matrix_world
        off = len(verts)
        verts += [mw @ v.co for v in o.data.vertices]
        polys += [[off + i for i in p.vertices] for p in o.data.polygons]
    return BVHTree.FromPolygons(verts, polys)


def top_z(tree, x, y, z0=60.0, default=0.0):
    hit = tree.ray_cast(Vector((x, y, z0)), Vector((0, 0, -1)))
    return hit[0].z if hit[0] is not None else default


# ------------------------------------------------------------------ Glas

def glass_material():
    m = bpy.data.materials.get('glass')
    if m is not None:
        return m
    m = bpy.data.materials.new('glass')
    lin = [((c / 255.0 + 0.055) / 1.055) ** 2.4 for c in (0x9f, 0xd8, 0xef)]
    try:
        m.use_nodes = True
    except Exception:
        pass
    bsdf = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    bsdf.inputs['Base Color'].default_value = (*lin, 1.0)
    bsdf.inputs['Alpha'].default_value = GLASS_ALPHA
    bsdf.inputs['Roughness'].default_value = 0.15
    bsdf.inputs['Metallic'].default_value = 0.0
    for attr, val in (('surface_render_method', 'BLENDED'), ('blend_method', 'BLEND')):
        try:
            setattr(m, attr, val)
        except Exception:
            pass
    m.diffuse_color = (*lin, GLASS_ALPHA)
    m.use_backface_culling = True
    return m


def glassify(obj, P, lo, hi, pred, min_area=0.1):
    """Faerbt grosse Flaechen eines Basis-Meshes im Quader lo..hi als Glas um (UV auf die Glaszelle)."""
    gu, gv = P.glass_uv()
    me, mw = obj.data, obj.matrix_world
    uvl = me.uv_layers.active
    n = 0
    for p in me.polygons:
        c = mw @ p.center
        if p.area >= min_area and all(lo[i] <= c[i] <= hi[i] for i in range(3)) and pred(p.normal):
            for li in p.loop_indices:
                uvl.data[li].uv = (gu, gv)
            n += 1
    return n


def apply_glass(parts, P):
    """Alle Flaechen mit der Glas-Palettenzelle bekommen das eigene Material "glass"."""
    gm = glass_material()
    gu, gv = P.glass_uv()
    count = 0
    for o in parts:
        if o.type != 'MESH':
            continue
        me = o.data
        uvl = me.uv_layers.active
        hits = []
        for p in me.polygons:
            mat = me.materials[p.material_index] if me.materials else None
            if mat is None or 'emit' in mat.name or 'emissive' in mat.name:
                continue
            u, v = uvl.data[p.loop_start].uv
            if abs(u - gu) < 1e-4 and abs(v - gv) < 1e-4:
                hits.append(p)
        if not hits:
            continue
        if me.materials.find('glass') < 0:
            me.materials.append(gm)
        gi = me.materials.find('glass')
        for p in hits:
            p.material_index = gi
        count += len(hits)
    return count


# ------------------------------------------------------------------ Far-LOD

def _components(o):
    me = o.data
    uvl = me.uv_layers.active
    par = list(range(len(me.vertices)))

    def find(i):
        while par[i] != i:
            par[i] = par[par[i]]
            i = par[i]
        return i
    for p in me.polygons:
        r0 = find(p.vertices[0])
        for v in p.vertices[1:]:
            r = find(v)
            if r != r0:
                par[r] = r0
    groups = defaultdict(lambda: {'v': set(), 'cells': Counter()})
    for p in me.polygons:
        g = groups[find(p.vertices[0])]
        g['v'].update(p.vertices)
        u, v = uvl.data[p.loop_start].uv
        g['cells'][(round(u, 5), round(v, 5))] += p.area
    mw = o.matrix_world
    base = next((m for m in me.materials if m and m.name != 'glass' and 'emi' not in m.name), me.materials[0])
    out = []
    for g in groups.values():
        pts = [mw @ me.vertices[i].co for i in g['v']]
        out.append({'pts': pts, 'uv': g['cells'].most_common(1)[0][0], 'mat': base})
    return out


def _bm_to_lists(bm):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    vi = {v: i for i, v in enumerate(bm.verts)}
    return [tuple(v.co) for v in bm.verts], [[vi[v] for v in f.verts] for f in bm.faces]


def _obb(pts):
    import numpy as np
    a = np.array([tuple(p) for p in pts])
    c = a.mean(0)
    try:
        _, vecs = np.linalg.eigh(np.cov((a - c).T))
    except Exception:
        vecs = np.eye(3)
    loc = (a - c) @ vecs
    mn, mx = loc.min(0), loc.max(0)
    mid = (mn + mx) / 2
    half = np.maximum((mx - mn) / 2, 0.015)
    bm = bmesh.new()
    corners = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                q = mid + half * np.array((sx, sy, sz))
                corners.append(bm.verts.new(Vector(tuple(c + vecs @ q))))
    bmesh.ops.convex_hull(bm, input=corners)
    return bm


def _hull(pts, cap):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    res = bmesh.ops.convex_hull(bm, input=vs)
    junk = [g for g in res.get('geom_interior', []) + res.get('geom_unused', []) if isinstance(g, bmesh.types.BMVert)]
    if junk:
        bmesh.ops.delete(bm, geom=list(set(junk)), context='VERTS')
    if len(bm.faces) < 4:
        bm.free()
        return None
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    if len(bm.faces) <= cap:
        return bm
    me = bpy.data.meshes.new('_far_tmp')
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new('_far_tmp', me)
    bpy.context.scene.collection.objects.link(ob)
    mod = ob.modifiers.new('dec', 'DECIMATE')
    mod.ratio = max(0.02, cap / max(1, len(me.polygons)))
    dg = bpy.context.evaluated_depsgraph_get()
    me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(me)
    bm = bmesh.new()
    bm.from_mesh(me2)
    bpy.data.meshes.remove(me2)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    if len(bm.faces) < 4 or len(bm.faces) > cap * 1.6:
        bm.free()
        return None
    return bm


def build_far(parts, name, budget=FAR_BUDGET):
    """Statisches Fern-LOD: groesste Bauteile als konvexe Huellen (dezimiert), mittlere als orientierte
    Quader, Winzlinge entfallen. Jede Huelle traegt die vorherrschende Palettenfarbe ihres Bauteils."""
    bpy.context.view_layer.update()
    comps = []
    for o in parts:
        if o.type == 'MESH' and len(o.data.polygons):
            comps += _components(o)
    allp = [p for c in comps for p in c['pts']]
    size = max(max(p[i] for p in allp) - min(p[i] for p in allp) for i in range(3))
    for c in comps:
        lo = [min(p[i] for p in c['pts']) for i in range(3)]
        hi = [max(p[i] for p in c['pts']) for i in range(3)]
        e = sorted((hi[i] - lo[i] for i in range(3)), reverse=True)
        c['ext'] = e[0]
        c['score'] = e[0] * e[1] + e[1] * e[2] + e[0] * e[2]
    comps = [c for c in comps if c['ext'] > 0.05 * size]
    comps.sort(key=lambda c: -c['score'])
    V_, F_, UV_, MAT_ = [], [], [], []
    used = 0
    for i, c in enumerate(comps):
        if used + 12 > budget:
            break
        big = c['ext'] > 0.28 * size or i < 4
        cap = 44 if big else (20 if c['ext'] > 0.12 * size else 12)
        cap = min(cap, budget - used)
        bm = _hull(c['pts'], cap) if cap > 12 and len(c['pts']) >= 4 else None
        if bm is None:
            bm = _obb(c['pts'])
        vs, fs = _bm_to_lists(bm)
        bm.free()
        if used + len(fs) > budget:
            continue
        off = len(V_)
        V_ += vs
        for f in fs:
            F_.append([off + k for k in f])
            UV_.append(c['uv'])
            MAT_.append(c['mat'])
        used += len(fs)
    me = bpy.data.meshes.new(name)
    me.from_pydata(V_, [], F_)
    uvl = me.uv_layers.new(name='UVMap')
    mats = []
    for m in MAT_:
        if m not in mats:
            mats.append(m)
    for m in mats:
        me.materials.append(m)
    for p in me.polygons:
        p.material_index = mats.index(MAT_[p.index])
        for li in p.loop_indices:
            uvl.data[li].uv = UV_[p.index]
        p.use_smooth = False
    me.validate(clean_customdata=False)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ------------------------------------------------------------------ 1) Pick-up

PU_SW_C = Vector((-0.4, 0.36, 1.5))
PU_SW_N = tilt_n(48)
PU_HIP = Vector((-0.4, -0.2, 1.08))
PU_SLOT_Y, PU_FLOOR, PU_PER_LAYER, PU_SPACING, PU_LAYER = -1.55, 1.0, 4, 0.4, 0.3


def pickup_slots():
    """Wie FleetView._show_bed: 4 je Lage, 0,4 m quer, 0,3 m Lagenhoehe, Mitte 1,55 m hinter dem Ursprung."""
    out = []
    for k in range(20):
        layer, col = divmod(k, PU_PER_LAYER)
        out.append(Vector(((col - (PU_PER_LAYER - 1) * 0.5) * PU_SPACING, PU_SLOT_Y, PU_FLOOR + layer * PU_LAYER)))
    return out


def hero_pickup():
    P = KIT
    rig = V.build_pickup()
    arm, parts = rig.arm, rig.parts
    edit_bones(arm, [axis_bone('steering_column', PU_SW_C, PU_SW_N, 'chassis')])
    # Kabine: Rueck- und Seitenflaechen des Kabinenprismas werden Glas (Basis: nur die Frontscheibe)
    glassify(bpy.data.objects['body'], P, (-0.9, -0.56, 1.36), (0.9, 1.0, 1.9),
             lambda n: abs(n.x) > 0.9 or n.y < -0.9)
    mb = K.MB()
    # Ladeflaeche: Riffel, Zurrpunkte, Werkzeugkiste
    for x in (-0.6, -0.3, 0.0, 0.3, 0.6):
        box(mb, P, (x, -1.5, 1.025), (0.05, 1.9, 0.03), 'navy', 2)
    for s in (-1, 1):
        for y in (-0.82, -2.2):
            box(mb, P, (s * 0.8, y, 1.44), (0.04, 0.09, 0.09), 'steel')
    box(mb, P, (0, -0.69, 1.18), (1.56, 0.3, 0.32), 'steel', 3, bevel=0.15)
    box(mb, P, (0, -0.69, 1.345), (1.58, 0.32, 0.02), 'grey', 2)
    for s in (-1, 1):
        box(mb, P, (s * 0.5, -0.85, 1.26), (0.16, 0.03, 0.03), 'navy')
    # Heck: Rueckleuchten mit Gehaeuse, dritte Bremsleuchte, Kennzeichenfeld (leer), Anhaengerkupplung
    for s in (-1, 1):
        taillight(mb, P, (s * 0.87, -2.6, 1.3), 0.14, 0.28, (('red', 0.55), ('glow', 0.25), ('light', 0.2)))
    box(mb, P, (0, -0.56, 1.845), (0.36, 0.04, 0.05), 'red', emit=True)
    box(mb, P, (0, -2.72, 0.84), (0.42, 0.02, 0.14), 'cream', 4)
    box(mb, P, (0, -2.7, 0.68), (0.12, 0.1, 0.08), 'grey', 2)
    cyl(mb, P, (0, -2.73, 0.72), (0, -2.73, 0.79), 0.035, 6, 'steel')
    box(mb, P, (0, -2.53, 1.42), (0.36, 0.03, 0.05), 'navy')  # Griff Heckklappe
    # Auspuff, Schmutzfaenger
    cyl(mb, P, (0.55, -1.9, 0.5), (0.58, -2.62, 0.44), 0.045, 6, 'grey', 2, cap=False)
    cyl(mb, P, (0.58, -2.62, 0.44), (0.585, -2.68, 0.435), 0.056, 6, 'tire')
    for s in (-1, 1):
        box(mb, P, (s * 0.86, -2.02, 0.4), (0.3, 0.03, 0.38), 'tire')
        box(mb, P, (s * 0.86, 1.02, 0.44), (0.3, 0.03, 0.3), 'tire')
    # Dachtraeger mit Kanister und Plane, Antenne
    roof_rack(mb, P, 0.7, -0.5, 0.3, 2.03)
    box(mb, P, (0.4, -0.2, 2.19), (0.3, 0.46, 0.22), 'coral', 3, bevel=0.15)
    cyl(mb, P, (-0.6, -0.2, 2.16), (0.02, -0.2, 2.16), 0.1, 8, 'green', 2, cap_name='green')
    cyl(mb, P, (0.9, 1.25, 1.32), (0.9, 1.15, 2.45), 0.008, 4, 'tire', cap=False)
    # Rundumleuchte auf dem Ueberrollbuegel
    box(mb, P, (0, -0.8, 2.12), (0.3, 0.12, 0.03), 'navy', 2)
    bpos = beacon(mb, P, (0, -0.8, 2.135))
    # Innenraum: Armaturenbrett, Beifahrersitz
    box(mb, P, (0, 0.76, 1.4), (1.62, 0.32, 0.1), 'navy', 1)
    box(mb, P, (0.4, -0.4, 1.25), (0.46, 0.08, 0.36), 'navy', 1)
    add_part(P, mb, 'hero_detail', arm, 'chassis', parts)
    # Spanngurte ueber voller Ladung (eigenes Objekt, im Spiel mit der Ladung ein-/ausblenden)
    sm = K.MB()
    prof = [(-0.86, 1.5), (-0.84, 2.0), (-0.72, 2.44), (-0.45, 2.6), (0.45, 2.6), (0.72, 2.44), (0.84, 2.0),
            (0.86, 1.5)]
    for y in (-1.2, -1.9):
        strap(sm, P, [Vector((x, y, z)) for x, z in prof], 0.07, 0.02)
        box(sm, P, (0.86, y, 2.0), (0.06, 0.12, 0.16), 'grey', 2)
    add_part(P, sm, 'bed_straps', arm, 'chassis', parts)
    # Fahrer + Lenkrad
    dm = K.MB()
    hands = [rim_point(PU_SW_C, PU_SW_N, 0.17, a) for a in (math.radians(160), math.radians(20))]
    driver(dm, P, PU_HIP, 0.92, hands)
    add_part(P, dm, 'driver', arm, 'chassis', parts)
    wm = K.MB()
    steering_wheel(wm, P, PU_SW_C, PU_SW_N, 0.17)
    add_part(P, wm, 'steering_wheel', arm, 'steering_column', parts)
    # Empties
    emp = [KK.empty('beacon', bpos, arm, 'chassis'), KK.empty('driver_seat', PU_HIP, arm, 'chassis'),
           KK.empty('exhaust', (0.585, -2.7, 0.435), arm, 'chassis')]
    for k, p in enumerate(pickup_slots()):
        emp.append(KK.empty('log_slot_%02d' % k, p, arm, 'chassis'))
    for a in (bpy.data.actions['Drive'], bpy.data.actions['Idle']):
        strip_channels(a, ['steer_fl', 'steer_fr'])
    acts = [act_sel(arm, 'bounce', bounce_keys('chassis', 0.05, 0.02)),
            act_sel(arm, 'steer', steer_keys(['steer_fl', 'steer_fr'], 'steering_column', 0.45))]
    return dict(arm=arm, parts=parts, empties=emp, acts=acts, P=P,
                prev=('steer', 2), notes={'bed_straps': 'Spanngurte ueber voller Ladung, mit der Pritsche ein-/ausblenden',
                                          'log_slot_*': 'Stamm-Slots wie FleetView (4 je Lage, 0,4 m quer, 0,3 m Lagenhoehe)'})


# ------------------------------------------------------------------ 2) Planierraupe

DZ_HIP = Vector((0, -1.15, 2.06))


def hero_bulldozer():
    P = KIT
    rig = V.build_bulldozer()
    arm, parts = rig.arm, rig.parts
    mb = K.MB()
    box(mb, P, (0, -1.0, 2.845), (1.34, 1.34, 0.25), 'glass')  # Glas bis unters Dach
    # Haube: Lamellen, Vorabscheider, Regenklappe am Auspuff
    for k in range(5):
        box(mb, P, (0, 0.05 + k * 0.26, 2.165), (1.1, 0.07, 0.025), 'navy', 2)
    cyl(mb, P, (-0.45, 1.05, 2.15), (-0.45, 1.05, 2.5), 0.1, 8, 'navy', 2, cap_name='grey')
    box(mb, P, (0.42, 1.1, 2.88), (0.2, 0.2, 0.02), 'grey', 2)
    # Dach: Rundumleuchte, Arbeitsscheinwerfer nach hinten, Haltegriffe, Antenne
    bpos = beacon(mb, P, (-0.55, -1.5, 3.09), r=0.11, h=0.18)
    for s in (-1, 1):
        work_light(mb, P, (s * 0.5, -1.84, 3.0))
        cyl(mb, P, (s * 0.72, -1.72, 3.09), (s * 0.72, -0.3, 3.09), 0.025, 4, 'grey', 4, cap=False)
    cyl(mb, P, (0.6, -0.4, 3.09), (0.6, -0.45, 3.3), 0.008, 4, 'tire', cap=False)
    # Heck: Rueckleuchten, Tankdeckel, Trittstufen
    for s in (-1, 1):
        taillight(mb, P, (s * 0.65, -2.53, 1.45), 0.15, 0.16, (('red', 0.6), ('glow', 0.4)))
        box(mb, P, (s * 0.95, -2.2, 1.6), (0.12, 0.3, 0.04), 'navy', 2)
    cyl(mb, P, (0.5, -2.25, 1.5), (0.5, -2.25, 1.56), 0.07, 8, 'grey', 2)
    # Bedienkonsole mit zwei Joysticks (Raupen lenken per Hebel)
    tips = []
    for s in (-1, 1):
        a, b = Vector((s * 0.32, -0.75, 2.06)), Vector((s * 0.3, -0.72, 2.32))
        box(mb, P, (s * 0.32, -0.8, 2.12), (0.14, 0.24, 0.14), 'navy', 1)
        cyl(mb, P, a, b, 0.018, 4, 'grey', 1, cap=False)
        ball(mb, P, b, 0.035, 'tire', sub=0)
        tips.append(b)
    box(mb, P, (0, -0.4, 2.2), (1.2, 0.12, 0.3), 'navy', 1)  # Armaturen vorn
    add_part(P, mb, 'hero_detail', arm, 'hull', parts)
    dm = K.MB()
    driver(dm, P, DZ_HIP, 0.8, tips)
    add_part(P, dm, 'driver', arm, 'hull', parts)
    emp = [KK.empty('beacon', bpos, arm, 'hull'), KK.empty('driver_seat', DZ_HIP, arm, 'hull'),
           KK.empty('exhaust', (0.42, 1.1, 2.9), arm, 'hull')]
    acts = [act_sel(arm, 'bounce', bounce_keys('hull', 0.03, 0.015))]
    return dict(arm=arm, parts=parts, empties=emp, acts=acts, P=P, prev=('BladeDown', 18),
                notes={'steer': 'keine: Kettenfahrzeug lenkt ueber die Ketten (Joysticks statt Lenkrad)'})


# ------------------------------------------------------------------ 3) Holztransporter

LT_SW_C = Vector((-0.5, 4.98, 2.2))
LT_SW_N = tilt_n(35)
LT_HIP = Vector((-0.5, 4.45, 1.86))


def hero_truck_cab(P):
    """Wie V.truck_cab, aber Kabine oben als echtes Glasvolumen mit Saeulen (Fahrer sichtbar)."""
    mb = K.MB()
    V.prism(mb, [(5.1, 1.0), (6.92, 1.0), (7.0, 1.72), (6.82, 2.04), (5.1, 2.16)], -0.86, 0.86, KK.flat('coral'))
    box(mb, P, (0, 6.98, 1.45), (1.2, 0.08, 0.62), 'steel')
    for k in range(5):
        box(mb, P, (0, 7.02, 1.2 + k * 0.12), (1.1, 0.04, 0.04), 'grey', 1)
    box(mb, P, (0, 7.08, 0.85), (2.36, 0.26, 0.3), 'steel', bevel=0.3)
    for s in (-1, 1):
        box(mb, P, (s * 0.86, 6.96, 1.38), (0.26, 0.1, 0.2), 'light', emit=True)
        box(mb, P, (s * 1.02, 5.7, 1.2), (0.6, 1.5, 0.12), 'navy', bevel=0.4)
        V.beam(mb, (s * 1.02, 6.42, 1.2), (s * 1.02, 6.7, 0.85), 0.6, 0.1, 'navy', bevel=0.3)
    # Kabine: unten Blech, oben Glas mit Saeulen, Dach
    box(mb, P, (0, 4.3, 1.6), (2.3, 1.7, 1.0), 'coral', bevel=0.18)
    box(mb, P, (0, 4.3, 2.5), (2.2, 1.6, 0.8), 'glass')
    for sx in (-1, 1):
        for y in (3.52, 5.08):
            box(mb, P, (sx * 1.08, y, 2.5), (0.14, 0.14, 0.8), 'coral')
    box(mb, P, (0, 4.3, 2.95), (2.3, 1.7, 0.12), 'coral', base=4, bevel=0.3)
    for s in (-1, 1):
        box(mb, P, (s * 1.165, 4.3, 1.62), (0.03, 1.66, 0.16), 'cream')
        box(mb, P, (s * 1.34, 5.0, 2.4), (0.08, 0.1, 0.42), 'navy')
        KK.cyl(mb, (s * 1.05, 3.32, 1.15), (s * 1.05, 3.32, 3.45), 0.09, 6, 'steel', cap=False)
        KK.cyl(mb, (s * 1.05, 3.32, 3.45), (s * 1.05, 3.32, 3.5), 0.1, 6, 'tire')
        KK.cyl(mb, (s * 0.95, 3.6, 0.9), (s * 0.95, 4.9, 0.9), 0.3, 10, 'steel', cap_name='grey')
    box(mb, P, (0, 5.18, 2.98), (2.2, 0.26, 0.1), 'cream', bevel=0.3)
    for x in (-0.4, 0.0, 0.4):
        box(mb, P, (x, 5.0, 3.05), (0.14, 0.1, 0.07), 'glow', emit=True)
    # Hero: Dachtraeger, Hupen, Rundumleuchte, Armaturen, Beifahrersitz
    roof_rack(mb, P, 0.9, 3.6, 4.85, 3.06, bars=2)
    for s in (-1, 1):
        cyl(mb, P, (s * 0.35, 4.2, 3.06), (s * 0.35, 4.7, 3.09), 0.05, 6, 'steel', r2=0.08)
    bpos = beacon(mb, P, (0, 3.75, 3.07), r=0.12, h=0.18)
    box(mb, P, (0, 5.0, 2.0), (2.0, 0.3, 0.14), 'navy', 1)
    box(mb, P, (0.5, 4.2, 2.15), (0.5, 0.1, 0.65), 'navy', 1)
    return mb, bpos


def hero_logging_truck():
    P = KIT
    rig = V.build_logging_truck()
    arm, parts = rig.arm, rig.parts
    old = bpy.data.objects['cab']
    parts.remove(old)
    bpy.data.objects.remove(old, do_unlink=True)
    wf = V.LT_AX['f']
    edit_bones(arm, [up_bone('steer_fl', (-V.LT_X, wf, V.LT_WR), 'root'),
                     up_bone('steer_fr', (V.LT_X, wf, V.LT_WR), 'root'),
                     axis_bone('steering_column', LT_SW_C, LT_SW_N, 'cab_pivot')],
               {'spin_fl': 'steer_fl', 'spin_fr': 'steer_fr'})
    cab_mb, bpos = hero_truck_cab(P)
    add_part(P, cab_mb, 'cab', arm, 'cab_pivot', parts)
    mb = K.MB()
    # Druckluftleitungen zum Auflieger
    for x, col in ((0.25, 'red'), (0.38, 'turq')):
        pts = [Vector((x, 3.22, 1.75)), Vector((x, 2.9, 1.5)), Vector((x, 2.5, 1.45)), Vector((x, 2.2, 1.5))]
        for a, b in zip(pts, pts[1:]):
            cyl(mb, P, a, b, 0.025, 4, col, cap=False)
    # Heck: Leuchtenleisten, Unterfahrschutz-Reflektoren, Warntafeln
    for s in (-1, 1):
        taillight(mb, P, (s * 0.95, -6.94, 1.05), 0.36, 0.13, (('red', 1.0),))
        box(mb, P, (s * 0.95 + s * 0.1, -6.975, 1.05), (0.1, 0.02, 0.11), 'glow', emit=True)
        box(mb, P, (s * 0.75, -6.92, 1.3), (0.4, 0.02, 0.18), 'coral', 4)
    # Rungen-Kappen, Zurrwinden an den Baenken
    for y in (0.9, -2.6, -6.1):
        for s in (-1, 1):
            cyl(mb, P, (s * 1.26, y, 1.4), (s * 1.36, y, 1.4), 0.08, 6, 'grey', 2)
    add_part(P, mb, 'hero_detail', arm, 'chassis', parts)
    sm = K.MB()
    prof = [(-1.16, 1.62), (-1.16, 2.0), (-0.88, 2.76), (-0.46, 3.2), (0.46, 3.2), (0.88, 2.76), (1.16, 2.0),
            (1.16, 1.62)]
    for y in (0.3, -1.6, -3.7, -5.6):
        strap(sm, P, [Vector((x, y, z)) for x, z in prof], 0.08, 0.025)
        box(sm, P, (1.17, y, 1.8), (0.07, 0.14, 0.18), 'grey', 2)
    add_part(P, sm, 'load_straps', arm, 'chassis', parts)
    dm = K.MB()
    hands = [rim_point(LT_SW_C, LT_SW_N, 0.2, a) for a in (math.radians(160), math.radians(20))]
    driver(dm, P, LT_HIP, 1.08, hands)
    add_part(P, dm, 'driver', arm, 'cab_pivot', parts)
    wm = K.MB()
    steering_wheel(wm, P, LT_SW_C, LT_SW_N, 0.2, column=0.4)
    add_part(P, wm, 'steering_wheel', arm, 'steering_column', parts)
    emp = [KK.empty('beacon', bpos, arm, 'cab_pivot'), KK.empty('driver_seat', LT_HIP, arm, 'cab_pivot'),
           KK.empty('exhaust', (1.05, 3.32, 3.52), arm, 'cab_pivot')]
    bk = bounce_keys('chassis', 0.04, 0.012)
    for f, pose in bk:
        t = f / 24
        pose['cab_pivot'] = {'rot': (0.012 * math.sin(TAU * 2 * t + 1.8) * math.sin(math.pi * t) ** 2, 0, 0)}
    acts = [act_sel(arm, 'bounce', bk),
            act_sel(arm, 'steer', steer_keys(['steer_fl', 'steer_fr'], 'steering_column', 0.42))]
    return dict(arm=arm, parts=parts, empties=emp, acts=acts, P=P, prev=('steer', 4),
                notes={'load_straps': 'Spanngurte ueber der Ladung, zusammen mit "load" ein-/ausblenden',
                       'cab': 'neu gebaut: Kabine oben als Glasvolumen mit Saeulen (gleiche Aussenmasse)'})


# ------------------------------------------------------------------ 4) Forwarder

FW_SW_C = Vector((0, 2.06, 2.2))
FW_SW_N = tilt_n(35)
FW_HIP = Vector((0, 1.62, 1.96))


def hero_forwarder():
    P = KIT
    rig = V.build_forwarder()
    arm, parts = rig.arm, rig.parts
    fx, fy = V.FW_W['fl']
    edit_bones(arm, [up_bone('steer_fl', (fx, fy, V.FW_WZ), 'root'), up_bone('steer_fr', (-fx, fy, V.FW_WZ), 'root'),
                     axis_bone('steering_column', FW_SW_C, FW_SW_N, 'chassis')],
               {'spin_fl': 'steer_fl', 'spin_fr': 'steer_fr'})
    mb = K.MB()
    bpos = beacon(mb, P, (-0.55, 1.2, 2.83), r=0.1, h=0.17)
    roof_rack(mb, P, 0.66, 1.15, 2.4, 2.87, bars=2)
    for s in (-1, 1):
        work_light(mb, P, (s * 0.5, 0.87, 2.76))
        taillight(mb, P, (s * 0.6, -3.96, 1.0), 0.18, 0.14, (('red', 0.6), ('glow', 0.4)))
        box(mb, P, (s * V.FW_X, 1.72, 0.55), (0.5, 0.03, 0.5), 'tire')
    box(mb, P, (0, -3.96, 0.8), (1.4, 0.08, 0.16), 'navy', 2)
    box(mb, P, (0, -3.99, 0.8), (0.16, 0.06, 0.1), 'grey', 2)
    cyl(mb, P, (0.62, 1.4, 2.83), (0.62, 1.3, 3.6), 0.008, 4, 'tire', cap=False)
    # Ladeboden zwischen den Rungenbaenken (Sicht von oben)
    for x in (-0.6, 0.0, 0.6):
        box(mb, P, (x, -2.0, 1.27), (0.12, 2.9, 0.08), 'navy', 2)
    box(mb, P, (0, 2.62, 2.06), (1.3, 0.2, 0.14), 'navy', 1)  # Armaturen
    add_part(P, mb, 'hero_detail', arm, 'chassis', parts)
    dm = K.MB()
    hands = [rim_point(FW_SW_C, FW_SW_N, 0.16, a) for a in (math.radians(160), math.radians(20))]
    driver(dm, P, FW_HIP, 0.82, hands)
    add_part(P, dm, 'driver', arm, 'chassis', parts)
    wm = K.MB()
    steering_wheel(wm, P, FW_SW_C, FW_SW_N, 0.16, column=0.3)
    add_part(P, wm, 'steering_wheel', arm, 'steering_column', parts)
    emp = [KK.empty('beacon', bpos, arm, 'chassis'), KK.empty('driver_seat', FW_HIP, arm, 'chassis'),
           KK.empty('exhaust', (0.45, 3.0, 2.62), arm, 'chassis')]
    # load_logs: Kranzyklus aus "Load" (nur Kran- und Stamm-Bones) plus Einfedern beim Ablegen
    crane = ['slew', 'boom', 'stick', 'grapple_hang', 'rotator', 'claw_l_pivot', 'claw_r_pivot', 'log_carry']
    load = bpy.data.actions['Load']
    n = int(load.frame_range[1])
    keys = []
    for f in range(n + 1):
        KK.set_pose_from_action(arm, load, f)
        pose = {b: {'rot': tuple(arm.pose.bones[b].rotation_euler)} for b in crane}
        pose['log_carry']['loc'] = tuple(arm.pose.bones['log_carry'].location)
        sq = -0.045 * math.sin(math.pi * (f - 92) / 20) if 92 <= f <= 112 else 0.0
        pose['chassis'] = {'loc': L(0, 0, sq)}
        keys.append((f, pose))
    arm.animation_data.action = None
    KK.rest_pose(arm)
    acts = [act_sel(arm, 'bounce', bounce_keys('chassis', 0.045, 0.015)),
            act_sel(arm, 'steer', steer_keys(['steer_fl', 'steer_fr'], 'steering_column', 0.45)),
            act_sel(arm, 'load_logs', keys)]
    return dict(arm=arm, parts=parts, empties=emp, acts=acts, P=P, prev=('load_logs', 66),
                notes={'load_logs': 'Kran greift den Stamm neben der Maschine und legt ihn in den Rungenkorb (120 Frames), Maschine federt beim Ablegen ein',
                       'steer': 'Vorderraeder lenken (Knicklenkung vereinfacht)'})


# ------------------------------------------------------------------ 5) Harvester (Maschinen-Palette)

HV_SW_C = Vector((-0.35, 2.55, 2.98))
HV_SW_N = tilt_n(38)
HV_HIP = Vector((-0.35, 1.92, 2.62))


def hero_harvester():
    P = MACH
    arm, parts, _acts = M.build_harvester()
    edit_bones(arm, [up_bone('steer_fl', (M.WHEELS['wheel_fl'][0], M.WHEELS['wheel_fl'][1], M.WHEEL_R), 'root', 0.4),
                     up_bone('steer_fr', (M.WHEELS['wheel_fr'][0], M.WHEELS['wheel_fr'][1], M.WHEEL_R), 'root', 0.4),
                     axis_bone('steering_column', HV_SW_C, HV_SW_N, 'body')],
               {'wheel_fl': 'steer_fl', 'wheel_fr': 'steer_fr'})
    mb = K.MB()
    bpos = beacon(mb, P, (0.15, 1.5, 3.6), r=0.12, h=0.16)
    for s in (-1, 1):
        box(mb, P, (s * 0.9, -3.745, 2.45), (0.26, 0.04, 0.18), 'navy', 2)
        box(mb, P, (s * 1.25, -3.5, 0.5), (0.5, 0.03, 0.5), 'tire')
        box(mb, P, (-0.35 + s * 0.72, 2.1, 3.62), (0.05, 1.7, 0.04), 'grey', 2)
        work_light(mb, P, (-0.35 + s * 0.5, 1.12, 3.5))
    add_part(P, mb, 'hero_detail', arm, 'body', parts)
    dm = K.MB()
    hands = [rim_point(HV_SW_C, HV_SW_N, 0.15, a) for a in (math.radians(160), math.radians(20))]
    driver(dm, P, HV_HIP, 0.88, hands, head_sub=0, seat=False)
    add_part(P, dm, 'driver', arm, 'body', parts)
    wm = K.MB()
    steering_wheel(wm, P, HV_SW_C, HV_SW_N, 0.15, segs=8, column=0.28, spokes=False)
    add_part(P, wm, 'steering_wheel', arm, 'steering_column', parts)
    _, ps = M.crane_rest_points()
    emp = [KK.empty('beacon', bpos, arm, 'body'), KK.empty('driver_seat', HV_HIP, arm, 'body'),
           KK.empty('exhaust', (-0.75, -1.35, 3.43), arm, 'body'),
           KK.empty('grapple', ps + Vector((0, 0.42, -0.55)), arm, 'head'),
           KK.empty('tree_target', M.TREE_TARGET, arm, 'root')]
    # grab_tree: einschwenken, greifen, saegen, anheben/kippen, loslassen, zurueck in Ruhe
    tgt = M.head_pivot_for(M.TREE_TARGET)
    raised = tgt + Z * 1.6 - (tgt - M.P1).normalized() * 0.3
    mid = (M.P1 + tgt) / 2 + Z * 2.2
    lift = tgt + Z * 2.2 - (tgt - M.P1).normalized() * 0.6
    rest = {b: {'rot': (0, 0, 0)} for b in ('crane_base', 'boom', 'stick', 'head', 'claw_l', 'claw_r', 'saw')}
    swing = M.crane_pose(mid, 0.0)
    swing['crane_base'] = {'rot': (0, M.solve_crane(tgt)[0] * 0.7, 0)}
    cp = M.crane_pose
    keys = [(0, rest), (20, swing), (36, cp(raised, 0.0)), (48, cp(tgt, 0.0)), (58, cp(tgt, 1.05)),
            (62, cp(tgt, 1.0)), (66, cp(tgt, 1.0, math.radians(-20))), (74, cp(tgt, 1.0, math.radians(-115))),
            (82, cp(tgt, 1.0, 0.0)), (98, cp(lift, 1.0, 0, math.radians(10))),
            (118, cp(lift, 1.0, 0, math.radians(80))), (126, cp(lift, 0.2, 0, math.radians(80))), (150, rest)]
    keys = [(f, {b: p for b, p in pose.items() if b in rest}) for f, pose in keys]
    acts = [act_sel(arm, 'bounce', bounce_keys('body', 0.04, 0.012)),
            act_sel(arm, 'steer', steer_keys(['steer_fl', 'steer_fr'], 'steering_column', 0.4)),
            act_sel(arm, 'grab_tree', keys, interp='BEZIER')]
    return dict(arm=arm, parts=parts, empties=emp, acts=acts, P=P, prev=('grab_tree', 74),
                notes={'grab_tree': 'Kran schwenkt zum Baum (Empty tree_target), greift (Frame 58), saegt (66-82), hebt und kippt (98-118), laesst los (126), Ruhe (150)',
                       'grapple': 'Greifpunkt zwischen den Greiferarmen (folgt dem Kranarm)',
                       'palette': 'Harvester nutzt weiter die Maschinen-Palette (machine_palette)'})


# ------------------------------------------------------------------ 6) Hubschrauber

def hero_helicopter():
    P = KIT
    arm, parts = A.build_helicopter()
    body = bpy.data.objects['helicopter_body']
    tree = body_tree([body])
    hip = Vector((0.42, 3.05, 1.2))
    mb = K.MB()
    # Cockpit: Instrumentenbrett, Copilotensitz, Steuerknueppel (cyclic) und Pitchhebel
    box(mb, P, (0, 3.9, 1.75), (1.3, 0.14, 0.3), 'navy', 1)
    box(mb, P, (0, 3.82, 1.92), (1.4, 0.3, 0.05), 'navy', 0)
    box(mb, P, (-0.42, 2.85, 1.45), (0.46, 0.08, 0.6), 'navy', 1)
    stick = Vector((0.42, 3.42, 1.52))
    cyl(mb, P, (0.42, 3.46, 1.0), stick, 0.022, 4, 'grey', 1, cap=False)
    box(mb, P, stick + Z * 0.04, (0.05, 0.05, 0.1), 'tire')
    coll = Vector((0.16, 3.05, 1.38))
    cyl(mb, P, (0.16, 2.8, 1.05), coll, 0.02, 4, 'grey', 1, cap=False)
    # Oben: Rundumleuchte, Lufteinlass-Gitter, Handlaeufe, Antennen; Heckausleger mit Laufsteg
    zt = top_z(tree, 0, -1.9)
    bpos = beacon(mb, P, (0, -1.9, zt - 0.01), r=0.11, h=0.15, col='red')
    for s in (-1, 1):
        box(mb, P, (s * 0.685, -0.3, 3.2), (0.03, 0.7, 0.32), 'navy', 1)
        for y in (-0.5, -0.3, -0.1):
            box(mb, P, (s * 0.69, y, 3.2), (0.03, 0.05, 0.3), 'grey', 4)
        cyl(mb, P, (s * 0.72, 0.6, top_z(tree, s * 0.72, 0.6) + 0.07), (s * 0.72, 2.2, top_z(tree, s * 0.72, 2.2) + 0.07),
            0.025, 4, 'grey', 4, cap=False)
    for y, h in ((-3.6, 0.32), (-5.3, 0.22)):
        z = top_z(tree, 0, y)
        box(mb, P, (0, y, z + h / 2), (0.03, 0.22, h), 'navy', 2)
    for y in (-3.0, -4.2, -5.4):
        box(mb, P, (0, y, top_z(tree, 0, y) + 0.005), (0.22, 0.5, 0.02), 'navy', 1)
    for s in (-1, 1):  # Schiebetuer-Schiene
        box(mb, P, (s * 1.17, 0.1, 2.72), (0.04, 1.7, 0.04), 'grey', 2)
    ball(mb, P, (0, 3.95, 0.98), 0.17, 'navy', 2, sub=1)  # Kamerakugel
    add_part(P, mb, 'hero_detail', arm, 'b_root', parts)
    dm = K.MB()
    driver(dm, P, hip, 1.0, [coll + Z * 0.02, stick + Z * 0.03], vest='coral', hat='cream')
    add_part(P, dm, 'driver', arm, 'b_root', parts)
    emp = [KK.empty('beacon', bpos, arm, 'b_root'), KK.empty('driver_seat', hip, arm, 'b_root'),
           KK.empty('exhaust', (0.62, -2.45, 3.31), arm, 'b_root')]
    return dict(arm=arm, parts=parts, empties=emp, acts=[], P=P, prev=('RotorSpin', 3),
                notes={'driver': 'Pilot rechts mit Steuerknueppel (cyclic) und Pitchhebel statt Lenkrad'})


# ------------------------------------------------------------------ 7) Kleinflugzeug

def hero_small_plane():
    P = KIT
    arm, parts = A.build_small_plane()
    body = bpy.data.objects['small_plane_body']
    tree = body_tree([body])
    hip = Vector((-0.25, 1.45, 1.12))
    yc, yn = Vector((-0.25, 1.98, 1.56)), tilt_n(80)
    mb = K.MB()
    box(mb, P, (0, 2.2, 1.5), (1.1, 0.12, 0.26), 'navy', 1)
    box(mb, P, (0.25, 1.2, 1.38), (0.4, 0.08, 0.56), 'navy', 1)
    for x in (-0.25, 0.25):  # Steuerhoerner
        c = Vector((x, yc.y, yc.z))
        cyl(mb, P, c, c + Vector((0, 0.24, 0)), 0.02, 4, 'grey', 1, cap=False)
        box(mb, P, c, (0.26, 0.04, 0.05), 'navy', 2)
        for s in (-1, 1):
            box(mb, P, c + Vector((s * 0.13, -0.01, 0.06)), (0.04, 0.04, 0.14), 'tire')
    # Fluegel oben: Rundumleuchte, Tankdeckel, Klappen-/Querruderfugen, Trittflaechen
    zb = top_z(tree, 0, 0.9)
    bpos = beacon(mb, P, (0, 0.9, zb - 0.01), r=0.09, h=0.13, col='red')
    for s in (-1, 1):
        x0 = s * 1.6
        cyl(mb, P, (x0, 1.45, top_z(tree, x0, 1.45) - 0.005), (x0, 1.45, top_z(tree, x0, 1.45) + 0.02), 0.07, 8, 'grey', 2)
        for xa, xb, y in ((0.8, 3.0, 0.62), (3.1, 5.0, 0.7)):
            xm = s * (xa + xb) / 2
            box(mb, P, (xm, y, top_z(tree, xm, y) + 0.004), (xb - xa, 0.03, 0.012), 'navy', 2)
        xm = s * 0.95
        box(mb, P, (xm, 1.2, top_z(tree, xm, 1.2) + 0.006), (0.36, 1.0, 0.012), 'navy', 1)
        cyl(mb, P, (s * 3.5, 1.9, 2.42), (s * 3.5, 2.3, 2.42), 0.015, 4, 'steel', cap=False)
    for y, h in ((-0.9, 0.22), (-1.7, 0.3)):
        box(mb, P, (0, y, top_z(tree, 0, y) + h / 2 - 0.02), (0.025, 0.18, h), 'navy', 2)
    box(mb, P, (0, -2.0, top_z(tree, 0, -2.0) + 0.004), (0.1, 1.6, 0.012), 'coral', 3)  # Rueckenstreifen
    add_part(P, mb, 'hero_detail', arm, 'b_root', parts)
    dm = K.MB()
    driver(dm, P, hip, 0.95, [yc + Vector((-0.13, 0, 0.1)), yc + Vector((0.13, 0, 0.1))], vest='turq', hat='cream')
    add_part(P, dm, 'driver', arm, 'b_root', parts)
    emp = [KK.empty('beacon', bpos, arm, 'b_root'), KK.empty('driver_seat', hip, arm, 'b_root'),
           KK.empty('exhaust', (0.5, 2.95, 0.97), arm, 'b_root')]
    return dict(arm=arm, parts=parts, empties=emp, acts=[], P=P, prev=('PropSpin', 2),
                notes={'driver': 'Pilot links mit Steuerhorn'})


# ------------------------------------------------------------------ 8) Frachtjet

def hero_cargo_jet():
    P = KIT
    arm, parts = A.build_cargo_jet()
    body = bpy.data.objects['cargo_jet_body']
    tree = body_tree([body])
    mb = K.MB()
    box(mb, P, (0, 18.55, 5.05), (2.6, 0.3, 0.45), 'navy', 1)
    box(mb, P, (0, 18.35, 5.32), (2.7, 0.5, 0.06), 'navy', 0)
    hips = [Vector((-0.72, 17.55, 4.82)), Vector((0.72, 17.55, 4.82))]
    for hp in hips:
        c = hp + Vector((0, 0.6, 0.38))
        cyl(mb, P, c, c + Vector((0, 0.35, -0.1)), 0.03, 4, 'grey', 1, cap=False)
        box(mb, P, c, (0.34, 0.05, 0.06), 'navy', 2)
    # Rumpf oben: Rundumleuchte, Notausstiege, Antennen, Satcom-Kuppel
    zb = top_z(tree, 0, 12.0)
    bpos = beacon(mb, P, (0, 12.0, zb - 0.02), r=0.22, h=0.26, col='red')
    for y in (14.0, -3.2):
        box(mb, P, (0, y, top_z(tree, 0, y) + 0.005), (0.9, 1.0, 0.03), 'navy', 2)
    for y, h in ((10.0, 0.5), (-5.0, 0.4), (-9.5, 0.6)):
        box(mb, P, (0, y, top_z(tree, 0, y) + h / 2 - 0.05), (0.06, 0.4, h), 'navy', 2)
    ball(mb, P, (0, -7.0, top_z(tree, 0, -7.0)), 0.6, 'grey', 4, sub=1, sz=0.35)
    # Fluegel oben: Spoiler, Klappenfugen, Laufsteg-Linien, Tankstutzen
    for s in (-1, 1):
        for i in range(4):
            x = s * (3.8 + i * 2.2)
            t = max(0.0, (abs(x) - 2.0) / 18.0)
            le, ch = 3.6 - 2.3 * t, 6.0 - 3.6 * t
            y = le - 0.66 * ch
            box(mb, P, (x, y, top_z(tree, x, y) + 0.01), (2.0, 0.8, 0.03), 'grey', 2)
            yf = le - 0.86 * ch
            box(mb, P, (x, yf, top_z(tree, x, yf) + 0.01), (2.1, 0.06, 0.02), 'navy', 2)
        for y in (0.4, 2.2):
            xm = s * 5.0
            box(mb, P, (xm, y, top_z(tree, xm, y) + 0.01), (5.0, 0.05, 0.02), 'navy', 1)
        xm = s * 12.0
        cyl(mb, P, (xm, 1.2, top_z(tree, xm, 1.2) - 0.01), (xm, 1.2, top_z(tree, xm, 1.2) + 0.04), 0.12, 8, 'grey', 2)
    for s in (-1, 1):  # Triebwerke: Fugen der Schubumkehr
        x = s * A.J_ENG_X
        for zz in (A.J_ENG_Z + 1.3,):
            box(mb, P, (x, 1.2, zz + 0.12), (0.06, 1.6, 0.04), 'navy', 2)
    add_part(P, mb, 'hero_detail', arm, 'b_root', parts)
    dm = K.MB()
    for i, hp in enumerate(hips):
        c = hp + Vector((0, 0.6, 0.38))
        driver(dm, P, hp, 1.1, [c + Vector((-0.15, 0, 0.02)), c + Vector((0.15, 0, 0.02))], vest='navy', hat='cream')
    add_part(P, dm, 'driver', arm, 'b_root', parts)
    emp = [KK.empty('beacon', bpos, arm, 'b_root'), KK.empty('driver_seat', hips[0], arm, 'b_root'),
           KK.empty('copilot_seat', hips[1], arm, 'b_root'),
           KK.empty('exhaust_l', (-A.J_ENG_X, -0.55, A.J_ENG_Z), arm, 'b_root'),
           KK.empty('exhaust_r', (A.J_ENG_X, -0.55, A.J_ENG_Z), arm, 'b_root')]
    return dict(arm=arm, parts=parts, empties=emp, acts=[], P=P, prev=('RampOpen', 48),
                notes={'driver': 'zwei Piloten mit Steuerhoernern (driver_seat links, copilot_seat rechts)'})


# ------------------------------------------------------------------ 9) Raumgleiter

def hero_space_glider():
    P = KIT
    arm, parts, _a, _p = SC.build_glider()
    body = bpy.data.objects['glider_body']
    tree = body_tree([body])
    hip = Vector((0, 3.95, 2.98))
    mb = K.MB()
    stick = Vector((0.22, 4.4, 3.3))
    box(mb, P, (0, 5.0, 3.25), (1.0, 0.2, 0.3), 'navy', 1)
    box(mb, P, (0.22, 4.4, 3.08), (0.16, 0.2, 0.2), 'navy', 2)
    cyl(mb, P, (0.22, 4.4, 3.15), stick, 0.02, 4, 'grey', 1, cap=False)
    # Ruecken/Fluegel oben: Rundumleuchte, Wartungsklappe, Hitzekacheln, RCS-Duesen, Antenne
    zb = top_z(tree, 0, -3.5)
    bpos = beacon(mb, P, (0, -3.5, zb - 0.01), r=0.12, h=0.16, col='red')
    box(mb, P, (0, -0.6, top_z(tree, 0, -0.6) + 0.005), (0.8, 1.4, 0.03), 'grey', 2)
    for s in (-1, 1):
        for (x, y) in ((3.6, -5.0), (5.2, -5.6), (3.0, -2.2)):
            xx = s * x
            box(mb, P, (xx, y, top_z(tree, xx, y) + 0.006), (1.2, 1.4, 0.015), 'navy', 2)
        for y in (6.8, 7.4):
            box(mb, P, (s * 1.45, y, 2.2), (0.12, 0.25, 0.18), 'navy', 1)
    box(mb, P, (0, -6.6, top_z(tree, 0, -6.6) + 0.2), (0.03, 0.3, 0.4), 'navy', 2)
    add_part(P, mb, 'hero_detail', arm, 'root', parts)
    dm = K.MB()
    driver(dm, P, hip, 1.0, [hip + Vector((-0.2, 0.32, 0.18)), stick + Z * 0.02], vest='cream', astro=True)
    add_part(P, dm, 'driver', arm, 'root', parts)
    emp = [KK.empty('beacon', bpos, arm, 'root'), KK.empty('driver_seat', hip, arm, 'root'),
           KK.empty('exhaust_l', (SC.G_ENG[0][0], SC.G_NOZ_Y - 0.05, SC.G_ENG[0][1]), arm, 'root'),
           KK.empty('exhaust_r', (SC.G_ENG[1][0], SC.G_NOZ_Y - 0.05, SC.G_ENG[1][1]), arm, 'root')]
    return dict(arm=arm, parts=parts, empties=emp, acts=[], P=P, prev=('GearDown', 1),
                notes={'driver': 'Pilot im Raumanzug mit Sidestick'})


# ------------------------------------------------------------------ 10) Orbitalfaehre

def hero_orbital_shuttle():
    P = KIT
    arm, parts, _a, _p = SC.build_shuttle()
    sh = bpy.data.objects['shuttle']
    tree = body_tree([sh])
    SB = SC.SB
    mb = K.MB()
    ball(mb, P, (0, 9.2, SB + 3.72), 1.3, 'glass', sub=1, sz=0.42)  # groessere Kanzel
    hips = [Vector((-0.45, 9.25, SB + 3.28)), Vector((0.45, 9.25, SB + 3.28))]
    box(mb, P, (0, 9.95, SB + 3.7), (1.4, 0.2, 0.22), 'navy', 1)
    sticks = []
    for hp in hips:
        st = hp + Vector((0.18, 0.4, 0.3))
        cyl(mb, P, st - Z * 0.2, st, 0.02, 4, 'grey', 1, cap=False)
        sticks.append(st)
    zb = top_z(tree, 0, 7.2)
    bpos = beacon(mb, P, (0, 7.2, zb - 0.02), r=0.16, h=0.2, col='red')
    for s in (-1, 1):
        for y in (10.6, 11.0):
            box(mb, P, (s * 0.95, y, SB + 2.7), (0.2, 0.22, 0.16), 'navy', 1)
        box(mb, P, (s * 5.0, -6.0, top_z(tree, s * 5.0, -6.0) + 0.006), (2.4, 3.0, 0.015), 'grey', 4)
    for y, h in ((8.2, 0.35), (-8.0, 0.45)):
        box(mb, P, (0.6, y, top_z(tree, 0.6, y) + h / 2 - 0.05), (0.04, 0.3, h), 'navy', 2)
    add_part(P, mb, 'hero_detail', arm, 'shuttle', parts)
    dm = K.MB()
    for hp, st in zip(hips, sticks):
        driver(dm, P, hp, 1.0, [hp + Vector((-0.2, 0.32, 0.2)), st], vest='cream', astro=True, seat=False)
    add_part(P, dm, 'driver', arm, 'shuttle', parts)
    emp = [KK.empty('beacon', bpos, arm, 'shuttle'), KK.empty('driver_seat', hips[0], arm, 'shuttle'),
           KK.empty('copilot_seat', hips[1], arm, 'shuttle'),
           KK.empty('exhaust', (0, -12.65, SB + 3.1), arm, 'shuttle'),
           KK.empty('exhaust_l', (-1.15, -12.65, SB + 1.45), arm, 'shuttle'),
           KK.empty('exhaust_r', (1.15, -12.65, SB + 1.45), arm, 'shuttle')]
    return dict(arm=arm, parts=parts, empties=emp, acts=[], P=P, prev=('BayOpen', 40),
                notes={'driver': 'zwei Astronauten unter einer vergroesserten Glaskanzel (driver_seat links, copilot_seat rechts)',
                       'station': 'Station und Sonnensegel wie im Basismodell (Spiel blendet sie fuer die Faehre aus)'})


# ------------------------------------------------------------------ Liste

HEROES = [
    # id, folder, builder, budget, base model (repo-relativ), Bewegungs-Bone fuer Vorschau
    ('pickup', 'vehicles_hero', hero_pickup, GROUND_BUDGET, 'assets/models/vehicles/pickup.glb'),
    ('bulldozer', 'vehicles_hero', hero_bulldozer, GROUND_BUDGET, 'assets/models/vehicles/bulldozer.glb'),
    ('harvester', 'vehicles_hero', hero_harvester, GROUND_BUDGET, 'assets/models/machines/harvester.glb'),
    ('forwarder', 'vehicles_hero', hero_forwarder, GROUND_BUDGET, 'assets/models/vehicles/forwarder.glb'),
    ('logging_truck', 'vehicles_hero', hero_logging_truck, GROUND_BUDGET, 'assets/models/vehicles/logging_truck.glb'),
    ('helicopter', 'aircraft_hero', hero_helicopter, AIR_BUDGET, 'assets/models/aircraft/helicopter.glb'),
    ('small_plane', 'aircraft_hero', hero_small_plane, AIR_BUDGET, 'assets/models/aircraft/small_plane.glb'),
    ('cargo_jet', 'aircraft_hero', hero_cargo_jet, AIR_BUDGET, 'assets/models/aircraft/cargo_jet.glb'),
    ('space_glider', 'spacecraft_hero', hero_space_glider, AIR_BUDGET, 'assets/models/spacecraft/space_glider.glb'),
    ('orbital_shuttle', 'spacecraft_hero', hero_orbital_shuttle, AIR_BUDGET, 'assets/models/spacecraft/orbital_shuttle.glb'),
]

ACTION_DOC = {
    'bounce': 'Federung (24 Frames, Loop, nur Fahrwerks-/Aufbau-Bone)',
    'steer': 'Lenkeinschlag vorn: Frame 0 voll links, 12 geradeaus, 24 voll rechts (Zeit je Einschlag setzen); dreht auch das Lenkrad',
    'grab_tree': 'Harvester-Kran: greifen, saegen, anheben, loslassen (150 Frames)',
    'load_logs': 'Forwarder-Kran laedt einen Stamm in den Rungenkorb (120 Frames)',
}


def glb_json(path):
    with open(path, 'rb') as fh:
        data = fh.read()
    ln = struct.unpack_from('<I', data, 12)[0]
    return json.loads(data[20:20 + ln])


def vec(v):
    return [round(float(x), 3) for x in v]


def preview_logs(slots):
    out = []
    for i, p in enumerate(slots):
        mb = K.MB()
        r = 0.17
        KK.cyl(mb, (p.x, p.y - 0.56, p.z + r), (p.x, p.y + 0.56, p.z + r), r, 8, 'wood', base=3, cap_name='cream')
        out.append(KK.build(mb, '_prev_log_%02d' % i))
    return out


def render_panels(vid, h, rep, far, extra=()):
    """Drei Panels wie die Verfolgerkamera (35 Grad von hinten oben): Ruhe, Aktion (hinten links), Fern-LOD."""
    os.makedirs(TMP, exist_ok=True)
    arm = h['arm']
    mn, mx = Vector(rep['min_xyz']), Vector(rep['max_xyz'])
    if vid == 'orbital_shuttle':  # nur Faehre zeigen (Station ausblenden wie im Spiel)
        for n in ('station', 'solar_1', 'solar_2', 'solar_3', 'solar_4'):
            o = bpy.data.objects.get(n)
            if o:
                o.hide_render = True
        mn, mx = Vector((-9.0, -12.7, 7.0)), Vector((9.0, 12.4, 16.0))
    size = mx - mn
    ctr = (mn + mx) / 2
    el = math.radians(PREVIEW_ELEV)
    vert = size.y * math.sin(el) + size.z * math.cos(el)
    w = max(size.x * 1.12, vert * 1.25 * 4 / 3) + 0.4
    res = (640, 480)
    shots = []
    far.hide_render = True

    def shot(tag, yaw, label):
        yw = math.radians(yaw)
        up = Vector((-math.sin(yw) * math.sin(el), math.cos(yw) * math.sin(el), math.cos(el)))
        t = KK.title(label, ctr + up * (w * 0.75 * 0.41), w * 0.04, rot_z=yw)
        t.rotation_euler = (math.radians(90) - el, 0, yw)
        p = os.path.join(TMP, '_h_%s_%s.png' % (vid, tag))
        KK.render_view(ctr, w, res, p, elev_deg=PREVIEW_ELEV, yaw_deg=yaw)
        KK.remove([t])
        shots.append(p)
    preview_glass(True)
    KK.rest_pose(arm)
    shot('rest', 18, '%s_hero  %d tris' % (vid, rep['tris']))
    for o in extra:
        o.hide_render = True
    act_name, frame = h['prev']
    KK.set_pose_from_action(arm, bpy.data.actions[act_name], frame)
    shot('act', -32, '%s: %s' % (vid, act_name))
    arm.animation_data.action = None
    KK.rest_pose(arm)
    for o in h['parts']:
        o.hide_render = True
    far.hide_render = False
    shot('far', 18, '%s_hero_far  %d tris' % (vid, rep['far_tris']))
    preview_glass(False)
    return shots


def preview_glass(on):
    """Nur fuer die Workbench-Vorschau: Workbench zeigt Alpha nur ueber eine Bildtextur. Die Textur wird
    vor dem Export nie angelegt (im GLB bleibt "glass" ein reines Farbmaterial mit Alpha)."""
    m = glass_material()
    nt = m.node_tree
    old = nt.nodes.get('_prev_alpha')
    if old:
        nt.nodes.remove(old)
    if not on:
        return
    img = bpy.data.images.get('_prev_glass') or bpy.data.images.new('_prev_glass', 2, 2, alpha=True)
    img.pixels[:] = list(m.diffuse_color[:3]) + [GLASS_ALPHA] + (list(m.diffuse_color[:3]) + [GLASS_ALPHA]) * 3
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.name = '_prev_alpha'
    tex.image = img
    nt.nodes.active = tex


def run(do_preview=True, only=None):
    os.makedirs(TMP, exist_ok=True)
    manifests = defaultdict(dict)
    shots = []
    summary = {}
    for vid, folder, builder, budget, base_model in HEROES:
        if only and vid not in only:
            continue
        out_dir = os.path.join(ROOT, 'assets', 'models', folder)
        os.makedirs(out_dir, exist_ok=True)
        h = builder()
        arm, parts, emp = h['arm'], h['parts'], h['empties']
        KK.stash_actions(arm, h['acts'])
        KK.rest_pose(arm)
        glass_faces = apply_glass(parts, h['P'])
        rep = KK.report(parts, budget, arm)
        hid = vid + '_hero'
        path = os.path.join(out_dir, hid + '.glb')
        KK.export([arm] + parts + emp, path)
        js = glb_json(path)
        far = build_far(parts, hid + '_far')
        far_tris = K.tri_count(far)
        fpath = os.path.join(out_dir, hid + '_far.glb')
        K.export_glb([far], fpath, animations=False)
        rep['far_tris'] = far_tris
        mats = {m.get('name'): m.get('alphaMode', 'OPAQUE') for m in js.get('materials', [])}
        anims = [a.get('name') for a in js.get('animations', [])]
        nodes = [n.get('name') for n in js.get('nodes', [])]
        fb = [vec(far.matrix_world @ Vector(c)) for c in far.bound_box]
        fmin = [min(c[i] for c in fb) for i in range(3)]
        fmax = [max(c[i] for c in fb) for i in range(3)]
        manifests[folder][hid] = {
            'base_id': vid, 'base_model': base_model, 'file': hid + '.glb', 'far': hid + '_far',
            'tris': rep['tris'], 'budget': budget, 'size_xyz': rep['size_xyz'], 'min_xyz': rep['min_xyz'],
            'max_xyz': rep['max_xyz'],
            'origin': 'Bodenmitte (wie Basismodell), Front +Y in Blender = -Z in Godot',
            'empties': {e.name: vec(e.matrix_world.translation) for e in emp},
            'empty_bones': {e.name: e.parent_bone for e in emp},
            'actions': anims, 'new_actions': {a.name: ACTION_DOC.get(a.name, '') for a in h['acts']},
            'pivots': {b.name: vec(b.head_local) for b in arm.data.bones},
            'materials': mats, 'glass_faces': glass_faces, 'glass_alpha': GLASS_ALPHA,
            'notes': h.get('notes', {}),
        }
        manifests[folder][hid + '_far'] = {
            'base_id': vid, 'file': hid + '_far.glb', 'tris': far_tris, 'budget': FAR_BUDGET,
            'size_xyz': [round(fmax[i] - fmin[i], 2) for i in range(3)], 'min_xyz': fmin, 'max_xyz': fmax,
            'empties': {}, 'actions': [], 'pivots': {hid + '_far': [0.0, 0.0, 0.0]},
        }
        checks = {
            'tris_ok': rep['tris'] <= budget, 'far_ok': far_tris <= FAR_BUDGET,
            'glass_blend': mats.get('glass') == 'BLEND',
            'empties_in_glb': all(e.name in nodes for e in emp),
            'new_actions_in_glb': all(a.name in anims for a in h['acts']),
        }
        summary[vid] = dict(tris=rep['tris'], far=far_tris, size=rep['size_xyz'], anims=anims, glass=glass_faces,
                            checks=checks)
        print('HERO', vid, json.dumps(summary[vid]))
        if do_preview:
            extra = []
            if vid == 'pickup':
                extra = preview_logs(pickup_slots())
            shots += render_panels(vid, h, rep, far, extra)
    for folder, models in manifests.items():
        mpath = os.path.join(ROOT, 'assets', 'models', folder, 'manifest.json')
        old = {}
        if os.path.exists(mpath):
            with open(mpath, encoding='utf-8') as fh:
                old = json.load(fh).get('models', {})
        old.update(models)
        with open(mpath, 'w', encoding='utf-8') as fh:
            json.dump({'generated_by': 'scripts/blender/vehicles_hero.py', 'license': 'CC0',
                       'coords': 'Blender: x rechts, y vorn, z oben, Meter (Godot: x, z, -y)',
                       'camera': 'Hero-Varianten fuer die Third-Person-Verfolgerkamera (35 Grad von hinten oben)',
                       'models': dict(sorted(old.items()))}, fh, indent=1, ensure_ascii=False)
    if do_preview and shots:
        KK.grid_images(shots, PREV, 6, max_width=3840)
    with open(os.path.join(TMP, 'report.json'), 'w') as fh:
        json.dump(summary, fh, indent=1)
    return summary


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    _only = [a for a in _args if a in [h[0] for h in HEROES]]
    run('nopreview' not in _args, _only or None)
    print('DONE')
