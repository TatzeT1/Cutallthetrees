"""Cut All the Trees – Dschungel-Natur-Kit (CC0, eigene Arbeit), prozedural erzeugt.

Aufruf (Blender 4.2+ / 5.x, nur headless):
    blender -b --factory-startup -P scripts/blender/jungle_kit.py -- assets/models/nature docs/art
Optionen nach den beiden Pfaden: `noexport`, `nopreview`, `only=sloth_hanging,strangler_fig` (nur diese
Modelle neu bauen, Manifest-Eintraege ersetzen; mit sloth_hanging: `preview_jungle_sloth.png` und
Vergleich mit `ref/faultier/haengend.webp` als `preview_jungle_sloth_vergleich.png`).

Erzeugt Felsen, Klippen, Felsboegen, Karst-Felsnadeln, ein Wasserfall-Set (Abbruchkante, Fall-Segmente
mit eigenem Wasserband-Mesh, Gischt-Becken, Nebel-Karten, Stromschnellen, Kiesel, Baumstamm-Bruecke),
Dschungel-Deko inkl. Riesenbaum `kapok_giant` (+ `_mid`/`_far`) und drei ruhende Tiere.

Konventionen (wie kahl_kit): Blender Z-up, Front entlang +Y (in Godot -Z), Meter, Ursprung unten mittig.
Alle Palettenteile teilen sich EINE Textur `jungle_palette` (256x256, 16x16 Zellen). Die Familien
leaf_*/bark_* haben exakt die Farben der Regenwald-Baeume (`rainforest_trees.py`).
Wasserbaender: eigenes Mesh `<modell>_water` mit Material `water_flow` und echten UVs:
UV.x quer (0..1), UV.y waechst in Fliessrichtung (glTF/Godot-Konvention, oben = 0), je 2,5 m = 1,0.
Ein Scroll-Shader verschiebt also mit `UV - vec2(0.0, TIME * speed)` stromab.
"""

import json
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import kahl_lowpoly as K  # noqa: E402
import kahl_kit as KK  # noqa: E402

importlib.reload(K)

PAL = KK.BigPalette('jungle_palette', [
    ('leaf_dark', '2e7d32'), ('leaf_mid', '4caf50'), ('leaf_light', '8bc34a'), ('bark_dark', '6d4c41'),
    ('bark_light', '8d6e63'), ('rock', 'a39b8b'), ('rock_wet', '6e7a7c'), ('moss', '6b8e23'),
    ('water', '4fb3d9'), ('sand', 'd8c08f'), ('clay', 'b8693d'), ('red', 'e5484d'),
    ('orange', 'f4a259'), ('yellow', 'f2c94c'), ('blue', '2f6fc0'), ('pink', 'ff6b5a'),
], [
    ('foam', 'f4fbff'), ('mist', 'eaf4f2'), ('black', '1e1e22'), ('white', 'f7f5ee'),
    ('cream', 'fff3d6'), ('fur', '9c8670'), ('fur_dark', '5e4e40'), ('liana', '558b2f'),
    ('bamboo', 'c8d35a'), ('bamboo_node', '8fa33a'), ('cut_light', 'e8c9a0'), ('mushroom', 'd8783a'),
    ('mushroom_white', 'efe6d2'), ('beak', 'f28c28'), ('eye_blue', '52b8e8'), ('moss_light', '9ccc65'),
    ('fig', 'b8ab98'), ('liana_dark', '3e6b23'), ('weathered', '8a7f73'), ('grey_beak', '4a4a50'),
    # Faultier nach User-Referenz (Fur light/mid/dark, Face cream, Eye mask, Nose gray, Claws ivory) und Feige
    ('sloth_fur', 'a87e55'), ('sloth_fur_dark', '7f5d3e'), ('sloth_fur_light', 'c69e70'), ('sloth_belly', 'dccaa6'),
    ('sloth_face', 'f2e6c8'), ('sloth_mask', '4a362a'), ('sloth_nose', '4d4946'), ('sloth_claw', 'e3d8bf'),
    ('sloth_claw_tip', 'c4b597'), ('sloth_algae', '7f8a55'), ('fig_root', 'c9a47f'), ('fig_host', '8c6f55'),
    ('sloth_branch', '857a45'), ('sloth_branch_dark', '645b33'), ('sloth_iris', '8a5426'),
])
GRID = 16
Z = Vector((0, 0, 1))
V_PER_M = 1 / 2.5  # Wasser-UV: 2,5 m Laenge = 1,0 in V

BUDGET = {'rock': 600, 'cliff': 1500, 'deco': 400, 'giant': 4000, 'giant_mid': 1000, 'giant_far': 150,
          'water_set': 1500}

MODELS = {}  # name -> dict
ORDER = []
EXPORT_DIR = None
_MAT = {}


def C(name, s=3):
    return PAL.cell(name, s) if PAL.has_family(name) else PAL.cell(name)


def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def nz(x, y, z, seed=0.0):
    return noise.noise(Vector((x + seed * 13.1, y - seed * 7.3, z + seed * 3.7)))


# ------------------------------------------------------------------ Materialien

def pal_mat():
    if 'pal' not in _MAT:
        img = PAL.build_image()
        img.pack()
        _MAT['pal'] = K.make_material('jungle_palette', img)
    return _MAT['pal']


def _tex_material(name, img, rgba_factor=None, blend=False, rough=1.0):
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
    nt.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value = rough
    bsdf.inputs['Metallic'].default_value = 0.0
    if blend:
        nt.links.new(tex.outputs['Alpha'], bsdf.inputs['Alpha'])
        for attr, val in (('surface_render_method', 'BLENDED'), ('blend_method', 'BLEND')):
            try:
                setattr(mat, attr, val)
            except Exception:
                pass
    mat.use_backface_culling = False
    return mat


def water_mat():
    """Wasserband: blaue Textur mit hellen Laengsstreifen, in V nahtlos (64x128, eigene Arbeit)."""
    if 'water' not in _MAT:
        import numpy as np
        w, h = 64, 128
        img = bpy.data.images.new('water_streaks', w, h, alpha=False)
        u = (np.arange(w) + 0.5) / w
        v = (np.arange(h) + 0.5) / h
        U, Vv = np.meshgrid(u, v)
        base = np.array(K.hex2rgb('4fb3d9'))
        light = np.array(K.hex2rgb('d8f1fa'))
        s = (0.5 + 0.5 * np.sin(2 * np.pi * (U * 5 + 0.35 * np.sin(2 * np.pi * Vv * 2))))
        s2 = (0.5 + 0.5 * np.sin(2 * np.pi * (U * 9 - Vv * 3 + 0.2 * np.sin(2 * np.pi * Vv))))
        streak = np.clip((s * s2 - 0.55) * 3.0, 0, 1)
        edge = np.clip(1 - np.minimum(U, 1 - U) * 8, 0, 1) * 0.6
        t = np.clip(streak + edge, 0, 1)[..., None]
        rgb = base * (1 - t) + light * t
        px = np.ones((h, w, 4), dtype=np.float32)
        px[..., :3] = rgb
        img.pixels[:] = px.ravel()
        img.pack()
        _MAT['water'] = _tex_material('water_flow', img, rough=0.25)
    return _MAT['water']


def mist_mat():
    """Nebel-Karte: weiche, runde Alpha-Wolke (64x64, eigene Arbeit), beidseitig, Alpha-Blend."""
    if 'mist' not in _MAT:
        import numpy as np
        n = 64
        img = bpy.data.images.new('mist_soft', n, n, alpha=True)
        c = (np.arange(n) + 0.5) / n * 2 - 1
        X, Y = np.meshgrid(c, c)
        r = np.sqrt(X ** 2 + (Y * 1.15) ** 2)
        a = np.clip(1 - r, 0, 1) ** 1.6
        a *= 0.85 + 0.15 * np.sin(X * 7 + 1) * np.sin(Y * 5 + 2)
        px = np.ones((n, n, 4), dtype=np.float32)
        px[..., :3] = K.hex2rgb('eaf4f2')
        px[..., 3] = np.clip(a * 0.8, 0, 1)
        img.pixels[:] = px.ravel()
        img.pack()
        _MAT['mist'] = _tex_material('mist', img, blend=True)
    return _MAT['mist']


# ------------------------------------------------------------------ Mesh-Bau

def build_pal(mb, name):
    old = bpy.data.objects.get(name)
    if old is not None:
        bpy.data.objects.remove(old, do_unlink=True)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(p) for p in mb.v], [], [f[0] for f in mb.f])
    uv = mesh.uv_layers.new(name='UVMap')
    mesh.materials.append(pal_mat())
    for poly in mesh.polygons:
        idx, cell, sm = mb.f[poly.index]
        u, v = (cell[1] + 0.5) / GRID, (cell[0] + 0.5) / GRID
        for li in poly.loop_indices:
            uv.data[li].uv = (u, v)
        poly.use_smooth = sm
    mesh.validate(clean_customdata=False)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


class UVMesh:
    """Mesh mit echten UVs (Wasser, Nebel). uv wird in glTF-Konvention angegeben (v nach unten)."""

    def __init__(self):
        self.v, self.f, self.uv = [], [], []

    def quad(self, pts, uvs):
        base = len(self.v)
        self.v += [Vector(p) for p in pts]
        self.f.append(list(range(base, base + len(pts))))
        self.uv.append(list(uvs))

    def build(self, name, mat):
        old = bpy.data.objects.get(name)
        if old is not None:
            bpy.data.objects.remove(old, do_unlink=True)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([tuple(p) for p in self.v], [], self.f)
        uv = mesh.uv_layers.new(name='UVMap')
        mesh.materials.append(mat)
        for poly in mesh.polygons:
            for k, li in enumerate(poly.loop_indices):
                u, v = self.uv[poly.index][k]
                uv.data[li].uv = (u, 1.0 - v)
        mesh.validate(clean_customdata=False)
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def water_strip(um, rows, v0=0.0, snap=True):
    """rows: Liste von Querschnitten (Liste von Punkten links->rechts) in Fliessrichtung.
    Flaechennormale = quer x laengs (zeigt bei Fliessen nach +Y/unten nach +Y bzw. oben).
    snap: Gesamtlaenge auf ganze V-Perioden runden (nahtlos stapelbar)."""
    nrow, ncol = len(rows), len(rows[0])
    mids = [(Vector(r[0]) + Vector(r[-1])) / 2 for r in rows]
    dist = [0.0]
    for a, b in zip(mids, mids[1:]):
        dist.append(dist[-1] + (b - a).length)
    scale = V_PER_M
    if snap and dist[-1] > 0:
        scale = max(1.0, round(dist[-1] * V_PER_M)) / dist[-1]
    for r in range(nrow - 1):
        for c in range(ncol - 1):
            a, b = Vector(rows[r][c]), Vector(rows[r][c + 1])
            cc, d = Vector(rows[r + 1][c + 1]), Vector(rows[r + 1][c])
            u0, u1 = c / (ncol - 1), (c + 1) / (ncol - 1)
            va, vb = v0 + dist[r] * scale, v0 + dist[r + 1] * scale
            um.quad([a, b, cc, d], [(u0, va), (u1, va), (u1, vb), (u0, vb)])
    return dist[-1] * scale


def recolor(mb, start, fn):
    for j in range(start, len(mb.f)):
        idx, cell, sm = mb.f[j]
        mb.f[j] = (idx, fn(mb.normal(idx), cell), sm)


def g_coords(p):
    """Blender (x, y, z) -> Godot (x, y-up, z) = (x, z, -y)."""
    return [round(p[0], 3), round(p[2], 3), round(-p[1], 3)]


def finalize(name, cat, mb, subs=(), empties=None, note=None, budget=None, lods=None, root_uv=None):
    """Baut Wurzel-Mesh, Kind-Meshes (UVMesh, Material) und Empties und legt den Manifest-Eintrag an."""
    root = build_pal(mb, name) if root_uv is None else root_uv[0].build(name, root_uv[1])
    objs = [root]
    for sname, um, mat in subs:
        o = um.build(sname, mat)
        o.parent = root
        objs.append(o)
    emp = {}
    for en, loc in (empties or {}).items():
        e = bpy.data.objects.new(en, None)
        e.empty_display_type = 'PLAIN_AXES'
        e.empty_display_size = 0.3
        e.location = Vector(loc)
        bpy.context.scene.collection.objects.link(e)
        e.parent = root
        objs.append(e)
        emp[en] = g_coords(loc)
    bpy.context.view_layer.update()
    meshes = [o for o in objs if o.type == 'MESH']
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    mn = [min(p[i] for p in pts) for i in range(3)]
    mx = [max(p[i] for p in pts) for i in range(3)]
    tris = sum(K.tri_count(o) for o in meshes)
    bud = budget if budget is not None else BUDGET[cat]
    entry = {
        'file': name + '.glb', 'category': cat, 'tris': tris, 'budget': bud, 'ok': tris <= bud,
        'size_xyz': [round(mx[0] - mn[0], 2), round(mx[2] - mn[2], 2), round(mx[1] - mn[1], 2)],
        'min_xyz': g_coords((mn[0], mx[1], mn[2])), 'max_xyz': g_coords((mx[0], mn[1], mx[2])),
        'origin': 'bottom_center', 'empties': emp, 'actions': [],
        'meshes': {o.name: {'tris': K.tri_count(o), 'material': o.data.materials[0].name} for o in meshes},
    }
    if lods:
        entry['lods'] = lods
    if note:
        entry['note'] = note
    MODELS[name] = {'objs': objs, 'entry': entry}
    ORDER.append(name)
    if EXPORT_DIR:
        K.export_glb(objs, os.path.join(EXPORT_DIR, name + '.glb'))
    for o in objs:  # Empties umbenennen, damit das naechste Modell die Namen frei hat
        if o.type == 'EMPTY':
            o.name = name + '__' + o.name
    return root


def facet_rock(mb, center, radii, rng, sub=2, cuts=9, fam='rock', moss=0.0, rot=None, sink=0.08,
               base=3, ground=True):
    """Facettierter Low-Poly-Fels: Ikosphaere, mit zufaelligen Ebenen beschnitten (Polyeder-Look).
    ground=True: Unterkante liegt bei center.z - sink*radii.z (leicht eingesunken)."""
    vs, fs = K.ico(sub)
    planes = []
    for _ in range(cuts):
        n = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1) * 0.8)).normalized()
        planes.append((n, rng.uniform(0.7, 0.93)))
    rot = rng.uniform(0, 6.3) if rot is None else rot
    cr, sr = math.cos(rot), math.sin(rot)
    loc = []
    for v in vs:
        r = 1.0
        for n, o in planes:
            d = v.dot(n)
            if d > 1e-3:
                r = min(r, o / d)
        x, y, z = v.x * r * radii[0], v.y * r * radii[1], v.z * r * radii[2]
        loc.append(Vector((x * cr - y * sr, x * sr + y * cr, z)))
    c = Vector(center)
    if ground:
        mz = min(p.z for p in loc)
        c = c + Vector((0, 0, -mz - sink * radii[2]))
    base_i = len(mb.v)
    for p in loc:
        mb.vert(c + p)
    for f in fs:
        idx = [base_i + i for i in f]
        mb.face(idx, (0, 0), False, inside=c)
        n = mb.normal(mb.f[-1][0])
        if n.z > 0.62 and rng.random() < moss:
            cell = C('moss', 3 + (n.z > 0.85)) if rng.random() < 0.8 else C('moss_light')
        else:
            s = base + round(n.z * 1.4) + (rng.choice((-1, 1)) if rng.random() < 0.2 else 0)
            cell = C(fam, s)
        mb.f[-1] = (mb.f[-1][0], cell, False)
    return c


def leaf_clump(mb, center, radii, rng, fam='leaf_mid', base=3, sub=0, smooth=False):
    K.add_shape(mb, K.ico(sub), center, radii, rng, K.shade_by_normal(PAL, fam, base, rng), jitter=0.1,
                rot=rng.uniform(0, 6.3), smooth=smooth)


# ------------------------------------------------------------------ Felsen

def boulders():
    specs = [('rock_boulder_a', 0.5, 1, 0.75, 0.0), ('rock_boulder_b', 1.0, 1, 0.7, 0.2),
             ('rock_boulder_c', 1.5, 2, 0.65, 0.5), ('rock_boulder_d', 2.1, 2, 0.8, 0.6),
             ('rock_boulder_e', 2.8, 2, 0.55, 0.7), ('rock_boulder_f', 3.4, 2, 0.75, 0.8)]
    for i, (name, size, sub, flat, moss) in enumerate(specs):
        rng = random.Random(1100 + i)
        mb = K.MB()
        r = size / 2 * 1.2  # Ebenen-Schnitte nehmen ~20 % weg -> Nennmass trifft wieder
        facet_rock(mb, (0, 0, 0), (r, r * rng.uniform(0.75, 0.95), r * flat * 1.25), rng, sub=sub, moss=moss,
                   cuts=8 + sub * 2)
        if size >= 2.0:  # angelehnter Nebenstein fuer eine unruhigere Silhouette
            rr = r * 0.42
            facet_rock(mb, (r * 0.85, -r * 0.35, 0), (rr, rr * 0.9, rr * 0.8), rng, sub=1, moss=moss)
        finalize(name, 'rock', mb, note=f'Felsbrocken ca. {size} m')


# Gemeinsame Schichtung aller Klippen/Fall-Segmente (nur von z abhaengig -> kachelbar).
_BANDS = [1.7, 2.1, 1.5, 2.4, 1.8, 1.6, 2.2, 1.9, 2.0, 1.7, 2.3, 1.8, 2.0]
_LEAN, _STEP_LEDGE, _STEP_OVER = 0.22, -0.32, 0.76


def strata_rows(Hr):
    """[(z, y, band_index)] Profilzeilen der Klippenfront bis Hoehe Hr (ohne Drift nach hinten)."""
    rows = []
    z0, y0 = 0.0, 0.0
    for b, bh in enumerate(_BANDS):
        z1 = min(z0 + bh, Hr)
        n = max(1, round((z1 - z0) / 1.25))
        for k in range(n + 1):
            t = k / n
            rows.append((z0 + (z1 - z0) * t, y0 - _LEAN * t * (z1 - z0) / bh, b))
        if z1 >= Hr - 1e-6:
            break
        y0 = rows[-1][1] + (_STEP_LEDGE if b % 2 == 0 else _STEP_OVER)
        z0 = z1
    return rows


def cliff_mesh(H, seed, notch=False, nx=16, bushes=3):
    """Klippen-Segment 8 m breit, Front nach +Y, Ruecken bis y=-D. Kanten x=+-4 nur vom
    gemeinsamen Profil abhaengig -> Segmente gleicher Hoehe kacheln nahtlos nebeneinander."""
    rng = random.Random(seed)
    mb = K.MB()
    D = 4.5 + H * 0.1
    Hr = H - 0.3
    xs = [-4 + 8 * i / nx for i in range(nx + 1)]
    prof = strata_rows(Hr)
    yH = prof[-1][1]
    # Oberkante: Moos-Polster haengt ueber die Front
    lip = [(Hr - 0.25, yH + 0.34, 'droop'), (H + 0.1, yH + 0.3, 'bulge'), (H + 0.25, yH - 0.6, 'top'),
           (H + 0.3, -D * 0.5, 'top'), (H + 0.2, -D, 'top'), (0.0, -D, 'back')]
    rows = [(z, y, b) for z, y, b in prof] + [(z, y, k) for z, y, k in lip]

    def notch_d(x):
        return 1.0 * smoothstep(2.1, 1.3, abs(x)) if notch else 0.0

    grid = []
    for ri, (z, y, tag) in enumerate(rows):
        line = []
        for x in xs:
            w = smoothstep(0.0, 1.1, 4 - abs(x))
            if isinstance(tag, int):
                dy = w * (nz(x * 0.45, z * 0.33, 0.0, seed) * 0.55 + nz(x * 1.3, z * 0.9, 5.0, seed) * 0.18)
                dz = 0.0 if z < 1e-6 else w * nz(x * 0.8, z, 9.0, seed) * 0.12
                p = (x, y + dy - notch_d(x), z + dz)
            elif tag in ('droop', 'bulge'):
                dz = w * nz(x * 1.1, 2.0, 3.0, seed) * 0.22
                p = (x, y - notch_d(x) * (1.0 if tag == 'droop' else 0.6) - (0.25 if notch and abs(x) < 1.6 and
                                                                             tag == 'droop' else 0),
                     z + dz - (0.15 if notch and abs(x) < 1.6 else 0))
            elif tag == 'top':
                p = (x, y, z + w * nz(x * 0.5, y * 0.5, 7.0, seed) * 0.25)
            else:
                p = (x, y, z)
            line.append(mb.vert(p))
        grid.append(line)
    inside = Vector((0, -D * 0.5, H * 0.5))
    n_prof = len(prof)
    for r in range(len(rows) - 1):
        tag = rows[r][2]
        tag2 = rows[r + 1][2]
        for c in range(nx):
            idx = [grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]]
            mb.face(idx, (0, 0), False, inside=inside)
            n = mb.normal(mb.f[-1][0])
            xm = (xs[c] + xs[c + 1]) / 2
            wet = notch and abs(xm) < 1.7
            if r < n_prof - 1:
                band = tag if isinstance(tag, int) else 0
                if n.z > 0.5:
                    cell = C('rock_wet', 4) if wet else C('moss', 3 + (rng.random() < 0.4))
                elif n.z < -0.4:
                    cell = C('rock_wet' if wet else 'rock', 1)
                else:
                    s = (3 if band % 2 == 0 else 2) + (rng.choice((-1, 1)) if rng.random() < 0.25 else 0)
                    if wet:
                        cell = C('rock_wet', s)
                    elif rng.random() < 0.05:
                        cell = C('moss', 2)
                    else:
                        cell = C('rock', s + (1 if band % 4 == 1 else 0))
            elif tag2 == 'back' or tag == 'back':
                cell = C('rock', 1)
            elif r == n_prof - 1:  # Fels -> Moos-Unterseite
                cell = C('rock_wet', 2) if wet else C('moss', 1)
            elif tag == 'droop':
                cell = C('rock_wet', 3) if wet else C('moss', 3)
            elif tag == 'bulge':
                cell = C('rock_wet', 4) if wet else C('moss_light')
            else:
                cell = C('moss', 3 + (rng.random() < 0.3)) if rng.random() < 0.7 else C('leaf_dark', 3)
            mb.f[-1] = (mb.f[-1][0], cell, False)
    # Seitendeckel (Faecher um einen inneren Punkt)
    for c, sx in ((0, -1), (nx, 1)):
        col = [grid[r][c] for r in range(len(rows))]
        P = mb.vert((xs[c], -D * 0.55, H * 0.45))
        for a, b in zip(col, col[1:] + col[:1]):
            mb.face([a, b, P], C('rock', 2), False, inside=Vector((xs[c] - sx, -D * 0.55, H * 0.45)))
    # Bueschel auf der Oberseite
    for k in range(bushes):
        x = rng.uniform(-3.0, 3.0)
        if notch and abs(x) < 2.3:
            x = math.copysign(rng.uniform(2.4, 3.1), x if x else 1)
        y = rng.uniform(-D * 0.75, -1.2)
        leaf_clump(mb, (x, y, H + 0.55), (rng.uniform(0.8, 1.2), rng.uniform(0.7, 1.0), 0.6), rng,
                   fam=rng.choice(('leaf_mid', 'leaf_dark')))
    return mb, yH


def cliffs():
    for name, H, seed, nx in (('cliff_6', 6, 2101, 16), ('cliff_12', 12, 2102, 16), ('cliff_12_b', 12, 2103, 16),
                              ('cliff_20', 20, 2104, 16)):
        mb, _ = cliff_mesh(H, seed, nx=nx)
        finalize(name, 'cliff', mb, note=f'Klippe 8 m breit, {H} m hoch, Front +Y (Godot -Z), kachelbar entlang X',
                 empties={'tile_left': (-4, 0, 0), 'tile_right': (4, 0, 0)})


def rock_arches():
    for name, span, height, thick, seed in (('rock_arch_a', 8.0, 7.0, 1.3, 2201), ('rock_arch_b', 14.0, 12.0, 2.0, 2202)):
        rng = random.Random(seed)
        mb = K.MB()
        n = 11
        pts, rads = [], []
        for i in range(n):
            t = i / (n - 1)
            a = math.pi * (1 - t)
            x = span / 2 * math.cos(a)
            z = (height - thick * 0.6) * math.sin(a) ** 0.8
            if i in (0, n - 1):
                z = -0.4
            y = 0.35 * math.sin(t * math.pi * 2 + seed)
            pts.append((x, y, z))
            rads.append(thick * (1.0 + 0.55 * (1 - math.sin(a)) ** 2) * (1 + rng.uniform(-0.08, 0.08)))
        start = len(mb.f)
        K.add_tube(mb, pts, rads, 7, lambda k, i: (0, 0), rng=rng, wobble=0.12, groove=0.08)

        def col(nrm, cell):
            if nrm.z > 0.55:
                return C('moss', 3) if rng.random() < 0.75 else C('moss_light')
            s = 3 + round(nrm.z * 1.3) + (rng.choice((-1, 1)) if rng.random() < 0.25 else 0)
            return C('rock', s)
        recolor(mb, start, col)
        for sx in (-1, 1):
            facet_rock(mb, (sx * span / 2, 0, 0), (thick * 1.6, thick * 1.3, thick * 1.1), rng, sub=1, moss=0.4)
        if span > 10:  # Lianen unter dem Bogen
            for k in range(3):
                x = rng.uniform(-span * 0.25, span * 0.25)
                ztop = (height - thick * 0.6) * math.sin(math.acos(max(-1, min(1, 2 * x / span)))) ** 0.8 - thick * 0.6
                L = rng.uniform(3.5, 6.0)
                K.add_tube(mb, [(x, 0, ztop), (x + 0.2, 0.15, ztop - L * 0.5), (x - 0.1, 0.05, ztop - L)],
                           [0.08, 0.07, 0.05], 3, lambda k, i: C('liana'))
                leaf_clump(mb, (x - 0.1, 0.05, ztop - L), (0.35, 0.3, 0.2), rng, fam='leaf_mid')
        for k in range(2):
            leaf_clump(mb, (rng.uniform(-1.5, 1.5), 0, height + 0.1), (0.9, 0.8, 0.45), rng, fam='leaf_dark')
        finalize(name, 'rock', mb, note=f'Felsbogen, Spannweite {span} m, Durchgang entlang Y')


def karst_needles():
    for name, H, seed in (('karst_needle_15', 15.0, 2301), ('karst_needle_25', 25.0, 2302),
                          ('karst_needle_40', 40.0, 2303)):
        rng = random.Random(seed)
        mb = K.MB()
        n = 9
        r0 = H * 0.14 + 1.0
        pts, rads = [], []
        lean = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)).normalized() * H * 0.04
        for i in range(n):
            t = i / (n - 1)
            pts.append(Vector((0, 0, -0.5 + (H + 0.5) * t)) + lean * t * t +
                       Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * r0 * 0.06)
            taper = 1.0 - 0.62 * t ** 0.9
            bulge = 1 + 0.12 * math.sin(t * 9 + seed)
            rads.append(r0 * taper * bulge * (1.25 if i == 0 else 1.0))
        start = len(mb.f)
        K.add_tube(mb, pts, rads, 8, lambda k, i: (0, 0, ), groove=0.16, rng=rng, wobble=0.1)

        def col(nrm, cell):
            if nrm.z > 0.5:
                return C('moss', 3)
            return C('rock', 3 + round(nrm.z * 1.3) + rng.choice((0, 0, -1, 1)))
        recolor(mb, start, col)
        # Bandfarben (Schichtung) nach Ring
        nf = len(mb.f) - start
        for j in range(start, start + nf):
            i = (j - start) // 8
            idx, cell, sm = mb.f[j]
            if cell[0] == PAL.fam['rock'] and i % 2 == 1:
                mb.f[j] = (idx, C('rock', cell[1] - 1), sm)
        # Kappe mit Bewuchs
        top = pts[-1]
        rtop = rads[-1]
        tip = mb.vert(top + Z * rtop * 0.5)
        ring = list(range(len(mb.v) - 1 - 8, len(mb.v) - 1))
        for k in range(8):
            mb.face([ring[k], ring[(k + 1) % 8], tip], C('moss', 3), False, inside=top - Z)
        for k in range(3):
            a = k / 3 * 2 * math.pi + rng.uniform(0, 1)
            leaf_clump(mb, top + Vector((math.cos(a) * rtop * 0.6, math.sin(a) * rtop * 0.6, rtop * 0.4)),
                       (rtop * 0.75, rtop * 0.7, rtop * 0.5), rng, fam=rng.choice(('leaf_mid', 'leaf_dark')))
        # Simse mit Bueschen
        for k in range(2 if H < 30 else 3):
            t = rng.uniform(0.35, 0.8)
            i = int(t * (n - 1))
            a = rng.uniform(0, 6.3)
            p = pts[i] + Vector((math.cos(a), math.sin(a), 0)) * rads[i] * 1.05
            leaf_clump(mb, p, (rads[i] * 0.35, rads[i] * 0.35, rads[i] * 0.2), rng, fam='leaf_mid')
        for k in range(3):  # Geroell am Fuss
            a = k / 3 * 2 * math.pi + rng.uniform(0, 1)
            s = rng.uniform(0.6, 1.2) * (1 + H / 40)
            facet_rock(mb, (math.cos(a) * r0 * 1.15, math.sin(a) * r0 * 1.15, 0), (s, s * 0.8, s * 0.6), rng,
                       sub=1, cuts=7, moss=0.3)
        finalize(name, 'rock', mb, note=f'Karst-Felsnadel {H:.0f} m')


# ------------------------------------------------------------------ Wasser

BAND_W = 3.0
BAND_Y = 0.45


def fall_band(H, ncol=4):
    rows = []
    nrow = max(3, int(round(H / 1.0)))
    for i in range(nrow + 1):
        t = i / nrow
        z = H * (1 - t)
        yb = BAND_Y + 0.22 * math.sin(math.pi * t)
        line = []
        for c in range(ncol + 1):
            u = c / ncol
            x = (u - 0.5) * BAND_W * (1 + 0.08 * math.sin(math.pi * t))
            line.append((x, yb + 0.12 * (1 - (2 * u - 1) ** 2), z))
        rows.append(line)
    return rows


def waterfall_falls():
    for H, seed in ((5, 3101), (10, 3102), (20, 3103)):
        name = f'waterfall_fall_{H}'
        mb, _ = cliff_mesh(H, seed, notch=True, nx=16, bushes=2)
        # nasse Steine am Fuss seitlich
        rng = random.Random(seed + 7)
        for sx in (-1, 1):
            facet_rock(mb, (sx * rng.uniform(2.0, 2.6), 0.6, 0), (0.7, 0.6, 0.5), rng, sub=1, fam='rock_wet', moss=0.5)
        um = UVMesh()
        water_strip(um, fall_band(H))
        finalize(name, 'water_set', mb, subs=[(name + '_water', um, water_mat())],
                 empties={'water_top': (0, BAND_Y, H), 'water_bottom': (0, BAND_Y, 0)},
                 note=f'Fall-Segment {H} m (8 m breit, kachelbar mit den Klippen, stapelbar: water_bottom des oberen '
                      f'auf water_top des unteren). Wasserband als eigenes Mesh, Material water_flow.')


def waterfall_edge():
    rng = random.Random(3201)
    mb = K.MB()
    nx, ny = 12, 8
    xs = [-4 + 8 * i / nx for i in range(nx + 1)]
    ys = [-6 + 6 * j / ny for j in range(ny + 1)]
    bank, bed = 1.7, 0.72

    def h(x, y):
        c = smoothstep(2.0, 1.25, abs(x))
        w = smoothstep(0, 1.0, 4 - abs(x)) * smoothstep(0, 0.8, y + 6)
        return bank + (bed - bank) * c + w * nz(x * 0.6, y * 0.6, 1.0, 3201) * 0.18 * (1 - c)
    top = [[mb.vert((x, y, h(x, y))) for x in xs] for y in ys]
    inside = Vector((0, -3, 0.3))
    for j in range(ny):
        for i in range(nx):
            mb.face([top[j][i], top[j][i + 1], top[j + 1][i + 1], top[j + 1][i]], (0, 0), False, inside=inside)
            xm = (xs[i] + xs[i + 1]) / 2
            if abs(xm) < 1.9:
                cell = C('rock_wet', 3 + rng.choice((0, 1)))
            elif abs(xm) < 2.4:
                cell = C('rock', 4) if rng.random() < 0.5 else C('moss', 2)
            else:
                cell = C('moss', 3 + (rng.random() < 0.3)) if rng.random() < 0.75 else C('leaf_dark', 3)
            mb.f[-1] = (mb.f[-1][0], cell, False)
    # Front (Abbruch), Rueckseite, Seiten
    front = [mb.vert((x, 0, 0)) for x in xs]
    back = [mb.vert((x, -6, 0)) for x in xs]
    for i in range(nx):
        xm = (xs[i] + xs[i + 1]) / 2
        mb.face([top[ny][i], top[ny][i + 1], front[i + 1], front[i]],
                C('rock_wet', 3) if abs(xm) < 1.9 else C('rock', 2), False, inside=inside)
        mb.face([top[0][i], top[0][i + 1], back[i + 1], back[i]], C('rock', 2), False, inside=inside)
    for i, sx in ((0, -1), (nx, 1)):
        for j in range(ny):
            b0 = mb.vert((xs[i], ys[j], 0))
            b1 = mb.vert((xs[i], ys[j + 1], 0))
            mb.face([top[j][i], top[j + 1][i], b1, b0], C('rock', 2), False, inside=Vector((xs[i] - sx, ys[j], 0.5)))
    for x, y, s in ((-2.3, -4.6, 0.75), (2.2, -3.8, 0.65), (-2.1, -1.0, 0.6), (2.3, -0.6, 0.8)):
        facet_rock(mb, (x, y, 1.15), (s, s * 0.85, s * 0.7), rng, sub=1, moss=0.5, ground=False)
    for x, y in ((-3.2, -2.5), (3.1, -4.8)):
        leaf_clump(mb, (x, y, 2.1), (0.9, 0.8, 0.55), rng, fam='leaf_mid')
    # Wasser: Rinne flach, dann ueber die Kante bis zum Band der Fall-Segmente
    rows = []
    path = [(-6.0, 1.0), (-4.5, 1.0), (-3.0, 1.0), (-1.5, 1.0), (-0.6, 0.99), (-0.1, 0.93), (0.25, 0.72),
            (0.42, 0.42), (BAND_Y, 0.0)]
    for y, z in path:
        rows.append([((c / 4 - 0.5) * BAND_W, y, z + (0.06 * (1 - (2 * c / 4 - 1) ** 2) if z > 0.9 else 0))
                     for c in range(5)])
    um = UVMesh()
    water_strip(um, rows)
    finalize('waterfall_edge', 'water_set', mb, subs=[('waterfall_edge_water', um, water_mat())],
             empties={'water_top': (0, -6, 1.0), 'water_bottom': (0, BAND_Y, 0)},
             note='Abbruchkante: Flussrinne (Zulauf von -Y/Godot +Z) kippt ueber die Kante. water_bottom auf '
                  'water_top des obersten Fall-Segments setzen.')


def waterfall_pool():
    rng = random.Random(3301)
    mb = K.MB()
    R = 5.0
    ns = 14
    rings = [(0.0, 0.0), (2.4, 0.05), (4.2, 0.32), (5.6, 0.78)]
    verts = []
    for ri, (r, z) in enumerate(rings):
        if r == 0:
            verts.append([mb.vert((0, 0, z))])
            continue
        line = []
        for k in range(ns):
            a = k / ns * 2 * math.pi
            zz = z
            if ri == 3 and abs(math.sin(a) - 1) < 0.15:  # Abfluss nach +Y
                zz = 0.36
            line.append(mb.vert((r * math.cos(a), r * math.sin(a), zz)))
        verts.append(line)
    ins = Vector((0, 0, 3))
    for k in range(ns):
        k2 = (k + 1) % ns
        mb.face([verts[0][0], verts[1][k2], verts[1][k]], C('sand', 2), False, inside=Vector((0, 0, -3)))
        for ri in (1, 2):
            mb.face([verts[ri][k], verts[ri][k2], verts[ri + 1][k2], verts[ri + 1][k]],
                    C('rock_wet', 3) if ri == 1 else C('sand', 3), False, inside=Vector((0, 0, -3)))
    del ins
    # Randsteine (Luecke beim Abfluss +Y), hinten groesser
    for k in range(10):
        a = math.radians(115 + k * 31 + rng.uniform(-6, 6))
        back = max(0.0, -math.sin(a))
        s = 0.8 + 0.9 * back + rng.uniform(-0.1, 0.2)
        rr = R + 0.3 + rng.uniform(-0.2, 0.3)
        facet_rock(mb, (rr * math.cos(a), rr * math.sin(a), 0.25), (s, s * 0.85, s * 0.7), rng, sub=1,
                   fam=rng.choice(('rock', 'rock_wet')), moss=0.5)
    # Gischt am Aufprallpunkt
    K.add_shape(mb, K.ico(1), (0, -3.9, 0.5), (1.9, 1.2, 0.28), rng, lambda n: C('foam'), jitter=0.15,
                smooth=True)
    for x, y, s in ((-1.6, -2.6, 0.5), (1.5, -2.8, 0.45), (0.3, -2.2, 0.4)):
        K.add_shape(mb, K.ico(0), (x, y, 0.47), (s, s * 0.8, 0.12), rng, lambda n: C('foam'), smooth=True)
    # Wasserflaeche (eigenes Mesh), Fliessrichtung zum Abfluss (+Y)
    um = UVMesh()
    wl = 0.45
    nr = 12
    rw = 4.6

    def uvp(p):
        return ((p[0] + R) / (2 * R) * 2.0, (p[1] + R) * V_PER_M)
    for k in range(nr):
        a0, a1 = k / nr * 2 * math.pi, (k + 1) / nr * 2 * math.pi
        p0 = (0, 0, wl)
        p1 = (rw * math.cos(a0), rw * math.sin(a0), wl)
        p2 = (rw * math.cos(a1), rw * math.sin(a1), wl)
        um.quad([p0, p1, p2], [uvp(p0), uvp(p1), uvp(p2)])
    out = [(-1.2, 4.3, wl), (1.2, 4.3, wl), (1.3, 6.6, wl - 0.03), (-1.3, 6.6, wl - 0.03)]
    um.quad(out, [uvp(p) for p in out])
    finalize('waterfall_pool', 'water_set', mb, subs=[('waterfall_pool_water', um, water_mat())],
             empties={'water_in': (0, -4.2, wl), 'water_out': (0, 6.6, wl - 0.03), 'water_level': (0, 0, wl)},
             note='Gischt-Becken, Radius ~5,6 m. water_bottom des untersten Fall-Segments auf water_in setzen; '
                  'Abfluss nach +Y (Godot -Z) bei water_out. Wasserflaeche als eigenes Mesh (water_flow).')


def mist_cards():
    um = UVMesh()
    cards = [((0, 0.0, 0), 7.0, 5.0, 0.0), ((-1.5, -0.8, 0.2), 5.0, 4.0, math.radians(55)),
             ((1.6, -0.6, 0.1), 5.5, 4.2, math.radians(-50))]
    for (cx, cy, cz), w, hgt, rot in cards:
        d = Vector((math.cos(rot), math.sin(rot), 0))
        c = Vector((cx, cy, cz))
        pts = [c - d * w / 2, c + d * w / 2, c + d * w / 2 + Z * hgt, c - d * w / 2 + Z * hgt]
        um.quad(pts, [(0, 1), (1, 1), (1, 0), (0, 0)])
    # flache Bodenkarte (liegender Nebel)
    pts = [(-5, -3, 0.6), (5, -3, 0.6), (5, 4, 0.6), (-5, 4, 0.6)]
    um.quad(pts, [(0, 1), (1, 1), (1, 0), (0, 0)])
    finalize('mist_cards', 'deco', None, root_uv=(um, mist_mat()),
             note='Nebel-Karten: 3 senkrechte, gekreuzte Quads + 1 liegendes, je UV 0..1, Material mist '
                  '(Alpha-Blend, beidseitig). Am Fuss eines Wasserfalls platzieren; im Spiel gern durch einen '
                  'Billboard-/Fade-Shader ersetzen.')


def rapids_stones():
    rng = random.Random(3401)
    mb = K.MB()
    wl = 0.5
    for x, y, s in ((-2.2, -0.6, 0.75), (-0.6, 0.5, 0.6), (0.9, -0.3, 0.85), (2.4, 0.6, 0.55), (0.2, -1.5, 0.45)):
        facet_rock(mb, (x, y, 0), (s, s * 0.85, s * 0.75), rng, sub=1, fam='rock_wet', moss=0.25, sink=0.0)
        K.add_shape(mb, K.ico(0), (x, y + 0.08, wl), (s * 1.18, s * 1.1, 0.07), rng, lambda n: C('foam'),
                    smooth=False, jitter=0.1)
        K.add_blade(mb, [(x, y + s * 0.6, wl), (x, y + s * 1.6, wl), (x, y + s * 2.8, wl)],
                    [s * 0.7, s * 0.55, 0], (1, 0, 0), 0.03, lambda i, t: C('foam') if t else C('white'), droop=0.0)
    finalize('rapids_stones', 'rock', mb, empties={'water_level': (0, 0, wl)},
             note='Stromschnellen-Steine mit Gischtkragen und Kielwasser nach +Y (stromab = Godot -Z). '
                  'Ursprung = Flussbett, Wasserspiegel bei water_level (0,5 m).')


def river_pebbles():
    rng = random.Random(3501)
    mb = K.MB()
    for k in range(26):
        a = rng.uniform(0, 2 * math.pi)
        r = math.sqrt(rng.random())
        x, y = math.cos(a) * r * 2.4, math.sin(a) * r * 1.3
        s = rng.uniform(0.08, 0.34) * (1.2 - 0.5 * r)
        fam = rng.choice(('rock', 'rock', 'rock_wet', 'sand'))
        K.add_shape(mb, K.ico(0), (x, y, s * 0.3), (s, s * rng.uniform(0.6, 0.9), s * 0.5), rng,
                    lambda n, f=fam: C(f, 3 + round(n.z)), jitter=0.12, rot=rng.uniform(0, 6.3), smooth=False)
    finalize('river_pebbles', 'rock', mb, note='Flussufer-Kiesel, Streufeld ca. 5 x 2,6 m')


def log_bridge():
    rng = random.Random(3601)
    mb = K.MB()
    xs = [-6, -3, 0, 3, 6]
    rs = [0.6, 0.55, 0.52, 0.48, 0.44]
    pts = [(x, 0.15 * math.sin(x * 0.4), r * 0.95) for x, r in zip(xs, rs)]
    start = len(mb.f)
    K.add_tube(mb, pts, rs, 8, lambda k, i: (0, 0), rng=rng, wobble=0.05, ref_up=(0, 0, 1),
               cap_cell=C('cut_light'))

    def col(n, cell):
        if cell == C('cut_light'):
            return cell
        if n.z > 0.55:
            return C('moss', 3) if rng.random() < 0.6 else C('moss_light')
        return C('bark_dark' if rng.random() < 0.6 else 'bark_light', 2 + round(n.z))
    recolor(mb, start, col)
    # Wurzelteller am Ende -X
    K.add_shape(mb, K.ico(1), (-6.35, 0, 0.75), (0.35, 1.5, 1.35), rng,
                lambda n: C('clay', 1) if abs(n.x) > 0.6 else C('bark_dark', 2), jitter=0.12, smooth=False)
    for k in range(4):
        a = k / 4 * 2 * math.pi + 0.4
        d = Vector((0, math.cos(a), math.sin(a)))
        b = Vector((-6.3, 0, 0.75)) + d * 1.2
        K.add_tube(mb, [b, b + d * 0.7 + Vector((-0.4, 0, -0.2))], [0.12, 0.05], 3, lambda k, i: C('bark_dark', 2))
    # Aststummel
    for x, a in ((-1.5, 0.9), (2.5, -1.2)):
        b = Vector((x, 0, 0.9))
        d = Vector((0, math.sin(a), 0.8)).normalized()
        K.add_tube(mb, [b, b + d * 0.8], [0.12, 0.08], 4, lambda k, i: C('bark_light', 2), cap_cell=C('cut_light'))
    K.add_blade(mb, [(1.0, 0.1, 1.0), (1.4, 0.5, 1.4), (1.9, 0.9, 1.3)], [0.15, 0.2, 0], (0, 0, 1), 0.03,
                lambda i, t: C('leaf_mid', 4 if t else 2))
    finalize('log_bridge', 'deco', mb, empties={'walk_a': (-5.4, 0, 1.12), 'walk_b': (5.4, 0.05, 0.86)},
             note='Umgestuerzter Baumstamm als Bruecke, 12,7 m lang entlang X; begehbare Oberkante zwischen walk_a '
                  'und walk_b.')


# ------------------------------------------------------------------ Deko

def liana_curtains():
    for name, L, nstr, segs, leaves, seed in (('liana_curtain_4', 4.0, 6, 3, 2, 4101),
                                               ('liana_curtain_8', 8.0, 6, 5, 3, 4102),
                                               ('liana_curtain_14', 14.0, 5, 7, 3, 4103)):
        rng = random.Random(seed)
        mb = K.MB()
        bar = [(-1.8, 0, 0), (-0.9, 0.05, -0.25), (0, 0, -0.35), (0.9, -0.05, -0.22), (1.8, 0, 0.05)]
        K.add_tube(mb, bar, [0.09] * 5, 3, lambda k, i: C('liana_dark'))
        for s in range(nstr):
            x = -1.6 + 3.2 * (s + 0.5) / nstr + rng.uniform(-0.15, 0.15)
            ztop = -0.3 * (1 - (x / 1.8) ** 2) - 0.05
            ln = L * rng.uniform(0.62, 1.0)
            ph = rng.uniform(0, 6.3)
            p = [(x + 0.18 * math.sin(ph + t * 4), 0.25 * math.sin(ph * 0.7 + t * 3), ztop - ln * t)
                 for t in (i / segs for i in range(segs + 1))]
            K.add_tube(mb, p, [0.07 - 0.03 * i / segs for i in range(segs + 1)], 3,
                       lambda k, i: C('liana' if (i + k) % 3 else 'liana_dark'), phase=rng.uniform(0, 1))
            for j in range(leaves):
                q = Vector(p[min(segs, 1 + int((j + 0.5) / leaves * segs))])
                K.add_shape(mb, K.OCTA, q + Vector((0.18, 0.1, 0)), (0.32, 0.22, 0.08), rng,
                            K.shade_by_normal(PAL, 'leaf_mid', 3, rng), rot=rng.uniform(0, 6.3), smooth=False,
                            tilt=rng.uniform(-0.8, 0.8))
        mz = min(v.z for v in mb.v)
        for v in mb.v:
            v.z -= mz
        finalize(name, 'deco', mb, empties={'hang_point': (0, 0, -mz)},
                 note=f'Lianen-Vorhang ~{L:.0f} m. Ursprung unten mittig; zum Aufhaengen hang_point an den Ast setzen.')


def strangler_fig():
    rng = random.Random(4201)
    mb = K.MB()
    H = 9.0
    K.add_tube(mb, [(0, 0, -0.1), (0, 0, 3), (0.1, 0, 6), (0.15, 0.05, H)], [0.6, 0.52, 0.48, 0.44], 7,
               lambda k, i: C('fig_host') if (k + i) % 2 else C('bark_dark', 2), rng=rng, wobble=0.05,
               cap_cell=C('cut_light'))
    for r in range(5):
        a0 = r / 5 * 2 * math.pi
        turn = rng.uniform(0.8, 1.4) * (1 if r % 2 else -1)
        p = []
        for i in range(7):
            t = i / 6
            a = a0 + turn * t
            rad = 0.58 + 0.05 * math.sin(t * 7) + (0.75 * (t - 0.75) / 0.25 if t > 0.75 else 0)
            p.append((math.cos(a) * rad, math.sin(a) * rad, H - 0.3 - (H + 0.2) * t))
        K.add_tube(mb, p, [0.09, 0.11, 0.12, 0.13, 0.14, 0.17, 0.2], 3, lambda k, i: C('fig_root'))
    for zc in (3.2, 6.4):
        p = [(math.cos(a) * 0.62, math.sin(a) * 0.62, zc + 0.3 * math.sin(a * 2)) for a in
             (k / 5 * 2 * math.pi for k in range(6))]
        K.add_tube(mb, p, [0.08] * 6, 3, lambda k, i: C('fig_root'))
    for k in range(3):
        a = k / 3 * 2 * math.pi + 0.3
        leaf_clump(mb, (math.cos(a) * 0.9, math.sin(a) * 0.9, H + 0.2 + 0.3 * k), (1.1, 1.0, 0.75), rng,
                   fam=rng.choice(('leaf_dark', 'leaf_mid')))
    finalize('strangler_fig', 'deco', mb, note='Wuergefeige: helles Wurzelnetz um einen alten Wirtsstamm, ~10 m')


def heliconia():
    rng = random.Random(4301)
    mb = K.MB()
    for k in range(5):
        a = k / 5 * 2 * math.pi + rng.uniform(-0.3, 0.3)
        d = Vector((math.cos(a), math.sin(a), 0))
        hgt = rng.uniform(1.0, 1.5)
        base = d * 0.1
        top = base + d * 0.25 + Z * hgt
        K.add_tube(mb, [base, top], [0.035, 0.025], 3, lambda k, i: C('leaf_dark', 3))
        tip = top + d * 0.9 + Z * 0.35
        pts = [top, top + d * 0.25 + Z * 0.18, top + d * 0.5 + Z * 0.3, top + d * 0.75 + Z * 0.33, tip]
        K.add_blade(mb, pts, [0, 0.2, 0.24, 0.18, 0], Z.cross(d), 0.02,
                    lambda i, t: C('leaf_mid', 4 if t else 2) if i % 2 else C('leaf_light', 3 if t else 2),
                    droop=0.25)
    for k in range(2):
        a = k * math.pi + 0.8
        d = Vector((math.cos(a), math.sin(a), 0))
        b = d * 0.15
        top = b + Z * rng.uniform(1.4, 1.7) + d * 0.1
        K.add_tube(mb, [b, top], [0.03, 0.02], 3, lambda k, i: C('leaf_dark', 2))
        side = Z.cross(d)
        for j in range(6):
            p = top - Z * (j * 0.14) + side * (0.08 if j % 2 else -0.08)
            K.add_shape(mb, K.OCTA, p + side * (0.08 if j % 2 else -0.08), (0.14, 0.05, 0.05), rng,
                        lambda n, j=j: C('red', 4 if n.z > 0 else 2) if n.z > -0.5 else C('yellow', 3),
                        rot=math.atan2(side.y, side.x) + (0 if j % 2 else math.pi), smooth=False, tilt=0.5)
    finalize('heliconia', 'deco', mb, note='Helikonie mit Paddelblaettern und rot-gelben Zickzack-Bluetenstaenden, ~1,9 m')


def monstera_clump():
    rng = random.Random(4401)
    mb = K.MB()
    for k in range(7):
        a = k / 7 * 2 * math.pi + rng.uniform(-0.25, 0.25)
        d = Vector((math.cos(a), math.sin(a), 0))
        hgt = rng.uniform(0.5, 1.1)
        top = d * 0.45 + Z * hgt
        K.add_tube(mb, [d * 0.05, d * 0.25 + Z * hgt * 0.7, top], [0.04, 0.035, 0.03], 3,
                   lambda k, i: C('leaf_mid', 2))
        L = rng.uniform(0.9, 1.3)
        pts = [top + d * (L * t) + Z * (0.25 * math.sin(t * math.pi) - 0.35 * t * t) for t in
               (i / 6 for i in range(7))]
        wid = [0, 0.48, 0.36, 0.55, 0.38, 0.4, 0]
        K.add_blade(mb, pts, [w * L for w in wid], Z.cross(d), 0.03,
                    lambda i, t: C('leaf_dark', (4 if i % 2 else 3) if t else 1), droop=0.18)
    finalize('monstera_clump', 'deco', mb, note='Monstera-artige Riesenblaetter, Busch ~3 m breit')


def banana_plant():
    rng = random.Random(4501)
    mb = K.MB()
    K.add_tube(mb, [(0, 0, 0), (0.05, 0, 1.2), (0.08, 0.02, 2.4)], [0.2, 0.16, 0.13], 5,
               lambda k, i: C('leaf_mid', 2 + (k % 2)), rng=rng, wobble=0.05)
    top = Vector((0.08, 0.02, 2.4))
    for k in range(7):
        a = k / 7 * 2 * math.pi + rng.uniform(-0.2, 0.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        L = rng.uniform(1.8, 2.4)
        up = rng.uniform(0.5, 1.0)
        pts = [top + d * (L * t) + Z * (up * math.sin(t * math.pi * 0.8) * 1.4 - 0.9 * t * t) for t in
               (i / 5 for i in range(6))]
        K.add_blade(mb, pts, [0.05, 0.3, 0.34, 0.3, 0.22, 0], Z.cross(d), 0.03,
                    lambda i, t: C('leaf_light' if i % 2 else 'leaf_mid', 4 if t else 2), droop=0.12)
    # Bluetenstand mit kleinen gruenen Bananen
    d = Vector((0.8, -0.6, 0)).normalized()
    s0 = top + d * 0.1
    p = [s0, s0 + d * 0.45 + Z * 0.1, s0 + d * 0.6 - Z * 0.5]
    K.add_tube(mb, p, [0.04, 0.035, 0.03], 3, lambda k, i: C('leaf_dark', 3))
    K.add_shape(mb, K.OCTA, Vector(p[-1]) - Z * 0.22, (0.1, 0.1, 0.2), rng, lambda n: C('red', 2 + (n.z > 0)),
                smooth=False)
    for j in range(5):
        a = j / 5 * 2 * math.pi
        K.add_shape(mb, K.OCTA, Vector(p[1]) + Vector((math.cos(a) * 0.12, math.sin(a) * 0.12, -0.05)),
                    (0.04, 0.04, 0.13), rng, lambda n: C('leaf_light', 2), smooth=False, tilt=0.4, rot=a)
    finalize('banana_plant', 'deco', mb, note='Bananen-artige Staude, ~3,5 m')


def bamboo_group():
    rng = random.Random(4601)
    mb = K.MB()
    for k in range(8):
        a = k / 8 * 2 * math.pi + rng.uniform(-0.3, 0.3)
        r = rng.uniform(0.15, 0.6)
        b = Vector((math.cos(a) * r, math.sin(a) * r, -0.05))
        H = rng.uniform(6.0, 9.5)
        lean = Vector((math.cos(a), math.sin(a), 0)) * H * rng.uniform(0.06, 0.14)
        pts = [b + lean * (t * t) + Z * (H * t) for t in (i / 4 for i in range(5))]
        rad = rng.uniform(0.07, 0.1)
        K.add_tube(mb, pts, [rad * (1 - 0.3 * i / 4) for i in range(5)], 4,
                   lambda k, i: C('bamboo') if i % 2 == 0 else C('bamboo_node'), phase=rng.uniform(0, 1))
        for j in range(2):
            p = Vector(pts[3 + j]) + Vector((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 0))
            K.add_shape(mb, K.OCTA, p, (0.55, 0.4, 0.22), rng, K.shade_by_normal(PAL, 'leaf_light', 3, rng),
                        rot=rng.uniform(0, 6.3), smooth=False, tilt=rng.uniform(-0.5, 0.5))
    finalize('bamboo_group', 'deco', mb, note='Bambusgruppe, 8 Halme bis ~9,5 m')


def moss_cushion():
    rng = random.Random(4701)
    mb = K.MB()
    for x, y, s in ((0, 0, 1.0), (0.9, 0.4, 0.65), (-0.8, 0.3, 0.55)):
        K.add_shape(mb, K.ico(1), (x, y, 0.0), (s, s * 0.85, s * 0.42), rng,
                    lambda n: C('moss_light') if n.z > 0.8 and rng.random() < 0.4 else C('moss', 3 + round(n.z)),
                    jitter=0.12, smooth=True, rot=rng.uniform(0, 6.3))
    for k in range(4):
        a = rng.uniform(0, 6.3)
        p = Vector((math.cos(a) * 0.5, math.sin(a) * 0.4, 0.38))
        K.add_shape(mb, K.OCTA, p, (0.05, 0.05, 0.14), rng, lambda n: C('leaf_light', 4), smooth=False)
    mz = min(v.z for v in mb.v)
    for v in mb.v:
        v.z = max(v.z, -0.02)
    del mz
    finalize('moss_cushion', 'deco', mb, note='Moospolster, ~2,6 m')


def deadwood_mushrooms():
    rng = random.Random(4801)
    mb = K.MB()
    pts = [(-1.6, 0, 0.32), (-0.5, 0.05, 0.34), (0.6, -0.04, 0.3), (1.6, 0.02, 0.28)]
    start = len(mb.f)
    rings = K.add_tube(mb, pts, [0.36, 0.38, 0.35, 0.3], 7, lambda k, i: (0, 0), rng=rng, wobble=0.1,
                       ref_up=(0, 0, 1))

    def col(n, cell):
        if n.z > 0.6 and rng.random() < 0.6:
            return C('moss', 3)
        return C('weathered') if rng.random() < 0.4 else C('bark_dark', 1 + round(n.z))
    recolor(mb, start, col)
    for ring, c, out in ((rings[0], Vector(pts[0]), Vector((-1, 0, 0))), (rings[-1], Vector(pts[-1]), Vector((1, 0, 0)))):
        K.add_disc(mb, ring, c, c - out, [(0.7, C('bark_dark', 1))], C('cut_light'), sink=0.08, axis=out)
    for x, a in ((-1.1, 0.4), (-0.6, -0.5), (0.2, 0.6), (0.9, -0.3), (1.3, 0.5), (0.5, -0.9)):
        d = Vector((0, math.cos(a), math.sin(a) * 0.6)).normalized()
        p = Vector((x, 0, 0.33)) + d * 0.38
        K.add_shape(mb, K.OCTA, p + Z * 0.02, (0.17, 0.15, 0.04), rng,
                    lambda n: C('orange', 4) if n.z > 0 else C('cream'), smooth=False, rot=math.atan2(d.y, d.x))
    for x, y in ((-1.3, 0.55), (-1.0, 0.7), (0.4, -0.6), (1.1, 0.55), (1.4, 0.75)):
        hgt = rng.uniform(0.1, 0.2)
        K.add_tube(mb, [(x, y, 0), (x, y, hgt)], [0.025, 0.02], 3, lambda k, i: C('mushroom_white'))
        K.add_shape(mb, K.OCTA, (x, y, hgt + 0.02), (0.08, 0.08, 0.045), rng,
                    lambda n: C('mushroom') if n.z > 0 else C('mushroom_white'), smooth=False)
    finalize('deadwood_mushrooms', 'deco', mb, note='Totholz mit Baumpilzen und kleinen Pilzen, 3,4 m')


def termite_mound():
    rng = random.Random(4901)
    mb = K.MB()
    pts = [(0, 0, -0.1), (0.02, 0, 0.5), (0.05, 0.02, 1.2), (0.08, 0.05, 1.8), (0.1, 0.04, 2.3), (0.1, 0.05, 2.7)]
    K.add_tube(mb, pts, [0.95, 0.78, 0.55, 0.38, 0.22, 0.1], 8, lambda k, i: C('clay', 3 + ((k + i) % 2) - (i == 0)),
               groove=0.12, rng=rng, wobble=0.12, cap_cell=C('clay', 4))
    for k in range(3):
        a = k / 3 * 2 * math.pi + 0.6
        b = Vector((math.cos(a) * 0.55, math.sin(a) * 0.55, 0.3))
        H = rng.uniform(0.9, 1.6)
        K.add_tube(mb, [b, b + Vector((math.cos(a) * 0.15, math.sin(a) * 0.15, H * 0.6)), b + Vector((0, 0, H))],
                   [0.32, 0.2, 0.09], 6, lambda k, i: C('clay', 2 + ((k + i) % 2)), rng=rng, wobble=0.1,
                   cap_cell=C('clay', 4))
    for x, y, s in ((0.7, -0.5, 0.45), (-0.75, 0.3, 0.5)):
        K.add_shape(mb, K.ico(1), (x, y, 0.05), (s, s * 0.9, s * 0.55), rng, lambda n: C('clay', 2 + round(n.z)),
                    jitter=0.15, smooth=False)
    finalize('termite_mound', 'deco', mb, note='Termitenhuegel aus rotem Lehm, ~2,8 m')


def mangrove_roots():
    rng = random.Random(5001)
    mb = K.MB()
    K.add_tube(mb, [(0, 0, 1.4), (0.1, 0, 3.0), (0.15, 0.1, 4.4)], [0.22, 0.2, 0.16], 6,
               lambda k, i: C('bark_light', 3 - (k % 2)), rng=rng, wobble=0.05)
    for k in range(9):
        a = k / 9 * 2 * math.pi + rng.uniform(-0.2, 0.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        z0 = rng.uniform(1.2, 2.6)
        R = rng.uniform(1.6, 2.7)
        p = [d * 0.12 + Z * z0, d * (R * 0.45) + Z * (z0 + 0.35), d * (R * 0.85) + Z * (z0 * 0.45), d * R - Z * 0.15]
        K.add_tube(mb, p, [0.09, 0.08, 0.07, 0.07], 3,
                   lambda k, i: C('bark_dark', 1) if i == 2 else C('bark_light', 2 + (i == 0)))
    for k in range(3):
        a = k / 3 * 2 * math.pi
        leaf_clump(mb, (math.cos(a) * 0.9, math.sin(a) * 0.9, 4.6 + 0.3 * k), (1.2, 1.1, 0.75), rng,
                   fam=rng.choice(('leaf_dark', 'leaf_mid')))
    finalize('mangrove_roots', 'deco', mb, note='Mangrove mit Stelzwurzeln fuers Ufer; z=0 = Schlamm/Wasserlinie')


# ------------------------------------------------------------------ Riesenbaum (Kapok)

def bark_fn(rng, base=3):
    table = [rng.choice((-1, 0, 0, 1)) for _ in range(64)]

    def fn(k, i):
        fam = 'bark_light' if k % 2 == 0 else 'bark_dark'
        return C(fam, base + table[(k * 7 + i * 3) % 64])
    return fn


def add_fin(mb, ang, r0, L, H, thick, segs, bend, rng):
    d = Vector((math.cos(ang), math.sin(ang), 0))
    p = Vector((-math.sin(ang), math.cos(ang), 0))
    secs, cents = [], []
    for s in range(segs + 1):
        t = s / segs
        c = d * (r0 + t * L) + p * (bend * math.sin(math.pi * t))
        h = max(H * (1 - t) ** 1.7, 0.25)
        th = thick * (1 - 0.55 * t)
        dz = Vector((0, 0, -0.2))
        secs.append([mb.vert(c + p * th + dz), mb.vert(c + p * th * 0.6 + Z * h),
                     mb.vert(c - p * th * 0.6 + Z * h), mb.vert(c - p * th + dz)])
        cents.append(c + Z * h * 0.4)
    bf = bark_fn(rng, 3)
    for s in range(segs):
        a, b = secs[s], secs[s + 1]
        ins = (cents[s] + cents[s + 1]) / 2
        for q in range(3):
            mb.face([a[q], b[q], b[q + 1], a[q + 1]], bf(q, s), False, ins)
    mb.face(secs[-1], bf(1, segs), False, cents[-1] - d * 0.5)


def kapok_giant():
    rng = random.Random(5101)
    mb = K.MB()
    info = {'crown': [], 'fins': [], 'limbs': []}
    zs = [0, 0.8, 2.5, 7, 14, 21, 28, 34, 39, 43]
    rs = [2.4, 2.0, 1.75, 1.55, 1.42, 1.3, 1.18, 1.08, 0.98, 0.88]
    pts = [(0.3 * math.sin(z * 0.11), 0.25 * math.sin(z * 0.08 + 1), z) for z in zs]
    K.add_tube(mb, pts, rs, 12, bark_fn(rng), groove=0.1, rng=rng, wobble=0.035)
    info['trunk'] = (pts, rs)
    for k in range(7):
        f = (k / 7 * 2 * math.pi + rng.uniform(-0.2, 0.2), 1.4, rng.uniform(6, 8), rng.uniform(9, 12), 0.5,
             rng.uniform(-1.2, 1.2))
        add_fin(mb, *f[:5], 4, f[5], rng)
        info['fins'].append(f)
    cx, cy = pts[-1][0], pts[-1][1]
    top = Vector(pts[-1])
    limb_ends = []
    for k in range(6):
        a = k / 6 * 2 * math.pi + rng.uniform(-0.2, 0.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        s = top - Z * rng.uniform(1.0, 4.0)
        R = rng.uniform(10, 12.5)
        lp = [s, s + d * R * 0.45 + Z * 2.6, s + d * R + Z * 4.2]
        K.add_tube(mb, lp, [0.62, 0.45, 0.28], 6, bark_fn(rng), rng=rng, wobble=0.05)
        limb_ends.append(lp[-1])
        info['limbs'].append(lp)

    def clump(c, r, fam, base=3):
        info['crown'].append((Vector(c), tuple(r), fam))
        K.add_shape(mb, K.ico(1), c, r, rng, K.shade_by_normal(PAL, fam, base, rng), jitter=0.08,
                    rot=rng.uniform(0, 6.3), smooth=True)

    ring = []
    for k in range(10):
        a = k / 10 * 2 * math.pi + rng.uniform(-0.12, 0.12)
        R = 13.2 + rng.uniform(-0.8, 0.8)
        c = Vector((cx + R * math.cos(a), cy + R * math.sin(a), 48.2 + rng.uniform(-0.6, 0.6)))
        r = rng.uniform(5.0, 5.8)
        clump(c, (r, r, 2.4), rng.choice(('leaf_mid', 'leaf_dark')), base=4)
        ring.append(c)
    for k in range(6):
        a = (k + 0.5) / 6 * 2 * math.pi
        clump((cx + 6.5 * math.cos(a), cy + 6.5 * math.sin(a), 50.2 + rng.uniform(-0.3, 0.3)), (5.0, 5.0, 2.6),
              'leaf_mid', base=3)
    for k in range(3):
        a = k / 3 * 2 * math.pi + 0.4
        clump((cx + 2.2 * math.cos(a), cy + 2.2 * math.sin(a), 51.6), (4.6, 4.6, 2.4), 'leaf_light', base=3)
    under = []
    for k in range(5):
        a = (k + 0.3) / 5 * 2 * math.pi
        c = Vector((cx + 9.0 * math.cos(a), cy + 9.0 * math.sin(a), 45.4))
        clump(c, (3.6, 3.6, 1.6), 'leaf_dark', base=3)
        under.append(c)
    for c in ring:
        le = min(limb_ends, key=lambda p: (p - c).length)
        K.add_tube(mb, [le, (le + c) / 2 + Z * 0.8, c - Z * 1.2], [0.26, 0.18, 0.1], 5, bark_fn(rng))
    # Aufsitzerpflanzen auf den Hauptaesten
    for lp in info['limbs'][::2]:
        b = Vector(lp[1]) + Z * 0.4
        for j in range(5):
            a = j / 5 * 2 * math.pi
            d = Vector((math.cos(a), math.sin(a), 0))
            K.add_blade(mb, [b, b + d * 0.5 + Z * 0.5, b + d * 1.1 + Z * 0.55], [0.12, 0.2, 0], Z.cross(d), 0.05,
                        lambda i, t: C('leaf_light', 4 if t else 2), droop=0.25)
        K.add_shape(mb, K.OCTA, b + Z * 0.4, (0.25,) * 3, rng, lambda n: C('red'), smooth=False)
    # Lianen
    for c in under[::2]:
        start = c - Z * 1.2
        ang = rng.uniform(0, 6.3)
        d = Vector((math.cos(ang), math.sin(ang), 0))
        L = rng.uniform(14, 20)
        lp = [start - Z * (L * t) + d * (1.2 * math.sin(t * math.pi * 1.3)) for t in (i / 6 for i in range(7))]
        K.add_tube(mb, lp, [0.16 - 0.06 * i / 6 for i in range(7)], 3, lambda k, i: C('liana'))
        for j in range(3):
            K.add_shape(mb, K.OCTA, lp[1 + j * 2] + d.cross(Z) * 0.25, (0.7, 0.45, 0.18), rng,
                        K.shade_by_normal(PAL, 'leaf_mid', 3, rng), rot=rng.uniform(0, 6.3), smooth=False)
    return mb, info


def kapok_lod(info, level):
    import rainforest_trees as RT
    rng = random.Random(5102 if level == 'mid' else 5103)
    mb = K.MB()
    pts, rs = info['trunk']
    if level == 'mid':
        sel = [0, 3, 6, len(pts) - 1]
        K.add_tube(mb, [pts[i] for i in sel], [rs[i] * 1.05 for i in sel], 6,
                   lambda k, i: C('bark_light' if k % 2 == 0 else 'bark_dark', 3))
        for ang, r0, L, H, thick, bend in info['fins']:
            add_fin(mb, ang, r0, L, H, thick * 1.1, 1, 0, rng)
        for lp in info['limbs']:
            K.add_tube(mb, [lp[0], lp[-1]], [0.6, 0.3], 4, lambda k, i: C('bark_dark', 3))
        blobs = RT.merge_crown(info['crown'], 9)
        sub = 1
    else:
        K.add_tube(mb, [pts[0], pts[-1]], [rs[0] * 1.2, rs[-1] * 1.3], 4, lambda k, i: C('bark_dark', 3))
        for ang, r0, L, H, thick, bend in info['fins'][::2]:
            d = Vector((math.cos(ang), math.sin(ang), 0))
            a, b, c = mb.vert(d * r0 + Z * H), mb.vert(d * (r0 + L)), mb.vert(d * r0 - Z * 0.2)
            mb.face([a, b, c], C('bark_dark', 3), False, inside=Vector((0, 0, 0)) + Z.cross(d))
        blobs = RT.merge_crown(info['crown'], 5)
        sub = 0
    for c, r, fam in blobs:
        K.add_shape(mb, K.ico(sub), c, (r.x * 1.04, r.y * 1.04, r.z * 1.04), rng,
                    K.shade_by_normal(PAL, fam, 3, rng, noise=0.15), jitter=0.05, rot=rng.uniform(0, 6.3),
                    smooth=True)
    return mb


def kapok_all():
    mb, info = kapok_giant()
    lods = {'mid': 'kapok_giant_mid.glb', 'far': 'kapok_giant_far.glb'}
    finalize('kapok_giant', 'giant', mb, lods=lods,
             note='Brettwurzel-Riesenbaum (Kapok-artig) ~54 m mit Schirmkrone ~38 m; LODs _mid/_far')
    finalize('kapok_giant_mid', 'giant_mid', kapok_lod(info, 'mid'), note='LOD mittel von kapok_giant')
    finalize('kapok_giant_far', 'giant_far', kapok_lod(info, 'far'), note='LOD fern von kapok_giant')


# ------------------------------------------------------------------ Tiere (ruhend, freundlich)

def perch_branch(mb, rng, z, length=1.3):
    p = [(-length / 2, 0, z - 0.02), (0, 0.02, z + 0.02), (length / 2, -0.03, z - 0.01)]
    K.add_tube(mb, p, [0.06, 0.055, 0.045], 6, lambda k, i: C('bark_dark' if k % 2 else 'bark_light', 3),
               cap_cell=C('cut_light'), cap_start_cell=C('cut_light'))
    for sx in (-1, 1):
        K.add_shape(mb, K.OCTA, (sx * length * 0.42, 0.08, z + 0.08), (0.16, 0.08, 0.03), rng,
                    lambda n: C('leaf_mid', 4 if n.z > 0 else 2), smooth=False, rot=sx * 0.6)


def lift_to_ground(mb):
    mz = min(v.z for v in mb.v)
    for v in mb.v:
        v.z -= mz
    return -mz


def ara_branch():
    rng = random.Random(6101)
    mb = K.MB()
    zb = 0.12
    perch_branch(mb, rng, zb)
    K.add_shape(mb, K.ico(1), (0, 0.02, zb + 0.24), (0.1, 0.095, 0.17), rng,
                lambda n: C('red', 3 + (n.z > 0.5)), smooth=True, tilt=-0.2)
    head = Vector((0, 0.05, zb + 0.44))
    K.add_shape(mb, K.ico(1), head, (0.08, 0.085, 0.08), rng, lambda n: C('red', 4), smooth=True)
    K.add_shape(mb, K.OCTA, head + Vector((0, 0.055, 0.0)), (0.06, 0.03, 0.045), rng, lambda n: C('white'),
                smooth=False)
    for sx in (-1, 1):
        K.add_shape(mb, K.OCTA, head + Vector((sx * 0.055, 0.06, 0.015)), (0.014, 0.014, 0.016), rng,
                    lambda n: C('black'), smooth=False)
    K.add_shape(mb, K.OCTA, head + Vector((0, 0.11, -0.035)), (0.03, 0.05, 0.045), rng,
                lambda n: C('cream') if n.z > -0.2 else C('black'), smooth=False, tilt=0.5)
    for sx in (-1, 1):
        K.add_blade(mb, [(sx * 0.09, 0.0, zb + 0.36), (sx * 0.1, -0.06, zb + 0.22), (sx * 0.08, -0.12, zb + 0.06),
                         (sx * 0.05, -0.16, zb - 0.06)], [0.06, 0.065, 0.045, 0], (0, 0, 1), 0.02,
                    lambda i, t: C(('red', 'yellow', 'blue')[min(i, 2)], 3 + t))
    K.add_blade(mb, [(0, -0.06, zb + 0.1), (0, -0.1, zb - 0.15), (0, -0.13, zb - 0.38), (0, -0.15, zb - 0.55)],
                [0.05, 0.055, 0.04, 0], (1, 0, 0), 0.015, lambda i, t: C('red' if i == 0 else 'blue', 3 + t))
    for sx in (-1, 1):
        K.add_shape(mb, K.OCTA, (sx * 0.04, 0.05, zb + 0.06), (0.025, 0.035, 0.02), rng, lambda n: C('grey_beak'),
                    smooth=False)
    off = lift_to_ground(mb)
    finalize('ara_branch', 'deco', mb, empties={'perch': (0, 0, zb + off)},
             note='Ara auf Aststueck (sitzt ruhig, ohne Animation). perch = Astmitte zum Andocken an Baum-Aeste.')


def toucan_branch():
    rng = random.Random(6201)
    mb = K.MB()
    zb = 0.12
    perch_branch(mb, rng, zb, 1.1)

    def body_col(n):
        if n.y > 0.35 and n.z > -0.1:
            return C('white')
        return C('black')
    K.add_shape(mb, K.ico(1), (0, 0.0, zb + 0.23), (0.095, 0.1, 0.15), rng, body_col, smooth=True, tilt=-0.15)
    head = Vector((0, 0.04, zb + 0.4))
    K.add_shape(mb, K.ico(1), head, (0.07, 0.075, 0.07), rng,
                lambda n: C('white') if n.y > 0.3 and n.z < 0.2 else C('black'), smooth=True)
    for sx in (-1, 1):
        K.add_shape(mb, K.OCTA, head + Vector((sx * 0.055, 0.035, 0.015)), (0.012, 0.026, 0.026), rng,
                    lambda n: C('eye_blue'), smooth=False)
        K.add_shape(mb, K.OCTA, head + Vector((sx * 0.065, 0.04, 0.015)), (0.008, 0.01, 0.01), rng,
                    lambda n: C('black'), smooth=False)
    b0 = head + Vector((0, 0.06, -0.005))
    K.add_tube(mb, [b0, b0 + Vector((0, 0.13, -0.02)), b0 + Vector((0, 0.24, -0.06))], [0.045, 0.034, 0.016], 4,
               lambda k, i: C('beak', 3 + (k == 1)) if i == 0 else C('orange', 3), cap_cell=C('black'),
               ref_up=(1, 0, 0))
    for sx in (-1, 1):
        K.add_blade(mb, [(sx * 0.085, 0.0, zb + 0.32), (sx * 0.09, -0.07, zb + 0.17), (sx * 0.06, -0.12, zb + 0.04)],
                    [0.055, 0.05, 0], (0, 0, 1), 0.02, lambda i, t: C('black'))
    K.add_blade(mb, [(0, -0.07, zb + 0.12), (0, -0.11, zb - 0.06), (0, -0.13, zb - 0.22)], [0.045, 0.05, 0],
                (1, 0, 0), 0.015, lambda i, t: C('black'))
    K.add_shape(mb, K.OCTA, (0, -0.02, zb + 0.09), (0.04, 0.03, 0.025), rng, lambda n: C('red'), smooth=False)
    for sx in (-1, 1):
        K.add_shape(mb, K.OCTA, (sx * 0.035, 0.04, zb + 0.06), (0.022, 0.03, 0.018), rng, lambda n: C('eye_blue', ),
                    smooth=False)
    off = lift_to_ground(mb)
    finalize('toucan_branch', 'deco', mb, empties={'perch': (0, 0, zb + off)},
             note='Tukan auf Aststueck (ruhend, ohne Animation). perch = Astmitte.')


def _frame(fwd, up):
    """3x3-Matrix (Spalten = lokales x, y, z): lokales +Y entlang fwd, +Z moeglichst entlang up."""
    f = Vector(fwd).normalized()
    u = Vector(up)
    u = (u - f * u.dot(f)).normalized()
    r = f.cross(u)
    return Matrix((r, f, u)).transposed()


def _on(center, M, radii, d, lift=1.0):
    """Punkt auf der Oberflaeche eines Ellipsoids (lokale Richtung d)."""
    d = Vector(d).normalized()
    return Vector(center) + M @ Vector((d.x * radii[0], d.y * radii[1], d.z * radii[2])) * lift


def _blob(mb, center, radii, M, color_fn, sub=0):
    """Kleines Ellipsoid (Ikosaeder, flach schattiert) mit Orientierung M; color_fn(d) mit d =
    lokale Richtung der Flaechenmitte."""
    vs, fs = K.ico(sub)
    c = Vector(center)
    base = len(mb.v)
    for v in vs:
        mb.vert(c + M @ Vector((v.x * radii[0], v.y * radii[1], v.z * radii[2])))
    for f in fs:
        d = (vs[f[0]] + vs[f[1]] + vs[f[2]]).normalized()
        mb.face([base + i for i in f], color_fn(d), False, inside=c)


def _ell(mb, center, radii, M, nu, nv, rng, color_fn, jitter=0.0, shape=None):
    """Facettiertes Ellipsoid aus Dreiecksbaendern (Ringe um eine halbe Teilung versetzt, wie die
    Referenz-Facetten). Pole entlang lokal Z; 2*nv*(nu-1) Dreiecke. shape(d) skaliert den Radius."""
    c = Vector(center)
    dirs = [Vector((0, 0, 1))]
    rings = [[0]]
    for i in range(1, nu):
        th = math.pi * i / nu
        off = 0.5 * (i % 2)
        ring = []
        for j in range(nv):
            ph = 2 * math.pi * (j + off) / nv
            dirs.append(Vector((math.sin(th) * math.cos(ph), math.sin(th) * math.sin(ph), math.cos(th))))
            ring.append(len(dirs) - 1)
        rings.append(ring)
    dirs.append(Vector((0, 0, -1)))
    rings.append([len(dirs) - 1])
    base = len(mb.v)
    for d in dirs:
        s = (1.0 + rng.uniform(-jitter, jitter)) * (shape(d) if shape else 1.0)
        mb.vert(c + M @ Vector((d.x * radii[0] * s, d.y * radii[1] * s, d.z * radii[2] * s)))

    def tri(a, b, e):
        d = (dirs[a] + dirs[b] + dirs[e]).normalized()
        mb.face([base + a, base + b, base + e], color_fn(d), False, inside=c)
    for i in range(len(rings) - 1):
        a, b = rings[i], rings[i + 1]
        if len(a) == 1:
            for j in range(nv):
                tri(a[0], b[j], b[(j + 1) % nv])
        elif len(b) == 1:
            for j in range(nv):
                tri(a[j], a[(j + 1) % nv], b[0])
        elif i % 2 == 0:  # a ohne Versatz, b um eine halbe Teilung weiter
            for j in range(nv):
                tri(a[j], a[(j + 1) % nv], b[j])
                tri(b[j], b[(j + 1) % nv], a[(j + 1) % nv])
        else:  # a versetzt, b nicht
            for j in range(nv):
                tri(b[j], b[(j + 1) % nv], a[j])
                tri(a[j], a[(j + 1) % nv], b[(j + 1) % nv])


def _sloth_branch(zb):
    """Geschwungener Ast: dick am Stamm (lokal -x, steckt im Feigenstamm), verjuengt sich zur Spitze,
    leichter Bogen nach oben und zur Seite. Liefert (Punkte, Radien, Mitte(x), Radius(x))."""
    xs = [-0.86, -0.58, -0.3, -0.02, 0.26, 0.52, 0.74, 0.9]
    rad = [0.15, 0.1, 0.075, 0.064, 0.056, 0.045, 0.034, 0.022]

    def ctr(x):
        t = (x + 0.86) / 1.76
        return Vector((x, 0.12 * math.sin(t * math.pi * 1.4), zb - 0.05 + 0.11 * math.sin(t * math.pi) + 0.06 * t ** 3))

    def r_at(x):
        for i in range(len(xs) - 1):
            if x <= xs[i + 1]:
                t = (x - xs[i]) / (xs[i + 1] - xs[i])
                return rad[i] + (rad[i + 1] - rad[i]) * t
        return rad[-1]
    return [ctr(x) for x in xs], rad, ctr, r_at


def _leaf(mb, p0, d, length, width):
    """Spitzes Low-Poly-Blatt mit Mittelfalz, beidseitig sichtbar (15 Dreiecke)."""
    d = Vector(d).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 0.2:
        side = Vector((1, 0, 0))
    pts = [p0, p0 + d * length * 0.3 + Vector((0, 0, 0.02)), p0 + d * length * 0.68,
           p0 + d * length + Vector((0, 0, -0.03))]
    K.add_blade(mb, pts, [width * 0.3, width, width * 0.7, 0], side, 0.006,
                lambda i, top: (C('leaf_light' if i == 1 else 'leaf_mid', 3 + (i == 0)) if top
                                else C('leaf_dark', 3)), droop=0.22)


def _twig(mb, base, pts_rel, radii, leaves):
    pts = [base] + [base + Vector(p) for p in pts_rel]
    K.add_tube(mb, pts, radii, 4, lambda k, i: C('sloth_branch_dark' if k % 2 else 'sloth_branch'),
               cap_cell=C('sloth_branch_dark'))
    tip = pts[-1]
    for d, L, w in leaves:
        _leaf(mb, tip, d, L, w)


def _claws(mb, ctr, r_at, x, phi0, phi1):
    """Drei lange, gebogene Krallen (elfenbein) um den Ast (Winkel phi um die Astachse, 0 = vorne/+Y,
    90 = oben)."""
    for k, dx in enumerate((-0.022, 0.0, 0.022)):
        xx = x + dx
        c, r = ctr(xx), r_at(xx)
        pts = []
        for i in range(4):
            t = i / 3
            a = math.radians(phi0 + (phi1 - phi0) * t * (0.9 + 0.06 * k))
            rr = r + 0.03 - 0.014 * t
            pts.append(c + Vector((0, math.cos(a) * rr, math.sin(a) * rr)))
        K.add_tube(mb, pts, [0.021, 0.017, 0.011, 0.004], 3,
                   lambda kk, i: C('sloth_claw_tip') if i == 0 else C('sloth_claw'), cap_cell=C('sloth_claw'),
                   ref_up=(1, 0, 0))


def _fur(rng, light=0.2, dark=0.14):
    r = rng.random()
    return C('sloth_fur_light') if r < light else (C('sloth_fur_dark') if r < light + dark else C('sloth_fur'))


def sloth_hanging():
    """Dreifinger-Faultier nach den Referenzbildern des Users (docs/art/ref/faultier/): haengt mit allen
    vier Gliedmassen unter einem olivbraunen Ast, Ruecken nach unten, Koerper rundlich-weich, Kopf zum
    Betrachter gedreht und leicht schraeg (Gesicht nach vorn-unten, der Spieler steht darunter).
    Flach schattiert, ohne Texturen (nur Palettenzellen)."""
    rng = random.Random(6302)
    mb = K.MB()
    zb = 0.64
    pts, rad, ctr, r_at = _sloth_branch(zb)
    s0 = len(mb.f)
    pts = [ctr(-0.86 + 1.76 * i / 8) for i in range(9)]
    rad = [r_at(p.x) for p in pts]
    K.add_tube(mb, pts, rad, 6, lambda k, i: C('sloth_branch'), groove=0.06, rng=rng, wobble=0.05,
               cap_cell=C('sloth_branch_dark'), cap_start_cell=C('sloth_branch_dark'))

    def bark(n, cell):
        if n.z > 0.55 and rng.random() < 0.35:
            return C('moss', 3)
        return C('sloth_branch_dark') if (n.z < -0.2 or rng.random() < 0.3) else C('sloth_branch')
    recolor(mb, s0, bark)
    # Zwei Seitenzweige und ein Blattbueschel an der Spitze (Blaetter seitlich und haengend wie in der Referenz)
    _twig(mb, ctr(0.5), [(0.06, 0.05, 0.07), (0.14, 0.1, 0.1)], [0.022, 0.015, 0.008],
          [((0.6, 0.7, -0.2), 0.27, 0.085), ((0.2, 0.9, 0.35), 0.25, 0.08), ((0.9, -0.1, -0.35), 0.26, 0.08)])
    _twig(mb, ctr(-0.16), [(-0.03, -0.08, 0.06), (-0.08, -0.15, 0.08)], [0.02, 0.014, 0.008],
          [((-0.5, -0.7, -0.3), 0.26, 0.08), ((0.3, -0.8, 0.2), 0.25, 0.078)])
    tip = pts[-1]
    for d in ((1, 0.3, -0.25), (0.6, -0.6, -0.45), (0.6, 0.6, 0.45)):
        _leaf(mb, tip, d, 0.26, 0.08)

    # Koerper: rundlich, Ruecken nach unten, Bauch zum Ast; Kopfende (+x) etwas tiefer
    bc = Vector((0.0, 0.03, zb - 0.4))
    ax = Vector((1, 0, -0.22)).normalized()
    up = Vector((0, -0.25, 1.0))
    up = (up - ax * up.dot(ax)).normalized()
    Mb = Matrix((up.cross(ax), up, ax)).transposed()  # lokal Z = Laengsachse, lokal Y = zum Ast
    rb = (0.2, 0.19, 0.28)
    _ell(mb, bc, rb, Mb, 6, 10, rng, lambda d: _fur(rng, 0.2 + 0.25 * (d.y > 0.5)), jitter=0.05,
         shape=lambda d: 1.0 + 0.1 * max(0.0, -d.z) - 0.04 * max(0.0, d.z))

    # Gliedmassen: lang und kraeftig, greifen von unten an den Ast, Krallen haken vorn ueber den Ast
    def on_body(lz, ly, lx):
        return bc + Mb @ Vector((lx * rb[0], ly * rb[1], lz * rb[2]))

    def hand_pt(x, phi):
        a = math.radians(phi)
        return ctr(x) + Vector((0, math.cos(a), math.sin(a))) * (r_at(x) + 0.012)
    limbs = [  # (Ansatz am Koerper, x am Ast, Winkel der Hand, Krallen von -> bis, Ausbeulung)
        (on_body(0.55, 0.6, 0.55), 0.3, -62, -55, 125, Vector((0.02, 0.06, 0))),
        (on_body(0.45, 0.6, -0.55), 0.1, 242, 220, 80, Vector((0.0, -0.06, 0))),
        (on_body(-0.55, 0.6, 0.55), -0.18, -62, -55, 125, Vector((-0.02, 0.06, 0))),
        (on_body(-0.62, 0.6, -0.55), -0.38, 242, 220, 80, Vector((-0.02, -0.06, 0))),
    ]
    for sh, x, ph, c0, c1, bend in limbs:
        h = hand_pt(x, ph)
        lp = [sh, sh.lerp(h, 0.4) + bend, sh.lerp(h, 0.78) + bend * 0.5, h]
        K.add_tube(mb, lp, [0.09, 0.088, 0.072, 0.056], 7, lambda k, i: _fur(rng, 0.25, 0.12),
                   cap_cell=C('sloth_fur_dark'), phase=0.3)
        _claws(mb, ctr, r_at, x, c0, c1)

    # Kopf: rundlich, Gesicht nach vorn-unten, leicht schraeg geneigt
    hc = bc + ax * 0.36 + Vector((0.0, 0.12, -0.09))
    Mh = _frame((0.2, 0.8, -0.56), (0.35, 0.25, 1.0))
    rh = (0.168, 0.152, 0.158)

    def head_col(d):
        if d.y > 0.05 and d.z < 0.62 - 0.25 * abs(d.x):
            return C('sloth_face')
        return _fur(rng, 0.3, 0.08)
    _ell(mb, hc, rh, Mh, 7, 12, rng, head_col, jitter=0.02, shape=lambda d: 1.0 - 0.06 * max(0.0, d.y) * d.z)
    # Schnauze (cremefarbener Huegel), graue Nase, sanftes Laecheln
    mz = _on(hc, Mh, rh, (0, 0.9, -0.42), 0.9)
    _blob(mb, mz, (0.07, 0.042, 0.048), Mh, lambda d: C('sloth_face'))
    nose = _on(hc, Mh, rh, (0, 0.92, -0.24), 1.1)
    _blob(mb, nose, (0.036, 0.024, 0.027), Mh, lambda d: C('sloth_nose') if d.z > -0.3 else C('sloth_mask'))
    smile = [mz + Mh @ Vector((u * 0.042, 0.041 - 0.008 * u * u, -0.022 + 0.015 * u * u))
             for u in (-1.0, -0.5, 0.0, 0.5, 1.0)]
    K.add_tube(mb, smile, [0.005, 0.0065, 0.007, 0.0065, 0.005], 3, lambda kk, i: C('sloth_mask'),
               ref_up=tuple(Mh.col[1]))
    # Augenmaske als schraeger Streifen (innen oben -> aussen unten), grosse dunkle Augen mit Glanzpunkt
    for sx in (-1, 1):
        dd = Vector((sx * 0.4, 0.84, 0.2)).normalized()
        pc = _on(hc, Mh, rh, dd, 0.99)
        nrm = (Mh @ dd).normalized()
        out = (Mh @ Vector((sx * 1.0, -0.2, -0.5))).normalized()
        out = (out - nrm * out.dot(nrm)).normalized()
        Mm = Matrix((out, nrm, out.cross(nrm))).transposed()
        _blob(mb, pc + out * 0.026, (0.08, 0.016, 0.038), Mm, lambda d: C('sloth_mask'))
        eye = pc + nrm * 0.013 - out * 0.004
        _blob(mb, eye, (0.026, 0.012, 0.026), Mm, lambda d: C('sloth_iris'))
        _blob(mb, eye + nrm * 0.007, (0.016, 0.009, 0.016), Mm, lambda d: C('black'))
        _blob(mb, eye + nrm * 0.015 + Mh @ Vector((-sx * 0.007, 0, 0.008)), (0.006, 0.003, 0.006), Mm,
              lambda d: C('white'))
    # Firmen-Ohrmarke (gelb, Inventarnummer): kleines Etikett am rechten Ohr
    ear = _on(hc, Mh, rh, (0.95, -0.15, 0.25), 0.98)
    Mt = K.frame_matrix(ear + Mh @ Vector((0.006, 0, -0.02)), Mh @ Vector((1, 0, 0)),
                        x_hint=tuple(Mh @ Vector((0, 1, 0))))
    K.add_box_mat(mb, Mt, (0.034, 0.008, 0.036), lambda n: C('yellow', 3 + (n.z > 0.3)))

    off = lift_to_ground(mb)
    finalize('sloth_hanging', 'deco', mb, empties={'branch': (0, 0, ctr(0.0).z + off)}, budget=1200,
             note='Dreifinger-Faultier nach User-Referenz: haengt mit allen vier Gliedmassen unter einem '
                  'olivbraunen Ast (dicke Seite -X steckt im Feigenstamm), Ruecken nach unten, Gesicht nach '
                  '+Y und unten (Godot -Z). branch = Astmitte am Ursprung.')


# ------------------------------------------------------------------ Main

def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.curves, bpy.data.cameras, bpy.data.lights):
        for d in list(coll):
            coll.remove(d)


def build_all(out_dir, export=True, only=None):
    """only: Liste von Schritt-Namen (z. B. sloth_hanging); dann werden nur diese Modelle gebaut und ihre
    Eintraege im vorhandenen manifest.json ersetzt (die uebrigen GLBs bleiben unangetastet)."""
    clear_scene()
    steps = [boulders, cliffs, rock_arches, karst_needles, waterfall_edge, waterfall_falls, waterfall_pool,
             mist_cards, rapids_stones, river_pebbles, log_bridge, liana_curtains, strangler_fig, kapok_all,
             heliconia, monstera_clump, banana_plant, bamboo_group, moss_cushion, deadwood_mushrooms,
             termite_mound, mangrove_roots, ara_branch, toucan_branch, sloth_hanging]
    os.makedirs(out_dir, exist_ok=True)
    global EXPORT_DIR
    EXPORT_DIR = out_dir if export else None
    if only:
        steps = [fn for fn in steps if fn.__name__ in only]
    for fn in steps:
        fn()
    if only:
        path = os.path.join(out_dir, 'manifest.json')
        with open(path, encoding='utf-8') as fh:
            manifest = json.load(fh)
        for n in ORDER:
            manifest['models'][n] = MODELS[n]['entry']
        with open(path, 'w', encoding='utf-8', newline='\n') as fh:
            json.dump(manifest, fh, indent=1, ensure_ascii=False)
            fh.write('\n')
        return {'models': {n: MODELS[n]['entry'] for n in ORDER}}
    manifest = {
        'generated_by': 'scripts/blender/jungle_kit.py',
        'license': 'CC0',
        'palette': 'jungle_palette (256x256, in jedes GLB eingebettet; leaf_*/bark_* = Farben der Regenwald-Baeume)',
        'axes': 'Koordinaten in Godot-Achsen (Y oben). Front der Modelle = Godot -Z (Blender +Y). Meter.',
        'origin': 'bottom_center (Ausnahmen stehen in note)',
        'materials': {
            'jungle_palette': 'Palettentextur, UV je Flaeche auf Zellmitte (Nearest-Filter).',
            'water_flow': 'Wasserband/-flaeche: UV.x quer 0..1, UV.y waechst in Fliessrichtung, 2,5 m = 1,0; '
                          'Fall-Segmente haben ganzzahlige V-Laengen (nahtlos stapelbar). Scroll: '
                          'texture(tex, UV - vec2(0.0, TIME * speed)).',
            'mist': 'Nebel-Karte, Alpha-Blend, beidseitig, UV 0..1 je Quad.'},
        'budgets': BUDGET,
        'models': {n: MODELS[n]['entry'] for n in ORDER},
    }
    with open(os.path.join(out_dir, 'manifest.json'), 'w', encoding='utf-8') as fh:
        json.dump(manifest, fh, indent=1, ensure_ascii=False)
        fh.write('\n')
    return manifest


# ------------------------------------------------------------------ Vorschau

def _label(text, loc, size, yaw):
    cu = bpy.data.curves.new('lbl', 'FONT')
    cu.body = text
    cu.size = size
    cu.align_x = 'CENTER'
    ob = bpy.data.objects.new('lbl_' + text, cu)
    ob.location = loc
    ob.rotation_euler = (math.radians(90), 0, math.radians(yaw))
    import kahl_preview as P
    ob.data.materials.append(P._label_mat())
    bpy.context.scene.collection.objects.link(ob)
    return ob


def _place(name, loc):
    MODELS[name]['objs'][0].location = Vector(loc)


def _row(names, z, gap, yaw, label_size, y=0.0, x_start=None, widths=None):
    """Legt Modelle in einer Reihe ab. Kamera blickt von +Y (yaw ~180): +X erscheint links,
    deshalb laufen die Positionen von +X nach -X (Lesereihenfolge links -> rechts)."""
    ws = widths or [max(MODELS[n]['entry']['size_xyz'][0], MODELS[n]['entry']['size_xyz'][2]) for n in names]
    total = sum(ws) + gap * (len(names) - 1)
    x = total / 2 if x_start is None else x_start
    for n, w in zip(names, ws):
        cx = x - w / 2
        _place(n, (cx, y, z))
        _label(n, (cx, y + w * 0.5 + 1.5 * label_size, z - 1.6 * label_size), label_size, yaw)
        x -= w + gap
    return total


def render_preview(out_png, tmp_dir):
    import kahl_preview as P
    importlib.reload(P)
    cam = P.setup_scene(2400, 1200)
    yaw = 180 - 18
    panels = []
    for n in MODELS:  # alles erst aus dem Bild, sonst stehen ungesetzte Modelle im ersten Panel
        _place(n, (0, 0, 5000))
    # A: Klippen, Felsnadeln, Boegen
    zA = 0.0
    tA = _row(['cliff_6', 'cliff_12', 'cliff_12_b', 'cliff_20', 'karst_needle_15', 'karst_needle_25',
               'karst_needle_40', 'rock_arch_a', 'rock_arch_b'], zA, 4.0, yaw, 2.6)
    a = os.path.join(tmp_dir, '_jk_a.png')
    P.render_panel(cam, (0, 0, zA + 17), tA + 14, (2400, 1150), a, elev_deg=14, yaw_deg=yaw)
    panels.append(a)
    # B: Felsbrocken, Stromschnellen, Kiesel
    zB = -200.0
    tB = _row(['rock_boulder_a', 'rock_boulder_b', 'rock_boulder_c', 'rock_boulder_d', 'rock_boulder_e',
               'rock_boulder_f', 'rapids_stones', 'river_pebbles'], zB, 1.6, yaw, 0.6)
    b = os.path.join(tmp_dir, '_jk_b.png')
    P.render_panel(cam, (0, 0, zB + 1.6), tB + 4, (2400, 560), b, elev_deg=22, yaw_deg=yaw)
    panels.append(b)
    # C: Wasserfall montiert + Einzelteile
    zC = -400.0
    px = 14.0
    _place('waterfall_pool', (px, 0, zC))
    fz = zC + 0.45
    _place('waterfall_fall_10', (px, -4.2 - BAND_Y, fz))
    _place('waterfall_fall_5', (px, -4.2 - BAND_Y, fz + 10))
    _place('waterfall_edge', (px, -4.2 - BAND_Y, fz + 15))
    _label('edge + fall_5 + fall_10 + pool', (px, 9, zC - 2.4), 1.3, yaw)
    _place('mist_cards', (-16.0, -6.0, zC + 6.0))
    _label('mist_cards (Alpha nur im Spiel)', (-16.0, 0, zC + 4.6), 1.1, yaw)
    _place('waterfall_fall_20', (-2.0, -4.0, zC))
    _label('waterfall_fall_20', (-2.0, 3, zC - 2.4), 1.3, yaw)
    _place('log_bridge', (-16.0, 2.0, zC))
    _label('log_bridge', (-16.0, 6, zC - 2.4), 1.3, yaw)
    c = os.path.join(tmp_dir, '_jk_c.png')
    P.render_panel(cam, (-1, 0, zC + 9.6), 48, (2400, 1400), c, elev_deg=16, yaw_deg=yaw)
    panels.append(c)
    # D: Riesenbaum + LODs
    zD = -600.0
    tD = _row(['kapok_giant', 'kapok_giant_mid', 'kapok_giant_far'], zD, 6.0, yaw, 3.2)
    d = os.path.join(tmp_dir, '_jk_d.png')
    P.render_panel(cam, (0, 0, zD + 24), tD + 10, (2400, 1250), d, elev_deg=8, yaw_deg=yaw)
    panels.append(d)
    # E: Deko
    zE = -800.0
    tE = _row(['liana_curtain_4', 'liana_curtain_8', 'liana_curtain_14', 'strangler_fig', 'bamboo_group',
               'banana_plant', 'mangrove_roots'], zE, 1.6, yaw, 0.75)
    e = os.path.join(tmp_dir, '_jk_e.png')
    P.render_panel(cam, (0, 0, zE + 6.4), tE + 4, (2400, 1100), e, elev_deg=10, yaw_deg=yaw)
    panels.append(e)
    zE2 = -900.0
    tE2 = _row(['termite_mound', 'heliconia', 'monstera_clump', 'deadwood_mushrooms', 'moss_cushion'], zE2, 1.0,
               yaw, 0.32)
    e2 = os.path.join(tmp_dir, '_jk_e2.png')
    P.render_panel(cam, (0, 0, zE2 + 1.0), tE2 + 4, (2400, 680), e2, elev_deg=18, yaw_deg=yaw)
    panels.append(e2)
    # F: Tiere
    zF = -1000.0
    tF = _row(['ara_branch', 'toucan_branch', 'sloth_hanging'], zF, 0.6, yaw, 0.11)
    f = os.path.join(tmp_dir, '_jk_f.png')
    P.render_panel(cam, (0, 0, zF + 0.45), tF + 1.0, (2400, 700), f, elev_deg=10, yaw_deg=yaw)
    panels.append(f)
    P.stitch_vertical(panels, out_png)


def _stitch_h(paths, out_path):
    """Bilder nebeneinander (gleiche Hoehe), links nach rechts."""
    import numpy as np
    import kahl_preview as P
    arrs = []
    for p in paths:
        im = bpy.data.images.load(p, check_existing=False)
        arrs.append(np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], 4))
        bpy.data.images.remove(im)
    H = max(a.shape[0] for a in arrs)
    W = sum(a.shape[1] for a in arrs)
    canvas = np.ones((H, W, 4), dtype=np.float32)
    canvas[..., :3] = P.BG
    x = 0
    for a in arrs:
        h, w = a.shape[:2]
        canvas[H - h:H, x:x + w] = a
        x += w
    out = bpy.data.images.new('preview_h', W, H, alpha=False)
    out.pixels[:] = canvas.ravel()
    out.filepath_raw = out_path
    out.file_format = 'PNG'
    out.save()
    bpy.data.images.remove(out)


def render_sloth_preview(out_png, tmp_dir, ref_png=None, cmp_png=None):
    """Faultier-Vorschau im Stil der Referenz: Kopf von vorn, Haengepose von vorn-unten (Blick wie der
    Spieler) und schraeg von der Seite. Mit ref_png zusaetzlich ein Vergleichsbild (links Referenz,
    rechts Render der Haengepose)."""
    import kahl_preview as P
    importlib.reload(P)
    cam = P.setup_scene(1000, 1000)
    sl = MODELS['sloth_hanging']['objs'][0]
    sl.location = (0, 0, 0)
    hz = MODELS['sloth_hanging']['entry']['size_xyz'][1]
    zb = MODELS['sloth_hanging']['entry']['empties']['branch'][1]
    views = (  # (Mitte, Breite, Elevation, Gierwinkel); Kopf: Blick genau aufs Gesicht
        ((0.35, 0.15, zb - 0.62), 0.6, -34, 166),
        ((0.0, 0, hz * 0.5), 1.25, -22, 168),
        ((0.0, 0, hz * 0.5), 1.45, -8, 125),
    )
    panels = []
    for i, (c, w, el, yaw) in enumerate(views):
        pth = os.path.join(tmp_dir, f'_sloth_{i}.png')
        P.render_panel(cam, c, w, (1000, 1000), pth, elev_deg=el, yaw_deg=yaw)
        panels.append(pth)
    _stitch_h(panels, out_png)
    if ref_png:
        ref = bpy.data.images.load(ref_png, check_existing=False)
        ref.scale(1000, 1000)
        rp = os.path.join(tmp_dir, '_sloth_ref.png')
        ref.filepath_raw = rp
        ref.file_format = 'PNG'
        ref.save()
        bpy.data.images.remove(ref)
        _stitch_h([rp, panels[1]], cmp_png)
    for p in panels + ([rp] if ref_png else []):
        os.remove(p)


if __name__ == '__main__' and '--' in sys.argv:
    _args = sys.argv[sys.argv.index('--') + 1:]
    OUT = os.path.abspath(_args[0])
    _only = next((a.split('=', 1)[1].split(',') for a in _args if a.startswith('only=')), None)
    _man = build_all(OUT, export='noexport' not in _args, only=_only)
    bad = 0
    for _k, _v in _man['models'].items():
        print('REPORT', _k, _v['tris'], '/', _v['budget'], 'OK' if _v['ok'] else 'OVER', _v['size_xyz'])
        bad += 0 if _v['ok'] else 1
    print('MODELS', len(_man['models']), 'OVER_BUDGET', bad)
    if _only and 'nopreview' not in _args and 'sloth_hanging' in _only:
        _prev = os.path.abspath(_args[1]) if len(_args) > 1 and '=' not in _args[1] else OUT
        os.makedirs(_prev, exist_ok=True)
        _ref = os.path.join(_prev, 'ref', 'faultier', 'haengend.webp')
        render_sloth_preview(os.path.join(_prev, 'preview_jungle_sloth.png'), _prev,
                             _ref if os.path.exists(_ref) else None,
                             os.path.join(_prev, 'preview_jungle_sloth_vergleich.png'))
    elif 'nopreview' not in _args:
        _prev = os.path.abspath(_args[1]) if len(_args) > 1 and _args[1] not in ('noexport', 'nopreview') else OUT
        os.makedirs(_prev, exist_ok=True)
        render_preview(os.path.join(_prev, 'preview_jungle.png'), _prev)
    print('DONE')
