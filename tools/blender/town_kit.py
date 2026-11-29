"""KAHLSCHLAG - Werkssiedlungs-Kit (Company Town), CC0, eigene Arbeit, prozedural.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/town_kit.py -- [noexport] [nopreview]

Erzeugt in assets/models/town/ (glTF binary, eine gemeinsame Palettentextur `build_palette`):
  Gebaeude: town_admin, town_canteen, town_gas_station, town_trader, town_worker_house_a,
            town_worker_house_b, town_water_tower, town_billboard
  Kleinteile: prop_street_lamp, prop_bench, prop_trash_bin
  Strassen:   road_straight_8m, road_curve_8m, road_crossing_8m
Vorschau: docs/art/preview_town.png (Gebaeude), docs/art/preview_town_props.png (Kleinteile, Strassen).

Konventionen: Meter, Z oben, Front/Eingang entlang +Y (in Godot -Z), Ursprung unten mittig
(Mitte der Grundstuecksflaeche, z = 0). Gebaeude stehen auf einer 0,1 m hohen Grundstuecksplatte.

Strassenkacheln (8 x 8 m, Ursprung = Kachelmitte, x/y in [-4, 4]):
  Fahrbahn-Oberkante z = 0.05, Gehweg-Oberkante z = 0.15 (Bordstein 0.10 hoch).
  Fahrbahn 5.6 m breit (|Querkoordinate| <= 2.8), Gehwege 1.2 m je Seite.
  Jede Anschlusskante: Fahrbahnmitte genau in der Kantenmitte -> Kacheln rasten im 8-m-Raster ein.
  road_straight_8m: verbindet -Y- und +Y-Kante.
  road_curve_8m:    90-Grad-Bogen von der -Y-Kante zur +X-Kante (Drehpunkt Ecke (+4, -4),
                    Fahrbahnmitte Radius 4 m). Andere Richtungen = Drehung um Z in 90-Grad-Schritten.
  road_crossing_8m: Kreuzung, alle vier Kanten, Zebrastreifen auf allen Armen.

Werbetafel: die Bildflaeche hat das eigene Material "billboard_face" (einfarbig weiss, ohne Textur)
und UVs, die die Flaeche genau 0..1 ueberspannen: u = 0 links -> 1 rechts, v = 0 unten -> 1 oben,
lesbar von vorne (+Y). Im Spiel einfach eine Textur/ein Material auf diese Oberflaeche legen.
"""

import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

_HERE = os.path.dirname(os.path.abspath(globals().get('__file__', '.')))
ROOT = os.path.abspath(os.path.join(_HERE, '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'scripts', 'blender'))
import importlib  # noqa: E402

import kahl_lowpoly as K  # noqa: E402
import kahl_kit as KK  # noqa: E402

importlib.reload(K)
importlib.reload(KK)
KK.use_big_palette()

C, box, cyl, flat = KK.C, KK.box, KK.cyl, KK.flat
OUT_DIR = os.path.join(ROOT, 'assets', 'models', 'town')
PREV_DIR = os.path.join(ROOT, 'docs', 'art')
TMP = os.path.join(ROOT, 'build', 'tmp_town')
BUDGET = 2500
G = 0.1  # Hoehe der Grundstuecksplatte


# ------------------------------------------------------------------ Grund-Helfer

def bx(mb, x0, x1, y0, y1, z0, z1, name, base=3, bevel=0.0, emit=False):
    """Quader aus Grenzen (ohne Fase = 12 Dreiecke)."""
    box(mb, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), name, base,
        bevel=bevel, emit=emit)


def _emit_faces(mb, fn, c):
    def emit(idx, inside=None):
        mb.face(idx, (0, 0), False, inside=inside if inside is not None else c)
        mb.f[-1] = (mb.f[-1][0], fn(mb.normal(mb.f[-1][0])), False)
    return emit


def prism(mb, poly, ext, name, base=3):
    """Ebenes konvexes Polygon (3D-Punkte), um `ext` extrudiert (geschlossen)."""
    poly = [Vector(p) for p in poly]
    ext = Vector(ext)
    a = [mb.vert(p) for p in poly]
    b = [mb.vert(p + ext) for p in poly]
    emit = _emit_faces(mb, flat(name, base), sum(poly, Vector()) / len(poly) + ext / 2)
    emit(a)
    emit(b)
    for i in range(len(a)):
        j = (i + 1) % len(a)
        emit([a[i], a[j], b[j], b[i]])


def ribbon(mb, inner, outer, z0, z1, name, base=3, emit_mat=False):
    """Geschlossenes Band zwischen zwei Polylinien gleicher Laenge (2D), von z0 bis z1."""
    n = len(inner)
    ib = [mb.vert((p[0], p[1], z0)) for p in inner]
    it = [mb.vert((p[0], p[1], z1)) for p in inner]
    ob = [mb.vert((p[0], p[1], z0)) for p in outer]
    ot = [mb.vert((p[0], p[1], z1)) for p in outer]
    fn = flat(name, base, emit_mat)
    emit = _emit_faces(mb, fn, None)

    def ctr(i):
        pts = [mb.v[k] for k in (ib[i], ib[i + 1], ob[i], ob[i + 1], it[i], it[i + 1], ot[i], ot[i + 1])]
        return sum(pts, Vector()) / 8

    for i in range(n - 1):
        c = ctr(i)
        emit([it[i], ot[i], ot[i + 1], it[i + 1]], c)
        emit([ib[i], ob[i], ob[i + 1], ib[i + 1]], c)
        emit([ib[i], ib[i + 1], it[i + 1], it[i]], c)
        emit([ob[i], ob[i + 1], ot[i + 1], ot[i]], c)
    emit([ib[0], ob[0], ot[0], it[0]], ctr(0))
    emit([ib[-1], ob[-1], ot[-1], it[-1]], ctr(n - 2))


def beam(mb, a, b, w, d, name, base=3, x_hint=(1, 0, 0)):
    a, b = Vector(a), Vector(b)
    M = K.frame_matrix((a + b) / 2, b - a, x_hint)
    KK.box_m(mb, M, (w, (b - a).length, d), name, base, bevel=0)


def fcyl(mb, a, b, r, sides, name, base=3, r2=None, cap_name=None, phase=0.0, top=True, bottom=True):
    """Zylinder/Kegelstumpf mit flachen Deckeln."""
    a, b = Vector(a), Vector(b)
    rings = K.add_tube(mb, [a, b], [r, r if r2 is None else r2], sides, lambda k, i: C(name, base), phase=phase)
    cn = cap_name or name
    if top:
        K.add_disc(mb, rings[-1], b, a, [], C(cn, base + 1))
    if bottom:
        K.add_disc(mb, rings[0], a, b, [], C(cn, base - 1))


def arc(cx, cy, r, a0, a1, n):
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def fb(mb, F, u, off, z, su, sn, sz, name, base=3, emit=False, bevel=0.0):
    """Quader an einer Fassade F = (achse 'x'|'y', ebene, vorzeichen): u entlang, off aus der Wand."""
    ax, p, s = F
    if ax == 'y':
        box(mb, (u, p + s * (off), z), (su, sn, sz), name, base, bevel=bevel, emit=emit)
    else:
        box(mb, (p + s * (off), u, z), (sn, su, sz), name, base, bevel=bevel, emit=emit)


def window(mb, F, u, z, w, h, frame='white', glass='glass', cross=True, sill=None, shutters=None,
           flowers=None, fbox='white'):
    fb(mb, F, u, 0.03, z, w + 0.2, 0.06, h + 0.2, frame, 3)
    fb(mb, F, u, 0.05, z, w, 0.06, h, glass)
    if cross:
        fb(mb, F, u, 0.09, z, 0.07, 0.04, h, frame, 4)
        fb(mb, F, u, 0.09, z + h * 0.18, w, 0.04, 0.07, frame, 4)
    if sill:
        fb(mb, F, u, 0.1, z - h / 2 - 0.12, w + 0.34, 0.2, 0.07, sill, 4)
    if shutters:
        for sg in (-1, 1):
            fb(mb, F, u + sg * (w / 2 + 0.33), 0.05, z, 0.42, 0.06, h + 0.1, shutters)
    if flowers:
        fb(mb, F, u, 0.18, z - h / 2 - 0.3, w + 0.1, 0.32, 0.3, fbox, 3)
        fb(mb, F, u, 0.18, z - h / 2 - 0.1, w - 0.05, 0.24, 0.14, flowers, 3, bevel=0.3)


def door(mb, F, u, z0, w, h, color, frame='white', knob=True, base=3):
    fb(mb, F, u, 0.03, z0 + (h + 0.12) / 2, w + 0.24, 0.06, h + 0.12, frame, 3)
    fb(mb, F, u, 0.06, z0 + h / 2, w, 0.06, h, color, base)
    if knob:
        fb(mb, F, u + w * 0.36, 0.11, z0 + h * 0.48, 0.08, 0.06, 0.08, 'chrome')


def gable_roof(mb, x0, x1, y0, y1, ze, rise, ov, thick, name, base=3, ridge='x', ridge_name=None,
               side_ov=0.0):
    """Satteldach aus zwei geneigten Platten. ridge='x': First entlang X (Traufe vorne/hinten)."""
    if ridge == 'x':
        D, c = (y1 - y0) / 2, (y0 + y1) / 2
        along = x1 - x0 + 2 * side_ov
        mx = (x0 + x1) / 2
    else:
        D, c = (x1 - x0) / 2, (x0 + x1) / 2
        along = y1 - y0 + 2 * side_ov
        my = (y0 + y1) / 2
    a = math.atan2(rise, D)
    for s in (-1, 1):
        e = (c + s * (D + ov), ze - rise * ov / D)
        r = (c, ze + rise)
        mid = ((e[0] + r[0]) / 2, (e[1] + r[1]) / 2)
        L = math.hypot(e[0] - r[0], e[1] - r[1]) + 0.04
        if ridge == 'x':
            M = Matrix.Translation((mx, mid[0], mid[1])) @ Matrix.Rotation(-s * a, 4, 'X')
            KK.box_m(mb, M, (along, L, thick), name, base, bevel=0, offset=(0, 0, thick / 2))
        else:
            M = Matrix.Translation((mid[0], my, mid[1])) @ Matrix.Rotation(s * a, 4, 'Y')
            KK.box_m(mb, M, (L, along, thick), name, base, bevel=0, offset=(0, 0, thick / 2))
    rz = ze + rise + thick / math.cos(a) - 0.02
    if ridge == 'x':
        box(mb, ((x0 + x1) / 2, c, rz), (along + 0.04, 0.28, 0.16), ridge_name or name, base - 1, bevel=0)
    else:
        box(mb, (c, (y0 + y1) / 2, rz), (0.28, along + 0.04, 0.16), ridge_name or name, base - 1, bevel=0)


def ball_tree(mb, x, y, z, h=2.6, r=0.85):
    cyl(mb, (x, y, z), (x, y, z + h - r), 0.09, 5, 'wood_dark', cap=False)
    K.add_shape(mb, K.ico(1), (x, y, z + h - r * 0.85), (r, r, r), None,
                lambda n: C('green', 3 + (1 if n.z > 0.45 else 0) - (1 if n.z < -0.45 else 0)), smooth=False)


def hedge(mb, x0, x1, y0, y1, h=0.9, z=G):
    bx(mb, x0, x1, y0, y1, z, z + h, 'green', 2, bevel=0.35)


def flower_bed(mb, x0, x1, y0, y1, z=G, colors=('pink', 'coral')):
    bx(mb, x0, x1, y0, y1, z, z + 0.18, 'white', 3)
    bx(mb, x0 + 0.08, x1 - 0.08, y0 + 0.08, y1 - 0.08, z + 0.18, z + 0.2, 'wood_dark')
    n = max(2, int(round((x1 - x0) / 0.7)))
    for i in range(n):
        x = x0 + (x1 - x0) * (i + 0.5) / n
        box(mb, (x, (y0 + y1) / 2, z + 0.3), (0.38, min(0.4, y1 - y0 - 0.2), 0.22), colors[i % len(colors)],
            bevel=0.3)


def flagpole(mb, x, y, z, h=9.0, flag='turq'):
    bx(mb, x - 0.3, x + 0.3, y - 0.3, y + 0.3, z, z + 0.25, 'concrete', 4)
    cyl(mb, (x, y, z + 0.25), (x, y, z + h), 0.07, 8, 'chrome', cap=False)
    K.add_shape(mb, K.ico(0), (x, y, z + h + 0.08), (0.12,) * 3, None, lambda n: C('ochre', 5), smooth=False)
    bx(mb, x + 0.07, x + 2.0, y - 0.025, y + 0.025, z + h - 1.3, z + h - 0.1, flag, 3)


def fascia(mb, x0, x1, y0, y1, z0, z1, name, base=3, t=0.3, roof='concrete'):
    """Flachdach (grau) mit umlaufender Attika/Blende in Akzentfarbe."""
    bx(mb, x0 + t, x1 - t, y0 + t, y1 - t, z0, z0 + 0.12, roof, 4)
    bx(mb, x0, x1, y1 - t, y1, z0, z1, name, base)
    bx(mb, x0, x1, y0, y0 + t, z0, z1, name, base)
    bx(mb, x0, x0 + t, y0 + t, y1 - t, z0, z1, name, base)
    bx(mb, x1 - t, x1, y0 + t, y1 - t, z0, z1, name, base)


def lot(mb, w, d, name='grass', base=3):
    bx(mb, -w / 2, w / 2, -d / 2, d / 2, 0, G, name, base)


# ------------------------------------------------------------------ Gebaeude

def build_admin():
    mb = K.MB()
    W, D = 20.0, 16.0
    lot(mb, W, D)
    y0, y1, H = -6.0, 3.0, 7.2
    zt = G + H
    # Plaza + Weg
    bx(mb, -3.2, 3.2, y1, D / 2, G, G + 0.03, 'concrete', 5)
    # Korpus, Sockel, Geschossband, Attika
    bx(mb, -7, 7, y0, y1, G, zt, 'cream', 3)
    bx(mb, -7.05, 7.05, y0 - 0.05, y1 + 0.05, G, G + 0.5, 'concrete', 3)
    bx(mb, -7.06, 7.06, y0 - 0.06, y1 + 0.06, G + 3.5, G + 3.75, 'white', 3)
    for s in (-1, 1):
        bx(mb, -7.1, 7.1, (y1 if s > 0 else y0) - 0.15, (y1 if s > 0 else y0) + 0.15, zt, zt + 0.4, 'white', 3)
        bx(mb, s * 7 - 0.15, s * 7 + 0.15, y0 + 0.15, y1 - 0.15, zt, zt + 0.4, 'white', 3)
    # Dachaufbauten
    bx(mb, -5.5, -3.5, -4.5, -2.5, zt, zt + 1.0, 'steel', 5)
    bx(mb, 3.5, 5.5, -4.5, -2.5, zt, zt + 1.0, 'steel', 5)
    for x in (-4.5, 4.5):
        bx(mb, x - 0.7, x + 0.7, -4.4, -2.6, zt + 1.0, zt + 1.08, 'steel', 2)
    # Glasfront (Mittelrisalit), 2 Geschosse
    bx(mb, -3.1, 3.1, y1, y1 + 0.25, G, zt, 'glass', 3)
    for x in (-3.0, -1.5, 1.5, 3.0):
        bx(mb, x - 0.07, x + 0.07, y1 + 0.2, y1 + 0.32, G, zt, 'white', 4)
    bx(mb, -0.07, 0.07, y1 + 0.2, y1 + 0.32, G + 2.8, zt, 'white', 4)
    for z in (G + 3.62, zt - 0.06):
        bx(mb, -3.1, 3.1, y1 + 0.2, y1 + 0.32, z - 0.07, z + 0.07, 'white', 4)
    bx(mb, -3.25, 3.25, y1 - 0.1, y1 + 0.4, zt, zt + 0.7, 'white', 4)
    # Eingang: Glas-Doppeltuer, Vordach, Stufe
    bx(mb, -1.2, 1.2, y1 + 0.2, y1 + 0.34, G, G + 2.7, 'white', 4)
    bx(mb, -1.05, 1.05, y1 + 0.25, y1 + 0.4, G + 0.15, G + 2.55, 'glass_dark')
    bx(mb, -0.03, 0.03, y1 + 0.38, y1 + 0.44, G + 0.15, G + 2.55, 'white', 4)
    for x in (-0.25, 0.25):
        bx(mb, x - 0.03, x + 0.03, y1 + 0.42, y1 + 0.48, G + 0.9, G + 1.5, 'chrome')
    bx(mb, -2.6, 2.6, y1 + 0.25, y1 + 2.6, G + 3.0, G + 3.25, 'white', 3)
    for x in (-2.3, 2.3):
        cyl(mb, (x, y1 + 2.35, G), (x, y1 + 2.35, G + 3.0), 0.08, 6, 'white', cap=False)
    bx(mb, -1.8, 1.8, y1 + 0.25, y1 + 1.0, G, G + 0.15, 'concrete', 4)
    # Fenster
    Ff = ('y', y1, 1)
    for x in (-5.6, -4.3, 4.3, 5.6):
        for z in (G + 1.95, G + 5.55):
            window(mb, Ff, x, z, 1.0, 1.6, cross=False, flowers='pink' if z < 3 else None)
    for s in (-1, 1):
        Fs = ('x', s * 7, s)
        for y in (-4.0, -1.5, 1.0):
            for z in (G + 1.95, G + 5.55):
                window(mb, Fs, y, z, 1.4, 1.6, cross=False)
    Fb = ('y', y0, -1)
    for x in (-4.5, -1.5, 1.5, 4.5):
        for z in (G + 1.95, G + 5.55):
            fb(mb, Fb, x, 0.03, z, 1.6, 0.06, 1.8, 'white', 3)
            fb(mb, Fb, x, 0.05, z, 1.4, 0.06, 1.6, 'glass')
    # Fahnenmast in rundem Pflanzbeet auf der Plaza (Fahne ohne Logo)
    py = 6.0
    fcyl(mb, (0, py, G), (0, py, G + 0.45), 1.1, 12, 'white', 3, top=False, bottom=False)
    fcyl(mb, (0, py, G + 0.45), (0, py, G + 0.6), 0.95, 12, 'pink', 3, cap_name='coral', bottom=False)
    flagpole(mb, 0, py, G + 0.6, h=9.5, flag='turq')
    # symmetrische Hecken, Baeume, Beete
    for s in (-1, 1):
        hedge(mb, s * 3.6, s * 9.6, 7.1, 7.7) if s > 0 else hedge(mb, -9.6, -3.6, 7.1, 7.7)
        flower_bed(mb, *sorted((s * 3.5, s * 6.8)), y1 + 0.35, y1 + 1.15)
        ball_tree(mb, s * 5.2, 5.2, G)
        ball_tree(mb, s * 8.4, 5.2, G)
        hedge(mb, *sorted((s * 7.4, s * 9.6)), -7.6, 2.6, h=0.9)
    o = KK.build(mb, 'town_admin')
    return {'name': 'town_admin', 'obj': o, 'view': ((0, 0, 4.2), 30), 'human_x': 10.8, 'front_y': 8.3}


def picnic_table(mb, x, y, z):
    bx(mb, x - 0.9, x + 0.9, y - 0.4, y + 0.4, z + 0.72, z + 0.78, 'wood_light', 3)
    for s in (-1, 1):
        bx(mb, x - 0.9, x + 0.9, y + s * 0.62 - 0.14, y + s * 0.62 + 0.14, z + 0.42, z + 0.47, 'wood_light', 2)
        bx(mb, x + s * 0.7 - 0.05, x + s * 0.7 + 0.05, y - 0.7, y + 0.7, z, z + 0.72, 'navy', 3)


def build_canteen():
    mb = K.MB()
    W, D = 16.0, 16.0
    lot(mb, W, D)
    y0, y1, H = -6.5, 1.5, 3.8
    zt = G + H
    bx(mb, -6, 6, y0, y1, G, zt, 'cream', 3)
    bx(mb, -6.05, 6.05, y0 - 0.05, y1 + 0.05, G, G + 0.4, 'concrete', 3)
    fascia(mb, -6.15, 6.15, y0 - 0.15, y1 + 0.15, zt - 0.1, zt + 0.5, 'coral', 3)
    # Kuechenabluft + Lueftung auf dem Dach
    for x in (-3.5, 3.5):
        fcyl(mb, (x, -4.5, zt), (x, -4.5, zt + 1.1), 0.35, 8, 'steel', 5)
        fcyl(mb, (x, -4.5, zt + 1.1), (x, -4.5, zt + 1.35), 0.5, 8, 'steel', 3)
    bx(mb, -1.2, 1.2, -5.5, -3.8, zt, zt + 0.8, 'steel', 5)
    # Front: grosse Fenster, Doppeltuer
    Ff = ('y', y1, 1)
    door(mb, Ff, 0, G + 0.15, 1.8, 2.4, 'turq')
    fb(mb, Ff, 0, 0.12, G + 1.35, 0.04, 0.06, 2.4, 'white', 4)
    for x in (-4.4, -2.3, 2.3, 4.4):
        window(mb, Ff, x, G + 1.75, 1.7, 2.0, cross=False)
    for s in (-1, 1):
        Fs = ('x', s * 6, s)
        for y in (-4.5, -1.5):
            window(mb, Fs, y, G + 2.0, 1.6, 1.3, cross=True)
    Fb = ('y', y0, -1)
    door(mb, Fb, 3.5, G + 0.1, 1.0, 2.1, 'steel', base=4)
    bx(mb, -5.6, -2.4, y0 - 1.2, y0 - 0.05, G, G + 1.1, 'turq', 2)   # Muellbox hinten
    # Terrasse + Vordach mit Volant
    bx(mb, -6.6, 6.6, y1, 7.2, G, G + 0.15, 'wood_light', 4)
    zc = G + 3.25
    bx(mb, -6.4, 6.4, y1, 6.7, zc, zc + 0.22, 'turq', 3)
    for i in range(22):
        x0 = -6.4 + i * (12.8 / 22)
        bx(mb, x0, x0 + 12.8 / 22, 6.66, 6.72, zc - 0.32, zc, 'white' if i % 2 else 'turq', 3)
    for s in (-1, 1):
        bx(mb, s * 6.4 - 0.03, s * 6.4 + 0.03, y1, 6.7, zc - 0.32, zc, 'turq', 2)
    for x in (-6.0, -2.0, 2.0, 6.0):
        cyl(mb, (x, 6.35, G + 0.15), (x, 6.35, zc), 0.08, 6, 'white', cap=False)
    for x in (-3.6, 3.6):
        for y in (3.0, 5.1):
            picnic_table(mb, x, y, G + 0.15)
    # Pflanzkuebel an der Terrassenkante, symmetrisch
    for s in (-1, 1):
        bx(mb, *sorted((s * 1.4, s * 5.8)), 7.25, 7.85, G, G + 0.45, 'white', 3)
        hedge(mb, *sorted((s * 1.5, s * 5.7)), 7.35, 7.75, h=0.55, z=G + 0.45)
        ball_tree(mb, s * 7.2, 6.8, G, h=2.4, r=0.7)
    # leere Menue-Tafel neben der Tuer
    bx(mb, 1.25, 1.85, y1 + 0.35, y1 + 0.42, G + 0.15, G + 1.35, 'navy', 3)
    bx(mb, 1.3, 1.8, y1 + 0.42, y1 + 0.44, G + 0.5, G + 1.3, 'white', 4)
    o = KK.build(mb, 'town_canteen')
    return {'name': 'town_canteen', 'obj': o, 'view': ((0, 0, 2.4), 25), 'human_x': 8.8, 'front_y': 8.3}


def fuel_pump(mb, x, y, z):
    bx(mb, x - 0.45, x + 0.45, y - 0.3, y + 0.3, z, z + 1.7, 'white', 3, bevel=0.15)
    bx(mb, x - 0.5, x + 0.5, y - 0.35, y + 0.35, z + 1.7, z + 2.0, 'coral', 3, bevel=0.2)
    for s in (-1, 1):
        bx(mb, x - 0.3, x + 0.3, y + s * 0.3 - 0.03, y + s * 0.3 + 0.03, z + 1.15, z + 1.45, 'glass_dark')
        bx(mb, x - 0.32, x + 0.32, y + s * 0.3 - 0.03, y + s * 0.3 + 0.03, z + 0.3, z + 0.8, 'coral', 4)
        bx(mb, x + s * 0.47 - 0.04, x + s * 0.47 + 0.04, y - 0.08, y + 0.08, z + 0.9, z + 1.2, 'navy')
        K.add_tube(mb, [(x + s * 0.5, y, z + 1.0), (x + s * 0.65, y + 0.1, z + 0.5),
                        (x + s * 0.55, y + 0.1, z + 0.2)], [0.03] * 3, 4, lambda k, i: C('black'))


def build_gas_station():
    mb = K.MB()
    W, D = 18.0, 16.0
    lot(mb, W, D, 'asphalt', 3)
    # Gehwegstreifen hinten + Shop
    bx(mb, -9, 9, -8, -2.2, G, G + 0.12, 'concrete', 4)
    zs = G + 0.12
    sy0, sy1 = -7.4, -3.2
    bx(mb, -4.2, 4.2, sy0, sy1, zs, zs + 3.4, 'white', 3)
    fascia(mb, -4.3, 4.3, sy0 - 0.1, sy1 + 0.1, zs + 3.4, zs + 3.95, 'coral', 3)
    for yy in (sy1 + 0.1, sy0 - 0.1):
        bx(mb, -4.32, 4.32, yy - 0.02, yy + 0.02, zs + 3.55, zs + 3.7, 'ochre', 3)
    Ff = ('y', sy1, 1)
    bx(mb, -3.4, 3.4, sy1, sy1 + 0.06, zs + 0.3, zs + 2.8, 'white', 4)
    bx(mb, -3.3, 3.3, sy1 + 0.02, sy1 + 0.1, zs + 0.4, zs + 2.7, 'glass')
    for x in (-2.2, -1.1, 1.1, 2.2):
        bx(mb, x - 0.05, x + 0.05, sy1 + 0.06, sy1 + 0.14, zs + 0.4, zs + 2.7, 'white', 4)
    door(mb, Ff, 0, zs, 1.6, 2.4, 'glass_dark', knob=False)
    fb(mb, Ff, 0, 0.11, zs + 1.2, 0.05, 0.06, 2.4, 'white', 4)
    bx(mb, -4.0, 4.0, sy1, sy1 + 1.4, zs + 2.95, zs + 3.1, 'white', 4)   # schmales Vordach
    bx(mb, 2.0, 3.6, sy0 - 0.9, sy0, zs, zs + 1.6, 'steel', 5)            # Kuehlaggregat
    for s in (-1, 1):
        bx(mb, *sorted((s * 4.7, s * 8.6)), -3.0, -2.4, zs, zs + 0.35, 'white', 3)
        hedge(mb, *sorted((s * 4.8, s * 8.5)), -2.95, -2.45, h=0.5, z=zs + 0.35)
    # Parkmarkierungen
    for x in (5.0, 6.8, 8.6):
        bx(mb, x - 0.06, x + 0.06, -7.6, -4.4, zs, zs + 0.01, 'road_white')
    # Zapfinsel, 2 Zapfsaeulen, Dach
    cy = 3.0
    bx(mb, -4.8, 4.8, cy - 0.75, cy + 0.75, G, G + 0.22, 'concrete', 4, bevel=0.2)
    zi = G + 0.22
    for x in (-1.7, 1.7):
        fuel_pump(mb, x, cy, zi)
    for x in (-4.4, 4.4):
        cyl(mb, (x, cy, zi), (x, cy, zi + 1.0), 0.12, 8, 'road_yellow')
    for x in (-3.4, 3.4):
        bx(mb, x - 0.25, x + 0.25, cy - 0.25, cy + 0.25, zi, G + 5.0, 'white', 3)
        bx(mb, x - 0.3, x + 0.3, cy - 0.3, cy + 0.3, zi, zi + 0.6, 'steel', 3)
    zc = G + 5.0
    bx(mb, -5.6, 5.6, -0.6, 6.6, zc, zc + 0.75, 'white', 3)
    bx(mb, -5.62, 5.62, -0.62, 6.62, zc + 0.25, zc + 0.5, 'ochre', 3)
    for x in (-3.0, 3.0):
        bx(mb, x - 1.6, x + 1.6, cy - 2.0, cy + 2.0, zc - 0.05, zc, 'light', emit=True)
    # leerer Preis-Pylon (keine Schrift)
    px, py = 7.4, 6.6
    bx(mb, px - 0.7, px + 0.7, py - 0.25, py + 0.25, G, G + 5.6, 'white', 3)
    bx(mb, px - 0.75, px + 0.75, py - 0.3, py + 0.3, G + 5.6, G + 6.1, 'coral', 3)
    for i in range(3):
        z = G + 3.0 + i * 0.75
        bx(mb, px - 0.55, px + 0.55, py + 0.25, py + 0.29, z, z + 0.5, 'navy', 3)
    bx(mb, px - 0.9, px + 0.9, py - 0.45, py + 0.45, G, G + 0.35, 'concrete', 3)
    # Fahrbahnpfeile (Richtung) als Streifen
    for x in (-6.8, 6.8):
        bx(mb, x - 0.08, x + 0.08, -1.5, 7.5, G, G + 0.01, 'road_white')
    o = KK.build(mb, 'town_gas_station')
    return {'name': 'town_gas_station', 'obj': o, 'view': ((0, 0, 2.8), 26), 'human_x': 10.0, 'front_y': 8.3}


def lumber_stack(mb, x, y, z, length=2.8, depth=1.2):
    bx(mb, x - length / 2, x + length / 2, y - depth / 2, y + depth / 2, z, z + 0.14, 'wood_dark', 3)
    zz = z + 0.14
    for k in range(3):
        bx(mb, x - length / 2, x + length / 2, y - depth / 2, y + depth / 2, zz, zz + 0.34, 'wood_light',
           3 + (k % 2))
        zz += 0.34
        if k < 2:
            for s in (-1, 1):
                bx(mb, x + s * length * 0.35 - 0.05, x + s * length * 0.35 + 0.05, y - depth / 2, y + depth / 2,
                   zz, zz + 0.08, 'wood_dark', 4)
            zz += 0.08


def build_trader():
    mb = K.MB()
    W, D = 22.0, 18.0
    lot(mb, W, D, 'concrete', 3)
    for s in (-1, 1):
        bx(mb, *sorted((s * 10.0, s * 11.0)), -9, 9, G, G + 0.03, 'grass')
        hedge(mb, *sorted((s * 10.1, s * 10.9)), -8.8, 3.5, h=1.0, z=G + 0.03)
    x0, x1, y0, y1, H = -7.0, 7.0, -8.0, 1.5, 6.0
    zt = G + H
    bx(mb, x0, x1, y0, y1, G, zt, 'wood_light', 3)
    bx(mb, x0 - 0.05, x1 + 0.05, y0 - 0.05, y1 + 0.05, G, G + 0.6, 'concrete', 2)
    for sx in (-1, 1):
        for sy in (y0, y1):
            bx(mb, sx * 7 - 0.15, sx * 7 + 0.15, sy - 0.15, sy + 0.15, G, zt, 'wood_dark', 3)
    # Lattung (vertikal)
    for x in (-6.0, -4.6, 4.6, 6.0):
        bx(mb, x - 0.06, x + 0.06, y1, y1 + 0.06, G + 0.6, zt, 'wood', 3)
    for s in (-1, 1):
        for y in (-6.6, -5.2, -3.8, -2.4, -1.0, 0.4):
            bx(mb, s * 7, s * 7 + s * 0.06, y - 0.06, y + 0.06, G + 0.6, zt, 'wood', 3) if s > 0 else \
                bx(mb, -7.06, -7.0, y - 0.06, y + 0.06, G + 0.6, zt, 'wood', 3)
    # Giebel + Dach (First entlang Y, Giebel vorne)
    prism(mb, [(x0, y0, zt), (x1, y0, zt), (0, y0, zt + 2.4)], (0, y1 - y0, 0), 'wood_light', 4)
    gable_roof(mb, x0, x1, y0, y1, zt, 2.4, 0.5, 0.22, 'coral', 2, ridge='y', ridge_name='coral', side_ov=0.4)
    # Oberlicht-Fenster seitlich + Giebelfenster
    for s in (-1, 1):
        Fs = ('x', s * 7, s)
        for y in (-5.9, -3.1, -0.3):
            window(mb, Fs, y, G + 4.6, 1.8, 0.8, cross=False)
    fcyl(mb, (0, y1, zt + 1.0), (0, y1 + 0.12, zt + 1.0), 0.55, 10, 'white', 3)
    fcyl(mb, (0, y1 + 0.1, zt + 1.0), (0, y1 + 0.16, zt + 1.0), 0.42, 10, 'glass', 3)
    # Laderampe mit Rolltor
    dz = G + 1.2
    bx(mb, -5, 5, y1, 4.0, G, dz, 'concrete', 3)
    bx(mb, -5, 5, 3.85, 4.02, dz - 0.04, dz + 0.01, 'signal', 3)
    for x in (-2.0, 2.0):
        bx(mb, x - 0.3, x + 0.3, 4.0, 4.18, G + 0.5, G + 1.0, 'black')
    Ff = ('y', y1, 1)
    fb(mb, Ff, 0, 0.04, dz + 2.1, 5.4, 0.08, 4.2, 'navy', 3)
    fb(mb, Ff, 0, 0.09, dz + 2.0, 5.0, 0.06, 4.0, 'steel', 4)
    for i in range(6):
        fb(mb, Ff, 0, 0.13, dz + 0.35 + i * 0.66, 4.9, 0.04, 0.1, 'steel', 3)
    fb(mb, Ff, 0, 0.35, dz + 4.35, 5.4, 0.5, 0.45, 'navy', 3)
    # Treppe rechts, Rampe links
    for i in range(4):
        bx(mb, 5.0 + i * 0.35, 6.4, y1 + 0.1, 4.0, G, dz - i * 0.3, 'concrete', 4)
    beam(mb, (5.1, 3.85, dz + 0.9), (6.4, 3.85, G + 0.9), 0.06, 0.06, 'signal', 3, x_hint=(0, 1, 0))
    for x, z in ((5.1, dz), (6.3, G + 0.3)):
        cyl(mb, (x, 3.85, z), (x, 3.85, z + 0.9), 0.04, 5, 'signal', cap=False)
    prism(mb, [(-5, y1 + 0.1, G), (-5, y1 + 0.1, dz), (-9.0, y1 + 0.1, G)], (0, 4.0 - y1 - 0.1, 0), 'concrete', 2)
    # Personaltuer (Seite rechts)
    door(mb, ('x', 7.0, 1), -1.6, G + 0.6, 1.0, 2.1, 'navy')
    bx(mb, 7.0, 7.9, -2.3, -0.9, G, G + 0.6, 'concrete', 4)
    # Holzstapel + Rundholz
    for x in (-8.0, 8.0):
        for y in (5.6, 7.6):
            lumber_stack(mb, x, y, G)
    for x in (-3.5, 3.5):
        lumber_stack(mb, x, 7.6, G, length=2.4, depth=1.0)
    for j, (yy, zz) in enumerate(((-4.6, 0.32), (-3.95, 0.32), (-3.3, 0.32), (-4.27, 0.88), (-3.62, 0.88))):
        K.add_tube(mb, [(-8.6, yy - 2.0, G + zz), (-8.6, yy + 2.0, G + zz)], [0.3, 0.3], 7,
                   lambda k, i, j=j: C('wood', 2 + (k % 2)), cap_cell=C('wood_light', 5),
                   cap_start_cell=C('wood_light', 5), ref_up=(0, 0, 1), phase=0.3 * j)
    o = KK.build(mb, 'town_trader')
    return {'name': 'town_trader', 'obj': o, 'view': ((0, 0, 3.4), 32), 'human_x': 12.2, 'front_y': 9.3}


def build_worker_house(variant):
    a = variant == 'a'
    walls = 'cream' if a else 'white'
    wb = 3
    door_c = 'turq' if a else 'navy'
    flowers = 'pink' if a else 'coral'
    mb = K.MB()
    W, D = 7.0, 13.0
    lot(mb, W, D)
    y0, y1 = -5.5, 2.5
    HW = 3.46
    zf = G + 0.45
    ze = zf + 5.8
    bx(mb, -3.5, 3.5, y0 - 0.04, y1 + 0.04, G, zf, 'concrete', 3)
    bx(mb, -HW, HW, y0, y1, zf, ze, walls, wb)
    bx(mb, -HW - 0.02, HW + 0.02, y0 - 0.03, y1 + 0.03, zf + 2.85, zf + 3.0, 'white', 3)
    prism(mb, [(-HW, y0, ze), (-HW, y1, ze), (-HW, (y0 + y1) / 2, ze + 2.4)], (2 * HW, 0, 0), walls, wb)
    gable_roof(mb, -3.5, 3.5, y0, y1, ze, 2.4, 0.45, 0.2, 'steel', 3, ridge='x')
    Ff = ('y', y1, 1)
    dx = -1.7
    door(mb, Ff, dx, zf, 1.0, 2.15, door_c)
    window(mb, Ff, 1.3, zf + 1.4, 1.8, 1.4, sill='white', shutters=None if a else 'turq')
    for x in (dx, 1.3):
        window(mb, Ff, x, zf + 4.4, 1.1, 1.25, flowers=flowers, shutters=None if a else 'turq')
    Fb = ('y', y0, -1)
    for x in (-1.5, 1.5):
        for z in (zf + 1.4, zf + 4.4):
            fb(mb, Fb, x, 0.03, z, 1.3, 0.06, 1.4, 'white', 3)
            fb(mb, Fb, x, 0.05, z, 1.1, 0.06, 1.2, 'glass')
    door(mb, Fb, 0, zf, 0.9, 2.1, 'white', knob=False)
    # Stufen + Vordach
    bx(mb, dx - 0.7, dx + 0.7, y1, y1 + 0.5, G, G + 0.3, 'concrete', 4)
    bx(mb, dx - 0.7, dx + 0.7, y1, y1 + 0.9, G, G + 0.15, 'concrete', 4)
    if a:
        bx(mb, dx - 0.85, dx + 0.85, y1, y1 + 1.0, zf + 2.5, zf + 2.65, 'white', 3)
        for s in (-1, 1):
            beam(mb, (dx + s * 0.75, y1 + 0.02, zf + 2.0), (dx + s * 0.75, y1 + 0.8, zf + 2.5), 0.06, 0.06,
                 'white', 3)
        # Schornstein
        bx(mb, 1.8, 2.4, -2.6, -1.9, ze + 1.0, ze + 3.2, 'rust', 3)
        bx(mb, 1.72, 2.48, -2.68, -1.82, ze + 3.2, ze + 3.32, 'concrete', 3)
    else:
        for s in (-1, 1):
            cyl(mb, (dx + s * 0.7, y1 + 1.0, G + 0.15), (dx + s * 0.7, y1 + 1.0, zf + 2.4), 0.06, 6, 'white',
                cap=False)
        prism(mb, [(dx - 0.85, y1, zf + 2.4), (dx + 0.85, y1, zf + 2.4), (dx, y1, zf + 3.0)], (0, 1.1, 0),
              'white', 3)
        gable_roof(mb, dx - 0.85, dx + 0.85, y1, y1 + 1.1, zf + 2.4, 0.6, 0.12, 0.08, 'steel', 3, ridge='y',
                   side_ov=0.05)
        # zwei Solarpaneele auf der Vorderseite des Dachs ("gruene" Fassade)
        ang = math.atan2(2.4, 4.0)
        for x in (-1.2, 1.2):
            yc = 0.5
            zc = ze + 2.4 * (1 - (yc - (y0 + y1) / 2) / 4.0) + 0.2 + 0.06
            M = Matrix.Translation((x, yc, zc)) @ Matrix.Rotation(-ang, 4, 'X')
            KK.box_m(mb, M, (2.0, 1.5, 0.06), 'navy', 3, bevel=0)
    # Vorgarten: Weg, Hecken, Briefkasten, Kugelbaum
    bx(mb, dx - 0.6, dx + 0.6, y1 + 0.9, D / 2, G, G + 0.03, 'concrete', 5)
    hedge(mb, -3.4, dx - 0.75, 6.0, 6.45, h=0.8)
    hedge(mb, dx + 0.75, 3.4, 6.0, 6.45, h=0.8)
    hedge(mb, 3.0, 3.45, y1 + 0.2, 6.0, h=0.8)
    cyl(mb, (dx + 1.0, 5.6, G), (dx + 1.0, 5.6, G + 1.0), 0.04, 5, 'steel', cap=False)
    bx(mb, dx + 0.82, dx + 1.18, 5.4, 5.85, G + 1.0, G + 1.28, door_c, 3, bevel=0.2)
    ball_tree(mb, 1.4, 4.3, G, h=2.3, r=0.7)
    flower_bed(mb, -0.6, 2.6, y1 + 0.25, y1 + 0.75, colors=(flowers, 'white') if a else (flowers, 'road_yellow'))
    o = KK.build(mb, 'town_worker_house_' + variant)
    return {'name': 'town_worker_house_' + variant, 'obj': o, 'view': ((0, 0, 3.6), 19.5), 'human_x': 4.6,
            'front_y': 6.8}


def build_water_tower():
    mb = K.MB()
    W = 11.0
    lot(mb, W, W)
    b, t, ZT = 3.4, 2.5, G + 12.0
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(mb, sx * b - 0.45, sx * b + 0.45, sy * b - 0.45, sy * b + 0.45, G, G + 0.35, 'concrete', 4)
            beam(mb, (sx * b, sy * b, G), (sx * t, sy * t, ZT + 0.6), 0.36, 0.36, 'white', 3)

    def at(z):
        return b + (t - b) * (z - G) / (ZT + 0.6 - G)
    for z in (G + 4.2, G + 8.2):
        h = at(z)
        for s in (-1, 1):
            bx(mb, -h, h, s * h - 0.1, s * h + 0.1, z - 0.12, z + 0.12, 'white', 2)
            bx(mb, s * h - 0.1, s * h + 0.1, -h, h, z - 0.12, z + 0.12, 'white', 2)
    for z0, z1 in ((G + 0.4, G + 4.2), (G + 4.2, G + 8.2), (G + 8.2, ZT)):
        h0, h1 = at(z0), at(z1)
        for s in (-1, 1):
            for d in (-1, 1):
                beam(mb, (-d * h0, s * (h0 + 0.04), z0), (d * h1, s * (h1 + 0.04), z1), 0.08, 0.08, 'steel', 4,
                     x_hint=(0, 1, 0))
                beam(mb, (s * (h0 + 0.04), -d * h0, z0), (s * (h1 + 0.04), d * h1, z1), 0.08, 0.08, 'steel', 4,
                     x_hint=(1, 0, 0))
    fcyl(mb, (0, 0, G), (0, 0, ZT), 0.45, 8, 'steel', 4, top=False)
    # Kessel: Boden-Kegel, Zylinder mit weissem Band, Kegeldach, Kugel
    pts = [(0, 0, ZT - 0.6), (0, 0, ZT + 0.5), (0, 0, ZT + 0.6), (0, 0, ZT + 2.6), (0, 0, ZT + 3.3),
           (0, 0, ZT + 4.8), (0, 0, ZT + 4.9)]
    rad = [0.6, 3.7, 3.8, 3.8, 3.8, 3.8, 3.7]
    cols = [C('turq', 2), C('turq', 3), C('turq', 3), C('white', 3), C('turq', 3), C('turq', 4)]
    K.add_tube(mb, pts, rad, 16, lambda k, i: cols[i], cap_start_cell=C('turq', 1))
    K.add_tube(mb, [(0, 0, ZT + 4.9), (0, 0, ZT + 5.1), (0, 0, ZT + 7.1)], [4.0, 4.0, 0.35], 16,
               lambda k, i: C('cream', 3 if i == 0 else 4), cap_start_cell=C('cream', 2),
               cap_cell=C('cream', 5))
    K.add_shape(mb, K.ico(1), (0, 0, ZT + 7.3), (0.3,) * 3, None, lambda n: C('coral', 4), smooth=False)
    # Umgang mit Gelaender
    zc = ZT + 0.45
    rings = K.add_tube(mb, [(0, 0, zc - 0.15), (0, 0, zc)], [4.6, 4.6], 16, lambda k, i: C('steel', 3))
    K.add_disc(mb, rings[-1], (0, 0, zc), (0, 0, zc - 1), [], C('steel', 5))
    K.add_disc(mb, rings[0], (0, 0, zc - 0.15), (0, 0, zc + 1), [], C('steel', 2))
    rail = []
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        p = (4.5 * math.cos(a), 4.5 * math.sin(a))
        rail.append(p)
        bx(mb, p[0] - 0.04, p[0] + 0.04, p[1] - 0.04, p[1] + 0.04, zc, zc + 1.0, 'white', 3)
    for i in range(8):
        p, q = rail[i], rail[(i + 1) % 8]
        beam(mb, (p[0], p[1], zc + 1.0), (q[0], q[1], zc + 1.0), 0.07, 0.07, 'white', 4, x_hint=(0, 0, 1))
    # Leiter vorne (+Y)
    ly = 4.75
    for x in (-0.25, 0.25):
        bx(mb, x - 0.03, x + 0.03, ly - 0.03, ly + 0.03, G, zc + 1.0, 'steel', 4)
    n = 14
    for i in range(1, n + 1):
        z = G + (zc - G) * i / (n + 1) + 0.3
        bx(mb, -0.25, 0.25, ly - 0.025, ly + 0.025, z - 0.025, z + 0.025, 'steel', 5)
    # Pumpenhaeuschen + Hecken
    bx(mb, -1.2, 1.2, -1.0, 1.0, G, G + 2.4, 'cream', 3)
    bx(mb, -1.3, 1.3, -1.1, 1.1, G + 2.4, G + 2.6, 'steel', 3)
    door(mb, ('y', 1.0, 1), 0, G, 0.9, 2.05, 'turq')
    for s in (-1, 1):
        hedge(mb, -5.3, 5.3, s * 5.05 - 0.25, s * 5.05 + 0.25) if s < 0 else None
        hedge(mb, s * 5.05 - 0.25, s * 5.05 + 0.25, -4.8, 4.8)
        hedge(mb, *sorted((s * 1.2, s * 5.3)), 4.8, 5.3)
    o = KK.build(mb, 'town_water_tower')
    return {'name': 'town_water_tower', 'obj': o, 'view': ((0, 0, 9.6), 30), 'human_x': 6.6, 'front_y': 5.8}


def billboard_material():
    m = KK.mats()[2]
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type == 'TEX_IMAGE':
            nt.nodes.remove(n)
    bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    bsdf.inputs['Base Color'].default_value = (0.95, 0.95, 0.93, 1.0)
    m.diffuse_color = (0.95, 0.95, 0.93, 1.0)
    return m


def fix_billboard_uv(obj):
    me = obj.data
    slot = [i for i, m in enumerate(me.materials) if m and m.name == 'billboard_face'][0]
    polys = [p for p in me.polygons if p.material_index == slot]
    vs = [me.vertices[v].co for p in polys for v in p.vertices]
    x0, x1 = min(v.x for v in vs), max(v.x for v in vs)
    z0, z1 = min(v.z for v in vs), max(v.z for v in vs)
    uv = me.uv_layers[0]
    for p in polys:
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            # von vorne (+Y) gesehen liegt -X rechts
            uv.data[li].uv = ((x1 - co.x) / (x1 - x0), (co.z - z0) / (z1 - z0))
    return {'faces': len(polys), 'u_range': [0, 1], 'v_range': [0, 1], 'size_m': [round(x1 - x0, 2),
                                                                                 round(z1 - z0, 2)]}


def build_billboard():
    billboard_material()
    mb = K.MB()
    bx(mb, -5.0, 5.0, -1.6, 2.0, 0, G, 'grass')
    flower_bed(mb, -4.4, 4.4, 0.9, 1.6, colors=('pink', 'white', 'coral', 'white'))
    zb, zt = G + 3.0, G + 6.6
    for x in (-2.6, 2.6):
        bx(mb, x - 0.4, x + 0.4, -0.6, 0.4, G, G + 0.3, 'concrete', 4)
        fcyl(mb, (x, -0.1, G + 0.3), (x, -0.1, zt - 0.2), 0.18, 8, 'steel', 3, top=False, bottom=False)
    # Rahmen + Rueckwand
    bx(mb, -4.2, 4.2, -0.25, 0.05, zb - 0.1, zt + 0.1, 'navy', 3)
    for z in (zb + 0.8, zt - 0.8):
        bx(mb, -3.8, 3.8, -0.4, -0.25, z - 0.08, z + 0.08, 'steel', 3)
    # Bildflaeche: Quader, dessen Vorderseite das Material billboard_face bekommt
    face_cell = C('white', 6, 'billboard')

    def cell_fn(n):
        if n.y > 0.9:
            return face_cell
        return C('white', 3 + (1 if n.z > 0.6 else 0))
    K.add_box(mb, (0, 0.09, (zb + zt) / 2), (8.0, 0.08, zt - zb), cell_fn)
    # Laufsteg mit Gelaender
    bx(mb, -4.2, 4.2, 0.05, 1.0, zb - 0.32, zb - 0.22, 'steel', 4)
    for x in (-4.1, -2.0, 0.0, 2.0, 4.1):
        bx(mb, x - 0.03, x + 0.03, 0.93, 0.99, zb - 0.22, zb + 0.75, 'signal', 3)
    bx(mb, -4.15, 4.15, 0.92, 1.0, zb + 0.72, zb + 0.78, 'signal', 3)
    for x in (-3.0, 3.0):
        beam(mb, (x, -0.1, zb - 0.3), (x, 0.9, zb - 0.3), 0.06, 0.06, 'steel', 2)
    # Strahler oben
    for x in (-2.8, 0.0, 2.8):
        beam(mb, (x, 0.05, zt + 0.05), (x, 1.1, zt + 0.45), 0.06, 0.06, 'steel', 2, x_hint=(1, 0, 0))
        bx(mb, x - 0.25, x + 0.25, 0.95, 1.35, zt + 0.35, zt + 0.55, 'navy', 3)
        bx(mb, x - 0.2, x + 0.2, 1.0, 1.3, zt + 0.32, zt + 0.35, 'light', emit=True)
    o = KK.build(mb, 'town_billboard')
    info = fix_billboard_uv(o)
    return {'name': 'town_billboard', 'obj': o, 'view': ((0, 0, 3.2), 14.5), 'human_x': 5.6, 'front_y': 2.3,
            'billboard': info}


# ------------------------------------------------------------------ Kleinteile

def build_street_lamp():
    mb = K.MB()
    bx(mb, -0.18, 0.18, -0.18, 0.18, 0, 0.35, 'concrete', 3, bevel=0.2)
    fcyl(mb, (0, 0, 0.35), (0, 0, 4.9), 0.07, 8, 'navy', 3, r2=0.055, top=False, bottom=False)
    cyl(mb, (0, 0, 0.35), (0, 0, 0.9), 0.1, 8, 'navy', cap=False, base=2)
    K.add_tube(mb, [(0, 0, 4.85), (0, 0.15, 5.05), (0, 0.6, 5.15), (0, 0.9, 5.15)], [0.055] * 4, 6,
               lambda k, i: C('navy', 3), cap_start_cell=C('navy', 3), cap_cell=C('navy', 3))
    bx(mb, -0.18, 0.18, 0.75, 1.35, 5.05, 5.22, 'navy', 4, bevel=0.25)
    bx(mb, -0.14, 0.14, 0.8, 1.3, 5.02, 5.06, 'light', emit=True)
    o = KK.build(mb, 'prop_street_lamp')
    return {'name': 'prop_street_lamp', 'obj': o, 'view': ((0, 0.3, 2.5), 7.5), 'human_x': -1.2, 'front_y': 1.6, 'label': 0.3}


def build_bench():
    mb = K.MB()
    for x in (-0.8, 0.8):
        bx(mb, x - 0.05, x + 0.05, -0.25, 0.25, 0, 0.42, 'navy', 3)
        bx(mb, x - 0.05, x + 0.05, -0.22, 0.25, 0.62, 0.67, 'navy', 4)
        bx(mb, x - 0.04, x + 0.04, 0.17, 0.23, 0.42, 0.62, 'navy', 3)
        beam(mb, (x, -0.22, 0.42), (x, -0.32, 0.92), 0.08, 0.06, 'navy', 3)
    for y in (-0.18, 0.0, 0.18):
        bx(mb, -0.95, 0.95, y - 0.075, y + 0.075, 0.42, 0.47, 'wood_light', 3)
    ang = math.atan2(0.1, 0.5)
    for z in (0.62, 0.82):
        y = -0.22 - (z - 0.42) * 0.2 - 0.04
        M = Matrix.Translation((0, y, z)) @ Matrix.Rotation(-ang, 4, 'X')
        KK.box_m(mb, M, (1.9, 0.04, 0.14), 'wood_light', 4, bevel=0)
    o = KK.build(mb, 'prop_bench')
    return {'name': 'prop_bench', 'obj': o, 'view': ((0, 0, 0.75), 4.6), 'human_x': -1.5, 'front_y': 0.5, 'label': 0.18}


def build_trash_bin():
    mb = K.MB()
    fcyl(mb, (0, 0, 0), (0, 0, 0.06), 0.24, 10, 'steel', 3, top=False)
    K.add_tube(mb, [(0, 0, 0.06), (0, 0, 0.55), (0, 0, 0.65), (0, 0, 0.82)], [0.27, 0.29, 0.29, 0.3], 10,
               lambda k, i: C('white' if i == 1 else 'turq', 3))
    rings = K.add_tube(mb, [(0, 0, 0.82), (0, 0, 0.88), (0, 0, 1.0)], [0.32, 0.32, 0.22], 10,
                       lambda k, i: C('turq', 2 if i == 0 else 4), cap_start_cell=C('turq', 1))
    K.add_disc(mb, rings[-1], (0, 0, 1.0), (0, 0, 0.5), [], C('turq', 5))
    bx(mb, -0.12, 0.12, 0.27, 0.335, 0.835, 0.87, 'black')
    o = KK.build(mb, 'prop_trash_bin')
    return {'name': 'prop_trash_bin', 'obj': o, 'view': ((-0.3, 0, 0.8), 4.0), 'human_x': -1.0, 'front_y': 0.45, 'label': 0.15}


# ------------------------------------------------------------------ Strassenkacheln

RZ, SZ = 0.05, 0.15   # Fahrbahn- und Gehweg-Oberkante
HALF, LANE = 4.0, 2.8  # Kachel-Halbbreite, Fahrbahn-Halbbreite


def road_base(mb):
    bx(mb, -HALF, HALF, -HALF, HALF, 0, RZ, 'asphalt', 3)


def mark(mb, x0, x1, y0, y1, name):
    bx(mb, x0, x1, y0, y1, RZ, RZ + 0.01, name)


def build_road_straight():
    mb = K.MB()
    road_base(mb)
    for s in (-1, 1):
        bx(mb, *sorted((s * LANE, s * HALF)), -HALF, HALF, RZ, SZ, 'concrete', 4)
        mark(mb, s * 2.55 - 0.06, s * 2.55 + 0.06, -HALF, HALF, 'road_white')
    for y in (-3.0, -1.0, 1.0, 3.0):
        mark(mb, -0.07, 0.07, y - 0.5, y + 0.5, 'road_yellow')
    o = KK.build(mb, 'road_straight_8m')
    return {'name': 'road_straight_8m', 'obj': o, 'view': ((0, 0, 0), 11), 'human_x': -4.8, 'front_y': 4.3}


def build_road_curve():
    """90-Grad-Bogen von der -Y-Kante zur +X-Kante, Drehpunkt (+4, -4)."""
    mb = K.MB()
    road_base(mb)
    T = (HALF, -HALF)
    N = 8
    # innerer Gehweg: Viertelkreis-Sektor r = 1.2
    inner_arc = arc(T[0], T[1], HALF - LANE, 180, 90, N)
    prism(mb, [(T[0], T[1], RZ)] + [(p[0], p[1], RZ) for p in inner_arc], (0, 0, SZ - RZ), 'concrete', 4)
    # aeusserer Gehweg: von r = 6.8 bis zum Kachelrand
    outer_arc = arc(T[0], T[1], HALF + LANE, 180, 90, N)
    edge = []
    for i in range(N + 1):
        a = math.radians(180 - 90 * i / N)
        ca, sa = math.cos(a), math.sin(a)
        ts = []
        if ca < -1e-9:
            ts.append((-HALF - T[0]) / ca)
        if sa > 1e-9:
            ts.append((HALF - T[1]) / sa)
        tt = min(ts)
        edge.append((T[0] + ca * tt, T[1] + sa * tt))
    ribbon(mb, outer_arc, edge, RZ, SZ, 'concrete', 4)
    # Randlinien weiss, Mittellinie gelb gestrichelt
    for r0, r1 in ((HALF - LANE + 0.19, HALF - LANE + 0.31), (HALF + LANE - 0.31, HALF + LANE - 0.19)):
        ribbon(mb, arc(T[0], T[1], r0, 180, 90, N), arc(T[0], T[1], r1, 180, 90, N), RZ, RZ + 0.01, 'road_white')
    nd = 4
    step = 90.0 / nd
    for k in range(nd):
        a0 = 180 - step * k - step * 0.25
        a1 = a0 - step * 0.5
        ribbon(mb, arc(T[0], T[1], HALF - 0.07, a0, a1, 2), arc(T[0], T[1], HALF + 0.07, a0, a1, 2), RZ,
               RZ + 0.01, 'road_yellow')
    o = KK.build(mb, 'road_curve_8m')
    return {'name': 'road_curve_8m', 'obj': o, 'view': ((0, 0, 0), 11), 'human_x': -4.8, 'front_y': 4.3}


def build_road_crossing():
    mb = K.MB()
    road_base(mb)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(mb, *sorted((sx * LANE, sx * HALF)), *sorted((sy * LANE, sy * HALF)), RZ, SZ, 'concrete', 4)
    xs = [-2.2 + i * 0.88 for i in range(6)]
    for s in (-1, 1):
        for x in xs:
            mark(mb, x - 0.22, x + 0.22, *sorted((s * 2.95, s * 3.85)), 'road_white')
            mark(mb, *sorted((s * 2.95, s * 3.85)), x - 0.22, x + 0.22, 'road_white')
    o = KK.build(mb, 'road_crossing_8m')
    return {'name': 'road_crossing_8m', 'obj': o, 'view': ((0, 0, 0), 11), 'human_x': -4.8, 'front_y': 4.3}


BUILDINGS = [build_admin, build_canteen, build_gas_station, build_trader, lambda: build_worker_house('a'),
             lambda: build_worker_house('b'), build_water_tower, build_billboard]
PROPS = [build_street_lamp, build_bench, build_trash_bin, build_road_straight, build_road_curve,
         build_road_crossing]


# ------------------------------------------------------------------ Pruefung, Export, Vorschau

def mesh_check(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    before = [f.normal.copy() for f in bm.faces]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    flipped = sum(1 for f, n in zip(bm.faces, before) if f.normal.dot(n) < 0)
    degen = sum(1 for f in bm.faces if f.calc_area() < 1e-7)
    bm.free()
    mods = len(obj.modifiers)
    return {'flipped': flipped, 'degenerate': degen, 'modifiers': mods}


def link_copy(src, name, loc, rot_z=0.0):
    o = bpy.data.objects.new(name, src.data)
    o.location = loc
    o.rotation_euler = (0, 0, rot_z)
    bpy.context.scene.collection.objects.link(o)
    return o


def render_asset(info, shots, r, prefix):
    (cx, cy, cz), w = info['view']
    ext = max(r['size_xyz'][0], r['size_xyz'][1])
    helpers = KK.preview_helpers(min(ext, 10), x=cx, front_y=info['front_y'], human_x=info['human_x'],
                                label_size=info.get('label'))
    tobj = KK.title('%s  (%d tris)' % (info['name'], r['tris']), (cx, cy, cz + w * 0.36), w * 0.04,
                    rot_z=math.radians(145))
    pth = os.path.join(TMP, '_t_%s%02d.png' % (prefix, len(shots)))
    KK.render_view((cx, cy, cz), w, (800, 640), pth)
    KK.remove([tobj] + helpers)
    shots.append(pth)


def run(do_export=True, do_preview=True):
    os.makedirs(TMP, exist_ok=True)
    os.makedirs(OUT_DIR, exist_ok=True)
    KK.clear_scene()
    reps, objs = {}, {}
    shots_b, shots_p = [], []
    for group, builders in (('b', BUILDINGS), ('p', PROPS)):
        for builder in builders:
            info = builder()
            o = info['obj']
            name = info['name']
            r = KK.report([o], BUDGET)
            r['check'] = mesh_check(o)
            if 'billboard' in info:
                r['billboard'] = info['billboard']
            if do_export:
                path = os.path.join(OUT_DIR, name + '.glb')
                KK.export([o], path, animations=False)
                r['glb'] = KK.verify_glb(path)
                r['glb_bytes'] = os.path.getsize(path)
            reps[name] = r
            objs[name] = o
            print('REPORT', name, json.dumps(r))
            if do_preview:
                render_asset(info, shots_b if group == 'b' else shots_p, r, group)
            o.hide_render = True
    if do_preview:
        # Zusammengesetzt: Strassennetz (Schleife + Kreuzung) und Reihenhauszeile
        S, Cv, X = objs['road_straight_8m'], objs['road_curve_8m'], objs['road_crossing_8m']
        tmp = [link_copy(X, 'x0', (0, 0, 0)), link_copy(S, 's1', (0, 8, 0)), link_copy(Cv, 'c1', (0, 16, 0)),
               link_copy(S, 's2', (8, 16, 0), math.pi / 2), link_copy(Cv, 'c2', (16, 16, 0), -math.pi / 2),
               link_copy(S, 's3', (16, 8, 0)), link_copy(Cv, 'c3', (16, 0, 0), math.pi),
               link_copy(S, 's4', (8, 0, 0), math.pi / 2), link_copy(S, 's5', (-8, 0, 0), math.pi / 2),
               link_copy(S, 's6', (0, -8, 0))]
        for i, (x, y) in enumerate(((5.0, 5.0), (11.0, 5.0), (5.0, 11.0), (11.0, 11.0))):
            tmp.append(link_copy(objs['prop_street_lamp'], 'l%d' % i, (x, y, 0.15), math.radians(45 + 90 * i)))
        for i, (x, y, rz) in enumerate(((8, 6.6, 0), (8, 9.4, math.pi), (6.6, 8, -math.pi / 2),
                                        (9.4, 8, math.pi / 2))):
            tmp.append(link_copy(objs['prop_bench'], 'bn%d' % i, (x, y, 0.15), rz))
        tmp.append(link_copy(objs['prop_trash_bin'], 'tb', (8, 8, 0.15)))
        pth = os.path.join(TMP, '_t_p%02d.png' % len(shots_p))
        KK.render_view((6, 5, 0), 38, (800, 640), pth, elev_deg=48)
        shots_p.append(pth)
        KK.remove(tmp)
        tmp = []
        for i, v in enumerate('abab'):
            tmp.append(link_copy(objs['town_worker_house_' + v], 'r%d' % i, (-10.5 + i * 7.0, 0, 0)))
        t = KK.title('worker houses a b a b (row)', (0, 0, 13), 1.2, rot_z=math.radians(145))
        hum = KK.human(16.0, 2.0)
        pth = os.path.join(TMP, '_t_p%02d.png' % len(shots_p))
        KK.render_view((0, 0, 4), 36, (800, 640), pth)
        shots_p.append(pth)
        KK.remove(tmp + [t, hum])
        KK.grid_images(shots_b, os.path.join(PREV_DIR, 'preview_town.png'), 4)
        KK.grid_images(shots_p, os.path.join(PREV_DIR, 'preview_town_props.png'), 4)
    with open(os.path.join(TMP, 'report.json'), 'w', encoding='utf-8') as fh:
        json.dump(reps, fh, indent=1)
    return reps


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    run('noexport' not in _args, 'nopreview' not in _args)
    print('DONE')
