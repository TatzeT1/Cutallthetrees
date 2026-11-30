"""KAHLSCHLAG – gemeinsame Helfer fuer das Werk-Kit (Werk, Gueter, Strom, Gelaende, Gadgets, Kulisse).

Wird von tools/blender/werk_*.py importiert. Eigene Arbeit, CC0.

Konventionen (wie build-kit/feierabend-kit):
- Meter, Blender Z-up (glTF-Export Y-up), Front = +Y (wird in Godot -Z), Ursprung unten mittig.
- Eine gemeinsame 256x256-Palette `build_palette` (kahl_kit.BIG_FAMILIES/BIG_SINGLES), flache Farben.
- Bewegte Teile = eigene Objekte, Ursprung an der Drehachse, per Bone-Parenting an einer Armatur.
  Actions werden als NLA-Strips gestasht -> glTF-Animationen mit genau ihrem Namen.
- Empties (Andockpunkte) werden als glTF-Nodes exportiert.

Ein Modell wird als dict beschrieben und mit build_model(spec) gebaut, exportiert und gerendert:
    spec = {
      'name': 'sawmill', 'dir': 'factory', 'budget': (1500, 3000),
      'bones': [('saw', pivot, tail, 'root'), ...],            # root wird automatisch angelegt
      'parts': [('sawmill_body', mb, None, 'root'), ('saw_blade', mb, pivot, 'saw'), ...],
      'empties': [('in', (x, y, z), 'root'), ...],
      'actions': {'work': (fn(t)->pose, frames, linear), 'idle': ...},  # optional
      'footprint': (xmin, xmax, ymin, ymax),                    # optional, nur XY
      'view': {...}                                             # optional (Vorschau)
    }
Mesh-Koordinaten werden in Weltkoordinaten geschrieben; ist ein Pivot angegeben, wird das Mesh so
verschoben, dass der Objekt-Ursprung auf dem Pivot liegt.
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

_HERE = os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.'))))
ROOT = os.path.abspath(os.path.join(_HERE, '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'scripts', 'blender'))
import importlib  # noqa: E402

import kahl_kit as KK  # noqa: E402

importlib.reload(KK)
K = KK.K
KK.use_big_palette()
C, box, cyl, flat = KK.C, KK.box, KK.cyl, KK.flat

FPS = 24
LOOP = 48            # 2 s
BELT_Z = 0.8         # Bandhoehe
CELL = 2.0           # 1 Feld = 2 x 2 m
MODELS = os.path.join(ROOT, 'assets', 'models')
ART = os.path.join(ROOT, 'docs', 'art')
TMP = os.path.join(ROOT, 'build', 'tmp_werk')


# ------------------------------------------------------------------ Geometrie-Helfer

def lathe(mb, M, prof, sides, cells, phase=0.0):
    """Drehkoerper um lokale Z der Matrix M (oder Mittelpunkt-Tupel). prof: [(r, z), ...];
    r == 0 -> Polpunkt. cells: Liste je Segment oder eine Zelle."""
    if not isinstance(M, Matrix):
        M = Matrix.Translation(Vector(M))
    rings = []
    for r, z in prof:
        if r <= 1e-6:
            rings.append([mb.vert(M @ Vector((0, 0, z)))])
        else:
            rings.append([mb.vert(M @ Vector((r * math.cos(2 * math.pi * k / sides + phase),
                                                r * math.sin(2 * math.pi * k / sides + phase), z)))
                          for k in range(sides)])
    # Flaechen explizit nach aussen orientieren: Profil-Normale (dz, -dr) (Material rechts der Laufrichtung)
    for i in range(len(prof) - 1):
        cell = cells[i] if isinstance(cells, list) else cells
        a, b = rings[i], rings[i + 1]
        (r0, z0), (r1, z1) = prof[i], prof[i + 1]
        nr, nz = (z1 - z0), -(r1 - r0)
        for k in range(sides):
            k2 = (k + 1) % sides
            if len(a) == 1:
                idx = [a[0], b[k2], b[k]]
            elif len(b) == 1:
                idx = [a[k], a[k2], b[0]]
            else:
                idx = [a[k], a[k2], b[k2], b[k]]
            pts = [mb.v[j] for j in idx]
            c = sum(pts, Vector()) / len(pts)
            loc = M.inverted() @ c
            rad = Vector((loc.x, loc.y, 0))
            rad = rad.normalized() if rad.length > 1e-9 else Vector((0, 0, 0))
            n_loc = rad * nr + Vector((0, 0, nz))
            n = (M.to_3x3() @ n_loc)
            if n.length < 1e-9:
                mb.f.append((idx, cell, False))
                continue
            mb.face(idx, cell, False, inside=c - n.normalized() * 0.01)
    return rings


def axis_M(center, axis):
    """Matrix mit lokalem +Z entlang axis."""
    z = Vector(axis).normalized()
    x = Vector((1, 0, 0)) if abs(z.x) < 0.9 else Vector((0, 1, 0))
    x = (x - z * x.dot(z)).normalized()
    y = z.cross(x)
    M = Matrix((x, y, z)).transposed().to_4x4()
    M.translation = Vector(center)
    return M


def cylinder(mb, a, b, r, sides, name, base=3, cap=True, r2=None, cap_name=None, phase=None):
    """Geschlossener Zylinder/Kegelstumpf von a nach b mit flachen Deckeln."""
    a, b = Vector(a), Vector(b)
    L = (b - a).length
    M = axis_M(a, b - a)
    rb = r if r2 is None else r2
    cs = C(name, base)
    cc = C(cap_name or name, base + 1) if KK.PAL.has_family(cap_name or name) else C(cap_name or name)
    if cap:
        prof = [(0, 0), (r, 0), (rb, L), (0, L)]
        cells = [cc, cs, cc]
    else:
        prof = [(r, 0), (rb, L)]
        cells = [cs]
    return lathe(mb, M, prof, sides, cells, phase=(math.pi / sides if phase is None else phase))


def beam(mb, a, b, w, d, name, base=3, x_hint=(1, 0, 0)):
    """Kantholz/Profil von a nach b (Breite w entlang x_hint, Tiefe d)."""
    a, b = Vector(a), Vector(b)
    ax = (b - a).normalized()
    if abs(ax.dot(Vector(x_hint).normalized())) > 0.99:   # Hinweis parallel zur Achse -> anderen nehmen
        x_hint = (0, 0, 1) if abs(ax.z) < 0.9 else (0, 1, 0)
    Mx = K.frame_matrix((a + b) / 2, b - a, x_hint)
    KK.box_m(mb, Mx, (w, (b - a).length, d), name, base, bevel=0)


def prism(mb, poly, ext, name, base=3):
    """Planares Polygon (auch konkav) um ext extrudiert; Flaechen nach aussen orientiert."""
    poly = [Vector(p) for p in poly]
    ext = Vector(ext)
    if K.newell(poly).dot(ext) < 0:
        poly.reverse()
    a = [mb.vert(p) for p in poly]
    b = [mb.vert(p + ext) for p in poly]
    fn = flat(name, base)

    def emit(idx):
        mb.f.append((idx, fn(mb.normal(idx)), False))
    emit(list(reversed(a)))
    emit(b)
    for i in range(len(a)):
        j = (i + 1) % len(a)
        emit([a[i], a[j], b[j], b[i]])


def pipe(mb, pts, r, name='steel', base=3, sides=6, cap=True):
    cell = C(name, base)
    capc = C(name, base + 1) if KK.PAL.has_family(name) else cell
    K.add_tube(mb, pts, [r] * len(pts), sides, lambda k, i: cell,
               cap_cell=capc if cap else None, cap_start_cell=capc if cap else None)


def quad(mb, pts, cell, inside):
    """Einzelne Flaeche (z.B. Dachflaeche); inside = Punkt hinter der Flaeche."""
    idx = [mb.vert(p) for p in pts]
    mb.face(idx, cell, False, inside=inside)


def hazard_bar(mb, center, size, axis='X', n=None, a='signal', b='black'):
    """Gelb-schwarzer Warnstreifen als Folge von Quadern entlang axis (X, Y oder Z)."""
    c = Vector(center)
    i = {'X': 0, 'Y': 1, 'Z': 2}[axis]
    L = size[i]
    n = n or max(2, int(round(L / 0.12)))
    seg = L / n
    for k in range(n):
        p = c.copy()
        p[i] = c[i] - L / 2 + seg * (k + 0.5)
        s = list(size)
        s[i] = seg
        box(mb, p, s, a if k % 2 == 0 else b, 4 if k % 2 == 0 else 3, bevel=0)


TEXT_FACES = {}


def text(mb, s, pos, height, cell, facing='+Y', yaw=None, M=None, align='CENTER'):
    """Schrift als Geometrie (eigene 5x7-Blockschrift). facing: '+Y', '-Y', '+X', '-X', 'UP'.
    Gibt die Textbreite zurueck."""
    if M is None:
        rz = {'+Y': 0.0, '-Y': math.pi, '+X': -math.pi / 2, '-X': math.pi / 2, 'UP': 0.0}[facing]
        if yaw is not None:
            rz = yaw
        M = Matrix.Translation(Vector(pos)) @ Matrix.Rotation(rz, 4, 'Z')
        if facing == 'UP':
            M = Matrix.Translation(Vector(pos)) @ Matrix.Rotation(math.pi / 2, 4, 'X')   # lokal +Y -> Welt +Z
    n0 = len(mb.f)
    w = KK.add_text_flat(mb, s, M, height, cell, align=align)
    TEXT_FACES.setdefault(id(mb), []).append((n0, len(mb.f), (M.to_3x3() @ Vector((0, 1, 0))).normalized(), True))
    return w


def text_width(s, height):
    return KK.text_rects(s, height)[1]


def sign(mb, s, pos, height, facing='+Y', bg='white', fg=('navy', 3), pad=0.08, depth=0.04, border=None,
         lines=None):
    """Schild: Platte + Text. pos = Mitte der Vorderflaeche. lines: mehrere Zeilen (oben nach unten)."""
    lines = lines or [s]
    w = max(text_width(t, height) for t in lines) + 2 * pad
    lh = height * 1.5
    h = lh * (len(lines) - 1) + height + 2 * pad
    rz = {'+Y': 0.0, '-Y': math.pi, '+X': -math.pi / 2, '-X': math.pi / 2}[facing]
    R = Matrix.Rotation(rz, 4, 'Z')
    P = Vector(pos)
    Mb = Matrix.Translation(P) @ R
    KK.box_m(mb, Mb, (w, depth, h), bg, 4 if KK.PAL.has_family(bg) else 3, bevel=0, offset=(0, -depth / 2, 0))
    if border:
        KK.box_m(mb, Mb, (w + 0.04, depth * 0.8, h + 0.04), border, 3, bevel=0, offset=(0, -depth / 2 - 0.005, 0))
    fgc = C(*fg) if isinstance(fg, tuple) else C(fg)
    z0 = h / 2 - pad - height
    for i, t in enumerate(lines):
        M = Matrix.Translation(P + R.to_3x3() @ Vector((0, 0.001, z0 - i * lh))) @ R
        text(mb, t, None, height, fgc, M=M)
    return w, h


# ------------------------------------------------------------------ Industrie-Vokabular

def port(mb, center, facing, w=0.9, h=0.7, depth=0.35, frame='orange', hood=True, chute=0.0):
    """Deutlich erkennbare Oeffnung (Klappe/Schacht) mit Mitte `center` (auf Bandhoehe) in einer Wand,
    die nach `facing` zeigt ('+Y', '-Y', '+X', '-X'). Die Rahmen-Vorderkante liegt genau auf `center`
    (= Feldgrenze), alles andere dahinter. chute = Laenge der Schacht-Waende bis zum Gehaeuse."""
    c = Vector(center)
    rz = {'+Y': 0.0, '-Y': math.pi, '+X': -math.pi / 2, '-X': math.pi / 2}[facing]
    R = Matrix.Rotation(rz, 4, 'Z')
    M = Matrix.Translation(c) @ R
    t = 0.08
    # Rahmen buendig mit `center` (lokal y 0 .. -0.1), Schacht-Inneres dahinter
    KK.box_m(mb, M, (w, depth, h), 'black', bevel=0, offset=(0, -depth / 2 - 0.03, 0))
    KK.box_m(mb, M, (w + 2 * t, 0.1, t), frame, 3, bevel=0, offset=(0, -0.05, h / 2 + t / 2))
    for s in (-1, 1):
        KK.box_m(mb, M, (t, 0.1, h + t), frame, 3, bevel=0, offset=(s * (w / 2 + t / 2), -0.05, t / 2))
    n = 6
    for k in range(n):
        KK.box_m(mb, M, ((w + 2 * t) / n, 0.1, t), 'signal' if k % 2 == 0 else 'black', 4 if k % 2 == 0 else 3,
                 bevel=0, offset=(-(w + 2 * t) / 2 + (w + 2 * t) / n * (k + 0.5), -0.05, -h / 2 - t / 2))
    if chute > 0:
        # Schacht-Waende (Blech) vom Rahmen bis zum Gehaeuse
        KK.box_m(mb, M, (w + 2 * t, chute, 0.04), 'blech', bevel=0, offset=(0, -0.1 - chute / 2, h / 2 + t - 0.02))
        for s in (-1, 1):
            KK.box_m(mb, M, (0.04, chute, h + 2 * t), 'blech', bevel=0,
                     offset=(s * (w / 2 + t - 0.02), -0.1 - chute / 2, 0))
        KK.box_m(mb, M, (w + 2 * t, chute, 0.04), 'blech_dark', bevel=0, offset=(0, -0.1 - chute / 2, -h / 2 - t + 0.02))
    if hood:
        # Gummi-Lamellenvorhang oben angeschlagen
        Mh = M @ Matrix.Translation((0, -0.12, h / 2)) @ Matrix.Rotation(0.3, 4, 'X')
        KK.box_m(mb, Mh, (w * 0.96, 0.02, h * 0.45), 'rubber', bevel=0, offset=(0, 0.0, -h * 0.225))


def plinth(mb, xmin, xmax, ymin, ymax, z=0.1, inset=0.05, name='concrete', base=4):
    box(mb, ((xmin + xmax) / 2, (ymin + ymax) / 2, z / 2), (xmax - xmin - 2 * inset, ymax - ymin - 2 * inset, z),
        name, base, bevel=0)


def panel_box(mb, center, size, name='blech', seams=True, seam_name='blech_dark', axis_faces=('+Y', '-Y', '+X', '-X')):
    """Blechgehaeuse mit Sicken (Fugen) auf den Seiten."""
    box(mb, center, size, name, bevel=0)
    if not seams:
        return
    cx, cy, cz = center
    sx, sy, sz = size
    nx = max(1, int(sx / 0.9))
    ny = max(1, int(sy / 0.9))
    for k in range(1, nx):
        x = cx - sx / 2 + sx * k / nx
        for s in (-1, 1):
            if ('+Y' if s > 0 else '-Y') in axis_faces:
                box(mb, (x, cy + s * (sy / 2 + 0.005), cz), (0.03, 0.01, sz * 0.96), seam_name, bevel=0)
    for k in range(1, ny):
        y = cy - sy / 2 + sy * k / ny
        for s in (-1, 1):
            if ('+X' if s > 0 else '-X') in axis_faces:
                box(mb, (cx + s * (sx / 2 + 0.005), y, cz), (0.01, 0.03, sz * 0.96), seam_name, bevel=0)


def stairs_rail(mb, a, b, h=1.0, name='signal'):
    """Gelaender von a nach b (Bodenpunkte), Pfosten + Handlauf."""
    a, b = Vector(a), Vector(b)
    n = max(2, int((b - a).length / 1.0) + 1)
    for k in range(n):
        p = a.lerp(b, k / (n - 1))
        box(mb, (p.x, p.y, p.z + h / 2), (0.05, 0.05, h), name, 3, bevel=0)
    beam(mb, a + Vector((0, 0, h)), b + Vector((0, 0, h)), 0.05, 0.05, name, 4)
    beam(mb, a + Vector((0, 0, h * 0.5)), b + Vector((0, 0, h * 0.5)), 0.04, 0.04, name, 3)


def lamp(mb, pos, facing='+Y'):
    """Rundumleuchte (orange, emissiv)."""
    x, y, z = pos
    cylinder(mb, (x, y, z), (x, y, z + 0.06), 0.07, 8, 'black')
    lathe(mb, (x, y, z + 0.06), [(0.06, 0), (0.06, 0.1), (0, 0.14)], 8, C('orange', emit=True))


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ Pruefungen

def mesh_checks(obj, mb=None):
    """Degenerierte Flaechen + Normalen (wie tools/blender/factory.py)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    text_bad = 0
    ranges = TEXT_FACES.get(id(mb), []) if mb is not None else []
    if ranges:
        bm.faces.ensure_lookup_table()
        dead = []
        for a, b, ref, _ in ranges:
            for i in range(a, b):
                f = bm.faces[i]
                text_bad += 0 if f.normal.dot(ref) > 0 else 1
                dead.append(f)
        bmesh.ops.delete(bm, geom=dead, context='FACES_ONLY')
    degenerate = sum(1 for f in bm.faces if f.calc_area() < 1e-8)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.normal_update()
    before = [f.normal.copy() for f in bm.faces]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    flipped = sum(1 for f, n in zip(bm.faces, before) if f.normal.dot(n) < 0)
    bm.free()
    return {'degenerate': degenerate, 'text_faces_wrong': text_bad, 'flipped': flipped}


# ------------------------------------------------------------------ Bandoberflaeche (eigene Textur)

def belt_material():
    """Material 'belt_surface' mit eigener kleiner Gummi-Textur (Querrippen), Wiederholung 1x pro Meter
    entlang V. Fuer Textur-Scrolling in Godot (uv1_offset.y)."""
    m = bpy.data.materials.get('belt_surface')
    if m is not None:
        return m
    size = 16
    img = bpy.data.images.new('belt_rubber', size, size, alpha=False)
    px = []
    for yy in range(size):
        for xx in range(size):
            rib = (yy % 8) in (0, 1)
            edge = xx in (0, size - 1)
            v = 0.16 if rib else 0.085
            if edge:
                v = 0.2
            px += [v, v, v * 1.05, 1.0]
    img.pixels[:] = px
    img.pack()
    return K.make_material('belt_surface', img)


def build_belt_surface(name, strip, pivot=(0, 0, 0)):
    """strip: Liste von (links, rechts, v) Punktpaaren entlang der Laufrichtung (Weltkoordinaten).
    Baut eine Oberseite + Seitenkanten mit UV (u quer 0..1, v = Laufweg in m)."""
    piv = Vector(pivot)
    verts, faces, uvs = [], [], []
    th = 0.03
    for i in range(len(strip) - 1):
        (l0, r0, v0), (l1, r1, v1) = strip[i], strip[i + 1]
        l0, r0, l1, r1 = (Vector(p) - piv for p in (l0, r0, l1, r1))
        base = len(verts)
        verts += [l0, r0, r1, l1]
        faces.append((base, base + 1, base + 2, base + 3))
        uvs.append([(0, v0), (1, v0), (1, v1), (0, v1)])
        # Seitenkanten (Bandwulst)
        for a0, a1 in ((l0, l1), (r1, r0)):
            b = len(verts)
            dn = Vector((0, 0, -th))
            verts += [a0, a1, a1 + dn, a0 + dn]
            faces.append((b, b + 1, b + 2, b + 3))
            uvs.append([(0, v0), (0, v1), (0.06, v1), (0.06, v0)])
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    uv = me.uv_layers.new(name='UVMap')
    for poly in me.polygons:
        for k, li in enumerate(poly.loop_indices):
            uv.data[li].uv = uvs[poly.index][k]
    me.materials.append(belt_material())
    # Oberseite nach oben ausrichten
    for poly in me.polygons:
        pass
    me.validate(clean_customdata=False)
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    for f in bm.faces:
        f.normal_update()
    up = [f for f in bm.faces if abs(f.normal.z) > 0.5]
    for f in up:
        if f.normal.z < 0:
            f.normal_flip()
    bm.to_mesh(me)
    bm.free()
    # UVs gingen bei to_mesh nicht verloren (Layer bleibt), Normale der Seiten: nach aussen pruefen wir nicht
    ob = bpy.data.objects.new(name, me)
    ob.location = piv
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ------------------------------------------------------------------ Modellbau

def _build_part(name, mb, pivot):
    o = KK.build(mb, name)
    if pivot is not None:
        p = Vector(pivot)
        for v in o.data.vertices:
            v.co -= p
        o.data.update()
        o.location = p
    bpy.context.view_layer.update()
    return o


def build_model(spec, do_export=True, do_preview=True):
    """Baut, prueft, exportiert und rendert ein Modell. Gibt einen Report zurueck."""
    TEXT_FACES.clear() if spec.get('_keep_text') is None else None
    KK.clear_scene()
    name = spec['name']
    animated = bool(spec.get('actions'))
    arm = None
    if animated or spec.get('bones'):
        bones = [('root', (0, 0, 0), (0, 0, 1), None)] + list(spec.get('bones', []))
        arm = KK.make_armature(name, bones)
    parts, mbs = [], {}
    for entry in spec['parts']:
        pname, mb, pivot, bone = (list(entry) + [None, None])[:4]
        if callable(mb):
            o = mb()
            if pivot is not None:
                o.location = Vector(pivot)
            bpy.context.view_layer.update()
        else:
            o = _build_part(pname, mb, pivot)
            mbs[pname] = mb
        if arm is not None:
            KK.attach(o, arm, bone or 'root')
        parts.append(o)
    empties = []
    for ename, loc, *rest in spec.get('empties', []):
        bone = rest[0] if rest else 'root'
        empties.append(KK.empty(ename, loc, arm if arm else None, (bone or 'root') if arm else None))
    acts = []
    if animated:
        for aname, (fn, frames, linear) in spec['actions'].items():
            keys = [(1 + f, fn(f / frames)) for f in range(frames + 1)]
            acts.append(KK.make_action(arm, aname, keys, linear=linear))
        KK.stash_actions(arm, acts)
    budget = spec.get('budget', (0, 3000))
    if not isinstance(budget, (tuple, list)):
        budget = (0, budget)
    r = KK.report(parts, budget[1], arm)
    r['budget'] = list(budget)
    r['ok'] = budget[0] <= r['tris'] <= budget[1]
    r['part_tris'] = {o.name: K.tri_count(o) for o in parts}
    r['checks'] = {o.name: mesh_checks(o, mbs.get(o.name)) for o in parts if o.name in mbs}
    r['empties'] = {e.name: [round(v, 3) for v in e.matrix_world.translation] for e in empties}
    r['pivots'] = {o.name: [round(v, 3) for v in o.matrix_world.translation] for o in parts}
    fp = spec.get('footprint')
    if fp:
        tol = 1e-3
        r['footprint'] = list(fp)
        r['inside_footprint'] = (r['min_xyz'][0] >= fp[0] - tol and r['max_xyz'][0] <= fp[1] + tol and
                                 r['min_xyz'][1] >= fp[2] - tol and r['max_xyz'][1] <= fp[3] + tol)
    out_dir = os.path.join(MODELS, spec['dir'])
    os.makedirs(out_dir, exist_ok=True)
    if do_export:
        if arm:
            KK.rest_pose(arm)
        path = os.path.join(out_dir, name + '.glb')
        objs = ([arm] if arm else []) + parts + empties
        KK.export(objs, path, animations=animated)
        r['glb'] = KK.verify_glb(path)
        r['glb'].pop('nodes', None)
    if do_preview:
        r['preview'] = render_preview(spec, arm, parts, r)
    print('REPORT', name, json.dumps(r))
    return r


# ------------------------------------------------------------------ Vorschau

def _footprint_grid(fp, z=0.005):
    """Vorschau-Hilfe: Feldraster (2-m-Zellen) als duenne Linien am Boden."""
    mb = K.MB()
    xmin, xmax, ymin, ymax = fp
    w = 0.03
    x = xmin
    while x <= xmax + 1e-6:
        K.add_box(mb, (x, (ymin + ymax) / 2, z), (w, ymax - ymin, 0.004), lambda n: (0, 0))
        x += CELL
    y = ymin
    while y <= ymax + 1e-6:
        K.add_box(mb, ((xmin + xmax) / 2, y, z), (xmax - xmin, w, 0.004), lambda n: (0, 0))
        y += CELL
    me = bpy.data.meshes.new('prev_grid')
    me.from_pydata([tuple(v) for v in mb.v], [], [f[0] for f in mb.f])
    ob = bpy.data.objects.new('prev_grid', me)
    me.materials.append(KK._plain_mat('prev_grid_mat', (0.2, 0.45, 0.85)))
    bpy.context.scene.collection.objects.link(ob)
    return ob


def _empty_markers(empties_pos, size):
    out = []
    for n, p in empties_pos.items():
        mb = K.MB()
        K.add_shape(mb, K.OCTA, p, (size,) * 3, None, lambda nn: (0, 0), smooth=False)
        me = bpy.data.meshes.new('prev_mark')
        me.from_pydata([tuple(v) for v in mb.v], [], [f[0] for f in mb.f])
        ob = bpy.data.objects.new('prev_mark', me)
        me.materials.append(KK._plain_mat('prev_mark_mat', (1.0, 0.1, 0.6)))
        bpy.context.scene.collection.objects.link(ob)
        out.append(ob)
    return out


def render_preview(spec, arm, parts, r):
    """Ein Vorschau-PNG je Modell: docs/art/werk/<dir>/<name>.png (3/4-Frontansicht, Feldraster,
    pinke Marker an den Empties, 1,8-m-Silhouette)."""
    os.makedirs(TMP, exist_ok=True)
    v = dict(spec.get('view', {}))
    mn, mx = Vector(r['min_xyz']), Vector(r['max_xyz'])
    ctr = (mn + mx) / 2
    size = mx - mn
    diag = max(size.x, size.y, size.z * 1.1, 0.2)
    center = v.get('center', (ctr.x, ctr.y, ctr.z))
    width = v.get('width', diag * 1.7)
    helpers = []
    if spec.get('footprint') and v.get('grid', True):
        helpers.append(_footprint_grid(spec['footprint']))
    if v.get('human', None) is not None:
        helpers.append(KK.human(v['human'][0], v['human'][1], 0.0))
    if v.get('markers', True) and r['empties']:
        helpers += _empty_markers(r['empties'], max(0.025, width * 0.012))
    act = v.get('action', 'work' if spec.get('actions') and 'work' in spec['actions'] else None)
    if arm is not None and act and act in bpy.data.actions:
        KK.set_pose_from_action(arm, bpy.data.actions[act], v.get('frame', 13))
    label = '%s  (%d tris)' % (spec['name'], r['tris'])
    t = KK.title(label, (center[0], center[1], center[2] + width * 0.33), width * 0.035,
                 rot_z=math.radians(v.get('yaw', 145)))
    out = os.path.join(ART, 'werk', spec['dir'].replace('/', '_'), spec['name'] + '.png')
    try:
        bpy.context.scene.display.shading.show_backface_culling = True   # wie im Spiel: Rueckseiten unsichtbar
    except Exception:
        pass
    os.makedirs(os.path.dirname(out), exist_ok=True)
    KK.render_view(center, width, v.get('res', (640, 512)), out, elev_deg=v.get('elev', 24),
                   yaw_deg=v.get('yaw', 145))
    KK.remove(helpers + [t])
    if arm is not None:
        KK.rest_pose(arm)
    return os.path.relpath(out, ROOT).replace('\\', '/')


def contact_sheet(paths, out_path, cols=4, max_width=2560):
    """Setzt die Einzelvorschauen zu einem Bogen zusammen (Einzelbilder bleiben erhalten)."""
    import numpy as np
    import kahl_preview as P
    ims = []
    for p in paths:
        im = bpy.data.images.load(os.path.join(ROOT, p), check_existing=False)
        w, h = im.size
        ims.append(np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4))
        bpy.data.images.remove(im)
    h, w = ims[0].shape[:2]
    rows = (len(ims) + cols - 1) // cols
    canvas = np.ones((rows * h, cols * w, 4), dtype=np.float32)
    canvas[..., :3] = P.BG
    for i, a in enumerate(ims):
        rr, cc = divmod(i, cols)
        y0 = (rows - 1 - rr) * h
        canvas[y0:y0 + a.shape[0], cc * w:cc * w + a.shape[1]] = a[:h, :w]
    out = bpy.data.images.new('sheet_out', canvas.shape[1], canvas.shape[0], alpha=False)
    out.pixels[:] = canvas.ravel()
    if canvas.shape[1] > max_width:
        out.scale(max_width, int(canvas.shape[0] * max_width / canvas.shape[1]))
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    out.filepath_raw = out_path
    out.file_format = 'PNG'
    out.save()
    bpy.data.images.remove(out)
    return out_path


def write_manifest(dir_name, reports, extra=None):
    """assets/models/<dir>/manifest.json: Dreiecke, Masse, Empties, Actions, Grundflaeche je Modell."""
    p = os.path.join(MODELS, dir_name, 'manifest.json')
    data = {'generated_by': 'tools/blender/werk_*.py', 'license': 'CC0', 'models': {}}
    if os.path.exists(p):
        # mehrere Generatoren schreiben in denselben Ordner -> vorhandene Eintraege behalten, eigene ersetzen
        try:
            with open(p, encoding='utf-8') as fh:
                old = json.load(fh)
            data['models'].update(old.get('models', {}))
        except (OSError, ValueError):
            pass
    if extra:
        data.update(extra)
    for r in reports:
        n = r['name']
        data['models'][n] = {k: r.get(k) for k in ('tris', 'size_xyz', 'min_xyz', 'max_xyz', 'footprint',
                                                   'empties', 'actions', 'pivots') if r.get(k) is not None}
    data['models'] = dict(sorted(data['models'].items()))
    with open(p, 'w', encoding='utf-8') as fh:
        json.dump(data, fh, indent=1, ensure_ascii=False)
    return p


def run_all(builders, dir_name, sheet_name, cols=4, argv=None):
    """builders: Liste von Funktionen, die je ein spec-dict liefern (oder eine Liste davon)."""
    argv = argv if argv is not None else (sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else [])
    only = [a[5:] for a in argv if a.startswith('only=')]
    only = only[0].split(',') if only else None
    do_export = 'noexport' not in argv
    do_preview = 'nopreview' not in argv
    reports = []
    for b in builders:
        specs = b()
        specs = specs if isinstance(specs, list) else [specs]
        for spec in specs:
            if only and spec['name'] not in only:
                continue
            r = build_model(spec, do_export, do_preview)
            r['name'] = spec['name']
            r['_dir'] = spec['dir']
            reports.append(r)
    summary = [(r['name'], r['tris'], r['ok'], r.get('inside_footprint') if r.get('inside_footprint') is not False
                else ('OUT', r['min_xyz'], r['max_xyz']),
                {k: v for k, v in r['checks'].items() if v['degenerate'] or v['text_faces_wrong'] or v['flipped']})
               for r in reports]
    print('SUMMARY', json.dumps(summary))
    if do_export:
        by_dir = {}
        for r in reports:
            by_dir.setdefault(r.get('_dir', dir_name), []).append(r)
        for d, rs in by_dir.items():
            write_manifest(d, rs)
    if do_preview and not only and reports:
        contact_sheet([r['preview'] for r in reports], os.path.join(ART, 'preview_werk_%s.png' % sheet_name), cols)
    return reports
