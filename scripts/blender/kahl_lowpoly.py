"""KAHLSCHLAG – kleine Low-Poly-Bibliothek fuer Blender-Generator-Skripte.

Alle Modelle werden prozedural aus Code erzeugt (keine Fremd-Assets).
Farben kommen aus einer 64x64-Palettentextur mit 8x8 Zellen:
Zeilen 0..6 = Farbfamilien in 8 Helligkeitsstufen (Spalte 3 = Basisfarbe),
Zeile 7 = Einzelfarben. Jede Flaeche bekommt UVs in der Mitte ihrer Zelle.
Blender ist Z-up; der glTF-Exporter dreht beim Export nach +Y-up.
"""

import math
import os

import bpy
from mathutils import Vector

SHADES = [0.72, 0.82, 0.91, 1.0, 1.08, 1.16, 1.24, 1.32]


def hex2rgb(h):
    return [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]


def shade_rgb(rgb, f):
    if f <= 1.0:
        return [c * f for c in rgb]
    return [c + (1.0 - c) * (f - 1.0) * 0.9 for c in rgb]


class Palette:
    """families: Liste von (name, hex) fuer Zeilen 0..6, misc: Liste von (name, hex) fuer Zeile 7."""

    def __init__(self, name, families, misc):
        assert len(families) <= 7 and len(misc) <= 8
        self.name = name
        self.fam = {n: i for i, (n, _) in enumerate(families)}
        self.misc = {n: i for i, (n, _) in enumerate(misc)}
        self.families = families
        self.misc_list = misc

    def cell(self, name, s=3):
        if name in self.fam:
            return (self.fam[name], max(0, min(7, int(round(s)))))
        return (7, self.misc[name])

    def has_family(self, name):
        return name in self.fam

    def build_image(self, png_path=None):
        size, cs = 64, 8
        img = bpy.data.images.get(self.name)
        if img is None:
            img = bpy.data.images.new(self.name, size, size, alpha=False)
        px = [0.0] * (size * size * 4)
        grid = {}
        for n, h in self.families:
            r = self.fam[n]
            for c in range(8):
                grid[(r, c)] = shade_rgb(hex2rgb(h), SHADES[c])
        for n, h in self.misc_list:
            grid[(7, self.misc[n])] = hex2rgb(h)
        for (r, c), rgb in grid.items():
            for y in range(r * cs, r * cs + cs):
                for x in range(c * cs, c * cs + cs):
                    i = (y * size + x) * 4
                    px[i:i + 4] = [rgb[0], rgb[1], rgb[2], 1.0]
        img.pixels[:] = px
        if png_path:
            os.makedirs(os.path.dirname(png_path), exist_ok=True)
            img.filepath_raw = png_path
            img.file_format = 'PNG'
            img.save()
        return img


def make_material(name, img, emissive=False):
    mat = bpy.data.materials.get(name)
    if mat is not None:
        bpy.data.materials.remove(mat)
    mat = bpy.data.materials.new(name)
    try:
        mat.use_nodes = True
    except Exception:
        pass
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = img
    tex.interpolation = 'Closest'
    nt.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value = 1.0
    bsdf.inputs['Metallic'].default_value = 0.0
    if emissive:
        nt.links.new(tex.outputs['Color'], bsdf.inputs['Emission Color'])
        bsdf.inputs['Emission Strength'].default_value = 1.0
    return mat


def cell_uv(cell):
    row, col = cell
    return ((col + 0.5) / 8.0, (row + 0.5) / 8.0)


def newell(pts):
    n = Vector((0.0, 0.0, 0.0))
    for i in range(len(pts)):
        n += pts[i].cross(pts[(i + 1) % len(pts)])
    return n


class MB:
    """Mesh-Builder: sammelt Vertices und Flaechen (mit Palettenzelle und Shading)."""

    def __init__(self):
        self.v = []
        self.f = []  # (idx-liste, cell, smooth)

    def vert(self, p):
        self.v.append(Vector(p))
        return len(self.v) - 1

    def face(self, idx, cell, smooth=False, inside=None):
        idx = list(idx)
        if inside is not None:
            pts = [self.v[i] for i in idx]
            n = newell(pts)
            c = sum(pts, Vector()) / len(pts)
            if n.dot(c - Vector(inside)) < 0:
                idx.reverse()
        self.f.append((idx, cell, smooth))

    def normal(self, idx):
        n = newell([self.v[i] for i in idx])
        return n.normalized() if n.length > 1e-12 else Vector((0, 0, 1))

    @property
    def tris(self):
        return sum(len(i) - 2 for i, _, _ in self.f)

    def extend(self, other):
        off = len(self.v)
        self.v.extend(other.v)
        for idx, cell, sm in other.f:
            self.f.append(([i + off for i in idx], cell, sm))

    def build(self, name, mat, collection=None, materials=None):
        """materials: optional dict cell->material-index ist nicht noetig; ein Material pro Mesh,
        ausser cell ist als ('EMIT', cell) markiert -> Material-Slot 1."""
        old = bpy.data.objects.get(name)
        if old is not None:
            bpy.data.objects.remove(old, do_unlink=True)
        oldm = bpy.data.meshes.get(name)
        if oldm is not None:
            bpy.data.meshes.remove(oldm)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([tuple(p) for p in self.v], [], [f[0] for f in self.f])
        uv = mesh.uv_layers.new(name='UVMap')
        mats = mat if isinstance(mat, (list, tuple)) else [mat]
        for m in mats:
            mesh.materials.append(m)
        for poly in mesh.polygons:
            idx, cell, sm = self.f[poly.index]
            slot = 0
            if len(cell) == 3:  # (row, col, slot)
                slot = cell[2]
                cell = cell[:2]
            u, vv = cell_uv(cell)
            for li in poly.loop_indices:
                uv.data[li].uv = (u, vv)
            poly.use_smooth = sm
            poly.material_index = slot
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        (collection or bpy.context.scene.collection).objects.link(obj)
        return obj


# ---------------------------------------------------------------- Primitive

_ICO = {}


def ico(sub):
    if sub in _ICO:
        return _ICO[sub]
    t = (1 + 5 ** 0.5) / 2
    vs = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
          (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
    vs = [Vector(v).normalized() for v in vs]
    fs = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2),
          (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11),
          (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for _ in range(sub):
        cache = {}
        nf = []

        def mid(a, b):
            key = (min(a, b), max(a, b))
            if key not in cache:
                vs.append((vs[a] + vs[b]).normalized())
                cache[key] = len(vs) - 1
            return cache[key]

        for a, b, c in fs:
            ab, bc, ca = mid(a, b), mid(b, c), mid(c, a)
            nf += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        fs = nf
    _ICO[sub] = (vs, fs)
    return vs, fs


OCTA = ([Vector(v) for v in [(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)]],
        [(0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4), (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5)])


def add_shape(mb, shape, center, radii, rng, color_fn, jitter=0.0, rot=0.0, smooth=True, tilt=0.0):
    vs, fs = shape
    c = Vector(center)
    base = len(mb.v)
    cr, sr = math.cos(rot), math.sin(rot)
    ct, st = math.cos(tilt), math.sin(tilt)
    for v in vs:
        j = 1 + (rng.uniform(-jitter, jitter) if jitter else 0.0)
        x, y, z = v.x * radii[0] * j, v.y * radii[1] * j, v.z * radii[2] * j
        y, z = y * ct - z * st, y * st + z * ct
        mb.vert((c.x + x * cr - y * sr, c.y + x * sr + y * cr, c.z + z))
    for f in fs:
        idx = [base + i for i in f]
        mb.face(idx, (0, 0), smooth, inside=c)
        n = mb.normal(mb.f[-1][0])
        mb.f[-1] = (mb.f[-1][0], color_fn(n), smooth)


def shade_by_normal(pal, fam, base, rng, k=1.6, noise=0.25):
    def fn(n):
        s = base + round(n.z * k)
        if rng.random() < noise:
            s += rng.choice((-1, 1))
        return pal.cell(fam, s)
    return fn


def add_tube(mb, pts, radii, sides, cell_fn, groove=0.0, smooth=False, phase=0.0, rng=None, wobble=0.0,
             cap_cell=None, ref_up=None, cap_start_cell=None):
    pts = [Vector(p) for p in pts]
    n = len(pts)
    tans = [(pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized() for i in range(n)]
    ref = Vector(ref_up) if ref_up else (Vector((0, 0, 1)) if abs(tans[0].z) < 0.9 else Vector((1, 0, 0)))
    u = tans[0].cross(ref).normalized()
    rings = []
    for i, (p, t) in enumerate(zip(pts, tans)):
        u = (u - t * u.dot(t)).normalized()
        w = t.cross(u)
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides + phase
            r = radii[i] * (1 + (groove if k % 2 == 0 else -groove))
            if rng is not None and wobble:
                r *= 1 + rng.uniform(-wobble, wobble)
            ring.append(mb.vert(p + (u * math.cos(a) + w * math.sin(a)) * r))
        rings.append(ring)
    for i in range(n - 1):
        mid = (pts[i] + pts[i + 1]) / 2
        for k in range(sides):
            k2 = (k + 1) % sides
            mb.face([rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]], cell_fn(k, i), smooth,
                    inside=mid)
    if cap_cell is not None:
        tip = mb.vert(pts[-1] + tans[-1] * radii[-1] * 0.25)
        for k in range(sides):
            mb.face([rings[-1][k], rings[-1][(k + 1) % sides], tip], cap_cell, False,
                    inside=pts[-1] - tans[-1] * radii[-1])
    if cap_start_cell is not None:
        tip = mb.vert(pts[0] - tans[0] * radii[0] * 0.25)
        for k in range(sides):
            mb.face([rings[0][k], rings[0][(k + 1) % sides], tip], cap_start_cell, False,
                    inside=pts[0] + tans[0] * radii[0])
    return rings


def add_disc(mb, outer, center, inside, strips, center_cell, sink=0.0, axis=None):
    """Konzentrische Ringe aus dem Ring `outer` (Vertex-Indizes) zur Mitte.
    strips: [(frac, cell)] von aussen nach innen; danach Faecher mit center_cell."""
    center = Vector(center)
    ax = Vector(axis) if axis else Vector((0, 0, 0))
    prev = list(outer)
    opos = [mb.v[i].copy() for i in outer]
    for frac, cell in strips:
        ring = [mb.vert(center + (p - center) * frac - ax * sink * (1 - frac)) for p in opos]
        n = len(ring)
        for k in range(n):
            k2 = (k + 1) % n
            mb.face([prev[k], prev[k2], ring[k2], ring[k]], cell, False, inside=inside)
        prev = ring
    c = mb.vert(center - ax * sink)
    n = len(prev)
    for k in range(n):
        mb.face([prev[k], prev[(k + 1) % n], c], center_cell, False, inside=inside)


def add_box(mb, center, size, cell_fn, rot=0.0, bevel=0.0, inside=None):
    """Quader um `center`, gedreht um Z. cell_fn(normal)->cell. bevel = Anteil der kleinsten Halbkante."""
    from mathutils import Matrix
    M = Matrix.Translation(Vector(center)) @ Matrix.Rotation(rot, 4, 'Z')
    add_box_mat(mb, M, size, cell_fn, bevel)


def frame_matrix(origin, y_axis, x_hint=(1, 0, 0)):
    """4x4-Matrix: lokales +Y zeigt entlang y_axis, lokales +X moeglichst entlang x_hint."""
    from mathutils import Matrix
    y = Vector(y_axis).normalized()
    x = Vector(x_hint)
    x = (x - y * x.dot(y)).normalized()
    z = x.cross(y)
    M = Matrix((x, y, z)).transposed().to_4x4()
    M.translation = Vector(origin)
    return M


def add_box_mat(mb, M, size, cell_fn, bevel=0.0, offset=(0, 0, 0)):
    """Quader mit lokaler Mitte `offset`, transformiert mit Matrix M. Optional gefaste Kanten."""
    sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
    ox, oy, oz = offset

    def P(x, y, z):
        return mb.vert(M @ Vector((ox + x, oy + y, oz + z)))

    c = M @ Vector(offset)

    def emit(idx):
        mb.face(idx, (0, 0), False, inside=c)
        mb.f[-1] = (mb.f[-1][0], cell_fn(mb.normal(mb.f[-1][0])), False)

    if bevel <= 0:
        v = [P(x, y, z) for x in (-sx, sx) for y in (-sy, sy) for z in (-sz, sz)]
        for q in [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]:
            emit([v[i] for i in q])
        return
    b = min(sx, sy, sz) * bevel
    corners = {}
    for ix in (-1, 1):
        for iy in (-1, 1):
            for iz in (-1, 1):
                corners[(ix, iy, iz)] = {
                    'x': P(ix * sx, iy * (sy - b), iz * (sz - b)),
                    'y': P(ix * (sx - b), iy * sy, iz * (sz - b)),
                    'z': P(ix * (sx - b), iy * (sy - b), iz * sz),
                }
    for ax, (a1, a2) in (('x', ('y', 'z')), ('y', ('x', 'z')), ('z', ('x', 'y'))):
        for sgn in (-1, 1):
            quad = []
            for p, q in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                key = {ax: sgn, a1: p, a2: q}
                quad.append(corners[(key['x'], key['y'], key['z'])][ax])
            emit(quad)
    for ax in ('x', 'y', 'z'):
        o = [a for a in ('x', 'y', 'z') if a != ax]
        for s1 in (-1, 1):
            for s2 in (-1, 1):
                k1 = {ax: -1, o[0]: s1, o[1]: s2}
                k2 = {ax: 1, o[0]: s1, o[1]: s2}
                c1 = corners[(k1['x'], k1['y'], k1['z'])]
                c2 = corners[(k2['x'], k2['y'], k2['z'])]
                emit([c1[o[0]], c1[o[1]], c2[o[1]], c2[o[0]]])
    for cc in corners.values():
        emit([cc['x'], cc['y'], cc['z']])


def add_blade(mb, pts, widths, side_hint, thick, cell_fn, droop=0.3):
    """Geschlossenes, flaches Blatt (Dreiecksquerschnitt), von beiden Seiten sichtbar.
    cell_fn(seg, top:bool)."""
    pts = [Vector(p) for p in pts]
    n = len(pts)
    side_hint = Vector(side_hint)
    secs, cents = [], []
    for i in range(n):
        t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        side = (side_hint - t * side_hint.dot(t)).normalized()
        nn = side.cross(t).normalized()
        if nn.z < 0:
            nn = -nn
        w = widths[i]
        if w <= 0:
            secs.append([mb.vert(pts[i])])
            cents.append(pts[i])
            continue
        a = pts[i] + nn * thick
        L = pts[i] + side * w - nn * w * droop
        R = pts[i] - side * w - nn * w * droop
        secs.append([mb.vert(L), mb.vert(a), mb.vert(R)])
        cents.append((a + L + R) / 3)
    for i in range(n - 1):
        a, b = secs[i], secs[i + 1]
        ins = (cents[i] + cents[i + 1]) / 2
        top, bot = cell_fn(i, True), cell_fn(i, False)
        if len(a) == 3 and len(b) == 3:
            mb.face([a[0], b[0], b[1], a[1]], top, False, ins)
            mb.face([a[1], b[1], b[2], a[2]], top, False, ins)
            mb.face([a[2], b[2], b[0], a[0]], bot, False, ins)
        elif len(a) == 3:
            mb.face([a[0], b[0], a[1]], top, False, ins)
            mb.face([a[1], b[0], a[2]], top, False, ins)
            mb.face([a[2], b[0], a[0]], bot, False, ins)
        elif len(b) == 3:
            mb.face([a[0], b[0], b[1]], top, False, ins)
            mb.face([a[0], b[1], b[2]], top, False, ins)
            mb.face([a[0], b[2], b[0]], bot, False, ins)


def export_glb(obj_list, path, animations=False):
    bpy.ops.object.mode_set(mode='OBJECT') if bpy.context.object and bpy.context.object.mode != 'OBJECT' else None
    bpy.ops.object.select_all(action='DESELECT')
    for o in obj_list:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = obj_list[0]
    kw = dict(filepath=path, export_format='GLB', use_selection=True, export_yup=True, export_apply=True)
    if animations:
        kw.update(export_animations=True, export_animation_mode='ACTIONS', export_force_sampling=True,
                  export_frame_range=False, export_nla_strips=False)
    else:
        kw.update(export_animations=False)
    bpy.ops.export_scene.gltf(**kw)


def tri_count(obj):
    me = obj.data
    me.calc_loop_triangles()
    return len(me.loop_triangles)
