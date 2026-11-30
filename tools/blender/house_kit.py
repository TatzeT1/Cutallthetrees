"""KAHLSCHLAG - modulares Holzhaus-Bauset (CC0, eigene Arbeit), prozedural mit dem gemeinsamen Kit.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/house_kit.py -- [noexport] [nopreview]

Ausgabe: assets/models/build/house/*.glb (je ein Mesh-Objekt, Name = Dateiname) und
docs/art/preview_house_kit.png. Temporaere Dateien unter build/tmp_house_kit/.

Allgemein (wie das Fundament-Set): Meter, Blender Z-up (glTF/Godot Y-up), Front = +Y (in Godot -Z),
EINE Palettentextur `build_palette` (kahl_kit.use_big_palette), max. 400 Dreiecke pro Teil,
Raster 4 m, Wandhoehe 3 m, keine Modifier, Ursprung unten.

SNAP-KONVENTIONEN
-----------------
Basishoehe B = Oberkante Fundament (z = 1.0 beim Fundament-Set) oder Boden (z = 0).
Rasterzelle = 4 x 4 m, Rasterlinien bei Vielfachen von 4 m, Zellmitte bei 4n+2.

* house_floor   Ursprung = Zellmitte auf B. 4 x 4 m (x,y in [-2, 2]), 6 cm hoch (Dielen-Oberkante
                z = 0.06). Waende stehen ebenfalls auf B und ueberdecken die Bodenkante.
* house_wall*   Ursprung = Mitte der Zellkante (Rasterlinie) auf B. Wand laeuft entlang lokal X von
                x = -2 bis +2, ist 0.20 m dick und MITTIG auf der Kantenlinie (y in [-0.1, 0.1]),
                Hoehe 3.0 m. Lokal +Y = Aussenseite (Stulpschalung, Fensterbank), -Y = Innen.
                Drehung um Z in 90-Grad-Schritten: 0 = Aussenseite +Y, 180 = -Y, -90 = +X, 90 = -X.
                Fenster: lichte Oeffnung 1.2 x 1.2 m (Bruestung 0.86 m), Rahmen bis +-0.13 m.
                Tuer: lichte Oeffnung 1.0 x 2.06 m, mittig.
* house_wall_corner  Ursprung = Rasterpunkt (Zellecke) auf B. Eckpfosten 0.30 x 0.30 x 3.0 m,
                mittig auf dem Rasterpunkt. Die Waende enden auf dem Rasterpunkt; ihre Ueberlappung
                (0.1 x 0.1 m) und die offene Aussenecke liegen komplett im Pfosten. Passt auch an
                T-Stoesse und zwischen zwei geraden Waenden (als Lisene).
* Dach (Satteldach, Neigung 40 Grad). Alle Dachteile haben ihren Ursprung auf Wandoberkante
  (B + 3.0); z = 0 des Dachteils = Wandkrone.
  - house_roof_slope  Ursprung = ZELLMITTE auf Wandkrone. Eine Dachflaeche fuer 4 m Hausbreite
                (lokal x in [-2, 2]) ueber eine 4 m tiefe Zelle: First bei y = 0 (Zellmitte),
                Traufe faellt nach +Y und steht 0.45 m ueber die Wandmittellinie (y = 2) hinaus.
                Unterkante der Dachplatte: z = (2 - y) * tan(40) -> genau 0 ueber der Wandmitte,
                1.678 m am First. Pro 4-m-Zelle zwei Stueck: Drehung 0 (Front) und 180 (Rueckseite).
                Laengere Haeuser: weitere Zellen in X anreihen (First laeuft entlang X).
                Hinweis: Hauptiefe ist damit genau eine Zelle (4 m); tiefere Haeuser sind mit
                diesem Giebel nicht vorgesehen.
  - house_roof_ridge  Ursprung = Zellmitte auf Wandkrone, Firstkappe entlang X (x in [-2, 2]).
  - house_roof_gable  Ursprung wie eine Wand (Mitte der Kantenlinie) auf Wandkrone: Dreieckiges
                Giebelfeld fuer eine 4 m breite Stirnwand (Basis x in [-2, 2], Spitze 1.678 m),
                0.2 m dick mittig auf der Kantenlinie, Aussenseite +Y. Ortgangbretter (weiss)
                liegen auf der Dachoberseite und decken die Stirnkanten der Dachflaechen ab.
                Fuer ein Haus mit First entlang X sitzen die Giebel auf den Stirnwaenden mit
                Drehung 90 (x = links) bzw. -90 (rechts).
* house_chimney Ursprung unten mittig, steht auf Wandkrone (z = 0) irgendwo im Dachraum und ragt
                durch eine Dachflaeche; Oberkante 2.75 m (ca. 0.9 m ueber dem First).
* house_porch   Ursprung = Mitte der Hauskante (Rasterlinie) am BODEN (Fundament-Unterkante),
                Drehung wie die Wand an dieser Kante. Deck 4 x 2 m mit Oberkante z = 1.0 (buendig
                mit dem Fundament-Set), Treppe (4 Stufen a 0.2 m) mittig nach +Y bis y = 2.95.
                Steht das Haus direkt auf dem Boden, Veranda um 0.94 m absenken.
* house_fence_4m Ursprung = Mitte der Kantenlinie am Boden, laeuft entlang X von -2 bis 2.
                Pfosten sitzen mittig auf x = -2, 0, 2 (Pfosten benachbarter Segmente decken sich).
* Deko (Ursprung unten): deco_mailbox (Ursprung am Pfostenfuss, Klappe nach +Y),
  deco_flowerbox (1.2 m, passt unter das Fenster: in Wandkoordinaten bei (0, 0.21, 0.48)),
  deco_satellite_dish (Ursprung am Mastfuss, Schuessel blickt nach +Y), deco_garden_chair
  (Ursprung = Mitte der Standflaeche, Sitzrichtung +Y).
"""

import json
import math
import os
import random
import sys
import zlib

import bmesh
import bpy
from mathutils import Matrix, Vector

_HERE = os.path.dirname(os.path.abspath(globals().get('__file__', 'tools/blender/house_kit.py')))
REPO = os.path.abspath(os.path.join(_HERE, '..', '..'))
sys.path.insert(0, os.path.join(REPO, 'scripts', 'blender'))
import importlib  # noqa: E402

import kahl_lowpoly as K  # noqa: E402
import kahl_kit as KK  # noqa: E402

importlib.reload(K)
importlib.reload(KK)
KK.use_big_palette()
C = KK.C

OUT_DIR = os.path.join(REPO, 'assets', 'models', 'build', 'house')
PREV_PATH = os.path.join(REPO, 'docs', 'art', 'preview_house_kit.png')
TMP = os.path.join(REPO, 'build', 'tmp_house_kit')

# ------------------------------------------------------------------ Masse
HALF = 2.0            # halbe Rasterweite
WALL_H = 3.0
TH = 0.1              # halbe Wanddicke
CORNER = 0.30
PITCH = math.radians(40.0)
TP, CP, SP = math.tan(PITCH), math.cos(PITCH), math.sin(PITCH)
RISE = HALF * TP      # 1.678 m Unterkante Dach am First
OVER = 0.45           # Traufueberstand (horizontal, ab Wandmitte)
L_SLOPE = (HALF + OVER) / CP
PLINTH = 0.2
ROW = 0.28            # Brett-Hoehe der Stulpschalung (10 Reihen ueber dem Sockel)
LIP = 0.035           # Schraege der Bretter (Ueberlappung)
TILE_LO, TILE_HI = 0.10, 0.19
BUDGET = 400
WIN = (-0.7, 0.7, 0.76, 2.16)    # Fenster inkl. Rahmen (x0, x1, z0, z1)
DOOR = (-0.6, 0.6, 0.0, 2.16)    # Tuer inkl. Zarge


# ------------------------------------------------------------------ Helfer

def shader(fam, base, top=None, bottom=None, inner=None, side=None):
    """cell_fn(normal) fuer Flaechen: Ober-/Unterseite, Innenseite (-Y) und Seiten getrennt waehlbar."""
    def fn(n):
        if inner is not None and n.y < -0.7:
            return C(*inner)
        if n.z > 0.6:
            return C(*(top or (fam, base + 1)))
        if n.z < -0.6:
            return C(*(bottom or (fam, base - 1)))
        if side is not None and abs(n.x) > 0.7:
            return C(*side)
        return C(fam, base)
    return fn


def face(mb, pts, fn, inside):
    pts = [Vector(p) for p in pts]
    if K.newell(pts).length < 1e-9:
        return
    idx = [mb.vert(p) for p in pts]
    mb.face(idx, (0, 0), False, inside=inside)
    cell = fn(mb.normal(mb.f[-1][0])) if callable(fn) else fn
    mb.f[-1] = (mb.f[-1][0], cell, False)


def hexa(mb, bot, top, fn, skip=()):
    """Sechsflach aus 4 unteren und 4 oberen Punkten (gleiche Reihenfolge).
    skip: 'bottom', 'top' oder Seitenindex 0..3 (Seite i = Punkte i, i+1)."""
    bot = [Vector(p) for p in bot]
    top = [Vector(p) for p in top]
    c = sum(bot + top, Vector()) / 8
    if 'bottom' not in skip:
        face(mb, bot, fn, c)
    if 'top' not in skip:
        face(mb, top, fn, c)
    for i in range(4):
        if i in skip:
            continue
        j = (i + 1) % 4
        face(mb, [bot[i], bot[j], top[j], top[i]], fn, c)


def bx(mb, lo, hi, fn, skip=()):
    """Achsparalleler Quader. Seiten: 0 = -Y, 1 = +X, 2 = +Y, 3 = -X."""
    x0, y0, z0 = lo
    x1, y1, z1 = hi
    q = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    hexa(mb, [(x, y, z0) for x, y in q], [(x, y, z1) for x, y in q], fn, skip)


def extrude(mb, poly, ext, fn):
    """Konvexes ebenes Polygon (3D) um Vektor ext extrudiert (geschlossen)."""
    poly = [Vector(p) for p in poly]
    ext = Vector(ext)
    a, b = poly, [p + ext for p in poly]
    c = sum(poly, Vector()) / len(poly) + ext / 2
    face(mb, a, fn, c)
    face(mb, b, fn, c)
    for i in range(len(a)):
        j = (i + 1) % len(a)
        face(mb, [a[i], a[j], b[j], b[i]], fn, c)


def beam(mb, a, b, w, d, fn, x_hint=(1, 0, 0)):
    a, b = Vector(a), Vector(b)
    M = K.frame_matrix((a + b) / 2, b - a, x_hint)
    K.add_box_mat(mb, M, (w, (b - a).length, d), fn, 0)


def tube(mb, a, b, r, sides, cell, cap=None, r2=None, phase=0.0):
    K.add_tube(mb, [a, b], [r, r if r2 is None else r2], sides, lambda k, i: cell, phase=phase,
               cap_cell=cap, cap_start_cell=cap)


def board_fn(base):
    return shader('wood', base, top=('wood', base + 1), bottom=('wood', 1), inner=('wood_light', 5),
                  side=('wood', base - 1))


def siding(mb, openings):
    """Stulpschalung einer 4-m-Wand (x in [-2, 2]) mit rechteckigen Aussparungen (x0, x1, z0, z1)."""
    rows = [(0.0, PLINTH)] + [(PLINTH + i * ROW, PLINTH + (i + 1) * ROW) for i in range(10)]
    plinth_fn = shader('wood_dark', 2, inner=('wood_dark', 3))
    for ri, (z0, z1) in enumerate(rows):
        over = [o for o in openings if o[2] < z1 - 1e-6 and o[3] > z0 + 1e-6]
        pieces = []
        x = -HALF
        for o in sorted(over):
            if o[0] > x + 1e-6:
                pieces.append((x, o[0], z0, z1))
            x = max(x, o[1])
        if x < HALF - 1e-6:
            pieces.append((x, HALF, z0, z1))
        for o in over:
            if o[2] > z0 + 1e-6:
                pieces.append((o[0], o[1], z0, o[2]))
            if o[3] < z1 - 1e-6:
                pieces.append((o[0], o[1], o[3], z1))
        for xa, xb, za, zb in pieces:
            if ri == 0:
                bx(mb, (xa, -TH, za), (xb, TH + 0.015, zb), plinth_fn)
                continue

            def yf(z, z0=z0, z1=z1):
                return TH - (z - z0) / (z1 - z0) * LIP
            q = lambda z: [(xa, -TH, z), (xb, -TH, z), (xb, yf(z), z), (xa, yf(z), z)]  # noqa: E731
            hexa(mb, q(za), q(zb), board_fn(4 if ri % 2 else 5))


# ------------------------------------------------------------------ Teile

def part_wall():
    mb = K.MB()
    siding(mb, [])
    return mb


def window_frame(mb):
    white = shader('white', 5)
    x0, x1, z0, z1 = WIN
    bx(mb, (x0, -0.13, z0), (x0 + 0.1, 0.13, z1), white)
    bx(mb, (x1 - 0.1, -0.13, z0), (x1, 0.13, z1), white)
    bx(mb, (x0 + 0.1, -0.13, z0), (x1 - 0.1, 0.13, z0 + 0.1), white, skip=(1, 3))
    bx(mb, (x0 + 0.1, -0.13, z1 - 0.1), (x1 - 0.1, 0.13, z1), white, skip=(1, 3))
    # Glas (nur Vorder-/Rueckseite) und Sprossenkreuz
    bx(mb, (x0 + 0.1, -0.01, z0 + 0.1), (x1 - 0.1, 0.01, z1 - 0.1), lambda n: C('glass'),
       skip=('top', 'bottom', 1, 3))
    bx(mb, (-0.03, -0.04, z0 + 0.1), (0.03, 0.04, z1 - 0.1), white, skip=('top', 'bottom'))
    zm = (z0 + z1) / 2
    bx(mb, (x0 + 0.1, -0.04, zm - 0.03), (-0.03, 0.04, zm + 0.03), white, skip=(1, 3))
    bx(mb, (0.03, -0.04, zm - 0.03), (x1 - 0.1, 0.04, zm + 0.03), white, skip=(1, 3))
    # Fensterbank aussen
    bx(mb, (x0 - 0.1, -0.04, z0 - 0.06), (x1 + 0.1, 0.24, z0), white)
    # Klappladen
    sh = shader('turq', 2, side=('turq', 1))
    for s in (-1, 1):
        xa, xb = sorted((s * (x1 + 0.02), s * (x1 + 0.44)))
        bx(mb, (xa, TH, z0 + 0.1), (xb, TH + 0.05, z1 - 0.1), sh, skip=(0,))


def part_wall_window():
    mb = K.MB()
    siding(mb, [WIN])
    window_frame(mb)
    return mb


def part_wall_door():
    mb = K.MB()
    siding(mb, [DOOR])
    white = shader('white', 5)
    x0, x1, z0, z1 = DOOR
    bx(mb, (x0, -0.13, 0), (x0 + 0.1, 0.13, z1), white, skip=('bottom',))
    bx(mb, (x1 - 0.1, -0.13, 0), (x1, 0.13, z1), white, skip=('bottom',))
    bx(mb, (x0 + 0.1, -0.13, z1 - 0.1), (x1 - 0.1, 0.13, z1), white, skip=(1, 3))
    bx(mb, (x0 + 0.1, -0.12, 0), (x1 - 0.1, 0.12, 0.03), shader('wood_dark', 2), skip=('bottom', 1, 3))
    # Tuerblatt mit Glasausschnitt, Fuellung und Knauf
    bx(mb, (x0 + 0.11, -0.03, 0.03), (x1 - 0.11, 0.03, z1 - 0.11), shader('turq', 3, side=('turq', 2)))
    bx(mb, (-0.22, -0.035, 1.42), (0.22, 0.035, 1.88), lambda n: C('glass'), skip=('top', 'bottom', 1, 3))
    bx(mb, (-0.28, 0.03, 0.22), (0.28, 0.045, 1.18), shader('turq', 4), skip=(0,))
    tube(mb, (0.36, -0.09, 1.0), (0.36, 0.09, 1.0), 0.035, 6, C('signal', 4), cap=C('signal', 5))
    return mb


def part_wall_corner():
    mb = K.MB()
    K.add_box(mb, (0, 0, WALL_H / 2), (CORNER, CORNER, WALL_H), shader('white', 5), bevel=0.2)
    return mb


def part_floor(rng):
    mb = K.MB()
    bx(mb, (-HALF, -HALF, 0), (HALF, HALF, 0.03), shader('wood_dark', 1, top=('wood_dark', 0)))
    splits = [-1.0, 0.6, -0.2, 1.4]
    for i in range(16):
        y0 = -HALF + 0.25 * i + 0.005
        sp = splits[i % 4]
        for xa, xb in ((-HALF + 0.005, sp - 0.005), (sp + 0.005, HALF - 0.005)):
            s = rng.choice((2, 3, 3, 4))
            bx(mb, (xa, y0, 0.03), (xb, y0 + 0.24, 0.06),
               shader('wood_light', s, top=('wood_light', s), side=('wood_light', s - 1)), skip=('bottom',))
    return mb


def slope_point(x, s, n):
    """Dachflaechen-Koordinaten: s entlang der Flaeche vom First (y=0) zur Traufe (+Y), n senkrecht nach aussen."""
    return Vector((x, CP * s + SP * n, RISE - SP * s + CP * n))


def part_roof_slope(rng):
    """8 Ziegelreihen; jede Reihe ist ein geschlossener Koerper (Spalten versetzt, Lippe an der Unterkante)."""
    mb = K.MB()
    P = slope_point
    nr = 8
    ds = L_SLOPE / nr
    tw = 1.0
    for k in range(nr):
        s0, s1 = k * ds, (k + 1) * ds
        off = 0.0 if k % 2 == 0 else tw / 2
        xs = sorted({-HALF, HALF} | {round(-HALF + off + j * tw, 4) for j in range(6)
                                     if -HALF < -HALF + off + j * tw < HALF})
        for xa, xb in zip(xs[:-1], xs[1:]):
            xm = (xa + xb) / 2
            ins = P(xm, (s0 + s1) / 2, 0.05)
            shade = rng.choice((3, 4, 4, 5))
            face(mb, [P(xa, s0, TILE_LO), P(xb, s0, TILE_LO), P(xb, s1, TILE_HI), P(xa, s1, TILE_HI)],
                 C('roof', shade), ins)
            face(mb, [P(xa, s1, TILE_HI), P(xb, s1, TILE_HI), P(xb, s1, 0), P(xa, s1, 0)], C('roof', 1), ins)
            face(mb, [P(xa, s0, 0), P(xb, s0, 0), P(xb, s1, 0), P(xa, s1, 0)], C('wood_dark', 3), ins)
            face(mb, [P(xa, s0, 0), P(xb, s0, 0), P(xb, s0, TILE_LO), P(xa, s0, TILE_LO)], C('roof', 1), ins)
        for sx in (-1, 1):
            x = sx * HALF
            face(mb, [P(x, s0, 0), P(x, s1, 0), P(x, s1, TILE_HI), P(x, s0, TILE_LO)], C('roof', 2),
                 P(x - sx * 0.1, (s0 + s1) / 2, 0.05))
    # Stirnbrett an der Traufe
    q = lambda s: [P(-HALF, s, -0.07), P(HALF, s, -0.07), P(HALF, s, TILE_HI + 0.03),  # noqa: E731
                   P(-HALF, s, TILE_HI + 0.03)]
    hexa(mb, q(L_SLOPE), q(L_SLOPE + 0.04), lambda n: C('white', 5 if n.z > -0.3 else 4))
    return mb


def part_roof_ridge():
    mb = K.MB()
    zc = RISE + 0.085
    for i in range(4):
        xa = -HALF + i
        tube(mb, (xa, 0, zc), (xa + 1.0, 0, zc), 0.19, 8, C('roof', 3 if i % 2 else 4), cap=C('roof', 2),
             r2=0.16, phase=math.pi / 8)
    return mb


def part_roof_gable():
    mb = K.MB()
    zmax = RISE - 0.06
    zs = [0.0]
    while zs[-1] + ROW < zmax - 0.08:
        zs.append(zs[-1] + ROW)
    zs.append(zmax)
    for ri, (z0, z1) in enumerate(zip(zs[:-1], zs[1:])):
        def yf(z, z0=z0, z1=z1):
            return TH - (z - z0) / (z1 - z0) * LIP

        def q(z, yf=yf):
            w = HALF - z / TP
            return [(-w, -TH, z), (w, -TH, z), (w, yf(z), z), (-w, yf(z), z)]
        hexa(mb, q(z0), q(z1), board_fn(5 if ri % 2 else 4))
    # Ortgangbretter auf der Dachoberseite, oben gekreuzt
    for sg in (-1, 1):
        def Pg(s, n, y, sg=sg):
            return Vector((sg * (CP * s + SP * n), y, RISE - SP * s + CP * n))
        s0, s1, n0, n1, y0, y1 = -0.28, L_SLOPE + 0.04, -0.07, 0.30, -0.14, 0.16
        hexa(mb, [Pg(s0, n0, y0), Pg(s1, n0, y0), Pg(s1, n0, y1), Pg(s0, n0, y1)],
             [Pg(s0, n1, y0), Pg(s1, n1, y0), Pg(s1, n1, y1), Pg(s0, n1, y1)],
             lambda n: C('white', 5 if n.z > -0.3 else 4))
    # Rauten-Lueftung
    for size, dy, cell in ((0.42, 0.05, shader('white', 5)), (0.28, 0.06, lambda n: C('wood_dark', 1))):
        M = Matrix.Translation((0, 0.115, 0.78)) @ Matrix.Rotation(math.pi / 4, 4, 'Y')
        K.add_box_mat(mb, M, (size, dy, size), cell, 0)
    return mb


def part_chimney():
    mb = K.MB()
    bx(mb, (-0.35, -0.35, 0), (0.35, 0.35, 1.2), shader('rust', 1), skip=('bottom',))
    for i in range(4):
        h = 0.36 if i % 2 == 0 else 0.35
        z0 = 1.2 + 0.3 * i
        bx(mb, (-h, -h, z0), (h, h, z0 + 0.3), shader('rust', 3 if i % 2 == 0 else 2, top=('rust', 4)))
    bx(mb, (-0.45, -0.45, 2.4), (0.45, 0.45, 2.52), shader('concrete', 4))
    bx(mb, (-0.16, -0.16, 2.52), (0.16, 0.16, 2.75), shader('rust', 2, top=('black', 3)), skip=('bottom',))
    return mb


def part_porch(rng):
    mb = K.MB()
    wood = shader('wood', 3, side=('wood', 2))
    bx(mb, (-1.95, 0.05, 0), (1.95, 1.95, 0.9), shader('wood_dark', 2), skip=('bottom',))
    for i in range(8):
        y0 = 0.25 * i + 0.005
        s = rng.choice((2, 3, 4))
        bx(mb, (-HALF + 0.005, y0, 0.9), (HALF - 0.005, y0 + 0.24, 1.0),
           shader('wood_light', s, top=('wood_light', s), side=('wood_light', s - 1)), skip=('bottom',))
    # Pfosten: vorne vom Boden, hinten ab Deck
    for x in (-1.94, -0.75, 0.75, 1.94):
        bx(mb, (x - 0.05, 1.85, 0), (x + 0.05, 1.95, 1.95), wood, skip=('bottom',))
    for x in (-1.94, 1.94):
        bx(mb, (x - 0.05, 0.15, 1.0), (x + 0.05, 0.25, 1.95), wood, skip=('bottom',))
    rail = shader('wood_light', 3)
    for z0, z1 in ((1.88, 1.96), (1.40, 1.45)):
        for x in (-1.94, 1.94):
            bx(mb, (x - 0.04, 0.12, z0), (x + 0.04, 1.85, z1), rail, skip=(0, 2))
        for xa, xb in ((-1.89, -0.80), (0.80, 1.89)):
            bx(mb, (xa, 1.86, z0), (xb, 1.94, z1), rail, skip=(1, 3))
    # Treppe (4 Stufen a 0.2 m, Auftritt 0.25 m)
    step = shader('wood', 3, top=('wood_light', 4), side=('wood', 2))
    for k in range(1, 5):
        bx(mb, (-0.68, 1.95 + 0.25 * (k - 1), 0), (0.68, 1.95 + 0.25 * k, 1.0 - 0.2 * k), step,
           skip=('bottom',))
    for x in (-0.75, 0.75):
        bx(mb, (x - 0.045, 2.86, 0), (x + 0.045, 2.95, 1.15), wood, skip=('bottom',))
        beam(mb, (x, 1.9, 1.92), (x, 2.905, 1.15), 0.07, 0.07, rail)
    return mb


def part_fence():
    mb = K.MB()
    post = shader('wood', 3, side=('wood', 2))
    cap = lambda n: C('white', 4)  # noqa: E731
    for x in (-HALF, 0.0, HALF):
        bx(mb, (x - 0.06, -0.06, 0), (x + 0.06, 0.06, 1.1), post, skip=('bottom', 'top'))
        top = Vector((x, 0, 1.19))
        q = [Vector((x - 0.06, -0.06, 1.1)), Vector((x + 0.06, -0.06, 1.1)), Vector((x + 0.06, 0.06, 1.1)),
             Vector((x - 0.06, 0.06, 1.1))]
        for i in range(4):
            face(mb, [q[i], q[(i + 1) % 4], top], cap, Vector((x, 0, 1.0)))
    for z in (0.28, 0.78):
        bx(mb, (-HALF, -0.03, z), (HALF, 0.03, z + 0.08), shader('wood', 2), skip=(1, 3))
    xs = [-1.75 + 0.25 * i for i in range(7)] + [0.25 + 0.25 * i for i in range(7)]
    for i, x in enumerate(xs):
        prof = [(x - 0.05, 0.03, 0.06), (x + 0.05, 0.03, 0.06), (x + 0.05, 0.03, 0.98), (x, 0.03, 1.06),
                (x - 0.05, 0.03, 0.98)]
        extrude(mb, prof, (0, 0.03, 0), shader('wood_light', 3 if i % 2 else 4))
    return mb


def recenter_xy(mb):
    xs = [v.x for v in mb.v]
    ys = [v.y for v in mb.v]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    for v in mb.v:
        v.x -= cx
        v.y -= cy


def part_mailbox():
    mb = K.MB()
    bx(mb, (-0.05, -0.05, 0), (0.05, 0.05, 1.0), shader('wood', 2), skip=('top',))
    r = 0.13

    def prof(sc, y):
        pts = [(-r * sc, y, 1.0 - 0.01 * (sc - 1) * 10), (r * sc, y, 1.0 - 0.01 * (sc - 1) * 10)]
        for i in range(7):
            a = math.pi * i / 6
            pts.append((r * sc * math.cos(a), y, 1.2 + r * sc * math.sin(a)))
        return pts[:2] + pts[2:]
    extrude(mb, prof(1.0, -0.25), (0, 0.47, 0), shader('navy', 3, side=('navy', 2)))
    extrude(mb, prof(1.04, 0.22), (0, 0.025, 0), shader('navy', 5))
    bx(mb, (-0.025, 0.245, 1.12), (0.025, 0.27, 1.16), shader('signal', 4), skip=(0,))
    # Fahne
    bx(mb, (r, -0.06, 1.05), (r + 0.02, -0.04, 1.42), shader('steel', 3))
    bx(mb, (r + 0.005, -0.04, 1.30), (r + 0.015, 0.10, 1.42), lambda n: C('red'))
    return mb


def part_flowerbox():
    mb = K.MB()
    bx(mb, (-0.6, -0.11, 0), (0.6, 0.11, 0.2), shader('wood', 2, side=('wood', 1)))
    bx(mb, (-0.56, -0.08, 0.2), (0.56, 0.08, 0.215), lambda n: C('wood_dark', 0), skip=('bottom',))
    for i, x in enumerate((-0.42, -0.21, 0.0, 0.21, 0.42)):
        K.add_shape(mb, K.OCTA, (x, 0.0, 0.26), (0.11, 0.07, 0.07), None, lambda n: C('leaf'), smooth=False,
                    rot=0.4 * i)
    cols = ['pink', 'red', 'purple', 'road_yellow', 'pink', 'red']
    for i, x in enumerate((-0.5, -0.3, -0.1, 0.1, 0.3, 0.5)):
        z = 0.36 + (0.05 if i % 2 else 0.0)
        cell = C(cols[i])
        K.add_shape(mb, K.OCTA, (x, 0.02 * (-1) ** i, z), (0.065, 0.065, 0.06), None, lambda n, c=cell: c,
                    smooth=False, rot=0.3 * i)
    return mb


def part_satellite_dish():
    mb = K.MB()
    steel = C('steel', 4)
    bx(mb, (-0.15, -0.15, 0), (0.15, 0.15, 0.03), shader('steel', 3))
    tube(mb, (0, 0, 0.03), (0, 0, 0.62), 0.035, 6, steel, cap=C('steel', 5))
    tilt = math.radians(25)
    a = Vector((0, math.cos(tilt), math.sin(tilt)))
    u = Vector((1, 0, 0))
    w = a.cross(u).normalized()
    cd = Vector((0, 0.16, 0.78))
    R = 0.42
    back_c = cd - a * 0.18
    tube(mb, (0, 0, 0.6), back_c, 0.03, 6, steel, cap=C('steel', 3))
    rim = [mb.vert(cd + (u * math.cos(t) + w * math.sin(t)) * R) for t in
           [2 * math.pi * k / 12 for k in range(12)]]
    fc = mb.vert(cd - a * 0.08)
    bc = mb.vert(back_c)
    ins = cd - a * 0.13
    for k in range(12):
        k2 = (k + 1) % 12
        mb.face([rim[k], rim[k2], fc], C('white', 6), inside=ins)
        mb.face([rim[k], rim[k2], bc], C('concrete', 4), inside=ins)
    focus = cd + a * 0.36
    tube(mb, cd + w * (R - 0.03), focus, 0.015, 4, steel)
    tube(mb, focus - a * 0.05, focus + a * 0.04, 0.04, 6, C('concrete', 5), cap=C('concrete', 3))
    return mb


def part_garden_chair():
    mb = K.MB()
    sh = shader('turq', 3, side=('turq', 2))
    dark = shader('turq', 2)
    for s in (-1, 1):
        x = s * 0.30
        bx(mb, (x - 0.025, 0.25, 0), (x + 0.025, 0.33, 0.58), dark, skip=('bottom',))
        bx(mb, (x - 0.025, -0.42, 0), (x + 0.025, -0.34, 0.58), dark, skip=('bottom',))
        beam(mb, (x, 0.40, 0.40), (x, -0.36, 0.26), 0.05, 0.09, dark)
        xa, xb = sorted((s * 0.25, s * 0.41))
        bx(mb, (xa, -0.40, 0.58), (xb, 0.42, 0.61), sh)
    front, back = Vector((0, 0.36, 0.44)), Vector((0, -0.30, 0.32))
    for i in range(5):
        p = front.lerp(back, 0.06 + 0.22 * i)
        bx(mb, (-0.33, p.y - 0.055, p.z), (0.33, p.y + 0.055, p.z + 0.03), sh)
    for x in (-0.2, -0.1, 0.0, 0.1, 0.2):
        beam(mb, (x * 0.85, -0.30, 0.30), (x * 1.25, -0.56, 1.0), 0.08, 0.025, sh)
    bx(mb, (-0.30, -0.42, 0.50), (0.30, -0.39, 0.56), dark)
    bx(mb, (-0.30, -0.53, 0.82), (0.30, -0.50, 0.88), dark)
    recenter_xy(mb)
    return mb


PARTS = [
    ('house_wall', part_wall, False), ('house_wall_window', part_wall_window, False),
    ('house_wall_door', part_wall_door, False), ('house_wall_corner', part_wall_corner, False),
    ('house_floor', part_floor, True), ('house_roof_slope', part_roof_slope, True),
    ('house_roof_ridge', part_roof_ridge, False), ('house_roof_gable', part_roof_gable, False),
    ('house_chimney', part_chimney, False), ('house_porch', part_porch, True),
    ('house_fence_4m', part_fence, False), ('deco_mailbox', part_mailbox, False),
    ('deco_flowerbox', part_flowerbox, False), ('deco_satellite_dish', part_satellite_dish, False),
    ('deco_garden_chair', part_garden_chair, False),
]


# ------------------------------------------------------------------ Pruefungen

def mesh_checks(obj):
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    degenerate = sum(1 for f in bm.faces if f.calc_area() < 1e-7)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.normal_update()
    before = [f.normal.copy() for f in bm.faces]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    flipped = sum(1 for f, n in zip(bm.faces, before) if f.normal.dot(n) < 0)
    bm.free()
    return {'degenerate': degenerate, 'flipped_after_recalc': flipped, 'modifiers': len(obj.modifiers)}


# ------------------------------------------------------------------ Vorschau

def plain_mb_obj(mb, name):
    o = KK.build(mb, name)
    return o


def ground_grid(x0, x1, y0, y1):
    mb = K.MB()
    face(mb, [(x0, y0, -0.01), (x1, y0, -0.01), (x1, y1, -0.01), (x0, y1, -0.01)], C('grass'),
         Vector((0, 0, -1)))
    for x in range(int(math.ceil(x0 / 4)) * 4, int(x1) + 1, 4):
        face(mb, [(x - 0.03, y0, 0.0), (x + 0.03, y0, 0.0), (x + 0.03, y1, 0.0), (x - 0.03, y1, 0.0)],
             C('green', 1), Vector((0, 0, -1)))
    for y in range(int(math.ceil(y0 / 4)) * 4, int(y1) + 1, 4):
        face(mb, [(x0, y - 0.03, 0.0), (x1, y - 0.03, 0.0), (x1, y + 0.03, 0.0), (x0, y + 0.03, 0.0)],
             C('green', 1), Vector((0, 0, -1)))
    return KK.build(mb, 'prev_ground')


B = 1.0           # Basis: Oberkante Fundament (Platzhalter in der Vorschau)
R = B + WALL_H    # Wandkrone
HOUSE = [
    # Boden + Waende (8 x 4 m, First entlang X)
    ('house_floor', (-2, 0, B), 0), ('house_floor', (2, 0, B), 0),
    ('house_wall_window', (-2, 2, B), 0), ('house_wall_door', (2, 2, B), 0),
    ('house_wall', (-2, -2, B), 180), ('house_wall_window', (2, -2, B), 180),
    ('house_wall_window', (-4, 0, B), 90), ('house_wall', (4, 0, B), -90),
    ('house_wall_corner', (-4, 2, B), 0), ('house_wall_corner', (4, 2, B), 0),
    ('house_wall_corner', (-4, -2, B), 0), ('house_wall_corner', (4, -2, B), 0),
    # Dach
    ('house_roof_slope', (-2, 0, R), 0), ('house_roof_slope', (2, 0, R), 0),
    ('house_roof_slope', (-2, 0, R), 180), ('house_roof_slope', (2, 0, R), 180),
    ('house_roof_ridge', (-2, 0, R), 0), ('house_roof_ridge', (2, 0, R), 0),
    ('house_roof_gable', (-4, 0, R), 90), ('house_roof_gable', (4, 0, R), -90),
    ('house_chimney', (-1.0, -1.0, R), 0),
    # Aussen
    ('house_porch', (2, 2, 0), 0),
    ('house_fence_4m', (-2, 6, 0), 0), ('house_fence_4m', (6, 6, 0), 0), ('house_fence_4m', (8, 4, 0), -90),
    ('deco_mailbox', (0.45, 6.45, 0), 0),
    ('deco_flowerbox', (-2, 2.21, B + 0.48), 0), ('deco_flowerbox', (-4.21, 0, B + 0.48), 90),
    ('deco_garden_chair', (3.3, 3.0, 1.0), -15),
    ('deco_satellite_dish', (5.0, -1.2, 0), -90),
]


def compose(house_paths, part_paths, out_path, cols=4, max_width=2400):
    import numpy as np
    import kahl_preview as P

    def load(p):
        im = bpy.data.images.load(p, check_existing=False)
        w, h = im.size
        a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
        bpy.data.images.remove(im)
        return a
    hs = [load(p) for p in house_paths]
    ps = [load(p) for p in part_paths]
    ph, pw = ps[0].shape[:2]
    hh = hs[0].shape[0]
    W = cols * pw
    rows = (len(ps) + cols - 1) // cols
    H = hh + rows * ph
    canvas = np.ones((H, W, 4), dtype=np.float32)
    canvas[..., :3] = P.BG
    x = 0
    for a in hs:
        canvas[H - hh:H, x:x + a.shape[1]] = a
        x += a.shape[1]
    for i, a in enumerate(ps):
        r, c = divmod(i, cols)
        y0 = H - hh - (r + 1) * ph
        canvas[y0:y0 + ph, c * pw:(c + 1) * pw] = a
    out = bpy.data.images.new('compose_out', W, H, alpha=False)
    out.pixels[:] = canvas.ravel()
    if W > max_width:
        out.scale(max_width, int(H * max_width / W))
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    out.filepath_raw = out_path
    out.file_format = 'PNG'
    out.save()
    bpy.data.images.remove(out)
    for p in house_paths + part_paths:
        try:
            os.remove(p)
        except OSError:
            pass


def render_preview(objs, reps):
    os.makedirs(TMP, exist_ok=True)
    for o in objs.values():
        o.hide_render = True
    part_shots = []
    human_parts = {'house_wall', 'house_wall_door', 'house_porch', 'house_fence_4m', 'deco_mailbox',
                   'deco_garden_chair'}
    for name, o in objs.items():
        o.hide_render = False
        r = reps[name]
        (x0, y0, z0), (x1, y1, z1) = r['min_xyz'], r['max_xyz']
        hx = x1 + 0.5 if name in human_parts else None
        xr = max(x1, hx + 0.3) if hx is not None else x1
        zr = max(z1, 1.8) if hx is not None else z1
        cx, cy, cz = (x0 + xr) / 2, (y0 + y1) / 2, (z0 + zr) / 2
        diag = math.hypot(xr - x0, y1 - y0)
        w = max(1.4, 1.35 * max(diag, (zr - z0) * 1.25)) + 0.4
        helpers = KK.preview_helpers(min(max(xr - x0, y1 - y0), 6), x=cx, ground_z=min(0.0, z0),
                                     front_y=y1 + 0.2, human_x=hx,
                                     label_size=min(0.6, w * 0.06))
        ttl = '%s  (%d tris)' % (name, r['tris'])
        tobj = KK.title(ttl, (cx, cy, cz + w * 0.33), w * 0.05, rot_z=math.radians(145))
        pth = os.path.join(TMP, '_p_%02d.png' % len(part_shots))
        KK.render_view((cx, cy, cz - w * 0.03), w, (800, 640), pth)
        KK.remove(helpers + [tobj])
        o.hide_render = True
        part_shots.append(pth)
    # Zusammengebautes Beispielhaus
    extra = []
    mbf = K.MB()
    for cx in (-2, 2):
        bx(mbf, (cx - 2, -2, 0), (cx + 2, 2, B), shader('concrete', 3))
    extra.append(KK.build(mbf, 'prev_foundation_standin'))
    extra.append(ground_grid(-9, 11, -6, 9))
    for name, loc, rot in HOUSE:
        c = objs[name].copy()
        c.location = loc
        c.rotation_euler = (0, 0, math.radians(rot))
        c.hide_render = False
        bpy.context.scene.collection.objects.link(c)
        extra.append(c)
    extra.append(KK.human(-0.5, 4.8, 0.0))
    house_shots = []
    for yaw, label in ((145, 'house kit: example 8 x 4 m (front)'), (325, 'example (back)')):
        t = KK.title(label, (0.5, 1.0, 10.2), 0.9, rot_z=math.radians(yaw))
        pth = os.path.join(TMP, '_h_%d.png' % yaw)
        KK.render_view((1.0, 1.0, 3.0), 21.0, (1600, 1280), pth, elev_deg=24, yaw_deg=yaw)
        KK.remove([t])
        house_shots.append(pth)
    KK.remove(extra)
    compose(house_shots, part_shots, PREV_PATH)


# ------------------------------------------------------------------ Main

def run(do_export=True, do_preview=True):
    KK.clear_scene()
    os.makedirs(OUT_DIR, exist_ok=True)
    objs, reps = {}, {}
    for name, fn, needs_rng in PARTS:
        mb = fn(random.Random(zlib.crc32(name.encode()))) if needs_rng else fn()
        o = KK.build(mb, name)
        objs[name] = o
        r = KK.report([o], BUDGET)
        r.update(mesh_checks(o))
        if do_export:
            path = os.path.join(OUT_DIR, name + '.glb')
            KK.export([o], path, animations=False)
            g = KK.verify_glb(path)
            r['glb_nodes'] = g['nodes']
            r['glb_images_embedded'] = g['images_embedded']
            r['glb_materials'] = g['materials']
        reps[name] = r
        print('REPORT', name, json.dumps(r))
    bad = [n for n, r in reps.items() if not r['ok'] or r['flipped_after_recalc'] or r['degenerate']]
    print('SUMMARY', json.dumps({n: (r['tris'], r['size_xyz']) for n, r in reps.items()}))
    print('PROBLEMS', bad)
    if do_preview:
        render_preview(objs, reps)
    return reps


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    run('noexport' not in _args, 'nopreview' not in _args)
    print('DONE')
