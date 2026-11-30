"""KAHLSCHLAG – Feierabend-Fabriken: Werksbrauerei und Schnapsbrennerei (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/factory.py -- [noexport] [nopreview]
Erzeugt assets/models/buildings/factory/brewery.glb, .../distillery.glb und docs/art/preview_factory.png.

Konventionen: Meter, Blender Z-up (glTF-Export Y-up), Front = +Y, Ursprung = Mitte der Grundflaeche
unten (z = 0 = Unterkante Bodenplatte). Eine gemeinsame 256x256-Palette (`build_palette`).

brewery   12 x 8 m (3 x 2 Zellen im 4-m-Raster), x in [-6, 6], y in [-4, 4].
          Bodenplatte z 0..0.12, Laderampe vorne rechts Oberkante z = 1.1.
          Bones: root, stirrer (Antriebsrad des Ruehrwerks, dreht um Welt-Z), conveyor (Flaschen
          ruecken pro Takt eine Teilung 0.3 m nach +Y, zwei Takte pro Loop), capper (Verschliesser-
          Stempel, faehrt in jeder Taktpause herunter), fire (Glut im Feuerloch, flackert).
          Actions: working (48 Frames, nahtloser Loop), idle (Stillstand, Glut klein).
          Empties: steam_1 (Brueden-Schlot), steam_2 (Ziegelschornstein), steam_3 (offenes Mannloch),
          in_water (Wasser-Flansch links), in_grain (Silo-Fuellkupplung rechts),
          in_wood (Holz-Einwurfklappe links, Kessel ist holzbefeuert), out_crates (Rampenvorderkante).
distillery 8 x 8 m (2 x 2 Zellen), x, y in [-4, 4]. Bodenplatte z 0..0.1.
          Bones: root, helmet (Brennhelm pulsiert/wackelt), gauge (Manometer-Zeiger, dreht um Welt-Y),
          drip (Tropfen am Auslauf faellt), fire (Glut).
          Actions: working (48 Frames, Loop), idle.
          Empties: steam_1 (Schornstein), steam_2 (Kuehlfass), steam_3 (Entlueftung Brennblase),
          in_fruit (Obst-Einwurfklappe links), out_bottles (Vorderkante vor dem Abfuelltisch).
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

OUT_DIR = os.path.join(ROOT, 'assets', 'models', 'buildings', 'factory')
PREV_PATH = os.path.join(ROOT, 'docs', 'art', 'preview_factory.png')
TMP = os.path.join(ROOT, 'build', 'tmp_factory')
BUDGET = 4000
LOOP = 48


# ------------------------------------------------------------------ Helfer

def lathe(mb, M, prof, sides, cells, phase=0.0):
    """Drehkoerper um die lokale Z-Achse der Matrix M (oder Mittelpunkt-Tupel).
    prof: [(r, z), ...] als Umriss so durchlaufen, dass das Material rechts liegt (aussen hoch,
    oben nach innen, innen runter). r == 0 -> Polpunkt (Faecher). cells: Liste je Segment oder Zelle."""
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
    for i in range(len(prof) - 1):
        cell = cells[i] if isinstance(cells, list) else cells
        a, b = rings[i], rings[i + 1]
        for k in range(sides):
            k2 = (k + 1) % sides
            if len(a) == 1:
                idx = [a[0], b[k2], b[k]]
            elif len(b) == 1:
                idx = [a[k], a[k2], b[0]]
            else:
                idx = [a[k], a[k2], b[k2], b[k]]
            mb.f.append((idx, cell, False))
    return rings


def beam(mb, a, b, w, d, name, base=3, x_hint=(1, 0, 0)):
    a, b = Vector(a), Vector(b)
    Mx = K.frame_matrix((a + b) / 2, b - a, x_hint)
    KK.box_m(mb, Mx, (w, (b - a).length, d), name, base, bevel=0)


def prism(mb, poly, ext, name, base=3):
    poly = [Vector(p) for p in poly]
    ext = Vector(ext)
    a = [mb.vert(p) for p in poly]
    b = [mb.vert(p + ext) for p in poly]
    c = sum(poly, Vector()) / len(poly) + ext / 2
    fn = flat(name, base)

    def emit(idx):
        mb.face(idx, (0, 0), False, inside=c)
        mb.f[-1] = (mb.f[-1][0], fn(mb.normal(mb.f[-1][0])), False)
    emit(a)
    emit(b)
    for i in range(len(a)):
        j = (i + 1) % len(a)
        emit([a[i], a[j], b[j], b[i]])


def pipe(mb, pts, r, name='steel', base=3, sides=6, cap=True):
    cell = C(name, base)
    capc = C(name, base + 1) if KK.PAL.has_family(name) else cell
    K.add_tube(mb, pts, [r] * len(pts), sides, lambda k, i: cell,
               cap_cell=capc if cap else None, cap_start_cell=capc if cap else None)


def axis_M(center, axis):
    """Matrix mit lokalem +Z entlang axis."""
    z = Vector(axis).normalized()
    x = Vector((1, 0, 0)) if abs(z.x) < 0.9 else Vector((0, 1, 0))
    x = (x - z * x.dot(z)).normalized()
    y = z.cross(x)
    M = Matrix((x, y, z)).transposed().to_4x4()
    M.translation = Vector(center)
    return M


def stump_logo(mb, cx, y, cz, r):
    """Firmenlogo: Baumstumpf mit einem Blaettchen auf runder Plakette, Front +Y."""
    lathe(mb, axis_M((cx, y, cz), (0, 1, 0)), [(0, 0), (r, 0), (r, 0.05), (r * 0.92, 0.06), (0, 0.06)], 14,
          [C('cream', 3), C('cream', 2), C('cream', 4), C('cream', 5)])
    f = y + 0.06
    s = r / 0.5
    box(mb, (cx, f + 0.02, cz - 0.08 * s), (0.36 * s, 0.04, 0.34 * s), 'wood', 3, bevel=0)
    box(mb, (cx, f + 0.025, cz + 0.1 * s), (0.44 * s, 0.05, 0.1 * s), 'wood_light', 4, bevel=0)
    box(mb, (cx, f + 0.03, cz + 0.1 * s), (0.2 * s, 0.05, 0.04 * s), 'wood', 4, bevel=0)
    for sx in (-1, 1):
        Mr = Matrix.Translation((cx + sx * 0.22 * s, f + 0.02, cz - 0.24 * s)) @ Matrix.Rotation(sx * 0.6, 4, 'Y')
        KK.box_m(mb, Mr, (0.2 * s, 0.04, 0.07 * s), 'wood', 2, bevel=0)
    # Spross mit Blatt (das Familienmitglied)
    box(mb, (cx + 0.06 * s, f + 0.03, cz + 0.22 * s), (0.03 * s, 0.04, 0.16 * s), 'green', 2, bevel=0)
    Ml = Matrix.Translation((cx + 0.14 * s, f + 0.035, cz + 0.3 * s)) @ Matrix.Rotation(-0.6, 4, 'Y')
    KK.box_m(mb, Ml, (0.18 * s, 0.04, 0.08 * s), 'green', 4, bevel=0)


def crate(mb, c, rot=0.0, caps='bottle_brown'):
    """Getraenkekiste 0.4 x 0.3 x 0.28 mit Flaschenhaelsen (vereinfacht)."""
    x, y, z = c
    box(mb, (x, y, z + 0.14), (0.4, 0.3, 0.28), 'crate_yellow', bevel=0, rot=rot)
    box(mb, (x, y, z + 0.29), (0.34, 0.24, 0.04), caps, bevel=0, rot=rot)


TEXT_FACES = {}   # id(MB) -> [(erste Flaeche, Ende, Normale (flach) oder Achspunkt (Zylinder))]


def text(mb, s, M, height, cell):
    """Flacher Schildtext; merkt sich die Flaechen fuer die Normalenpruefung (einzelne offene Quads
    werden von recalc_face_normals willkuerlich orientiert und deshalb direkt geprueft)."""
    n0 = len(mb.f)
    w = KK.add_text_flat(mb, s, M, height, cell)
    TEXT_FACES.setdefault(id(mb), []).append((n0, len(mb.f), (M.to_3x3() @ Vector((0, 1, 0))).normalized(), True))
    return w


def mesh_checks(obj, mb=None):
    """Degenerierte Flaechen + Normalen. Text-Quads werden direkt gegen ihre Soll-Richtung geprueft,
    alle uebrigen Flaechen per bmesh recalc_face_normals (0 geflippte = nach aussen orientiert)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    text_bad = 0
    ranges = TEXT_FACES.get(id(mb), []) if mb is not None else []
    if ranges:
        bm.faces.ensure_lookup_table()
        dead = []
        for entry in ranges:
            a, b, ref = entry[0], entry[1], entry[2]
            for i in range(a, b):
                f = bm.faces[i]
                if len(entry) > 3:
                    ok = f.normal.dot(ref) > 0
                else:  # Zylindertext: Normale zeigt von der Achse weg
                    c = f.calc_center_median()
                    ok = f.normal.dot(Vector((c.x - ref.x, c.y - ref.y, 0))) > 0
                text_bad += 0 if ok else 1
                dead.append(f)
        bmesh.ops.delete(bm, geom=dead, context='FACES_ONLY')
    degenerate = sum(1 for f in bm.faces if f.calc_area() < 1e-7)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.normal_update()
    before = [f.normal.copy() for f in bm.faces]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    flipped = sum(1 for f, n in zip(bm.faces, before) if f.normal.dot(n) < 0)
    bm.free()
    return {'degenerate': degenerate, 'flipped_after_recalc': flipped, 'text_faces_wrong': text_bad}


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ Werksbrauerei

KX, KY = -4.2, -1.5          # Sudkessel
CONV_X = 3.5                 # Abfuellband (laeuft nach +Y)
PITCH = 0.3
BOTTLE_Y0 = -1.25
N_BOTTLES = 11
CAP_Y = BOTTLE_Y0 + 3 * PITCH  # Flaschenplatz unter dem Verschliesser


def roof_z(y):
    """Unterkante Pultdach der Brauerei (vorne y=2.4 -> 5.4, hinten y=-4 -> 6.0)."""
    return 5.4 + (2.4 - y) * 0.6 / 6.4


def brewery_body():
    mb = K.MB()
    # Bodenplatte
    box(mb, (0, 0, 0.06), (12.0, 8.0, 0.12), 'concrete', 4, bevel=0)
    # Rueckwand mit Sockelstreifen und Oberlichtern
    box(mb, (0, -3.9, 3.06), (11.8, 0.2, 5.88), 'white', 3, bevel=0)
    box(mb, (0, -3.79, 0.42), (11.4, 0.04, 0.6), 'turq', 3, bevel=0)
    for x in (-2.2, 2.6):
        box(mb, (x, -3.79, 4.8), (1.8, 0.04, 0.8), 'glass_dark', bevel=0)
    # Seitenwaende (Oberkante folgt dem Pultdach), vorderer Teil offen
    for sx, y0, y1 in ((-1, -3.8, -0.4), (1, -3.8, -0.6)):
        x0 = sx * 5.9 if sx < 0 else 5.7
        poly = [(x0, y0, 0.12), (x0, y1, 0.12), (x0, y1, roof_z(y1)), (x0, y0, roof_z(y0))]
        prism(mb, poly, (0.2, 0, 0), 'white', 3)
        box(mb, (sx * 5.68 if sx < 0 else 5.68, (y0 + y1) / 2, 0.42), (0.04, y1 - y0 - 0.2, 0.6), 'turq', 3,
            bevel=0)
        box(mb, (sx * 5.92, (y0 + y1) / 2, 0.42), (0.04, y1 - y0 - 0.2, 0.6), 'turq', 3, bevel=0)
        box(mb, (sx * 5.92, (y0 + y1) / 2 + 0.3, 3.0), (0.04, 1.6, 1.0), 'glass_dark', bevel=0)
    # Pfosten (vorne + Wandenden + Ecken hinten)
    for x in (-5.875, -2.0, 2.0, 5.875):
        box(mb, (x, 2.275, 2.26), (0.25, 0.25, 4.28), 'navy', 3, bevel=0)
    for x, y in ((-5.8, -0.4), (5.8, -0.6), (-5.875, -3.875), (5.875, -3.875)):
        box(mb, (x, y, 2.76), (0.25, 0.25, 5.28), 'navy', 3, bevel=0)
    # Pultdach + Stehfalz-Rippen
    a = math.atan2(0.6, 6.4)
    L = 6.36
    Mroof = Matrix.Translation((0, -0.8, roof_z(-0.8))) @ Matrix.Rotation(-a, 4, 'X')
    KK.box_m(mb, Mroof, (12.0, L, 0.2), 'concrete', 5, bevel=0, offset=(0, 0, 0.1))
    for i in range(5):
        KK.box_m(mb, Mroof, (0.06, L, 0.06), 'steel', 4, bevel=0, offset=(-4.8 + i * 2.4, 0, 0.23))
    # Blende mit Schild "WERKSBRÄU – TEIL DER FAMILIE" + Stumpf-Logo
    box(mb, (0, 2.5, 5.025), (12.0, 0.2, 1.25), 'navy', 3, bevel=0)
    box(mb, (0, 2.62, 5.6), (12.0, 0.04, 0.1), 'turq', 3, bevel=0)
    text(mb, 'WERKSBRÄU', Matrix.Translation((0.57, 2.6, 4.9)), 0.52, C('cream', 4))
    text(mb, 'TEIL DER FAMILIE', Matrix.Translation((0.57, 2.6, 4.57)), 0.2, C('label_gold'))
    stump_logo(mb, -2.1, 2.6, 5.0, 0.46)
    # Lampen unter der Blende
    for x in (-4.0, 4.0):
        box(mb, (x, 2.3, 4.35), (0.7, 0.2, 0.08), 'light', bevel=0, emit=True)

    # --- Feuerung + Sudkessel (Kupfer, holzbefeuert)
    box(mb, (KX, KY, 0.56), (2.9, 2.8, 0.88), 'rust', 2, bevel=0)
    box(mb, (KX, KY, 1.03), (3.0, 2.9, 0.08), 'concrete', 3, bevel=0)
    box(mb, (KX, KY + 1.41, 0.5), (0.7, 0.04, 0.5), 'black', bevel=0)          # Feuertuer-Rahmen
    # Brennholz vor der Feuerung
    for i, (x, z) in enumerate(((-5.25, 0.22), (-5.05, 0.4), (-3.1, 0.22))):
        K.add_tube(mb, [(x, KY + 1.45, z), (x, KY + 2.15, z)], [0.1, 0.1], 6,
                   lambda k, i2: C('wood', 2 if k % 2 else 3), cap_cell=C('wood_light', 4),
                   cap_start_cell=C('wood_light', 4), ref_up=(0, 0, 1))
    kettle = [(0, 1.07), (1.05, 1.07), (1.2, 1.2), (1.2, 2.2), (1.26, 2.25), (1.26, 2.42), (1.15, 2.47),
              (0.85, 2.85), (0.45, 3.1), (0.12, 3.18), (0, 3.18)]
    cu, cl = C('copper'), C('copper_light')
    lathe(mb, (KX, KY, 0), kettle, 12, [cu, cu, cu, cl, cl, cl, cu, cu, cl, cl])
    # Mannloch vorne (offen, Deckel hochgeklappt)
    d = Vector((0, 0.55, 0.83)).normalized()
    mp = Vector((KX, KY + 0.72, 2.86))
    lathe(mb, axis_M(mp - d * 0.05, d), [(0, 0), (0.22, 0), (0.22, 0.2), (0.17, 0.2), (0.17, 0.12), (0, 0.12)],
          8, [cl, cl, cl, cl, C('black')])
    hinge = mp + d * 0.2 - Vector((0, 0.22, 0))
    lathe(mb, axis_M(hinge + Vector((0, -0.1, 0.18)), (0, 1, 0.25)),
          [(0, 0), (0.24, 0), (0.24, 0.04), (0, 0.04)], 8, [cl, cu, cl])
    # Bruedenschlot durchs Dach
    sx_, sy_ = KX, KY - 0.7
    pipe(mb, [(sx_, sy_, 2.7), (sx_, sy_, 6.95)], 0.16, 'copper', sides=8, cap=False)
    lathe(mb, (sx_, sy_, 6.95), [(0, 0), (0.2, 0), (0.2, 0.06), (0, 0.06)], 8, [cl, cl, cl])
    lathe(mb, (sx_, sy_, 7.1), [(0, 0), (0.36, 0), (0.08, 0.2), (0, 0.2)], 8, [cu, cl, cl])
    for sxx in (-1, 1):
        beam(mb, (sx_ + sxx * 0.15, sy_, 6.95), (sx_ + sxx * 0.15, sy_, 7.12), 0.03, 0.03, 'copper_light')
    # Antrieb des Ruehrwerks (statisch: Getriebemotor auf Bock)
    for sxx in (-1, 1):
        beam(mb, (KX + sxx * 0.75, KY, 2.8), (KX + sxx * 0.2, KY, 3.78), 0.06, 0.06, 'steel', 2,
             x_hint=(0, 1, 0))
    box(mb, (KX, KY, 3.85), (0.5, 0.34, 0.16), 'steel', 2, bevel=0)
    box(mb, (KX, KY, 4.0), (0.3, 0.3, 0.2), 'turq', 3, bevel=0)
    pipe(mb, [(KX + 0.15, KY, 4.02), (KX + 0.55, KY, 4.02)], 0.1, 'turq', 2, sides=8)
    # Ziegelschornstein der Feuerung
    box(mb, (-5.2, -3.3, 4.26), (0.6, 0.6, 8.28), 'rust', 3, bevel=0)
    box(mb, (-5.2, -3.3, 8.0), (0.7, 0.7, 0.24), 'turq', 3, bevel=0)
    box(mb, (-5.2, -3.3, 8.35), (0.72, 0.72, 0.1), 'rust', 1, bevel=0)
    # Holz-Einwurfklappe aussen an der linken Wand
    box(mb, (-5.95, KY, 0.65), (0.1, 0.9, 0.7), 'black', bevel=0)
    box(mb, (-5.99, KY, 0.65), (0.02, 0.6, 0.45), 'rust', 1, bevel=0)
    box(mb, (-5.99, KY, 0.65), (0.03, 0.5, 0.05), 'ember', bevel=0, emit=True)
    # Wasseranschluss links (Flansch + Ventilrad) mit Leitung zum Kessel
    wy = -3.2
    pipe(mb, [(-5.98, wy, 1.6), (-5.0, wy, 1.6), (-4.2, -2.75, 1.6)], 0.07, 'turq', 3, sides=6, cap=False)
    lathe(mb, axis_M((-6.0, wy, 1.6), (1, 0, 0)), [(0, 0), (0.15, 0), (0.15, 0.06), (0, 0.06)], 8,
          [C('turq', 2), C('turq', 2), C('turq', 4)])
    pipe(mb, [(-5.45, wy, 1.6), (-5.45, wy, 1.95)], 0.025, 'steel', 3, sides=4)
    lathe(mb, (-5.45, wy, 1.95), [(0, 0), (0.15, 0), (0.15, 0.04), (0, 0.04)], 8,
          [C('coral', 2), C('coral', 3), C('coral', 4)])

    # --- Gaertanks (Edelstahl, Kegelboden, Beine)
    ss, sd = C('stainless'), C('steel', 5)
    tank = [(0, 0.62), (0.12, 0.62), (0.85, 1.45), (0.87, 1.5), (0.87, 1.6), (0.85, 1.65), (0.85, 4.5),
            (0.6, 4.85), (0.2, 4.97), (0, 4.97)]
    for i, tx in enumerate((-1.4, 1.0)):
        ty = -2.65
        lathe(mb, (tx, ty, 0), tank, 10, [ss, ss, sd, sd, sd, ss, ss, ss, sd], phase=math.pi / 10)
        for k in range(3):
            ang = math.pi / 2 + 2 * math.pi * k / 3 + math.pi / 3
            px, py = tx + math.cos(ang) * 0.74, ty + math.sin(ang) * 0.74
            box(mb, (px, py, 0.86), (0.1, 0.1, 1.5), 'steel', 3, bevel=0)
        n0 = len(mb.f)
        KK.add_text_cyl(mb, str(i + 1), (tx, ty), 0.85, 3.2, 0.4, C('navy', 3), angle_center=math.pi / 2)
        TEXT_FACES.setdefault(id(mb), []).append((n0, len(mb.f), Vector((tx, ty, 0))))
        lathe(mb, (tx + 0.25, ty, 4.88), [(0, 0), (0.06, 0), (0.06, 0.25), (0.1, 0.25), (0.1, 0.32), (0, 0.32)],
              6, [ss, ss, ss, sd, sd])
    # Rohre: Kessel -> Tank 1, Tank 1 -> Tank 2, Tanks -> Fueller
    pipe(mb, [(KX + 1.18, -2.0, 1.75), (-2.24, -2.4, 1.75)], 0.07, 'copper', sides=6, cap=False)
    pipe(mb, [(-0.55, -2.65, 4.2), (0.15, -2.65, 4.2)], 0.06, 'stainless', sides=6, cap=False)
    pipe(mb, [(-1.4, -2.65, 0.66), (-1.4, -2.65, 0.4), (3.5, -2.65, 0.4), (3.5, -1.65, 0.4)], 0.05,
         'stainless', sides=6, cap=False)
    pipe(mb, [(1.0, -2.65, 0.66), (1.0, -2.65, 0.42)], 0.05, 'stainless', sides=6, cap=False)

    # --- Getreidesilo hinten rechts + Fuellleitung zur Kupplung aussen rechts
    gx, gy = 4.85, -2.95
    silo = [(0, 1.3), (0.12, 1.3), (0.75, 2.2), (0.75, 5.0), (0.2, 5.3), (0, 5.3)]
    lathe(mb, (gx, gy, 0), silo, 10, [C('steel', 4), C('steel', 4), C('steel', 5), C('steel', 6),
                                       C('steel', 6)])
    for sxx in (-1, 1):
        for syy in (-1, 1):
            box(mb, (gx + sxx * 0.55, gy + syy * 0.55, 1.26), (0.1, 0.1, 2.28), 'steel', 2, bevel=0)
    box(mb, (gx, gy, 0.8), (0.6, 0.6, 0.6), 'signal', 3, bevel=0)                  # Schrotmuehle
    pipe(mb, [(gx, gy, 1.1), (gx, gy, 1.35)], 0.08, 'steel', 3, sides=6, cap=False)
    pipe(mb, [(gx + 0.2, gy, 5.2), (gx + 0.2, gy, 5.42), (5.91, gy, 5.42), (5.91, gy, 1.0)], 0.06, 'signal',
         3, sides=6, cap=False)
    lathe(mb, axis_M((5.91, gy, 0.86), (0, 0, 1)), [(0, 0), (0.085, 0), (0.085, 0.16), (0, 0.16)], 8,
          [C('signal', 2), C('signal', 3), C('signal', 4)])

    # --- Fueller (Karussell) + Verschliesser-Portal + Band + Etikettier-/Packhaube
    box(mb, (CONV_X, -1.1, 0.81), (1.2, 1.2, 1.38), 'stainless', bevel=0)
    box(mb, (CONV_X, -0.48, 0.8), (0.9, 0.04, 0.5), 'glass', bevel=0)
    lathe(mb, (CONV_X, -1.1, 1.5), [(0, 0), (0.5, 0), (0.5, 0.18), (0.3, 0.3), (0, 0.3)], 10,
          [C('steel', 4), C('steel', 4), C('steel', 5), C('steel', 6)])
    for sxx in (-1, 1):
        box(mb, (CONV_X + sxx * 0.3, CAP_Y, 1.55), (0.07, 0.07, 1.0), 'turq', 2, bevel=0)
    box(mb, (CONV_X, CAP_Y, 2.08), (0.7, 0.14, 0.1), 'turq', 3, bevel=0)
    lathe(mb, (CONV_X, CAP_Y, 2.13), [(0, 0), (0.09, 0), (0.09, 0.28), (0, 0.28)], 8,
          [C('steel', 3), C('steel', 4), C('steel', 5)])
    for sxx in (-1, 1):
        box(mb, (CONV_X + sxx * 0.11, 0.42, 1.06), (0.04, 3.88, 0.1), 'steel', 4, bevel=0)
    box(mb, (CONV_X, 0.42, 1.06), (0.2, 3.86, 0.08), 'rubber', bevel=0)
    for y in (-0.2, 0.9, 1.9):
        for sxx in (-1, 1):
            box(mb, (CONV_X + sxx * 0.11, y, 0.56), (0.05, 0.05, 0.9), 'steel', 2, bevel=0)
    box(mb, (CONV_X, 2.08, 1.36), (0.66, 0.75, 0.62), 'turq', 3, bevel=0)
    box(mb, (CONV_X, 1.69, 1.24), (0.3, 0.04, 0.3), 'black', bevel=0)
    box(mb, (CONV_X + 0.335, 2.08, 1.42), (0.02, 0.3, 0.2), 'label_red', bevel=0)

    # --- Laderampe vorne rechts (Stahlkante, Puffer, Treppe) + Kisten
    box(mb, (3.5, 3.14, 0.61), (5.0, 1.48, 0.98), 'concrete', 3, bevel=0)
    box(mb, (3.5, 3.86, 1.06), (5.0, 0.12, 0.1), 'steel', 2, bevel=0)
    box(mb, (3.5, 3.79, 1.115), (4.9, 0.08, 0.012), 'signal', 3, bevel=0)
    for x in (2.2, 4.8):
        box(mb, (x, 3.94, 0.72), (0.3, 0.12, 0.32), 'rubber', bevel=0)
    for i in range(4):
        x0 = 0.2 + 0.2 * i
        box(mb, ((x0 + 1.0) / 2, 3.1, 0.12 + 0.245 * (i + 1) / 2), (1.0 - x0, 1.0, 0.245 * (i + 1)),
            'concrete', 4 if i % 2 else 3, bevel=0)
    crate(mb, (CONV_X, 2.75, 1.1))
    box(mb, (5.1, 3.1, 1.16), (1.0, 0.8, 0.12), 'wood_light', 3, bevel=0)
    for x, y, z in ((4.85, 3.1, 1.22), (5.32, 3.1, 1.22), (5.08, 3.1, 1.54)):
        crate(mb, (x, y, z))

    # --- Vorplatz: Pflanzkuebel, Bank (heile Konzernwelt)
    box(mb, (-4.4, 3.3, 0.38), (2.2, 0.7, 0.52), 'white', 3, bevel=0)
    box(mb, (-4.4, 3.3, 0.6), (2.24, 0.74, 0.08), 'turq', 3, bevel=0)
    for i, x in enumerate((-5.1, -4.4, -3.7)):
        K.add_shape(mb, K.ico(0), (x, 3.3, 0.9), (0.33, 0.3, 0.33), None,
                    lambda n, i=i: C('green', 3 + (1 if n.z > 0.3 else 0) - (1 if n.z < -0.3 else 0)),
                    smooth=False, rot=0.4 * i)
    box(mb, (-1.4, 3.4, 0.55), (1.5, 0.45, 0.07), 'wood_light', 3, bevel=0)
    box(mb, (-1.4, 3.6, 0.8), (1.5, 0.05, 0.3), 'wood_light', 2, bevel=0)
    for x in (-2.0, -0.8):
        box(mb, (x, 3.45, 0.33), (0.08, 0.4, 0.42), 'navy', 3, bevel=0)
    return mb


def brewery_stirrer():
    mb = K.MB()
    pipe(mb, [(KX, KY, 3.1), (KX, KY, 3.78)], 0.05, 'steel', 4, sides=6, cap=False)
    lathe(mb, (KX, KY, 3.42), [(0, 0), (0.42, 0), (0.42, 0.08), (0.1, 0.1), (0, 0.1)], 12,
          [C('signal', 2), C('signal', 3), C('signal', 4), C('signal', 5)])
    box(mb, (KX, KY, 3.535), (0.8, 0.09, 0.04), 'navy', 3, bevel=0)
    box(mb, (KX + 0.2, KY, 3.535), (0.09, 0.8, 0.04), 'label_red', bevel=0)
    return mb


def brewery_bottles():
    mb = K.MB()
    br, bl = C('bottle_brown'), C('bottle_brown_light')
    prof = [(0, 0), (0.033, 0), (0.033, 0.17), (0.013, 0.21), (0.013, 0.25), (0, 0.25)]
    for k in range(N_BOTTLES):
        lathe(mb, (CONV_X, BOTTLE_Y0 + k * PITCH, 1.1), prof, 6, [br, br, bl, br, C('label_gold')])
    return mb


def brewery_capper():
    mb = K.MB()
    pipe(mb, [(CONV_X, CAP_Y, 1.5), (CONV_X, CAP_Y, 2.14)], 0.03, 'chrome', sides=6, cap=False)
    lathe(mb, (CONV_X, CAP_Y, 1.4), [(0, 0), (0.07, 0), (0.07, 0.1), (0.04, 0.12), (0, 0.12)], 8,
          [C('steel', 2), C('steel', 3), C('steel', 4), C('steel', 4)])
    return mb


def glow_mb(c, w, h):
    mb = K.MB()
    box(mb, (c[0], c[1], c[2] + h / 2), (w, 0.04, h), 'ember', bevel=0, emit=True)
    box(mb, (c[0], c[1] + 0.005, c[2] + h * 0.3), (w * 0.6, 0.04, h * 0.5), 'ember_hot', bevel=0, emit=True)
    return mb


def build_brewery():
    KK.clear_scene()
    fire_c = (KX, KY + 1.415, 0.3)
    arm = KK.make_armature('brewery', [
        ('root', (0, 0, 0), (0, 0, 1), None),
        ('stirrer', (KX, KY, 3.42), (KX, KY, 3.92), 'root'),
        ('conveyor', (CONV_X, BOTTLE_Y0, 1.1), (CONV_X, BOTTLE_Y0 + 0.5, 1.1), 'root'),
        ('capper', (CONV_X, CAP_Y, 1.4), (CONV_X, CAP_Y, 1.9), 'root'),
        ('fire', fire_c, (fire_c[0], fire_c[1], fire_c[2] + 0.4), 'root'),
    ])
    parts, mbs = [], {}
    for name, mb, bone in (('brewery_body', brewery_body(), 'root'), ('brewery_stirrer', brewery_stirrer(), 'stirrer'),
                           ('brewery_bottles', brewery_bottles(), 'conveyor'),
                           ('brewery_capper', brewery_capper(), 'capper'),
                           ('brewery_fire', glow_mb(fire_c, 0.5, 0.36), 'fire')):
        o = KK.build(mb, name)
        KK.attach(o, arm, bone)
        parts.append(o)
        mbs[name] = mb
    empties = [
        KK.empty('steam_1', (KX, KY - 0.7, 7.35), arm, 'root'),
        KK.empty('steam_2', (-5.2, -3.3, 8.45), arm, 'root'),
        KK.empty('steam_3', (KX, KY + 0.86, 3.08), arm, 'root'),
        KK.empty('in_water', (-6.0, -3.2, 1.6), arm, 'root'),
        KK.empty('in_grain', (6.0, -2.95, 0.94), arm, 'root'),
        KK.empty('in_wood', (-6.0, KY, 0.65), arm, 'root'),
        KK.empty('out_crates', (3.5, 4.0, 1.1), arm, 'root'),
    ]
    # working: 48 Frames, Ruehrwerk 1 Umdrehung, Band 2 Takte (je 1 Teilung), Verschliesser 2x
    keys = []
    for f in range(LOOP + 1):
        t = f / LOOP
        ph = (f % 24) / 24.0
        steps = f // 24
        move = smooth(ph / 0.4) if ph < 0.4 else 1.0
        shift = PITCH * (steps + move) if f < LOOP else 2 * PITCH
        cap = 0.0
        if 0.45 <= ph < 0.95:
            cap = math.sin(math.pi * (ph - 0.45) / 0.5)
        flick = 1.0 + 0.12 * math.sin(2 * math.pi * 3 * t) + 0.06 * math.sin(2 * math.pi * 7 * t + 1.3)
        keys.append((1 + f, {
            'stirrer': {'rot': (0, 2 * math.pi * t, 0)},
            'conveyor': {'loc': (0, shift, 0)},
            'capper': {'loc': (0, -0.07 * cap, 0)},
            'fire': {'scale': (1.0 + 0.04 * math.sin(2 * math.pi * 5 * t), flick, 1)},
        }))
    working = KK.make_action(arm, 'working', keys, linear=True)
    still = {'fire': {'scale': (0.7, 0.45, 1)}}
    idle = KK.make_action(arm, 'idle', [(1, still), (1 + LOOP, still)], linear=True)
    KK.stash_actions(arm, [working, idle])
    return {'name': 'brewery', 'arm': arm, 'parts': parts, 'empties': empties,
            'footprint': (6.0, 4.0), 'mbs': mbs}


# ------------------------------------------------------------------ Schnapsbrennerei

SX, SY = -1.6, -0.6            # Brennblase
VX, VY = 1.6, -2.2             # Kuehlfass (Schlangenkuehler)
EAVE, RIDGE = 3.8, 5.7


def gable_z(x):
    return RIDGE - abs(x) * (RIDGE - EAVE) / 3.95


def distillery_body():
    mb = K.MB()
    box(mb, (0, 0, 0.05), (8.0, 8.0, 0.1), 'concrete', 4, bevel=0.15)
    # Waende
    box(mb, (0, -3.85, EAVE / 2 + 0.05), (7.5, 0.2, EAVE - 0.1), 'white', 3, bevel=0)
    for sx in (-1, 1):
        box(mb, (sx * 3.85, 0, EAVE / 2 + 0.05), (0.2, 7.5, EAVE - 0.1), 'white', 3, bevel=0)
        box(mb, (sx * 3.125, 3.8, EAVE / 2 + 0.05), (1.25, 0.2, EAVE - 0.1), 'white', 3, bevel=0)
    for y0, ext in ((-3.95, 0.2), (3.7, 0.2)):
        prism(mb, [(-3.95, y0, EAVE), (3.95, y0, EAVE), (0, y0, RIDGE)], (0, ext, 0), 'white', 3)
    # Fachwerk-Akzente: Eckpfosten, Schwelle, Rahmen
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(mb, (sx * 3.875, sy * 3.875, EAVE / 2 + 0.05), (0.25, 0.25, EAVE - 0.1), 'wood_dark', 3, bevel=0)
        box(mb, (sx * 2.5, 3.85, (EAVE - 0.5) / 2 + 0.05), (0.22, 0.3, EAVE - 0.5), 'wood_dark', 3, bevel=0)
    box(mb, (0, 3.85, EAVE - 0.25), (5.3, 0.3, 0.5), 'wood_dark', 3, bevel=0)
    for sx in (-1, 1):
        box(mb, (sx * 3.97, 0, 0.3), (0.06, 7.6, 0.4), 'wood_dark', 2, bevel=0)
        box(mb, (0, sx * 3.97, 0.3), (7.6, 0.06, 0.4), 'wood_dark', 2, bevel=0) if sx < 0 else None
    # Dach (Satteldach, First entlang Y)
    a = math.atan2(RIDGE - EAVE, 3.95)
    L = 4.28
    for s in (-1, 1):
        x = s * 1.97
        Mr = Matrix.Translation((x, 0, gable_z(x))) @ Matrix.Rotation(s * a, 4, 'Y')
        KK.box_m(mb, Mr, (L, 8.0, 0.18), 'roof', 3, bevel=0, offset=(0, 0, 0.09))
    box(mb, (0, 0, RIDGE + 0.22), (0.3, 8.0, 0.14), 'roof', 1, bevel=0)
    # Fenster in den Seitenwaenden
    for sx, y in ((1, -1.8), (1, 2.2), (-1, -1.8)):
        box(mb, (sx * 3.96, y, 2.1), (0.04, 1.3, 1.0), 'wood_light', 4, bevel=0)
        box(mb, (sx * 3.98, y, 2.1), (0.04, 1.1, 0.8), 'glass_dark', bevel=0)
    # Schild "KAHL NR. 1" im Giebel + Logo
    box(mb, (0, 3.93, 4.27), (3.9, 0.06, 0.66), 'navy', 3, bevel=0)
    text(mb, 'KAHL NR. 1', Matrix.Translation((0, 3.96, 4.06)), 0.42, C('label_gold'))
    stump_logo(mb, 0, 3.85, 4.95, 0.3)
    box(mb, (0, 3.7, EAVE - 0.58), (0.5, 0.2, 0.06), 'light', bevel=0, emit=True)

    # --- Feuerung, Brennblase (Kupfer), Manometer-Stutzen, Entlueftung, Schornstein
    box(mb, (SX, SY, 0.45), (1.5, 1.5, 0.7), 'rust', 2, bevel=0)
    box(mb, (SX, SY + 0.76, 0.42), (0.55, 0.04, 0.45), 'black', bevel=0)
    pot = [(0, 0.8), (0.6, 0.8), (0.78, 0.95), (0.82, 1.4), (0.7, 1.78), (0.34, 1.95), (0.32, 2.0), (0, 2.0)]
    cu, cl = C('copper'), C('copper_light')
    lathe(mb, (SX, SY, 0), pot, 12, [cu, cu, cu, cu, cl, cl, cl])
    pipe(mb, [(SX, SY + 0.74, 1.5), (SX, SY + 0.9, 1.5)], 0.03, 'copper_light', sides=5, cap=False)
    lathe(mb, axis_M((SX, SY + 0.9, 1.5), (0, 1, 0)), [(0, 0), (0.14, 0), (0.14, 0.04), (0.12, 0.05), (0, 0.05)],
          10, [C('navy', 3), C('navy', 3), C('navy', 4), C('cream', 4)])
    pipe(mb, [(SX + 0.5, SY + 0.2, 1.8), (SX + 0.5, SY + 0.2, 2.15)], 0.03, 'copper_light', sides=5, cap=False)
    lathe(mb, (SX + 0.5, SY + 0.2, 2.15), [(0, 0), (0.06, 0), (0.06, 0.06), (0, 0.06)], 6, [cl, cl, cl])
    box(mb, (SX, SY - 1.05, 3.05), (0.45, 0.45, 5.9), 'rust', 3, bevel=0)
    box(mb, (SX, SY - 1.05, 6.05), (0.55, 0.55, 0.1), 'rust', 1, bevel=0)
    # Geistrohr (Schwanenhals) vom Helm zur Kuehlschlange
    neck = [(SX, SY, 2.86), (SX + 0.12, SY - 0.05, 3.04), (SX + 0.7, SY - 0.3, 3.0), (SX + 1.5, SY - 0.6, 2.85),
            (VX - 0.85, VY + 0.05, 2.6), (VX - 0.45, VY, 2.42)]
    K.add_tube(mb, neck, [0.1, 0.095, 0.085, 0.075, 0.065, 0.05], 6, lambda k, i: cl if i % 2 else cu)
    # Kuehlfass aus Dauben mit Wasser + sichtbare Kupferschlange (3.75 Windungen)
    vat = [(0, 0.1), (0.68, 0.1), (0.75, 0.16), (0.79, 0.75), (0.75, 1.39), (0.75, 1.45), (0.69, 1.45), (0.69, 1.35),
           (0, 1.35)]
    lathe(mb, (VX, VY, 0), vat, 12, [C('wood', 2), C('steel', 1), C('wood', 3), C('wood', 3), C('steel', 1),
                                    C('wood', 4), C('wood', 2), C('water')])
    pts = []
    turns, per = 3.75, 7
    n = int(turns * per)
    for i in range(n + 1):
        th = math.pi + 2 * math.pi * turns * i / n
        z = 2.42 - (2.42 - 0.62) * i / n
        pts.append((VX + 0.45 * math.cos(th), VY + 0.45 * math.sin(th), z))
    pts += [(VX, VY + 0.85, 0.56), (VX, VY + 0.98, 0.5), (VX, VY + 0.98, 0.43)]
    K.add_tube(mb, pts, [0.045] * len(pts), 5, lambda k, i: cl if i % 3 == 0 else cu)
    # Vorlage (Auffanggefaess) unter dem Auslauf
    lathe(mb, (VX, VY + 0.98, 0.1), [(0, 0), (0.12, 0), (0.14, 0.15), (0.1, 0.22), (0.07, 0.22), (0.07, 0.2),
                                     (0, 0.2)], 8,
          [C('stainless'), C('stainless'), C('steel', 5), C('steel', 5), C('steel', 3), C('schnapps')])

    # --- Faesser auf Gestell (Koepfe nach vorne)
    for y in (0.5, 1.1):
        box(mb, (2.55, y, 0.2), (2.3, 0.12, 0.2), 'wood_dark', 3, bevel=0)
    bprof = [(0, 0), (0.27, 0), (0.31, 0.1), (0.34, 0.45), (0.31, 0.8), (0.27, 0.9), (0, 0.9)]
    bc = [C('wood_light', 4), C('steel', 1), C('wood', 3), C('wood', 2), C('steel', 1), C('wood_light', 4)]
    for x, z in ((1.85, 0.62), (2.55, 0.62), (3.25, 0.62), (2.2, 1.21), (2.9, 1.21)):
        lathe(mb, axis_M((x, 0.35, z), (0, 1, 0)), bprof, 8, bc, phase=math.pi / 8)
        box(mb, (x, 1.255, z), (0.08, 0.01, 0.08), 'wood_dark', 2, bevel=0)  # Spundloch
    # Abfuelltisch mit Flaschen
    box(mb, (1.6, 2.8, 0.87), (1.4, 0.6, 0.06), 'wood_light', 3, bevel=0)
    for x in (1.0, 2.2):
        for y in (2.6, 3.0):
            box(mb, (x, y, 0.47), (0.06, 0.06, 0.74), 'wood_dark', 3, bevel=0)
    sp = [(0, 0), (0.04, 0), (0.04, 0.06), (0.04, 0.14), (0.04, 0.18), (0.015, 0.23), (0.015, 0.27), (0, 0.27)]
    for i, x in enumerate((1.15, 1.35, 1.55, 1.75)):
        lathe(mb, (x, 2.75, 0.9), sp, 6, [C('schnapps'), C('schnapps'), C('label_red'), C('schnapps'),
                                          C('schnapps'), C('schnapps'), C('cork')])
    crate(mb, (2.1, 2.8, 0.9), caps='schnapps')
    # Obst-Einwurf links: Klappe aussen, Rutsche, Muehle mit Trichter, Obstkisten
    box(mb, (-3.97, 1.3, 1.25), (0.06, 0.9, 0.8), 'wood_dark', 3, bevel=0)
    box(mb, (-3.98, 1.3, 1.25), (0.04, 0.7, 0.6), 'black', bevel=0)
    beam(mb, (-3.75, 1.3, 1.32), (-3.05, 1.3, 1.12), 0.5, 0.05, 'wood_light', 3, x_hint=(0, 1, 0))
    box(mb, (-2.85, 1.3, 0.45), (0.8, 0.8, 0.7), 'wood', 3, bevel=0)
    K.add_tube(mb, [(-2.85, 1.3, 0.8), (-2.85, 1.3, 1.2)], [0.3, 0.55], 4, lambda k, i: C('wood_light', 3),
               phase=math.pi / 4, cap_start_cell=C('wood_light', 2))
    box(mb, (-2.85, 1.3, 1.08), (0.6, 0.6, 0.04), 'soil_dark', bevel=0)
    fruit = [('label_red', -2.95, 1.2), ('crate_yellow', -2.7, 1.4), ('label_red', -2.8, 1.2)]
    for col, x, y in fruit:
        K.add_shape(mb, K.OCTA, (x, y, 1.13), (0.07, 0.07, 0.07), None, lambda n, col=col: C(col), smooth=False)
    for cx, cy, cz, col in ((-2.75, 2.6, 0.1, 'label_red'), (-2.75, 2.6, 0.42, 'crate_yellow'),
                            (-2.0, 2.75, 0.1, 'label_red')):
        box(mb, (cx, cy, cz + 0.15), (0.55, 0.38, 0.3), 'wood_light', 4, bevel=0)
        box(mb, (cx, cy, cz + 0.29), (0.47, 0.3, 0.03), 'soil_dark', bevel=0)
        for k in range(4):
            K.add_shape(mb, K.OCTA, (cx - 0.15 + 0.1 * k, cy + (0.06 if k % 2 else -0.06), cz + 0.32),
                        (0.065, 0.065, 0.06), None, lambda n, col=col: C(col), smooth=False)
    return mb


def distillery_helmet():
    mb = K.MB()
    prof = [(0, 1.98), (0.34, 1.98), (0.5, 2.1), (0.57, 2.33), (0.47, 2.6), (0.22, 2.78), (0.12, 2.85),
            (0.12, 2.94), (0, 2.94)]
    cu, cl = C('copper'), C('copper_light')
    lathe(mb, (SX, SY, 0), prof, 12, [cu, cl, cu, cu, cl, cl, cl, cl])
    return mb


def distillery_needle():
    mb = K.MB()
    c = Vector((SX, SY + 0.955, 1.5))
    Mn = Matrix.Translation(c)
    KK.box_m(mb, Mn, (0.016, 0.012, 0.11), 'label_red', bevel=0, offset=(0, 0, 0.045))
    box(mb, c, (0.03, 0.016, 0.03), 'black', bevel=0)
    return mb


def distillery_drip():
    mb = K.MB()
    K.add_shape(mb, K.OCTA, (VX, VY + 0.98, 0.4), (0.022, 0.022, 0.032), None, lambda n: C('ice'), smooth=False)
    return mb


def build_distillery():
    KK.clear_scene()
    fire_c = (SX, SY + 0.765, 0.22)
    gauge_c = (SX, SY + 0.955, 1.5)
    drip_c = (VX, VY + 0.98, 0.4)
    arm = KK.make_armature('distillery', [
        ('root', (0, 0, 0), (0, 0, 1), None),
        ('helmet', (SX, SY, 1.98), (SX, SY, 2.5), 'root'),
        ('gauge', gauge_c, (gauge_c[0], gauge_c[1] + 0.2, gauge_c[2]), 'root'),
        ('drip', drip_c, (drip_c[0], drip_c[1], drip_c[2] + 0.2), 'root'),
        ('fire', fire_c, (fire_c[0], fire_c[1], fire_c[2] + 0.4), 'root'),
    ])
    parts, mbs = [], {}
    for name, mb, bone in (('distillery_body', distillery_body(), 'root'),
                           ('distillery_helmet', distillery_helmet(), 'helmet'),
                           ('distillery_needle', distillery_needle(), 'gauge'),
                           ('distillery_drip', distillery_drip(), 'drip'),
                           ('distillery_fire', glow_mb(fire_c, 0.4, 0.32), 'fire')):
        o = KK.build(mb, name)
        KK.attach(o, arm, bone)
        parts.append(o)
        mbs[name] = mb
    empties = [
        KK.empty('steam_1', (SX, SY - 1.05, 6.2), arm, 'root'),
        KK.empty('steam_2', (VX + 0.2, VY - 0.2, 1.4), arm, 'root'),
        KK.empty('steam_3', (SX + 0.5, SY + 0.2, 2.25), arm, 'root'),
        KK.empty('in_fruit', (-4.0, 1.3, 1.25), arm, 'root'),
        KK.empty('out_bottles', (1.6, 4.0, 0.1), arm, 'root'),
    ]
    keys = []
    for f in range(LOOP + 1):
        t = f / LOOP
        w = 2 * math.pi * t
        pulse = 1.0 + 0.018 * math.sin(4 * w)
        ph = (f % 24) / 24.0
        if ph < 0.75:
            dz, ds = -0.0, 0.4 + 0.6 * smooth(ph / 0.5)        # Tropfen waechst am Auslauf
        else:
            q = (ph - 0.75) / 0.25
            dz, ds = -0.09 * q * q, 1.0 - 0.7 * q                # faellt und verschwindet in der Vorlage
        flick = 1.0 + 0.12 * math.sin(3 * w) + 0.06 * math.sin(7 * w + 1.3)
        keys.append((1 + f, {
            'helmet': {'rot': (0.012 * math.sin(2 * w), 0, 0.012 * math.sin(2 * w + 1.2)),
                       'scale': (pulse, 1.0 + 0.6 * (pulse - 1), pulse)},
            'gauge': {'rot': (0, -0.9 - 0.12 * math.sin(2 * w) - 0.04 * math.sin(6 * w), 0)},
            'drip': {'loc': (0, dz, 0), 'scale': (ds, ds, ds)},
            'fire': {'scale': (1.0 + 0.04 * math.sin(5 * w), flick, 1)},
        }))
    working = KK.make_action(arm, 'working', keys, linear=True)
    still = {'fire': {'scale': (0.7, 0.45, 1)}, 'drip': {'scale': (0.01, 0.01, 0.01)}}
    idle = KK.make_action(arm, 'idle', [(1, still), (1 + LOOP, still)], linear=True)
    KK.stash_actions(arm, [working, idle])
    return {'name': 'distillery', 'arm': arm, 'parts': parts, 'empties': empties, 'footprint': (4.0, 4.0),
            'mbs': mbs}


# ------------------------------------------------------------------ Vorschau

# ------------------------------------------------------------------ Main

def run(do_export=True, do_preview=True):
    os.makedirs(OUT_DIR, exist_ok=True)
    infos = []
    keep = {}
    for builder in (build_brewery, build_distillery):
        info = builder()
        arm = info['arm']
        r = KK.report(info['parts'], BUDGET, arm)
        r['checks'] = {o.name: mesh_checks(o, info['mbs'][o.name]) for o in info['parts']}
        r['part_tris'] = {o.name: K.tri_count(o) for o in info['parts']}
        r['empties'] = {e.name: [round(v, 3) for v in e.matrix_world.translation] for e in info['empties']}
        fx, fy = info['footprint']
        r['inside_footprint'] = (r['min_xyz'][0] >= -fx - 1e-3 and r['max_xyz'][0] <= fx + 1e-3 and
                                 r['min_xyz'][1] >= -fy - 1e-3 and r['max_xyz'][1] <= fy + 1e-3)
        if do_export:
            KK.rest_pose(arm)
            path = os.path.join(OUT_DIR, info['name'] + '.glb')
            KK.export([arm] + info['parts'] + info['empties'], path)
            r['glb'] = KK.verify_glb(path)
        info['report'] = r
        print('REPORT', info['name'], json.dumps(r))
        infos.append(info)
        if do_preview:
            # Szene fuer die Vorschau behalten: Objekte umbenennen ist nicht noetig, naechster Builder
            # raeumt die Szene -> Vorschau direkt hier rendern
            render_preview_single(info, keep)
    if do_preview:
        order = [keep['brewery'][0], keep['distillery'][0], keep['brewery'][1], keep['distillery'][1]]
        KK.grid_images(order, PREV_PATH, 2, max_width=1800)
    return infos


VIEWS = {
    'brewery': [('brewery  (%d tris)', None, (0.0, 0.0, 3.2), 20.0, 22, 145, 7.4),
                ('brewery / working (interior)', 'working', (-0.4, -1.2, 2.6), 11.0, 6, 160, None)],
    'distillery': [('distillery  (%d tris)', None, (0.0, 0.0, 2.4), 14.0, 22, 145, 5.2),
                   ('distillery / working (interior)', 'working', (0.0, -1.0, 1.9), 8.0, 3, 190, None)],
}


def render_preview_single(info, keep):
    os.makedirs(TMP, exist_ok=True)
    name, arm = info['name'], info['arm']
    shots = []
    for label, act, c, w, el, yaw, hx in VIEWS[name]:
        helpers = []
        if hx is not None:
            fx, fy = info['footprint']
            helpers = KK.preview_helpers(6.0, x=c[0], front_y=fy + 0.3, human_x=hx)
        if act:
            KK.set_pose_from_action(arm, bpy.data.actions[act], 10)
        else:
            KK.rest_pose(arm)
        txt = label % info['report']['tris'] if '%d' in label else label
        t = KK.title(txt, (c[0], c[1], c[2] + w * 0.36), w * 0.04, rot_z=math.radians(yaw))
        pth = os.path.join(TMP, '_%s_%d.png' % (name, len(shots)))
        KK.render_view(c, w, (900, 720), pth, elev_deg=el, yaw_deg=yaw)
        KK.remove(helpers + [t])
        KK.rest_pose(arm)
        shots.append(pth)
    keep[name] = shots


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    run('noexport' not in _args, 'nopreview' not in _args)
    print('DONE')
