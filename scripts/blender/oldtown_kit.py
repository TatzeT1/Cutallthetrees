"""Cut All the Trees – Altstadt-Kit (CC0, eigene Arbeit), prozedural mit dem gemeinsamen Kit.

Aufruf (aus dem Repo-Wurzelverzeichnis, NUR headless):
    blender -b --factory-startup -P scripts/blender/oldtown_kit.py -- assets/models/oldtown docs/art
Optionen nach den Pfaden: noexport, nopreview.

Gegenstueck zur geraden Konzern-Werkssiedlung (assets/models/town/): eine alte, gewachsene,
leicht mittelalterliche Stadt mit krummen Gassen (User-Wunsch 2026-11-30, HOLZWIRTSCHAFT.md 15.6).

Erzeugt in assets/models/oldtown/ (GLB, gemeinsame Palettentextur `build_palette`) + manifest.json:
  Haeuser   oldtown_house_01..10 (Fachwerk/Stein, 4-9 m breit, 2-4 Geschosse), je mit
            `_open` (offene Tuer, hohles Erdgeschoss, Oeffnung 1,2 x 2,3 m) und `_far` (<= 300 Dreiecke)
  Satire    oldtown_house_san_01/02: "sanierte" Fachwerkhaeuser mit vorgehaengter Konzern-Glasfassade
  Wahrzeichen oldtown_fountain, oldtown_townhall (begehbar bis zur Turmstube), oldtown_gate
            (+ Mauerstuecke), oldtown_wall_8m, oldtown_chapel (ohne religioese Symbole),
            oldtown_tavern (Ausleger-Schild als Krug-Silhouette, ohne Schrift), oldtown_stall_*
  Gassen    lane_* / plaza_* / gutter_* (2-m-Raster, Kanten kachelbar, <= 200 Dreiecke)
  Kleinkram prop_barrel, prop_cart, prop_clothesline_*, prop_lantern_*, prop_cat_*, prop_flower_tub,
            prop_planter_stone, prop_woodpile*, prop_crate, prop_bench_wood
Vorschau: docs/art/preview_oldtown.png (Gassen-Ensemble aus Augenhoehe und von oben),
          docs/art/preview_oldtown_kit.png (alle Modelle einzeln).

Konventionen: Meter, Blender Z-up, Front/Eingang entlang +Y (in Godot -Z), Ursprung = Mitte der
Erdgeschoss-Grundflaeche auf z = 0 (Gassen: Mitte der Anschlusskante, siehe unten).

Kollision (passend zu src/core/wall_boxes.gd): Empties `col_<name>` (Anzeige CUBE), nur um Z
gedreht; Location = Quadermitte, Scale = halbe Ausdehnung. In Godot also
`WallBoxes.add(list, n.position.x, n.position.z, n.scale.x, n.scale.z, n.rotation.y)`.
Das manifest.json listet dieselben Boxen zusaetzlich unter "col" (Godot-Koordinaten, fertig fuer
WallBoxes) und begehbare Flaechen unter "walk" (gleiches Schema wie das Interior-Kit: Godot-Koordinaten,
center [x, Hoehe, z], half [hx, hz], yaw, z0, z1, rise_dir [x, z] bei Rampen/Treppen; Kurven als Segmente).

Gassen: Breite 4 m (x in [-2, 2]), Anschlusskante bei y = 0 auf z = 0, Stueck laeuft nach +Y.
Empty `socket_out` = Lage und Drehung (rotation_z) der Folgekante. Kurven: Mittellinienradius 6 m,
15/30/45 Grad, links (_l) und rechts (_r); Kombinationen mit 90 Grad Summe landen wieder auf dem
2-m-Raster (6 m / 6 m Versatz). Mittige Rinne (Rinnstein, 6 cm tief); alle Raender liegen exakt auf
z = 0 bzw. der Steigungshoehe, Unterkante als Schuerze bis 0,3 m darunter.
"""

import json
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

_HERE = os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.'))))
sys.path.insert(0, _HERE)
import importlib  # noqa: E402

import kahl_lowpoly as K  # noqa: E402
import kahl_kit as KK  # noqa: E402

importlib.reload(K)
importlib.reload(KK)
KK.use_big_palette()

C, flat = KK.C, KK.flat
Z = Vector((0, 0, 1))
HOUSE_BUDGET = 2500
FAR_BUDGET = 300
LANE_BUDGET = 200
LANDMARK_BUDGET = 5000
PROP_BUDGET = 900


# ================================================================== Grund-Helfer

def cell(col, s=3):
    return C(col, s)


def emit_face(mb, idx, col, s, inside, by_normal=True):
    mb.face(idx, (0, 0), False, inside=inside)
    f = mb.f[-1][0]
    mb.f[-1] = (f, flat(col, s)(mb.normal(f)) if by_normal else C(col, s), False)


def abox(mb, b, col, s=3, skip=(), M=None):
    """Achsparalleler Quader (x0, x1, y0, y1, z0, z1), optional mit Matrix M transformiert.
    skip: Seiten weglassen ('-x', '+x', '-y', '+y', '-z', '+z')."""
    x0, x1, y0, y1, z0, z1 = b
    v = {}
    for ix, x in enumerate((x0, x1)):
        for iy, y in enumerate((y0, y1)):
            for iz, z in enumerate((z0, z1)):
                p = Vector((x, y, z))
                v[ix, iy, iz] = mb.vert(M @ p if M is not None else p)
    c = Vector(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
    if M is not None:
        c = M @ c
    faces = {'-x': [(0, 0, 0), (0, 1, 0), (0, 1, 1), (0, 0, 1)], '+x': [(1, 0, 0), (1, 0, 1), (1, 1, 1), (1, 1, 0)],
             '-y': [(0, 0, 0), (0, 0, 1), (1, 0, 1), (1, 0, 0)], '+y': [(0, 1, 0), (1, 1, 0), (1, 1, 1), (0, 1, 1)],
             '-z': [(0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0)], '+z': [(0, 0, 1), (0, 1, 1), (1, 1, 1), (1, 0, 1)]}
    for k, q in faces.items():
        if k in skip:
            continue
        emit_face(mb, [v[t] for t in q], col, s, c)


def cbox(mb, c, size, col, s=3, rot=0.0, skip=()):
    """Quader um Mitte c, Groesse size, um Z gedreht."""
    M = Matrix.Translation(Vector(c)) @ Matrix.Rotation(rot, 4, 'Z')
    sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
    abox(mb, (-sx, sx, -sy, sy, -sz, sz), col, s, skip, M)


def beam(mb, a, b, w, d, col, s=3, x_hint=(1, 0, 0)):
    """Rechteckiger Balken von a nach b (Querschnitt w x d)."""
    a, b = Vector(a), Vector(b)
    M = K.frame_matrix((a + b) / 2, b - a, x_hint)
    L = (b - a).length
    abox(mb, (-w / 2, w / 2, -L / 2, L / 2, -d / 2, d / 2), col, s, (), M)


def prism(mb, poly, ext, col, s=3, skip_cap=False):
    """Ebenes konvexes Polygon (3D-Punkte), um Vektor ext extrudiert."""
    poly = [Vector(p) for p in poly]
    ext = Vector(ext)
    a = [mb.vert(p) for p in poly]
    b = [mb.vert(p + ext) for p in poly]
    c = sum(poly, Vector()) / len(poly) + ext / 2
    if not skip_cap:
        emit_face(mb, a, col, s, c)
    emit_face(mb, b, col, s, c)
    n = len(a)
    for i in range(n):
        j = (i + 1) % n
        emit_face(mb, [a[i], a[j], b[j], b[i]], col, s, c)


def quad(mb, pts, col, s=3, inside=None, by_normal=False):
    idx = [mb.vert(p) for p in pts]
    if inside is None:
        n = K.newell([Vector(p) for p in pts])
        inside = sum((Vector(p) for p in pts), Vector()) / len(pts) - n.normalized() * 0.1
    emit_face(mb, idx, col, s, inside, by_normal)


def pyramid(mb, c, r, h, col, s=3, sides=4, rot=0.0, base=False):
    c = Vector(c)
    ring = [mb.vert(c + Vector((math.cos(rot + 2 * math.pi * i / sides) * r,
                                math.sin(rot + 2 * math.pi * i / sides) * r, 0))) for i in range(sides)]
    tip = mb.vert(c + Vector((0, 0, h)))
    ins = c + Vector((0, 0, h * 0.25))
    for i in range(sides):
        emit_face(mb, [ring[i], ring[(i + 1) % sides], tip], col, s, ins)
    if base:
        emit_face(mb, ring, col, s, ins)


def tube(mb, pts, radii, sides, col, s=3, cap=True, cap_start=False, cap_col=None, smooth=False):
    cc = C(col, s)
    capc = C(cap_col or col, s + 1 if KK.PAL.has_family(cap_col or col) else s)
    return K.add_tube(mb, pts, radii, sides, lambda k, i: cc, smooth=smooth,
                      cap_cell=capc if cap else None, cap_start_cell=capc if cap_start else None)


def blob(mb, c, r, col, s=3, sub=0, rot=0.0):
    rr = r if isinstance(r, (tuple, list)) else (r, r, r)
    K.add_shape(mb, K.ico(sub), c, rr, None, flat(col, s), smooth=False, rot=rot)


def octa(mb, c, r, col, s=3, rot=0.0):
    rr = r if isinstance(r, (tuple, list)) else (r, r, r)
    K.add_shape(mb, K.OCTA, c, rr, None, flat(col, s), smooth=False, rot=rot)


class Fac:
    """Fassadenrahmen: Ursprung o (links unten auf der Wandflaeche), u entlang der Wand, n nach aussen.
    Lokale Koordinaten (s, z, d): s entlang u, z Hoehe, d Abstand vor der Wand."""

    def __init__(self, o, u, n):
        self.o, self.u, self.n = Vector(o), Vector(u).normalized(), Vector(n).normalized()
        self.M = Matrix((self.u, self.n, Z)).transposed().to_4x4()
        self.M.translation = self.o

    def p(self, s, z, d=0.0):
        return self.o + self.u * s + Z * z + self.n * d

    def slab(self, mb, s0, s1, z0, z1, d0, d1, col, sh=3, back=False):
        abox(mb, (s0, s1, d0, d1, z0, z1), col, sh, () if back else ('-y',), self.M)

    def diag(self, mb, a, b, w, d0, d1, col, sh=3):
        A, B = self.p(a[0], a[1], (d0 + d1) / 2), self.p(b[0], b[1], (d0 + d1) / 2)
        M = K.frame_matrix((A + B) / 2, B - A, self.n)
        L = (B - A).length
        abox(mb, (-(d1 - d0) / 2, (d1 - d0) / 2, -L / 2, L / 2, -w / 2, w / 2), col, sh, ('-x',), M)

    def flat_quad(self, mb, s0, s1, z0, z1, d, col, sh=3):
        quad(mb, [self.p(s0, z0, d), self.p(s1, z0, d), self.p(s1, z1, d), self.p(s0, z1, d)], col, sh,
             inside=self.p((s0 + s1) / 2, (z0 + z1) / 2, d - 0.1))


class Rec:
    """Ergebnis eines Generators: Mesh-Builder + Kollision + Empties + begehbare Flaechen."""

    def __init__(self, name, group, budget):
        self.name, self.group, self.budget = name, group, budget
        self.mb = K.MB()
        self.col = []      # (name, cx, cy, cz, hx, hy, hz, yaw) Blender-Koordinaten
        self.emp = {}      # name -> ((x, y, z), yaw)
        self.walk = []     # dicts
        self.info = {}

    def add_col(self, name, b, yaw=0.0):
        x0, x1, y0, y1, z0, z1 = b
        self.col.append(('col_' + name, (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2,
                         abs(x1 - x0) / 2, abs(y1 - y0) / 2, abs(z1 - z0) / 2, yaw))

    def add_col_c(self, name, c, half, yaw=0.0):
        self.col.append(('col_' + name, c[0], c[1], c[2], half[0], half[1], half[2], yaw))

    def add_walk(self, name, rect, z0, z1=None, rise=(0.0, 1.0), yaw=0.0, center=None):
        """Begehbare Flaeche (Schema wie interior-kit): rect = (x0, x1, y0, y1) in Blender-Koordinaten
        (bei center != None: rect = (hx, hy) um center). Manifest in Godot-Koordinaten:
        center [x, Hoehe, z], half [hx, hz], yaw, z0, z1, bei Rampen/Treppen rise_dir [x, z]."""
        if center is None:
            x0, x1, y0, y1 = rect
            cx, cy, hx, hy = (x0 + x1) / 2, (y0 + y1) / 2, abs(x1 - x0) / 2, abs(y1 - y0) / 2
        else:
            (cx, cy), (hx, hy) = center, rect
        zz1 = z0 if z1 is None else z1
        d = {'name': name, 'center': [round(cx, 3), round((z0 + zz1) / 2, 3), round(-cy, 3)],
             'half': [round(hx, 3), round(hy, 3)], 'yaw': round(yaw, 4), 'z0': round(z0, 3), 'z1': round(zz1, 3)}
        if z1 is not None and abs(z1 - z0) > 1e-6:
            d['rise_dir'] = [round(rise[0], 4), round(-rise[1], 4)]
        self.walk.append(d)


# ================================================================== Kleinteile (auch in Haeusern)

def cat(mb, c, yaw=0.0, col='ochre', s=3, lying=False):
    """Katze, sitzend (~90 Dreiecke) oder liegend. c = Mitte unten, schaut nach lokal +Y."""
    c = Vector(c)
    R = Matrix.Rotation(yaw, 3, 'Z')

    def P(x, y, z):
        return c + R @ Vector((x, y, z))
    if not lying:
        tube(mb, [P(0, -0.02, 0.0), P(0, -0.01, 0.1), P(0, 0.0, 0.2), P(0, 0.01, 0.26)],
             [0.075, 0.085, 0.06, 0.04], 6, col, s, cap=False, cap_start=True)
        hc = P(0, 0.02, 0.3)
        blob(mb, hc, (0.06, 0.055, 0.05), col, s, rot=yaw)
        for sx in (-1, 1):
            pyramid(mb, P(sx * 0.03, 0.02, 0.33), 0.022, 0.05, col, s - 1, sides=3, rot=yaw)
        tube(mb, [P(0, -0.09, 0.02), P(0.07, -0.08, 0.01), P(0.11, 0.0, 0.01), P(0.09, 0.07, 0.02)],
             [0.018, 0.018, 0.016, 0.012], 4, col, s - 1, cap=True)
        blob(mb, P(0, 0.07, 0.29), (0.012, 0.008, 0.008), 'pink', 3)
    else:
        tube(mb, [P(0, -0.16, 0.06), P(0, -0.05, 0.075), P(0, 0.08, 0.065)], [0.06, 0.075, 0.055], 6, col, s,
             cap=True, cap_start=True)
        blob(mb, P(0.01, 0.15, 0.08), (0.055, 0.055, 0.045), col, s, rot=yaw)
        for sx in (-1, 1):
            pyramid(mb, P(sx * 0.03 + 0.01, 0.15, 0.11), 0.02, 0.045, col, s - 1, sides=3, rot=yaw)
        tube(mb, [P(0, -0.18, 0.03), P(0.1, -0.22, 0.02), P(0.18, -0.12, 0.02)], [0.016, 0.016, 0.012], 4, col,
             s - 1, cap=True)


def flowers(mb, F, s0, s1, z, d, rng, n):
    cols = [('red', 3), ('pink', 3), ('signal', 4), ('purple', 3), ('white', 5), ('coral', 4)]
    for i in range(n):
        s = s0 + (s1 - s0) * (i + 0.5) / n + rng.uniform(-0.04, 0.04)
        p = F.p(s, z, d)
        octa(mb, p + Z * 0.06, (0.07, 0.07, 0.08), 'leaf', 3, rot=rng.uniform(0, 1))
        cn, cs = rng.choice(cols)
        octa(mb, p + Z * 0.14, (0.05, 0.05, 0.045), cn, cs, rot=rng.uniform(0, 1))


def window(mb, F, s, z, w, h, rng, frame='white', shutter=None, box=False, mull=True, cat_col=None,
           arch=False):
    """Fenster auf Fassade F: Rahmen, Glas, Sprosse, Bank, optional Laeden, Blumenkasten, Katze."""
    F.slab(mb, s - w / 2 - 0.07, s + w / 2 + 0.07, z - 0.07, z + h + 0.07, 0, 0.045, frame, 5)
    F.flat_quad(mb, s - w / 2, s + w / 2, z, z + h, 0.05, 'glass_dark', 3)
    if mull:
        F.slab(mb, s - 0.025, s + 0.025, z, z + h, 0.05, 0.07, frame, 5)
        F.slab(mb, s - w / 2, s + w / 2, z + h * 0.62, z + h * 0.62 + 0.05, 0.05, 0.07, frame, 5)
    if arch:
        F.slab(mb, s - w / 2 - 0.1, s + w / 2 + 0.1, z + h + 0.07, z + h + 0.2, 0, 0.07, 'concrete', 4)
    F.slab(mb, s - w / 2 - 0.12, s + w / 2 + 0.12, z - 0.13, z - 0.06, 0, 0.13, 'concrete', 4)
    if shutter:
        for sg in (-1, 1):
            a = s + sg * (w / 2 + 0.07)
            b = a + sg * (w / 2 + 0.02)
            F.slab(mb, min(a, b), max(a, b), z - 0.02, z + h + 0.02, 0.0, 0.05, shutter[0], shutter[1])
    if box:
        F.slab(mb, s - w / 2 - 0.05, s + w / 2 + 0.05, z - 0.32, z - 0.13, 0.04, 0.3, 'rust', 3)
        flowers(mb, F, s - w / 2, s + w / 2, z - 0.13, 0.17, rng, 3 if w < 1.0 else 4)
    elif cat_col:
        cat(mb, F.p(s + rng.uniform(-0.15, 0.15), z - 0.06, 0.07),
            yaw=math.atan2(-F.n.x, F.n.y), col=cat_col[0], s=cat_col[1])


def lantern(mb, p, n, rng=None):
    """Wandlaterne: Arm aus der Wand (Richtung n), Gehaeuse mit leuchtendem Glas. p = Wandpunkt."""
    p, n = Vector(p), Vector(n).normalized()
    beam(mb, p, p + n * 0.42, 0.04, 0.04, 'black', 3, x_hint=Z.cross(n) if n.z == 0 else (1, 0, 0))
    beam(mb, p - Z * 0.25, p + n * 0.3, 0.03, 0.03, 'black', 3, x_hint=Z.cross(n))
    c = p + n * 0.42 - Z * 0.22
    cbox(mb, c, (0.2, 0.2, 0.26), 'light', 3, rot=math.atan2(n.y, n.x), skip=())
    mb.f[-6:] = [(f[0], C('light', emit=True), f[2]) for f in mb.f[-6:]]
    pyramid(mb, c + Z * 0.13, 0.17, 0.14, 'black', 3, rot=math.atan2(n.y, n.x) + math.pi / 4, base=True)
    cbox(mb, c - Z * 0.15, (0.22, 0.22, 0.04), 'black', 3, rot=math.atan2(n.y, n.x))


# ================================================================== Haeuser

HOUSES = [
    # id, Breite, Tiefe, Geschosse, Dachrichtung, Putz, Dach, Erdgeschoss, Laeden, Gauben, Schornsteine, Seed
    dict(id='01', w=4.0, d=7.0, floors=4, ridge='y', plaster=('cream', 4), roof=('roof', 3), ground='plaster',
         shutter=('green', 3), dormers=1, chimneys=1, seed=11, pitch=55, cats=1),
    dict(id='02', w=5.0, d=7.5, floors=3, ridge='x', plaster=('ochre', 5), roof=('roof', 2), ground='stone',
         shutter=('navy', 4), dormers=1, chimneys=1, seed=22, pitch=50, cats=1),
    dict(id='03', w=6.0, d=8.0, floors=2, ridge='x', plaster=('white', 3), roof=('brick', 3), ground='plaster',
         shutter=('coral', 2), dormers=2, chimneys=1, seed=33, pitch=48),
    dict(id='04', w=7.0, d=8.5, floors=3, ridge='y', plaster=('coral', 6), roof=('roof', 3), ground='stone',
         shutter=('wood', 3), dormers=2, chimneys=2, seed=44, pitch=52),
    dict(id='05', w=8.0, d=8.0, floors=2, ridge='x', plaster=('turq', 6), roof=('rust', 3), ground='stone',
         shutter=('turq', 2), dormers=2, chimneys=1, seed=55, pitch=46),
    dict(id='06', w=9.0, d=9.0, floors=3, ridge='y', plaster=('concrete', 5), roof=('brick_dark', 3),
         ground='stone', stone_house=True, shutter=('green', 2), dormers=2, chimneys=2, seed=66, pitch=54),
    dict(id='07', w=4.5, d=7.0, floors=3, ridge='y', plaster=('white', 4), roof=('roof', 2), ground='plaster',
         shutter=('navy', 3), dormers=1, chimneys=1, seed=77, pitch=56, cats=1),
    dict(id='08', w=5.5, d=7.5, floors=4, ridge='y', plaster=('ochre', 6), roof=('brick', 3), ground='stone',
         shutter=('green', 3), dormers=1, chimneys=1, seed=88, pitch=54),
    dict(id='09', w=6.5, d=8.0, floors=2, ridge='x', plaster=('cream', 3), roof=('roof', 3), ground='stone',
         stone_house=True, shutter=('wood', 2), dormers=1, chimneys=1, seed=99, pitch=50),
    dict(id='10', w=7.5, d=8.5, floors=4, ridge='x', plaster=('green', 6), roof=('rust', 2), ground='plaster',
         shutter=('wood', 3), dormers=2, chimneys=2, seed=110, pitch=50),
]
SANITIZED = [
    dict(id='san_01', w=7.0, d=8.5, floors=3, ridge='y', plaster=('cream', 5), roof=('roof', 3), ground='stone',
         shutter=('green', 3), dormers=1, chimneys=1, seed=123, pitch=52, sanitized=True),
    dict(id='san_02', w=5.5, d=7.5, floors=4, ridge='y', plaster=('ochre', 5), roof=('brick', 3),
         ground='plaster', shutter=('navy', 3), dormers=1, chimneys=1, seed=321, pitch=55, sanitized=True),
]
TAVERN = dict(id='tavern', w=9.0, d=9.0, floors=3, ridge='x', plaster=('cream', 4), roof=('roof', 2),
              ground='stone', shutter=('coral', 2), dormers=2, chimneys=2, seed=777, pitch=48, tavern=True)

HG, HU = 3.0, 2.6     # Hoehe Erdgeschoss / Obergeschoss
WALL_T = 0.3
DOOR_W, DOOR_H = 1.2, 2.3


def house_frame(spec):
    W, D, F = spec['w'], spec['d'], spec['floors']
    stone = spec.get('stone_house', False)
    j = 0.0 if stone else spec.get('jetty', 0.3)
    return W, D, F, j


def roof(mb, rng, spec, L0, L1, S, ze, axis, roff, pitch_deg, detail, gable_cols, extra_ov=0.0):
    """Satteldach. Firstrichtung axis ('x' oder 'y'); entlang First von L0..L1, quer -S/2..S/2.
    Liefert dict mit Firsthoehe und Abbildung W(u, v, z)."""
    W_, D_ = spec['w'], spec['d']
    cx = 0.0
    rcol, rs = spec['roof']
    if axis == 'x':
        def Wp(u, v, z):
            return Vector((u, v + spec['_cy'], z))
        udir, vdir = Vector((1, 0, 0)), Vector((0, 1, 0))
    else:
        def Wp(u, v, z):
            return Vector((cx - v, u, z))
        udir, vdir = Vector((0, 1, 0)), Vector((-1, 0, 0))
    zr = ze + (S / 2) * math.tan(math.radians(pitch_deg))
    ov, ovL = 0.4, 0.3 + extra_ov
    ncour = 4 if detail >= 1 else 2
    th = 0.12
    for side in (-1, 1):
        ve = side * S / 2
        d = Vector((roff - ve, zr - ze))
        dl = d.length
        dn = d / dl
        nrm = Vector((-dn.y, dn.x)) if (-dn.y * 0 + dn.x) >= 0 else Vector((dn.y, -dn.x))
        if nrm.y < 0:
            nrm = -nrm
        start = Vector((ve, ze)) - dn * (ov / max(0.2, abs(dn.x)))
        total = (Vector((roff, zr)) - start).length
        for i in range(ncour):
            a = start + dn * (total * i / ncour)
            b = start + dn * min(total, total * (i + 1) / ncour + 0.12)
            off = nrm * (th / 2 + 0.03 * (ncour - 1 - i) * 0.5)
            A = Wp((L0 + L1) / 2, a.x + off.x, a.y + off.y)
            B = Wp((L0 + L1) / 2, b.x + off.x, b.y + off.y)
            M = K.frame_matrix((A + B) / 2, B - A, udir)
            ln = (B - A).length
            sh = rs + (0 if i % 2 == 0 else -1) + (1 if side > 0 else 0)
            abox(mb, (-(L1 - L0) / 2 - ovL, (L1 - L0) / 2 + ovL, -ln / 2, ln / 2, -th / 2, th / 2), rcol,
                 max(0, min(7, sh)), (), M)
    # First
    A, B = Wp(L0 - ovL - 0.05, roff, zr + 0.1), Wp(L1 + ovL + 0.05, roff, zr + 0.1)
    beam(mb, A, B, 0.26, 0.2, rcol, max(0, rs - 1), x_hint=vdir)
    # Giebeldreiecke (innerhalb des Dachueberstands)
    gcol, gs = gable_cols
    for uu, sgn in ((L0, 1), (L1, -1)):
        pts = [Wp(uu, -S / 2, ze), Wp(uu, S / 2, ze), Wp(uu, roff, zr - 0.05)]
        prism(mb, pts, udir * sgn * 0.25, gcol, gs)
    return dict(zr=zr, Wp=Wp, udir=udir, vdir=vdir, roff=roff)


def gable_timber(mb, R, uu, sgn, S, ze, roff, out=True, detail=2, rng=None, win=True):
    """Fachwerk + Bodenfenster auf der Giebelflaeche bei u = uu (aussen = -sgn * udir)."""
    Wp, udir, vdir, zr = R['Wp'], R['udir'], R['vdir'], R['zr']
    n = -udir * sgn
    o = Wp(uu, -S / 2, 0)
    u = vdir if sgn < 0 else vdir
    F = Fac(o, vdir, n)
    tm = ('wood_dark', 2)
    # Koordinaten auf F: s = v + S/2
    rs = roff + S / 2
    h = zr - ze
    F.slab(mb, 0, S, ze, ze + 0.16, 0, 0.07, *tm)
    F.slab(mb, rs - 0.08, rs + 0.08, ze + 0.16, zr - 0.35, 0, 0.06, *tm)
    zc = ze + h * 0.45
    wl = rs * (1 - 0.45)
    wr = rs + (S - rs) * 0.45
    F.slab(mb, wl, wr, zc, zc + 0.14, 0, 0.06, *tm)
    if detail >= 1:
        F.diag(mb, (0.25, ze + 0.16), (rs - 0.1, zc), 0.13, 0, 0.06, *tm)
        F.diag(mb, (S - 0.25, ze + 0.16), (rs + 0.1, zc), 0.13, 0, 0.06, *tm)
    if win:
        window(mb, F, rs - 0.55, zc + 0.35, 0.5, 0.65, rng, mull=False)
        window(mb, F, rs + 0.55, zc + 0.35, 0.5, 0.65, rng, mull=False)


def stepped_gable(mb, R, uu, sgn, S, ze, roff, col, s):
    """Treppengiebel (Steinhaus): Stufen ragen ueber die Dachlinie."""
    Wp, udir, zr = R['Wp'], R['udir'], R['zr']
    n_st = 5
    th = 0.45
    for side in (-1, 1):
        for i in range(n_st):
            v0 = side * S / 2 * (1 - i / n_st) + (-side) * 0.0
            v1 = side * S / 2 * (1 - (i + 1) / n_st)
            zt = ze + (zr - ze) * (i + 1) / n_st + 0.35
            zb = ze + (zr - ze) * i / n_st - 0.1
            a, b = (v0, v1) if v0 < v1 else (v1, v0)
            P = [Wp(uu, a, zb), Wp(uu, b, zb), Wp(uu, b, zt), Wp(uu, a, zt)]
            prism(mb, P, udir * sgn * th, col, s)
            P2 = [Wp(uu - udir.length * 0 , a - 0.05, zt), Wp(uu, b + 0.05, zt)]
            beam(mb, Wp(uu + sgn * th / 2, a - 0.06, zt + 0.05), Wp(uu + sgn * th / 2, b + 0.06, zt + 0.05),
                 th + 0.1, 0.1, col, s + 1, x_hint=udir)
    cbox(mb, Wp(uu + sgn * th / 2, roff, zr + 0.55), (0.6, 0.6, 0.6), col, s + 1)
    blob(mb, Wp(uu + sgn * th / 2, roff, zr + 1.0), 0.18, col, s + 1)


def dormer(mb, R, rng, u, S, ze, pitch_deg, spec, detail):
    Wp, udir, vdir = R['Wp'], R['udir'], R['vdir']
    roff = R['roff']
    tn = (R['zr'] - ze) / (S / 2 - roff)
    vd = roff + (S / 2 - roff) * 0.52
    zs = ze + (S / 2 - vd) * tn
    hh = 1.25
    vb = max(roff + 0.1, vd - hh / tn - 0.1)
    pc, ps = spec['plaster']
    corners = lambda a, b, z0, z1: None  # noqa: E731
    # Kasten (u-Breite 1.3)
    w2 = 0.65
    pts_l = [Wp(u - w2, vd, zs - 0.4), Wp(u - w2, vb, zs - 0.4 + (vd - vb) * tn), Wp(u - w2, vb, zs + hh),
             Wp(u - w2, vd, zs + hh)]
    prism(mb, pts_l, udir * 2 * w2, pc, ps)
    F = Fac(Wp(u - w2, vd, 0), udir, vdir)
    window(mb, F, w2, zs + 0.2, 0.75, 0.8, rng, shutter=None, mull=detail >= 2)
    # Dach
    rc, rs = spec['roof']
    ztop = zs + hh + 0.45
    for sg in (-1, 1):
        A = Wp(u + sg * (w2 + 0.18), vd + 0.25, zs + hh - 0.05)
        B = Wp(u, vd + 0.25, ztop)
        A2 = Wp(u + sg * (w2 + 0.18), vb - 0.2, zs + hh - 0.05)
        quadpts = [A, B, B + (A2 - A), A2]
        prism(mb, quadpts, Z * 0.08, rc, rs + (1 if sg > 0 else 0))
    tri = [Wp(u - w2, vd + 0.02, zs + hh), Wp(u + w2, vd + 0.02, zs + hh), Wp(u, vd + 0.02, ztop - 0.08)]
    prism(mb, tri, -vdir * 0.1, pc, ps)


def chimney(mb, R, u, v, rng):
    Wp = R['Wp']
    zr = R['zr']
    c = Wp(u, v, 0)
    h = rng.uniform(0.7, 1.2)
    cbox(mb, (c.x, c.y, zr - 1.0 + (h + 1.0) / 2), (0.55, 0.55, h + 1.0), 'brick', 3, skip=('-z',))
    cbox(mb, (c.x, c.y, zr + h + 0.05), (0.72, 0.72, 0.12), 'concrete', 3)
    cbox(mb, (c.x, c.y, zr + h + 0.15), (0.3, 0.3, 0.1), 'soot', 3, skip=('-z',))
    return Vector((c.x, c.y, zr + h + 0.25))


def deform(mb, start, prm):
    """Bewusste Unregelmaessigkeit: Neigung, Biegung, Verdrehung, durchhaengender First."""
    ax, ay, bend, tw, sag, ze, zr, axis, L0, L1, cy = prm
    Lm, Lh = (L0 + L1) / 2, max(0.5, (L1 - L0) / 2 + 0.3)
    for i in range(start, len(mb.v)):
        v = mb.v[i]
        z = v.z
        if z > 0.0:
            v.x += ax * z + bend * z * z / 10.0 + tw * (v.y - cy) * z
            v.y += ay * z
        if z > ze - 0.4:
            f = max(0.0, min(1.0, (z - (ze - 0.4)) / max(0.5, zr - ze + 0.4)))
            uu = (v.x if axis == 'x' else v.y) - Lm
            v.z -= sag * f * max(0.0, 1.0 - (uu / Lh) ** 2)


def build_house(spec, open_door, detail=2, far=False):
    rng = random.Random(spec['seed'])
    sanitized = spec.get('sanitized', False)
    tavern = spec.get('tavern', False)
    stone = spec.get('stone_house', False)
    W, D, F, j = house_frame(spec)
    name = 'oldtown_' + ('house_' if not tavern else '') + spec['id'] + ('_far' if far else
                                                                          ('_open' if open_door else ''))
    rec = Rec(name, 'tavern' if tavern else ('house_san' if sanitized else 'house'),
              FAR_BUDGET if far else HOUSE_BUDGET)
    mb = rec.mb
    y0, y1 = -D / 2, D / 2
    pc, ps = spec['plaster']
    gcol = ('concrete', 4) if spec['ground'] == 'stone' else (pc, ps)
    if stone:
        gcol = ('tower', 3)
        pc, ps = 'tower', 3
    tm = ('wood_dark', 2)
    dw = 1.6 if tavern else DOOR_W
    dmax = W / 2 - WALL_T - dw / 2 - 0.25
    door_x = max(-dmax, min(dmax, rng.uniform(-0.25, 0.25) * W))
    if W < 5:
        door_x = max(-dmax, min(dmax, W * 0.12))
    xl, xr = door_x - dw / 2, door_x + dw / 2
    z_top = HG + (F - 1) * HU
    yf_top = y1 + (F - 1) * j
    axis = spec['ridge']
    # Dachgeometrie (fuer beide Varianten gleich)
    if axis == 'x':
        S = yf_top - y0
        spec['_cy'] = (yf_top + y0) / 2
        L0, L1 = -W / 2, W / 2
    else:
        S = W
        spec['_cy'] = 0.0
        L0, L1 = y0, yf_top + j
    roff = rng.uniform(-0.12, 0.12) * S
    zr_est = z_top + (S / 2) * math.tan(math.radians(spec['pitch']))
    prm = (rng.uniform(-0.012, 0.012), rng.uniform(-0.006, 0.01), rng.uniform(-0.01, 0.01),
           rng.uniform(-0.002, 0.002), rng.uniform(0.06, 0.16), z_top, zr_est, axis, L0, L1, spec['_cy'])

    if far:
        # --- Fernmodell: Kloetze + Dach + Fensterbaender
        abox(mb, (-W / 2, W / 2, y0, y1, -0.3, HG), gcol[0], gcol[1], ('-z',))
        for k in range(1, F):
            z0 = HG + (k - 1) * HU
            abox(mb, (-W / 2, W / 2, y0, y1 + k * j, z0, z0 + HU), pc, ps, ('+z',))
        nb = max(1, round(W / 1.8))
        for k in range(F):
            z0 = 0 if k == 0 else HG + (k - 1) * HU
            Ff = Fac((-W / 2, y1 + k * j, 0), (1, 0, 0), (0, 1, 0))
            for i in range(nb):
                s = W * (i + 0.5) / nb
                if k == 0 and abs(s - W / 2 - door_x) < 0.9:
                    Ff.flat_quad(mb, xl + W / 2, xr + W / 2, 0, DOOR_H, 0.02, 'wood', 1)
                    continue
                Ff.flat_quad(mb, s - 0.45, s + 0.45, z0 + 0.95, z0 + 2.05, 0.02, 'glass_dark', 3)
        R = roof(mb, rng, spec, L0, L1, S, z_top, axis, roff, spec['pitch'], 0,
                 (pc, ps) if not stone else ('tower', 3))
        for i in range(spec.get('chimneys', 1)):
            chimney(mb, R, L0 + (L1 - L0) * (0.3 + 0.4 * i), roff + 0.3, rng)
        if sanitized:
            gy = yf_top + 0.35
            abox(mb, (-W / 2 - 0.05, W / 2 + 0.05, y1 + 0.15, gy, 0, z_top + 0.3), 'glass', 3, ('-z',))
        deform(mb, 0, prm)
        return rec

    # ---------------- Erdgeschoss (hohl, Waende WALL_T)
    abox(mb, (-W / 2 - 0.04, W / 2 + 0.04, y0 - 0.04, y1 + 0.04, -0.45, 0.06), 'concrete', 2, ('-z', '+z'))
    gc, gs = gcol
    sk = ('-z', '+z')
    abox(mb, (-W / 2, xl, y1 - WALL_T, y1, 0, HG), gc, gs, sk)
    abox(mb, (xr, W / 2, y1 - WALL_T, y1, 0, HG), gc, gs, sk)
    abox(mb, (xl, xr, y1 - WALL_T, y1, DOOR_H, HG), gc, gs, ('+z',))
    abox(mb, (-W / 2, W / 2, y0, y0 + WALL_T, 0, HG), gc, gs, sk)
    abox(mb, (-W / 2, -W / 2 + WALL_T, y0 + WALL_T, y1 - WALL_T, 0, HG), gc, gs, sk)
    abox(mb, (W / 2 - WALL_T, W / 2, y0 + WALL_T, y1 - WALL_T, 0, HG), gc, gs, sk)
    quad(mb, [(-W / 2 + WALL_T, y0 + WALL_T, 0.02), (W / 2 - WALL_T, y0 + WALL_T, 0.02),
              (W / 2 - WALL_T, y1 - WALL_T, 0.02), (-W / 2 + WALL_T, y1 - WALL_T, 0.02)], 'wood_light', 2,
         inside=(0, 0, -1))
    if open_door:
        # Innenraum: Tisch, Hocker, Regal (schlicht; Einrichtung kommt aus dem Interior-Kit)
        tx, ty = -door_x * 0.5, y0 + D * 0.4
        cbox(mb, (tx, ty, 0.74), (1.2, 0.7, 0.06), 'wood', 4)
        for sx in (-1, 1):
            for sy in (-1, 1):
                cbox(mb, (tx + sx * 0.5, ty + sy * 0.27, 0.36), (0.07, 0.07, 0.72), 'wood', 2, skip=('-z', '+z'))
        cbox(mb, (W / 2 - WALL_T - 0.2, y0 + D * 0.35, 1.0), (0.35, 1.2, 2.0), 'wood', 2, skip=('-z',))
    # Tuer + Gewaende
    Ff = Fac((-W / 2, y1, 0), (1, 0, 0), (0, 1, 0))
    sl, sr = xl + W / 2, xr + W / 2
    Ff.slab(mb, sl - 0.2, sl, 0, DOOR_H + 0.05, 0, 0.08, 'concrete', 5)
    Ff.slab(mb, sr, sr + 0.2, 0, DOOR_H + 0.05, 0, 0.08, 'concrete', 5)
    Ff.slab(mb, sl - 0.26, sr + 0.26, DOOR_H + 0.05, DOOR_H + 0.32, 0, 0.1, 'concrete', 5)
    abox(mb, (xl - 0.25, xr + 0.25, y1, y1 + 0.38, -0.2, 0.12), 'concrete', 3, ('-z',))
    dcol = rng.choice([('wood', 2), ('green', 2), ('navy', 3), ('coral', 2)])
    if open_door:
        ang = -math.radians(100)
        M = Matrix.Translation((xl + 0.04, y1 - 0.12, 0)) @ Matrix.Rotation(ang, 4, 'Z')
    else:
        M = Matrix.Translation((xl, y1 - 0.12, 0))
    abox(mb, (0, dw if not tavern else dw / 2, -0.03, 0.03, 0.0, DOOR_H), dcol[0], dcol[1], (), M)
    for zz in (0.4, 1.8):
        abox(mb, (0.03, 0.6, 0.03, 0.045, zz, zz + 0.06), 'black', 3, ('-y',), M)
    if tavern:
        M2 = Matrix.Translation((xr, y1 - 0.12, 0)) @ Matrix.Rotation(math.pi + (math.radians(100) if open_door
                                                                                   else 0), 4, 'Z')
        abox(mb, (0, dw / 2, -0.03, 0.03, 0.0, DOOR_H), dcol[0], dcol[1], (), M2)
    if not open_door:
        cbox(mb, (xr - 0.15, y1 - 0.06, 1.05), (0.06, 0.06, 0.06), 'gold', 3)
    # Erdgeschoss-Fenster vorne
    nb0 = max(1, round(W / 1.8))
    for i in range(nb0):
        s = W * (i + 0.5) / nb0 + rng.uniform(-0.1, 0.1)
        if abs((s - W / 2) - door_x) < dw / 2 + 0.75 or s < 0.75 or s > W - 0.75:
            continue
        if sanitized:
            continue
        window(mb, Ff, s, 1.0, 0.85, 1.15, rng, shutter=spec['shutter'] if rng.random() < 0.6 else None,
               box=rng.random() < 0.35 and detail >= 1, mull=detail >= 2, arch=spec['ground'] == 'stone')
    if spec['ground'] == 'stone' and not stone and detail >= 1:
        for sx in (-1, 1):  # Eckquader
            for zz in range(4):
                ww = 0.5 if zz % 2 == 0 else 0.32
                x = sx * W / 2
                cbox(mb, (x - sx * ww / 2 + sx * 0.02, y1 + 0.02, 0.35 + zz * 0.7), (ww, 0.06, 0.6), 'concrete', 5,
                     skip=('-y', '-z'))
    # Wandlaterne neben der Tuer
    if detail >= 1 and (tavern or rng.random() < 0.6):
        for sx in ((-1, 1) if tavern else (1,)):
            lantern(mb, (door_x + sx * (dw / 2 + 0.45), y1 + 0.02, 2.4), (0, 1, 0))

    # ---------------- Obergeschosse
    nb = max(1, round(W / 1.8))
    cat_left = spec.get('cats', 0)
    for k in range(1, F):
        z0, z1 = HG + (k - 1) * HU, HG + k * HU
        yf = y1 + k * j
        abox(mb, (-W / 2, W / 2, y0, yf, z0, z1), pc, ps, ('+z',))
        Fk = Fac((-W / 2, yf, 0), (1, 0, 0), (0, 1, 0))
        if not stone:
            Fk.slab(mb, -0.02, W + 0.02, z0, z0 + 0.18, 0, 0.08, *tm)
            Fk.slab(mb, 0.0, W, z1 - 0.16, z1, 0, 0.07, *tm)
            if not sanitized:
                Fk.slab(mb, 0.0, W, z0 + 0.8, z0 + 0.9, 0, 0.06, *tm)
            posts = [W * i / nb for i in range(nb + 1)]
            for pi_, ps_ in enumerate(posts):
                a = max(0.0, ps_ - 0.08)
                b = min(W, ps_ + 0.08)
                if not sanitized or pi_ in (0, nb):
                    Fk.slab(mb, a, b, z0 + 0.18, z1 - 0.16, 0, 0.06, *tm)
                if j > 0 and (detail >= 1 or pi_ in (0, nb)):  # Knaggen unter dem Ueberhang
                    kx = -W / 2 + max(0.1, min(W - 0.1, ps_))
                    prism(mb, [(kx - 0.07, yf - j, z0 - 0.45), (kx - 0.07, yf - j, z0),
                               (kx - 0.07, yf - 0.02, z0)], (0.14, 0, 0), *tm)
        if not sanitized:
            for i in range(nb):
                sa, sb = W * i / nb, W * (i + 1) / nb
                s = (sa + sb) / 2 + rng.uniform(-0.08, 0.08)
                ww = min(0.95, (sb - sa) - 0.6) + rng.uniform(-0.05, 0.05)
                if not stone and detail >= 1 and rng.random() < 0.6:
                    pat = rng.random()
                    if pat < 0.5:
                        Fk.diag(mb, (sa + 0.12, z0 + 0.2), (sb - 0.12, z0 + 0.78), 0.1, 0, 0.055, *tm)
                        Fk.diag(mb, (sb - 0.12, z0 + 0.2), (sa + 0.12, z0 + 0.78), 0.1, 0, 0.055, *tm)
                    else:
                        Fk.diag(mb, (sa + 0.1, z0 + 0.2), (s - 0.05, z0 + 0.78), 0.1, 0, 0.055, *tm)
                        Fk.diag(mb, (sb - 0.1, z0 + 0.2), (s + 0.05, z0 + 0.78), 0.1, 0, 0.055, *tm)
                wantcat = cat_left > 0 and k == 1 and i == nb - 1
                if wantcat:
                    cat_left -= 1
                window(mb, Fk, s, z0 + 1.0, max(0.55, ww), 1.1, rng,
                       shutter=spec['shutter'] if (rng.random() < 0.55 and detail >= 1) else None,
                       box=(rng.random() < 0.4 and detail >= 1 and not wantcat), mull=detail >= 2,
                       cat_col=rng.choice([('ochre', 3), ('char', 3), ('concrete', 2)]) if wantcat else None,
                       arch=stone)
        # Seiten: Eckpfosten, Schwelle, Strebe, ein Fenster
        for sgn in (-1, 1):
            if sgn > 0:
                Fs = Fac((W / 2, yf, 0), (0, -1, 0), (1, 0, 0))
            else:
                Fs = Fac((-W / 2, y0, 0), (0, 1, 0), (-1, 0, 0))
            Ls = yf - y0
            if not stone and detail >= 1:
                Fs.slab(mb, 0, Ls, z0, z0 + 0.16, 0, 0.06, *tm)
                Fs.slab(mb, Ls * 0.5 - 0.07, Ls * 0.5 + 0.07, z0 + 0.16, z1, 0, 0.05, *tm)
                if detail >= 2:
                    Fs.diag(mb, (0.15, z0 + 0.16), (Ls * 0.5 - 0.1, z1 - 0.3), 0.1, 0, 0.05, *tm)
                    Fs.diag(mb, (Ls - 0.15, z0 + 0.16), (Ls * 0.5 + 0.1, z1 - 0.3), 0.1, 0, 0.05, *tm)
            ws = Ls * (0.25 if sgn > 0 else 0.75)
            Fs.slab(mb, ws - 0.38, ws + 0.38, z0 + 1.0, z0 + 2.0, 0, 0.04, 'white', 5)
            Fs.flat_quad(mb, ws - 0.3, ws + 0.3, z0 + 1.07, z0 + 1.93, 0.045, 'glass_dark', 3)
        # Rueckseite: zwei Fenster
        Fb = Fac((W / 2, y0, 0), (-1, 0, 0), (0, -1, 0))
        for i in range(min(2, nb)):
            s = W * (i + 0.5) / min(2, nb)
            Fb.flat_quad(mb, s - 0.4, s + 0.4, z0 + 1.0, z0 + 2.0, 0.02, 'glass_dark', 2)
    # Seitenfenster Erdgeschoss
    for sgn in (-1, 1):
        x = sgn * (W / 2 + 0.02)
        p = [(x, -0.5, 1.0), (x, 0.3, 1.0), (x, 0.3, 2.0), (x, -0.5, 2.0)]
        quad(mb, p, 'glass_dark', 2, inside=(0, -0.1, 1.5))
    if F == 1:
        pass

    # ---------------- Dach
    gable_cols = (pc, ps) if not stone else ('tower', 3)
    R = roof(mb, rng, spec, L0, L1, S, z_top, axis, roff, spec['pitch'], detail, gable_cols)
    if axis == 'y':
        # Giebel zur Gasse: Fachwerk vorne (und hinten bei Detail 2) oder Treppengiebel
        if stone:
            stepped_gable(mb, R, L1, -1, S, z_top, roff, 'tower', 3)
        else:
            gable_timber(mb, R, L1, -1, S, z_top, roff, detail=detail, rng=rng)
            if detail >= 2:
                gable_timber(mb, R, L0, 1, S, z_top, roff, detail=1, rng=rng, win=False)
        # Boden unter dem vorkragenden Giebel
        abox(mb, (-W / 2, W / 2, yf_top, yf_top + j, z_top - 0.12, z_top), *tm, ('+z',)) if j > 0 else None
    else:
        for uu, sgn in ((L0, 1), (L1, -1)):
            if stone:
                stepped_gable(mb, R, uu, sgn, S, z_top, roff, 'tower', 3)
            elif detail >= 1:
                gable_timber(mb, R, uu, sgn, S, z_top, roff, detail=detail - 1, rng=rng, win=(sgn < 0))
    # Gauben
    nd = spec.get('dormers', 0) if detail >= 1 else min(1, spec.get('dormers', 0))
    for i in range(nd):
        u = L0 + (L1 - L0) * (i + 1) / (nd + 1) + rng.uniform(-0.3, 0.3)
        if axis == 'y':
            u = L0 + (L1 - L0) * (0.35 + 0.3 * i / max(1, nd - 1)) if nd > 1 else (L0 + L1) / 2
        dormer(mb, R, rng, u, S, z_top, spec['pitch'], spec, detail)
    smoke = []
    for i in range(spec.get('chimneys', 1)):
        u = L0 + (L1 - L0) * (0.22 + 0.56 * i / max(1, spec.get('chimneys', 1) - 1)) \
            if spec.get('chimneys', 1) > 1 else L0 + (L1 - L0) * rng.uniform(0.25, 0.75)
        v = roff - rng.uniform(0.3, 0.8)
        smoke.append(chimney(mb, R, u, v, rng))

    # ---------------- Wirtshaus: Ausleger-Schild (Krug-Silhouette), Bank
    if tavern:
        zb = HG + 0.6
        bx = door_x + dw / 2 + 1.3
        yb = y1 + j
        beam(mb, (bx, yb, zb), (bx, yb + 1.35, zb), 0.06, 0.06, 'black', 3)
        beam(mb, (bx, yb, zb - 0.6), (bx, yb + 0.9, zb), 0.04, 0.04, 'black', 3)
        tube(mb, [(bx, yb + 1.35, zb), (bx, yb + 1.45, zb + 0.12), (bx, yb + 1.35, zb + 0.22)], [0.025] * 3, 4,
             'black', 3)
        for yy in (yb + 0.55, yb + 1.15):
            beam(mb, (bx, yy, zb), (bx, yy, zb - 0.3), 0.02, 0.02, 'chain', 3)
        sc = Vector((bx, yb + 0.85, zb - 0.75))
        cbox(mb, sc, (0.08, 0.6, 0.62), 'gold', 3)                        # Krugkoerper
        cbox(mb, sc + Vector((0, 0, 0.38)), (0.1, 0.72, 0.16), 'foam', 3)  # Schaumkrone
        for oy, oz in ((-0.2, 0.47), (0.05, 0.5), (0.25, 0.46)):
            blob(mb, sc + Vector((0, oy, oz)), (0.06, 0.12, 0.08), 'foam', 3)
        for a, b in (((0, 0.3, 0.2), (0, 0.5, 0.2)), ((0, 0.5, 0.2), (0, 0.5, -0.2)), ((0, 0.5, -0.2), (0, 0.3, -0.2))):
            beam(mb, sc + Vector(a), sc + Vector(b), 0.07, 0.07, 'gold', 2)
        cbox(mb, sc + Vector((0, 0, -0.33)), (0.1, 0.66, 0.06), 'gold_dark', 3)
        rec.emp['sign'] = ((sc.x, sc.y, sc.z), 0.0)
        # Bank + Fass-Tisch vor dem Haus
        bxx = door_x - dw / 2 - 1.6
        cbox(mb, (bxx, y1 + 0.35, 0.45), (1.6, 0.4, 0.06), 'wood', 4)
        for sx in (-0.65, 0.65):
            cbox(mb, (bxx + sx, y1 + 0.35, 0.21), (0.08, 0.36, 0.42), 'wood', 2, skip=('-z',))
        barrel(mb, (bxx - 1.3, y1 + 0.55, 0), 0.32, 0.95, rng)

    # ---------------- Sanierung: vorgehaengte Konzern-Glasfassade (gerade, NICHT verformt)
    start_glass = None
    if sanitized:
        deform(mb, 0, prm)
        start_glass = len(mb.v)
        gy0 = yf_top + 0.2
        gy1 = gy0 + 0.25
        gx = W / 2 + 0.06
        gz = z_top + 0.35
        ex0, ex1 = xl - 0.15, xr + 0.15
        abox(mb, (-gx, ex0, gy0, gy1, 0, gz), 'glass', 3, ('-z',))
        abox(mb, (ex1, gx, gy0, gy1, 0, gz), 'glass', 3, ('-z',))
        abox(mb, (ex0, ex1, gy0, gy1, DOOR_H + 0.15, gz), 'glass', 3, ())
        for sx in (-1, 1):  # seitliche Glas-Wangen bis zum alten Haus
            x = sx * gx
            abox(mb, (min(x, x - sx * 0.05), max(x, x - sx * 0.05), y1, gy0, 0, gz), 'glass', 2, ('-z',))
        # Pfosten-Riegel-Raster
        nx = max(3, round(2 * gx / 1.25))
        for i in range(nx + 1):
            x = -gx + 2 * gx * i / nx
            if ex0 < x < ex1:
                continue
            abox(mb, (x - 0.03, x + 0.03, gy1, gy1 + 0.05, 0, gz), 'chrome', 3, ('-y', '-z'))
        nz = max(2, round(gz / 1.5))
        for i in range(1, nz + 1):
            z = gz * i / nz
            for a, b in ((-gx, ex0), (ex1, gx)):
                abox(mb, (a, b, gy1, gy1 + 0.05, z - 0.03, z + 0.03), 'chrome', 3, ('-y',))
        abox(mb, (ex0, ex1, gy1, gy1 + 0.05, DOOR_H + 0.12, DOOR_H + 0.18), 'chrome', 3, ('-y',))
        abox(mb, (-gx - 0.02, gx + 0.02, gy1, gy1 + 0.07, gz - 0.04, gz), 'light', 3, ())
        mb.f[-6:] = [(f[0], C('light', emit=True), f[2]) for f in mb.f[-6:]]
        # Schiebetuer (zu bzw. aufgeschoben)
        dx = (ex1 - ex0) / 2
        for sx in (-1, 1):
            off = (sx * dx * 0.95) if open_door else 0.0
            a = ex0 + (0 if sx < 0 else dx) + off
            abox(mb, (a, a + dx, gy0 + 0.08, gy0 + 0.14, 0, DOOR_H + 0.1), 'glass', 4, ())
        # Leeres Firmenschild (ohne Logo, ohne Schrift) + Kugelbuchs im Kuebel
        abox(mb, (ex1 + 0.3, ex1 + 1.0, gy1 + 0.05, gy1 + 0.09, 1.35, 1.75), 'white', 6, ('-y',))
        abox(mb, (ex1 + 0.32, ex1 + 0.98, gy1 + 0.09, gy1 + 0.1, 1.37, 1.39), 'chrome', 3, ('-y',))
        abox(mb, (ex0 - 0.9, ex0 - 0.35, gy1 + 0.1, gy1 + 0.65, 0, 0.55), 'char_grey', 3, ('-z',))
        blob(mb, (ex0 - 0.625, gy1 + 0.375, 0.85), 0.33, 'green', 3, sub=1)
        rec.info['glass_front_y'] = round(gy1 + 0.05, 3)

    if not sanitized:
        deform(mb, 0, prm)

    # ---------------- Kollision, Empties, Laufflaeche
    yfront = y1 if not sanitized else yf_top + 0.45
    if open_door:
        rec.add_col('wall_back', (-W / 2, W / 2, y0, y0 + WALL_T, 0, HG))
        rec.add_col('wall_left', (-W / 2, -W / 2 + WALL_T, y0, yfront, 0, HG))
        rec.add_col('wall_right', (W / 2 - WALL_T, W / 2, y0, yfront, 0, HG))
        fy0 = y1 - WALL_T if not sanitized else yf_top + 0.2
        rec.add_col('front_left', (-W / 2, xl if not sanitized else xl - 0.15, fy0, yfront, 0, HG))
        rec.add_col('front_right', (xr if not sanitized else xr + 0.15, W / 2, fy0, yfront, 0, HG))
        rec.add_walk('floor_0', (-W / 2 + WALL_T, W / 2 - WALL_T, y0 + WALL_T, yfront), 0.02)
        rec.emp['interior'] = ((0.0, y0 + D * 0.45, 0.02), 0.0)
    else:
        rec.add_col('body', (-W / 2, W / 2, y0, yfront, 0, HG))
    rec.emp['door'] = ((door_x, yfront + 0.5, 0.0), 0.0)
    for i, p in enumerate(smoke):
        rec.emp['smoke_%d' % (i + 1)] = ((p.x, p.y, p.z), 0.0)
    zl = z_top - 0.5
    for sx, nm in ((-1, 'line_left'), (1, 'line_right')):
        rec.emp[nm] = ((sx * (W / 2 - 0.35), yf_top + 0.05, zl), 0.0)
    rec.info.update({'width': W, 'depth': D, 'floors': F, 'jetty': j, 'front_y': round(y1, 3),
                     'door_x': round(door_x, 3), 'door_opening': [dw, DOOR_H], 'detail': detail,
                     'ridge': axis, 'eaves_z': round(z_top, 3)})
    return rec


def house_fit(spec, open_door):
    for d in (2, 1, 0):
        rec = build_house(spec, open_door, d)
        if rec.mb.tris <= HOUSE_BUDGET:
            return rec
    return rec


# ================================================================== Kleinkram

def barrel(mb, c, r, h, rng, col='wood', s=3):
    c = Vector(c)
    pts = [c + Z * (h * t) for t in (0.0, 0.2, 0.5, 0.8, 1.0)]
    rad = [r * 0.86, r * 0.97, r, r * 0.97, r * 0.86]
    tube(mb, pts, rad, 10, col, s, cap=True, cap_col='wood_dark')
    for t in (0.12, 0.88):
        tube(mb, [c + Z * (h * t - 0.03), c + Z * (h * t + 0.03)], [r * 0.95 + 0.012] * 2, 10, 'black', 3,
             cap=False)


def prop_barrel():
    rec = Rec('prop_barrel', 'prop', PROP_BUDGET)
    barrel(rec.mb, (0, 0, 0), 0.32, 0.95, random.Random(1))
    rec.add_col('body', (-0.33, 0.33, -0.33, 0.33, 0, 0.95))
    return rec


def prop_crate():
    rec = Rec('prop_crate', 'prop', PROP_BUDGET)
    mb = rec.mb
    abox(mb, (-0.35, 0.35, -0.25, 0.25, 0, 0.42), 'wood_light', 3)
    for y in (-0.255, 0.255):
        for z in (0.12, 0.3):
            abox(mb, (-0.35, 0.35, min(y, y * 1.04), max(y, y * 1.04), z - 0.03, z + 0.03), 'wood', 3)
    for x in (-0.34, 0.34):
        abox(mb, (x - 0.03, x + 0.03, -0.27, 0.27, 0, 0.42), 'wood', 2)
    for i in range(5):
        octa(mb, (-0.24 + i * 0.12, (i % 2) * 0.1 - 0.05, 0.47), 0.07, 'red' if i % 2 else 'signal', 4)
    rec.add_col('body', (-0.36, 0.36, -0.28, 0.28, 0, 0.45))
    return rec


def prop_cart():
    rec = Rec('prop_cart', 'prop', PROP_BUDGET)
    mb = rec.mb
    abox(mb, (-0.6, 0.6, -0.9, 0.7, 0.55, 0.62), 'wood', 3)
    for sx in (-1, 1):
        abox(mb, (sx * 0.6 - 0.03, sx * 0.6 + 0.03, -0.9, 0.7, 0.62, 0.95), 'wood_light', 3)
    abox(mb, (-0.6, 0.6, -0.93, -0.87, 0.62, 0.92), 'wood_light', 3)
    abox(mb, (-0.6, 0.6, 0.67, 0.73, 0.62, 0.85), 'wood_light', 3)
    for sx in (-1, 1):
        beam(mb, (sx * 0.45, 0.7, 0.6), (sx * 0.4, 1.9, 0.45), 0.06, 0.06, 'wood', 2)
    beam(mb, (-0.42, 1.85, 0.46), (0.42, 1.85, 0.46), 0.05, 0.05, 'wood', 2)
    beam(mb, (-0.75, -0.1, 0.42), (0.75, -0.1, 0.42), 0.06, 0.06, 'black', 3)
    for sx in (-1, 1):
        KK.wheel(mb, (sx * 0.7, -0.1, 0.42), 0.42, 0.08, sides=10, tire='black', hub='wood')
    for sy in (-0.6, 0.6):
        abox(mb, (-0.05, 0.05, sy - 0.05, sy + 0.05, 0.0, 0.55), 'wood', 2, ('-z',)) if sy > 0 else None
    # Ladung: Holzscheite
    rng = random.Random(5)
    for i in range(6):
        y = -0.7 + i * 0.25
        tube(mb, [(-0.5, y, 0.72 + (i % 2) * 0.12), (0.5, y + rng.uniform(-0.05, 0.05), 0.72 + (i % 2) * 0.12)],
             [0.1, 0.1], 5, 'bark', 3, cap=True, cap_start=True, cap_col='debarked')
    rec.add_col('body', (-0.8, 0.8, -0.95, 1.9, 0, 1.0))
    return rec


def prop_clothesline(L):
    rec = Rec('prop_clothesline_%dm' % L, 'prop', PROP_BUDGET)
    mb = rec.mb
    rng = random.Random(L)
    n = 8
    pts = []
    for i in range(n + 1):
        t = i / n
        x = -L / 2 + L * t
        pts.append(Vector((x, 0, -0.45 * 4 * t * (1 - t))))
    tube(mb, pts, [0.012] * len(pts), 3, 'white', 2, cap=False)
    for sx in (-1, 1):
        beam(mb, (sx * L / 2, 0, 0), (sx * (L / 2 + 0.25), 0, 0), 0.04, 0.04, 'black', 3)
        cbox(mb, (sx * (L / 2 + 0.27), 0, 0), (0.04, 0.12, 0.12), 'black', 3)
    cols = [('white', 6), ('turq', 4), ('coral', 4), ('signal', 5), ('navy', 4), ('pink', 3), ('cream', 5),
            ('blue', 3)]
    x = -L / 2 + 0.5
    while x < L / 2 - 0.6:
        kind = rng.random()
        t = (x + L / 2) / L
        zc = -0.45 * 4 * t * (1 - t)
        cn, cs = rng.choice(cols)
        if kind < 0.4:      # Hemd
            w, h = 0.5, 0.6
            abox(mb, (x, x + w, -0.01, 0.01, zc - h, zc), cn, cs)
            abox(mb, (x - 0.15, x, -0.01, 0.01, zc - 0.25, zc - 0.02), cn, cs)
            abox(mb, (x + w, x + w + 0.15, -0.01, 0.01, zc - 0.25, zc - 0.02), cn, cs)
            x += w + 0.45
        elif kind < 0.65:   # Laken
            w = 0.9
            M = Matrix.Rotation(rng.uniform(-0.06, 0.06), 4, 'Y')
            abox(mb, (x, x + w, -0.01, 0.01, zc - 1.1, zc), cn, cs, (), Matrix.Translation((0, 0, 0)) @ M)
            x += w + 0.25
        elif kind < 0.85:   # Hose
            abox(mb, (x, x + 0.18, -0.01, 0.01, zc - 0.75, zc), cn, cs - 1)
            abox(mb, (x + 0.2, x + 0.38, -0.01, 0.01, zc - 0.75, zc), cn, cs - 1)
            abox(mb, (x, x + 0.38, -0.012, 0.012, zc - 0.12, zc), cn, cs - 1)
            x += 0.6
        else:               # Socken
            for k in range(2):
                abox(mb, (x + k * 0.15, x + k * 0.15 + 0.08, -0.01, 0.01, zc - 0.3, zc), cn, cs)
                abox(mb, (x + k * 0.15, x + k * 0.15 + 0.14, -0.01, 0.01, zc - 0.36, zc - 0.28), cn, cs)
            x += 0.45
        for px in (x - 0.05,):
            pass
    rec.emp['hook_left'] = ((-L / 2 - 0.27, 0, 0), 0.0)
    rec.emp['hook_right'] = ((L / 2 + 0.27, 0, 0), 0.0)
    rec.info['note'] = 'Ursprung = Leinenmitte auf Hakenhoehe; Haken bei x = +-%.2f an die Fassaden setzen' % (
        L / 2 + 0.27)
    return rec


def prop_lantern_wall():
    rec = Rec('prop_lantern_wall', 'prop', PROP_BUDGET)
    lantern(rec.mb, (0, 0, 0), (0, 1, 0))
    rec.emp['light'] = ((0, 0.42, -0.22), 0.0)
    rec.info['note'] = 'Ursprung = Wandpunkt, Arm zeigt nach +Y'
    return rec


def prop_lantern_post():
    rec = Rec('prop_lantern_post', 'prop', PROP_BUDGET)
    mb = rec.mb
    tube(mb, [(0, 0, 0), (0, 0, 0.3)], [0.14, 0.12], 8, 'concrete', 3, cap=True)
    tube(mb, [(0, 0, 0.3), (0, 0, 3.0)], [0.06, 0.045], 6, 'black', 3, cap=False)
    lantern(mb, (0, 0, 3.0), (0, 1, 0))
    lantern(mb, (0, 0, 3.0), (0, -1, 0))
    blob(mb, (0, 0, 3.05), 0.07, 'black', 3)
    rec.add_col('post', (-0.15, 0.15, -0.15, 0.15, 0, 3.2))
    rec.emp['light_a'] = ((0, 0.42, 2.78), 0.0)
    rec.emp['light_b'] = ((0, -0.42, 2.78), 0.0)
    return rec


def prop_cat(lying):
    rec = Rec('prop_cat_lying' if lying else 'prop_cat_sitting', 'prop', PROP_BUDGET)
    cat(rec.mb, (0, 0, 0), 0.0, 'ochre', 3, lying=lying)
    cat(rec.mb, (0.5, 0, 0), 0.4, 'char', 4, lying=lying) if False else None
    rec.info['note'] = 'Ursprung = Pfoten unten (fuer Fenstersimse z. B. auf die Fensterbank setzen)'
    return rec


def prop_cat_sill():
    rec = Rec('prop_cat_sill', 'prop', PROP_BUDGET)
    abox(rec.mb, (-0.55, 0.55, -0.02, 0.14, -0.07, 0.0), 'concrete', 4)
    cat(rec.mb, (0.15, 0.05, 0.0), 0.0, 'char', 4)
    rec.info['note'] = 'Katze auf Fensterbank; Ursprung = Wandflaeche Bankoberkante, +Y aus der Wand'
    return rec


def prop_flower_tub():
    rec = Rec('prop_flower_tub', 'prop', PROP_BUDGET)
    mb = rec.mb
    rng = random.Random(3)
    tube(mb, [(0, 0, 0), (0, 0, 0.3), (0, 0, 0.45)], [0.32, 0.36, 0.38], 10, 'wood', 3, cap=False,
         cap_start=True)
    for t in (0.08, 0.36):
        tube(mb, [(0, 0, t - 0.025), (0, 0, t + 0.025)], [0.36 + t * 0.06 + 0.01] * 2, 10, 'black', 3, cap=False)
    quad(mb, [(math.cos(a) * 0.36, math.sin(a) * 0.36, 0.4) for a in
              [i * 2 * math.pi / 8 for i in range(8)]], 'soil', 3, inside=(0, 0, 0))
    cols = [('red', 3), ('pink', 3), ('signal', 4), ('purple', 3), ('white', 5)]
    for i in range(7):
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(0, 0.24)
        p = Vector((math.cos(a) * r, math.sin(a) * r, 0.45))
        octa(mb, p + Z * 0.1, (0.09, 0.09, 0.12), 'leaf', 3, rot=a)
        cn, cs = rng.choice(cols)
        octa(mb, p + Z * 0.24, 0.065, cn, cs, rot=a)
    rec.add_col('body', (-0.38, 0.38, -0.38, 0.38, 0, 0.7))
    return rec


def prop_planter_stone():
    rec = Rec('prop_planter_stone', 'prop', PROP_BUDGET)
    mb = rec.mb
    abox(mb, (-0.8, 0.8, -0.35, 0.35, 0, 0.5), 'concrete', 4, ('-z',))
    abox(mb, (-0.85, 0.85, -0.4, 0.4, 0.5, 0.58), 'concrete', 5)
    rng = random.Random(9)
    for i in range(6):
        p = Vector((-0.6 + i * 0.24, rng.uniform(-0.12, 0.12), 0.58))
        octa(mb, p + Z * 0.12, (0.12, 0.12, 0.15), 'leaf', 3, rot=i)
        octa(mb, p + Z * 0.3, 0.07, rng.choice(['red', 'pink', 'purple']), 3, rot=i)
    rec.add_col('body', (-0.85, 0.85, -0.4, 0.4, 0, 0.8))
    return rec


def woodpile(mb, x0, x1, rows, rng, y0=0.0, depth=0.5, roof_=True):
    r = 0.11
    z = 0.12
    abox(mb, (x0 - 0.05, x1 + 0.05, y0 - 0.05, y0 + depth + 0.05, 0, 0.1), 'wood_dark', 2)
    for row in range(rows):
        n = int((x1 - x0) / (2 * r + 0.01))
        off = (row % 2) * r
        for i in range(n - (row % 2)):
            x = x0 + r + off + i * (2 * r + 0.01) + rng.uniform(-0.01, 0.01)
            rr = r * rng.uniform(0.85, 1.05)
            tube(mb, [(x, y0 + depth, z + rr), (x, y0, z + rr)], [rr, rr], 5,
                 rng.choice(['bark', 'bark_light']), 3, cap=False, cap_start=True,
                 cap_col=rng.choice(['debarked', 'debarked_end']))
        z += 2 * r * 0.93
    if roof_:
        h = z + 0.15
        for sx in (x0 - 0.05, x1 + 0.05):
            abox(mb, (sx - 0.04, sx + 0.04, y0 - 0.02, y0 + 0.06, 0.1, h), 'wood', 2)
        M = Matrix.Translation(((x0 + x1) / 2, y0 + depth / 2 - 0.05, h + 0.05)) @ Matrix.Rotation(-0.25, 4, 'X')
        abox(mb, (-(x1 - x0) / 2 - 0.2, (x1 - x0) / 2 + 0.2, -depth / 2 - 0.25, depth / 2 + 0.2, -0.03, 0.03),
             'wood', 3, (), M)
    return z


def prop_woodpile(small):
    rec = Rec('prop_woodpile_small' if small else 'prop_woodpile', 'prop', PROP_BUDGET)
    rng = random.Random(42 if small else 43)
    w = 1.2 if small else 2.4
    woodpile(rec.mb, -w / 2, w / 2, 3 if small else 5, rng, y0=-0.25, roof_=not small)
    if not small:
        abox(rec.mb, (w / 2 + 0.2, w / 2 + 0.6, -0.2, 0.2, 0, 0.45), 'bark', 3)  # Hackklotz
        beam(rec.mb, (w / 2 + 0.4, 0.0, 0.47), (w / 2 + 0.55, 0.3, 0.95), 0.04, 0.04, 'wood_light', 3)
        cbox(rec.mb, (w / 2 + 0.4, 0.0, 0.5), (0.04, 0.18, 0.1), 'chrome', 3, rot=0.5)
    rec.add_col('body', (-w / 2 - 0.1, w / 2 + (0.65 if not small else 0.1), -0.32, 0.32, 0, 1.4))
    rec.info['note'] = 'Rueckseite (-Y) an eine Wand stellen'
    return rec


def prop_bench_wood():
    rec = Rec('prop_bench_wood', 'prop', PROP_BUDGET)
    mb = rec.mb
    abox(mb, (-0.9, 0.9, -0.2, 0.2, 0.42, 0.48), 'wood', 4)
    abox(mb, (-0.9, 0.9, -0.24, -0.19, 0.55, 0.85), 'wood', 3)
    for sx in (-0.75, 0.75):
        abox(mb, (sx - 0.05, sx + 0.05, -0.2, 0.2, 0, 0.42), 'wood', 2, ('-z',))
        abox(mb, (sx - 0.04, sx + 0.04, -0.25, -0.2, 0.42, 0.85), 'wood', 2)
    rec.add_col('body', (-0.9, 0.9, -0.25, 0.2, 0, 0.85))
    return rec


# ================================================================== Gassen-Kit

LANE_XS = [-2.0, -1.8, -1.2, -0.6, -0.2, 0.0, 0.2, 0.6, 1.2, 1.8, 2.0]
LANE_GZ = {4: -0.02, 5: -0.06, 6: -0.02}
CURVE_R = 6.0


def cobble_cell(rng, i, k):
    r = rng.random()
    if r < 0.35:
        return 'concrete', 3
    if r < 0.6:
        return 'concrete', 2
    if r < 0.8:
        return 'tower', 3
    if r < 0.93:
        return 'tower_dark', 3
    return 'asphalt', 5


def lane_eval(kind, L, ang, s):
    """Lokale Mittellinie: (x, y, heading) bei Bogenlaenge s."""
    if kind == 'curve':
        a = s / CURVE_R
        if ang > 0:
            return -CURVE_R + CURVE_R * math.cos(a), CURVE_R * math.sin(a), a
        return CURVE_R - CURVE_R * math.cos(a), CURVE_R * math.sin(a), -a
    return 0.0, s, 0.0


def lane_mesh(rec, kind, L, ang=0.0, rise=0.0, seed=1):
    mb = rec.mb
    rng = random.Random(seed)
    nseg = max(2, math.ceil(L / 0.6 - 1e-6))
    rows = []
    for i in range(nseg + 1):
        s = L * i / nseg
        x, y, h = lane_eval(kind, L, ang, s)
        rx, ry = math.cos(h), math.sin(h)
        zc = rise * i / nseg
        row = []
        for k, xx in enumerate(LANE_XS):
            z = zc + LANE_GZ.get(k, 0.0)
            if 0 < i < nseg and 1 <= k <= 9 and k not in (4, 5, 6):
                z += rng.uniform(-0.012, 0.012)
            row.append(mb.vert((x + rx * xx, y + ry * xx, z)))
        rows.append(row)
    for i in range(nseg):
        for k in range(len(LANE_XS) - 1):
            q = [rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]]
            ins = sum((mb.v[t] for t in q), Vector()) / 4 - Z
            if k in (0, 9):
                col, sh = 'tower', 4 if (i + k) % 2 else 3
            elif k in (4, 5):
                col, sh = 'concrete', 1
            else:
                col, sh = cobble_cell(rng, i, k)
            emit_face(mb, q, col, sh, ins, by_normal=False)
    for k, sg in ((0, 1), (len(LANE_XS) - 1, -1)):
        for i in range(nseg):
            a, b = rows[i][k], rows[i + 1][k]
            pa, pb = mb.v[a], mb.v[b]
            c, d = mb.vert(pb - Z * 0.3), mb.vert(pa - Z * 0.3)
            mid = (pa + pb) / 2
            centre = Vector((0, 0, 0))
            x, y, h = lane_eval(kind, L, ang, L * (i + 0.5) / nseg)
            inner = Vector((x, y, mid.z - 0.15))
            emit_face(mb, [a, b, c, d], 'concrete', 2, inner, by_normal=False)
    xe, ye, he = lane_eval(kind, L, ang, L)
    rec.emp['socket_in'] = ((0.0, 0.0, 0.0), 0.0)
    rec.emp['socket_out'] = ((round(xe, 4), round(ye, 4), round(rise, 4)), he)
    rec.info.update({'width': 4.0, 'length': round(L, 4), 'turn_deg': round(math.degrees(he), 2),
                     'rise': rise, 'socket_out': [round(xe, 4), round(ye, 4), round(rise, 4),
                                                  round(math.degrees(he), 2)]})
    if kind == 'straight':
        rec.add_walk('lane', (-2, 2, 0, L), 0.0, rise if rise else None)
    else:
        nw = max(2, math.ceil(L / 0.8))
        for i in range(nw):
            sa, sb = L * i / nw, L * (i + 1) / nw
            xa, ya, _ = lane_eval(kind, L, ang, sa)
            xb, yb, _ = lane_eval(kind, L, ang, sb)
            hm = lane_eval(kind, L, ang, (sa + sb) / 2)[2]
            rec.add_walk('lane_%02d' % (i + 1), (2.0, math.hypot(xb - xa, yb - ya) / 2 + 0.05), 0.0, yaw=hm,
                         center=((xa + xb) / 2, (ya + yb) / 2))


def lane_piece(name, kind, L, ang=0.0, rise=0.0, seed=1):
    rec = Rec(name, 'lane', LANE_BUDGET)
    lane_mesh(rec, kind, L, ang, rise, seed)
    return rec


def lane_stairs():
    rec = Rec('lane_stairs_4m', 'lane', LANE_BUDGET)
    mb = rec.mb
    rng = random.Random(7)
    n, L, H = 6, 4.0, 1.0
    run, rise = L / n, H / n
    xs = [-2.0, -1.0, 0.0, 1.0, 2.0]
    for i in range(n):
        ya, yb = i * run, (i + 1) * run
        zt = (i + 1) * rise
        # Setzstufe
        quad(mb, [(-2, ya, zt - rise), (2, ya, zt - rise), (2, ya, zt), (-2, ya, zt)], 'tower_dark', 3,
             inside=(0, ya + 0.1, zt - rise / 2))
        for k in range(4):
            col, sh = cobble_cell(rng, i, k)
            quad(mb, [(xs[k], ya, zt), (xs[k + 1], ya, zt), (xs[k + 1], yb, zt), (xs[k], yb, zt)], col, sh,
                 inside=(0, (ya + yb) / 2, zt - 0.1))
        quad(mb, [(-2, ya + 0.0, zt - 0.005), (2, ya, zt - 0.005), (2, ya + 0.12, zt - 0.005),
                  (-2, ya + 0.12, zt - 0.005)], 'tower', 4, inside=(0, ya + 0.06, zt - 0.1)) if False else None
        for sx in (-2.0, 2.0):
            quad(mb, [(sx, ya, -0.3), (sx, yb, -0.3), (sx, yb, zt), (sx, ya, zt)], 'concrete', 2,
                 inside=(0, (ya + yb) / 2, 0))
    # Handlauf rechts
    for i in range(4):
        y = 0.2 + i * (L - 0.4) / 3
        z = rise * math.ceil(y / run)
        beam(mb, (1.8, y, z), (1.8, y, z + 0.95), 0.05, 0.05, 'black', 3)
    beam(mb, (1.8, 0.2, rise + 0.95), (1.8, L - 0.2, H + 0.95), 0.05, 0.05, 'black', 3)
    rec.emp['socket_in'] = ((0.0, 0.0, 0.0), 0.0)
    rec.emp['socket_out'] = ((0.0, L, H), 0.0)
    rec.info.update({'width': 4.0, 'length': L, 'rise': H, 'steps': n, 'step_rise': round(rise, 4),
                     'step_run': round(run, 4), 'socket_out': [0.0, L, H, 0.0]})
    rec.add_walk('stairs', (-2, 2, 0, L), 0.0, H)
    rec.add_col('handrail', (1.75, 1.85, 0.15, L - 0.15, 0, H + 1.0))
    return rec


def plaza(name, size, n, mode='grid', gutter=False, drain=False, seed=3):
    rec = Rec(name, 'plaza', LANE_BUDGET)
    mb = rec.mb
    rng = random.Random(seed)
    h = size / 2
    if gutter:
        xs = [-h, -0.6, -0.2, 0.0, 0.2, 0.6, h]
        gz = {2: -0.02, 3: -0.06, 4: -0.02}
    else:
        xs = [-h + size * i / n for i in range(n + 1)]
        gz = {}
    ys = [-h + size * i / n for i in range(n + 1)]
    V = {}
    for i, y in enumerate(ys):
        for k, x in enumerate(xs):
            z = gz.get(k, 0.0)
            inner = 0 < i < len(ys) - 1 and 0 < k < len(xs) - 1 and k not in gz
            if inner:
                z += rng.uniform(-0.01, 0.01)
            V[i, k] = mb.vert((x, y, z))
    for i in range(len(ys) - 1):
        for k in range(len(xs) - 1):
            q = [V[i, k], V[i, k + 1], V[i + 1, k + 1], V[i + 1, k]]
            cx = (xs[k] + xs[k + 1]) / 2
            cy = (ys[i] + ys[i + 1]) / 2
            if gutter and k in (2, 3):
                col, sh = 'concrete', 1
            elif mode == 'fan':
                rr = math.hypot(cx, cy + h + 1.0)
                band = int(rr / 0.7)
                col, sh = (('tower', 3) if band % 2 else ('concrete', 3)) if rng.random() > 0.15 else \
                    ('tower_dark', 3)
            else:
                col, sh = cobble_cell(rng, i, k)
            emit_face(mb, q, col, sh, sum((mb.v[t] for t in q), Vector()) / 4 - Z, by_normal=False)
    # Schuerze
    for side in range(4):
        if side in (0, 1):
            line = [V[0 if side == 0 else len(ys) - 1, k] for k in range(len(xs))]
        else:
            line = [V[i, 0 if side == 2 else len(xs) - 1] for i in range(len(ys))]
        for a, b in zip(line, line[1:]):
            pa, pb = mb.v[a], mb.v[b]
            c, d = mb.vert(pb - Z * 0.3), mb.vert(pa - Z * 0.3)
            emit_face(mb, [a, b, c, d], 'concrete', 2, Vector((0, 0, -0.15)), by_normal=False)
    if drain:
        abox(mb, (-0.25, 0.25, -0.25, 0.25, -0.05, -0.035), 'black', 3, ('-z',))
        for i in range(4):
            x = -0.18 + i * 0.12
            abox(mb, (x - 0.015, x + 0.015, -0.24, 0.24, -0.04, -0.03), 'steel', 2, ('-z',))
    rec.info.update({'size': [size, size], 'origin': 'Mitte der Kachel', 'gutter_along': 'y' if gutter else None})
    rec.add_walk('plaza', (-h, h, -h, h), 0.0)
    return rec


# ================================================================== Wahrzeichen

def fountain():
    rec = Rec('oldtown_fountain', 'landmark', LANDMARK_BUDGET)
    mb = rec.mb
    n = 8
    R0, R1, H = 2.3, 1.95, 0.75
    off = math.pi / 8

    def ring(r, z):
        return [Vector((math.cos(off + 2 * math.pi * i / n) * r, math.sin(off + 2 * math.pi * i / n) * r, z))
                for i in range(n)]
    # Stufe
    so, si = ring(R0 + 0.35, 0.0), ring(R0 + 0.35, 0.15)
    for i in range(n):
        j = (i + 1) % n
        quad(mb, [so[i], so[j], si[j], si[i]], 'concrete', 3, inside=(0, 0, 0.07))
    quad(mb, si, 'concrete', 4, inside=(0, 0, 0))
    # Beckenwand: aussen, oben, innen
    ao, at, it, ib = ring(R0, 0.15), ring(R0, H), ring(R1, H), ring(R1, 0.3)
    for i in range(n):
        j = (i + 1) % n
        quad(mb, [ao[i], ao[j], at[j], at[i]], 'tower', 3, inside=(0, 0, 0.4))
        quad(mb, [at[i], at[j], it[j], it[i]], 'concrete', 5, inside=(0, 0, 0))
        quad(mb, [it[i], it[j], ib[j], ib[i]], 'tower_dark', 3, inside=Vector((0, 0, 0.5)) * 0 +
             Vector((math.cos(off + 2 * math.pi * (i + 0.5) / n) * 3, math.sin(off + 2 * math.pi * (i + 0.5) / n) * 3,
                     0.5)))
    # Ziersteine aussen
    for i in range(n):
        a = off + 2 * math.pi * i / n
        cbox(mb, (math.cos(a) * (R0 + 0.02), math.sin(a) * (R0 + 0.02), H / 2 + 0.1), (0.22, 0.25, H - 0.1),
             'concrete', 5, rot=a, skip=('-z', '-x'))
    # Wasser
    quad(mb, ring(R1, 0.6), 'water', 3, inside=(0, 0, 0))
    # Saeule mit Schale und Zapfen
    tube(mb, [(0, 0, 0.55), (0, 0, 0.9), (0, 0, 1.8), (0, 0, 2.0)], [0.38, 0.3, 0.24, 0.3], 8, 'tower', 3,
         cap=False)
    tube(mb, [(0, 0, 2.0), (0, 0, 2.15), (0, 0, 2.35)], [0.3, 0.85, 0.95], 8, 'concrete', 4, cap=False)
    quad(mb, ring(0.95, 2.35)[::-1], 'concrete', 5, inside=(0, 0, 3)) if False else None
    quad(mb, ring(0.85, 2.3), 'water', 4, inside=(0, 0, 0))
    tube(mb, [(0, 0, 2.3), (0, 0, 2.6), (0, 0, 2.75)], [0.18, 0.14, 0.2], 8, 'tower', 3, cap=False)
    blob(mb, (0, 0, 3.0), (0.2, 0.2, 0.3), 'gold', 3, sub=1)
    # Speier + Wasserstrahlen
    for i in range(4):
        a = i * math.pi / 2
        d = Vector((math.cos(a), math.sin(a), 0))
        tube(mb, [Vector((0, 0, 1.45)) + d * 0.24, Vector((0, 0, 1.42)) + d * 0.55], [0.06, 0.045], 6, 'copper', 3,
             cap=True)
        tube(mb, [Vector((0, 0, 1.42)) + d * 0.58, Vector((0, 0, 1.25)) + d * 0.9, Vector((0, 0, 0.62)) + d * 1.15],
             [0.035, 0.05, 0.07], 4, 'water', 5, cap=False)
    for i in range(8):
        a = i * math.pi / 4 + 0.2
        d = Vector((math.cos(a), math.sin(a), 0))
        tube(mb, [Vector((0, 0, 2.3)) + d * 0.9, Vector((0, 0, 1.7)) + d * 1.05, Vector((0, 0, 0.62)) + d * 1.1],
             [0.03, 0.04, 0.05], 3, 'water', 5, cap=False)
    rec.add_col_c('basin_a', (0, 0, 0.4), (R0 * 0.93, R0 * 0.93, 0.4), 0.0)
    rec.add_col_c('basin_b', (0, 0, 0.4), (R0 * 0.93, R0 * 0.93, 0.4), math.pi / 4)
    rec.emp['water_surface'] = ((0, 0, 0.6), 0.0)
    rec.info['note'] = 'Marktbrunnen, Achteck-Becken Radius 2,3 m'
    return rec


def arch_strips(mb, x0, x1, z_spring, z_top, y0, y1, col, s, n=6):
    """Rundbogen-Laibung: Streifen zwischen Bogenlinie und z_top, ueber Tiefe y0..y1 (entlang Y)."""
    r = (x1 - x0) / 2
    cx = (x0 + x1) / 2
    for i in range(n):
        a0, a1 = math.pi * i / n, math.pi * (i + 1) / n
        xa, xb = cx - r * math.cos(a0), cx - r * math.cos(a1)
        za, zb = z_spring + r * math.sin(a0), z_spring + r * math.sin(a1)
        prism(mb, [(xa, y0, za), (xb, y0, zb), (xb, y0, z_top), (xa, y0, z_top)], (0, y1 - y0, 0), col, s)


def gate():
    rec = Rec('oldtown_gate', 'landmark', LANDMARK_BUDGET)
    mb = rec.mb
    rng = random.Random(9)
    X, Y = 3.2, 3.0
    pw = 1.65
    zs, ztop = 2.8, 10.0
    st = ('tower', 3)
    abox(mb, (-X, -pw, -Y, Y, -0.3, ztop), *st, ('+z',))
    abox(mb, (pw, X, -Y, Y, -0.3, ztop), *st, ('+z',))
    abox(mb, (-pw, pw, -Y, Y, zs + pw, ztop), *st, ('+z',))
    arch_strips(mb, -pw, pw, zs, zs + pw, -Y, Y, 'tower_dark', 3, 7)
    # Bogenlaibung-Steine vorne/hinten
    for yy in (Y, -Y):
        sg = 1 if yy > 0 else -1
        for i in range(7):
            a = math.pi * (i + 0.5) / 7
            p = Vector((-pw * math.cos(a) * 1.08, yy + sg * 0.03, zs + pw * math.sin(a) * 1.08))
            cbox(mb, p, (0.42, 0.08, 0.42), 'concrete', 5, rot=0.0)
        for sx in (-1, 1):
            cbox(mb, (sx * (pw + 0.2), yy + sg * 0.03, 1.4), (0.42, 0.08, 2.8), 'concrete', 5)
    # Fallgitter (hochgezogen) und offene Torfluegel
    for i in range(6):
        x = -pw + 0.25 + i * (2 * pw - 0.5) / 5
        beam(mb, (x, Y - 0.35, zs + 0.6), (x, Y - 0.35, zs + pw * 0.95), 0.07, 0.07, 'black', 3)
    for z in (zs + 0.7, zs + 1.2):
        beam(mb, (-pw, Y - 0.35, z), (pw, Y - 0.35, z), 0.06, 0.06, 'black', 3, x_hint=(0, 1, 0))
    for sx in (-1, 1):
        abox(mb, (sx * pw - sx * 0.12 - 0.04, sx * pw - sx * 0.12 + 0.04, -Y + 0.4, -Y + 0.4 + pw, 0, zs + 0.6),
             'wood', 2)
        for z in (0.5, 2.0):
            abox(mb, (sx * pw - sx * 0.17 - 0.015, sx * pw - sx * 0.17 + 0.015, -Y + 0.45, -Y + 0.3 + pw, z,
                      z + 0.1), 'black', 3)
    # Schiessscharten
    for yy, sg in ((Y, 1), (-Y, -1)):
        for x in (-2.4, 2.4):
            for z in (5.0, 7.5):
                quad(mb, [(x - 0.08, yy + sg * 0.01, z), (x + 0.08, yy + sg * 0.01, z),
                          (x + 0.08, yy + sg * 0.01, z + 0.9), (x - 0.08, yy + sg * 0.01, z + 0.9)], 'black', 3,
                     inside=(x, 0, z))
        Fg = Fac((-X, yy, 0), (1, 0, 0), (0, sg, 0)) if sg > 0 else Fac((X, yy, 0), (-1, 0, 0), (0, -1, 0))
        window(mb, Fg, X, 7.0, 0.7, 1.0, rng, shutter=('wood', 2), mull=True, arch=True)
    # Gesims + Fachwerk-Obergeschoss (vorkragend)
    abox(mb, (-X - 0.2, X + 0.2, -Y - 0.2, Y + 0.2, ztop - 0.15, ztop + 0.1), 'concrete', 5, ())
    for i in range(7):
        for yy, sg in ((Y, 1), (-Y, -1)):
            x = -X + 0.3 + i * (2 * X - 0.6) / 6
            prism(mb, [(x - 0.1, yy, ztop - 0.6), (x - 0.1, yy, ztop - 0.15), (x - 0.1, yy + sg * 0.2, ztop - 0.15)],
                  (0.2, 0, 0), 'concrete', 4)
    zt0, zt1 = ztop + 0.1, ztop + 2.8
    abox(mb, (-X - 0.3, X + 0.3, -Y - 0.3, Y + 0.3, zt0, zt1), 'cream', 5, ('+z',))
    tm = ('wood_dark', 2)
    for (o, u, n_, L) in (((-X - 0.3, Y + 0.3, 0), (1, 0, 0), (0, 1, 0), 2 * X + 0.6),
                          ((X + 0.3, -Y - 0.3, 0), (-1, 0, 0), (0, -1, 0), 2 * X + 0.6),
                          ((X + 0.3, Y + 0.3, 0), (0, -1, 0), (1, 0, 0), 2 * Y + 0.6),
                          ((-X - 0.3, -Y - 0.3, 0), (0, 1, 0), (-1, 0, 0), 2 * Y + 0.6)):
        Fo = Fac(o, u, n_)
        Fo.slab(mb, 0, L, zt0, zt0 + 0.18, 0, 0.07, *tm)
        Fo.slab(mb, 0, L, zt1 - 0.16, zt1, 0, 0.07, *tm)
        for i in range(5):
            s = L * i / 4
            Fo.slab(mb, max(0, s - 0.08), min(L, s + 0.08), zt0 + 0.18, zt1 - 0.16, 0, 0.06, *tm)
        for i in range(4):
            sa, sb = L * i / 4, L * (i + 1) / 4
            if i in (1, 2):
                window(mb, Fo, (sa + sb) / 2, zt0 + 0.9, 0.6, 0.9, rng, mull=False,
                       shutter=('green', 3) if i == 1 else None)
            else:
                Fo.diag(mb, (sa + 0.1, zt0 + 0.2), (sb - 0.1, zt1 - 0.2), 0.12, 0, 0.055, *tm)
                Fo.diag(mb, (sb - 0.1, zt0 + 0.2), (sa + 0.1, zt1 - 0.2), 0.12, 0, 0.055, *tm)
    # Zeltdach mit Knauf
    pyramid(mb, (0, 0, zt1 - 0.1), (X + 0.9) * 1.414, 5.2, 'roof', 2, sides=4, rot=math.pi / 4, base=True)
    tube(mb, [(0, 0, zt1 + 4.6), (0, 0, zt1 + 5.9)], [0.04, 0.03], 4, 'black', 3, cap=False)
    blob(mb, (0, 0, zt1 + 5.4), 0.16, 'gold', 3)
    # Mauerstuecke links/rechts mit Wehrgang und Zinnen
    for sx in (-1, 1):
        wall_segment(mb, sx * X, sx * (X + 4.5), rng)
    # Kollision
    rec.add_col('pier_left', (-X - 0.3, -pw, -Y, Y, 0, ztop))
    rec.add_col('pier_right', (pw, X + 0.3, -Y, Y, 0, ztop))
    for sx, nm in ((-1, 'wall_left'), (1, 'wall_right')):
        a, b = sorted((sx * X, sx * (X + 4.5)))
        rec.add_col(nm, (a, b, -0.75, 0.75, 0, 6.5))
    rec.add_walk('passage', (-pw, pw, -Y, Y), 0.0)
    rec.emp['passage'] = ((0, 0, 0), 0.0)
    rec.info['note'] = 'Durchfahrt 3,3 m breit, 4,45 m hoch, entlang Y; Feldseite = +Y'
    return rec


def wall_segment(mb, xa, xb, rng):
    a, b = sorted((xa, xb))
    T, H = 0.75, 6.2
    abox(mb, (a, b, -T, T, -0.3, H), 'tower', 2, ('+z',))
    abox(mb, (a, b, -T, T - 0.5, H, H + 0.05), 'concrete', 3, ('-z',))
    n = max(2, int((b - a) / 1.2))
    for i in range(n):
        x = a + (b - a) * (i + 0.5) / n
        abox(mb, (x - 0.33, x + 0.33, T - 0.5, T, H, H + 0.9), 'tower', 3, ('-z',))
    abox(mb, (a, b, T - 0.5, T, H, H + 0.35), 'tower', 3, ('-z',))
    # Steinlagen-Andeutung
    for z in (1.6, 3.4):
        abox(mb, (a, b, T, T + 0.04, z, z + 0.12), 'tower_dark', 3, ('-y', '-z'))
    for i in range(2):
        x = a + (b - a) * (i + 0.5) / 2 + rng.uniform(-0.3, 0.3)
        quad(mb, [(x - 0.07, T + 0.01, 3.8), (x + 0.07, T + 0.01, 3.8), (x + 0.07, T + 0.01, 4.6),
                  (x - 0.07, T + 0.01, 4.6)], 'black', 3, inside=(x, 0, 4))


def wall_8m():
    rec = Rec('oldtown_wall_8m', 'landmark', 1200)
    wall_segment(rec.mb, -4, 4, random.Random(4))
    rec.add_col('wall', (-4, 4, -0.75, 0.75, 0, 6.5))
    rec.add_walk('wall_walk', (-4, 4, -0.75, 0.25), 6.2)
    rec.emp['end_left'] = ((-4, 0, 0), 0.0)
    rec.emp['end_right'] = ((4, 0, 0), 0.0)
    rec.info['note'] = 'Mauerstueck 8 m, Feldseite +Y (Zinnen), Wehrgang auf 6,2 m'
    return rec


def chapel():
    rec = Rec('oldtown_chapel', 'landmark', LANDMARK_BUDGET)
    mb = rec.mb
    rng = random.Random(12)
    X, Y0, Y1, H = 3.0, -5.0, 5.0, 5.2
    wc = ('white', 4)
    abox(mb, (-X - 0.1, X + 0.1, Y0 - 0.1, Y1 + 0.1, -0.4, 0.3), 'concrete', 3, ('-z',))
    abox(mb, (-X, X, Y0, Y1, 0.3, H), *wc, ('+z', '-z'))
    # Eckquader
    for sx in (-1, 1):
        for yy in (Y0, Y1):
            for i in range(6):
                ww = 0.55 if i % 2 == 0 else 0.35
                cbox(mb, (sx * (X - ww / 2 + 0.03), yy + (0.03 if yy > 0 else -0.03), 0.65 + i * 0.75),
                     (ww, 0.08, 0.66), 'tower', 3, skip=('-z',))
    # Apsis (halbes Achteck)
    ra = 2.4
    angs = [math.pi + math.pi * i / 4 for i in range(5)]
    pts = [Vector((math.cos(a) * ra, Y0 + math.sin(a) * ra, 0)) for a in angs]
    for a, b in zip(pts, pts[1:]):
        prism(mb, [a + Z * 0.0, b, b + Z * (H - 0.6), a + Z * (H - 0.6)], (Vector((0, Y0, 0)) - (a + b) / 2) * 0.12,
              *wc)
    apex = Vector((0, Y0, H - 0.6 + 2.6))
    for a, b in zip(pts, pts[1:]):
        aa = a + (a - Vector((0, Y0, 0))) * 0.15 + Z * (H - 0.75)
        bb = b + (b - Vector((0, Y0, 0))) * 0.15 + Z * (H - 0.75)
        quad(mb, [aa, bb, apex], 'roof', 2, inside=(0, Y0, H - 1.5))
    # Steildach (Langhaus)
    spec = {'w': 2 * X, 'd': Y1 - Y0, 'roof': ('roof', 2), '_cy': 0.0}
    R = roof(mb, rng, spec, Y0, Y1, 2 * X, H, 'y', 0.0, 57, 1, wc)
    zr = R['zr']
    # Portal: Rundbogen-Gewaende + Tuer
    Ff = Fac((-X, Y1, 0), (1, 0, 0), (0, 1, 0))
    for d, col, sh in ((0.0, 'concrete', 5),):
        Ff.slab(mb, X - 1.05, X - 0.75, 0.3, 2.6, 0, 0.12, col, sh)
        Ff.slab(mb, X + 0.75, X + 1.05, 0.3, 2.6, 0, 0.12, col, sh)
        for i in range(7):
            a = math.pi * (i + 0.5) / 7
            p = Ff.p(X - math.cos(a) * 0.9, 2.6 + math.sin(a) * 0.9, 0.06)
            cbox(mb, p, (0.3, 0.12, 0.3), col, sh)
    Ff.flat_quad(mb, X - 0.75, X + 0.75, 0.3, 2.6, 0.02, 'wood', 2)
    for i in range(5):
        a0, a1 = math.pi * i / 5, math.pi * (i + 1) / 5
        quad(mb, [Ff.p(X, 2.6, 0.02), Ff.p(X - math.cos(a0) * 0.75, 2.6 + math.sin(a0) * 0.75, 0.02),
                  Ff.p(X - math.cos(a1) * 0.75, 2.6 + math.sin(a1) * 0.75, 0.02)], 'wood', 2,
             inside=Ff.p(X, 2.8, -0.1))
    abox(mb, (-1.4, 1.4, Y1, Y1 + 0.5, 0, 0.3), 'concrete', 4, ('-z',))
    abox(mb, (-1.6, 1.6, Y1 + 0.5, Y1 + 0.95, 0, 0.15), 'concrete', 3, ('-z',))
    # Rundfenster im Giebel (rein geometrisch)
    c = Ff.p(X, H + 1.6, 0.0)
    ring_o = [c + Vector((math.cos(a) * 0.75, 0, math.sin(a) * 0.75)) for a in [i * math.pi / 4 for i in range(8)]]
    tube(mb, [c, c + Vector((0, 0.12, 0))], [0.75, 0.75], 8, 'concrete', 5, cap=False)
    quad(mb, [p + Vector((0, 0.06, 0)) for p in ring_o], 'glass_dark', 3, inside=c - Vector((0, 0.2, 0)))
    for a in (0, math.pi / 2):
        beam(mb, c + Vector((math.cos(a) * 0.7, 0.09, math.sin(a) * 0.7)),
             c - Vector((math.cos(a) * 0.7, -0.09, math.sin(a) * 0.7)), 0.06, 0.06, 'concrete', 5, x_hint=(0, 1, 0))
    # Hohe Rundbogenfenster an den Seiten
    for sgn in (-1, 1):
        Fs = Fac((X, Y1, 0), (0, -1, 0), (1, 0, 0)) if sgn > 0 else Fac((-X, Y0, 0), (0, 1, 0), (-1, 0, 0))
        for i in range(3):
            s = 1.8 + i * 3.2
            Fs.slab(mb, s - 0.55, s + 0.55, 1.4, 3.8, 0, 0.05, 'concrete', 5)
            Fs.flat_quad(mb, s - 0.42, s + 0.42, 1.5, 3.55, 0.06, 'glass_dark', 3)
            pyramid(mb, Fs.p(s, 3.55, 0.03), 0.0001, 0.0001, 'concrete', 5) if False else None
            quad(mb, [Fs.p(s - 0.42, 3.55, 0.06), Fs.p(s + 0.42, 3.55, 0.06), Fs.p(s, 3.95, 0.06)], 'glass_dark',
                 3, inside=Fs.p(s, 3.6, -0.1))
            Fs.slab(mb, s - 0.65, s + 0.65, 1.28, 1.4, 0, 0.14, 'concrete', 4)
    # Dachreiter mit Glocke (ohne Symbole), Turmhelm mit Kugel
    ty = Y1 - 1.6
    zb = zr - 0.6
    cbox(mb, (0, ty, zb + 0.5), (1.3, 1.3, 1.2), 'cream', 5)
    for sx in (-1, 1):
        for sy in (-1, 1):
            cbox(mb, (sx * 0.55, ty + sy * 0.55, zb + 1.75), (0.18, 0.18, 1.3), 'wood_dark', 2)
    cbox(mb, (0, ty, zb + 1.15), (1.35, 1.35, 0.1), 'wood_dark', 2)
    tube(mb, [(0, ty, zb + 2.15), (0, ty, zb + 1.85), (0, ty, zb + 1.5), (0, ty, zb + 1.4)],
         [0.12, 0.25, 0.36, 0.38], 8, 'copper', 3, cap=True, cap_start=True)
    pyramid(mb, (0, ty, zb + 2.4), 1.0, 3.2, 'navy', 3, sides=8, rot=math.pi / 8, base=True)
    cbox(mb, (0, ty, zb + 2.43), (1.45, 1.45, 0.08), 'wood_dark', 2)
    blob(mb, (0, ty, zb + 5.7), 0.16, 'gold', 3)
    tube(mb, [(0, ty, zb + 5.55), (0, ty, zb + 6.3)], [0.03, 0.02], 4, 'gold', 3, cap=False)
    # Blumen-Beete vorn
    for sx in (-1, 1):
        abox(mb, (sx * 2.1 - 0.5, sx * 2.1 + 0.5, Y1 + 0.1, Y1 + 0.6, 0, 0.35), 'concrete', 4, ('-z',))
        for i in range(3):
            octa(mb, (sx * 2.1 - 0.3 + i * 0.3, Y1 + 0.35, 0.5), (0.13, 0.13, 0.15), 'leaf', 3, rot=i)
            octa(mb, (sx * 2.1 - 0.3 + i * 0.3, Y1 + 0.35, 0.68), 0.07, ['pink', 'white', 'purple'][i], 3)
    rec.add_col('nave', (-X - 0.1, X + 0.1, Y0, Y1 + 0.95, 0, H))
    rec.add_col('apse', (-ra, ra, Y0 - ra, Y0, 0, H))
    rec.emp['door'] = ((0, Y1 + 1.3, 0), 0.0)
    rec.emp['bell'] = ((0, ty, zb + 1.8), 0.0)
    rec.info['note'] = 'Kleine Kapelle, schlicht: keine religioesen Symbole (Dachreiter mit Kugelknauf)'
    return rec


def stairs_flight(mb, start, d, wdir, width, n, run, rise, z0, col='concrete', s=4):
    """n Stufen ab start (Vorderkante der ersten Stufe), Laufrichtung d, Breite entlang wdir."""
    start, d, wdir = Vector(start), Vector(d), Vector(wdir)
    for i in range(n):
        a = start + d * (run * i)
        zt = z0 + rise * (i + 1)
        c = a + d * run / 2 + wdir * width / 2
        M = Matrix((wdir, d, Z)).transposed().to_4x4()
        M.translation = Vector((c.x, c.y, 0))
        abox(mb, (-width / 2, width / 2, -run / 2, run / 2, zt - rise - 0.12, zt), col, s, (), M)


def townhall():
    rec = Rec('oldtown_townhall', 'landmark', LANDMARK_BUDGET)
    mb = rec.mb
    rng = random.Random(21)
    W, D = 12.0, 9.0
    x0, x1, y0, y1 = -W / 2, W / 2, -D / 2, D / 2
    HG_, HU_ = 3.75, 3.5
    t = 0.3
    st = ('tower', 3)
    pc = ('ochre', 5)
    tm = ('wood_dark', 2)
    # Turm-Masse
    TX0, TX1, TY0, TY1 = x1, x1 + 4.2, -2.6, 1.6
    T = 0.4
    ix0, ix1, iy0, iy1 = TX0 + T, TX1 - T, TY0 + T, TY1 - T
    FW = 0.9
    RISE = 1.25
    ZT = 15.0
    # Tuerfenster zwischen Halle und Turm (unten an c0, oben an c3)
    d0 = (iy0 + 0.05, iy0 + FW + 0.15)
    d3 = (iy1 - FW - 0.15, iy1 - 0.05)
    # ---- Erdgeschoss: Laubengang vorne, Waende sonst
    abox(mb, (x0 - 0.05, x1 + 0.05, y0 - 0.05, y1 + 0.05, -0.4, 0.05), 'concrete', 2, ('-z', '+z'))
    quad(mb, [(x0, y0, 0.03), (x1, y0, 0.03), (x1, y1, 0.03), (x0, y1, 0.03)], 'concrete', 4, inside=(0, 0, -1))
    abox(mb, (x0, x1, y0, y0 + t, 0, HG_), *st, ('-z', '+z'))
    abox(mb, (x0, x0 + t, y0 + t, y1 - 1.2, 0, HG_), *st, ('-z', '+z'))
    # rechte Wand mit Tuer zum Turm (unten)
    abox(mb, (x1 - t, x1, y0 + t, d0[0], 0, HG_), *st, ('-z', '+z'))
    abox(mb, (x1 - t, x1, d0[1], y1 - 1.2, 0, HG_), *st, ('-z', '+z'))
    abox(mb, (x1 - t, x1, d0[0], d0[1], 2.3, HG_), *st, ('+z',))
    # Lauben-Pfeiler (Rueckwand der Laube offen = Halle offen zur Laube)
    pill = [x0 + 0.35, -3.0, 0.0, 3.0, x1 - 0.35]
    for i, px in enumerate(pill):
        abox(mb, (px - 0.35, px + 0.35, y1 - 0.7, y1, 0, HG_ - 0.6), 'concrete', 4, ('-z',))
        abox(mb, (px - 0.45, px + 0.45, y1 - 0.8, y1 + 0.1, HG_ - 0.75, HG_ - 0.6), 'concrete', 5, ())
    abox(mb, (x0, x1, y1 - 0.75, y1 + 0.05, HG_ - 0.6, HG_), 'concrete', 5, ('+z',))
    for a, b in zip(pill, pill[1:]):
        sp = (b - 0.35) - (a + 0.35)
        arch_strips(mb, a + 0.35, b - 0.35, HG_ - 0.6 - sp / 2, HG_ - 0.6, y1 - 0.7, y1, 'concrete', 3, 5)
    abox(mb, (x0, x0 + t, y1 - 1.2, y1 - 0.7, 0, HG_), *st, ('-z',))
    abox(mb, (x1 - t, x1, y1 - 1.2, y1 - 0.7, 0, HG_), *st, ('-z',))
    # Decke/Boden OG
    abox(mb, (x0, x1, y0, y1 + 0.4, HG_ - 0.02, HG_ + 0.12), 'wood', 2, ())
    # Fenster EG Seiten/Hinten (aussen)
    Fb = Fac((x1, y0, 0), (-1, 0, 0), (0, -1, 0))
    for s in (2.0, 6.0, 10.0):
        window(mb, Fb, s, 1.2, 0.9, 1.4, rng, arch=True)
    Fl = Fac((x0, y0, 0), (0, 1, 0), (-1, 0, 0))
    for s in (2.0, 5.0):
        window(mb, Fl, s, 1.2, 0.9, 1.4, rng, arch=True, shutter=('green', 2))
    # ---- Obergeschoss (hohl, Fachwerk, vorkragend 0.4)
    z0, z1 = HG_ + 0.12, HG_ + 0.12 + HU_
    yf = y1 + 0.4
    abox(mb, (x0, x1, yf - t, yf, z0, z1), *pc, ('-z', '+z'))
    abox(mb, (x0, x1, y0, y0 + t, z0, z1), *pc, ('-z', '+z'))
    abox(mb, (x0, x0 + t, y0 + t, yf - t, z0, z1), *pc, ('-z', '+z'))
    abox(mb, (x1 - t, x1, y0 + t, d3[0], z0, z1), *pc, ('-z', '+z'))
    abox(mb, (x1 - t, x1, d3[1], yf - t, z0, z1), *pc, ('-z', '+z'))
    abox(mb, (x1 - t, x1, d3[0], d3[1], z0 + 2.2, z1), *pc, ('+z',))
    Fo = Fac((x0, yf, 0), (1, 0, 0), (0, 1, 0))
    Fo.slab(mb, -0.02, W + 0.02, z0, z0 + 0.2, 0, 0.08, *tm)
    Fo.slab(mb, 0, W, z1 - 0.18, z1, 0, 0.08, *tm)
    Fo.slab(mb, 0, W, z0 + 0.95, z0 + 1.05, 0, 0.06, *tm)
    for i in range(7):
        s = W * i / 6
        Fo.slab(mb, max(0, s - 0.09), min(W, s + 0.09), z0 + 0.2, z1 - 0.18, 0, 0.07, *tm)
    for i in range(6):
        sa, sb = W * i / 6, W * (i + 1) / 6
        sm = (sa + sb) / 2
        Fo.diag(mb, (sa + 0.12, z0 + 0.22), (sb - 0.12, z0 + 0.93), 0.1, 0, 0.06, *tm)
        Fo.diag(mb, (sb - 0.12, z0 + 0.22), (sa + 0.12, z0 + 0.93), 0.1, 0, 0.06, *tm)
        window(mb, Fo, sm, z0 + 1.2, 1.0, 1.5, rng, shutter=('green', 2) if i % 2 == 0 else None,
               box=(i % 2 == 1), mull=True)
    for i in range(7):
        kx = x0 + W * i / 6
        kx = max(x0 + 0.1, min(x1 - 0.1, kx))
        prism(mb, [(kx - 0.08, y1, z0 - 0.5), (kx - 0.08, y1, z0), (kx - 0.08, yf - 0.02, z0)], (0.16, 0, 0), *tm)
    # Innen OG: Ratstisch mit Baenken
    cbox(mb, (-1.5, 0.0, z0 + 0.75), (4.0, 1.2, 0.08), 'wood', 4)
    for sx in (-3.2, 0.2):
        cbox(mb, (sx, 0.0, z0 + 0.36), (0.12, 1.0, 0.72), 'wood', 2, skip=('-z',))
    for sy in (-1.0, 1.0):
        cbox(mb, (-1.5, sy, z0 + 0.45), (3.6, 0.35, 0.06), 'wood', 3)
    # ---- Dach (First entlang X)
    spec = {'w': W, 'd': D, 'roof': ('roof', 2), '_cy': (y0 + yf) / 2}
    R = roof(mb, rng, spec, x0, x1, yf - y0, z1, 'x', 0.0, 50, 2, pc)
    for i in range(3):
        dormer(mb, R, rng, x0 + 2.5 + i * 3.5, yf - y0, z1, 50, {'plaster': pc, 'roof': ('roof', 2)}, 2)
    chimney(mb, R, x0 + 1.2, -0.6, rng)
    # ---- Turm
    zt = ZT
    sk = ('+z',)
    abox(mb, (TX0, TX1, TY0, TY0 + T, -0.4, zt), *st, sk)
    abox(mb, (TX0, TX1, TY1 - T, TY1, -0.4, zt), *st, sk)
    abox(mb, (TX1 - T, TX1, TY0 + T, TY1 - T, -0.4, zt), *st, sk)
    # Westwand mit zwei echten Tueroeffnungen (unten an Ecke c0, auf Ratssaal-Hoehe an Ecke c3)
    abox(mb, (TX0, TX0 + T, TY0 + T, d0[0], -0.4, zt), *st, sk)
    abox(mb, (TX0, TX0 + T, d0[1], d3[0], -0.4, zt), *st, sk)
    abox(mb, (TX0, TX0 + T, d3[1], TY1 - T, -0.4, zt), *st, sk)
    abox(mb, (TX0, TX0 + T, d0[0], d0[1], 2.3, zt), *st, sk)
    abox(mb, (TX0, TX0 + T, d3[0], d3[1], -0.4, z0), *st, sk)
    abox(mb, (TX0, TX0 + T, d3[0], d3[1], z0 + 2.2, zt), *st, sk)
    quad(mb, [(ix0, iy0, 0.03), (ix1, iy0, 0.03), (ix1, iy1, 0.03), (ix0, iy1, 0.03)], 'concrete', 3,
         inside=(0, 0, -1))
    # Treppe: quadratische Wendel (Laeufe an den Waenden, Podeste in den Ecken)
    corners = [(ix0, iy0), (ix1 - FW, iy0), (ix1 - FW, iy1 - FW), (ix0, iy1 - FW)]
    nfl = int(round(ZT / RISE))
    Lf = (ix1 - ix0) - 2 * FW
    nst = 4
    for k in range(nfl):
        cx_, cy_ = corners[k % 4]
        zc = k * RISE
        if k > 0:
            abox(mb, (cx_, cx_ + FW, cy_, cy_ + FW, zc - 0.15, zc), 'concrete', 3, ())
        if k % 4 == 0:
            st0, dd, wd = (ix0 + FW, iy0), (1, 0, 0), (0, 1, 0)
        elif k % 4 == 1:
            st0, dd, wd = (ix1 - FW, iy0 + FW), (0, 1, 0), (1, 0, 0)
        elif k % 4 == 2:
            st0, dd, wd = (ix1 - FW, iy1 - FW), (-1, 0, 0), (0, 1, 0)
        else:
            st0, dd, wd = (ix0 + FW, iy1 - FW), (0, -1, 0), (-1, 0, 0)
        stairs_flight(mb, (st0[0], st0[1], 0), dd, wd, FW, nst, Lf / nst, RISE / (nst + 1), zc, 'concrete', 4)
        a = Vector(st0)
        rec.add_walk('tower_flight_%02d' % (k + 1),
                     (min(st0[0], st0[0] + dd[0] * Lf + wd[0] * FW), max(st0[0], st0[0] + dd[0] * Lf + wd[0] * FW),
                      min(st0[1], st0[1] + dd[1] * Lf + wd[1] * FW), max(st0[1], st0[1] + dd[1] * Lf + wd[1] * FW)),
                     zc, zc + RISE * nst / (nst + 1), rise=(dd[0], dd[1]))
    # Turmstube: Boden mit Treppenloch am -X-Lauf
    abox(mb, (ix0 + FW, ix1, iy0, iy1, ZT - 0.2, ZT), 'wood', 3, ())
    abox(mb, (ix0, ix0 + FW, iy0, iy0 + FW, ZT - 0.2, ZT), 'wood', 3, ())
    beam(mb, (ix0 + FW + 0.05, iy0 + FW, ZT + 0.95), (ix0 + FW + 0.05, iy1 - 0.1, ZT + 0.95), 0.05, 0.05, 'wood',
         2)
    for yy in (iy0 + FW, (iy0 + iy1) / 2 + 0.4, iy1 - 0.1):
        beam(mb, (ix0 + FW + 0.05, yy, ZT), (ix0 + FW + 0.05, yy, ZT + 0.95), 0.05, 0.05, 'wood', 2)
    # Turmstube aussen: Fachwerk, vorkragend, Fenster ringsum
    zs0, zs1 = ZT, ZT + 2.8
    o = 0.3
    abox(mb, (TX0 - o, TX1 + o, TY0 - o, TY1 + o, zt - 0.12, zt + 0.05), 'concrete', 5, ())
    n1 = len(mb.f)
    abox(mb, (TX0 - o, TX1 + o, TY0 - o, TY1 + o, zs0 + 0.05, zs1), 'cream', 5, ('+z', '-z'))
    abox(mb, (TX0 - o + 0.2, TX1 + o - 0.2, TY0 - o + 0.2, TY1 + o - 0.2, zs0 + 0.05, zs1), 'cream', 4, ('+z', '-z'))
    for i in range(len(mb.f) - 4, len(mb.f)):
        idx, c_, sm = mb.f[i]
        mb.f[i] = (idx[::-1], c_, sm)
    Lw = TX1 - TX0 + 2 * o
    for (oo, u, n_) in (((TX0 - o, TY1 + o, 0), (1, 0, 0), (0, 1, 0)), ((TX1 + o, TY0 - o, 0), (-1, 0, 0), (0, -1, 0)),
                        ((TX1 + o, TY1 + o, 0), (0, -1, 0), (1, 0, 0)), ((TX0 - o, TY0 - o, 0), (0, 1, 0), (-1, 0, 0))):
        Ft = Fac(oo, u, n_)
        Ft.slab(mb, 0, Lw, zs0 + 0.05, zs0 + 0.22, 0, 0.07, *tm)
        Ft.slab(mb, 0, Lw, zs1 - 0.16, zs1, 0, 0.07, *tm)
        for s in (0.0, Lw / 2, Lw):
            Ft.slab(mb, max(0, s - 0.08), min(Lw, s + 0.08), zs0 + 0.22, zs1 - 0.16, 0, 0.06, *tm)
        for s in (Lw / 4, 3 * Lw / 4):
            window(mb, Ft, s, zs0 + 0.9, 0.8, 1.2, rng, mull=True)
        # Uhr (Zifferblatt ohne Ziffern, vier Stundenmarken, zwei Zeiger)
        cc = Ft.p(Lw / 2, ZT - 1.4, -o + 0.01)   # auf der Steinwand (Ft liegt an der vorkragenden Stube)
        nrm = Ft.n
        tube(mb, [cc, cc + nrm * 0.08], [0.85, 0.85], 12, 'navy', 3, cap=False)
        face = [cc + nrm * 0.085 + Ft.u * math.cos(a) * 0.85 + Z * math.sin(a) * 0.85
                for a in [i * math.pi / 6 for i in range(12)]]
        quad(mb, face, 'navy', 4, inside=cc - nrm * 0.2)
        face = [cc + nrm * 0.09 + Ft.u * math.cos(a) * 0.72 + Z * math.sin(a) * 0.72
                for a in [i * math.pi / 6 for i in range(12)]]
        quad(mb, face, 'cream', 6, inside=cc - nrm * 0.2)
        for a in range(4):
            ang = a * math.pi / 2
            p = cc + nrm * 0.11 + Ft.u * math.cos(ang) * 0.6 + Z * math.sin(ang) * 0.6
            beam(mb, p - (Ft.u * math.cos(ang) + Z * math.sin(ang)) * 0.06,
                 p + (Ft.u * math.cos(ang) + Z * math.sin(ang)) * 0.06, 0.06, 0.02, 'black', 3, x_hint=Ft.u)
        beam(mb, cc + nrm * 0.12, cc + nrm * 0.12 + Z * 0.55, 0.05, 0.02, 'black', 3, x_hint=Ft.u)
        beam(mb, cc + nrm * 0.13, cc + nrm * 0.13 + (Ft.u * 0.3 - Z * 0.1), 0.07, 0.02, 'black', 3, x_hint=Z)
    # Turmhelm: achteckige Spitze mit Kugel
    pyramid(mb, ((TX0 + TX1) / 2, (TY0 + TY1) / 2, zs1 - 0.05), (Lw / 2 + 0.5) * 1.08, 6.5, 'roof', 2, sides=8,
            rot=math.pi / 8, base=True)
    tube(mb, [((TX0 + TX1) / 2, (TY0 + TY1) / 2, zs1 + 6.0), ((TX0 + TX1) / 2, (TY0 + TY1) / 2, zs1 + 7.6)],
         [0.05, 0.03], 4, 'black', 3, cap=False)
    blob(mb, ((TX0 + TX1) / 2, (TY0 + TY1) / 2, zs1 + 6.8), 0.22, 'gold', 3, sub=1)
    # Turm-Fenster (Schlitze) und Eckquader
    for z in (5.0, 8.5, 12.0):
        quad(mb, [(TX1 + 0.01, -0.6, z), (TX1 + 0.01, -0.3, z), (TX1 + 0.01, -0.3, z + 1.0),
                  (TX1 + 0.01, -0.6, z + 1.0)], 'black', 3, inside=(TX1 - 1, -0.45, z))
    for i in range(9):  # Eckquader an der Gassenseite
        ww = 0.6 if i % 2 == 0 else 0.38
        cbox(mb, (TX1 - ww / 2 + 0.03, TY1 + 0.03, 0.6 + i * 1.6), (ww, 0.08, 0.7), 'concrete', 5, skip=('-z',))
    # Freitreppe vor der Laube
    abox(mb, (x0 + 0.4, x1 - 0.4, y1, y1 + 0.45, -0.2, 0.15), 'concrete', 3, ('-z',))
    # ---- Kollision (Waende, Pfeiler, Turmwaende mit Tuerluecken)
    rec.add_col('hall_back', (x0, x1, y0, y0 + t, 0, HG_))
    rec.add_col('hall_left', (x0, x0 + t, y0, y1 - 0.7, 0, HG_))
    rec.add_col('hall_right_a', (x1 - t, x1, y0, d0[0], 0, HG_))
    rec.add_col('hall_right_b', (x1 - t, x1, d0[1], y1 - 0.7, 0, HG_))
    for i, px in enumerate(pill):
        rec.add_col('pillar_%d' % (i + 1), (px - 0.35, px + 0.35, y1 - 0.7, y1, 0, HG_ - 0.6))
    rec.add_col('tower_back', (TX0, TX1, TY0, TY0 + T, 0, ZT))
    rec.add_col('tower_front', (TX0, TX1, TY1 - T, TY1, 0, ZT))
    rec.add_col('tower_east', (TX1 - T, TX1, TY0, TY1, 0, ZT))
    rec.add_col('tower_west_a', (TX0, TX0 + T, TY0, d0[0], 0, ZT))
    rec.add_col('tower_west_b', (TX0, TX0 + T, d0[1], TY1, 0, ZT))
    rec.add_walk('hall_floor', (x0 + t, x1 - t, y0 + t, y1 + 0.45), 0.03)
    rec.add_walk('council_floor', (x0 + t, x1 - t, y0 + t, yf - t), z0)
    rec.add_walk('tower_room', (ix0 + FW, ix1, iy0, iy1), ZT)
    for k in range(1, nfl + 1):
        cx_, cy_ = corners[k % 4]
        rec.add_walk('tower_landing_%02d' % k, (cx_, cx_ + FW, cy_, cy_ + FW), k * RISE)
    rec.emp['entrance'] = ((0, y1 + 1.0, 0), 0.0)
    rec.emp['tower_room'] = (((ix0 + ix1) / 2 + 0.4, (iy0 + iy1) / 2, ZT), 0.0)
    rec.emp['clock_front'] = (((TX0 + TX1) / 2, TY1 + 0.42, ZT - 1.4), 0.0)
    rec.info['note'] = ('Begehbar: Laube/Halle (z 0) -> Tuer in der Turmwand -> Wendeltreppe (12 Laeufe a 1,25 m)'
                        ' -> Ratssaal-Tuer auf Podest 3 (z 3,75) -> Turmstube (z 15)')
    return rec


def stall(kind):
    rec = Rec('oldtown_stall_' + kind, 'landmark', 1800)
    mb = rng_mb = rec.mb
    rng = random.Random(len(kind) * 7)
    W, Dp = 2.6, 1.4
    sc = {'fruit': ('stripe_red', 'stripe_white'), 'wood': ('tarp_green', 'cream'),
          'cloth': ('container_blue', 'cream')}[kind]
    for sx in (-1, 1):
        for sy in (-1, 1):
            h = 2.4 if sy > 0 else 2.1
            abox(mb, (sx * W / 2 - 0.05, sx * W / 2 + 0.05, sy * Dp / 2 - 0.05, sy * Dp / 2 + 0.05, 0, h),
                 'wood', 2, ('-z',))
    abox(mb, (-W / 2, W / 2, -Dp / 2 + 0.1, Dp / 2 - 0.1, 0.85, 0.95), 'wood_light', 3)
    abox(mb, (-W / 2, W / 2, Dp / 2 - 0.15, Dp / 2 - 0.1, 0.1, 0.85), 'wood', 3)
    # gestreifte Markise (vorne hoeher, Kante haengt)
    n = 8
    for i in range(n):
        xa, xb = -W / 2 - 0.15 + (W + 0.3) * i / n, -W / 2 - 0.15 + (W + 0.3) * (i + 1) / n
        col = sc[i % 2]
        cn, cs = (col, 3) if KK.PAL.has_family(col) is False else (col, 5)
        prism(mb, [(xa, Dp / 2 + 0.35, 2.35), (xb, Dp / 2 + 0.35, 2.35), (xb, -Dp / 2 - 0.15, 2.15),
                   (xa, -Dp / 2 - 0.15, 2.15)], (0, 0, 0.04), cn, cs)
        prism(mb, [(xa, Dp / 2 + 0.35, 2.35), (xb, Dp / 2 + 0.35, 2.35), (xb, Dp / 2 + 0.38, 2.1),
                   (xa, Dp / 2 + 0.38, 2.1)], (0, 0.03, 0), cn, cs)
    if kind == 'fruit':
        for i in range(3):
            x = -0.85 + i * 0.85
            abox(mb, (x - 0.38, x + 0.38, -0.25, 0.35, 0.95, 1.1), 'wood_light', 4)
            fc = ['red', 'signal', 'leaf'][i]
            for k in range(6):
                octa(mb, (x - 0.24 + (k % 3) * 0.24, -0.1 + (k // 3) * 0.25, 1.16), 0.09, fc, 3 if fc != 'signal'
                     else 4, rot=k)
        for i in range(2):
            abox(mb, (-1.0 + i * 1.2, -0.4 + i * 1.2, Dp / 2 + 0.05, Dp / 2 + 0.5, 0, 0.35), 'wood_light', 3)
    elif kind == 'wood':
        for i in range(5):  # Holzloeffel, Schalen, Brettchen
            x = -1.0 + i * 0.5
            abox(mb, (x - 0.18, x + 0.18, -0.3, 0.2, 0.95, 0.99), 'wood_light', 5)
            tube(mb, [(x, 0.0, 0.99), (x, 0.0, 1.06)], [0.15, 0.17], 6, 'wood', 4, cap=False, cap_start=False)
        for i in range(4):
            beam(mb, (-1.0 + i * 0.6, -Dp / 2 + 0.08, 1.9), (-1.0 + i * 0.6, -Dp / 2 + 0.08, 1.4), 0.05, 0.02,
                 'wood_light', 4)
        woodpile(mb, -W / 2 + 0.1, -0.3, 2, rng, y0=Dp / 2 + 0.05, depth=0.45, roof_=False)
    else:
        cols = [('coral', 3), ('turq', 3), ('signal', 4), ('purple', 3), ('cream', 5), ('navy', 4)]
        for i in range(6):
            cn, cs = cols[i]
            tube(mb, [(-1.1 + i * 0.44, -0.35, 1.05), (-1.1 + i * 0.44, 0.35, 1.05)], [0.1, 0.1], 6, cn, cs,
                 cap=True, cap_start=True)
        beam(mb, (-W / 2, -Dp / 2 + 0.05, 1.95), (W / 2, -Dp / 2 + 0.05, 1.95), 0.03, 0.03, 'wood', 2,
             x_hint=(0, 1, 0))
        for i in range(4):
            cn, cs = cols[i + 1]
            abox(mb, (-1.0 + i * 0.6, -0.7 + i * 0.6, -Dp / 2 + 0.03, -Dp / 2 + 0.06, 1.0, 1.93), cn, cs)
    rec.add_col('stall', (-W / 2 - 0.05, W / 2 + 0.05, -Dp / 2 - 0.05, Dp / 2 - 0.1, 0, 2.4))
    rec.emp['vendor'] = ((0, -Dp / 2 + 0.3, 0), math.pi)
    rec.emp['customer'] = ((0, Dp / 2 + 0.7, 0), 0.0)
    rec.info['note'] = 'Marktstand; Kunde steht auf +Y-Seite'
    return rec


def tavern(open_door):
    for d in (2, 1, 0):
        rec = build_house(TAVERN, open_door, d)
        if rec.mb.tris <= HOUSE_BUDGET:
            break
    return rec


# ================================================================== Fern-Modelle fuer Wahrzeichen

def far_simple(name, boxes, roofs, budget=FAR_BUDGET):
    rec = Rec(name, 'far', budget)
    for b, col, s in boxes:
        abox(rec.mb, b, col, s, ('-z',))
    for kind, args in roofs:
        if kind == 'pyr':
            pyramid(rec.mb, *args, base=False)
        elif kind == 'gable':
            (x0, x1, y0, y1, ze, zr, axis, col, s) = args
            if axis == 'x':
                ym = (y0 + y1) / 2
                prism(rec.mb, [(x0, y0, ze), (x0, y1, ze), (x0, ym, zr)], (x1 - x0, 0, 0), col, s)
            else:
                xm = (x0 + x1) / 2
                prism(rec.mb, [(x0, y0, ze), (x1, y0, ze), (xm, y0, zr)], (0, y1 - y0, 0), col, s)
    return rec


def landmark_fars():
    out = []
    out.append(far_simple('oldtown_townhall_far',
                          [((-6, 6, -4.5, 4.9, -0.3, 7.4), 'ochre', 5), ((6, 10.2, -2.6, 1.6, -0.3, 17.8), 'tower', 3)],
                          [('gable', (-6.3, 6.3, -4.9, 5.3, 7.4, 12.2, 'x', 'roof', 2)),
                           ('pyr', ((8.1, -0.5, 17.7), 3.7, 6.5, 'roof', 2, 8, math.pi / 8))]))
    out.append(far_simple('oldtown_gate_far',
                          [((-3.2, 3.2, -3.0, 3.0, -0.3, 12.9), 'tower', 3), ((-7.7, -3.2, -0.75, 0.75, -0.3, 6.9), 'tower', 2),
                           ((3.2, 7.7, -0.75, 0.75, -0.3, 6.9), 'tower', 2)],
                          [('pyr', ((0, 0, 12.8), 5.8, 5.2, 'roof', 2, 4, math.pi / 4))]))
    out.append(far_simple('oldtown_chapel_far',
                          [((-3, 3, -5, 5, -0.3, 5.2), 'white', 4), ((-1.7, 1.7, -7.4, -5, -0.3, 4.6), 'white', 4)],
                          [('gable', (-3.3, 3.3, -5.3, 5.3, 5.2, 9.8, 'y', 'roof', 2)),
                           ('pyr', ((0, 3.4, 9.6), 0.9, 4.5, 'navy', 3, 8, 0.0))]))
    out.append(far_simple('oldtown_fountain_far',
                          [((-2.2, 2.2, -2.2, 2.2, 0, 0.75), 'tower', 3), ((-0.3, 0.3, -0.3, 0.3, 0.75, 2.4), 'tower', 3)],
                          [('pyr', ((0, 0, 2.4), 0.9, 0.7, 'gold', 3, 6, 0.0))]))
    return out


# ================================================================== Export + Manifest

def make_objects(rec):
    """Erzeugt Mesh-Objekt, Root-Empty, Empties und col_-Boxen. Gibt (root, alle Objekte, mesh) zurueck."""
    mesh_obj = KK.build(rec.mb, rec.name + '_geo')
    root = bpy.data.objects.new(rec.name, None)
    root.empty_display_type = 'PLAIN_AXES'
    bpy.context.scene.collection.objects.link(root)
    objs = [root, mesh_obj]
    mesh_obj.parent = root
    for nm, (loc, yaw) in rec.emp.items():
        e = bpy.data.objects.new(nm, None)
        e.empty_display_type = 'PLAIN_AXES'
        e.empty_display_size = 0.2
        e.location = loc
        e.rotation_euler = (0, 0, yaw)
        bpy.context.scene.collection.objects.link(e)
        e.parent = root
        objs.append(e)
    for (nm, cx, cy, cz, hx, hy, hz, yaw) in rec.col:
        e = bpy.data.objects.new(nm, None)
        e.empty_display_type = 'CUBE'
        e.empty_display_size = 1.0
        e.location = (cx, cy, cz)
        e.rotation_euler = (0, 0, yaw)
        e.scale = (hx, hy, hz)
        bpy.context.scene.collection.objects.link(e)
        e.parent = root
        objs.append(e)
    return root, objs, mesh_obj


def godot_col(c):
    nm, cx, cy, cz, hx, hy, hz, yaw = c
    return {'name': nm, 'center': [round(cx, 3), round(cz, 3), round(-cy, 3)], 'half': [round(hx, 3), round(hz, 3),
                                                                                        round(hy, 3)],
            'yaw': round(yaw, 4), 'wallbox': [round(cx, 3), round(-cy, 3), round(hx, 3), round(hy, 3), round(yaw, 4)]}


def run(out_dir, prev_dir, do_export=True, do_preview=True):
    KK.clear_scene()
    recs = []
    for spec in HOUSES + SANITIZED:
        recs.append(house_fit(spec, False))
        recs.append(house_fit(spec, True))
        recs.append(build_house(spec, False, 0, far=True))
    recs.append(tavern(False))
    recs.append(tavern(True))
    recs.append(build_house(TAVERN, False, 0, far=True))
    recs += [fountain(), townhall(), gate(), wall_8m(), chapel(), stall('fruit'), stall('wood'), stall('cloth')]
    recs += landmark_fars()
    # Gassen
    recs.append(lane_piece('lane_straight_2m', 'straight', 2.0, seed=1))
    recs.append(lane_piece('lane_straight_4m', 'straight', 4.0, seed=2))
    for deg in (15, 30, 45):
        L = CURVE_R * math.radians(deg)
        recs.append(lane_piece('lane_curve_%d_l' % deg, 'curve', L, 1, seed=deg))
        recs.append(lane_piece('lane_curve_%d_r' % deg, 'curve', L, -1, seed=deg + 1))
    recs.append(lane_piece('lane_slope_4m_4pct', 'straight', 4.0, rise=0.16, seed=5))
    recs.append(lane_piece('lane_slope_4m_8pct', 'straight', 4.0, rise=0.32, seed=6))
    recs.append(lane_stairs())
    recs.append(plaza('plaza_2x2', 2.0, 3, seed=4))
    recs.append(plaza('plaza_4x4', 4.0, 6, seed=5))
    recs.append(plaza('plaza_4x4_fan', 4.0, 7, mode='fan', seed=6))
    recs.append(plaza('gutter_2m', 2.0, 3, gutter=True, seed=7))
    recs.append(plaza('gutter_drain_2m', 2.0, 3, gutter=True, drain=True, seed=8))
    # Kleinkram
    recs += [prop_barrel(), prop_crate(), prop_cart(), prop_clothesline(4), prop_clothesline(6),
             prop_lantern_wall(), prop_lantern_post(), prop_cat(False), prop_cat(True), prop_cat_sill(),
             prop_flower_tub(), prop_planter_stone(), prop_woodpile(False), prop_woodpile(True), prop_bench_wood()]

    manifest = {'generated_by': 'scripts/blender/oldtown_kit.py', 'license': 'CC0',
                'coords': 'Blender Z-up (x, y, z) fuer Masse/Empties; "col" und "walk" in Godot-Koordinaten',
                'col_convention': ('Empty col_<name>: position = Quadermitte, scale = halbe Ausdehnung, nur '
                                   'rotation.y; manifest "col[].wallbox" = [cx, cz, hx, hz, yaw] in Godot-Koordinaten '
                                   'fuer WallBoxes.add()'),
                'models': {}}
    over = []
    meshes = {}
    os.makedirs(out_dir, exist_ok=True)
    for rec in recs:
        root, objs, mo = make_objects(rec)
        r = KK.report([mo], rec.budget)
        if not r['ok']:
            over.append((rec.name, r['tris'], rec.budget))
        entry = {'tris': r['tris'], 'budget': rec.budget, 'group': rec.group, 'size_xyz': r['size_xyz'],
                 'min_xyz': r['min_xyz'], 'max_xyz': r['max_xyz'],
                 'empties': {k: [round(v, 3) for v in loc] + ([round(math.degrees(yaw), 2)] if yaw else [])
                             for k, (loc, yaw) in rec.emp.items()},
                 'col': [godot_col(c) for c in rec.col], 'walk': rec.walk, 'actions': []}
        entry.update(rec.info)
        manifest['models'][rec.name] = entry
        if do_export:
            path = os.path.join(out_dir, rec.name + '.glb')
            KK.export(objs, path, animations=False)
        print('MODEL', rec.name, r['tris'], '/', rec.budget, r['size_xyz'])
        meshes[rec.name] = mo.data
        mo.data.use_fake_user = True
        for o in objs:
            bpy.data.objects.remove(o, do_unlink=True)
    if do_export:
        with open(os.path.join(out_dir, 'manifest.json'), 'w', encoding='utf-8') as fh:
            json.dump(manifest, fh, indent=1, ensure_ascii=False)
    print('OVER_BUDGET', over)
    if do_preview:
        import oldtown_preview as OP
        importlib.reload(OP)
        OP.render_all(meshes, manifest, prev_dir)
    return manifest, over


if __name__ == '__main__' and '--' in sys.argv:
    _args = sys.argv[sys.argv.index('--') + 1:]
    _pos = [a for a in _args if a not in ('noexport', 'nopreview')]
    _out = os.path.abspath(_pos[0]) if _pos else os.path.abspath('assets/models/oldtown')
    _prev = os.path.abspath(_pos[1]) if len(_pos) > 1 else os.path.abspath('docs/art')
    run(_out, _prev, 'noexport' not in _args, 'nopreview' not in _args)
    print('DONE')
